extends SceneTree
## Prüfung von Auftrag 69 E (docs/hausleben.md). Ohne Bild, in Teilen (sie dürfen nebeneinander laufen):
##   godot --headless --path godot --fixed-fps 60 --script tools/check_hausleben.gd -- [--nur=markisen,gitter,helfer,auslagen,tische,schilder,fenster,bewohner,technik,tueren]

var fails := 0
var checks := 0
var main: Node
var gs: Node
var ev: Node
var sys: Node
var B: GDScript                          # erst zur Laufzeit laden: Skripte mit Autoloads lassen sich hier nicht vorab übersetzen
var got := {}


func ok(v: bool, what: String) -> void:
	checks += 1
	if not v:
		fails += 1
	print(("  ok   " if v else "  FEHLT ") + what)


func frames(n: int) -> void:
	for i in n:
		await process_frame


## Wartet höchstens `sec` Sekunden, in echter Zeit (was ein Hilfsfaden baut) und in Spielzeit (was sich bewegt): Unter Last vergeht sonst zu wenig davon.
func until(test: Callable, sec := 20.0) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	var n := 0
	while Time.get_ticks_msec() < end or n < int(sec * 60.0):
		n += 1
		if test.call():
			return true
		await process_frame
	return test.call()


func _initialize() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--nur="):
			only = String(a).substr(6)
	gs = root.get_node("GameState")
	ev = root.get_node("Events")
	gs.save_path = "user://check_hausleben_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "hausleben,shops,life,details,obstacles", "new": "1", "hour": "12", "nocustomers": "1", "wetter": "clear"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	sys = main.systems["hausleben"]
	B = load("res://scripts/hausleben/hausleben_balance.gd")
	main.day_night.running = false
	gs.weekday = 1
	weather("clear")
	for part: String in ["markisen", "gitter", "helfer", "auslagen", "tische", "schilder", "fenster", "bewohner", "technik", "tueren"]:
		if (only == "" or only.split(",").has(part)) and sys.parts.has(part) and has_method("_" + part):
			print(part)
			await call("_" + part, sys.parts[part])
	for k: String in sys.cost:
		print("  Kosten %s: %.0f µs im Mittel, höchstens %.0f µs" % [k, sys.cost[k], sys.peak[k]])
	print("hausleben: %d Prüfungen, %d Fehler" % [checks, fails])
	quit(1 if fails > 0 else 0)


func hour(h: float) -> void:
	main.day_night.hour = h
	main.day_night.target_hour = h
	gs.hour = h


func weather(state: String) -> void:
	var life: Node = main.systems.get("life")
	life.set_weather(state)
	life.model.snap()
	var v: Dictionary = life.model.values
	sys._on_weather({"rain": v["rain"], "wind": v["wind"], "cloud": v["cloud"], "storm": v["storm"]})


func put(p: Vector3) -> void:
	main.player.global_position = p
	main.player.velocity = Vector3.ZERO


