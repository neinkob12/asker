extends SceneTree
## Bilder der Tüte im Wind ohne die Stadt (Auftrag 66): oben in der Luft bei zunehmendem Wind, unten am Boden, alles in einem Bild.
##   xvfb-run … godot --path godot --rendering-driver vulkan --resolution 1280x720 --script res://tools/film_bag.gd -- --out=<Datei>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "/tmp/tuete.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.62, 0.68, 0.74)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	we.environment.ambient_light_energy = 0.7
	we.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 140, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var floor_ := MeshInstance3D.new()
	floor_.mesh = PlaneMesh.new()
	(floor_.mesh as PlaneMesh).size = Vector2(20, 20)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.42, 0.42)
	floor_.material_override = m
	root.add_child(floor_)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.35, 3.1), Vector3(0, 0.6, 0))
	cam.fov = 46
	for row in 2:
		for i in 6:
			var b := WindBag.new()
			b.visible = true
			root.add_child(b)
			var h := 1.05 if row == 0 else 0.012
			b.position = Vector3(-1.5 + i * 0.6, h, 0.0 if row == 0 else 0.75)
			b.clock = i * 1.37
			for k in 90:
				b.flutter(1.0 / 60.0, (0.8 + i * 0.35) if row == 0 else i * 0.3, h if row == 0 else 0.0, Vector3(1.2, 0, 0.5 - i * 0.2))
	for i in 6:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out)
	quit()
