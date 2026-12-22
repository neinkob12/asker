extends SceneTree
## Bilder der Straßenmöbel und Gegenstände ohne die Stadt, in Sekunden:
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path godot --rendering-driver vulkan --resolution 1600x900 \
##     --script tools/shot_props.gd -- --out=<bild.png> [--glb=<Datei>] [--modell=bench,litter] [--reihen=2] [--nacht=1] [--dreh=30] [--finds=1]
## Liest die GLB direkt (ohne Import), Materialien wie im Spiel (`Mats.prop_from`). Jedes Ding wird auf gleiche Größe gebracht.

var opts := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	var mats_c = load("res://scripts/mats.gd")
	var night := opts.has("nacht")
	_light(night)
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(String(opts.get("glb", "res://assets/props/furniture.glb"))), st)
	var scene := doc.generate_scene(st)
	var names: Array = Array(String(opts["modell"]).split(",")) if opts.has("modell") else []
	var nodes: Array = []
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		if names.is_empty() or names.has(String(mi.name)):
			nodes.append(mi)
	var finds: ShaderMaterial = null           # --finds=1: Kleinleben mit seinem Bogen
	if opts.has("finds"):
		finds = ShaderMaterial.new()
		finds.shader = load("res://shaders/finds.gdshader")
		finds.set_shader_parameter("atlas", load("res://assets/finds/atlas.png"))
	var rows := int(opts.get("reihen", "2"))
	var cols := ceili(nodes.size() / float(rows))
	for i in nodes.size():
		var src := nodes[i] as MeshInstance3D
		var box := src.mesh.get_aabb()
		var holder := Node3D.new()
		root.add_child(holder)
		var s := 1.7 / maxf(maxf(box.size.y, box.size.x), maxf(box.size.z, 0.05))
		var mi := MeshInstance3D.new()
		mi.mesh = src.mesh
		for k in src.mesh.get_surface_count():
			var m := src.mesh.surface_get_material(k) as StandardMaterial3D
			if finds != null:
				mi.set_surface_override_material(k, finds)
				continue
			if m != null and m.resource_name == "leaves":
				mi.set_surface_override_material(k, mats_c.leaves())
			elif m != null and not m.emission_enabled and m.resource_name not in ["glass", "pane", "light"]:
				mi.set_surface_override_material(k, mats_c.call("prop_from" if opts.get("alt", "0") == "0" else "flat_from", m))
		mi.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
		holder.add_child(mi)
		holder.scale = Vector3.ONE * s
		holder.rotation.y = deg_to_rad(float(opts.get("dreh", "35")))
		holder.position = Vector3((i % cols - (cols - 1) * 0.5) * 2.0, 0.0, (i / cols) * 2.4)
	scene.free()
	mats_c.set_night(1.0 if night else 0.0)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 30.0
	var width := maxf(cols * 2.0, rows * 3.4)
	var mid := Vector3(0, 0.75, (rows - 1) * 1.2)
	cam.position = mid + Vector3(0, 0.42, 1.0).normalized() * (width * 0.5 / tan(deg_to_rad(15.0)) / 1.72 + rows * 1.2)
	cam.look_at(mid)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	for i in 5:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(String(opts.get("out", "/tmp/props.png")))
	quit()


func _light(night: bool) -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.03, 0.04, 0.09) if night else Color(0.28, 0.42, 0.62)
	psm.sky_horizon_color = Color(0.10, 0.10, 0.16) if night else Color(0.72, 0.74, 0.76)
	psm.ground_horizon_color = psm.sky_horizon_color
	psm.ground_bottom_color = Color(0.1, 0.1, 0.1)
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(35), 0)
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
