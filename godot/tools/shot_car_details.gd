extends SceneTree
## Bilder zu den Autodetails (Auftrag 67, docs/details-autos.md), ohne die Stadt. Jeder Modus speichert einen Bogen `<modus>_<modell>.png`:
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 640x360 --fixed-fps 60 --script tools/shot_car_details.gd -- --out=<Ordner> --mode=marks [--modell=coupe,van] [--nacht=1]
## Modi: `marks` (Vollbremsung, Anfahren, Drift, Gras), `flat` (platte Reifen), `doors` (Türen, Haube, Klappe), `police` (Türen der
## Streife), `bike` (brennende Zweiräder).

const PAINT := {"klein": Color(0.72, 0.12, 0.1), "kompakt": Color(0.06, 0.24, 0.58), "coupe": Color(0.75, 0.32, 0.03), "kombi": Color(0.14, 0.26, 0.42),
	"limousine": Color(0.54, 0.56, 0.59), "suv": Color(0.18, 0.29, 0.23), "van": Color(0.85, 0.85, 0.83), "taxi": Color(0.93, 0.78, 0.18)}


## Ersatz für das System `details`, wenn kein Spiel läuft.
class FakeSys extends Node:
	var game: Node
	var vehicles: Node
	var world: Node
	var systems := {}
	func player_pos() -> Vector3:
		return get_viewport().get_camera_3d().global_position


var opts := {}
var cam: Camera3D
var shots: Array[Image] = []
var marks: Node3D
var night := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	night = opts.has("nacht")
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://shot_details.json"
	gs.autosave_enabled = false
	await process_frame
	_scene()
	RenderingServer.render_loop_enabled = false
	for model: String in String(opts.get("modell", "coupe")).split(","):
		shots.clear()
		await call("_mode_" + String(opts.get("mode", "marks")), model)
		_sheet("%s_%s%s" % [opts.get("mode", "marks"), model, "_nacht" if night else ""])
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
	env.glow_enabled = true
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(-150), 0)
	sun.light_energy = 0.12 if night else 1.35
	sun.light_color = Color(1.0, 0.94, 0.85)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 2, 800)
	cs.shape = box
	cs.position.y = -1.0
	ground.add_child(cs)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 800)
	fm.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.25, 0.25, 0.26)
	fmat.roughness = 0.9
	fm.material_override = fmat
	ground.add_child(fm)
	root.add_child(ground)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.fov = 50.0
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	load("res://scripts/mats.gd").set_night(1.0 if night else 0.0)


func _car(model: String, at := Vector3.ZERO, yaw := 0.0, speed := 0.0) -> Node3D:
	var v = load("res://scripts/vehicle.gd").new()
	v.setup(model, PAINT.get(model, Color(0.5, 0.5, 0.5)))
	root.add_child(v)
	var b := Basis(Vector3.UP, yaw)
	v.place(Transform3D(b, at), b * Vector3(0, 0, -speed))
	return v


func _look(from: Vector3, to: Vector3) -> void:
	cam.make_current()
	cam.global_position = from
	cam.look_at(to)


func _snap() -> void:
	RenderingServer.render_loop_enabled = true
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	shots.append(img)
	RenderingServer.render_loop_enabled = false          # dazwischen nur rechnen


func _sheet(file: String) -> void:
	if shots.is_empty():
		return
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var cols := 2 if shots.size() <= 4 else 3
	var out := Image.create(w * cols, h * ceili(float(shots.size()) / cols), false, Image.FORMAT_RGB8)
	for i in shots.size():
		out.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, floori(float(i) / cols) * h))
	out.save_png("%s/%s.png" % [opts.get("out", "/tmp"), file])
	print("Bogen ", file)


func _drive(v: Node3D, frames: int, gas := 0.0, steer := 0.0, brake := 0.0, hand := false) -> void:
	v.test_input = Vector2(gas, steer)
	v.test_brake = brake
	v.test_hand = hand
	for i in frames:
		await physics_frame
		if marks != null:
			marks.step(1.0 / 60.0, v.global_position, [v], null)


