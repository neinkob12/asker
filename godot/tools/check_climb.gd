extends "res://tools/film_climb.gd"
## Prüft das Klettern (docs/klettern.md):
##   godot --headless --fixed-fps 60 --path godot --script tools/check_climb.gd -- --nur=raum      (auch mit --fixed-fps 30 und 45)
##   godot --headless --fixed-fps 60 --path godot --script tools/check_climb.gd -- --nur=grenzen
##   godot --headless --fixed-fps 60 --path godot --script tools/check_climb.gd -- --nur=welt       (ganze Stadt: Bahnsteige, Autos, Häuser)
## Kletternde Verfolger und Fliehende prüft `check_climb_people.gd`.
## raum: jede Art mit echten Tasten; Kamera ohne Sprung und nie im Hindernis, Hände bleiben auf der Kante, Tempo beim Drüberschwingen.
## grenzen: zu hoch, kein Platz oben, Dach, bewegt sich, verschwindet, Treffer, Weg versperrt, schwere und leichte Dinge.

var failures := 0
var checks := 0
var gs: Node


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", what])


func _initialize() -> void:
	await process_frame
	gs = root.get_node("GameState")
	var parts := _opt("nur", "raum,grenzen,welt").split(",")
	for p in parts:
		print("--- " + p)
		await call("_part_" + p)
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _begin(ab: float, x := 0.0) -> void:
	_setup("neu")
	pl.position = Vector3(x, 0.05, ab)
	climb = (load("res://scripts/climb/climb_system.gd") as GDScript).new()
	stage.add_child(climb)
	climb.setup(stage)
	climb._hint_seen = true
	gs.health = 100.0
	gs.down = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _finish_scene() -> void:
	for a in ["move_forward", "sprint", "jump"]:
		Input.action_release(a)
	stage.queue_free()
	await process_frame
	await process_frame


## Läuft eine Szene und misst jedes Bild.
func _measure(name: String) -> Dictionary:
	var sc: Dictionary = CLIMBS[name]
	_begin(float(sc["ab"]))
	_obstacle(name)
	for i in 30:
		await process_frame
	var m := {"jump": 0.0, "turn": 0.0, "slip": 0.0, "planted": 0, "in_wall": 0, "speed_min": 99.0, "speed_in": 0.0, "speed_out": 0.0, "time": 0.0, "acc": 0.0}
	for k: String in sc["tasten"]:
		Input.action_press(k)
	var last_c := Vector3.INF
	var last_v := Vector3.INF
	var last_q := Quaternion.IDENTITY
	var t := 0.0
	var dt := 1.0 / float(Engine.get_frames_per_second() if false else int(_opt("bilder-je-s", "60")))
	var started := false
	var shape := SphereShape3D.new()
	shape.radius = 0.06
	while t < float(sc["sek"]):
		if t >= float(sc["sprung"]):
			if t < float(sc["sprung"]) + (1.0 if name == "sprung" else 0.12):
				Input.action_press("jump")
			else:
				Input.action_release("jump")
		if climb.stats["vault"] + climb.stats["mantle"] + climb.stats["high"] > 0 and not climb.active() and started:
			break
		await process_frame
		t += dt
		var cam: Camera3D = pl.camera
		var c := cam.global_position
		if climb.active():
			var v2 := Vector2(pl.velocity.x, pl.velocity.z).length()
			if not started:
				started = true
				m["speed_in"] = v2
			m["time"] = float(m["time"]) + dt
			m["speed_min"] = minf(m["speed_min"], v2)
			m["jump"] = maxf(m["jump"], c.distance_to(last_c) / dt)
			var v := (c - last_c) / dt
			if last_v != Vector3.INF:
				m["acc"] = maxf(m["acc"], (v - last_v).length())
			last_v = v
			m["turn"] = maxf(m["turn"], rad_to_deg(cam.global_basis.get_rotation_quaternion().angle_to(last_q)) / dt)
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = shape
			q.transform.origin = c
			q.collision_mask = 1
			if not pl.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
				m["in_wall"] = int(m["in_wall"]) + 1
			for i in 2:
				var pin: Variant = pl.hands.pins[i]
				if pin != null and float(pin["w"]) > 0.99:
					var palm: Vector3 = pin["pose"]["palm"]
					var arm: Node3D = pl.hands.arms[i]
					# die gezeichnete Hand (nach allem, was dieses Bild noch gerechnet hat) gegen den Punkt auf der Kante
					var at: Vector3 = pl.hands.global_transform * (arm.position + arm.transform.basis.orthonormalized() * palm)
					m["slip"] = maxf(m["slip"], at.distance_to(pin["pose"]["at"]))
					m["planted"] = int(m["planted"]) + 1
		last_c = c
		last_q = cam.global_basis.get_rotation_quaternion()
	m["speed_out"] = Vector2(pl.velocity.x, pl.velocity.z).length()
	m["stats"] = climb.stats.duplicate()
	m["why"] = climb.last_why
	for k: String in sc["tasten"]:
		Input.action_release(k)
	Input.action_release("jump")
	# die Landung: wie tief geht der Blick unter Augenhöhe, wie weit nickt er, in welchem Augenblick
	m["dip"] = 0.0
	m["nod"] = 0.0
	var trace := ""
	for i in int(0.7 / dt):
		await process_frame
		if pl.is_on_floor():
			var low: float = 1.68 - (pl.camera.global_position.y - pl.global_position.y)
			var tip: float = rad_to_deg(pl.pitch) - rad_to_deg(pl.camera.global_rotation.x)
			if low > float(m["dip"]):
				m["dip"] = low
				m["dip_at"] = i * dt
			m["nod"] = maxf(m["nod"], tip)
			if i % 3 == 0:
				trace += " %.0f/%.1f" % [low * 100.0, tip]
	if _opt("landung", "") != "":
		print("    Landung %s (cm tiefer/Grad):%s" % [name, trace])
	m["feet"] = pl.global_position
	m["floor"] = pl.is_on_floor()
	m["free"] = ClimbProbe.fits(pl.get_world_3d().direct_space_state, pl.global_position, [pl.get_rid()])
	await _finish_scene()
	return m


