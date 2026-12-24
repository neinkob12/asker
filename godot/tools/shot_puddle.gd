extends "res://tools/shot_cars.gd"
## Reifen in der Pfütze ohne Stadt, in Sekunden (Auftrag 67): ein Auto rollt, je Rad ein Fächer nach dem anderen.
##   … --resolution 960x540 --script tools/shot_puddle.gd -- --aus=/abs/ordner [--tempo=11]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	_scene(false)
	var mats_c = load("res://scripts/mats.gd")
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	floor_mi.mesh = plane
	floor_mi.material_override = mats_c.ground("asphalt")
	floor_mi.position.y = 0.004
	root.add_child(floor_mi)
	mats_c.set_wetness(0.8)
	mats_c.set_puddles(1.0, 0.0)
	var c := _car("kombi", load("res://scripts/car_models.gd"), mats_c)
	var fx: Node3D = load("res://scripts/details/water/splash_fx.gd").new()
	root.add_child(fx)
	var v := float(opts.get("tempo", "11"))
	var shots: Array[Image] = []
	var gap := clampf(v * 0.06, 0.4, 0.95)
	var go := {}
	for view in 3:
		var z := 6.0
		for f in 70:
			c.position = Vector3(0, 0, z)
			for side: float in [-1.0, 1.0]:
				for wz: float in [-1.35, 1.35]:
					var key := "%.0f%.0f" % [side, wz]
					go[key] = float(go.get(key, 0.0)) - v / 60.0
					var g := gap * (1.0 if wz < 0.0 else 1.8)
					if float(go[key]) <= 0.0:
						go[key] = g
						fx._side(Vector3(side * 0.86, 0.0, z + wz), Vector3(side, 0, 0), v * (1.0 if wz < 0.0 else 0.7), Vector3(0, 0, -v), g)
			z -= v / 60.0
			cam.fov = 40.0
			match view:
				0: cam.look_at_from_position(Vector3(-4.6, 1.5, z - 5.0), Vector3(-0.6, 0.35, z))
				1: cam.look_at_from_position(Vector3(4.6, 1.3, z + 1.0), Vector3(0.9, 0.35, z))
				2: cam.look_at_from_position(Vector3(-2.2, 2.0, z + 7.5), Vector3(-0.4, 0.3, z))
			RenderingServer.render_loop_enabled = f in [0, 40, 55]            # dazwischen wird nicht gezeichnet, das spart die meiste Zeit
			await process_frame
			if f in [40, 55]:
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				img.convert(Image.FORMAT_RGB8)
				shots.append(img)
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var sheet := Image.create(w * 2, h * 3, false, Image.FORMAT_RGB8)
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % 2) * w, i / 2 * h))
	sheet.save_png(String(opts.get("aus", "/tmp")) + "/pfuetze_pruef.png")
	quit()
