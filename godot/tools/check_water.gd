extends SceneTree
## Rhein und Pfützen (Auftrag 67, docs/wasser.md):
##   godot --headless --path godot --fixed-fps 60 --script tools/check_water.gd -- --nur=ufer,spieler,auto,leute,dinge,pfuetzen [--spur]
## ufer: Fläche, Strömung, Ausstiege, Geländer trägt · spieler: hineinspringen, treiben, überall wieder heraus, Rand, Speichern
## auto: durchs Geländer, sinken, aussteigen · leute: schwimmen, klettern, Tote · dinge: was treibt, was sinkt, Räder · pfuetzen: Spritzer, nasse Leute
## beamte (nur allein starten, braucht Fahndung und Verkehr): bleiben am Ufer, solange der Spieler schwimmt
## Ausgang 1 bei Fehlern.

const B := preload("res://scripts/details/water/water_balance.gd")

var main: Node
var water: Node
var gs: Node
var events: Node
var pl
var opts := {}
var checks := 0
var failures := 0
var serial := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", what])


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	gs = root.get_node("GameState")
	events = root.get_node("Events")
	gs.save_path = "user://check_water_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "impact,riders,climb,details,obstacles" + (",wanted,life" if String(opts.get("nur", "")).contains("beamte") else ""), "nocustomers": "1", "new": "1", "hour": "12"}
	if not String(opts.get("nur", "")).contains("beamte"):
		main.args["nopatrol"] = "1"
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 2000:
		await physics_frame
		n += 1
	main.day_night.running = false
	pl = main.player
	var det: Node = main.systems.get("details")
	water = det.parts.get("water") if det != null else null
	ok(water != null and WaterArea.ready(), "Teil Wasser ist da, Ufer %.0f m, %d Ausstiege" % [WaterArea.length, WaterArea.exits.size()])
	if water != null:
		for part: String in String(opts.get("nur", "ufer,spieler,auto,leute,dinge,pfuetzen")).split(","):
			print("\n== ", part)
			await call("_" + part)
	gs.delete_save()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _put(p: Vector3, yaw := INF) -> void:
	if pl.ride != null:
		pl.ride.leave(false)
	pl.global_position = p
	pl.velocity = Vector3.ZERO
	if yaw != INF:
		pl.rotation.y = yaw
	pl.pitch = 0.0


func _yaw_to(d: Vector3) -> float:
	return atan2(-d.x, -d.z)


func _at(s: float, off: float, y := 0.3) -> Vector3:            # `off` landeinwärts
	var f := WaterArea.frame(s)
	return (f["at"] as Vector3) + (f["land"] as Vector3) * off + Vector3(0, y, 0)


# ------------------------------------------------------------------------------------------------ Ufer

func _ufer() -> void:
	ok(WaterArea.inside(Vector3(630, -3, -300)) and not WaterArea.inside(Vector3(500, 0, -300)), "Fläche stimmt")
	var f := WaterArea.flow(Vector3(620, -3, -300))
	ok(f.z < -0.5 and f.length() < 1.2, "Strömung nach Norden: %s" % f)
	var gap := 0.0
	var s := 0.0
	while s < WaterArea.length:
		gap = maxf(gap, float(WaterArea.exit_near(_at(s, -1.0))["d"]))
		s += 1.0
	ok(gap < 9.0, "nirgends ist der nächste Ausstieg weiter als %.1f m" % gap)
	# die Oberfläche der Szene passt zu den Zahlen: Treppe und Leiter dort, wo sie gezeichnet sind
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	for x in WaterArea.exits:
		if x["kind"] != "stairs":
			continue
		var land: Vector3 = (x["at"] as Vector3) + (x["land"] as Vector3) * B.STAIR_V
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(land + Vector3(0, 1, 0), land - Vector3(0, 4, 0), 1))
		ok(not hit.is_empty() and absf((hit["position"] as Vector3).y - (B.LEVEL + 0.25)) < 0.15, "Treppe unten auf %.2f m" % (hit["position"] as Vector3).y if not hit.is_empty() else "Treppe fehlt")
	# zu Fuß hält das Geländer
	await _open_spot()
	for at in [24.0, 120.0, 250.0, 410.0]:
		_put(_at(at, 2.5), _yaw_to(-(WaterArea.frame(at)["land"] as Vector3)))
		Input.action_press("move_forward")
		Input.action_press("sprint")
		await frames(110)
		Input.action_release("move_forward")
		Input.action_release("sprint")
		var sh := WaterArea.shore(pl.global_position)
		ok(not WaterArea.inside(pl.global_position) and pl.global_position.y > -0.2, "bei %.0f m hält das Geländer (%.2f m davor)" % [at, float(sh["d"]) - B.RAIL_OFF])