func _part_raum() -> void:
	var want := {"gelaender": ["vault", 0.0], "gelaender_stand": ["vault", 0.0], "kiste": ["mantle", 0.95], "bahnsteig": ["mantle", 0.6], "haube": ["mantle", 0.8],
		"dach": ["mantle", 1.4], "mauer": ["high", 0.0], "zaun": ["high", 0.0], "transporter": ["high", 2.1], "sprung": ["high", 0.0]}
	for name: String in want:
		var m := await _measure(name)
		var kind: String = want[name][0]
		var st: Dictionary = m["stats"]
		print("  %s: %.2f s, Kamera %.1f m/s, Tempowechsel %.1f m/s, Drehen %.0f °/s, Hand verrutscht %.1f mm über %d Bilder, Tempo %.1f → %.1f (min %.1f)" % [
			name, m["time"], m["jump"], m["acc"], m["turn"], float(m["slip"]) * 1000.0, m["planted"], m["speed_in"], m["speed_out"], m["speed_min"]])
		ok(int(st[kind]) == 1 and int(st["aborted"]) == 0, "%s: Art %s, ohne Abbruch %s %s" % [name, kind, str(st), m["why"]])
		ok(m["free"] and m["floor"], "%s: steht frei auf dem Boden %s" % [name, str((m["feet"] as Vector3).snappedf(0.01))])
		if float(want[name][1]) > 0.0:
			ok(absf((m["feet"] as Vector3).y - float(want[name][1])) < 0.12, "%s: steht oben" % name)
		ok(float(m["slip"]) < 0.012 and int(m["planted"]) >= 2, "%s: Hände bleiben liegen" % name)
		ok(int(m["in_wall"]) == 0, "%s: Kamera nie im Hindernis" % name)
		# bei 45 Bildern fallen auf manches Bild zwei Schritte der Physik, wie beim Rennen auch
		ok(float(m["jump"]) < 9.5 * (1.34 if "45" == _opt("bilder-je-s", "60") else 1.0) and float(m["turn"]) < 260.0, "%s: Kamera ohne Sprung" % name)
		print("    Landung: %.0f cm tiefer nach %.2f s, %.1f° Nicken" % [float(m["dip"]) * 100.0, m.get("dip_at", 0.0), m["nod"]])
		var down := name.begins_with("gelaender") or name == "zaun"
		ok(float(m["dip"]) > (0.1 if down else 0.02) and float(m["dip"]) < 0.3 and float(m["nod"]) > (2.0 if down else 0.4), "%s: man merkt das Aufkommen im Bild" % name)
		if name == "gelaender":
			ok(float(m["time"]) > 0.5 and float(m["time"]) < 0.65, "%s: nicht zu schnell, man sieht die Hand (%.2f s)" % [name, m["time"]])
			ok(float(m["speed_out"]) > float(m["speed_in"]) * 0.8 and float(m["speed_min"]) > 2.0, "%s: nimmt das Tempo mit, bleibt über der Hand nicht hängen" % name)


