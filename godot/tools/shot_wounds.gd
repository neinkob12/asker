extends SceneTree
## Stich- und Schusswunden aus der Nähe, ohne die Stadt (Auftrag 66): eine Figur mit Treffern in Brust, Bauch, Arm und Bein, als Bildbogen über die Zeit.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 480x600 --fixed-fps 60 \
##     --script tools/shot_wounds.gd -- --out=<Bild.png> [--blut=0..2] [--seed=9103] [--zeiten=1,15,60] [--gehen=1] [--weit=1.6] [--teile=brust,arm] [--schuss=1|schrot]

const SPOTS := {"brust": Vector3(0.05, 1.3, 1), "bauch": Vector3(-0.06, 1.08, 1), "bein": Vector3(0.1, 0.62, 1), "arm": Vector3(0.3, 1.2, 1), "ruecken": Vector3(0.04, 1.28, -1)}
var opts := {}


class Stage extends Node3D:
	var peds: Node3D


func o(k: String, d: String) -> String:
	return String(opts.get(k, d))


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	root.msaa_3d = Viewport.MSAA_4X
	var gs := root.get_node("GameState")
	gs.save_path = "user://shot_wounds.json"
	gs.autosave_enabled = false
	var st := Stage.new()
	root.add_child(st)
	st.peds = Node3D.new()
	st.add_child(st.peds)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.68, 0.74)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.85, 0.95)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	st.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 28, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	st.add_child(sun)
	var fl := StaticBody3D.new()
	fl.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(40, 1, 40)
	cs.shape = bx
	cs.position.y = -0.5
	fl.add_child(cs)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.45, 0.45, 0.44)
	mi.material_override = m
	fl.add_child(mi)
	st.add_child(fl)
	var gore = load("res://scripts/crime/gore.gd").new()
	st.add_child(gore)
	gore.level = int(o("blut", "2"))
	var cam := Camera3D.new()
	cam.fov = 45.0
	st.add_child(cam)
	cam.make_current()
	var p = load("res://scripts/pedestrian.gd").new()
	st.peds.add_child(p)
	p.setup(int(o("seed", "9103")), {}, "civil")
	p.global_position = Vector3(0, 0.02, 0)
	p.stand_still(false)
	p.look_yaw = 0.0
	p.stand_yaw = 0.0
	p.model.rotation.y = 0.0
	for i in 30:
		await physics_frame
	p.health = 5000.0
	for t in o("teile", "brust,bauch,arm,bein").split(","):
		var sp: Vector3 = SPOTS[t]
		var site: Dictionary = p.part_at(p.global_position + Vector3(sp.x, sp.y, sp.z * 0.3))
		print(t, " -> ", site)
		var kind := o("schuss", "0")
		for k in (7 if kind == "schrot" else 1):
			if k > 0:
				site = p.part_at(p.global_position + Vector3(sp.x + 0.05 * cos(k * 2.4), sp.y + 0.05 * sin(k * 2.4), sp.z * 0.3))
			p.blade_hit = kind == "0"
			p._register_wound(site, String(site["part"]), "R", 8.0 if kind == "schrot" else 25.0, Vector3(0, 0, -sp.z), p.global_position, false)
	if o("gehen", "0") == "1":
		p.role = "civil"
		p.panic(Vector3(0, 0, -3))
	var shots: Array[Image] = []
	var now := 0.0
	for ts in o("zeiten", "1,15,60").split(","):
		var want := float(ts)
		gore.advance(maxf(want - now, 0.0))
		now = want
		for w in [float(o("weit", "1.9")), 0.62]:
			for i in 12:
				await physics_frame
			var c: Vector3 = p.global_position + Vector3(0, 0.95 if w > 1.0 else 1.18, 0)
			var back := -1.0 if o("teile", "").contains("ruecken") else 1.0
			cam.global_position = c + Vector3(0.35, 0.12, back).normalized() * (w + 0.15)
			cam.look_at(c)
			await process_frame
			await process_frame
			RenderingServer.force_draw()
			shots.append(root.get_texture().get_image())
	print("Wunden ", gore.body.list.size(), " Tropfen ", gore.body.drops, " Takt ", gore.step_us, " µs")
	var s := shots[0].get_size()
	var sheet := Image.create(s.x * shots.size(), s.y, false, shots[0].get_format())
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(Vector2i.ZERO, s), Vector2i(i * s.x, 0))
	sheet.save_png(o("out", "user://wounds.png"))
	quit()