func _markisen(part: Node) -> void:
	ok(part.list.size() > 90, "%d Markisen gelesen" % part.list.size())
	hour(12.0)
	await frames(3)
	var out: int = part.list.filter(func(m: Object) -> bool: return m.out == 1.0).size()
	ok(out > 70, "Mittags bei Sonne sind %d draußen" % out)
	hour(4.0)
	await frames(3)
	ok(part.list.filter(func(m: Object) -> bool: return m.out > 0.0).is_empty(), "Nachts sind alle eingerollt")
	hour(12.0)
	await frames(3)
	var m: Object = part.list.filter(func(o: Object) -> bool: return not o.crank and o.kind == "schmuck")[0]
	put(m.xf * Vector3(0, 0.3, 4.0))
	ok(await until(func() -> bool: return m.node != null), "Nah steht das volle Modell")
	ok(part._close.size() <= 14, "Höchstens 14 volle Modelle (%d)" % part._close.size())
	var fronts: Node = get_first_node_in_group("shop_fronts")
	var cell: Dictionary = fronts.cells[m.cell]
	ok(await until(func() -> bool: return cell["node"] != null), "Zelle der Ladenfront geladen")
	var pos: PackedByteArray = RenderingServer.mesh_get_surface(cell["node"].mesh.get_rid(), 0)["vertex_data"]
	if not pos.is_empty():
		ok(pos.decode_u32(int(m.near_runs[0][0]) * 8) == 0, "Die feste Markise ist aus der Front verschwunden")
	await frames(60 * 26)                       # Frist der letzten Entscheidung
	weather("shower")
	await frames(60)
	ok(m.goal == 0.0 and m.speed < 0.0 and m.out > 0.5, "Regen: Sie fährt ein, nicht auf einen Schlag (%.2f)" % m.out)
	await frames(60 * 14)
	ok(m.out == 0.0 and m.swing_v == 0.0 or absf(m.swing) < 0.05, "Nach 15 s ist sie eingerollt")
	var keep: Array = part.list.filter(func(o: Object) -> bool: return o.kind == "restaurant" and o.goal == 1.0)
	ok(keep.size() > 15, "Über %d Restaurants bleibt sie im Regen draußen" % keep.size())
	var k: Object = keep[0]
	put(k.xf * Vector3(0, 0.3, 1.0))
	await until(func() -> bool: return k.node != null)
	await frames(60 * 12)
	ok(k.water > 0.02, "Auf dem Tuch sammelt sich Wasser (%.2f)" % k.water)
	var life: Node = main.systems["life"]
	ok(not life.rain_fx.roofs.is_empty() and k.covers(main.player.global_position), "Darunter fällt kein Regen (%d Dächer gemeldet, Spieler bei %s, Tuch %.2f)" % [life.rain_fx.roofs.size(), k.xf.affine_inverse() * main.player.global_position, k.out])
	k.water = 0.7
	k.out = 1.0
	k.hold = 0.0
	ev.on("got_wet", func(_d: Dictionary) -> void: got["wet"] = true)
	put(k.xf * Vector3(0, 0.3, 1.55))
	weather("storm")
	await frames(60 * 6)
	ok(k.goal == 0.0 and k.out < 0.8, "Bei Sturm holt jeder sie ein")
	ok(got.has("wet"), "Wer unter der Kante steht, bekommt den Guss ab")
	weather("clear")
	hour(12.0)
	for o: Object in part.list:
		o.hold = 0.0
	part.settle()
	var c: Object = part.list.filter(func(o: Object) -> bool: return o.crank)[0]
	put(c.xf * Vector3(c.b - 0.1, 0.3, 1.5))
	await until(func() -> bool: return c.node != null)
	main.player.active = true
	part.crank_use(c)
	await frames(60 * 4)
	ok(c.out < 0.9 and c.out > 0.4, "Der Spieler kurbelt sie ein (%.2f nach 4 s)" % c.out)
	put(c.xf * Vector3(c.b - 0.1, 0.3, 9.0))
	await frames(60)
	var half: float = c.out
	await frames(60 * 2)
	ok(c.out == half and half > 0.3, "Weggehen: Sie bleibt halb draußen stehen (%.2f)" % half)
	var keep_state: Dictionary = part.save()
	ok(keep_state.has(c.key), "Was der Spieler verstellt, steht im Spielstand")
	var mid: Vector3 = c.rail_point(0.5) - c.xf.basis.z * 0.3
	ev.send("weapon_fired", {"pos": mid + Vector3(0, -1.2, 0), "dir": Vector3.UP, "weapon": "pistol", "by": "player", "loudness": 1.0, "silent": false})
	ok(c.holes.size() == 1, "Ein Schuss hinterlässt ein Loch im Tuch")
	part.clear()
	ok(c.holes.is_empty() and c.force < 0.0 and part.save().is_empty(), "Neues Spiel: alles wieder auf Anfang")
	part.load_state(keep_state)
	ok(c.force >= 0.0, "Laden: die verstellte Markise ist wieder da")
	part.clear()


