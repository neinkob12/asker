extends SceneTree
## „Wo kann man gegenfahren, und wie reagiert das?“ (Auftrag 69, docs/anprall.md)
##   godot --headless --path godot --fixed-fps 60 --script tools/check_anprall.gd -- [--nur=tabelle,wand,baum,auto,strasse,scheibe,trupp] [--schreiben]
##   tabelle  jedes Ding der Welt hat eine Zeile in `AnprallTable`, und docs/anprall.md zeigt genau diese Tabelle (`--schreiben` erneuert sie)
##   die anderen Teile fahren in der echten Stadt dagegen. Ausgang 1 bei Fehlern.

const DOC := "res://docs/anprall.md"
const FROM := "<!-- Tabelle Anfang, aus check_anprall -- --schreiben -->"
const TO := "<!-- Tabelle Ende -->"
var opts := {}
var checks := 0
var fails := 0
var main: Node
var sys: Node
var car: Node


func ok(good: bool, text: String) -> void:
	checks += 1
	if not good:
		fails += 1
	print("  %s %s" % ["OK    " if good else "FEHLER", text])


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var parts := String(opts.get("nur", "tabelle,wand,baum,auto,strasse,scheibe,trupp")).split(",")
	if "tabelle" in parts:
		_table()
	var rest := Array(parts).filter(func(p: String) -> bool: return p != "tabelle")
	if not rest.is_empty():
		await _start()
		for p: String in rest:
			print("— ", p)
			await call("_" + p)
		_budget()
	print("\n%d Prüfungen, %d Fehler" % [checks, fails])
	quit(1 if fails > 0 else 0)


# ------------------------------------------------------------------------------------------------------ Tabelle

func kinds() -> Dictionary:
	var out := {}
	var placement: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_placement()))
	for p: Dictionary in placement["props"]:
		out[p["model"]] = "placement.props"
	for k: String in placement["shopfront"]["kinds"]:
		out[k] = "shopfront"
	for list: Array in [[load("res://scripts/finds/finds_chunks.gd").SOLID, "finds SOLID"], [load("res://scripts/finds/finds_chunks.gd").KNOCK, "finds KNOCK"], [load("res://scripts/finds/finds_chunks.gd").TWO, "finds TWO"],
			[load("res://scripts/balance.gd").PROP_SPECS, "PROP_SPECS"], [load("res://scripts/obstacles/obstacles_balance.gd").STANDS, "STANDS"], [load("res://scripts/obstacles/obstacles_balance.gd").BREAK, "BREAK"],
			[load("res://scripts/two_wheeler.gd").SPECS, "TwoWheeler.SPECS"]]:
		for k: String in list[0]:
			out[k] = list[1]
	for m in ["bench_grid", "bench_grid_red", "litter_park", "parasol"]:
		out[m] = "Parkbänke, Eimer, Schirme"
	return out


func _placement() -> String:
	return "res://assets/world/placement.json" if FileAccess.file_exists("res://assets/world/placement.json") else "res://data/placement.json"


func _table() -> void:
	print("— tabelle")
	var T: GDScript = load("res://scripts/anprall/anprall_table.gd")
	var found := kinds()
	var missing := found.keys().filter(func(k: String) -> bool: return (T.call("row", k) as Array).is_empty())
	ok(missing.is_empty(), "%d Arten aus den Daten, ohne Zeile: %s" % [found.size(), missing])
	var all := {}
	for k: String in T.ROWS.keys() + T.STANDS.keys() + T.TWO.keys() + T.FRONT_FLAT:
		all[k] = true
	var bad := all.keys().filter(func(k: String) -> bool:
		var r: Array = T.call("row", k)
		return not T.GROUPS.has(r[1]) or (T.call("cells", k) as Array).size() != 7 or (T.call("cells", k) as Array).any(func(c: String) -> bool: return c.strip_edges() == ""))
	ok(bad.is_empty(), "jede Zeile hat sieben Antworten: %s" % [bad])
	var BREAK: Dictionary = load("res://scripts/obstacles/obstacles_balance.gd").BREAK
	var odd := BREAK.keys().filter(func(k: String) -> bool: return not (T.call("row", k) as Array)[1] in ["mast", "schrauben", "weich"])
	ok(odd.is_empty(), "was in BREAK nachgibt, steht auch so in der Tabelle: %s" % [odd])
	var solid := all.keys().filter(func(k: String) -> bool: return (T.call("row", k) as Array)[1] in ["mast", "schrauben"] and not BREAK.has(k))
	ok(solid.is_empty(), "was laut Tabelle nachgibt, kann es auch: %s" % [solid])
	var text := _markdown(T, all.keys())
	var doc := FileAccess.get_file_as_string(DOC) if FileAccess.file_exists(DOC) else FROM + "\n" + TO + "\n"
	var a := doc.find(FROM)
	var b := doc.find(TO)
	if a < 0 or b < 0:
		ok(false, "docs/anprall.md hat keine Marken für die Tabelle")
		return
	if opts.has("schreiben"):
		var f := FileAccess.open(DOC, FileAccess.WRITE)
		f.store_string(doc.left(a + FROM.length()) + "\n" + text + doc.substr(b))
		f.close()
		print("  docs/anprall.md geschrieben")
	else:
		ok(doc.substr(a + FROM.length() + 1, b - a - FROM.length() - 1) == text, "docs/anprall.md zeigt den Stand der Daten (sonst `--schreiben`)")


