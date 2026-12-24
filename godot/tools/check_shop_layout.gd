extends SceneTree
## Ergibt jeder Laden Sinn? (Auftrag 67) Baut jeden Laden der Karte ohne Stadt und misst nach (tools/shop_lab.gd): Kasse auf der Theke, zum Mitarbeiter
## gedreht und frei; er steht dahinter und kommt heraus; Eingang und Weg zur Theke frei; jedes Fach und jeder Kundenplatz zu Fuß zu erreichen; nichts
## steckt ineinander, in Wand, Boden oder Decke; Schrift im Raum. Dazu: Jeder Laden der Karte ist zu betreten, der gemerkte Laufweg passt noch zur
## Theke, und zwei Läden derselben Art sehen nicht gleich aus.
##   godot --headless --path godot --script tools/check_shop_layout.gd [-- --teil=1/4] [--nur=<Art oder Teil der Kennung>]

const Lab := preload("res://tools/shop_lab.gd")
const SAME := 0.45                       # so viel gleiche Stücke an gleicher Stelle dürfen zwei Läden einer Art höchstens haben
const HOLE := 1.85                        # so weit darf höchstens nichts um einen Fleck stehen (Tanzflächen ausgenommen)
const BARE := 0.10                       # so viel Wand ist mindestens gestellt
const MS_MEAN := 160.0                   # Bauzeit je Raum im Thread, im Mittel (großzügig: Prüfläufe teilen sich den Rechner)

var fails := 0
var checks := 0


func ok(cond: bool, text: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("  FEHLER ", text)


func _initialize() -> void:
	_run.call_deferred()


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _run() -> void:
	var only := _arg("nur", "")
	var part := _arg("teil", "1/1").split("/")
	ShopModels.warm()
	var by_kind := {}
	var no_room: Array = []
	for s: Dictionary in ShopKinds.shops():
		var interior := ShopKinds.interior(s, ShopKinds.def_of(s))
		ok(bool(s.get("enterable", false)) and Rooms.has_room(interior), "%s: nicht zu betreten (Raumart „%s“)" % [s["id"], interior])
		if RoomPlan.of(String(s["id"])).is_empty():
			no_room.append(s["id"])
		elif only == "" or String(s["id"]).contains(only) or interior == only:
			if not by_kind.has(interior):
				by_kind[interior] = []
			(by_kind[interior] as Array).append(s)
	ok(no_room.is_empty(), "ohne Raum im Haus: %s" % ", ".join(no_room))
	var kinds := by_kind.keys()
	kinds.sort_custom(func(a: String, b: String) -> bool: return (by_kind[a] as Array).size() > (by_kind[b] as Array).size())
	# Arten auf die Teile verteilen (ganze Arten, sonst ließe sich nicht vergleichen)
	var load_ := []
	load_.resize(int(part[1]))
	load_.fill(0)
	var sum := 0.0
	var n := 0
	var gone := 0
	for k: String in kinds:
		var t: int = load_.find(load_.min())
		load_[t] += (by_kind[k] as Array).size()
		if t != int(part[0]) - 1:
			continue
		var seen: Array = []
		var bad := 0
		for s: Dictionary in by_kind[k]:
			var id := String(s["id"])
			var plan := RoomPlan.of(id)
			var r: Dictionary = Lab.build(s, plan, int(plan["salt"]))
			var found: Array[String] = Lab.faults(r, plan)
			for m: String in r["info"].get("missing", []):
				gone += 1                     # kein Fehler: In einen kleinen Laden passt nicht jedes Möbel der Art
				print("  Hinweis %s (%s): kein Platz für „%s“" % [id, k, m])
			if String(plan["kind"]) != "club" and float(r["info"]["hole"][1]) > HOLE:
				found.append("leere Mitte (%.1f m)" % float(r["info"]["hole"][1]))
			if Lab.filled(r["info"]) < BARE:
				found.append("Wände fast kahl (%.0f %%)" % (Lab.filled(r["info"]) * 100.0))
			ok(found.is_empty(), "%s (%s): %s" % [id, k, "; ".join(found)])
			bad += int(not found.is_empty())
			if r["info"].has("path"):
				var now: Array = Lab.rects(r["info"]["path"], plan)
				var then := RoomPlan.nav_rects(plan)
				var fits := now.size() == then.size()
				for i in mini(now.size(), then.size()):
					fits = fits and (now[i] as Rect2).position.distance_to(then[i].position) < 0.03 and (now[i] as Rect2).size.distance_to(then[i].size) < 0.03
				ok(fits, "%s: gemerkter Laufweg passt nicht mehr, python3 tools/plan_shops.py laufen lassen" % id)
			sum += float(r["ms"])
			n += 1
			var marks := {}
			for q: Array in r["puts"]:
				var o: Vector3 = (q[1] as Transform3D).origin
				marks["%s %d %d" % [q[0], roundi(o.x * 2.0), roundi(o.z * 2.0)]] = true
			for other: Array in seen:
				var both := 0
				for m: String in marks:
					both += int((other[1] as Dictionary).has(m))
				var same := float(both) / maxf(float(marks.size() + (other[1] as Dictionary).size() - both), 1.0)
				ok(same < SAME, "%s und %s sehen gleich aus (%.0f %%)" % [id, other[0], same * 100.0])
			seen.append([id, marks])
			(r["node"] as Node).free()
		print("  %-15s %2d Läden, %d mit Mängeln" % [k, (by_kind[k] as Array).size(), bad])
	ok(only != "" or gone <= n / 8 + 3, "in %d von %d Läden fehlt ein Möbel, das zur Art gehört" % [gone, n])
	ok(n == 0 or sum / n < MS_MEAN, "Bauzeit im Mittel %.0f ms" % (sum / maxf(n, 1)))
	print("%d Läden gebaut, im Mittel %.0f ms, %d Prüfungen, %d Fehler" % [n, sum / maxf(n, 1), checks, fails])
	quit(1 if fails > 0 else 0)
