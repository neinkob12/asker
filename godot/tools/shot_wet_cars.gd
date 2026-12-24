extends SceneTree
## Autos im Regen ohne Stadt (Auftrag 67): trocken, im Regen mit laufenden Wischern, schmutzig, gewaschen.
##   tools/shot_wet_cars.gd -- --aus=<ordner> [--autos=klein,van,coupe]
var cam: Camera3D


func _initialize() -> void:
	var out := "/tmp"
	var names := ["klein", "van", "coupe"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--aus="):
			out = a.substr(6)
		elif a.begins_with("--autos="):
			names = Array(a.substr(8).split(","))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.35, 0.40, 0.46)
	psm.sky_horizon_color = Color(0.60, 0.62, 0.64)
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(-150), 0)
	sun.light_energy = 0.9
	root.add_child(sun)
	cam = Camera3D.new()
	cam.near = 0.05
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	for i in 3:
		await process_frame
	var sheet := Image.create(root.size.x * 4, root.size.y * names.size(), false, Image.FORMAT_RGB8)
	for r in names.size():
		var info := CarModels.parts(names[r])
		var mi := MeshInstance3D.new()
		mi.mesh = info["body"]
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_name(s) == "paint":
				mi.set_surface_override_material(s, Mats.paint(Color(0.55, 0.06, 0.05) if r % 2 == 0 else Color(0.8, 0.8, 0.78)))
		root.add_child(mi)
		print(names[r], " Wischer-Dreiecke ersetzt: ", CarScreen._mats[names[r]]["frame"].get("taken"), " ", CarScreen._mats[names[r]]["frame"])
		var mid: Vector3 = CarScreen._mats[names[r]]["frame"]["w_mitte"]
		for c in 4:
			# trocken und liegend, Regen mitten im Zug, Regen am Anschlag, schmutzig
			var rain := 1.0 if c in [1, 2] else 0.0
			RenderingServer.global_shader_parameter_set("wetter_nass", rain)
			RenderingServer.global_shader_parameter_set("wetter_regen", rain)
			mi.set_instance_shader_parameter("wischen", 1.0 if c > 0 else 0.0)
			mi.set_instance_shader_parameter("schmutz", 0.95 if c == 3 else 0.35)
			for m: Dictionary in CarScreen.all_materials():
				for k: String in ["glass", "plastic"]:
					RenderingServer.global_shader_parameter_set("wischer_uhr", [0.0, 0.22, 0.5, 0.0][c])
			cam.position = mid + (Vector3(-0.5, 0.35, -1.25) if c < 3 else Vector3(-2.6, 0.2, -2.2))
			cam.look_at(mid + (Vector3(0, -0.12, 0) if c < 3 else Vector3(0, -0.5, 0.6)))
			for i in 4:
				await process_frame
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, root.size), Vector2i(c * root.size.x, r * root.size.y))
		mi.free()
	sheet.save_png(out + "/nasse_autos.png")
	quit()