func _open_spot() -> void:
	_put(_at(24.0, 3.0))
	await frames(30)


# ------------------------------------------------------------------------------------------------ Spieler

func _spieler() -> void:
	# Übers Geländer klettern
	await _open_spot()
	var land: Vector3 = WaterArea.frame(24.0)["land"]
	_put(_at(24.0, 0.95), _yaw_to(-land))
	await frames(20)
	Input.action_press("jump")
	await frames(4)
	Input.action_release("jump")
	var seen_low := 0.0
	for i in 200:
		await physics_frame
		seen_low = minf(seen_low, pl.global_position.y)
		if pl.ride != null and i > 120:
			break
	ok(pl.ride == water.swim and main.player_mode() == "swim", "über das Geländer in den Rhein (%s, tiefster Punkt %.1f)" % [main.player_mode(), seen_low])
	await frames(60)
	var eye: float = pl.camera.global_position.y - B.LEVEL
	ok(eye > 0.08 and eye < 0.4, "Augen %.2f m über dem Wasser" % eye)
	ok(gs.health > 99.0, "ein Sprung ins Wasser tut nicht weh (Gesundheit %.0f)" % gs.health)
	ok(not main.safety.enabled, "Sicherheitsnetz ruht")
	# treiben lassen
	var fy := _yaw_to(-land)
	_put_water(300.0, 30.0, fy)
	await frames(60)
	var a: Vector3 = pl.global_position
	await frames(240)
	var drift: Vector3 = pl.global_position - a
	ok(drift.z < -1.5 and drift.length() < 5.0, "treibt nach Norden: %.1f m in 4 s" % drift.length())
	# schwimmen
	a = pl.global_position
	var stream := WaterArea.flow(a) * 5.0
	Input.action_press("move_forward")
	await frames(300)
	Input.action_release("move_forward")
	var own: float = (pl.global_position - a - stream).length()
	ok(own > 4.0 and own < 8.0, "schwimmt %.1f m in 5 s aus eigener Kraft" % own)
	# überall wieder heraus: an 12 Stellen auf das Ufer zu
	var bad := 0
	var slowest := 0.0
	for i in 12:
		var s := 12.0 + i * (WaterArea.length - 40.0) / 11.0
		var t := await _swim_out(s, 9.0 if s > 60.0 else 3.0)
		slowest = maxf(slowest, t)
		if t == INF:
			bad += 1
			print("    kommt bei %.0f m nicht heraus: %s" % [s, pl.global_position])
	ok(bad == 0, "aus dem Wasser an 12 Stellen (längstens %.0f s)" % slowest)
	# der Kartenrand
	for spot: Vector3 in [Vector3(640, -3.9, -425), Vector3(652, -3.9, -200), Vector3(540, -3.9, -433)]:
		_put(spot, _yaw_to(Vector3(0, 0, -1) if spot.z < -400.0 else Vector3(1, 0, 0)))
		await frames(3)
		Input.action_press("move_forward")
		Input.action_press("sprint")
		await frames(900)
		Input.action_release("move_forward")
		Input.action_release("sprint")
		var p: Vector3 = pl.global_position
		ok(pl.ride == water.swim and p.x < 656.9 and p.z > -436.9, "am Rand kehrt die Strömung um: %.1f / %.1f" % [p.x, p.z])
	# Speichern im Wasser
	_put_water(200.0, 12.0, 0.0)
	await frames(40)
	var save: Vector3 = main._save_pos()
	ok(not WaterArea.inside(save) and save.y > 0.0, "gespeichert wird der Platz am Kai")
	_put(Vector3(0, 1, 0))
	pl.global_position = Vector3(0, 1, 0)
	await frames(30)
	ok(pl.ride == null and main.safety.enabled and pl.collision_mask != 0, "wer versetzt wird, schwimmt nicht mehr")