# ------------------------------------------------------------------------------------------------------------ Grenzen

func _press(t := 0.15) -> void:
	Input.action_press("jump")
	for i in int(t * 60.0):
		await process_frame
	Input.action_release("jump")


func _wait(t: float) -> void:
	for i in int(t * 60.0):
		await process_frame


func _total() -> int:
	return int(climb.stats["vault"]) + int(climb.stats["mantle"]) + int(climb.stats["high"])


func _part_grenzen() -> void:
	# zu hoch
	_begin(0.6)
	_block(Vector3(6, 3.2, 0.6), Vector3(0, 1.6, -0.3), Color.GRAY, 1.0)
	await _wait(0.5)
	await _press(0.8)
	ok(_total() == 0, "3,2 m sind zu hoch, auch im Sprung")
	await _finish_scene()
	# nichts davor: springt wie bisher
	_begin(0.6)
	await _wait(0.5)
	var y0: float = pl.global_position.y
	await _press(0.2)
	ok(_total() == 0 and pl.global_position.y > y0 + 0.4, "ohne Hindernis springt die Taste wie bisher")
	await _finish_scene()
	# niedriger Absatz: springen, nicht klettern
	_begin(0.6)
	_block(Vector3(6, 0.4, 2), Vector3(0, 0.2, -1.0), Color.GRAY, 1.0)
	await _wait(0.4)
	Input.action_press("jump")
	await process_frame
	Input.action_release("jump")
	await _wait(0.1)
	ok(_total() == 0, "0,4 m: springt nur")
	await _finish_scene()
	# kein Platz oben: Regalbrett 1,2 m über der Kiste
	_begin(0.6)
	_block(Vector3(4, 1.0, 2), Vector3(0, 0.5, -1.0), Color.GRAY, 1.0)
	_block(Vector3(4, 0.2, 2), Vector3(0, 2.3, -1.0), Color.GRAY, 1.0)
	await _wait(0.5)
	await _press()
	ok(_total() == 0, "kein Platz zum Stehen oben: klettert nicht (%s)" % ClimbProbe.last_fail)
	await _finish_scene()
	# Decke über dem Kletternden
	_begin(0.6)
	_block(Vector3(4, 1.9, 2), Vector3(0, 0.95, -1.0), Color.GRAY, 1.0)
	_block(Vector3(6, 0.2, 6), Vector3(0, 2.4, 0), Color.GRAY, 1.0)
	await _wait(0.5)
	await _press()
	ok(_total() == 0, "Decke darüber: klettert nicht (%s)" % ClimbProbe.last_fail)
	await _finish_scene()
	# Fensterbank: 0,6 m hoch, 0,2 m tief, dahinter die Hauswand
	_begin(0.6)
	_block(Vector3(4, 0.6, 0.2), Vector3(0, 0.3, -0.1), Color.GRAY, 1.0)
	_block(Vector3(8, 6, 0.4), Vector3(0, 3.0, -0.4), Color.GRAY, 1.0)
	await _wait(0.5)
	await _press()
	ok(_total() == 0, "schmale Bank vor einer Hauswand: klettert nicht (%s)" % ClimbProbe.last_fail)
	await _finish_scene()
	# leichtes Ding
	_begin(0.6)
	var rb := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.9, 0.8, 0.9)
	cs.shape = bs
	rb.add_child(cs)
	rb.mass = 6.0
	rb.position = Vector3(0, 0.41, -0.5)
	stage.add_child(rb)
	await _wait(0.6)
	await _press()
	ok(_total() == 0, "leichte Kiste rutscht weg: klettert nicht (%s)" % ClimbProbe.last_fail)
	await _finish_scene()
	# fährt gerade
	_begin(1.0)
	var car := _car("kombi", Vector3(0, 0, -0.95), PI * 0.5)
	car.set_script(_speed_script())
	car.set("speed", 3.0)
	await _wait(0.5)
	Input.action_press("jump")
	await process_frame
	Input.action_release("jump")
	await _wait(0.1)
	ok(_total() == 0, "fahrendes Auto: klettert nicht (%s)" % ClimbProbe.last_fail)
	await _finish_scene()
	# Abbrüche mittendrin
	for what: String in ["bewegt", "weg", "Treffer", "versperrt", "am Boden"]:
		for high: bool in [false, true]:
			for at: float in [0.3, 0.6, 0.85]:
				await _abort(what, high, at)
	# Tempo der Tasten: gehalten beim Laufen klettert nur einmal
	await _held()


