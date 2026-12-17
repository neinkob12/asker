extends SceneTree
## Auto-Vorschau ohne die Stadt: stellt die Fahrzeugmodelle nebeneinander (obere Reihe die alten, untere die aus `assets/vehicles/kenney/`)
## und speichert ein Bild. Dauert Sekunden.
##   godot --path godot --rendering-driver vulkan --resolution 1600x700 --script tools/shot_cars.gd -- --bild=/abs/pfad.png
## Weitere Angaben: --blick=vorn|seite|oben, --nacht=1, --nur=klein,suv

const COLORS := [Color(0.72, 0.12, 0.1), Color(0.12, 0.3, 0.6), Color(0.85, 0.85, 0.82), Color(0.1, 0.1, 0.12), Color(0.9, 0.62, 0.1), Color(0.2, 0.5, 0.3)]


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _place(folder: String, names: Array, row: float) -> void:
	CarModels.use_folder(folder)
	for i in names.size():
		var m: ArrayMesh = CarModels.merged(names[i])
		var mi := MeshInstance3D.new()
		mi.mesh = m
		for s in m.get_surface_count():
			if m.surface_get_name(s) == "paint":
				mi.set_surface_override_material(s, Mats.paint(COLORS[i % COLORS.size()]))
		mi.position = Vector3(i * 3.6, 0, row)
		mi.rotation.y = deg_to_rad(-35.0)
		root.add_child(mi)


func _run() -> void:
	var night := _arg("nacht", "0") == "1"
	var names: Array = (_arg("nur", "").split(",") if _arg("nur", "") != "" else CarModels.NAMES)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.7, 0.88) if not night else Color(0.03, 0.04, 0.08)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.85) if not night else Color(0.3, 0.4, 0.66)
	env.ambient_light_energy = 0.6 if not night else 0.3
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(-40), 0)
	sun.light_energy = 1.4 if not night else 0.2
	sun.shadow_enabled = true
	root.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(60, 30)
	floor_mi.mesh = pl
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.22, 0.22, 0.25)
	floor_mi.material_override = fm
	floor_mi.position = Vector3(8, 0, 4)
	root.add_child(floor_mi)
	_place("", names, 0.0)
	_place("kenney", names, 7.0)
	var cam := Camera3D.new()
	cam.fov = 40.0
	root.add_child(cam)
	var cx := (names.size() - 1) * 1.8
	match _arg("blick", "vorn"):
		"seite":
			cam.position = Vector3(cx, 2.2, 22.0)
		"oben":
			cam.position = Vector3(cx, 26.0, 8.0)
		_:
			cam.position = Vector3(cx - 6.0, 6.0, 20.0)
	cam.look_at(Vector3(cx, 0.8, 3.5))
	cam.make_current()
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var out := _arg("bild", "")
	if out != "":
		root.get_texture().get_image().save_png(out)
		print("Bild gespeichert: %s" % out)
	quit(0)