func _put_water(s: float, out: float, yaw: float) -> void:
	_put(_at(s, -out, -3.8), yaw)


func _swim_out(s: float, out: float) -> float:
	var land: Vector3 = WaterArea.frame(s)["land"]
	_put_water(s, out, _yaw_to(land))
	await frames(20)
	Input.action_press("move_forward")
	var t := INF
	for i in 60 * 45:
		await physics_frame
		if pl.ride == null:
			t = i / 60.0
			break
		if i % 20 == 0:                                   # schaut zum nächsten Ausstieg, wie es der Spieler täte
			var e := WaterArea.exit_near(pl.global_position)
			var d: Vector3 = WaterArea.exit_water(e) - pl.global_position
			if d.length() > 1.0 and pl.ride.climbing.is_empty():
				pl.rotation.y = _yaw_to(Vector3(d.x, 0, d.z) + (e["land"] as Vector3) * 0.6)
	Input.action_release("move_forward")
	await frames(30)
	if t != INF and WaterArea.inside(pl.global_position) and pl.global_position.y < -2.4:
		return INF
	return t


# ------------------------------------------------------------------------------------------------ Auto

func _drive_in(s: float, speed: float, model := "kombi"):
	var land: Vector3 = WaterArea.frame(s)["land"]
	_put(_at(s, 4.0))
	await frames(40)
	var v = main.spawn_vehicle(model, Color(0.5, 0.1, 0.1), Transform3D(Basis.looking_at(-land), _at(s, 9.0, 0.5)), Vector3.ZERO)
	await frames(30)
	main.enter_vehicle(v)
	v.linear_velocity = -land * speed
	return v


func _auto() -> void:
	# langsam: das Geländer hält
	var v = await _drive_in(262.0, 2.5)
	await frames(120)
	ok(is_instance_valid(v) and not WaterArea.inside(v.global_position) and v.global_position.y > -0.3, "mit 9 km/h hält das Geländer")
	main.exit_vehicle()
	v.queue_free()
	await frames(10)
	# schnell: durch
	gs.health = 100.0
	v = await _drive_in(262.0, 13.0)
	var before: int = water.fx.count["splash"]
	var nose := 0.0
	var out_at := INF
	var engine_off := INF
	var t_in := INF
	var gone := INF
	var v0 := 0.0
	var start: Vector3 = v.global_position
	var last_y := 0.0
	for i in 60 * 40:
		await physics_frame
		if not is_instance_valid(v) or v.is_queued_for_deletion():
			gone = i / 60.0
			break
		if opts.has("spur") and i % 30 == 0:
			print("    %.1f s  %s  %.1f m/s  Nase %.0f" % [i / 60.0, v.global_position, v.linear_velocity.length(), rad_to_deg(asin(clampf(v.global_basis.z.y, -1.0, 1.0)))])
		if t_in == INF and v.global_position.y < B.LEVEL:
			t_in = i / 60.0
			v0 = v.linear_velocity.length()
		if t_in != INF:
			nose = maxf(nose, rad_to_deg(asin(clampf(v.global_basis.z.y, -1.0, 1.0))))
			last_y = v.global_position.y
		if engine_off == INF and v.flooded:
			engine_off = i / 60.0
		if out_at == INF and main.current_vehicle == null:
			out_at = i / 60.0
	ok(t_in < 3.0, "durchs Geländer ins Wasser nach %.1f s (noch %.0f km/h)" % [t_in, v0 * 3.6])
	ok(int(water.fx.count["splash"]) > before, "es spritzt")
	ok(engine_off < t_in + 4.0, "Motor aus nach %.1f s im Wasser" % (engine_off - t_in))
	ok(nose > 8.0, "die Nase geht zuerst unter (%.0f°)" % nose)
	ok(out_at - t_in > 4.0 and out_at - t_in < 14.0, "der Spieler kommt nach %.1f s heraus" % (out_at - t_in))
	await frames(30)
	ok(pl.ride == water.swim, "und schwimmt (%s)" % main.player_mode())
	ok(gone - t_in > 9.0 and gone - t_in < 34.0, "Wagen nach %.0f s verschwunden, zuletzt %.1f m" % [gone - t_in, last_y])
	ok(gs.health > 60.0, "Gesundheit %.0f" % gs.health)
	# vorher von Hand aussteigen
	_put(_at(330.0, 4.0))
	v = await _drive_in(330.0, 14.0, "klein")
	await frames(200)
	if main.current_vehicle != null:
		main.exit_vehicle()
	await frames(40)
	ok(pl.ride == water.swim or not WaterArea.inside(pl.global_position), "selbst aussteigen geht jederzeit (%s)" % main.player_mode())
	# leer hinein, Motorrad hinterher
	var land: Vector3 = WaterArea.frame(200.0)["land"]
	_put(_at(200.0, 4.0))
	await frames(20)
	var bike := TwoWheeler.new()
	main.vehicles.add_child(bike)
	bike.setup("motorbike", 11)
	bike.global_position = _at(200.0, 9.0, 0.3)
	bike.rotation.y = _yaw_to(-land)
	main.riding.wheelers.append(bike)
	if main.riding != null:
		main.riding.mount(bike)
		await frames(5)
		bike.global_position = _at(200.0, -3.0, -2.5)
		await frames(20)
		ok(main.riding.mounted == null and pl.ride == water.swim, "vom Motorrad ins Wasser: der Spieler schwimmt")
		await frames(60)
		ok(not is_instance_valid(bike) or bike.global_position.y < -2.7, "ein Motorrad sinkt")


