extends SceneTree
## Autos in Bewegung und nach Unfällen, ohne die Stadt (Auftrag 63, Session „Autos“):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 640x360 --fixed-fps 60 --script tools/film_car.gd -- --out=<Ordner> --mode=rad [--modell=klein] [--tempo=8,50] [--bilder=12]
## Modi: `rad` fährt echt und zeigt Vorder- und Hinterrad Bild für Bild (`rad_<km/h>_00.png` …), `verkehr` dasselbe mit einem Wagen des Verkehrs,
## `unfall` zeigt Blech und Scheiben nach Unfällen der Stärken `--wucht=8,13,20` am Punkt `--punkt=x,y,z` (Anteile der halben Maße),
## `schuss` setzt Einschüsse in die Scheiben. `--nacht=1` für die Nacht, `--blick=vorn,front,seite,hinten,nah,innen` wählt die Bilder.

const PAINT := {"klein": Color(0.72, 0.12, 0.1), "kompakt": Color(0.06, 0.24, 0.58), "coupe": Color(0.75, 0.32, 0.03), "kombi": Color(0.14, 0.26, 0.42),
	"limousine": Color(0.54, 0.56, 0.59), "suv": Color(0.18, 0.29, 0.23), "van": Color(0.85, 0.85, 0.83), "taxi": Color(0.93, 0.78, 0.18)}
var opts := {}
var cam: Camera3D
var out := "/tmp"
var VehicleC
var night := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out = String(opts.get("out", "/tmp"))
	night = opts.has("nacht")
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://film_car.json"
	gs.autosave_enabled = false
	VehicleC = load("res://scripts/vehicle.gd")
	await process_frame
	_scene()
	for model: String in String(opts.get("modell", "klein")).split(","):
		match String(opts.get("mode", "rad")):
			"rad":
				for kmh: String in String(opts.get("tempo", "8,50")).split(","):
					await _film_wheels(model, float(kmh))
			"verkehr":
				for kmh: String in String(opts.get("tempo", "8,50")).split(","):
					await _film_traffic(model, float(kmh))
			"unfall":
				await _film_crash(model)
			"schuss":
				await _film_shots(model)
	quit()


func _scene() -> void:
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
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_normal_bias = 1.2
	sun.shadow_bias = 0.04
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(-150), 0)
	sun.light_energy = 0.12 if night else 1.35
	sun.light_color = Color(1.0, 0.94, 0.85)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 2, 4000)
	cs.shape = box
	cs.position.y = -1.0
	ground.add_child(cs)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 4000)
	fm.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.21, 0.21, 0.22)
	fmat.roughness = 0.9
	fm.material_override = fmat
	ground.add_child(fm)
	root.add_child(ground)
	cam = Camera3D.new()
	cam.near = 0.05
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	load("res://scripts/mats.gd").set_night(1.0 if night else 0.0)


func _car(model: String) -> Node3D:
	var v = VehicleC.new()
	v.setup(model, Color.from_string(String(opts.get("lack", "")), PAINT.get(model, Color(0.5, 0.5, 0.5))))
	root.add_child(v)
	return v


func _snap(path: String) -> void:
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(path)


func _film_wheels(model: String, kmh: float) -> void:
	var v = _car(model)
	v.place(Transform3D(Basis.IDENTITY, Vector3(0, 0, 1800)), Vector3(0, 0, -kmh / 3.6))
	v.set_driver(true)
	cam.make_current()
	v.test_input = Vector2(0.15, 0.0)
	var n := int(opts.get("bilder", "12"))
	var side_z := float(v.front_z + v.rear_z) * 0.5
	for i in 30 + n:
		v.test_input.x = clampf((kmh / 3.6 - v.forward_speed()) * 0.5, -0.3, 1.0)
		await physics_frame
		if i < 30:
			continue
		var xf: Transform3D = v.global_transform
		cam.global_position = xf * Vector3(-3.6, 0.55, side_z - 0.9)
		cam.look_at(xf * Vector3(-0.7, 0.42, side_z))
		cam.fov = 48.0
		await _snap("%s/rad_%s_%d_%02d.png" % [out, model, int(kmh), i - 30])
	v.queue_free()
	await process_frame