func _markdown(T: GDScript, list: Array) -> String:
	var out := "| Ding | " + " | ".join(PackedStringArray(T.COLUMNS)) + " |\n|" + "---|".repeat(8) + "\n"
	var same := {}                                 # gleiche Antworten stehen in einer Zeile
	var order: Array = []
	for k: String in list:
		var key := " | ".join(PackedStringArray(T.call("cells", k)))
		if not same.has(key):
			same[key] = []
			order.append(key)
		var title := String((T.call("row", k) as Array)[0])
		if not title in same[key]:
			same[key].append(title)
	for key: String in order:
		out += "| %s | %s |\n" % [", ".join(PackedStringArray(same[key])), key]
	return out


# ------------------------------------------------------------------------------------------------------ In der Stadt

func _start() -> void:
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_anprall_%s.json" % String(opts.get("nur", "alle")).replace(",", "_")
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "crime,impact,finds,obstacles,carfire,details,feel,wanted,anprall", "nocustomers": "1", "nopatrol": "1", "new": "1", "hour": "12", "stern": "0"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	main.day_night.running = false
	main.systems["finds"].finish_setup()
	for p in get_nodes_in_group("pedestrians"):
		p.queue_free()
	await frames(20)
	sys = main.systems.get("anprall")
	ok(sys != null and sys.parts.size() == 7, "System läuft mit allen Teilen")


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func ground(p: Vector3) -> float:
	var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.4, 0), p + Vector3(0, -1.5, 0), 1))
	return (hit["position"] as Vector3).y if not hit.is_empty() else -9.0


func go(at: Vector3) -> void:
	main.player.global_position = at + Vector3(0, 0.4, 0)
	await frames(30)


## Steht auf den letzten `run` m vor `at` (aus Richtung −d) nichts, und ist der Boden eben? Der Streifen ist so breit wie der Wagen.
func clear_run(at: Vector3, d: Vector3, run: float, stop := 1.2) -> bool:
	var side := d.cross(Vector3.UP)
	for off in [-1.05, -0.5, 0.0, 0.5, 1.05]:
		for h in [0.4, 1.0]:
			var q := PhysicsRayQueryParameters3D.create(at - d * (run + 5.0) + side * off + Vector3(0, h, 0), at - d * stop + side * off + Vector3(0, h, 0), 1 | 4 | 32)
			q.hit_from_inside = true
			if not root.world_3d.direct_space_state.intersect_ray(q).is_empty():
				return false
	var ys := [0.0, 0.3, 0.6, 1.0].map(func(k: float) -> float: return ground(at - d * (1.5 + run * k)))
	return ys.min() > -0.1 and ys.max() - ys.min() < 0.2


func drive(at: Vector3, d: Vector3, speed: float, run: float, time := 150) -> void:
	drop_car()
	var from := at - d * (run + 2.2)
	from.y = ground(from) + 0.05
	car = main.spawn_vehicle("van", Color(0.75, 0.1, 0.1), Transform3D(Basis.looking_at(d, Vector3.UP), from))
	await frames(2)
	main.enter_vehicle(car)
	await frames(15)
	car.linear_velocity = d * speed
	for i in time:
		await physics_frame
		car.test_input = Vector2(1.0 if car.forward_speed() < speed and i < 80 else 0.0, 0.0)


