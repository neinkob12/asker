extends SceneTree
## Feuer im Bild, ohne die Stadt (Auftrag 66):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
##     --resolution 480x270 --fixed-fps 60 --script tools/film_fire.gd -- --out=<Ordner> --mode=flammen [--nacht=1]
## Modi: `flammen` (Brand von 0 bis zum Wrack, dazu Nahsicht und Sicht von oben), `knall` (Explosion mit Leuten in 1,5 / 3,5 / 5,5 m und einer
## Person hinter einer Wand), `person` (jemand fängt Feuer, rennt, wälzt sich), `rand` (Bildrand des Spielers), `loeschen` (Wasser).
## Legt `<mode>.png` als Bildbogen ab. `--bilder=`, `--schritt=` (Physikschritte je Bild), `--seed=`.

const Lab = preload("res://tools/koerper_lab.gd")
var opts := {}
var cam: Camera3D
var lab
var harm
var shots: Array[Image] = []


func o(k: String, d: String) -> String:
	return String(opts.get(k, d))


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	lab = Lab.new()
	await lab.setup(self)
	_scene(opts.has("nacht"))
	harm = load("res://scripts/carfire/fire_harm.gd").new()
	lab.game.add_child(harm)
	harm.setup(lab.game)
	match o("mode", "flammen"):
		"flammen":
			await _flammen()
		"knall":
			await _knall()
		"bus":
			await _bus()
		"wrack":
			await _wrack()
		"person":
			await _person()
		"rand":
			await _rand()
		"loeschen":
			await _loeschen()
	_sheet(o("mode", "flammen") + ("_nacht" if opts.has("nacht") else ""))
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
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-150), 0)
	sun.light_energy = 0.1 if night else 1.3
	sun.shadow_enabled = true
	root.add_child(sun)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nvarying vec3 w;\nvoid vertex(){w=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}\nvoid fragment(){vec2 g=abs(fract(w.xz+0.5)-0.5);float l=step(min(g.x,g.y),0.015);ALBEDO=vec3(0.2+0.05*l);ROUGHNESS=0.9;}"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	plane.material = mat
	fm.mesh = plane
	root.add_child(fm)
	cam = Camera3D.new()
	cam.near = 0.05
	root.add_child(cam)
	cam.make_current()
	load("res://scripts/mats.gd").set_night(1.0 if night else 0.0)


func _view(from: Vector3, at: Vector3, fov := 50.0) -> void:
	cam.global_position = from
	cam.reset_physics_interpolation()
	cam.look_at(at)
	cam.fov = fov


