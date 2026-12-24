extends SceneTree
## Bilder der feinen Autos ohne die Stadt (Auftrag 68):
##   … --script res://tools/platz/shot_auto.gd -- --out=<Ordner> [--modell=limousine] [--blick=vorn,seite,hinten,rad,licht,heck,glas,innen] [--alt=1] [--nass=0.8]
## `--alt=1` zeigt das alte Netz mit dem neuen Lack, `--platz=0` ganz das alte Bild, `--farbe=r,g,b` (sRGB).

const VIEWS := {
	"vorn": [Vector3(-3.7, 1.55, -5.0), Vector3(0.1, 0.55, -0.15), 27.0], "seite": [Vector3(-8.5, 1.2, 0.0), Vector3(0, 0.62, 0), 25.0],
	"hinten": [Vector3(-3.6, 1.7, 5.0), Vector3(0.1, 0.55, 0.15), 27.0], "rad": [Vector3(-2.4, 0.75, -2.4), Vector3(-0.8, 0.42, -1.35), 34.0],
	"licht": [Vector3(-1.7, 1.0, -3.7), Vector3(-0.62, 0.62, -2.1), 26.0], "heck": [Vector3(-1.9, 1.1, 3.9), Vector3(-0.45, 0.72, 2.2), 32.0],
	"glas": [Vector3(-3.0, 1.55, 0.6), Vector3(0.0, 1.05, 0.1), 40.0], "innen": [Vector3(-0.9, 1.75, -3.0), Vector3(0.0, 1.0, -0.4), 36.0]}
const PAINT := {"limousine": Color(0.50, 0.52, 0.55), "kombi": Color(0.11, 0.20, 0.34), "klein": Color(0.66, 0.09, 0.07), "suv": Color(0.10, 0.11, 0.12)}
var opts := {}
var cam: Camera3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	RenderingServer.global_shader_parameter_set("platz_an", float(opts.get("platz", "1")))
	RenderingServer.global_shader_parameter_set("wetter_nass", float(opts.get("nass", "0")))
	RenderingServer.global_shader_parameter_set("probe_an", 1.0)
	RenderingServer.global_shader_parameter_set("probe_guete", 2)
	RenderingServer.global_shader_parameter_set("probe_zenit", Vector3(0.20, 0.36, 0.66))
	RenderingServer.global_shader_parameter_set("probe_horizont", Vector3(0.72, 0.80, 0.90))
	_scene()
	var look = load("res://scripts/platz/natur/auto_look.gd")
	var models_c = load("res://scripts/car_models.gd")
	var out := String(opts.get("out", "/tmp"))
	if opts.has("bahn"):
		await _tram(out)
	if opts.has("rad"):
		await _bikes(out)
	for n: String in String(opts.get("modell", "limousine")).split(","):
		look.furnish(n)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = models_c.merged(n) if opts.has("alt") or not look.has(n) else look.mesh(n)
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		var c: Color = PAINT.get(n, Color(0.62, 0.62, 0.60))
		if opts.has("farbe"):
			var f := String(opts["farbe"]).split_floats(",")
			c = Color(f[0], f[1], f[2])
		mm.set_instance_custom_data(0, c.srgb_to_linear())
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		root.add_child(mi)
		for v in String(opts.get("blick", "vorn,hinten,rad")).split(","):
			var at: Array = VIEWS[v]
			cam.look_at_from_position(at[0], at[1])
			cam.fov = at[2]
			for i in 3:
				await process_frame
			root.get_viewport().get_texture().get_image().save_png("%s/%s_%s%s.png" % [out, n, v, "_alt" if opts.has("alt") else ""])
		mi.free()
	print("fertig")
	OS.kill(OS.get_process_id())


## `--bahn=1`: Kopf und Mittelteil der Bahn mit Scheiben
func _tram(out: String) -> void:
	var models = load("res://scripts/life/transit/transit_models.gd")
	if String(opts.get("platz", "1")) == "1":
		load("res://scripts/platz/natur/auto_look.gd").glaze(models.glass(), true)
	for e: Array in [["tram_nf_cab", 0.0], ["tram_nf_mid", 9.6]]:
		for part: Dictionary in [models.part(e[0]), models.part(e[0], "Mitte")]:
			for key: String in ["solid", "glass"]:
				if part[key] != null:
					var mi := MeshInstance3D.new()
					mi.mesh = part[key]
					mi.position.z = e[1]
					root.add_child(mi)
	for v: Array in [["kopf", Vector3(-4.2, 1.7, -9.5), Vector3(0.0, 1.5, -2.0), 42.0], ["seite", Vector3(-4.6, 1.7, -4.0), Vector3(-1.2, 1.5, 2.0), 52.0]]:
		cam.look_at_from_position(v[1], v[2])
		cam.fov = v[3]
		for i in 3:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/bahn_%s_%s.png" % [out, v[0], opts.get("platz", "1")])
	print("fertig")
	OS.kill(OS.get_process_id())


## `--rad=korb,weide,miet,sport,roller [--stufe=1]`: Räder nebeneinander, dazu eine Nahaufnahme des ersten
func _bikes(out: String) -> void:
	var x := 0.0
	for n: String in String(opts["rad"]).split(","):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = load("res://scripts/platz/natur/rad_park.gd").meshes(n)[int(opts.get("stufe", "0"))]
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, 0.12 * x), Vector3(x, 0, 0)))
		mm.set_instance_custom_data(0, ({"korb": Color(0.15, 0.157, 0.172), "weide": Color(0.28, 0.385, 0.26), "sport": Color(0.21, 0.345, 0.47)}.get(n, Color(0.88, 0.88, 0.87)) as Color).srgb_to_linear())
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		root.add_child(mi)
		x += 0.95
	for v: Array in [["alle", Vector3(-2.6, 1.5, -3.0), Vector3(1.4, 0.5, 0.1), 46.0], ["nah", Vector3(-1.15, 1.15, -1.25), Vector3(0.05, 0.62, -0.32), 44.0], ["kette", Vector3(-1.0, 0.75, 0.9), Vector3(0.05, 0.42, 0.3), 44.0]]:
		cam.look_at_from_position(v[1], v[2])
		cam.fov = v[3]
		for i in 3:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/rad_%s_%s.png" % [out, v[0], opts.get("stufe", "0")])
	print("fertig")
	OS.kill(OS.get_process_id())


func _scene() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var psm := PhysicalSkyMaterial.new()
	psm.energy_multiplier = 1.6
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.4
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.7
	env.ssao_enabled = true
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(-150), 0)
	sun.light_energy = 2.0
	sun.light_color = Color(1.0, 0.95, 0.87)
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_max_distance = 30.0
	root.add_child(sun)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 120)
	fm.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.21, 0.21, 0.215)
	fmat.roughness = 0.85
	fm.material_override = fmat
	root.add_child(fm)
	cam = Camera3D.new()
	cam.near = 0.05
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
