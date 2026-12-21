extends SceneTree
## Belastungsprobe (Leistung, Rückmeldung vom 20.12.2026: „15 FPS, wenn viel los ist“): stellt die Lagen nach, in denen das Spiel
## einbricht, und misst je Lage die Zeit eines Bildes, aufgeteilt in Skripte (`_process`), Physikschritt und Rest.
##   godot --headless --path godot --fixed-fps 60 --script tools/perf_stress.gd -- [--frames=240] [--lagen=ruhig,menge,schuesse,crash,stau]
## `--fixed-fps 60` macht jedes Bild zu genau einem Physikschritt: Dann ist die Bilddauer die reine Rechenzeit (ohne Grafikkarte).
## Lagen:
##   ruhig     Spieler steht am Platz, normales Leben
##   menge     40 Passanten stehen dicht um den Spieler (Ausweichen, Blicke, Animationen)
##   schuesse  danach 25 von ihnen tot oder angeschossen (Ragdolls, Blut, Flucht der anderen)
##   crash     ein Auto fährt mit 70 km/h in die Menge und gegen eine Wand
##   stau      alle Fahrzeuge in 60 m stehen (Verkehr hält an)
## Ausgabe: Tabelle mit Mittel, 95-%-Wert und Größtwert der Bilddauer in ms, dazu Physik-Paare, aktive Körper und Figuren.

var main: Node
var opts := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://perf_stress_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": String(opts.get("systems", "all")), "new": "1", "hour": String(opts.get("stunde", "18.7"))}
	for k in ["stream", "akteure"]:
		if opts.has(k):
			main.args[k] = String(opts[k])
	root.add_child(main)
	var guard := 0
	while not main.game_ready and guard < 3000:
		await process_frame
		guard += 1
	main.day_night.running = false
	for i in 120:
		await process_frame
	var frames := int(opts.get("frames", "240"))
	var wanted := String(opts.get("lagen", "ruhig,menge,schuesse,crash,stau")).split(",")
	if opts.has("bild"):
		# Mit Bild (xvfb und Vulkan, auch Lavapipe): Kamera des Spielers misst Draw Calls, Dreiecke und die CPU-Zeit des Renderers
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print("%-10s %7s %7s %7s %7s %7s %6s %6s %6s %6s" % ["Lage", "mittel", "p95", "max", "skript", "physik", "paare", "aktiv", "fig", "ragd"])
	var crowd: Array = []
	for lage in wanted:
		match lage:
			"ruhig":
				pass
			"menge":
				crowd = _gather_crowd(40)
			"schuesse":
				if crowd.is_empty():
					crowd = _gather_crowd(40)
				_shoot(crowd, 25)
			"crash":
				_crash()
			"stau":
				_jam()
			"beule":
				_dent_cost()
				continue
			"bau":
				_build_cost()
				continue
		await _measure(lage, frames)
		if opts.has("bestand"):
			inventory()
	quit(0)


func _player() -> Node3D:
	return main.player as Node3D


func _peds() -> Array:
	var out: Array = []
	for n in get_nodes_in_group("pedestrians"):
		if is_instance_valid(n) and n.has_method("take_shot"):
			out.append(n)
	return out