func drop_car() -> void:
	if main.current_vehicle != null:
		main.exit_vehicle()
	if car != null and is_instance_valid(car):
		main.vehicles.remove_child(car)
		car.queue_free()
	car = null


## Orte mit freier Anfahrt: [Ort, Richtung] aus einer Liste von Orten, nahe der Mitte zuerst
func spots(list: Array, run: float, want: int, stop := 1.2, dirs := 16) -> Array:
	list = list.duplicate()
	list.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.length() < b.length())
	var out: Array = []
	for at: Vector3 in list.slice(0, 90):
		if at.distance_to(main.player.global_position) > 40.0:
			await go(at + Vector3(0, 0.2, 0))
		for k in dirs:
			var d := Vector3(sin(TAU * k / dirs), 0, cos(TAU * k / dirs))
			if clear_run(at, d, run, stop):
				out.append([at, d])
				break
		if out.size() >= want:
			break
	return out


func _wand() -> void:
	var walls: Node = sys.parts["walls"]
	var list: Array = []
	for w: Dictionary in main.world.placement["shop_slots"]:                  # Hausecken neben den Läden: quer aus der Straße auf die Wand
		var n := Vector3(w["n"][0], 0, -float(w["n"][1]))
		list.append([Vector3(w["x"], 0.14, -float(w["y"])), n])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0].length() < b[0].length())
	var found: Array = []
	for e: Array in list:
		if found.size() >= 3:
			break
		var n: Vector3 = e[1]
		var side := n.cross(Vector3.UP)
		if e[0].distance_to(main.player.global_position) > 40.0:
			await go(e[0] + n * 6.0)
		for off in [-9.0, -7.0, 7.0, 9.0]:
			var from: Vector3 = e[0] + side * off + n * 5.0 + Vector3(0, 0.9, 0)
			var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - n * 7.0, 1))
			if hit.is_empty() or (hit["normal"] as Vector3).dot(n) < 0.99 or load("res://scripts/weapons/shot_surface.gd").of(hit) != "stone":
				continue
			var at := Vector3(hit["position"].x, 0.14, hit["position"].z)
			if clear_run(at, -n, 5.0):
				found.append([at, -n])
				break
	ok(found.size() >= 1, "Hauswände mit freier Anfahrt: %d" % found.size())
	for i in found.size():
		var speed: float = [6.0, 13.0, 9.0][i]
		var marks: int = sys.fx.marks()
		var holes: int = walls.stats["holes"]
		await go(found[i][0] - found[i][1] * 5.0)
		await drive(found[i][0], found[i][1], speed, 4.5, 70)
		ok(sys.fx.marks() > marks, "%d km/h gegen die Hauswand: %d Spuren, Wagen steht (%.1f m/s), Schaden %.0f" % [speed * 3.6, sys.fx.marks() - marks, car.linear_velocity.length(), car.damage])
		if speed > 12.0:
			ok(walls.stats["holes"] > holes, "bei %d km/h liegen die Ziegel frei" % (speed * 3.6))
	drop_car()
	# Entlangschrammen, gerechnet statt gefahren: Der Teil bekommt Berührungen, wie die Physik sie meldet
	if not found.is_empty():
		var at: Vector3 = found[0][0]
		var n: Vector3 = -found[0][1]
		var dummy: Node = main.spawn_vehicle("van", Color(0.1, 0.3, 0.8), Transform3D(Basis.IDENTITY, at + n * 6.0))
		var s := {"slide": {}}
		var t := n.cross(Vector3.UP)
		for i in 40:
			walls._slide(s, at + t * i * 0.12 + Vector3(0, 0.6, 0), n, t * 7.0, dummy, 1.0 / 60.0)
		var slide: Dictionary = s["slide"]
		ok(walls.stats["slides"] >= 1 and not slide.is_empty() or walls.stats["slides"] >= 2, "Schrammen an der Wand: Streifen %d, Länge %.1f m" % [walls.stats["slides"], (slide["a"] as Decal).size.x if not slide.is_empty() else 4.5])
		dummy.queue_free()