# ------------------------------------------------------------------------------------------------ Leute

func _ped(at: Vector3):
	var P: GDScript = load("res://scripts/pedestrian.gd")
	var p = P.new()
	main.peds.add_child(p)
	serial += 1
	p.setup(6700 + serial, {}, "civil")
	p.global_position = at
	return p


func _leute() -> void:
	_put(_at(290.0, 6.0))
	await frames(20)
	var list := []
	for i in 4:
		var s := 270.0 + i * 12.0
		var p = _ped(_at(s, -2.0 - i * 2.0, 0.2))
		await frames(2)
		p.start_ragdoll(-(WaterArea.frame(s)["land"] as Vector3) * 3.0 + Vector3(0, 1, 0))
		list.append(p)
	var dead = _ped(_at(320.0, -4.0, 0.2))
	await frames(2)
	var marks := {}
	for p in list:
		var m := BoneAttachment3D.new()               # Haltung nach allen Schichten
		m.bone_name = "DEF-head"
		p.skeleton.add_child(m)
		marks[p.get_instance_id()] = m
	dead.die(Vector3(1, 1, 0)) if dead.has_method("die") else null
	var phases := {}
	var ashore := {}
	var head := []
	var t := 0.0
	for i in 60 * 60:
		await physics_frame
		t = i / 60.0
		for sw in water.people:
			phases[sw.phase] = true
			if sw.phase == "swim" and sw.t > 1.5 and i % 10 == 0:
				if marks.has(sw.id) and is_instance_valid(marks[sw.id]):
					head.append(marks[sw.id].global_position.y - B.LEVEL)
		for p in list:
			if is_instance_valid(p) and p.climber == null and p.global_position.y > -0.3 and i > 200:
				ashore[p] = true
		if ashore.size() == list.size():
			break
		if opts.has("spur") and i % 120 == 0:
			for sw in water.people:
				var p = instance_from_id(sw.id)
				print("    %.0f s  %s  %s" % [t, sw.phase, p.global_position])
	ok(phases.has("swim") and phases.has("ladder") and phases.has("over"), "Abläufe: %s" % [phases.keys()])
	ok(ashore.size() == list.size(), "%d von %d wieder am Ufer nach %.0f s" % [ashore.size(), list.size(), t])
	head.sort()
	ok(head.size() > 10 and head[head.size() / 2] > -0.12 and head[head.size() / 2] < 0.3, "Köpfe an der Oberfläche: im Mittel %.2f m" % (head[head.size() / 2] if head.size() > 0 else -9.0))
	await frames(120)
	var ok_state := 0
	for p in list:
		if is_instance_valid(p) and p.collision_layer == 8 and p.on_feet() and p.global_position.y > -0.3:
			ok_state += 1
		else:
			print("    ", [p.global_position, p.state, p.collision_layer] if is_instance_valid(p) else "weg")
	ok(ok_state == list.size(), "danach laufen sie wieder (%d)" % ok_state)
	if is_instance_valid(dead):
		var y: float = dead._hips_world().y - B.LEVEL
		ok(dead.dead and y > -0.8 and y < 0.2, "ein Toter treibt (%.2f m)" % y)
		_put(Vector3(0, 1, 0))
		for sw in water.people:
			sw.age = 200.0
		await frames(90)
		for sw in water.people:
			var p = instance_from_id(sw.id)
			print("    noch da: ", "der Tote " if p == dead else "jemand anders ", p.has_meta("water_from"), " ", sw.phase, " ", p.global_position if p != null else null, " sichtbar ", sw.seen, " Alter ", sw.age)
		ok(water.people.is_empty(), "und ist weg, wenn niemand hinsieht")