func _gitter(part: Node) -> void:
	hour(12.0)
	var front: Node = part._front
	ok(front != null and front.mover == part, "Die Ladenfront gibt ihre Gitter ab")
	var e: Dictionary = front._list.filter(func(q: Dictionary) -> bool: return q["kind_def"].get("open_on_holiday", false) == false and not part._sys.open_at(q["kind_def"], 10.0))[0]
	put((e["pos"] as Vector3) + Vector3(0, 0.3, 0) + Vector3(3, 0, 3))
	hour(12.0)
	await frames(40)
	var s: Dictionary = part.states[e["key"]]
	ok(s["open"] == 1.0 and front.part_of(e["key"], "gate") == null, "Offen: kein Gitter")
	var h := 12.0
	while part._sys.open_at(e["kind_def"], h - 12.0) and h < 26.0:
		h += 0.02
	hour(h - 0.4)
	await frames(40)
	hour(h - 0.22)
	await frames(40)
	hour(h - 0.02)
	await frames(60 * 12)
	print("  schließt um ", snappedf(h, 0.01), ", Stand davor ", s["open"])
	hour(h + 0.02)
	var seen: Array = []
	for i in 60 * 70:                         # so lange, weil jemand vor der Tür stehen kann: Dann wartet das Gitter
		await process_frame
		if i % 60 == 0:
			seen.append(snappedf(s["open"], 0.01))
		if i > 60 * 22 and s["open"] == 0.0:
			break
	ok(s["open"] == 0.0 and front.part_of(e["key"], "gate") != null, "Nach Ladenschluss ist es unten (%.2f, %d-mal stand jemand darunter)" % [s["open"], part.stats["blocked"]])
	ok(seen.filter(func(v: float) -> bool: return v > 0.0 and v < 1.0).size() >= 2, "Es fährt sichtbar herunter %s" % str(seen.filter(func(v: float) -> bool: return v < 1.0).slice(0, 8)))
	var node: MeshInstance3D = s["node"]
	ok(node.material_override == part._mat and part._mat.shader.code.contains("gitter.x"), "Eigener Shader hängt daran")
	var mid := node.global_transform * Vector3(node.get_aabb().get_center().x, 1.0, 0.24)
	var out := node.global_basis.z
	ev.send("weapon_fired", {"pos": mid + out * 5.0, "dir": -out, "weapon": "pistol", "by": "player"})
	ok(float(s["shake"]) > 0.005, "Ein Schuss lässt das Blech scheppern")
	await frames(120)
	ok(float(s["shake"]) < 0.001 and part.moving.is_empty(), "und es beruhigt sich wieder")
	ev.send("anprall", {"kind": "wall", "pos": mid, "dir": -out, "speed": 8.0, "by": "player"})
	ok(float(s["shake"]) > 0.005, "Ein Auto fährt dagegen: Es scheppert")
	await frames(150)
	s["open"] = 1.0
	s["goal"] = 0.0
	part.moving.append(s)
	put(node.global_transform * Vector3(node.get_aabb().get_center().x, 0.3, 0.5))
	main.player.global_position = node.global_transform * Vector3(node.get_aabb().get_center().x, 0.15, 0.3)
	var was: int = part.stats["blocked"]
	await frames(20)
	ok(part.stats["blocked"] > was, "Steht jemand darunter, wartet es")


func _quiet_crew() -> void:
	sys.part("helfer")._chore_t = 1e9
	sys.part("bewohner")._next = 1e9
	sys.part("tueren")._next = 1e9


