extends SceneTree
## Bilder vom Streifenwagen mit Lichtbalken und Frontblitzern (Auftrag 55, Strang police3). Aufruf wie `shot_bus.gd`:
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 960x540 \
##     --script tools/shot_police.gd -- --bild=/abs/pfad/polizei
## Es entstehen <pfad>_vorn.png (schräg von vorn) und <pfad>_hinten.png (schräg von hinten); `--modell=van` o. ä. wechselt die Karosserie.

var main: Node
var cam: Camera3D


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Ohne die ganze Stadt: nur Karosserie, Lichtbalken und Frontblitzer auf einem dunklen Boden (schnell, auch unter Last)
	var out := _arg("bild", "")
	var model := _arg("modell", "limousine")
	var TB = load("res://scripts/life/traffic/traffic_balance.gd")
	var dims: Array = TB.DIMS[model]
	var v := TrafficVeh.new()
	v.kind = _arg("art", "police")
	v.model = model
	v.paint = TB.EM_PAINT.get(v.kind, Color(0.8, 0.8, 0.85))
	v.hl = float(dims[0])
	v.hw = float(dims[1])
	v.siren = true
	var car := Node3D.new()
	root.add_child(car)
	var mi := MeshInstance3D.new()
	mi.mesh = CarModels.merged(model)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = TB.EM_PAINT.get(v.kind, Color(0.8, 0.8, 0.85))
	mat.roughness = 0.4
	for s in mi.mesh.get_surface_count():
		var own: Material = mi.mesh.surface_get_material(s)
		if own == null or own is ShaderMaterial or own.resource_name == "paint":
			mi.set_surface_override_material(s, mat)
	car.add_child(mi)
	var em := TrafficEmergency.new()
	car.add_child(em)
	em.setup(v)
	em.tick(0.2)
	for k in 3:
		em.tick(TrafficEmergency.FLASH_STEP + 0.01)    # beide Seiten haben geleuchtet; das Bild zeigt einen Schritt
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.12, 0.12, 0.14)
	floor_mi.material_override = fm
	root.add_child(floor_mi)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 0.9
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.05, 0.06, 0.1)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.55, 0.7)
	env.environment.ambient_light_energy = 0.7
	root.add_child(env)
	cam = Camera3D.new()
	cam.fov = 50.0
	root.add_child(cam)
	cam.make_current()
	# Vorn ist -Z
	for who in _arg("seiten", "vorn").split(","):
		em._set_lamps(1 if who == "vorn" else 2)
		var z := -1.0 if who == "vorn" else 1.0
		if _arg("tuer", "") != "":
			v.door_open = true
			em.tick(2.0)
		cam.global_position = Vector3(3.2, 2.0, 5.5 * z) * (1.25 if v.hl > 2.8 else 1.0)
		cam.look_at(Vector3(0, 0.9, 0), Vector3.UP)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var path := "%s_%s.png" % [out, who]
		root.get_texture().get_image().save_png(path)
		print("Bild gespeichert: ", path)
	quit(0)