## Ein Wagen des Verkehrs ohne Simulation, auf einem Bogen, damit man das Lenken sieht.
func _film_traffic(model: String, kmh: float) -> void:
	var t = load("res://scripts/life/traffic/traffic_veh.gd").new()
	t.model = model
	t.paint = PAINT.get(model, Color(0.5, 0.5, 0.5))
	t.speed = kmh / 3.6
	t.show_dir_from = Vector2(0, -1)
	t.show_dir_to = Vector2(0, -1)
	var b = load("res://scripts/life/traffic/traffic_body.gd").new()
	cam.make_current()
	cam.global_position = Vector3(-3.6, 0.6, 0)
	root.add_child(b)
	b.build(t, null)
	b.sync_to_physics = false
	var n := int(opts.get("bilder", "12"))
	var step: float = b.B.STEP
	var at := Vector2.ZERO
	var a := 0.0
	for i in 60 + n:
		t.show_from = at
		t.show_dir_from = Vector2(sin(a), -cos(a))
		a -= minf(0.09, 3.0 / maxf(t.speed * t.speed, 1.0)) * t.speed * step
		at += Vector2(sin(a), -cos(a)) * t.speed * step
		t.show_to = at
		t.show_dir_to = Vector2(sin(a), -cos(a))
		b.apply_pose(1.0)
		b.update_visual(step, false)
		if i < 60:
			continue
		cam.global_position = b.global_transform * Vector3(-3.6, 0.6, -0.9)
		cam.look_at(b.global_transform * Vector3(-0.7, 0.42, 0))
		cam.fov = 48.0
		await _snap("%s/verkehr_%s_%d_%02d.png" % [out, model, int(kmh), i - 60])
	b.queue_free()
	await process_frame


func _views(v: Node3D, tag: String) -> void:
	var hz: float = v.size.z * 0.5
	for b: String in String(opts.get("blick", "vorn,nah")).split(","):
		var from := Vector3(-3.7, 1.7, -5.0)
		var to := Vector3(0.1, 0.6, -0.15)
		var fov := 30.0
		match b:
			"front":
				from = Vector3(0.0, 1.5, -hz - 3.6)
				to = Vector3(0, 0.75, 0)
				fov = 34.0
			"seite":
				from = Vector3(-6.0, 1.3, 0.0)
				to = Vector3(0, 0.75, 0)
				fov = 36.0
			"hinten":
				from = Vector3(-3.6, 1.8, 5.0)
				to = Vector3(0.1, 0.6, 0.15)
			"nah":
				from = Vector3(-1.5, 1.75, -hz - 0.9)
				to = Vector3(0.05, 1.0, -hz * 0.25)
				fov = 42.0
			"fahrer":
				from = v.global_transform.affine_inverse() * (v.global_transform * Vector3(0, 3.0, 6.4))
				to = Vector3(0, 0.9, -2.0)
				fov = 62.0
			"tuer":
				from = Vector3(-2.3, 1.55, 0.4)
				to = Vector3(0, 1.05, 0.0)
				fov = 45.0
		cam.make_current()
		cam.global_position = v.global_transform * from
		cam.look_at(v.global_transform * to)
		cam.fov = fov
		for i in 3:
			await process_frame
		await _snap("%s/%s_%s.png" % [out, tag, b])


func _point(v: Node3D) -> Vector3:
	var p := String(opts.get("punkt", "-0.3,0.6,-1")).split(",")
	return Vector3(float(p[0]) * v.size.x * 0.5, float(p[1]), float(p[2]) * v.size.z * 0.5)


func _film_crash(model: String) -> void:
	for w: String in String(opts.get("wucht", "8,13,20")).split(","):
		var v = _car(model)
		v.place(Transform3D(Basis.IDENTITY, Vector3.ZERO))
		for i in 6:
			await physics_frame
		var impact := float(w)
		if impact > 0.0:
			for k in int(opts.get("mal", "1")):            # `--mal=4`: mehrere Unfälle nacheinander, jeder woanders
				_hit(v, impact, k)
		for i in int(opts.get("warten", "90")):
			await physics_frame
		await _views(v, "unfall_%s_%s" % [model, w])
		v.queue_free()
		await process_frame


## Derselbe Weg wie im Spiel (`Vehicle._crash`), ohne echte Wand.
func _hit(v: Node3D, impact: float, k := 0) -> void:
	v.take_hit(impact, v.global_transform * (_point(v) + Vector3([0.0, 0.5, -0.2, 0.8, 0.3][k % 5], 0.0, 0.0)))


func _film_shots(model: String) -> void:
	var v = _car(model)
	v.place(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	for i in 6:
		await physics_frame
	var n := int(opts.get("schuesse", "6"))
	var fx = load("res://scripts/car_fx.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 63
	for i in n:
		var side := i % 3 == 2                    # zwei auf die Frontscheibe, einer von links
		var from := Vector3(-4.0, 1.5, rng.randf_range(-0.6, 1.2)) if side else Vector3(rng.randf_range(-1.0, 1.0), 1.6, -v.size.z * 0.5 - 4.0)
		var to := Vector3(0.0, 1.1, from.z + 0.1) if side else Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(1.05, 1.25), -0.5)
		fx.glass_shot(v, v.global_transform * to, v.global_transform.basis * (to - from).normalized())
	for i in 60:
		await physics_frame
	await _views(v, "schuss_%s" % model)
	v.queue_free()
	await process_frame
