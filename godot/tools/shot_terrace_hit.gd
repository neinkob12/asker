extends SceneTree
## Eine echte Terrasse in der Stadt wird umgefahren, als Bilderbogen (Auftrag 66, docs/kontakt.md).
##   xvfb-run -a godot --path godot --rendering-driver vulkan --fixed-fps 60 --resolution 960x540 --script tools/shot_terrace_hit.gd -- --out=/abs/ordner [--kmh=45] [--schirm=0,5]
## Die ganze Stadt lädt mit. Bild 1 ist vor dem Wecken (nur Netz), Bild 2 geweckt und noch heil: Beide müssen gleich aussehen.

func _initialize() -> void:
	var opts := {}
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs := root.get_node("GameState")
	gs.save_path = "user://shot_terrace_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,riders,impact,finds,shops,obstacles", "nocustomers": "1", "nopatrol": "1", "new": "1", "hour": "14", "stern": "0"}
	root.add_child(main)
	RenderingServer.render_loop_enabled = false
	while not main.game_ready:
		await process_frame
	main.day_night.running = false
	var things: Node = main.systems["obstacles"].fronts
	var speed := float(opts.get("kmh", "45")) / 3.6
	var cam := Camera3D.new()
	cam.fov = 55.0
	main.add_child(cam)
	for layer in main.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	for no: String in String(opts.get("schirm", "0,5")).split(","):
		var p: Dictionary = things.shops.parasols[int(no)]
		var xf: Transform3D = p["xf"]
		var front := xf.basis.z.normalized()
		main.player.set_physics_process(false)
		main.player.global_position = xf.origin + Vector3(0, 25, 0)

		things.shops.load_near(xf.origin)
		for i in 240:
			await process_frame
		var dir := _free_way(main, xf.origin, 9.0)
		if dir == Vector3.ZERO:
			print("keine freie Anfahrt: ", no)
			continue
		var size := root.size
		var sheet := Image.create(size.x * 2, size.y * 3, false, Image.FORMAT_RGB8)
		var across := dir.cross(Vector3.UP) * (1.0 if dir.cross(Vector3.UP).dot(front) > 0.0 else -1.0)
		cam.look_at_from_position(xf.origin + across * 7.5 + dir * 1.0 + Vector3(0, 2.4, 0), xf.origin + Vector3(0, 0.9, 0) + dir * 0.6)
		await _put(sheet, 0, cam)
		things.wake(xf.origin, 6.0, true, true)
		for i in 30:
			await physics_frame
		await _put(sheet, 1, cam)
		var car = main.spawn_vehicle("limousine", Color(0.2, 0.3, 0.6), Transform3D(Basis.looking_at(dir, Vector3.UP), xf.origin - dir * 8.0 + Vector3(0, 0.1, 0)))
		main.enter_vehicle(car)
		await physics_frame
		car.linear_velocity = dir * speed
		var k := 2
		for i in 150:
			car.test_input = Vector2(1.0 if car.forward_speed() < speed else 0.0, 0.0)
			await physics_frame
			if i in [30, 38, 50, 140]:
				await _put(sheet, k, cam)
				k += 1
		sheet.save_jpg("%s/terrasse_%s.jpg" % [opts.get("out", "/tmp"), no], 0.9)
		print("Bild ", no, " ", xf.origin, " ", Time.get_ticks_msec())
		main.exit_vehicle()
		main.vehicles.remove_child(car)
		car.queue_free()
	quit()

func _put(sheet: Image, k: int, cam: Camera3D) -> void:
	cam.make_current()
	cam.force_update_transform()
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(img.get_width() * (k % 2), img.get_height() * (k / 2)))


## Richtung, aus der ein Wagen den Schirm frei erreicht (Tische, Stühle und der Schirm selbst zählen nicht).
func _free_way(main: Node, at: Vector3, run: float) -> Vector3:
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 1.0, 1.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = 1 | 4 | 128
	for k in 24:
		var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 24.0)
		var free := true
		for i in int(run) + 6:
			q.transform = Transform3D(Basis.looking_at(d, Vector3.UP), at - d * (run + 1.0 - i) + Vector3(0, 0.95, 0))
			for hit in main.get_world_3d().direct_space_state.intersect_shape(q, 6):
				free = free and (hit["collider"] is RigidBody3D and not hit["collider"] is VehicleBody3D or String((hit["collider"] as Node).get_path()).contains("ShopFronts"))
		if free:
			return d
	return Vector3.ZERO