func _helfer(part: Node) -> void:
	hour(12.0)
	_quiet_crew()
	var id := "bonnerstr-13-cafe"
	var p: Dictionary = part.places[id]
	var xf: Transform3D = p["xf"]
	put(xf * Vector3(0, 0.3, 7.0))
	await until(func() -> bool: return main.systems["shops"].room_ready(id) if main.systems["shops"].has_method("room_ready") else true, 12.0)
	await frames(30)
	ok(part.ask("sweep", id), "Jemand kommt zum Fegen")
	ok(await until(func() -> bool: return part.stats["came"] > 0, 12.0), "und steht vor der Tür")
	var ped: Variant = part.crew[0]["ped"] if not part.crew.is_empty() else null
	ok(ped != null and is_instance_valid(ped) and ped.has_meta("keep_live"), "Der Streamer lässt die Figur stehen")
	ok(await until(func() -> bool: return not part.heaps.is_empty() and float(part.heaps[0]["size"]) > 0.4, 45.0), "Ein Kehrhaufen liegt da (%s)" % [part.crew.map(func(c: Dictionary) -> Array: return [c["job"], c["steps"].size(), c["steps"][0].slice(0, 2) if not c["steps"].is_empty() else [], c["t"], c["ped"].state, xf.affine_inverse() * c["ped"].global_position, c["hand"].strokes, part.heaps])])
	ok(part.stats["err"] < 0.08, "Hände am Besen (Fehler %.3f m)" % part.stats["err"])
	if not part.heaps.is_empty():
		ev.on("kehrhaufen_zertreten", func(_d: Dictionary) -> void: got["heap"] = true)
		put((part.heaps[0]["node"] as Node3D).global_position + Vector3(0, 0.05, 0))
		await frames(30)
		ok(got.has("heap"), "Wer hineintritt, zerstreut ihn")
	part.clear()
	ok(part.crew.is_empty() and part.heaps.is_empty(), "Neues Spiel: niemand und nichts bleibt stehen")


func _auslagen(part: Node) -> void:
	_quiet_crew()
	var gate: Node = sys.part("gitter")
	var front: Node = gate._front
	hour(12.0)
	var es: Array = front._list.filter(func(q: Dictionary) -> bool: return part.has_method("_whole") and String(q["key"]).contains("severinstr-9"))
	ok(not es.is_empty(), "Laden mit Auslage gefunden")
	if es.is_empty():
		return
	var e: Dictionary = es[0]
	put((e["pos"] as Vector3) + Vector3(2.5, 0.3, 2.5))
	await frames(60)
	ok(part.want(e, true) or part.states.has(e["key"]), "Die Auslage gehört dem System")
	var s: Dictionary = part.states[e["key"]]
	ok(s["on"], "Mittags steht sie draußen")
	var h := 12.0
	while part._sys.open_at(e["kind_def"], B.GOODS_EARLY * (0.35 + 0.65 * sys.luck(e["key"], 21)) + h - 12.0) and h < 26.0:
		h += 0.02
	for k: float in [-0.6, -0.4, -0.2, -0.04]:
		hour(h + k)
		await frames(30)
	hour(h + 0.03)
	ok(await until(func() -> bool: return part.stats["in"] > 0, 60.0), "Abends kommt sie hinein (Schluss %.1f; getragen %d, still weggeräumt %d)" % [h, part.stats["in"], part.stats["snapped"]])
	hour(12.0)
	await frames(10)
	h = 12.0
	while part._sys.open_at(e["kind_def"], h - 12.0) and h > 4.0:
		h -= 0.02
	for k: float in [-0.5, -0.3, -0.1]:
		hour(h + k)
		await frames(30)
	hour(h + 0.06)
	ok(await until(func() -> bool: return part.stats["out"] > 0, 100.0), "Morgens geht sie hinaus (Öffnung %.1f, getragen %d)" % [h, part.stats["out"]])
	# Mitten in der Arbeit bricht der Umbau ab (Spieler fährt weg): Wer trägt, darf nicht auf freigegebene Ware zugreifen
	hour(12.0)
	await until(func() -> bool: return sys.part("helfer").crew.is_empty(), 60.0)        # sonst sind alle drei noch bei anderen Läden
	part._begin(s)
	front.update_all()
	var mine := func(c: Dictionary) -> bool: return c.get("piece") is Dictionary and (s["pieces"] as Array).has(c["piece"])
	var held: bool = await until(func() -> bool: return sys.part("helfer").crew.any(mine), 60.0)
	part._finish(s)
	await frames(240)
	ok(held and (s["pieces"] as Array).is_empty(), "Abbruch beim Tragen räumt auf (getragen: %s)" % held)
	# Am Vorzeige-Platz haben Auslagen eine neue Form (Auftrag 68): Getragen wird dieselbe, die dann dort steht
	hour(12.0)
	put(Vector3(-3, 0.3, 18))
	var pm: GDScript = load("res://scripts/platz/strasse/moebel.gd")
	var forms: Node3D = pm.new()                       # das System `platz` läuft in dieser Prüfung nicht mit, gebraucht werden nur seine Formen
	forms.apply(true)
	forms.finish()
	forms.free()
	await frames(60)
	var near: Array = part.states.values().filter(func(q: Dictionary) -> bool:
		return q["on"] and q["job"] == "" and not (q["solid"] as Array).is_empty() and pm._flat(q["e"]["pos"]) < 80.0)
	ok(not near.is_empty(), "Auslagen am Platz: %d" % near.size())
	var fresh := 0
	for q: Dictionary in near:
		part._begin(q)
		part._build(q)
		if q["pieces"].all(func(w: Dictionary) -> bool: return (w["node"] as Node).get_child_count() > 1 and (w["node"].get_child(0) as MeshInstance3D).layers == 0):
			fresh += 1
		part._finish(q)
	ok(fresh > 0, "davon %d in neuer Form getragen" % fresh)
	part.clear()


