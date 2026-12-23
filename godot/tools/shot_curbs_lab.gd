extends SceneTree
## Bordsteine ohne die Stadt (Auftrag 66): nur Boden und Steine, in Sekunden statt Minuten. Boden und Kantendatei dürfen von anderswo kommen
## (eine Probe von build_world.py muss dafür nicht ins Projekt).
##   VK_ICD_FILENAMES=… xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --resolution 1280x720 \
##     --script res://tools/shot_curbs_lab.gd -- --aus=/abs/ordner [--boden=/abs/ground.glb] [--kanten=/abs/curbs.bin] [--nass=1] \
##     --blick=name:x,y,z,x,y,z[;name:…]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var opts := {}
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	RenderingServer.global_shader_parameter_set("probe_an", 1.0)
	RenderingServer.global_shader_parameter_set("probe_guete", 2)
	var world := Node3D.new()
	root.add_child(world)
	var ground: Node
	if opts.has("boden"):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		doc.append_from_file(String(opts["boden"]), state)
		ground = doc.generate_scene(state)
	else:
		ground = (load("res://assets/world/ground.glb") as PackedScene).instantiate()
	for c in ground.find_children("*", "", true, false):
		var mesh: ArrayMesh = null
		if c is MeshInstance3D:
			mesh = (c as MeshInstance3D).mesh as ArrayMesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			mesh.surface_set_material(s, Mats.world_material(mesh.surface_get_material(s).resource_name))
	world.add_child(ground)
	var stones := CurbStones.new()
	world.add_child(stones)
	if opts.has("kanten"):
		stones.on = CurbStones.read(String(opts["kanten"]))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, 130.0, 0.0)
	sun.light_energy = 1.5
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.shadow_enabled = true
	world.add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.72, 0.82)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.78, 0.9)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.ssao_enabled = true
	we.environment = env
	world.add_child(we)
	if opts.has("nass"):
		Mats.set_wetness(1.0)
		Mats.set_puddles(0.5, 0.0)
	var cam := Camera3D.new()
	cam.near = 0.05
	cam.far = 900.0
	cam.fov = 70.0
	world.add_child(cam)
	cam.make_current()
	for v in String(opts["blick"]).split(";", false):
		var q := v.get_slice(":", 1).split_floats(",")
		cam.look_at_from_position(Vector3(q[0], q[1], q[2]), Vector3(q[3], q[4], q[5]))
		root.disable_3d = true
		for i in 600:
			await process_frame
			if stones.near_r > 45.9 or (not stones.on and i > 5):
				break
		root.disable_3d = false
		for i in 3:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [opts["aus"], v.get_slice(":", 0)])
		print("Bild %s, Umkreis %.0f m, %d Steine" % [v.get_slice(":", 0), stones.near_r, stones.stones_shown])
	print("fertig")
	OS.kill(OS.get_process_id())