## Zwischen den Bildern rechnet nur die Physik: schnell auch ohne Grafikkarte.
func _go(ticks: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in ticks:
		await physics_frame
	RenderingServer.render_loop_enabled = true


func _snap() -> void:
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	shots.append(img)


func _sheet(name: String, cols := 4) -> void:
	if shots.is_empty():
		return
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var img := Image.create(w * cols, h * ceili(float(shots.size()) / cols), false, Image.FORMAT_RGB8)
	for i in shots.size():
		img.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	img.save_png("%s/%s.png" % [o("out", "/tmp"), name])
	print("Bild ", name)


func _car(at := Vector3.ZERO, model := ""):
	var v = lab.VehicleC.new()
	v.setup(o("modell", "limousine") if model == "" else model, Color(0.14, 0.26, 0.5))
	root.add_child(v)
	v.global_position = at + Vector3(0, 0.02, 0)
	return v


func _flammen() -> void:
	var v = _car()
	_view(Vector3(-4.6, 1.75, -5.6), Vector3(0.2, 1.0, 0))
	await _go(30)
	v.ignite(true)
	for s: int in [30, 90, 120, 120]:
		await _go(s)
		await _snap()
	_view(Vector3(-1.9, 1.65, -2.5), Vector3(0.1, 1.2, -1.0), 75.0)      # Augenhöhe, direkt davor
	await _snap()
	_view(Vector3(-2.2, 1.65, 1.2), Vector3(0.0, 1.0, -0.6), 75.0)
	await _snap()
	_view(Vector3(-3.0, 7.5, -4.0), Vector3(0, 0.8, 0))
	await _snap()
	_view(Vector3(-4.6, 1.75, -5.6), Vector3(0.2, 1.0, 0))
	while not v.has_exploded:
		await _go(1)
	for s: int in [2, 5, 9, 16, 40]:
		await _go(s)
		await _snap()
	await _go(240)
	await _snap()
	_view(Vector3(-2.4, 1.65, -1.2), Vector3(0.0, 1.0, 0.2), 75.0)
	await _snap()
	await _go(60 * 17)
	_view(Vector3(-4.6, 1.75, -5.6), Vector3(0.2, 1.0, 0))
	await _snap()
	await _go(60 * 10)
	await _snap()


func _bus() -> void:
	var bus = load("res://scripts/carfire/burning_bus.gd").new()
	bus.setup({"hl": 6.0, "hw": 1.28, "model": "bus_solo", "paint": Color(0.75, 0.74, 0.7)})
	root.add_child(bus)
	_view(Vector3(-8.5, 2.6, 10.5), Vector3(0, 1.8, 1.5), 60.0)
	bus.ignite()
	for s: int in [120, 200, 200]:
		await _go(s)
		await _snap()
	while not bus.has_exploded:
		await _go(1)
	for s: int in [6, 14, 24, 14, 20, 40, 90, 120]:
		await _go(s)
		await _snap()
	_view(Vector3(-6.0, 2.2, 6.5), Vector3(0, 1.4, 1.0), 65.0)
	await _snap()


## Wie das Auto selbst kaputtgeht: abbrennen (ohne Flammen davor mit `--ohne=1`), die Knalle nacheinander, das Gerippe von allen Seiten.
func _wrack() -> void:
	var v = _car()
	_view(Vector3(-4.4, 1.9, -4.6), Vector3(0.1, 0.8, 0), 52.0)
	await _go(20)
	v.ignite(true)
	if opts.has("ohne"):
		v.fire.visible = false
		v.fire.set_process(false)
	for s: int in [60, 60, 60, 60, 80, 80, 60]:
		await _go(s)
		if opts.has("ohne"):
			for c in v.fire.get_children():
				if c is Node3D and not c is Light3D:
					c.visible = false
		await _snap()
	while not v.has_exploded:
		await _go(1)
	_view(Vector3(-6.5, 2.6, -7.0), Vector3(0, 1.4, 0), 60.0)
	for s: int in [4, 10, 14, 16, 8, 12, 20, 50, 60]:
		await _go(s)
		await _snap()
	await _go(240)
	_view(Vector3(-4.4, 1.9, -4.6), Vector3(0.1, 0.7, 0), 52.0)
	await _snap()
	if opts.has("ohne"):
		for f in root.find_children("*", "CPUParticles3D", true, false):
			f.visible = false
	for e: Array in [[Vector3(-3.6, 1.7, 0.2), 60.0], [Vector3(3.2, 2.0, 3.8), 55.0], [Vector3(-7, 5, -7), 60.0]]:
		_view(e[0], Vector3(0, 0.6, 0), e[1])
		await _snap()
	print("Teile: ", root.get_tree().get_nodes_in_group("car_parts").map(func(b): return "%s %.1f m" % [b.name, b.global_position.length()]))


func _knall() -> void:
	for e in [[1.5, 0.3], [3.5, -0.8], [5.2, 1.0]]:
		lab.ped(Vector3(-0.9 - float(e[0]), 0, float(e[1])), 0.0)
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	lab._box(wall, Vector3(0.3, 2.4, 2.4), Vector3.ZERO)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.3, 2.4, 2.4)
	mi.mesh = bm
	wall.add_child(mi)
	wall.position = Vector3(-3.0, 1.2, 4.6)       # vor dem Einhängen: sonst steckt sie einen Schritt lang im Auto und schleudert es weg
	root.add_child(wall)
	var safe = lab.ped(Vector3(-3.7, 0, 5.4), 0.0)
	await _go(3)                         # Personen entstehen im Ursprung und würden das Auto wegschleudern
	var v = _car()
	_view(Vector3(-7.5, 3.4, -7.5), Vector3(-2.2, 0.8, 0.8), 55.0)
	await _go(30)
	await _snap()
	print("Auto steht bei ", v.global_position)
	v._explode()
	for i in int(o("bilder", "15")):
		await _go(int(o("schritt", "6")) if i < 8 else 40)
		await _snap()
	print("hinter der Wand: Gesundheit %.0f" % safe.health)


func _person() -> void:
	var p = lab.ped(Vector3.ZERO, 0.0, int(o("seed", "9101")))
	await _go(20)
	harm.set_alight(p, Vector3(0, 0, 3))
	for i in int(o("bilder", "24")):
		await _go(int(o("schritt", "18")))
		var h: Vector3 = p._hips_world()
		_view(Vector3(h.x - 2.6, 1.5, h.z - 2.2), Vector3(h.x, 0.75, h.z), 55.0)
		await _snap()
		print("%2d Phase %s Zustand %d Gesundheit %.0f Hüfte %.2f" % [i, harm.burning[0].phase if not harm.burning.is_empty() else "-", p.state, p.health, h.y])


func _rand() -> void:
	var v = _car()
	v.ignite(true)
	lab.game.player.global_position = Vector3(-1.0, 0, -1.4)
	_view(Vector3(-2.0, 1.65, -3.2), Vector3(0, 1.1, 0), 75.0)
	root.get_node("GameState").health = 100.0
	for i in 8:
		await _go(24)
		await _snap()
		print("Gesundheit %.0f, %s" % [root.get_node("GameState").health, harm.player_state()])


func _loeschen() -> void:
	var v = _car()
	v.ignite(true)
	_view(Vector3(-4.6, 1.75, -5.6), Vector3(0.2, 1.0, 0))
	await _go(240)
	await _snap()
	for i in 11:
		for k in 30:
			root.get_node("Events").send("fire_douse", {"pos": v.to_global(Vector3(0, 1, -1.2)), "radius": 1.5, "amount": 0.4})
			await _go(1)
		await _snap()
		print("Stärke %.2f Wärme %.2f %s" % [v.fire.power, v.fire.heat, v.fire.state] if is_instance_valid(v.fire) else "Feuer weg")