## Holt `n` Passanten in einen Ring um den Spieler (wacht dafür den Pool auf).
func _gather_crowd(n: int) -> Array:
	var mgr: Node = main.peds
	if mgr != null and mgr.has_method("wake_all"):
		mgr.call("wake_all")
	var pl := _player()
	var peds := _peds().filter(func(p): return p.role == "civil")
	peds.sort_custom(func(a, b): return a.global_position.distance_to(pl.global_position) < b.global_position.distance_to(pl.global_position))
	var got: Array = peds.slice(0, n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var map: RID = pl.get_world_3d().navigation_map
	for i in got.size():
		var p: Node3D = got[i]
		var a := rng.randf() * TAU
		var r := rng.randf_range(2.5, 9.0)
		var want := pl.global_position + Vector3(cos(a) * r, 0.0, sin(a) * r)
		p.global_position = NavigationServer3D.map_get_closest_point(map, want) + Vector3(0, 0.05, 0)
		p.velocity = Vector3.ZERO
	return got


func _shoot(crowd: Array, n: int) -> void:
	var pl := _player()
	var i := 0
	for p in crowd:
		if i >= n or not is_instance_valid(p):
			break
		var dir: Vector3 = (p.global_position - pl.global_position).normalized()
		var hit_pos: Vector3 = p.global_position + Vector3(0, 1.3 if i % 2 == 0 else 0.6, 0)
		p.take_shot(dir, 200.0 if i % 3 != 2 else 30.0, pl.global_position, hit_pos)
		i += 1


func _crash() -> void:
	var pl := _player()
	var best: Node3D = null
	var bd := INF
	for v in get_nodes_in_group("traffic_vehicles"):
		var d: float = (v as Node3D).global_position.distance_to(pl.global_position)
		if d < bd:
			bd = d
			best = v
	if best == null:
		print("(kein Fahrzeug für den Crash gefunden)")
		return
	var from := pl.global_position + Vector3(-25.0, 0.6, 0.0)
	best.global_position = from
	best.look_at(pl.global_position + Vector3(0, 0.6, 0), Vector3.UP)
	if best is RigidBody3D:
		(best as RigidBody3D).linear_velocity = -best.global_transform.basis.z * 19.0
	elif best.has_method("set") and "velocity" in best:
		best.set("velocity", -best.global_transform.basis.z * 19.0)


func _jam() -> void:
	var pl := _player()
	for v in get_nodes_in_group("traffic_vehicles"):
		if (v as Node3D).global_position.distance_to(pl.global_position) < 60.0 and "speed" in v:
			v.set("speed", 0.0)


func _measure(lage: String, frames: int) -> void:
	var times: Array = []
	var scr := 0.0
	var phy := 0.0
	var pairs := 0
	var active := 0
	var tp := Time.get_ticks_usec()
	for i in frames:
		await process_frame
		var tn := Time.get_ticks_usec()
		times.append(float(tn - tp) / 1000.0)
		tp = tn
		scr += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		phy += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		pairs = maxi(pairs, int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)))
		active = maxi(active, int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)))
	var sorted := times.duplicate()
	sorted.sort()
	var mean := 0.0
	for t in times:
		mean += float(t)
	mean /= maxf(times.size(), 1)
	var ragd := 0
	for p in _peds():
		if int(p.state) == int(load("res://scripts/pedestrian.gd").State.RAGDOLL):
			ragd += 1
	print("%-10s %7.1f %7.1f %7.1f %7.1f %7.1f %6d %6d %6d %6d" % [lage, mean, float(sorted[int(sorted.size() * 0.95)]),
			float(sorted[-1]), scr / frames, phy / frames, pairs, active, _peds().size(), ragd])
	if opts.has("bild"):
		var vp := root.get_viewport_rid()
		print("           Bild: %d Draw Calls (davon Schatten %d), %.2f Mio Dreiecke, %d Objekte, Renderer-CPU %.1f ms, Aufbau %.1f ms" % [
			RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1.0e6,
			RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
			RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.get_frame_setup_time_cpu()])


## Bestand der Physik: Körper nach Klasse und Besitzer, wie viele wach sind.
func inventory() -> void:
	var by := {}
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is PhysicsBody3D:
			var key := n.get_class()
			if n is RigidBody3D:
				key += "/" + ("schläft" if (n as RigidBody3D).sleeping else ("eingefroren" if (n as RigidBody3D).freeze else "wach"))
			if n is PhysicalBone3D:
				var sim := n.get_parent()
				key += "/" + ("aktiv" if sim is PhysicalBoneSimulator3D and (sim as PhysicalBoneSimulator3D).is_simulating_physics() else "ruhend")
			var own := n.get_parent()
			var owner_name := ""
			for k in 4:
				if own == null:
					break
				if own.get_script() != null:
					owner_name = String(own.get_script().resource_path).get_file()
					break
				own = own.get_parent()
			key += " @" + owner_name
			by[key] = int(by.get(key, 0)) + 1
	var keys := by.keys()
	keys.sort_custom(func(a, b): return by[a] > by[b])
	for k in keys.slice(0, 25):
		print("   %5d  %s" % [by[k], k])


## Was kostet eine Beule am eigenen Auto (Spitze in einem Bild)?
func _dent_cost() -> void:
	for model in ["kombi", "suv", "van"]:
		main.spawn_vehicle(model, Color(0.6, 0.1, 0.1), Transform3D(Basis(), _player().global_position + Vector3(4, 0, 4)))
	for v in get_nodes_in_group("vehicles"):
		if not v.has_method("apply_damage"):
			continue
		var verts := 0
		var cd = v.get("car_damage")
		if cd != null:
			for sf in cd.get("_surfaces"):
				verts += (sf["cur"] as PackedVector3Array).size()
		var t0 := Time.get_ticks_usec()
		v.apply_damage(30.0, Vector3(0.4, 0.5, -1.8))
		var t1 := Time.get_ticks_usec()
		v.apply_damage(60.0, Vector3(-0.6, 0.5, 1.9))
		var t2 := Time.get_ticks_usec()
		print("Beule an %s (%d Eckpunkte): %.1f ms, zweite %.1f ms" % [v.get("model_name"), verts, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0])


## Was kostet eine neue Figur (Passant aus dem Pool, Beamter, Sanitäter)?
func _build_cost() -> void:
	var mgr: Node = main.peds
	var times: Array = []
	for i in 12:
		var r := {"i": 9000 + i, "seed": 777000 + i * 13, "pos": _player().global_position + Vector3(3 + i, 0, 3), "yaw": 0.0, "name": "Probe%d" % i}
		var t0 := Time.get_ticks_usec()
		mgr.spawn_record(r)
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
	print("Neue Figur bauen (ms je Figur): ", times)
