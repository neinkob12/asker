extends SceneTree
## Bilder vom Rheinufer und von Pfützen im laufenden Spiel (Auftrag 67, docs/wasser.md). Die ganze Stadt lädt mit (rund eine Minute):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path godot --rendering-driver vulkan --fixed-fps 60 --resolution 640x360 \
##     --script tools/shot_water.gd -- --aus=/abs/ordner --was=schwimmen,auto,leute,raus,dinge,pfuetze [--stunde=15] [--spalten=3]
## Je Thema ein Bogen `wasser_<was>.png`. Gerendert werden nur die gespeicherten Bilder.

const B := preload("res://scripts/details/water/water_balance.gd")

var main: Node
var water: Node
var pl
var gs: Node
var opts := {"aus": "/tmp", "stunde": "15", "was": "schwimmen", "spalten": "3"}
var shots: Array[Image] = []
var cam: Camera3D


func _go(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		await process_frame
	RenderingServer.render_loop_enabled = true


func _snap() -> void:
	RenderingServer.render_loop_enabled = true
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	shots.append(img)


func _sheet(title: String) -> void:
	if shots.is_empty():
		return
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var cols := int(opts["spalten"])
	var sheet := Image.create(w * mini(cols, shots.size()), h * ceili(shots.size() / float(cols)), false, Image.FORMAT_RGB8)
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	sheet.save_png(String(opts["aus"]) + "/wasser_%s.png" % title)
	print("Bogen ", title, " ", shots.size())
	shots.clear()


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	gs = root.get_node("GameState")
	gs.save_path = "user://shot_water_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": String(opts.get("systeme", "life,impact,riders,climb,details,obstacles,figures")), "nopatrol": "1", "nocustomers": "1"}
	root.add_child(main)
	RenderingServer.render_loop_enabled = false
	while not main.game_ready:
		await process_frame
	main.day_night.running = false
	main.day_night.hour = float(opts["stunde"])
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	gs.hour = main.day_night.hour
	gs.tips_enabled = false
	pl = main.player
	water = main.systems["details"].parts.get("water")
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.far = 900.0
	main.add_child(cam)
	for part: String in String(opts["was"]).split(","):
		await call("_" + part)
		_sheet(part)
	print("fertig")
	quit()


func _yaw_to(d: Vector3) -> float:
	return atan2(-d.x, -d.z)


func _at(s: float, off: float, y := 0.3) -> Vector3:
	var f := WaterArea.frame(s)
	return (f["at"] as Vector3) + (f["land"] as Vector3) * off + Vector3(0, y, 0)


func _put(p: Vector3, yaw: float, pitch := 0.0) -> void:
	if pl.ride != null:
		pl.ride.leave(false)
	pl.global_position = p
	pl.velocity = Vector3.ZERO
	pl.rotation.y = yaw
	pl.pitch = pitch


func _look(from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to)
	cam.make_current()


## Schwimmen aus den Augen: Blick aufs offene Wasser, zum Ufer, ein Zug, unter Wasser, Leiter
func _schwimmen() -> void:
	var f := WaterArea.frame(300.0)
	var land: Vector3 = f["land"]
	var along: Vector3 = f["along"]
	_put(_at(300, 2.4), _yaw_to(-land), -0.12)
	await _go(90)
	await _snap()
	_put(_at(290, -9, -3.85), _yaw_to(along + land * 0.55))
	await _go(100)
	await _snap()
	Input.action_press("move_forward")
	for n: int in [40, 26, 26, 26]:
		await _go(n)
		await _snap()
	pl.rotation.y = _yaw_to(-land + along * 0.4)
	for n: int in [30, 30]:
		await _go(n)
		await _snap()
	Input.action_release("move_forward")
	pl.pitch = -0.5
	await _go(50)
	await _snap()


## Leiter hinauf, aus den Augen und von außen
func _raus() -> void:
	for kind: String in ["ladder", "tyre", "stairs"]:
		var e := WaterArea.exit_near(_at(280, 0), [kind])
		var land: Vector3 = e["land"]
		_put(WaterArea.exit_water(e) - land * 0.9 + Vector3(0, -1.45, 0), _yaw_to(land), 0.1)
		await _go(40)
		water.swim.climb_out(WaterArea.exit_near(pl.global_position, [kind]))
		var t := float(B.EXITS[kind]["time"]) * 60.0
		for k in 5:
			await _go(int(t / 5.2))
			await _snap()
		await _go(30)
		await _snap()


## Ein Auto durchs Geländer: aus der Nähe von außen, dann aus dem Wagen bis ins Wasser
func _auto() -> void:
	var s := 262.0
	var f := WaterArea.frame(s)
	var land: Vector3 = f["land"]
	var along: Vector3 = f["along"]
	_put(_at(s, 3.0), 0.0)
	await _go(60)
	var v = main.spawn_vehicle(String(opts.get("modell", "kombi")), Color(0.55, 0.09, 0.08), Transform3D(Basis.looking_at(-land), _at(s, 8.5, 0.5)), Vector3.ZERO)
	await _go(30)
	main.enter_vehicle(v)
	v.linear_velocity = -land * 12.0
	_look(_at(s, 1.2, 1.9) + along * 11.0, _at(s, -3.5, -0.9))
	for n: int in [21, 18, 19, 14, 6, 6, 8, 14, 40]:
		await _go(n)
		_look(cam.global_position, (v.global_position * Vector3(1, 0, 1) + Vector3(0, -1.0, 0)) if is_instance_valid(v) else cam.global_position - land)
		await _snap()
	for n: int in [60, 200, 160, 60, 60, 60]:
		await _go(n)
		if is_instance_valid(v):
			_look(v.global_position * Vector3(1, 0, 1) + along * 5.5 + land * 4.5 + Vector3(0, -0.9, 0), v.global_position * Vector3(1, 0, 1) + Vector3(0, -2.3, 0))
		await _snap()
	pl.camera.make_current()
	await _go(60)
	await _snap()