func _tische(part: Node) -> void:
	_quiet_crew()
	hour(13.0)
	ok(await until(func() -> bool: return not part.groups.is_empty(), 20.0), "Lokale mit Tischen: %d" % part.groups.size())
	var pieces := 0
	for g: Dictionary in part.groups:
		pieces += g["entries"].size()
	ok(pieces > 200, "%d Stücke zugeordnet" % pieces)
	var fits: Array = part.groups.filter(func(q: Dictionary) -> bool: return q["entries"].size() in range(3, 8) and sys.open_at(q["place"]["def"], 0.0) and not sys.open_at(q["place"]["def"], 10.9))
	var g: Dictionary = fits[0]
	put((g["place"]["xf"] as Transform3D) * Vector3(1.0, 0.3, 9.0))
	await frames(120)
	ok(g["entries"].all(func(e: Dictionary) -> bool: return not e.has("drin")), "Mittags steht alles draußen (%s)" % g["shop"])
	var h := 13.0
	while sys.open_at(g["place"]["def"], h - 13.0) and h < 27.0:
		h += 0.02
	ev.on("tische_geraeumt", func(d: Dictionary) -> void: got["tische"] = d["out"])
	var early: float = minf(B.TABLE_EARLY.x + B.TABLE_EARLY.y * g["entries"].size(), B.TABLE_EARLY.z)
	var from := 13.0
	while from < h - early - 0.15:
		from += 0.2
		hour(from)
		await frames(4)
	for k in 6:                                      # hier fängt es an, der Laden ist noch offen
		hour(h - early - 0.1 + 0.03 * k)
		await frames(20)
	await until(func() -> bool: return not g["on"], 10.0)
	ok(sys.open_at(g["place"]["def"], 0.0) and not g["on"], "Kurz vor Ladenschluss geht es los")
	ok(part.waiting(g["shop"]), "Das Rollgitter wartet darauf")
	part.stats["carried"] = 0
	var inside: bool = await until(func() -> bool: return g["entries"].all(func(e: Dictionary) -> bool: return e.has("drin")), 200.0)
	ok(inside and part.stats["carried"] > 2, "Jemand trägt alles hinein (%d getragen, %d draußen)" % [part.stats["carried"], g["entries"].filter(func(e: Dictionary) -> bool: return not e.has("drin")).size()])
	await frames(60)
	ok(got.get("tische") == false, "Ereignis gemeldet")
	ok(g["entries"].all(func(e: Dictionary) -> bool: return e["front"]["hidden"] and e["body"] == null), "Nichts bleibt als Bild oder Körper stehen")
	hour(5.0)
	await frames(20)
	ok(part.groups.all(func(q: Dictionary) -> bool: return part._left(q).is_empty()), "Um fünf ist nirgends mehr etwas draußen")
	var shade: Dictionary = {}
	for q: Dictionary in part.groups:
		if not q["parasols"].is_empty():
			shade = q
	put((shade["parasols"][0]["p"]["xf"] as Transform3D) * Vector3(2.5, 0.3, 2.5))
	ok(await until(func() -> bool: return is_instance_valid(shade["parasols"][0]["node"]) and shade["parasols"][0]["node"].fold == 1.0, 30.0), "Schirme sind nachts zugeklappt")
	hour(13.0)
	await frames(30)
	ok(part.groups.all(func(q: Dictionary) -> bool: return part._left(q).is_empty()) and shade["parasols"][0]["p"]["hidden"] == false, "Mittags steht alles wieder da")
	part.clear()
	ok(part.groups.is_empty(), "Aufgeräumt")