func _speed_script() -> GDScript:
	var g := GDScript.new()
	g.source_code = "extends StaticBody3D\nvar speed := 0.0\n"
	g.reload()
	return g


func _abort(what: String, high: bool, at: float) -> void:
	_begin(0.6)
	var h := 1.9 if high else 1.1
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4, h, 2)
	cs.shape = bs
	b.add_child(cs)
	b.position = Vector3(0, h * 0.5, -1.0)
	stage.add_child(b)
	await _wait(0.4)
	Input.action_press("jump")
	var n := 0
	while not climb.active() and n < 20:
		await process_frame
		n += 1
	Input.action_release("jump")
	while climb.active() and climb.u < at:
		await process_frame
	var blocker: Node = null
	match what:
		"bewegt":
			b.position.x += 0.4
		"weg":
			b.queue_free()
		"Treffer":
			gs.health -= 8.0
		"versperrt":
			blocker = StaticBody3D.new()
			var c2 := CollisionShape3D.new()
			var s2 := BoxShape3D.new()
			s2.size = Vector3(4, 2.5, 0.3)
			c2.shape = s2
			blocker.add_child(c2)
			(blocker as Node3D).position = Vector3(0, h + 1.2, -0.55)
			stage.add_child(blocker)
		"am Boden":
			gs.down = true
	var cam0: Vector3 = pl.camera.global_position
	var most := 0.0
	for i in 60:
		await process_frame
		if i < 3:
			most = maxf(most, pl.camera.global_position.distance_to(cam0))
		cam0 = pl.camera.global_position
	gs.down = false
	await _wait(0.6)
	var free := ClimbProbe.fits(pl.get_world_3d().direct_space_state, pl.global_position, [pl.get_rid()])
	ok(not climb.active() and (int(climb.stats["aborted"]) == 1 or what == "versperrt" and at > 0.8) and free and not pl.climbing and pl.hands.pins[0] == null,
		"%s bei %.0f %% (%.1f m): bricht ab (%s), steht frei bei %s, Kamera höchstens %.2f m je Bild" % [what, at * 100.0, h, climb.last_why, str(pl.global_position.snappedf(0.01)), most])
	if what != "versperrt":
		ok(most < 0.2, "%s bei %.0f %%: Kamera springt nicht" % [what, at * 100.0])
	await _finish_scene()


func _held() -> void:
	_begin(3.0)
	_obstacle("gelaender")
	await _wait(0.4)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _wait(0.2)
	Input.action_press("jump")
	await _wait(1.6)
	ok(_total() == 1 and pl.global_position.z < -0.6, "Taste gehalten im Rennen: im Sprung hinüber, einmal (%s, z %.1f)" % [str(climb.stats), pl.global_position.z])
	await _finish_scene()


# ------------------------------------------------------------------------------------------------------------ Stadt

