extends SceneTree
## Prüft die Flucht aussteigender Fahrer über die Bordsteinkante (Auftrag 55, Strang carjack2): Ein Fahrer, der auf der Fahrbahn
## aussteigt, muss auf den Gehweg kommen und weiterlaufen, statt am Bordstein stehen zu bleiben.
##   godot --headless --path godot --script tools/check_carjack_curb.gd
## Echtes Spiel (`--systems=traffic,crime,carjack`), echtes Navigationsnetz; jeder Fall stellt ein Auto an einen anderen Ort,
## klaut es als ängstlicher Fahrer und misst Weg und Standzeit des Fahrers.

var main: Node
var cj: Node
var pl
var failures := 0
var checks := 0
var PedClass


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	await _run()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _run() -> void:
	PedClass = load("res://scripts/pedestrian.gd")
	var GS: Node = root.get_node("GameState")
	GS.save_path = "user://check_carjack_curb_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,crime,carjack", "nocustomers": "1", "nopatrol": "1", "hour": "12", "new": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	cj = main.systems.get("carjack")
	pl = main.player
	ok(main.game_ready and cj != null, "Spiel mit carjack ist bereit")
	if cj == null:
		return
	GS.invulnerable = true
	await frames(30)
	var map: RID = main.get_world_3d().navigation_map
	var worst_idle := 0.0
	var reached := 0
	var far := 0
	var near_min := 1000.0
	var total := 0
	var origins: Array = []
	var seeds := [3, 11, 29, 47, 71, 97, 131, 173]
	for s in seeds:
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var start := NavigationServer3D.map_get_random_point(map, 1, true)
		cj._abort_all()
		cj.forced_type = "scared"
		if main.current_vehicle != null:
			main.exit_vehicle()
		for v in main.vehicles.get_children():
			v.queue_free()
		pl.global_position = start + Vector3(0, 0.3, 0)
		pl.rotation.y = rng.randf() * TAU
		pl.velocity = Vector3.ZERO
		await frames(3)
		var body := cj.spawn_test_car("scared") as Node3D
		if body == null:
			continue
		await frames(2)
		var side: Vector3 = body.global_transform.basis.x * -3.0
		pl.global_position = body.global_position + side + Vector3(0, 0.3, 0)
		await frames(2)
		var Ev: Node = root.get_node("Events")
		Ev.clear_history()
		main._on_request_enter(body)
		await frames(2)
		var drv: Node3D = null
		for h in Ev.history:
			if h[0] == &"traffic_driver_out":
				drv = (h[1] as Dictionary)["driver"]
		if drv == null:
			continue
		total += 1
		origins.append(drv.global_position)
		var origin: Vector3 = drv.global_position
		var idle := 0.0
		var idle_state := -1
		var worst := 0.0
		var last := origin
		var win := 0.0
		var on_walk_t := -1.0
		var t := 0.0
		var max_d := 0.0
		while t < 12.0 and is_instance_valid(drv):
			await physics_frame
			if not is_instance_valid(drv):
				break                       # vom System entfernt (weit genug weg): zählt als entkommen
			var dt := 1.0 / float(Engine.physics_ticks_per_second)
			t += dt
			win += dt
			if win >= 0.5:
				var moved := Vector2(drv.global_position.x - last.x, drv.global_position.z - last.z).length()
				if moved < 0.4 and t > 1.0:
					idle += win
					idle_state = int(drv.state)
				else:
					idle = 0.0
				worst = maxf(worst, idle)
				last = drv.global_position
				win = 0.0
			var np := NavigationServer3D.map_get_closest_point(map, drv.global_position)
			if on_walk_t < 0.0 and Vector2(np.x - drv.global_position.x, np.z - drv.global_position.z).length() < 0.6:
				on_walk_t = t
			max_d = maxf(max_d, Vector2(drv.global_position.x - origin.x, drv.global_position.z - origin.z).length())
		print("    Fall %d: Gehweg nach %.1f s, weg vom Auto %.1f m, längste Standzeit %.1f s (Zustand %d)" % [s, on_walk_t, max_d, worst, idle_state])
		worst_idle = maxf(worst_idle, worst)
		if on_walk_t >= 0.0 and on_walk_t <= 8.0:
			reached += 1
		near_min = minf(near_min, max_d)
		if max_d >= 30.0:
			far += 1
	ok(total >= 6, "genug Fälle gestellt (%d)" % total)
	ok(reached == total, "jeder Fahrer erreicht binnen 8 s den Gehweg (%d von %d)" % [reached, total])
	ok(far >= total - 1 and near_min >= 15.0, "mindestens 30 m weg nach 12 s Luftlinie bei allen bis auf einen (%d von %d), keiner unter 15 m (%.0f m)" % [far, total, near_min])
	ok(worst_idle <= 3.0, "kein Fahrer steht länger als 3 s (%.1f s)" % worst_idle)


	# Passanten, die auf der Fahrbahn erschrecken (Schuss, Unfall), kommen ebenfalls über den Bordstein
	var walkers := 0
	var good := 0
	for o in origins:
		var ped = PedClass.new()
		main.peds.add_child(ped)
		ped.setup(500 + walkers)
		ped.global_position = o
		await frames(5)
		var from: Vector3 = o + Vector3(1.5, 0.0, 1.5)
		var start_pos: Vector3 = ped.global_position
		ped.panic(from)
		var tt := 0.0
		var peak_idle := 0.0
		var idle2 := 0.0
		var last2: Vector3 = ped.global_position
		var w := 0.0
		while tt < 6.0:
			await physics_frame
			var d := 1.0 / float(Engine.physics_ticks_per_second)
			tt += d
			w += d
			if w >= 0.5:
				idle2 = idle2 + w if Vector2(ped.global_position.x - last2.x, ped.global_position.z - last2.z).length() < 0.4 else 0.0
				peak_idle = maxf(peak_idle, idle2)
				last2 = ped.global_position
				w = 0.0
		var np := NavigationServer3D.map_get_closest_point(map, ped.global_position)
		var on_walk := Vector2(np.x - ped.global_position.x, np.z - ped.global_position.z).length() < 0.6
		var moved := Vector2(ped.global_position.x - start_pos.x, ped.global_position.z - start_pos.z).length()
		walkers += 1
		print("    Passant %d: Gehweg %s, bewegt %.1f m, längste Standzeit %.1f s, Zustand %d" % [walkers, on_walk, moved, peak_idle, int(ped.state)])
		if on_walk and moved >= 8.0 and peak_idle <= 3.0:
			good += 1
		ped.queue_free()
	ok(walkers >= 6 and good == walkers, "erschreckte Passanten von der Fahrbahn: Gehweg erreicht, weitergelaufen, nie über 3 s still (%d von %d)" % [good, walkers])
