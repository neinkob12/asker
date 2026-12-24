extends SceneTree
## Neue Ladenfronten am Platz ohne die Stadt ansehen (Auftrag 68, docs/platz/strasse.md).
##   xvfb-run … --script res://tools/shot_strasse.gd -- --ordner=/abs --blicke="drogerie:5:20:1;cafe:3:-30:0"
## Ein Blick: Teil des Schlüssels : Abstand (m) : Seite (Grad) : Tag 1 oder Nacht 0 [: Augenhöhe [: Schwenk längs (m) [: Ziel über dem Boden]]]

var env := Environment.new()
var sun := DirectionalLight3D.new()
var cam := Camera3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _run() -> void:
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_bloom = 0.04
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	root.add_child(sun)
	cam.fov = 55.0
	root.add_child(cam)
	cam.make_current()
	PlatzLook.push()
	var f := PlatzFronten.new()
	root.add_child(f)
	f.setup(null)
	f.apply(true)
	f.finish()
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(500, 500)
	ground.mesh = plane
	ground.position.y = 0.14
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.3, 0.29, 0.28)
	gm.roughness = 0.9
	ground.material_override = gm
	root.add_child(ground)
	for e: Dictionary in f.fronts:
		var wall := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(float(e["w"]) + 1.0, 14.0, 0.6)
		wall.mesh = box
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.72, 0.68, 0.6)
		wall.material_override = wm
		wall.rotation.y = e["yaw"]
		wall.position = Vector3(e["x"], 7.0, e["z"]) - wall.basis.z * 0.31
		root.add_child(wall)
	var nr := 0
	for part in _arg("blicke", "drogerie:6:20:1").split(";", false):
		var b := part.split(":")
		var hit: Dictionary = {}
		for e: Dictionary in f.fronts:
			if String(e["key"]).contains(b[0]):
				hit = e
				break
		if hit.is_empty():
			print("unbekannt: ", b[0])
			continue
		var yaw := float(hit["yaw"])
		var out := Vector3(sin(yaw), 0, cos(yaw))
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		var side := deg_to_rad(float(b[2]))
		var day := b[3] != "0"
		var goal := Vector3(hit["x"], 0.14 + (float(b[6]) if b.size() > 6 else 1.6), hit["z"]) + right * (float(b[5]) if b.size() > 5 else 0.0)
		var d := float(b[1])
		cam.position = Vector3(goal.x, 0.14 + (float(b[4]) if b.size() > 4 else 1.65), goal.z) + (out * cos(side) + right * sin(side)) * d
		cam.look_at(goal)
		_light(day, yaw, f)
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/%02d_%s%s.png" % [_arg("ordner", "/tmp"), nr, b[0], "" if day else "_nacht"]
		root.get_texture().get_image().save_png(path)
		print("Bild: ", path)
		nr += 1
	quit(0)


func _light(day: bool, yaw: float, f: PlatzFronten) -> void:
	var sm: ProceduralSkyMaterial = env.sky.sky_material
	sm.sky_top_color = Color(0.2, 0.36, 0.62) if day else Color(0.01, 0.013, 0.03)
	sm.sky_horizon_color = Color(0.72, 0.78, 0.84) if day else Color(0.06, 0.05, 0.07)
	sm.ground_bottom_color = Color(0.2, 0.2, 0.2) if day else Color(0.02, 0.02, 0.02)
	sm.ground_horizon_color = sm.sky_horizon_color
	env.ambient_light_energy = 1.0
	sun.light_energy = 1.6 if day else 0.02
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.rotation = Vector3(deg_to_rad(-38.0), yaw + deg_to_rad(35.0), 0)
	RenderingServer.global_shader_parameter_set("probe_nacht", 0.0 if day else 1.0)
	RenderingServer.global_shader_parameter_set("probe_zenit", Vector3(0.12, 0.25, 0.55) if day else Vector3(0.004, 0.005, 0.012))
	RenderingServer.global_shader_parameter_set("probe_horizont", Vector3(0.55, 0.62, 0.7) if day else Vector3(0.03, 0.027, 0.035))
	for m: ShaderMaterial in [f.wall_mat, f.glass_mat]:
		m.set_shader_parameter("night", 0.0 if day else 1.0)
