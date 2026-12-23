extends SceneTree
## Mehrere Bilder in einem Lauf: Die Hauptszene startet einmal, dann fährt eine eigene Kamera die Standpunkte ab.
##   xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1280x720 --script tools/shoot.gd -- \
##       --out=<Ordner> --hour=18.7 --shots="name:x,y,z,yaw,pitch[,fov];name2:..."  [--cars="modell:x,z,yaw_grad:r,g,b;..."]
## x, y, z in Godot-Koordinaten (y = Augenhöhe über der Welt). Dazu gehen die Optionen der Hauptszene (--nocustomers ...).
## Mit --stats werden Draw Calls und Dreiecke je Bild ausgegeben.

var opts := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var guard := 0
	while not main.game_ready and guard < 3000:
		await process_frame
		guard += 1
	main.hud.visible = false
	if opts.has("hour"):
		main.day_night.running = false
		main.day_night.hour = float(opts["hour"])
		main.day_night.target_hour = main.day_night.hour
		main.day_night.apply()
	for c in String(opts.get("cars", "")).split(";", false):
		var p := c.split(":")
		var xz := p[1].split(",")
		var col := p[2].split(",") if p.size() > 2 else PackedStringArray(["0.55", "0.06", "0.07"])
		main.spawn_vehicle(p[0], Color(float(col[0]), float(col[1]), float(col[2])),
				Transform3D(Basis(Vector3.UP, deg_to_rad(float(xz[2]))), Vector3(float(xz[0]), 0.0, float(xz[1]))))
	for h in String(opts.get("hide", "")).split(",", false):
		var hn: Node = main.world.find_child(h, true, false)
		if hn:
			(hn as Node3D).visible = false
	main.player.set_physics_process(false)
	main.player.visible = false
	var cam := Camera3D.new()
	cam.near = 0.08
	cam.far = 1200.0
	main.add_child(cam)
	cam.make_current()
	var out := String(opts.get("out", "/tmp"))
	for s in String(opts.get("shots", "")).split(";", false):
		var colon := s.find(":")
		var name := s.substr(0, colon)
		var v := s.substr(colon + 1).split(",")
		cam.global_position = Vector3(float(v[0]), float(v[1]), float(v[2]))
		cam.rotation = Vector3(deg_to_rad(float(v[4])), deg_to_rad(float(v[3])), 0.0)
		for ring: Array in main.world.placement.get("footprints", []):
			var poly := PackedVector2Array()
			for i in range(0, ring.size() - 1, 2):
				poly.append(Vector2(ring[i], -float(ring[i + 1])))
			if poly.size() > 2 and cam.global_position.y < 12.0 and Geometry2D.is_point_in_polygon(Vector2(cam.global_position.x, cam.global_position.z), poly):
				# Wände sieht man nur von außen: von drinnen bleiben bloß die Fensterrahmen stehen
				print("ACHTUNG Bild %s: Die Kamera steht in einem Haus" % name)
		cam.fov = float(v[5]) if v.size() > 5 else 75.0
		# Der Spieler steht unter der Kamera: Ladenfronten, Rollgitter und Auslagen richten sich nach ihm (Auftrag 56).
		main.player.global_position = cam.global_position - Vector3(0.0, 1.6, 0.0)
		var fronts := get_first_node_in_group("shop_fronts")
		if fronts != null:
			fronts.call("load_near", cam.global_position)
		var shops: Node = main.systems.get("shops")
		if shops != null and shops.get("rooms") is Dictionary:
			# Läden im Haus (Auftrag 62): Ihr Raum entsteht erst, wenn jemand davor steht. Hier sofort, jedes Bild kostet ohne Grafikkarte
			for r: Node in shops.rooms.values():
				if RoomPlan.on() and shops.open_now(r.place) and r.door_at().distance_to(cam.global_position) < ShopBalance.HOUSE_BUILD:
					r.build_now()
		if shops != null and shops.get("front") != null:
			shops.front.update_all()
			shops.front.finish()
		for i in 14:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [out, name])
		if opts.has("stats"):
			print("STATS %s: draw_calls=%d tris=%d objs=%d fps=%d" % [name,
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
					Engine.get_frames_per_second()])
		print("Bild: ", name)
	quit()