func _behind(v: Node3D, side := 3.0, back := 7.0, high := 2.6, ahead := 2.0) -> void:
	var b := v.global_transform.basis
	_look(v.global_position + b.x * side + b.z * back + Vector3(0, high, 0), v.global_position - b.z * ahead + Vector3(0, 0.3, 0))


func _mode_marks(model: String) -> void:
	if marks == null:
		marks = load("res://scripts/details/car_marks.gd").new()
		root.add_child(marks)
		marks.build()
	# 1 Anfahren mit Vollgas
	var v := _car(model, Vector3(0, 0, 100))
	v.set_driver(true)
	await _drive(v, 30)
	await _drive(v, 45, 1.0)
	_behind(v, 3.2, 6.0, 1.8, 0.0)
	await _snap()
	print("Anfahren: Tempo %.1f, Schlupf %s, Spur %.1f m" % [v.forward_speed(), str(v.wheel_slip), marks.length])
	await _drive(v, 150, 1.0)
	# 2 Vollbremsung
	print("Tempo vor der Bremsung %.1f" % v.forward_speed())
	await _drive(v, 60, 0.0, 0.0, 1.0)
	print("Bremsen: Schlupf %s, Verzögerung %.1f" % [str(v.wheel_slip), v._decel])
	_behind(v, -4.0, 9.0, 2.4, 0.0)
	await _snap()
	# 3 Handbremse in die Kurve
	await _drive(v, 200, 1.0)
	await _drive(v, 24, 0.2, 0.9, 0.0, true)
	await _drive(v, 20, 1.0, 0.5, 0.0, true)
	print("Drift: Winkel %.2f, Schlupf %s" % [v.slip_angle, str(v.wheel_slip)])
	_behind(v, 4.0, 7.0, 3.4, -1.0)
	await _snap()
	await _drive(v, 60, 0.6, -0.4)
	await _drive(v, 90, 0.0, 0.0, 1.0)
	_look(v.global_position + Vector3(0, 26, 18), v.global_position + Vector3(0, 0, 6))
	await _snap()
	print("Spur %.0f m, %d Vierecke" % [marks.length, marks.used])
	v.queue_free()
	await process_frame


func _mode_flat(model: String) -> void:
	var tires: Node = load("res://scripts/details/tires.gd").new()
	root.add_child(tires)
	var fake := FakeSys.new()
	fake.game = fake
	fake.vehicles = root
	root.add_child(fake)
	tires.setup(fake)
	var v := _car(model, Vector3(0, 0, 100))
	v.set_driver(true)
	await _drive(v, 40)
	v.set_flat(0)
	v.set_flat(2)
	await _drive(v, 90)
	var left := signf(v.wheels[0].position.x)
	_look(v.global_position + Vector3(0.5, 0.8, -4.4), v.global_position + Vector3(0, 0.6, 0))
	await _snap()
	_look(v.global_position + Vector3(left * 4.6, 0.7, -2.2), v.global_position + Vector3(0, 0.55, -0.3))
	await _snap()
	var w: Vector3 = v.to_global(v.wheels[0].position)
	_look(w + Vector3(left * 1.7, 0.25, -0.5), w + Vector3(0, -0.05, 0))
	await _snap()
	await _drive(v, 200, 1.0)
	for i in 30:
		await physics_frame
		tires.tick(1.0 / 60.0)
	var b := v.global_transform.basis
	_look(v.global_position + b.x * left * 3.2 + b.z * 4.6 + Vector3(0, 0.9, 0), v.global_position + b.x * left * 0.8 + Vector3(0, 0.3, 0))
	await _snap()
	print("Funken %d, Tempo %.1f" % [tires.sparking, v.linear_velocity.length()])
	tires.queue_free()
	v.queue_free()
	await process_frame


