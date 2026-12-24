extends SceneTree
## Prüfung von Auftrag 67 (docs/details.md): brechende Scheiben, Hydrant, Laternen. Läuft ohne Bild mit --fixed-fps 60:
##   godot --headless --path godot --fixed-fps 60 --script tools/check_details.gd -- [--nur=glas,strom,luft,autos]

const D := 1.0 / 60.0

var fails := 0
var checks := 0
var main: Node
var gs: Node
var ev: Node
var sent := {}


func ok(v: bool, what: String) -> void:
	checks += 1
	if not v:
		fails += 1
	print(("  ok   " if v else "  FEHLT ") + what)


## Wartet `n` Sechzigstel Spielzeit, gleich wie viele Bilder das sind: Ohne `--fixed-fps` und unter Last dauert ein Bild mal kürzer, mal länger,
## und die Physik hinkt der Bildzeit hinterher. Weiter geht es erst, wenn beide so weit sind.
func frames(n: int) -> void:
	var goal := Engine.get_physics_frames() + n
	var run := 0.0
	while run < n / 60.0 - 0.0001 or Engine.get_physics_frames() < goal:
		await process_frame
		run += root.get_process_delta_time()


func _count(kind: String) -> Callable:
	return func(d: Dictionary) -> void:
		if not sent.has(kind):
			sent[kind] = []
		(sent[kind] as Array).append(d)