func _schilder(part: Node) -> void:
	_quiet_crew()
	hour(12.0)
	var id := "bonnerstr-13-cafe"
	put((sys.part("helfer").places[id]["xf"] as Transform3D) * Vector3(0, 0.3, 4.0))
	var close := func(q: Variant) -> bool: return is_instance_valid(q) and (q as Node3D).global_position.distance_to(main.player.global_position) < 8.0
	ok(await until(func() -> bool: return part.signs.values().any(close), 10.0), "Türschilder hängen (%d)" % part.signs.size())
	var all: Array = part.signs.values().filter(close)      # Schilder eines früheren Teils hängen womöglich noch weit weg
	if all.is_empty():
		return
	all.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(main.player.global_position) < b.global_position.distance_squared_to(main.player.global_position))
	var s: Object = all[0]
	var was: float = s.goal
	ev.on("tuerschild_gedreht", func(_d: Dictionary) -> void: got["sign"] = true)
	part.by_player(s)
	await frames(120)
	ok(is_instance_valid(s) and s.goal != was and absf(s.side - s.goal) < 0.01 and got.has("sign"), "Der Spieler dreht es um (%s)" % [[s.goal, s.side, s.wait, s.hired, got.has("sign"), s.shop] if is_instance_valid(s) else ["weg", main.player.global_position]])
	part.clear()


func _fenster(part: Node) -> void:
	_quiet_crew()
	var teile: Node = sys.part("teile")
	ok(await until(func() -> bool: return teile.ready_, 20.0), "Bauteile der Häuser gelesen")
	put(Vector3(-40, 0.3, -120))
	hour(8.5)
	await frames(40)
	var open: int = part.slots.values().filter(func(s: Object) -> bool: return s.cur[0] > 0.5).size()
	ok(open >= 3, "Morgens wird gelüftet (%d offen)" % open)
	hour(23.9)
	await frames(40)
	var shut: int = part.slots.values().filter(func(s: Object) -> bool: return s.cur[1] > 0.5).size()
	ok(shut >= 3 and part.mm.visible_instance_count > 0, "Nachts sind Rollläden unten (%d), gezeichnet %d" % [shut, part.mm.visible_instance_count])
	ok(part.slots.size() <= 160, "Obergrenze (%d)" % part.slots.size())
	var o: int = Array(teile.near("win", main.player.global_position, 30.0)).filter(func(q: int) -> bool: return teile.pos(q).y > 3.0)[0]
	part.hold(o, "open", 1.0, 3.0)
	await frames(20)
	ok(part.value(o, "open") > 0.1 and part.value(o, "open") < 1.0, "Ein Fenster geht sichtbar auf (%.2f)" % part.value(o, "open"))
	ok(part.startle(main.player.global_position, 40.0) > 3, "Ein Knall in der Nacht: Licht geht aus")
	part.clear()
	ev.send("stromausfall", {"pos": main.player.global_position, "radius": 60.0})
	await frames(90)
	var dark: int = part.slots.values().filter(func(s: Object) -> bool: return absf(s.cur[3] - 0.5) < 0.01).size()
	ok(dark > 20 and part.slots.size() <= 160, "Stromausfall: %d Fenster dunkel" % dark)
	part.clear()
	ok(part.slots.is_empty() or part.mm.visible_instance_count == 0, "Aufgeräumt")