func _part_welt() -> void:
	gs.save_path = "user://check_climb_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "tram,crime,actions,deal,underground,climb", "nocustomers": "1", "hour": "13.0", "passengers": "0"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	pl = main.player
	climb = main.systems.get("climb")
	ok(climb != null and pl.climb == climb, "System läuft im Spiel")
	main.day_night.running = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for i in 30:
		await physics_frame
	var space: PhysicsDirectSpaceState3D = pl.get_world_3d().direct_space_state
	var map: RID = pl.get_world_3d().navigation_map
	var skip: Array[RID] = [pl.get_rid()]
	# 1. Bahnsteige: von jedem Gleisbett aus, an drei Stellen
	var tram = main.systems.get("tram")
	tram.clear_trains()                     # eine Bahn am Halt versperrt den Weg hinauf zu Recht
	await physics_frame
	await physics_frame
	var total := 0
	var good := 0
	var spots: Array = []
	for t in tram.rails.size():
		var rail = tram.rails[t]
		for h in rail.stops.size():
			var halt: Dictionary = rail.stops[h]
			var side := float(halt["side"])
			for off: float in [-14.0, 0.0, 14.0]:
				var s: float = (float(halt["a"]) + float(halt["b"])) * 0.5 + off
				var p: Vector3 = rail.pos_at(s)
				var fwd: Vector3 = rail.dir_at(s)
				var found := {}
				for sd: float in [side]:
					var to := Vector3(-fwd.z, 0, fwd.x) * sd
					for lat: float in [0.6, 0.8, 1.0]:
						var at := Vector3(p.x, p.y, p.z) + to * lat
						at.y = _ground(space, at)
						var r := ClimbProbe.find(space, at, to, {"skip": skip, "map": map})
						if not r.is_empty() and absf(float((r["land"] as Vector3).y) - at.y - 0.6) < 0.2:
							found = r
							break
					if not found.is_empty():
						break
				total += 1
				if not found.is_empty():
					good += 1
					if off == 0.0:
						spots.append([found["start"], found["dir"], "mantle"])
				else:
					print("    kein Aufstieg: Gleis %d Halt %d bei %+.0f m, %s (%s)" % [t, h, off, str(p.snappedf(0.1)), ClimbProbe.last_fail])
	ok(total > 0 and good >= total * 0.9, "Bahnsteige: %d von %d Stellen" % [good, total])
	for sp: Array in spots:
		await _real(main, sp[0], sp[1], "Bahnsteig")
	# 2. geparkte Autos: alle mit dem Fühler, einige wirklich
	var cars: Array = []
	for c in _all(main, func(x: Node) -> bool: return x.has_meta("parked_car")):
		cars.append(c)
	var climbable := 0
	var tried := 0
	for i in cars.size():
		var c: Node3D = cars[i]
		if i % maxi(cars.size() / 60, 1) != 0:
			continue
		CarProfile.refine(c)
	await physics_frame
	await physics_frame
	var real: Array = []
	for i in cars.size():
		var c: Node3D = cars[i]
		if not c.has_meta(CarProfile.META):
			continue
		tried += 1
		var got := false
		for sx: float in [1.0, -1.0]:
			var side: Vector3 = c.global_basis.x.normalized() * sx
			for z: float in [0.0, 1.6, -1.6]:
				var from: Vector3 = c.global_position + side * 1.5 + c.global_basis.z.normalized() * z
				from.y = _ground(space, from)
				var r := ClimbProbe.find(space, from, -side, {"skip": skip, "map": map})
				if not r.is_empty():
					got = true
					if real.size() < 5 and z == 0.0:
						real.append([from, -side])
					break
			if got:
				break
		climbable += int(got)
	ok(tried > 0 and climbable >= tried * 0.7, "geparkte Autos: %d von %d zu erklettern" % [climbable, tried])
	for r: Array in real:
		await _real(main, r[0], r[1], "Auto")
	# 3. Häuser: Von 1500 Stellen auf dem Gehweg in alle Richtungen; wer klettert, muss danach wieder wegkommen
	seed(7)
	var hits := 0
	var bad := 0
	var kinds := {}
	for i in 1200:
		if i % 60 == 0:                          # Läden und Möbel gibt es nur in der Nähe des Spielers
			var next := NavPoints.random_point(map)
			pl.global_position = next + Vector3(0, 0.3, 0)
			for k in 45:
				await physics_frame
		var p := NavPoints.random_point_near(map, pl.global_position, 1.0, 45.0)
		if p == Vector3.INF:
			break
		p.y = _ground(space, p)
		for a in 8:
			var d := Vector3.FORWARD.rotated(Vector3.UP, a * TAU / 8.0)
			var r := ClimbProbe.find(space, p, d, {"skip": skip, "map": map, "speed": 7.0})
			if r.is_empty():
				continue
			hits += 1
			kinds[r["kind"]] = int(kinds.get(r["kind"], 0)) + 1
			var land: Vector3 = r["land"]
			if land.y > p.y + 2.4 or land.y < p.y - 2.8 or _enclosed(space, land):
				bad += 1
				print("    fragwürdig: %s → %s %s" % [str(p.snappedf(0.1)), str(land.snappedf(0.1)), r["kind"]])
	ok(hits > 20 and bad == 0, "Stadt: %d Kletterstellen %s, %d führen irgendwohin, wo man nicht hinsoll" % [hits, str(kinds), bad])
	# 4. Waffe wird weggesteckt und kommt wieder
	var arm = main.systems["crime"].armory
	arm.give("pistol")
	arm.draw("pistol")
	for i in 40:
		await process_frame
	var armed: bool = arm.armed()
	print("    Waffe: ", arm.owned, " ", arm.current)
	if armed and not spots.is_empty():
		tram.clear_trains()
		var sp: Array = spots[2]
		await _place(main, sp[0], sp[1])
		Input.action_press("jump")
		await process_frame
		await process_frame
		Input.action_release("jump")
		ok(climb.active() and not arm.armed(), "Pistole ist beim Klettern weg (klettert %s, %s, bei %s, Boden %s, darf %s)" % [climb.active(), ClimbProbe.last_fail, str(pl.global_position), pl.is_on_floor(), climb._may_start()])
		for i in 150:
			await process_frame
		ok(arm.armed() and arm.current == "pistol", "danach ist sie wieder in der Hand")
	else:
		ok(false, "Pistole für die Prüfung nicht bekommen")
	gs.delete_save()