func _baum() -> void:
	var trees: Node = sys.parts["trees"]
	var all: Array = []
	for c: Array in trees._cells.values():
		all.append_array(c)
	for thin: bool in [false, true]:
		var list := all.filter(func(t: Dictionary) -> bool: return trees.thin(t) == thin).map(func(t: Dictionary) -> Vector3: return t["pos"])
		var at: Array = await spots(list, 7.0, 1)
		if at.is_empty():
			ok(false, "Baum (%s) mit freier Anfahrt" % ("dünn" if thin else "dick"))
			continue
		var felled: int = trees.stats["felled"]
		var shaken: int = trees.stats["shaken"]
		await go(at[0][0] - at[0][1] * 9.0)
		await drive(at[0][0], at[0][1], 12.0, 6.5, 130)
		var past: float = (car.global_position - at[0][0]).dot(at[0][1])
		if thin:
			ok(trees.stats["felled"] == felled + 1, "dünner Baum bricht bei 43 km/h (Wagen %.1f m dahinter)" % past)
			ok(past > 0.5, "der Wagen fährt über den Stumpf weiter")
			if not trees.fallen.is_empty():
				ok(trees.fallen[-1]["done"], "er liegt am Boden (%.0f°)" % rad_to_deg(trees.fallen[-1]["a"]))
			var crew: Node = sys.parts["crew"]
			ok(crew.cases.any(func(c: Dictionary) -> bool: return c["kind"] == "tree"), "der Bautrupp weiß davon")
			for c: Dictionary in crew.cases.duplicate():
				crew._finish(c)
			ok(trees.fallen.is_empty() and trees._young.size() >= 1, "am nächsten Morgen steht ein junger Baum an Pfählen")
		else:
			ok(trees.stats["felled"] == felled and past < 0.0, "dicker Baum hält (Wagen %.1f m davor)" % -past)
			ok(trees.stats["shaken"] > shaken and trees.stats["branches"] > 0, "Krone schwankt, %d Äste fallen, Blätter am Boden: %d" % [trees.stats["branches"], sys.fx._lying.visible_instance_count])
		drop_car()
	# Hecke
	var bushes: Node = sys.parts["bushes"]
	var b: Dictionary = bushes._list.filter(func(e: Dictionary) -> bool: return not e["ivy"])[0]
	await go(b["pos"] + Vector3(4, 0, 0))
	await frames(40)
	bushes.press(b, 6.0)
	await frames(30)
	ok((DisplayServer.get_name() == "headless" or not (bushes.pressed[b["i"]]["parts"] as Array).is_empty()) and float(bushes.pressed[b["i"]]["low"]) < 0.5, "Busch liegt platt (%.2f)" % float(bushes.pressed[b["i"]]["low"]))


func _auto() -> void:
	var alarm: Node = sys.parts["alarm"]
	var list: Array = main.world.parked.filter(func(b: Node3D) -> bool: return is_instance_valid(b) and alarm._dice(b.global_position, 1) < 0.7 and alarm._dice(b.global_position, 4) <= 0.55).map(func(b: Node3D) -> Vector3: return b.global_position + Vector3(0, 0.02, 0))
	var at: Array = await spots(list, 6.0, 2, 3.2, 24)
	ok(at.size() >= 1, "parkende Autos mit freier Anfahrt: %d" % at.size())
	for i in at.size():
		var speed: float = [4.6, 12.0][i]
		var before: int = alarm.stats["alarms"]
		var shoved: int = alarm.stats["shoved"]
		await go(at[i][0] - at[i][1] * 7.0)
		await drive(at[i][0], at[i][1], speed, 5.5, 110)
		ok(alarm.stats["alarms"] > before, "%d km/h: Alarm geht an" % (speed * 3.6))
		if speed > 8.0:
			ok(alarm.stats["shoved"] > shoved and not alarm.shoved.is_empty(), "das geparkte Auto ist weggerutscht (%.1f m)" % ((alarm.shoved[-1] as Node3D).global_position.distance_to(at[i][0]) if not alarm.shoved.is_empty() else 0.0))
	drop_car()
	if at.is_empty():
		return
	alarm.clear()
	var body: Node3D = null
	for b: Node3D in main.world.parked:
		if is_instance_valid(b) and b.global_position.distance_to(at[0][0]) < 60.0 and (body == null or b.global_position.distance_to(at[0][0]) < body.global_position.distance_to(at[0][0])):
			body = b
	await go(body.global_position + body.global_transform.basis.x * 3.0)
	alarm.ring(body, String((body.get_meta("parked_car") as Dictionary)["model"]), body.global_position, true)
	alarm.alarms[0]["called"] = false
	var n := 0
	while alarm.stats["chirps"] == 0 and n < 3000:
		await physics_frame
		n += 1
	ok(alarm.stats["owners"] >= 1 and alarm.stats["chirps"] >= 1, "der Besitzer kommt und schaltet ab nach %.0f s" % (n / 60.0))
	await frames(150)
	ok(alarm.alarms.is_empty(), "Alarm ist aus")
	alarm._on_blast({"pos": body.global_position, "blast": 1.0})
	ok(alarm.alarms.size() >= 2 and alarm.alarms.size() <= 5, "nach einer Explosion heulen %d Autos" % alarm.alarms.size())
	alarm.clear()


