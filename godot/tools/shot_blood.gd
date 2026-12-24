extends SceneTree
## Bilderbogen vom Blut am Boden, an der Wand und im Flug, ohne die Stadt (Auftrag 66). Neun Felder: Spritzer im Flug, Wand und Boden danach, Lache
## frisch, Lache nah mit Glanz, alles getrocknet, Fußspuren und Schmierspur, Schrot im Flug und danach, Gang durch die Lache.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 640x480 --fixed-fps 60 \
##     --script tools/shot_blood.gd -- --out=<Bild.png> [--blut=0..2] [--nacht=1]

var opts := {}
var shots: Array[Image] = []
var cam: Camera3D


func o(k: String, d: String) -> String:
	return String(opts.get(k, d))


func _box(parent: Node3D, size: Vector3, at: Vector3, col: Color, rough: float) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var n := FastNoiseLite.new()
	n.frequency = 0.05
	var tex := NoiseTexture2D.new()
	tex.noise = n
	tex.seamless = true
	var g := Gradient.new()
	g.set_color(0, col * 0.75)
	g.set_color(1, col * 1.2)
	tex.color_ramp = g
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.uv1_triplanar = true
	m.roughness = rough
	mi.material_override = m
	b.add_child(mi)
	b.position = at
	parent.add_child(b)


func _shoot(from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to)
	for i in 3:
		await process_frame
	RenderingServer.force_draw()
	shots.append(root.get_texture().get_image())


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	root.msaa_3d = Viewport.MSAA_4X
	var gs := root.get_node("GameState")
	gs.save_path = "user://shot_blood.json"
	gs.autosave_enabled = false
	var st := Node3D.new()
	root.add_child(st)
	var night := o("nacht", "0") == "1"
	var env := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.03, 0.04, 0.08) if night else Color(0.42, 0.52, 0.66)
	ps.sky_horizon_color = Color(0.10, 0.09, 0.10) if night else Color(0.75, 0.78, 0.8)
	sky.sky_material = ps
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	st.add_child(we)
	if night:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(1.6, 3.4, -0.6)
		lamp.omni_range = 9.0
		lamp.light_energy = 4.0
		lamp.light_color = Color(1.0, 0.78, 0.52)
		st.add_child(lamp)
	else:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-46, 35, 0)
		sun.light_energy = 1.1
		sun.shadow_enabled = true
		st.add_child(sun)
	_box(st, Vector3(16, 1, 16), Vector3(0, -0.5, 0), Color(0.36, 0.36, 0.35), 0.9)
	_box(st, Vector3(8, 4, 0.4), Vector3(0, 2, -1.6), Color(0.62, 0.58, 0.5), 0.95)
	var gore = load("res://scripts/crime/gore.gd").new()
	st.add_child(gore)
	gore.level = int(o("blut", "2"))
	cam = Camera3D.new()
	cam.fov = 50.0
	st.add_child(cam)
	cam.make_current()
	for i in 6:
		await physics_frame
	# Im Flug
	cam.global_position = Vector3(1.3, 1.4, 0.7)
	cam.look_at(Vector3(0, 1.15, -0.6))
	gore.spurt(Vector3(0, 1.25, -0.35), Vector3(0, 0.2, -1), 1.0)
	for i in 5:
		await process_frame
	RenderingServer.force_draw()
	shots.append(root.get_texture().get_image())
	# Danach
	for k in 3:
		gore.spurt(Vector3(-0.8 + 0.8 * k, 1.3, -0.4), Vector3(0.1 * k, 0.2, -1), 1.0)
		gore.stain_at(Vector3(-0.8 + 0.8 * k, 0.1, -0.5 + 0.3 * k), 0.75)
	gore.advance(3.0)
	await _shoot(Vector3(0.7, 1.7, 2.1), Vector3(0, 0.55, -1.0))
	# Lachen: dieselbe Fläche wie unter einem Toten
	for k in 3:
		var m = gore._acquire("puddle", "puddle%d" % k)
		gore._put(m, Vector3(-1.5 + 1.5 * k, 0.01, 1.2), Basis(Vector3.UP, k * 1.3), 0.12, 1.1, 14.0)
	gore.advance(16.0)
	await _shoot(Vector3(0.2, 1.7, 3.6), Vector3(0, 0, 1.0))
	await _shoot(Vector3(0.75, 0.42, 1.95), Vector3(0.0, 0, 1.1))
	# Schmierspur, Tropfen, Fußspuren
	for k in 6:
		gore._smear(Vector3(-2.6, 0, 3.0 + k * 0.32), Vector3(-2.6 + 0.04 * k, 0, 3.32 + k * 0.32))
		gore._print_at(Vector3(-1.7, 0, 3.0 + k * 0.6), Vector3(0, 0, -1), 1.0 if k % 2 == 0 else -1.0, 1.0 - 0.12 * k)
	for k in 9:
		gore._trail_drop(Vector3(-2.15 + 0.05 * sin(k * 2.0), 0, 3.0 + 0.25 * k), 0.1)
	gore.advance(0.3)
	await _shoot(Vector3(-2.0, 1.75, 5.6), Vector3(-2.15, 0, 4.0))
	gore.advance(50.0)
	await _shoot(Vector3(0.7, 1.7, 3.1), Vector3(0, 0.3, -0.6))
	# Schrot
	gore.clear_all()
	await process_frame
	cam.global_position = Vector3(2.3, 1.5, 1.6)
	cam.look_at(Vector3(0, 0.95, -0.7))
	gore.blast(Vector3(0, 1.25, 0.3), Vector3(0.05, 0, -1), 1.0)
	for i in 7:
		await process_frame
	RenderingServer.force_draw()
	shots.append(root.get_texture().get_image())
	gore.advance(2.0)
	await _shoot(Vector3(1.2, 1.8, 2.2), Vector3(0, 0.6, -1.0))
	# Durch die Lache gehen (eine Puppe als Spieler)
	gore.clear_all()
	var doll := Node3D.new()
	doll.add_to_group("player")
	st.add_child(doll)
	doll.global_position = Vector3(5.0, 0, 2.2)
	gore._put(gore._acquire("puddle", "puddle1"), Vector3(5.0, 0.01, 3.2), Basis.IDENTITY, 1.2, 1.2, 0.1)
	for i in 130:
		doll.global_position += Vector3(0.004 * sin(i * 0.1), 0, 0.09)
		gore.advance(0.1)
	await _shoot(Vector3(5.9, 1.75, 1.6), Vector3(5.0, 0, 4.4))
	var s := shots[0].get_size()
	var sheet := Image.create(s.x * 3, s.y * 3, false, shots[0].get_format())
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(Vector2i.ZERO, s), Vector2i((i % 3) * s.x, (i / 3) * s.y))
	sheet.save_png(o("out", "user://blood.png"))
	print("Takt ", gore.step_us, " µs")
	quit()
