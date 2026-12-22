extends SceneTree
## Bildfolge echter Passanten in Bewegung (Auftrag 56, Strang figuren), ohne Welt: mehrere Figuren gehen, erschrecken und rennen los,
## die Kamera fährt mit. xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1500x420 --script tools/shot_flee.gd --
## --out=/pfad/name  [--seeds=1,2,3,4,5,6]  [--every=12] (Physikschritte zwischen zwei Bildern)  [--shots=8]  [--walk=60] (Schritte gehen
## vor dem Schuss)  [--yaw=90] (Kamera von der Seite 90, von vorn 0)  [--dist=7]  [--kind=Run_Cover] (erzwingt die Fluchthaltung)


func _opt(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--" + k + "="):
			return String(a).substr(k.length() + 3)
	return d


func _initialize() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.68, 0.76)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.74)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(38), 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(200, 1, 200)
	cs.shape = bs
	cs.position.y = -0.5
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bs.size
	mi.mesh = bm
	mi.position.y = -0.5
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial; varying vec3 w; void vertex(){ w=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; } void fragment(){ vec2 g=step(vec2(0.97),fract(w.xz)); ALBEDO=vec3(0.42)-0.12*max(g.x,g.y); }"
	m.shader = sh
	mi.material_override = m
	body.add_child(mi)
	root.add_child(body)
	var reg := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-95, 0, -95), Vector3(-95, 0, 95), Vector3(95, 0, 95), Vector3(95, 0, -95)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	reg.navigation_mesh = nm
	root.add_child(reg)
	var PedC: GDScript = load("res://scripts/pedestrian.gd")
	var peds: Array = []
	var seeds := _opt("seeds", "1,2,3,4,5,6").split(",")
	for i in seeds.size():
		var p = PedC.new()
		p.setup(int(seeds[i]))
		root.add_child(p)
		p.curious = false
		p.position = Vector3((i - (seeds.size() - 1) * 0.5) * 1.3, 0.05, 0.0) if _opt("yaw", "90") == "0" else Vector3(i * -0.7, 0.05, (i - (seeds.size() - 1) * 0.5) * 1.15)
		p.look_yaw = 0.0
		p.model.rotation.y = -p.rotation.y
		peds.append(p)
	var cam := Camera3D.new()
	cam.fov = float(_opt("fov", "14"))
	cam.current = true
	root.add_child(cam)
	await physics_frame
	var side := _opt("yaw", "90") == "90"
	for p in peds:
		p.walk_path(PackedVector3Array([p.global_position + (Vector3(0, 0, 90))]))
	var walk := int(_opt("walk", "60"))
	var every := int(_opt("every", "12"))
	var shots := int(_opt("shots", "8"))
	var dist := float(_opt("dist", "14"))
	for f in walk + every * shots:
		await physics_frame
		if f == walk:
			for p in peds:
				p.figure_life.startle_now()
				p.flee_from = p.global_position + Vector3(1.0, 0, -6.0)
				var target: Vector3 = p.global_position + Vector3(0, 0, 90)
				p._begin_flee(true)
				if _opt("kind", "") != "" and not p.motion.old:
					(p.anim_nodes["panic"] as AnimationNodeAnimation).animation = StringName("gait/" + _opt("kind", ""))
					p.motion.panic_kind = _opt("kind", "")
					p.motion.panic_want = 1.0
					p.motion.panic_left = 9.0
				p.set_meta("t", target)
		if f >= walk and _opt("free", "0") == "0":
			for p in peds:
				# ohne Netz: auf den Zielpunkt zu, mit dem Tempo der Flucht
				p.agent.target_position = p.get_meta("t")
		var c := Vector3.ZERO
		for p in peds:
			c += p.global_position / peds.size()
		var from := c + (Vector3(dist, 1.3, 0.0) if side else Vector3(0.0, 1.5, dist))
		cam.look_at_from_position(from, c + Vector3(0, 0.9, 0))
		if f >= walk - every and (f - walk) % every == 0:
			await process_frame
			root.get_viewport().get_texture().get_image().save_png("%s_%03d.png" % [_opt("out", "/tmp/flee"), f])
			var pr := ""
			for p in peds:
				pr += "%d:%d v%.1f g%.1f c%.2f %s | " % [p.look["seed"], p.state, p.speed_now, p.gait_cur, p.motion.cadence, p.motion.panic_kind]
			print(f, " ", pr)
	quit()