func _bewohner(part: Node) -> void:
	_quiet_crew()
	var teile: Node = sys.part("teile")
	await until(func() -> bool: return teile.ready_, 20.0)
	put(Vector3(-40, 0.3, -120))
	hour(12.0)
	await frames(5)                                # der Zeitsprung räumt alle ab, erst danach rufen wir jemanden
	await until(func() -> bool: return part.pool.size() >= 4, 20.0)
	ok(part.pool.size() >= 4, "Vorrat an Figuren (%d)" % part.pool.size())
	for kind: String in ["win", "balkon"]:
		put(Vector3(-40, 0.3, -120) if kind == "win" else Vector3(-52, 0.3, -140))
		ok(part._someone(kind, 600), "Jemand kommt: " + kind)
		if part.live.is_empty():
			continue
		var a: Dictionary = part.live[-1]
		ok(await until(func() -> bool: return a["phase"] == "do" and float(a["t"]) > 1.2, 12.0), "tut etwas (%s)" % a["act"])
		await frames(30)
		ok(a["p"]["hand"].weight > 0.99 and a["p"]["hand"].err < 0.07, "Hände sitzen (%.3f m)" % a["p"]["hand"].err)
	# Die Grafikstufe fällt, während jemand dort steht: Niemand darf eingefroren stehen bleiben
	put(Vector3(-40, 0.3, -120))
	if part.live.is_empty():
		part._someone("win", 600)
	var level: int = B.PARTS["bewohner"]["level"]
	var lvl: GDScript = load("res://scripts/graphics_level.gd")
	var was_step: int = lvl.current.step
	for i in lvl.LADDER.size():
		if int(lvl.LADDER[i]["level"]) > level:
			lvl.current.step = i
			break
	await frames(3)
	ok(lvl.current.step != was_step and part.live.is_empty() and not part.appear("win", 0, "sill"), "Grafikstufe fällt: Keiner bleibt eingefroren stehen")
	lvl.current.step = was_step
	await until(func() -> bool: return part.pool.size() >= 3, 20.0)
	part._someone("win", 600)
	# Schuss: alle weg
	ev.send("weapon_fired", {"pos": main.player.global_position, "dir": Vector3.UP, "weapon": "pistol", "by": "player", "loudness": 1.0, "silent": false})
	ok(await until(func() -> bool: return part.live.is_empty(), 6.0), "Nach einem Schuss ist keiner mehr am Fenster")
	part._calm = 0.0
	put(Vector3(-40, 0.3, -120))
	for i in 4:
		part._horns.append(Time.get_ticks_msec() * 0.001 - 1.0)
	part._horns.pop_back()
	ev.send("horn", {"pos": main.player.global_position, "dir": Vector3.FORWARD, "hl": 2.0, "hw": 1.0, "speed": 0.0, "who": "player", "id": 0})
	ok(part.live.any(func(q: Dictionary) -> bool: return q["act"] == "sill_scold"), "Viermal hupen: Oben schimpft jemand")
	part.clear()
	await until(func() -> bool: return part.pool.size() >= 2, 8.0)
	part._on_glass({"pos": main.player.global_position + Vector3(0, 1, 0), "source": "throw", "claimed": true})
	await frames(3)
	ok(part.live.any(func(q: Dictionary) -> bool: return q["act"] == "sill_scold"), "Stein in die Scheibe: Oben beschwert sich jemand")
	part.clear()
	await until(func() -> bool: return part.pool.size() >= 2, 8.0)
	part.stats["poured"] = 0
	ok(part.summon(main.player.global_position, 16.0, "pour", {"sec": 3.4}) and await until(func() -> bool: return part.stats["poured"] > 0, 15.0), "Der Eimer Wasser kommt")
	part.clear()
	await until(func() -> bool: return part.pool.size() >= 2, 8.0)
	# getroffen
	if part._someone("win", 600):
		var b: Dictionary = part.live[-1]
		await until(func() -> bool: return b["phase"] == "do", 12.0)
		b["p"]["body"].struck.emit({"killed": true, "damage": 100.0, "zone": "torso", "shooter": null, "dir": Vector3.BACK})
		await frames(30)
		ok(b["phase"] == "dead", "Wer oben erschossen wird, hängt über der Bank")
	part.clear()
	ok(part.live.is_empty() and part.pool.all(func(p: Dictionary) -> bool: return not p["busy"] and not p["state"]["dead"] and not p["fig"].visible), "Aufgeräumt, die Figuren warten im Vorrat")