func _strasse() -> void:
	var ob: Node = main.systems["obstacles"]
	var street: Node = sys.parts["street"]
	for kind: String in ["ticket", "cabinet", "bench", "planterbox", "glasscont", "bollard", "bikestand"]:
		var at := Vector3.INF
		for p: Dictionary in main.world.placement["props"]:
			if p["model"] == kind:
				at = Vector3(p["x"], float(p.get("h", 0.14)), -float(p["y"]))
				break
		await go(at + Vector3(3, 0, 3))
		var pole: Dictionary = ob.masts.pole_at(at, 0.3)
		if pole.is_empty():
			ok(false, "%s ist als Mast gemeldet" % kind)
			continue
		var was: Dictionary = street.stats.duplicate()
		ob.masts.break_pole(pole, Vector3(12, 0, 0))
		await frames(60)
		var extra := ""
		match kind:
			"ticket":
				ok(street.stats["coins"] > was["coins"], "Parkautomat: %d Münzen auf dem Gehweg" % (street.stats["coins"] - was["coins"]))
			"cabinet":
				ok(int(main.systems["details"].parts["street"].stats["blackouts"]) >= 1, "Schaltkasten: die Laternen gehen aus")
			"bench":
				ok(load("res://scripts/seats.gd").list.any(func(s: Dictionary) -> bool: return s.has("gone")), "Bank: niemand setzt sich mehr dorthin")
		var body: Variant = ob.masts.broken[-1]["body"] if not ob.masts.broken.is_empty() else null
		ok(pole["down"] and body != null and (body as Node3D).global_position.distance_to(at) > 0.3, "%s abgerissen, liegt %.1f m weiter%s" % [kind, (body as Node3D).global_position.distance_to(at) if body != null else -1.0, extra])
	var crew: Node = sys.parts["crew"]
	ok(crew.cases.size() >= 5, "%d Fälle für den Bautrupp" % crew.cases.size())
	for c: Dictionary in crew.cases.duplicate():
		crew._finish(c)
	ok(ob.masts.broken.is_empty() and not load("res://scripts/seats.gd").list.any(func(s: Dictionary) -> bool: return s.has("gone")), "danach steht alles wieder")
	var home := Vector3.INF
	for p: Dictionary in main.world.placement["props"]:
		if p["model"] == "bollard":
			home = Vector3(p["x"], 0.14, -float(p["y"]))
			break
	await go(home + Vector3(6, 0, 0))
	root.get_node("Events").send("vehicle_blast", {"vehicle": null, "pos": home + Vector3(1.0, 0.5, 0), "blast": 1.0, "box": AABB(home, Vector3.ZERO)})
	await frames(5)
	ok(ob.masts.broken.size() + ob.masts.bent.size() >= 1, "Explosion: %d abgerissen, %d verbogen" % [ob.masts.broken.size(), ob.masts.bent.size()])