func _ped(at: Vector3, seed_value: int):
	var p = (load("res://scripts/pedestrian.gd") as GDScript).new()
	main.peds.add_child(p)
	p.setup(seed_value, {}, "civil")
	p.global_position = at
	return p


## Leute fallen hinein, schwimmen, klettern die Leiter hoch
func _leute() -> void:
	var e := WaterArea.exit_near(_at(300, 0), ["ladder"])
	var s := float(e["s"])
	var land: Vector3 = e["land"]
	var along: Vector3 = e["along"]
	_put(_at(s, 7.0), 0.0)
	await _go(60)
	var p = _ped(_at(s, -4.5, 0.1), 6705)
	var q = _ped(_at(s + 3.0, -7.0, 0.1), 6711)
	await _go(3)
	p.start_ragdoll(-land * 2.0 + Vector3(0, 0.5, 0))
	q.die(-land)
	_look(_at(s, -6.5, -1.2) - along * 4.5, _at(s, -4.2, -2.3))
	for n: int in [30, 70, 60, 60, 60, 60]:
		await _go(n)
		var c: Vector3 = p.global_position
		_look(cam.global_position, Vector3(c.x, -2.3, c.z))
		await _snap()
	RenderingServer.render_loop_enabled = false
	for i in 1500:
		await process_frame
		if p.climber != null and p.climber.phase == "ladder":
			break
	RenderingServer.render_loop_enabled = false
	_look((e["at"] as Vector3) - land * 3.6 + along * 2.4 + Vector3(0, -0.4, 0), (e["at"] as Vector3) + Vector3(0, -0.9, 0))
	for n: int in [20, 30, 30, 30, 24, 24, 24, 30, 50]:
		await _go(n)
		if p.global_position.y > -0.45:
			_look(cam.global_position, (e["at"] as Vector3) + Vector3(0, 0.3, 0))
		await _snap()


func _dinge() -> void:
	_put(_at(300, 5.0), 0.0)
	await _go(30)
	var f := WaterArea.frame(300.0)
	var along: Vector3 = f["along"]
	var list := []
	var i := 0
	for k: String in ["crate", "bottle", "cone", "chair", "crate"]:
		var b = main.physprops.make_body(k, Transform3D(Basis(Vector3.UP, i), _at(299.0 + i * 0.9, -3.0 - (i % 2) * 0.9, 0.3)))
		b.freeze = false
		list.append(b)
		i += 1
	_look(_at(296.0, -5.5, -1.3), _at(300.5, -3.2, -2.3))
	for n: int in [40, 12, 60, 120, 200, 200]:
		await _go(n)
		await _snap()


func _pfuetze() -> void:
	var life: Node = main.systems.get("life")
	if life != null:
		life.set_weather("rain")
	main.day_night.apply()
	await _go(30)
	var amount := maxf(Mats._puddles_set.x, 0.0)
	print("Pfützen ", amount)
	var P: GDScript = load("res://scripts/details/water/puddles.gd")
	var sfx: Node = root.get_node("Sfx")
	var best := Vector3.INF
	var most := -1.0
	for x in range(-60, 60, 2):
		for z in range(30, 110, 2):
			if sfx.surface_at(Vector3(x, 0, z)) != "asphalt" or sfx.surface_at(Vector3(x + 9, 0, z)) != "asphalt" or sfx.surface_at(Vector3(x - 9, 0, z)) != "asphalt":
				continue
			var sum := 0.0
			for k in 7:
				sum += P.depth_at(x - 1.5 + k * 0.5, z, amount) + P.depth_at(x - 1.5 + k * 0.5, z + 1.5, amount)
			if sum > most:
				most = sum
				best = Vector3(x, 0, z)
	print("Pfütze ", best, " ", most)
	_put(best + Vector3(-9, 0.5, 6), 0.0)
	await _go(40)
	var ped = _ped(best + Vector3(0.6, 0.3, 3.1), 6705)
	await _go(5)
	ped.stand_still()
	ped.face(PI)
	var v = main.spawn_vehicle("kombi", Color(0.5, 0.09, 0.08), Transform3D(Basis.looking_at(Vector3(1, 0, 0)), best + Vector3(-9, 0.4, 0.75)), Vector3.ZERO)
	await _go(30)
	main.enter_vehicle(v)
	v.linear_velocity = Vector3(12, 0, 0)
	_look(best + Vector3(5.5, 1.3, 5.2), best + Vector3(-0.5, 0.5, 0.8))
	for n: int in [30, 5, 5, 5, 5, 5, 8, 12, 40]:
		await _go(n)
		await _snap()
	print("Räder ", main.systems["details"].parts["puddles"].stats)