# ------------------------------------------------------------------------------------------------ Dinge

func _dinge() -> void:
	_put(_at(300.0, 3.0))
	await frames(20)
	var kinds := {"crate": true, "bottle": true, "cone": true, "chair": true}
	var bodies := {}
	var i := 0
	for k: String in kinds:
		if not main.physprops.is_physical(k) and not k in ["crate", "bottle"]:
			print("    (kein Modell: %s)" % k)
			continue
		var b = main.physprops.make_body(k, Transform3D(Basis.IDENTITY, _at(296.0 + i * 1.6, -4.0, 0.5)))
		b.freeze = false
		bodies[k] = b
		i += 1
	var iron := RigidBody3D.new()
	iron.mass = 20.0
	iron.collision_layer = 32
	iron.set_meta("water_kind", "metal")
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = Vector3(0.3, 0.3, 0.3)
	iron.add_child(cs)
	main.add_child(iron)
	iron.global_position = _at(290.0, -4.0, 0.5)
	await frames(420)
	for k: String in bodies:
		if not is_instance_valid(bodies[k]):
			ok(false, "%s ist verschwunden" % k)
			continue
		var y: float = bodies[k].global_position.y - B.LEVEL
		ok(y > -0.9 and y < 0.5, "%s treibt (%.2f m), %.2f m/s" % [k, y, bodies[k].linear_velocity.length()])
	ok(not is_instance_valid(iron), "Eisen geht unter")
	ok(water.things.items.size() <= B.BODIES_MAX, "%d Dinge im Wasser" % water.things.items.size())
	for n in 30:
		var b = main.physprops.make_body("bottle", Transform3D(Basis.IDENTITY, _at(280.0 + n * 0.4, -5.0, 0.2)))
		b.freeze = false
	await frames(200)
	ok(water.things.items.size() <= B.BODIES_MAX, "Obergrenze hält: %d" % water.things.items.size())
	print("    Physik des Teils Wasser: %.0f µs je Schritt, Spitze %.0f" % [water.physics_us, water.physics_peak])


# ------------------------------------------------------------------------------------------------ Pfützen

func _find_puddle(amount: float) -> Vector3:
	var P: GDScript = load("res://scripts/details/water/puddles.gd")
	var sfx: Node = root.get_node("Sfx")
	for r in range(4, 60, 2):
		for a in 24:
			var at := Vector3(20, 0, 60) + Vector3(cos(a * TAU / 24.0), 0, sin(a * TAU / 24.0)) * r
			if P.depth_at(at.x, at.z, amount) > 0.9 and sfx.surface_at(at) == "asphalt":
				return at
	return Vector3.INF