func _scheibe() -> void:
	var sh: Node = sys.parts["shelter"]
	ok(sh.panes.size() >= 8, "Wartehäuschen: %d Scheiben" % sh.panes.size())
	if sh.panes.is_empty():
		return
	var p: Dictionary = sh.panes[0]
	await go(p["mid"] + p["n"] * 3.0)
	await frames(30)
	var tris: int = sh._glass.mesh.get_faces().size()
	var g := {"pos": p["mid"] + p["n"] * 0.02, "dir": -p["n"], "source": "shot", "claimed": false}
	root.get_node("Events").send("glass_hit", g)
	ok(p["broken"] and g["claimed"] and sh._glass.mesh.get_faces().size() < tris, "Schuss: die Scheibe ist weg, die anderen stehen (%d von %d Ecken)" % [sh._glass.mesh.get_faces().size(), tris])
	var q: Dictionary = sh.panes[1]
	var v: Node = main.spawn_vehicle("van", Color.WHITE, Transform3D(Basis.IDENTITY, q["mid"] - Vector3(0, 1.0, 0)))
	v.linear_velocity = Vector3(3, 0, 0)
	v.global_position = q["mid"] - Vector3(0, 0.9, 0)
	sh.step(0.016, [v])
	ok(q["broken"], "ein Auto fährt hindurch, sie zerspringt")
	v.queue_free()
	await frames(3)
	sh.clear()
	ok(sh._glass.mesh.get_faces().size() == tris, "neues Spiel: alle Scheiben wieder da")


func _trupp() -> void:
	var crew: Node = sys.parts["crew"]
	main.systems["obstacles"].masts.mend_all()          # Reste der Explosion aus dem Teil davor
	crew.clear()
	var at := Vector3.INF
	for p: Dictionary in main.world.placement["props"]:
		if p["model"] == "bollard" and absf(float(p["x"])) < 200.0:
			at = Vector3(p["x"], 0.14, -float(p["y"]))
			break
	await go(at + Vector3(4, 0, 0))
	var pole: Dictionary = main.systems["obstacles"].masts.pole_at(at)
	main.systems["obstacles"].masts.break_pole(pole, Vector3(16, 0, 0))
	await frames(5)
	ok(crew.cases.size() == 1 and crew.cases[0]["kind"] == "bollard", "Fall gemeldet: %s" % [crew.cases.map(func(c: Dictionary) -> String: return c["kind"])])
	crew.cases[0]["t"] = 100.0
	await frames(120)
	ok((crew.cases[0]["site"] as Dictionary).is_empty(), "solange du danebenstehst, entsteht nichts vor deinen Augen (%.1f m)" % main.player.global_position.distance_to(at))
	var map: RID = root.world_3d.navigation_map
	var far: Vector3 = load("res://scripts/nav_points.gd").random_point_near(map, at, 45.0, 70.0)
	await go(far)
	main.player.look_at(far * 2.0 - at, Vector3.UP)
	var n := 0
	while (crew.cases[0]["site"] as Dictionary).is_empty() and n < 300:
		await physics_frame
		n += 1
	await frames(150)                                 # die Arbeiter kommen einzeln, im Abstand von einer halben Sekunde
	var site: Dictionary = crew.cases[0]["site"]
	ok(not site.is_empty() and (site["cones"] as Array).size() == 4, "Hütchen und Band stehen (%d Hütchen)" % (site.get("cones", []) as Array).size())
	ok((site.get("peds", []) as Array).size() == 2, "zwei Arbeiter")
	if not site.is_empty():
		main.player.global_position = at + Vector3(0.5, 0.3, 0)
		await frames(5)
		ok(crew.stats["torn"] == 1, "durchgelaufen: das Band ist ab")
	await go(far)
	main.player.look_at(far * 2.0 - at, Vector3.UP)
	main.day_night.advance_hours(20.0)
	await frames(90)
	ok(crew.cases.is_empty() and not pole["down"], "am nächsten Morgen ist alles geflickt")
	ok(get_nodes_in_group("physprops").filter(func(b: Node) -> bool: return b.get("kind") == "cone" and b.get_parent() == crew).is_empty(), "die Hütchen sind weg")


func _budget() -> void:
	var sum := 0.0
	var worst := 0.0
	for k: String in sys.cost:
		sum += float(sys.cost[k])
		worst = maxf(worst, float(sys.peak[k]))
	print("  Zeit je Bild: Mittel %.0f µs, Spitze %.0f µs  %s" % [sum, worst, sys.peak])
	ok(sum < 400.0, "unter 0,4 ms im Mittel")
