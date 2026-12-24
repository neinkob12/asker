extends SceneTree
## Bilder der neuen Bäume ohne die Stadt (Auftrag 68):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --resolution 1280x720 --script res://tools/platz/shot_natur.gd \
##     -- --out=<Ordner> [--baum=platane_a,platane_b] [--stufe=0] [--blick=ganz,stamm,krone,unten,gegen] [--wind=0.3] [--nass=0]

var opts := {}
var cam: Camera3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	RenderingServer.global_shader_parameter_set("wind", Vector3(0.8, 0.6, float(opts.get("wind", "0.3"))))
	RenderingServer.global_shader_parameter_set("wetter_nass", float(opts.get("nass", "0")))
	_scene()
	var look = load("res://scripts/platz/natur/baum_look.gd")
	var x := 0.0
	var names := String(opts.get("baum", "platane_a")).split(",")
	for n in names:
		var mi := MeshInstance3D.new()
		mi.mesh = look.meshes(n)[int(opts.get("stufe", "0"))]
		mi.position = Vector3(x, 0.1, 0)
		root.add_child(mi)
		x += 13.0
	var man := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.24
	cap.height = 1.78
	man.mesh = cap
	man.position = Vector3(1.7, 0.89, 0.6)
	root.add_child(man)
	var mid := (x - 13.0) * 0.5
	var out := String(opts.get("out", "/tmp"))
	for v in String(opts.get("blick", "ganz,stamm,krone,unten,gegen")).split(","):
		var at: Array = {"ganz": [Vector3(mid - 6, 1.7, 21.0 + mid), Vector3(mid, 7.4, 0), 48.0], "stamm": [Vector3(-1.3, 1.65, 3.4), Vector3(0, 1.9, 0), 50.0],
				"krone": [Vector3(-2.5, 1.7, 7.5), Vector3(0.5, 7.0, 0), 55.0], "unten": [Vector3(1.4, 1.7, 2.2), Vector3(-0.4, 8.0, -0.6), 75.0],
				"gegen": [Vector3(5.0, 1.7, -13.0), Vector3(0, 7.4, 0), 60.0], "fern": [Vector3(mid - 20, 1.7, 62.0), Vector3(mid, 7.0, 0), 22.0]}[v]
		cam.look_at_from_position(at[0], at[1])
		cam.fov = at[2]
		for i in 3:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/%s_%s_%s.png" % [out, names[0], v, opts.get("stufe", "0")])
	print("fertig")
	OS.kill(OS.get_process_id())


func _scene() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var psm := PhysicalSkyMaterial.new()
	psm.energy_multiplier = 2.0
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 2.2
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-46), deg_to_rad(-38), 0)
	sun.light_energy = 2.2
	sun.light_color = Color(1.0, 0.95, 0.87)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	root.add_child(sun)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	fm.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.32, 0.31, 0.29)
	fmat.roughness = 0.9
	fm.material_override = fmat
	root.add_child(fm)
	cam = Camera3D.new()
	cam.near = 0.05
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
