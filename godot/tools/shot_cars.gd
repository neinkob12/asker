extends SceneTree
## Bilder der Autos ohne die Stadt, in Sekunden (Auftrag 56):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 1280x720 --script tools/shot_cars.gd -- --out=<Ordner> [--modell=klein,coupe] [--glb=<Ordner>] [--nacht=1] [--blick=vorn,seite,hinten]
## `--glb` lädt die Dateien direkt aus einem Ordner (ohne Import, zum Bauen), sonst kommen die Modelle über `CarModels`.
## `--marke=rueber|flitz` klebt die Folie eines Fahrdienstes darauf, `--tuer=1` öffnet die hintere rechte Tür (Auftrag 66), Blick `rechts`, `schild`.
## `--reihe=1` stellt alle Modelle nebeneinander, `--fern=1` zeigt die grobe Stufe.

const PAINT := {"klein": Color(0.72, 0.12, 0.1), "kompakt": Color(0.06, 0.24, 0.58), "coupe": Color(0.75, 0.32, 0.03), "kombi": Color(0.14, 0.26, 0.42),
	"limousine": Color(0.54, 0.56, 0.59), "suv": Color(0.18, 0.29, 0.23), "van": Color(0.85, 0.85, 0.83), "taxi": Color(0.93, 0.78, 0.18), "firetruck": Color(0.72, 0.1, 0.08), "rettungswagen": Color(0.93, 0.93, 0.9),
	"minivan": Color(0.36, 0.46, 0.52), "mannschaftswagen": Color(0.86, 0.89, 0.95)}
var opts := {}
var cam: Camera3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	var night := opts.has("nacht")
	_scene(night)
	var models_c = load("res://scripts/car_models.gd")
	var mats_c = load("res://scripts/mats.gd")
	var names: Array = Array(String(opts.get("modell", ",".join(PackedStringArray(models_c.NAMES)))).split(","))
	var out := String(opts.get("out", "/tmp"))
	var views: Array = Array(String(opts.get("blick", "vorn,seite,hinten")).split(","))
	if opts.has("reihe"):
		var x := 0.0
		for n in names:
			_car(n, models_c, mats_c).position = Vector3(x, 0, 0)
			x += 2.9
		var mid := (x - 2.9) * 0.5
		await _shoot(Vector3(mid - 7.5, 2.8, -11.0), Vector3(mid - 0.3, 0.6, 0), 42.0, out + "/reihe_vorn.png")
		await _shoot(Vector3(mid - 7.5, 3.0, 11.0), Vector3(mid - 0.3, 0.6, 0), 42.0, out + "/reihe_hinten.png")
		quit()
		return
	for n in names:
		var c := _car(n, models_c, mats_c)
		var s := 1.0 if n not in ["van", "firetruck", "rettungswagen"] else 1.25
		for v in views:
			match v:
				"vorn":
					await _shoot(Vector3(-3.7, 1.55, -5.0) * s, Vector3(0.1, 0.55 * s, -0.15), 27.0, "%s/%s_vorn.png" % [out, n])
				"seite":
					await _shoot(Vector3(-8.5, 1.1, 0.0) * s, Vector3(0, 0.62 * s, 0), 25.0, "%s/%s_seite.png" % [out, n])
				"hinten":
					await _shoot(Vector3(-3.6, 1.7, 5.0) * s, Vector3(0.1, 0.55 * s, 0.15), 27.0, "%s/%s_hinten.png" % [out, n])
				"oben":
					await _shoot(Vector3(-2.5, 6.0, -4.0) * s, Vector3(0, 0.4, 0), 42.0, "%s/%s_oben.png" % [out, n])
				"front":
					await _shoot(Vector3(0, 0.9, -7.5) * s, Vector3(0, 0.62 * s, 0), 28.0, "%s/%s_front.png" % [out, n])
				"heck":
					await _shoot(Vector3(0, 0.9, 7.5) * s, Vector3(0, 0.62 * s, 0), 28.0, "%s/%s_heck.png" % [out, n])
				"rechts":
					await _shoot(Vector3(4.6, 1.6, 3.2) * s, Vector3(0.2, 0.6 * s, 0.2), 32.0, "%s/%s_rechts.png" % [out, n])
				"schild":
					await _shoot(Vector3(1.3, 1.7, -4.0), Vector3(0.25, 0.95, -0.7), 30.0, "%s/%s_schild.png" % [out, n])
				"rad":
					await _shoot(Vector3(-2.6, 0.7, -2.4), Vector3(-0.8, 0.4, -1.3), 36.0, "%s/%s_rad.png" % [out, n])
		c.free()
	quit()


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
	env.ssao_enabled = true
	env.glow_enabled = night
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_normal_bias = float(opts.get("bias", "1.2"))          # wie im Spiel (main.gd); zum Suchen von Schattenmustern
	sun.shadow_bias = 0.04
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(-150), 0)
	sun.light_energy = 0.12 if night else 1.35
	sun.light_color = Color(1.0, 0.94, 0.85)
	sun.shadow_enabled = true
	root.add_child(sun)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 120)
	fm.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.21, 0.21, 0.22)
	fmat.roughness = 0.9
	fm.material_override = fmat
	root.add_child(fm)
	cam = Camera3D.new()
	cam.near = 0.05
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X


func _car(n: String, models_c, mats_c) -> Node3D:
	var holder := Node3D.new()
	root.add_child(holder)
	var paint: Color = PAINT.get(n, Color(0.5, 0.5, 0.5))
	var want_far := opts.has("fern")
	if opts.has("glb"):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		doc.append_from_file("%s/%s.glb" % [String(opts["glb"]), n], st)
		var sc := doc.generate_scene(st)
		holder.add_child(sc)
		for mi in sc.find_children("*", "MeshInstance3D", true, false):
			(mi as Node3D).visible = (String(mi.name) == "Far") == want_far
			var mesh: Mesh = mi.mesh
			for s in mesh.get_surface_count():
				var m := mesh.surface_get_material(s)
				var fixed = models_c._fix_material(m, [])
				if fixed is ShaderMaterial:
					fixed = mats_c.paint(paint)
				mi.set_surface_override_material(s, fixed)
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = models_c.far(n) if want_far else models_c.merged(n)
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s) is ShaderMaterial:
				mi.set_surface_override_material(s, mats_c.paint(paint))
				if opts.has("marke"):
					mi.set_surface_override_material(s, HailBrand.material(String(opts["marke"]), n))
		holder.add_child(mi)
		if opts.has("marke"):
			holder.add_child(HailBrand.sign_node(String(opts["marke"]), n))
			if opts.has("tuer"):
				var door := CarDoor.new()
				holder.add_child(door)
				door.setup(n, HailBrand.material(String(opts["marke"]), n))
				door.open = 1.0
				door.target = 1.0
				door._pose()
	mats_c.set_night(1.0 if opts.has("nacht") else 0.0)
	return holder


func _shoot(from: Vector3, to: Vector3, fov: float, path: String) -> void:
	cam.global_position = from
	cam.look_at(to)
	cam.fov = fov
	for i in 4:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(path)
	print("Bild: ", path)
