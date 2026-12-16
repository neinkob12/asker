extends SceneTree
## Bilder der Figuren (ohne Welt, schnell):
## xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1280x720 --script tools/shot_people.gd -- out.png [Optionen]
## Optionen: --seeds=1,2,3  --role=civil|customer|officer|dealer  --back  --evening  --anim=Idle|Walk|...  --close  --dist=6.5
## --t=<Sekunden in der Animation>  --fov=40  --turn=<Grad>

func _initialize() -> void:
	var out := "/tmp/people.png"
	var seeds: Array = []
	var role := "civil"
	var back := false
	var evening := false
	var anim := "Idle"
	var dist := 6.5
	var fov := 40.0
	var t := 0.4
	var turn := 0.0
	var close := false
	var cy := -1.0
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--seeds="):
			for x in s.substr(8).split(","):
				seeds.append(int(x))
		elif s.begins_with("--role="):
			role = s.substr(7)
		elif s == "--back":
			back = true
		elif s == "--evening":
			evening = true
		elif s == "--close":
			close = true
		elif s.begins_with("--anim="):
			anim = s.substr(7)
		elif s.begins_with("--dist="):
			dist = float(s.substr(7))
		elif s.begins_with("--fov="):
			fov = float(s.substr(6))
		elif s.begins_with("--t="):
			t = float(s.substr(4))
		elif s.begins_with("--cy="):
			cy = float(s.substr(5))
		elif s.begins_with("--turn="):
			turn = float(s.substr(7))
		elif not s.begins_with("--"):
			out = s
	if seeds.is_empty():
		for i in 12:
			seeds.append(100 + i)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var sun := DirectionalLight3D.new()
	if evening:
		env.background_color = Color(0.10, 0.12, 0.2)
		env.ambient_light_color = Color(0.32, 0.36, 0.5)
		env.ambient_light_energy = 0.9
		sun.light_color = Color(1.0, 0.62, 0.38)
		sun.light_energy = 0.9
		sun.rotation = Vector3(deg_to_rad(-14), deg_to_rad(140), 0)
	else:
		env.background_color = Color(0.55, 0.65, 0.78)
		env.ambient_light_color = Color(0.62, 0.66, 0.74)
		env.ambient_light_energy = 0.8
		sun.light_energy = 1.1
		sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(150), 0)
	sun.shadow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	root.add_child(sun)
	var floor_m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 12)
	floor_m.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.36, 0.35, 0.34)
	floor_m.material_override = fm
	root.add_child(floor_m)
	var n := seeds.size()
	var spacing := 0.85 if not close else 1.2
	var persons: Array = []
	for i in n:
		var look := PersonLook.roll(seeds[i], role)
		var p := PersonModel.instance(look)
		var sc: float = look["scale"]
		p.scale = Vector3(sc, sc, sc)
		p.position = Vector3((i - (n - 1) * 0.5) * spacing, 0, 0)
		p.rotation.y = deg_to_rad((0.0 if not back else 180.0) + turn)   # Figuren schauen nach +Z; Modell ist per glTF gedreht
		root.add_child(p)
		persons.append(p)
	var cam := Camera3D.new()
	cam.fov = fov
	cam.current = true
	root.add_child(cam)
	var h := 1.0 if not close else 1.5
	if cy > 0.0:
		h = cy
	cam.look_at_from_position(Vector3(0, h, dist), Vector3(0, h - 0.05, 0))
	await process_frame
	for i in n:
		var p: Node3D = persons[i]
		var ap := p.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap.has_animation(anim):
			ap.play(anim)
			ap.seek(t + i * 0.13, true)
			ap.pause()
		var sk := p.find_child("Skeleton3D", true, false) as Skeleton3D
		sk.advance(0.0)
	for i in 4:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out)
	print("Bild ", out)
	quit()
