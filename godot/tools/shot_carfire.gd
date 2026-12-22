extends SceneTree
## Bilder jeder Stufe des Autobrands ohne die Stadt (Auftrag 56):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
##     --resolution 960x540 --fixed-fps 30 --script tools/shot_carfire.gd -- --out=<Ordner> [--modell=limousine] [--nacht=1] [--bus=1]
## Stufen: 1 heller Rauch, 2 dunkler Rauch, 3 Flammen, 4 kurz vor dem Knall, 5 bis 9 Knall (0,05 / 0,15 / 0,35 / 0,8 / 2 s danach), 10 Wrack.

var opts := {}
var cam: Camera3D
var fx


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _run() -> void:
	var night := opts.has("nacht")
	var out := String(opts.get("out", "/tmp"))
	var tag := "nacht_" if night else ""
	_scene(night)
	fx = load("res://scripts/car_fx.gd")
	if opts.has("bus"):
		await _bus(out, tag + "bus")
		quit()
		return
	var model := String(opts.get("modell", "limousine"))
	var v = load("res://scripts/vehicle.gd").new()
	v.setup(model, Color(0.12, 0.25, 0.5))
	root.add_child(v)
	v.global_position = Vector3(0, 0.02, 0)
	var other = load("res://scripts/vehicle.gd").new()
	other.setup("kombi", Color(0.6, 0.6, 0.58))
	root.add_child(other)
	other.global_position = Vector3(4.6, 0.02, 1.0)
	await _frames(30)
	v.engine_stage = 1
	await _frames(75)
	_snap(out, tag, "1_rauch")
	v.engine_stage = 2
	await _frames(75)
	_snap(out, tag, "2_dunkel")
	v.ignite(true)
	await _frames(90)
	_snap(out, tag, "3_flammen")
	while v.fire_left() > 0.6:
		await process_frame
	_snap(out, tag, "4_warnung")
	while not v.has_exploded:
		await process_frame
	var t := 0
	for e in [[2, "5_knall"], [5, "6_knall"], [11, "7_knall"], [24, "8_knall"], [60, "9_knall"], [300, "10_wrack"]]:
		await _frames(int(e[0]) - t)
		t = int(e[0])
		_snap(out, tag, e[1])
	quit()


func _bus(out: String, tag: String) -> void:
	var b = load("res://scripts/carfire/burning_bus.gd").new()
	b.setup({"hl": 6.0, "hw": 1.28, "model": "bus_solo", "paint": Color(0.8, 0.1, 0.1)})
	root.add_child(b)
	b.ignite()
	cam.position = Vector3(-12, 3.6, 14)
	cam.look_at(Vector3(0, 1.6, 0))
	await _frames(120)
	_snap(out, tag, "_3_flammen")
	b._explode()
	var t := 0
	for e in [[5, "_6_knall"], [24, "_8_knall"], [240, "_10_wrack"]]:
		await _frames(int(e[0]) - t)
		t = int(e[0])
		_snap(out, tag, e[1])


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _snap(out: String, tag: String, what: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png("%s/%s%s.png" % [out, tag, what])
	print("Bild ", what)


func _scene(night: bool) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.03, 0.04, 0.09) if night else Color(0.28, 0.42, 0.62)
	psm.sky_horizon_color = Color(0.10, 0.10, 0.16) if night else Color(0.72, 0.74, 0.76)
	psm.ground_bottom_color = Color(0.1, 0.1, 0.1)
	psm.ground_horizon_color = psm.sky_horizon_color
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(-150), 0)
	sun.light_energy = 0.12 if night else 1.35
	sun.shadow_enabled = true
	root.add_child(sun)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(cs)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.27, 0.27, 0.28)
	m.roughness = 0.95
	pm.material = m
	mi.mesh = pm
	floor_body.add_child(mi)
	root.add_child(floor_body)
	cam = Camera3D.new()
	cam.fov = 42.0
	root.add_child(cam)
	cam.position = Vector3(-6.5, 2.4, -7.5)
	cam.look_at(Vector3(0.6, 1.0, 0))
