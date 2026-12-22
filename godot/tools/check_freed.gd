extends SceneTree
## Belastung für freigegebene Figuren (Auftrag 56, Absturz Signal 11): schlägt, erschießt, überfährt, belebt und gibt hunderte Passanten
## frei, während alle Systeme laufen, und zwar in jedem Zustand (mitten im Sturz, beim Aufstehen, an der Waffe).
##   godot --headless --path godot --fixed-fps 60 --script res://tools/check_freed.gd -- [--bilder=3600] [--seed=1] [--systems=all]
## Ein Methodenaufruf auf ein freigegebenes Objekt beendet Godot ohne Debugger mit Signal 11 (Lesen einer Variablen meldet nur einen
## Fehler). Mit Debugger wird daraus eine Meldung mit Ort: `yes c | godot -d --headless …`. Beides muss sauber sein.

var main: Node
var rng := RandomNumberGenerator.new()
var opts := {}
var n := {"schlag": 0, "schuss": 0, "sturz": 0, "auto": 0, "frei": 0, "neu": 0, "sprung": 0, "wieder": 0, "beamte": 0}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	rng.seed = int(opts.get("seed", "1"))
	seed(int(opts.get("seed", "1")))
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_freed_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": String(opts.get("systems", "all")), "new": "1", "hour": "18.7"}
	root.add_child(main)
	var guard := 0
	while not main.game_ready and guard < 3000:
		await process_frame
		guard += 1
	var home: Vector3 = main.player.global_position
	var frames := int(opts.get("bilder", "3600"))
	var mgr: Node = main.peds
	for i in frames:
		gs.set("health", 100.0)
		if main.patrol != null:
			main.patrol.arrest_pending = true          # keine Festnahme: der Lauf soll weitergehen
		if i % 4 == 0:
			_abuse(mgr)
		if i % 25 == 0:
			_run_over()
		if i % 40 == 20:
			_release(mgr)
		if i % 60 == 30:
			while mgr.pool.size() > 0 and mgr.peds.size() < 30:
				var r: Dictionary = mgr.pool[0]
				r["pos"] = _near(9.0)
				mgr.wake_record(r)
				n["neu"] += 1
		if i % 900 == 899:
			# weit weg und zurück: Laden nach Bedarf räumt alles hinter dem Spieler ab
			n["sprung"] += 1
			main.player.global_position = home + (Vector3(180, 0.5, -160) if n["sprung"] % 2 == 1 else Vector3(0, 0.3, 0))
		if i % 1200 == 1199:
			for w in [main.systems.get("wanted")]:
				if w != null:
					w.call("set_level", rng.randi_range(1, 4))
		if i % 300 == 299:
			print("  Bild %d nach %.0f s, Figuren %d, Beamte %d, Stern %s, Spieler am Boden %s" % [i + 1, Time.get_ticks_msec() / 1000.0, _all().size(),
					main.patrol.all_cops().size(), str(main.systems["wanted"].get("level")) if main.systems.has("wanted") else "-", gs.get("down")])
		await process_frame
	print("Belastung: ", n)
	print("OK     %d Bilder ohne Absturz" % frames)
	quit(0)


func _all() -> Array:
	return get_nodes_in_group("pedestrians").filter(func(p): return p.has_method("take_shot") and not p.is_queued_for_deletion())


func _near(r: float) -> Vector3:
	var a := rng.randf() * TAU
	var pl: Vector3 = main.player.global_position
	var map: RID = main.player.get_world_3d().navigation_map
	return NavigationServer3D.map_get_closest_point(map, pl + Vector3(cos(a), 0, sin(a)) * rng.randf_range(1.5, r)) + Vector3(0, 0.05, 0)


func _abuse(_mgr: Node) -> void:
	var list := _all()
	if list.is_empty():
		return
	var p = list[rng.randi() % list.size()]
	var pl: Vector3 = main.player.global_position
	var dir := Vector3(rng.randf_range(-1, 1), 0.2, rng.randf_range(-1, 1)).normalized()
	if p.role == "officer":
		n["beamte"] += 1
	match rng.randi() % 8:
		0, 1:
			p.hit(dir)
			n["schlag"] += 1
		2:
			p.take_shot(dir, 200.0 if rng.randf() < 0.4 else 25.0, pl, p.global_position + Vector3(0, rng.randf_range(0.3, 1.6), 0))
			root.get_node("Events").send("weapon_fired", {"pos": pl, "loudness": 60.0})
			n["schuss"] += 1
		3:
			if not p.dead:
				p.start_ragdoll(dir * rng.randf_range(1, 9) + Vector3(0, 2, 0))
				n["sturz"] += 1
		4:
			p.threaten(pl)
		5:
			p.panic(pl)
		6:
			if int(p.state) == 4 or p.dead:            # am Boden: weg und an anderer Stelle neu (oder ganz frei)
				p.state_time = 1.0e6
				n["wieder"] += 1
		7:
			p.global_position = _near(6.0)
			p.velocity = Vector3.ZERO
	# der Spieler schlägt und zielt selbst: seine Listen halten Figuren über mehrere Bilder
	if rng.randf() < 0.3:
		main.player.punch_now(rng.randf())
	# wer am Boden liegt, geht irgendwann ganz weg: Beamte, Kunden und Verkäufer werden dabei freigegeben (`retired`)
	if rng.randf() < 0.25:
		for q in list:
			if q.role != "civil" and (q.dead or int(q.state) == 4):
				q.state_time = 1.0e6
				n["wieder"] += 1
				break


func _run_over() -> void:
	var list := _all()
	var cars := get_nodes_in_group("traffic_vehicles")
	if list.is_empty() or cars.is_empty():
		return
	var p: Node3D = list[rng.randi() % list.size()]
	var car: Node3D = cars[rng.randi() % cars.size()]
	var a := rng.randf() * TAU
	var from: Vector3 = p.global_position + Vector3(cos(a) * 5.0, 0.6, sin(a) * 5.0)
	car.look_at_from_position(from, p.global_position + Vector3(0, 0.6, 0), Vector3.UP)
	if car is RigidBody3D:
		(car as RigidBody3D).linear_velocity = -car.global_transform.basis.z * 17.0
	elif "velocity" in car:
		car.set("velocity", -car.global_transform.basis.z * 17.0)
	n["auto"] += 1


## Gibt Figuren frei, egal was sie gerade tun: der härteste Fall für alle, die sie über mehrere Bilder festhalten.
func _release(mgr: Node) -> void:
	var live: Array = mgr.peds.duplicate()
	for k in mini(3, live.size()):
		var p = live[rng.randi() % live.size()]
		if is_instance_valid(p) and mgr.pool_ped(p):
			n["frei"] += 1