func _technik(part: Node) -> void:
	_quiet_crew()
	var teile: Node = sys.part("teile")
	await until(func() -> bool: return teile.ready_, 20.0)
	var o: int = -1
	for n in teile.count:
		var i: int = n * 11
		if teile.name_of(i) == "klima" and teile.pos(i).y < 8.0:
			o = i
			break
	put((teile.xf(o) as Transform3D) * Vector3(0, -teile.pos(o).y + 0.4, 5.0))
	hour(14.0)
	ok(await until(func() -> bool: return part.stats["fans"] > 0, 6.0), "Lüfter in der Nähe: %d" % part.stats["fans"])
	var f: Dictionary = part._fans[0] if not part._fans.is_empty() else {}
	ok(part._fans.any(func(q: Dictionary) -> bool: return q["speed"] > 1.0) or not f.is_empty(), "drehen sich")
	var ids: Array = sys.part("helfer").places.keys().filter(func(k: String) -> bool:
		var d: Dictionary = sys.part("helfer").places[k]["def"]
		return B.NEON_WORDS.has(sys.part("helfer").places[k]["kind"]) and sys.luck(k, 71) <= B.NEON_SHARE and sys.open_at(d, 9.5))
	ok(ids.size() > 8, "%d Läden mit Leuchtreklame" % ids.size())
	hour(21.5)
	put((sys.part("helfer").places[ids[0]]["xf"] as Transform3D) * Vector3(0, 0.3, 5.0))
	ok(await until(func() -> bool: return part._neon.any(func(n: Dictionary) -> bool:
		return n["on"] and (n["node"] as Node3D).global_position.distance_to(main.player.global_position) < 20.0), 12.0), "Abends leuchtet sie")
	ev.send("stromausfall", {"pos": main.player.global_position, "radius": 60.0})
	await frames(10)
	var close: Array = part._neon.filter(func(n: Dictionary) -> bool: return (n["node"] as Node3D).global_position.distance_to(main.player.global_position) < 58.0)
	ok(not close.is_empty() and close.all(func(n: Dictionary) -> bool: return not n["on"]), "Stromausfall: Die Reklame ist aus")
	part.clear()
	ok(part._neon.is_empty(), "Aufgeräumt")


func _tueren(part: Node) -> void:
	_quiet_crew()
	var teile: Node = sys.part("teile")
	await until(func() -> bool: return teile.ready_, 20.0)
	hour(12.0)
	var done := {"in": false, "out": false}
	for spot: Vector3 in [Vector3(-40, 0.3, -120), Vector3(-150, 0.3, 160), Vector3(60, 0.3, 200)]:
		put(spot)
		await frames(90)
		for way: String in ["out", "in"]:
			if done[way] or not part._somebody(way, 4.0):
				continue
			var t: Dictionary = part.trips[-1]
			var was: int = part.stats[way]
			done[way] = await until(func() -> bool: return part.stats[way] > was, 25.0)
			print("  ", way, " bei ", teile.pos(t["o"]).snapped(Vector3.ONE * 0.1), " Phase ", t["phase"], " ", snappedf(t["t"], 0.1), " s")
			if way == "out" and is_instance_valid(t["ped"]):
				var at: Vector3 = (t["ped"] as Node3D).global_position
				ok(at.y > -0.3 and at.y < 0.8 and (teile.xf(t["o"]) as Transform3D).affine_inverse().basis.determinant() > 0.0, "steht auf dem Gehweg (%.2f)" % at.y)
	ok(done["out"], "Jemand tritt aus dem Haus")
	ok(done["in"], "Jemand kommt nach Hause")
	ok(await until(func() -> bool: return part.doors.is_empty(), 12.0), "Die Türen fallen wieder zu")
	var me: Vector3 = main.player.global_position
	var near: PackedInt32Array = teile.near("tuer", me, 60.0)
	put((teile.xf(near[0]) as Transform3D) * Vector3(0, 0.3, 1.6))
	await frames(60)
	ok(not part._knocks.is_empty(), "Man kann klopfen")
	part.knock(near[0])
	ok(part.stats["knocks"] == 1, "geklopft")
	part.clear()
	ok(part.doors.is_empty() and part.trips.is_empty(), "Aufgeräumt")