func _pfuetzen() -> void:
	var pud: Node = main.systems["details"].parts["puddles"]
	var P: GDScript = load("res://scripts/details/water/puddles.gd")
	Mats.set_puddles(0.0, 0.0)
	ok(P.depth_at(3.0, 4.0, 0.0) == 0.0, "trocken: keine Pfütze")
	var hit := 0
	for i in 2000:
		if P.depth_at(i * 0.37, i * 0.91, 1.0) > 0.5:
			hit += 1
	ok(hit > 40 and hit < 1400, "bei vollem Regen steht auf %.0f %% der Fläche Wasser" % (hit / 20.0))
	Mats.set_puddles(1.0, 0.0)
	var at := _find_puddle(1.0)
	ok(at != Vector3.INF, "Pfütze gefunden bei %s" % at)
	if at == Vector3.INF:
		return
	_put(at + Vector3(12, 1, 0))
	await frames(20)
	var ped = _ped(at + Vector3(0, 0.3, 2.3))
	await frames(5)
	ped.stand_still()
	pud._look = 0.0
	await frames(2)
	# ein Rad rollt durch die Pfütze, wie es das Auto meldet
	var n0: int = pud.stats["wheels"]
	for i in 40:
		pud._wheel(1, at + Vector3(-5.0 + i * 0.25, 0, 0), Vector3(0, 0, 1), Vector3(12, 0, 0), 0.2, true)
		pud._wheel(2, at + Vector3(-5.0 + i * 0.25, 0, 0), Vector3(0, 0, 1), Vector3(12, 0, 0), 0.2, false)
	for i in 60:
		pud._wheel(2, at + Vector3(5.0 + i * 0.25, 0, 0), Vector3(0, 0, 1), Vector3(12, 0, 0), 0.2, false)
	ok(int(pud.stats["wheels"]) > n0, "es spritzt (%d Stöße)" % (int(pud.stats["wheels"]) - n0))
	ok(int(pud.stats["wet"]) >= 1, "wer daneben steht, wird nass")
	ok(pud._tracks.visible_instance_count > 4, "nasse Spur: %d Stücke" % pud._tracks.visible_instance_count)
	# echtes Auto
	n0 = pud.stats["wheels"]
	var v = main.spawn_vehicle("klein", Color(0.2, 0.3, 0.4), Transform3D(Basis.looking_at(Vector3(-1, 0, 0)), at + Vector3(10, 0.5, 0.75)), Vector3.ZERO)
	await frames(30)
	main.enter_vehicle(v)
	v.linear_velocity = Vector3(-10, 0, 0)
	await frames(110)
	ok(int(pud.stats["wheels"]) > n0, "auch unter einem echten Auto (%d)" % (int(pud.stats["wheels"]) - n0))
	main.exit_vehicle()
	# trocken: nichts
	Mats.set_puddles(0.0, 0.0)
	await frames(5)
	n0 = pud.stats["wheels"]
	await frames(30)
	ok(int(pud.stats["wheels"]) == n0, "im Trockenen spritzt nichts")
	print("    Pfützen: %.0f µs je Schritt" % pud.cost_us)


# ------------------------------------------------------------------------------------------------ Beamte

func _beamte() -> void:
	var wanted: Node = main.systems.get("wanted")
	_put(_at(290.0, 5.0))
	await frames(60)
	wanted.set_level(2)
	var k := 0
	for c in main.patrol.all_cops():                    # wer Streife geht, steht jetzt hier
		c.global_position = _at(278.0 - k * 2.0, 5.0, 0.2)
		k += 1
	await frames(120)
	print("    Beamte vor dem Sprung: ", k, ", Verfolgung ", main.patrol.chasing)
	_put_water(290.0, 9.0, 0.0)
	var wet := 0
	var near := INF
	for i in 60 * 25:
		await physics_frame
		gs.health = 100.0
		if i % 30 == 0:
			if i % 120 == 0:
				wanted.set_level(2)
			for c in main.patrol.all_cops():
				if is_instance_valid(c) and c.is_inside_tree():
					if WaterArea.inside(c.global_position) and c.global_position.y < -0.5:
						wet += 1
					near = minf(near, c.global_position.distance_to(pl.global_position))
	ok(pl.ride == water.swim, "der Spieler schwimmt noch (%s), Stufe %d" % [main.player_mode(), wanted.level])
	ok(wet == 0, "kein Beamter springt hinterher (am nächsten: %.1f m)" % near)
	ok(near < 60.0, "sie warten am Ufer")