func _initialize() -> void:
	var only := "glas,strom,luft,autos"
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--nur="):
			only = String(a).substr(6)
	gs = root.get_node("GameState")
	ev = root.get_node("Events")
	gs.save_path = "user://check_details_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "details,shops,crime,obstacles,traffic", "new": "1", "hour": "12", "nocustomers": "1"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	for k: String in ["crime", "alarm"]:
		ev.on(k, _count(k))
	var sys: Node = main.systems["details"]
	if only.contains("glas"):
		await _glass(sys.parts["glass"])
		_gate(sys.parts["glass"])
	if only.contains("strom") and sys.parts.has("street"):
		await call("_street", sys.parts["street"])
	if only.contains("luft"):
		await _air(sys)
	if only.contains("autos"):
		await _cars(sys)
	for k: String in sys.cost:
		print("  Kosten %s: %.0f µs im Mittel, höchstens %.0f µs" % [k, sys.cost[k], sys.peak[k]])
	print("details: %d Prüfungen, %d Fehler" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _hour(h: float) -> void:
	main.day_night.running = false
	main.day_night.hour = h
	main.day_night.target_hour = h
	gs.hour = h


func _shot(from: Vector3, to: Vector3, weapon := "pistol") -> Dictionary:
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var dir := (to - from).normalized()
	var gun: Variant = load("res://scripts/weapons/shot.gd")
	var hit: Dictionary = gun.cast(space, from, dir, from.distance_to(to) + 3.0, [main.player.get_rid()])
	var def := WeaponDefs.get_def(weapon)
	return gun.apply(hit, dir, def, from, null) if not hit.is_empty() else {"kind": "none"}


func _glass(g: Node) -> void:
	print("Scheiben")
	var fronts: Node = get_first_node_in_group("shop_fronts")
	var it: Dictionary = {}
	for x: Dictionary in fronts.get("items"):
		if RoomPlan.of(String(x["key"])).is_empty() or x["goods"] != null:
			continue
		if it.is_empty() or Vector2(x["x"], x["z"]).length() < Vector2(it["x"], it["z"]).length():
			it = x
	print("  echter Laden: ", it["key"])
	var cells: Array = g.panes_of(it).filter(func(p: Dictionary) -> bool: return (p["c"] as Vector3).y < 2.0)
	ok(cells.size() >= 1, "Front hat Scheibenfelder (%d)" % cells.size())
	var p: Dictionary = cells[0]
	var out: Vector3 = g._out(p)
	var c: Vector3 = p["c"]
	main.player.global_position = Vector3(c.x, 0.2, c.z) + out * 5.0
	await frames(240)                    # der Raum baut sich auf
	var mat: ShaderMaterial = Mats.shop_front_mesh()
	ok(int(mat.get_shader_parameter("bruch_zahl") if mat.get_shader_parameter("bruch_zahl") != null else 0) == 0, "ohne Schaden steht nichts im Shader")
	# Schuss
	seed(1)
	g._rng.seed = 3
	var r := _shot(c + out * 4.0 + Vector3(0, 0.2, 0), c + Vector3(0.1, 0.1, 0))
	await frames(3)
	ok(String(r.get("surface", "")) == "glass", "Schuss auf die Scheibe trifft Glas (%s)" % r.get("surface", "nichts"))
	ok(g.panes.size() == 1, "genau eine Scheibe ist kaputt (%d)" % g.panes.size())
	ok(int(mat.get_shader_parameter("bruch_zahl")) == 1, "sie steht im Shader")
	ok((sent.get("alarm", []) as Array).size() == 1, "der Alarm geht los")
	ok((sent.get("crime", []) as Array).any(func(d: Dictionary) -> bool: return d["kind"] == "vandalism"), "es zählt als Straftat")
	ok(root.get_node_or_null("GameState") != null and load("res://scripts/wanted/wanted_balance.gd").CRIMES.has("vandalism"), "die Fahndung kennt die Tat")
	for i in 14:
		_shot(c + out * 4.0 + Vector3(0, 0.2, 0), c + Vector3(0.1 + 0.05 * (i % 3), 0.1 - 0.06 * (i % 2), 0))
		await frames(2)
		if g._open(g.panes.values()[0]):
			break
	ok(g._open(g.panes.values()[0]), "nach mehreren Schüssen fällt sie heraus")
	ok((sent.get("alarm", []) as Array).size() == 1, "derselbe Laden schlägt nicht mehrfach Alarm")
	await frames(40)
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var ray := space.intersect_ray(PhysicsRayQueryParameters3D.create(c + out * 0.8, c - out * 0.8, 1))
	ok(ray.is_empty(), "durch das Loch geht der nächste Schuss hindurch (%s)" % ("frei" if ray.is_empty() else str(ray["collider"])))
	if cells.size() > 1 and int(cells[1]["span"]) == int(p["span"]):
		var c2: Vector3 = cells[1]["c"]
		ok(not space.intersect_ray(PhysicsRayQueryParameters3D.create(c2 + out * 0.8, c2 - out * 0.8, 1)).is_empty(), "das Feld daneben hält noch")
	# Wurf, Auto, Explosion
	var last: Dictionary = cells[cells.size() - 1]
	g._rng.seed = 1
	ev.send("glass_hit", {"pos": last["c"], "dir": -out, "source": "throw", "claimed": false})
	ok(g.panes.has(last["id"]), "ein Wurf trifft die Scheibe")
	var before: int = g.panes.size()
	ev.send("vehicle_exploded", {"vehicle": null, "pos": c + out * 6.0 + Vector3(0, -0.6, 0), "blast": 1.0})
	ok(g.panes.size() > before + 2 and g.panes.size() <= GlassBalance.MAX, "eine Explosion nimmt viele Scheiben mit (%d → %d)" % [before, g.panes.size()])
	ok(g.panes.values().any(func(q: Dictionary) -> bool: return q["shop"] == ""), "auch Fenster der Häuser")
	await frames(10)
	# Schuss auf ein Hausfenster
	g.clear()
	var tried := 0
	var good := 0
	for q: Dictionary in g.near(main.player.global_position + Vector3(0, 5, 0), 30.0):
		if q["shop"] != "" or tried >= 12:
			continue
		tried += 1
		var at: Vector3 = q["c"]
		var n: int = g.panes.size()
		_shot(at + g._out(q) * 6.0 + g._side(q) * 0.3, at + g._side(q) * 0.2)
		good += 1 if g.panes.size() > n else 0
	ok(tried > 4 and good >= tried * 0.7, "Schüsse auf Hausfenster zerbrechen sie (%d von %d)" % [good, tried])
	# Spielstand
	var data: Variant = JSON.parse_string(JSON.stringify(g.save()))
	var n_before: int = g.panes.size()
	g.load_state(data)
	ok(g.panes.size() == n_before and n_before > 0, "Spielstand: %d Scheiben bleiben kaputt" % n_before)
	# Platten und neue Scheibe
	g.clear()
	ev.send("glass_hit", {"pos": c, "dir": -out, "source": "car", "claimed": false})
	main.player.global_position += out * 45.0
	_hour(16.0)
	await frames(70)
	ok(g.panes.size() == 1 and bool(g.panes.values()[0]["board"]), "nach ein paar Stunden hängen Platten davor")
	gs.day += 1
	_hour(6.0)
	await frames(70)
	ok(g.panes.size() == 1, "vor sieben Uhr ist noch nichts repariert")
	_hour(7.5)
	await frames(70)
	ok(g.panes.is_empty() and int(mat.get_shader_parameter("bruch_zahl")) == 0, "am nächsten Morgen ist die Scheibe neu")
	gs.day -= 1
	_hour(12.0)
	main.player.global_position -= out * 45.0


# ------------------------------------------------------------------------------------------------------ Hydrant, Laternen, Kasten

func _gate(g: Node) -> void:
	var it: Dictionary = {}
	for x: Dictionary in g._fronts():
		if x["kind"] != "leer":
			it = x
			break
	g._shut(it)
	var gate := Node3D.new()
	main.add_child(gate)
	var e: Dictionary = g._gates[it["key"]]
	var was: Variant = e["nodes"].get("gate")
	var at := Vector3(float(it["x"]), 1.5, float(it["z"]))
	var n: int = g.near(at, 6.0, true).filter(func(p: Dictionary) -> bool: return p["shop"] == it["key"]).size()
	e["nodes"]["gate"] = gate
	ok(n > 0 and g.near(at, 6.0, true).filter(func(p: Dictionary) -> bool: return p["shop"] == it["key"]).is_empty(), "hinter dem Rollgitter ist die Scheibe geschützt (%d)" % n)
	e["nodes"]["gate"] = was
	if was == null:
		e["nodes"].erase("gate")
	gate.queue_free()


func _street(g: Node) -> void:
	print("Hydrant und Strom")
	var masts: Node = main.systems["obstacles"].masts
	var hyd := {}
	var n := 0
	for c: Array in masts.cells.values():
		for p: Dictionary in c:
			if p["kind"] == "hydrant":
				n += 1
				hyd = p
	ok(n > 20, "Hydranten stehen in der Liste der Masten (%d)" % n)
	var at: Vector3 = hyd["pos"]
	main.player.global_position = at + Vector3(6, 0.4, 0)
	await frames(30)
	masts.kink(hyd, Vector3(9, 0, 0))
	await frames(90)
	ok(g.fountains.size() == 1, "ein abgerissener Hydrant sprudelt")
	var f: Node3D = g.fountains[0]
	ok(f.global_position.distance_to(at) < 0.3, "genau dort, wo er stand")
	ok(f.pressure > 0.85, "nach anderthalb Sekunden voller Druck (%.2f)" % f.pressure)
	# Der Strahl hebt Leichtes hoch und macht ein Auto leichter
	var ball := RigidBody3D.new()
	ball.mass = 10.0
	ball.collision_layer = 32
	ball.collision_mask = 1
	var cs := CollisionShape3D.new()
	cs.shape = SphereShape3D.new()
	(cs.shape as SphereShape3D).radius = 0.25
	ball.add_child(cs)
	main.add_child(ball)
	ball.global_position = at + Vector3(0.2, 0.6, 0)
	var top := 0.0
	for i in 90:                      # Physikschritte, nicht Bilder: Unter Last ist ein Bild mal kürzer, mal länger als ein Schritt
		await physics_frame
		top = maxf(top, ball.global_position.y - at.y)
	ok(top > 1.4, "wirft Leichtes hoch (%.1f m)" % top)
	ball.queue_free()
	ev.on("player_washed", _count("player_washed"))
	ev.on("fire_douse", _count("fire_douse"))
	main.player.global_position = at + Vector3(1.6, 0.4, 0)
	await frames(60)
	ok(sent.has("player_washed"), "wer darin steht, wird gewaschen")
	ok(sent.has("fire_douse"), "löscht Feuer in der Nähe")
	f.stop()
	for i in 60:
		f.tick(0.5, Vector2.ZERO)
	ok(f.pressure < 0.01 and not f.done, "der Druck fällt, die Lache steht noch")
	for i in 120:
		f.tick(0.5, Vector2.ZERO)
	await frames(5)
	ok(g.fountains.is_empty(), "trocken und aufgeräumt")
	g.burst(at)
	g.burst(at + Vector3(5, 0, 0))
	g.burst(at + Vector3(10, 0, 0))
	ok(g.fountains.size() == StreetBalance.FOUNTAINS, "höchstens %d Fontänen zugleich" % StreetBalance.FOUNTAINS)
	# Laterne ausschießen
	var lamp: Dictionary = {}
	for p: Dictionary in g.lanterns(at, 120.0):
		if lamp.is_empty() or (p["pos"] as Vector3).distance_to(at) < (lamp["pos"] as Vector3).distance_to(at):
			lamp = p
	var head: Vector3 = (lamp["xf"] as Transform3D) * Vector3(0.0, 4.75, 1.0)
	var from := head + Vector3(2.0, -3.0, 4.0)
	ev.send("weapon_fired", {"pos": from, "dir": (head + Vector3(0, 1.2, 0) - from).normalized(), "weapon": "pistol", "by": "player", "loudness": 60.0, "silent": false})
	ok(g.stats["shot_out"] == 0, "knapp daneben brennt sie weiter")
	ev.send("weapon_fired", {"pos": from, "dir": (head - from).normalized(), "weapon": "pistol", "by": "player", "loudness": 60.0, "silent": false})
	ok(g.stats["shot_out"] == 1, "ein Schuss in die Lampe macht sie dunkel")
	var info: Dictionary = {}
	for e: Dictionary in masts.bent:
		if e["pole"] == lamp:
			info = e
	ok(not info.is_empty() and not info["lit"], "ihr Schein ist weg")
	ok(info["lamp"]["light"] == null or (info["lamp"]["light"]["pos"] as Vector3).y > 1000.0, "ihr Licht geht an eine andere Laterne")
	masts._unbend(lamp)
	ok(not lamp["down"] and (info["lamp"]["light"] == null or (info["lamp"]["light"]["pos"] as Vector3).y < 100.0), "repariert leuchtet sie wieder")
	# Schaltkasten
	var box: Vector3 = g._boxes[0]
	for i in g._boxes.size():
		if g.lanterns(g._boxes[i], StreetBalance.BLACKOUT_RADIUS).size() > g.lanterns(box, StreetBalance.BLACKOUT_RADIUS).size():
			box = g._boxes[i]
	main.player.global_position = box + Vector3(5, 0.4, 0)
	var before: int = masts.bent.size()
	ev.send("vehicle_crashed", {"vehicle": null, "pos": box + Vector3(0.6, 0.5, 0), "severity": 0.1, "normal": Vector3.RIGHT})
	ok(g.stats["blackouts"] == 0, "ein leichter Rempler am Schaltkasten tut nichts")
	ev.send("vehicle_crashed", {"vehicle": null, "pos": box + Vector3(0.6, 0.5, 0), "severity": 0.8, "normal": Vector3.RIGHT})
	var worst := 0.0
	for i in 200:
		var t0 := Time.get_ticks_usec()
		var had: int = masts.bent.size()
		g.tick(0.0)
		if masts.bent.size() > had:
			worst = maxf(worst, Time.get_ticks_usec() - t0)
		await process_frame
	print("  eine Laterne dunkel schalten: höchstens %.0f µs" % worst)
	ok(masts.bent.size() - before >= 3, "Kurzschluss: %d Laternen sind dunkel" % (masts.bent.size() - before))
	ok(masts.bent.size() - before <= StreetBalance.BLACKOUT_MAX, "nicht mehr als die Obergrenze")
	masts.mend_all()
	ok(masts.bent.is_empty(), "alles steht wieder")
	g.clear()
	ok(g.fountains.is_empty(), "aufräumen lässt nichts zurück")


# ------------------------------------------------------------------------------------------------------ Himmel, Stoff, Luft

func _air(sys: Node) -> void:
	print("Himmel, Stoff und Luft")
	var sky: Node = sys.parts["sky"]
	var lo := 1.0
	var hi := 0.0
	for d in 6:
		for h in 24:
			var c: float = sky.fair_cover(d, h)
			lo = minf(lo, c)
			hi = maxf(hi, c)
	ok(lo < 0.2 and hi > 0.5, "mal klar, mal bewölkt (%.2f bis %.2f)" % [lo, hi])
	_hour(12.0)
	main.day_night.apply()
	sky.tick(0.0)
	ok((sky._mat.get_shader_parameter("sonne") as Vector3).dot(main.day_night.sun.global_basis.z) > 0.999, "die Sonnenscheibe steht dort, wo das Licht herkommt")
	var a: Vector2 = sky._mat.get_shader_parameter("zug")
	await frames(30)
	ok((sky._mat.get_shader_parameter("zug") as Vector2).distance_to(a) > 0.0005, "die Wolken ziehen")
	main.day_night.under = 1.0
	sky.tick(1.0)
	ok(not sky._dome.visible, "unter der Erde ist kein Himmel")
	main.day_night.under = 0.0
	sky.tick(1.0)
	var cloth: Node = sys.parts["cloth"]
	var flags := 0
	var wash := 0
	for x in 6:
		cloth._spread(Vector3(x * 70.0 - 200.0, 0, x * 30.0 - 60.0), 10.0)
		flags += cloth.stats["flag"]
		wash += cloth.stats["wash"]
		ok(cloth.stats["flag"] <= 90 and cloth.stats["blanket"] <= 90, "Stoff bei Ort %d: %d Fahnen, %d Decken" % [x, cloth.stats["flag"], cloth.stats["blanket"]])
	ok(flags > 6, "in den Straßen hängen Fahnen (%d)" % flags)
	ok(wash > 3, "und Wäsche (%d)" % wash)
	cloth._on_weather({"rain": 1.0, "wind": 0.4})
	cloth._spread(Vector3.ZERO, 10.0)
	ok(cloth.stats["wash"] == 0, "bei Regen ist die Wäsche drin")
	cloth._on_weather({"rain": 0.0, "wind": 0.2})
	cloth._spread(Vector3.ZERO, 16.0)
	ok(cloth.stats["blanket"] == 0, "nachmittags sind die Decken drin")
	var air: Node = sys.parts["air"]
	ok(air.is_cold(23.0, 0.0) and air.is_cold(6.0, 0.0) and not air.is_cold(14.0, 0.0), "kalt ist es nachts und morgens")
	var river: Node = sys.parts["river"]
	ok(river.stats["ships"] == 3 and river.is_visible_in_tree(), "drei Schiffe sind auf dem Rhein")
	var a0: Vector3 = river._ships[0]["node"].global_position
	await frames(60)
	ok(river._ships[0]["node"].global_position.distance_to(a0) > 1.0 and absf(a0.y + 2.4) < 0.01, "und sie fahren (%.1f m in einer Sekunde)" % river._ships[0]["node"].global_position.distance_to(a0))
	ok(river.mist_at(6.5, 0.0) > 0.4 and river.mist_at(14.0, 0.0) == 0.0 and river.mist_at(14.0, 0.9) > 0.5, "Nebel am Morgen und bei Nebelwetter, nicht am Mittag")
	air.clear()
	var was: int = air.stats["breath"] + air.stats["exhaust"]
	_hour(14.0)
	await frames(90)
	ok(air.stats["breath"] + air.stats["exhaust"] == was, "am warmen Tag sieht man keinen Atem")
	_hour(23.0)
	main.player.global_position = (air._gullies[0] as Vector3) + Vector3(2, 0.3, 0)
	await frames(200)
	var who: Node3D = null
	for p: Node3D in get_nodes_in_group("pedestrians"):
		if p.visible and p.global_position.y > -2.0:
			who = p
	main.player.global_position = who.global_position + Vector3(3, 0.3, 0)
	await frames(240)
	for i in 12:                             # die Autos fahren weiter: hinterher, bis eines nah ist
		for v: Node3D in sys.cars():
			if v.get("veh") != null and v.veh.model in load("res://scripts/car_models.gd").NAMES:
				main.player.global_position = v.global_position + Vector3(6, 0.4, 6)
				break
		await frames(40)
		if i > 1 and sys.parts["beams"].stats["beams"] > 0:
			break
	ok(sys.parts["beams"].stats["beams"] > 0 and sys.parts["beams"].stats["beams"] <= 32, "Scheinwerfer ziehen Lichtkegel (%d)" % sys.parts["beams"].stats["beams"])
	ok(air.stats["gully"] > 5, "nachts dampft der Gully (%d)" % air.stats["gully"])
	ok(air.stats["breath"] > 0, "und die Leute hauchen (%d)" % air.stats["breath"])
	ok(air.stats["exhaust"] > 0, "Auspuff raucht (%d)" % air.stats["exhaust"])
	for i in 20:                             # ein Auto in Fahrt suchen: Im Stau oder an der Ampel wirbelt nichts
		if air.stats["leaves"] > 0:
			break
		var fast: Node3D = null
		for v: Node3D in sys.cars():
			if v.get("veh") != null and v.veh.model in load("res://scripts/car_models.gd").NAMES and (fast == null or v.veh.speed > fast.veh.speed):
				fast = v
		if fast != null:
			main.player.global_position = fast.global_position - fast.global_basis.z * 8.0 + fast.global_basis.x * 5.0 + Vector3(0, 0.4, 0)
		await frames(40)
	ok(air.stats["leaves"] > 0, "hinter Autos wirbelt Laub (%d)" % air.stats["leaves"])


# ------------------------------------------------------------------------------------------------------ Autos im Regen

func _cars(sys: Node) -> void:
	print("Autos im Regen")
	var screen: GDScript = load("res://scripts/car_screen.gd")
	var models: GDScript = load("res://scripts/car_models.gd")
	for n: String in models.NAMES:
		var body: ArrayMesh = models.parts(n)["body"]
		var f: Dictionary = screen._mats[n]["frame"] if screen._mats.has(n) else {}
		var wip := 0
		for i in body.get_surface_count():
			var uv: Variant = body.surface_get_arrays(i)[Mesh.ARRAY_TEX_UV2]
			if body.surface_get_name(i) == "plastic" and uv != null:
				for u: Vector2 in uv:
					wip += int(u.x > 0.5)
		var pane := CarGlass.new()                   # beschossen oder mit Leuten dahinter: eigenes Material, aber derselbe Wischerbogen
		pane.setup(body, body.get_aabb().position.y)
		var own := pane.dress()
		ok(not f.is_empty() and own.get_shader_parameter("w_lang") == f["w_lang"] and own.get_shader_parameter("w_mitte") == f["w_mitte"], "%s: die Wischer putzen auch die beschossene Scheibe" % n)
		ok(not f.is_empty() and wip > 100 and float(f["w_lang"]) > 0.35 and int(f["taken"]) > 0, "%s: Wischer %.2f m lang, %d alte Dreiecke ersetzt" % [n, f.get("w_lang", 0.0), f.get("taken", 0)])
	# Scheiben und Kunststoff der Verkehrsautos behalten ihr Material, nur der Lack wird gefärbt (Fehler vom 24.12.2026: Scheiben in Wagenfarbe)
	for i in 600:
		if get_nodes_in_group("traffic_vehicles").size() > 3:
			break
		await frames(1)
	var panes := 0
	var tinted := 0
	for b in get_nodes_in_group("traffic_vehicles"):
		for mi: MeshInstance3D in b.find_children("*", "MeshInstance3D", true, false):
			for i in (mi.mesh.get_surface_count() if mi.mesh != null else 0):
				var m := mi.mesh.surface_get_material(i)
				if m != null and m.resource_name in ["glass", "plastic"]:
					panes += 1
					var over := mi.get_surface_override_material(i)
					tinted += int(over != null and "paint" in String(over.shader.resource_path if over is ShaderMaterial else ""))
	ok(panes > 3 and tinted == 0, "Scheiben im Verkehr sind nicht in Wagenfarbe (%d Flächen geprüft, %d falsch)" % [panes, tinted])
	var cars: Node = sys.parts["cars"]
	cars._look(0.1)
	var mine: Node3D = null
	for v: Node3D in cars._near:
		if v.get("body_mi") != null:
			mine = v
	if mine == null:
		mine = main.spawn_vehicle("kombi", Color(0.4, 0.1, 0.1), Transform3D(Basis.IDENTITY, main.player.global_position + Vector3(0, 3, -6)))
		main.player.global_position = mine.global_position + Vector3(3, 0.5, 0)
		cars._look(0.1)
	mine.set("driven", true)
	cars._on_weather({"rain": 0.9, "wet": 1.0})
	await frames(180)
	ok(cars.stats["wiping"] > 0 and mine.body_mi.get_instance_shader_parameter("wischen") == 1.0, "im Regen wischt es (%d Autos)" % cars.stats["wiping"])
	cars._set_dirt(mine, 1.0)
	cars._on_douse({"pos": mine.global_position, "radius": 3.0, "amount": 1.0, "kind": "water"})
	ok(cars.dirt_of(mine) < 0.8, "Wasser wäscht den Schmutz ab (%.2f)" % cars.dirt_of(mine))
	var kept: Dictionary = load("res://scripts/saves/vehicle_state.gd").capture(mine, main)
	ok(absf(float(kept.get("dirt", -1.0)) - cars.dirt_of(mine)) < 0.02, "der Schmutz steht im Spielstand (%s)" % kept.get("dirt"))
	cars._on_weather({"rain": 0.0, "wet": 0.6})
	await frames(180)
	ok(cars.stats["wiping"] == 0 and mine.body_mi.get_instance_shader_parameter("wischen") == 0.0, "ist es vorbei, liegen die Wischer wieder")
	mine.set("driven", false)