func _enclosed(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	for a in 12:
		var d := Vector3.FORWARD.rotated(Vector3.UP, a * TAU / 12.0)
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.0, 0), p + Vector3(0, 1.0, 0) + d * 5.0, 1)
		if space.intersect_ray(q).is_empty():
			return false
	return true


func _ground(space: PhysicsDirectSpaceState3D, p: Vector3) -> float:
	var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.5, 0), p + Vector3(0, -2.0, 0), 1))
	return (h["position"] as Vector3).y if not h.is_empty() else p.y


func _all(n: Node, test: Callable) -> Array:
	var out: Array = []
	for c in n.get_children():
		if test.call(c):
			out.append(c)
		out.append_array(_all(c, test))
	return out


func _place(_main: Node, at: Vector3, dir: Vector3) -> void:
	pl.global_position = at + Vector3(0, 0.05, 0)
	pl.velocity = Vector3.ZERO
	pl.rotation.y = atan2(-dir.x, -dir.z)
	pl.pitch = 0.0
	for i in 30:
		await process_frame


func _real(main: Node, at: Vector3, dir: Vector3, what: String) -> void:
	await _place(main, at, dir)
	var before: int = _total()
	Input.action_press("jump")
	await process_frame
	await process_frame
	Input.action_release("jump")
	var n := 0
	while climb.active() and n < 240:
		await process_frame
		n += 1
	for i in 20:
		await process_frame
	var free := ClimbProbe.fits(pl.get_world_3d().direct_space_state, pl.global_position, [pl.get_rid()])
	ok(_total() == before + 1 and climb.last_why == "" and free and pl.global_position.y > at.y + 0.4,
		"%s bei %s: oben auf %.2f m %s %s" % [what, str(at.snappedf(0.1)), pl.global_position.y - at.y, climb.last_why, ClimbProbe.last_fail if _total() == before else ""])
