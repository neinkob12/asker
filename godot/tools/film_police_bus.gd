extends SceneTree
## Kontaktbogen „Polizei holt den Fahrgast aus dem Bus“ (Auftrag 63): oben aus den Augen des Spielers, unten von außen auf die Türen.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --fixed-fps 60 --script tools/film_police_bus.gd -- --out=/ordner [--was=bus|unwissend] [--n=6] [--abstand=1.2] [--ansichten=2]
## Schreibt police_<was>.png; je Spalte ein Zeitpunkt.

func _opt(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--" + k + "="):
			return String(a).substr(k.length() + 3)
	return d


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var gs := root.get_node("GameState")
	gs.save_path = "user://film_police_bus.json"
	gs.autosave_enabled = false
	gs.delete_save()
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,tram,transit,crime,wanted", "nocustomers": "1", "hour": "13", "new": "1"}
	root.disable_3d = true                  # erst rechnen, dann zeichnen: jedes Bild kostet in Software Sekunden
	root.add_child(main)
	while not main.game_ready:
		await physics_frame
	root.disable_3d = true
	print("Bild: bereit")
	var tr = main.systems.get("traffic")
	var w = main.systems.get("wanted")
	var ride = main.systems.get("transit")
	main.day_night.running = false
	var sim = tr.sim
	for v in sim.vehicles.duplicate():
		sim.remove_vehicle(v, "film")
	sim.enabled_density = 0.0
	sim.viewer = Vector2(1.0e5, 1.0e5)
	sim._spawn_bus(int(_opt("linie", "0")), 0.0)
	var bus = sim.vehicles[0]
	bus.rs = float(bus.stops[0]) - bus.hl + 4.0
	bus.next_stop = 1
	sim.lane_veh[bus.lane].erase(bus)
	sim._locate(bus)
	sim.lane_veh[bus.lane].append(bus)
	sim._pose(bus)
	main.player.global_position = Vector3(bus.pos.x, 0.5, bus.pos.y)
	while bus.node == null or bus.node.transit == null:
		main.player.global_position = Vector3(bus.pos.x, 9.0, bus.pos.y)      # über dem Bus, nicht davor: sonst wird er angefahren
		main.player.velocity = Vector3.ZERO
		await physics_frame
	for i in 3:
		await physics_frame
	var v = bus.node.transit
	var lp := Vector3(0.0, float(v.lay["floor"]), 7.2)
	main.player.global_position = v.to_world(lp, v.phys)
	ride._enter(v, lp)
	main.player.rotation.y = v.yaw_at(lp.z, v.phys)
	main.player.pitch = -0.12
	main.player.head.rotation.x = -0.12
	main.patrol.enabled = true
	w.set_level(3)
	w.last_known = main.player_pos()
	for k in 4:
		var p: Vector2 = sim.net.pos_at(bus.lane, minf(bus.s + 24.0 + k * 2.0, sim.net.length[bus.lane]))
		main.patrol.add_officer_at(Vector3(p.x, 0.1, p.y))
	var knows := _opt("was", "bus") == "bus"
	if knows:
		w.ride_stop._learn("Film")
	var n := int(_opt("n", "6"))
	var sheet := Image.create(640 * 3, 360 * 2 * ceili(n / 3.0), false, Image.FORMAT_RGB8)
	var cam := Camera3D.new()
	cam.fov = 62
	root.add_child(cam)
	for i in 900:
		await physics_frame
		gs.set_attention(100.0)
		if (knows and w.ride_stop.phase == "board") or (not knows and i > 90):
			break
	for k in n:
		for i in int(float(_opt("abstand", "1.2")) * 60.0):
			await physics_frame
			if w.level < 3 and not main.busy_scene:
				w.set_level(3)
		root.disable_3d = false
		var at: Vector3 = v.to_world(Vector3(float(v.door_side) * 7.5, 2.6, -4.5), v.phys)
		cam.global_position = at
		cam.look_at(v.to_world(Vector3(0.0, 1.2, 4.0), v.phys))
		for view in int(_opt("ansichten", "2")):
			(main.player.camera if view == 0 else cam).make_current()
			paused = true
			for i in 3:
				await process_frame
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(640, 360, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i(640 * (k % 3), 720 * floori(k / 3.0) + 360 * view))
			paused = false
		main.player.camera.make_current()
		root.disable_3d = true
		print("Bild %d: Ablauf %s, Bus %s %.1f m/s, Beamte im Bus %d" % [k, w.ride_stop.phase, bus.state, bus.speed, w.ride_stop._cops.filter(func(c) -> bool: return c["mode"] != "walk").size()])
	sheet.save_png("%s/police_%s.png" % [_opt("out", "."), _opt("was", "bus")])
	print("Bild fertig")
	quit()
