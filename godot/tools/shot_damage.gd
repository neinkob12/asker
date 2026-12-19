extends SceneTree
## Bilder vom Auto-Schaden: drei Autos nebeneinander (heil, mittlerer Schaden, Schrott) auf dem Platz.
##   xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1280x720 --script tools/shot_damage.gd -- --out=<Ordner> [--hour=22]
## Außerdem ein Bild mit umgeworfenen Tonnen und rollenden Flaschen (`--props`).

var opts := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none", "nocustomers": "1", "nopatrol": "1"}
	root.add_child(main)
	var guard := 0
	while not main.game_ready and guard < 3000:
		await process_frame
		guard += 1
	main.hud.visible = false
	main.day_night.running = false
	main.day_night.hour = float(opts.get("hour", "18.7"))
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	main.player.set_physics_process(false)
	main.player.visible = false
	var out := String(opts.get("out", "/tmp"))
	# freie Fläche weit draußen (Straße aus Asphaltfarbe), damit nichts im Weg steht
	var fb := StaticBody3D.new()
	fb.collision_layer = 1
	var fcs := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(300, 2, 300)
	fcs.shape = fbox
	fb.add_child(fcs)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	fm.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.2, 0.2, 0.22)
	fmat.roughness = 0.9
	fm.material_override = fmat
	fm.position = Vector3(0, 1.0, 0)
	fb.add_child(fm)
	fb.position = Vector3(0, -1, 3000)
	main.add_child(fb)
	var base := Vector3(0.0, 0.0, 3000.0)
	var cars := []
	var levels := [0.0, 45.0, 100.0]
	var models := String(opts.get("models", "kombi,kombi,kombi")).split(",")
	for i in 3:
		var v = main.spawn_vehicle(models[i], Color(0.12, 0.3, 0.55), Transform3D(Basis(Vector3.UP, PI + 0.0), base + Vector3(-5.5 + i * 5.5, 0, 0)))
		cars.append(v)
	for i in 30:
		await physics_frame
	print("autos stehen")
	main.day_night.apply()
	for i in 3:
		var v = cars[i]
		if levels[i] > 0.0:
			# Treffer vorn links und mittig
			v.apply_damage(levels[i] * 0.55, Vector3(-0.6, 0.6, -v.size.z * 0.5))
			v.apply_damage(levels[i] * 0.45, Vector3(0.3, 0.6, -v.size.z * 0.5))
		v.set_night(main.day_night.night)
		if opts.has("glass") and i > 0:
			v.car_damage.set_glass_state(i)          # Mitte: gesprungen, rechts: zerstört (Scheiben bleiben dunkel und undurchsichtig)
	print("schaden gesetzt")
	for i in 20:
		await physics_frame
	var cam := Camera3D.new()
	cam.near = 0.08
	cam.far = 800.0
	main.add_child(cam)
	cam.make_current()
	var shots := String(opts.get("shots", "alle:0,2.0,3015,0,-8,62;schraeg:9,1.5,3009,40,-6,55;nah:5.5,1.1,3006.5,0,-4,50")).split(";")
	for s in shots:
		var colon := s.find(":")
		var name := s.substr(0, colon)
		var v := s.substr(colon + 1).split(",")
		cam.global_position = Vector3(float(v[0]), float(v[1]), float(v[2]))
		cam.rotation = Vector3(deg_to_rad(float(v[4])), deg_to_rad(float(v[3])), 0.0)
		cam.fov = float(v[5]) if v.size() > 5 else 70.0
		for i in 16:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
		print("Bild: ", name)
	quit()