## Alles offen, von vier Seiten; `--auf=hood,door_l` nur diese Teile, `--winkel=0.6` Öffnung als Anteil.
func _mode_doors(model: String) -> void:
	var v := _car(model, Vector3(0, 0, 100))
	v.set_driver(false)
	for i in 30:
		await physics_frame
	var rig: Node = load("res://scripts/panels/panel_rig.gd").of(v)
	var want: Array = Array(String(opts["auf"]).split(",")) if opts.has("auf") else rig.cut.kinds.keys()
	rig._ensure(want)
	var share := float(opts.get("winkel", "0.8"))
	for k: String in want:
		if rig.panels.has(k):
			rig.panels[k]["open"] = float(rig.cut.kinds[k]["max"]) * share
			rig.panels[k]["node"].transform.basis = Basis(rig.cut.kinds[k]["axis"], rig.panels[k]["open"])
	rig.set_process(false)
	print("Teile ", rig.cut.kinds.keys())
	var c := v.global_position
	for e: Array in [[Vector3(-4.2, 1.9, -3.8), Vector3(0, 0.7, -0.4)], [Vector3(-3.4, 1.3, 1.2), Vector3(0, 0.7, -0.1)], [Vector3(1.2, 1.7, 4.9), Vector3(0, 0.8, 1.6)], [Vector3(1.0, 1.8, -3.9), Vector3(0, 0.7, -1.4)]]:
		_look(c + e[0], c + e[1])
		await _snap()
	v.queue_free()
	await process_frame


## Streifenwagen mit offenen Türen: Folie und Schrift gehen mit.
func _mode_police(_model: String) -> void:
	var v := _car("limousine", Vector3(0, 0, 100))
	v.set_paint(Color(0.86, 0.89, 0.95)) if v.has_method("set_paint") else null
	v.set_driver(false)
	var tv = load("res://scripts/life/traffic/traffic_veh.gd").new()
	tv.kind = "police"
	tv.model = "limousine"
	tv.hl = 2.4
	tv.hw = 0.95
	var em: Node3D = load("res://scripts/life/traffic/traffic_emergency.gd").new()
	v.body_mi.add_child(em)
	em.setup(tv)
	for i in 30:
		await physics_frame
	var c := v.global_position
	_look(c + Vector3(-4.6, 1.5, -2.0), c + Vector3(0, 0.6, 0))
	await _snap()
	var rig: Node = load("res://scripts/panels/panel_rig.gd").of(v)
	rig.swing(["door_l", "door_r", "door_rl"], true, 9.0)
	for i in 12:
		await process_frame
	await _snap()
	for i in 40:
		await process_frame
	_look(c + Vector3(-3.4, 1.7, -3.4), c + Vector3(-0.4, 0.6, -0.1))
	await _snap()
	_look(c + Vector3(3.6, 1.6, 3.6), c + Vector3(0.4, 0.6, -0.1))
	await _snap()
	v.queue_free()
	await process_frame


## Brennendes Zweirad: angezündet, halb verbrannt, Verpuffung, Gerippe. `--modell=bike,scooter,moped,motorbike`
func _mode_bike(kind: String) -> void:
	var two = load("res://scripts/two_wheeler.gd").new()
	var fake := FakeSys.new()
	fake.game = fake
	fake.vehicles = root
	root.add_child(fake)
	var part: Node = load("res://scripts/details/bike_fire.gd").new()
	fake.add_child(part)
	part.setup(fake)
	two.setup(kind)
	var f = load("res://scripts/riders/fallen_bike.gd").new()
	root.add_child(f)
	two.set_physics_process(false)
	f.stand(two, kind, Transform3D(Basis(Vector3.UP, 0.5), Vector3(0, 0, 100)))
	f.wrecked = true
	f.remove_from_group("fallen_bikes")
	_look(Vector3(-2.5, 1.35, 98.2), Vector3(0, 0.65, 100))
	part._light({"node": f, "kind": kind, "xf": f.global_transform}, "", false)
	var e: Dictionary = part.burning[0]
	var last := 0.0
	for at: float in [3.0, 6.2, 99.0, 999.0]:
		var n := 0
		while n < 60 * 24:
			await physics_frame
			part.tick(1.0 / 60.0)
			n += 1
			last += 1.0 / 60.0
			if last >= at or at == 99.0 and (e["melted"] and n > 14) or at == 999.0 and n > 60 * 5:
				break
		if at == 999.0:
			_look(f.global_position + Vector3(-1.6, 1.5, -1.6), f.global_position + Vector3(0, 0.15, 0))
			e["fire"].kill()
			for i in 200:
				await physics_frame
		await _snap()
	print("Zustand ", part.stats)
	f.queue_free()
	fake.queue_free()
	await process_frame
