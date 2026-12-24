extends SceneTree
## Autodetails in der laufenden Stadt (Auftrag 67, docs/details-autos.md): Bremsspuren, platter Reifen, lose Türen, Streife beim Aussteigen, brennendes Zweirad.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path godot --rendering-driver vulkan --fixed-fps 60 --resolution 640x360 \
##     --script tools/shot_car_details_live.gd -- --aus=/abs/ordner [--was=spur,platt,teile,streife,rad] [--stunde=15]
## Gerendert werden nur die gespeicherten Bilder; je Szene entsteht `live_<szene>.png`.

var main: Node
var opts := {"aus": "/tmp", "stunde": "15", "was": "spur,platt,teile,streife,rad"}
var shots: Array[Image] = []
var cam: Camera3D


func _go(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		await process_frame
	RenderingServer.render_loop_enabled = true


func _look(from: Vector3, at: Vector3) -> void:
	var space := (main as Node3D).get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.6, 0), from, 1)      # nicht durch eine Wand filmen
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		from = (hit["position"] as Vector3).lerp(at, 0.08)
	cam.look_at_from_position(from, at)
	cam.make_current()


## Stellt die Kamera im Abstand `far` um `at` dorthin, wo nichts davor steht (`keep` = das Gefilmte selbst).
func _free_look(at: Vector3, far: float, up: float, keep: Node3D, want := 0.0) -> void:
	var space := (main as Node3D).get_world_3d().direct_space_state
	var best := -1.0
	var pos := at + Vector3(far, up, 0)
	for i in 24:
		var a := want + float(i) / 24.0 * TAU
		var to := at + Vector3(sin(a) * far, up, cos(a) * far)
		var clear := far
		for side: float in [-0.7, 0.0, 0.7]:
			var q := PhysicsRayQueryParameters3D.create(at + Vector3(cos(a) * side, 0.1, -sin(a) * side), to)
			if keep is CollisionObject3D:
				q.exclude = [(keep as CollisionObject3D).get_rid()]
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				clear = minf(clear, (hit["position"] as Vector3).distance_to(at))
		if clear > best + 0.05:
			best = clear
			pos = to
	cam.look_at_from_position(pos, at)


func _snap() -> void:
	RenderingServer.render_loop_enabled = true
	cam.make_current()
	for i in 3:
		await process_frame
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	shots.append(img)


func _sheet(title: String) -> void:
	if shots.is_empty():
		return
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var out := Image.create(w * 2, h * ceili(shots.size() / 2.0), false, Image.FORMAT_RGB8)
	for i in shots.size():
		out.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i(i % 2 * w, floori(i / 2.0) * h))
	out.save_png("%s/live_%s.png" % [opts["aus"], title])
	shots.clear()
	print("Bogen ", title)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs := root.get_node("GameState")
	gs.save_path = "user://shot_cars_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,riders,impact,obstacles,finds,carfire,details,crime,wanted,figures", "nocustomers": "1", "seed": "7"}
	root.add_child(main)
	RenderingServer.render_loop_enabled = false
	while not main.game_ready:
		await process_frame
	main.day_night.running = false
	main.day_night.hour = float(opts["stunde"])
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	main.hud.visible = false
	cam = Camera3D.new()
	cam.fov = 62.0
	main.add_child(cam)
	await _go(90)
	for part: String in String(opts["was"]).split(","):
		gs.health = 100.0
		await call("_" + part)
		_sheet(part)
	gs.delete_save()
	quit()


## Freie Stelle auf einer geraden Spur in der Nähe: [Ort, Richtung].
func _lane() -> Array:
	var me := Vector2(main.player_pos().x, main.player_pos().z)
	var net = main.systems["traffic"].net
	var best: Array = []
	for lane: int in net.lanes_near(me, 90.0):
		for k in 40:
			var p: Vector2 = net.pos_at(lane, k * 4.0)
			var q: Vector2 = net.pos_at(lane, k * 4.0 + 28.0)
			var bend: float = net.pos_at(lane, k * 4.0 + 14.0).distance_to((p + q) * 0.5)
			var d := ((p + q) * 0.5).distance_to(me)
			if p.distance_to(q) > 27.0 and bend < 0.3 and (best.is_empty() or d < best[2]):
				best = [Vector3(p.x, 0.0, p.y), Vector3(q.x - p.x, 0, q.y - p.y).normalized(), d]
	return best


func _drive_car(model: String, paint: Color, speed := 0.0) -> Node3D:
	var l := _lane()
	var fwd: Vector3 = l[1]
	return main.spawn_vehicle(model, paint, Transform3D(Basis(Vector3.UP, atan2(-fwd.x, -fwd.z)), l[0]), fwd * speed)


func _spur() -> void:
	var v = _drive_car("kombi", Color(0.12, 0.2, 0.34), 15.0)
	v.driven = true
	v.test_input = Vector2(0, 0)
	v.test_brake = 1.0
	main.player.global_position = v.global_position + v.global_basis.x * 6.0
	await _go(40)
	_look(v.global_position + v.global_basis.z * 7.0 + v.global_basis.x * 2.2 + Vector3(0, 1.7, 0), v.global_position + v.global_basis.z * 1.5)
	await _snap()
	await _go(150)
	_look(v.global_position + v.global_basis.z * 7.5 + v.global_basis.x * 1.6 + Vector3(0, 1.9, 0), v.global_position + v.global_basis.z * 2.5)
	await _snap()
	v.queue_free()
	await _go(3)


func _platt() -> void:
	var me: Vector3 = main.player_pos()
	var list: Array = main.world.parked.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n is Node3D and n.has_meta("parked_car"))
	list.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(me) < b.global_position.distance_to(me))
	var car: Node3D = list[0]
	var tires: Node = main.systems["details"].parts["tires"]
	var side := signf(car.to_local(me).x)
	var wheels: Array = load("res://scripts/car_models.gd").parts(tires.model_of(car))["wheels"]
	var n := 0
	while signf(wheels[n]["pos"].x) != side:
		n += 1
	var c := car.global_position
	_look(car.to_global(Vector3(side * 4.2, 1.5, -3.4)), c + Vector3(0, 0.5, 0))
	await _go(4)
	await _snap()
	tires.burst(car, n)
	await _go(50)
	await _snap()


func _teile() -> void:
	var v = _drive_car("limousine", Color(0.5, 0.07, 0.06))
	main.player.global_position = v.to_global(Vector3(-5, 0.2, 0))
	await _go(30)
	v.take_hit(8.5, v.to_global(Vector3(0.2, 0.6, -2.3)))
	await _go(4)
	v.take_hit(7.5, v.to_global(Vector3(-0.95, 0.6, -0.3)))
	await _go(16)
	_look(v.to_global(Vector3(-4.0, 1.7, -4.0)), v.to_global(Vector3(0, 0.6, -0.6)))
	await _snap()
	await _go(90)
	_look(v.to_global(Vector3(-3.4, 1.6, 0.9)), v.to_global(Vector3(-0.2, 0.7, -0.4)))
	await _snap()
	v.take_hit(12.0, v.to_global(Vector3(-0.95, 0.6, -0.3)))
	v.take_hit(12.0, v.to_global(Vector3(0.1, 0.6, -2.3)))
	await _go(70)
	_look(v.to_global(Vector3(-4.4, 2.0, -3.8)), v.to_global(Vector3(-0.4, 0.4, -0.6)))
	await _snap()
	v.queue_free()
	await _go(3)


func _streife() -> void:
	var wanted: Node = main.systems["wanted"]
	wanted.set_level(2)
	var u := {}
	for i in 5000:
		await _go(1)
		root.get_node("GameState").health = 100.0
		if wanted.heat < 40.0:
			wanted.set_level(2)
		wanted._last_seen_t = wanted._clock
		for x: Dictionary in wanted.units:
			if x["veh"] != null and x["veh"].node != null and not (x.get("exits", []) as Array).is_empty():
				u = x
		if not u.is_empty():
			break
	if u.is_empty():
		print("Streife kam nicht: ", wanted.units.size())
		return
	var body: Node3D = u["veh"].node
	for at: Array in [[0, 0], [1, 26], [2, 20], [3, 40], [4, 50], [5, 90]]:
		if int(at[0]) % 3 == 0:
			_free_look(body.to_global(Vector3(0, 0.9, -0.2)), 5.2, 1.1, body, body.global_rotation.y + PI * 0.75 + float(at[0]))
		await _go(maxi(int(at[1]), 1))
		if not is_instance_valid(body):
			break
		await _snap()
	print("Türen geschwungen: ", main.systems["details"].parts["panels"].stats)
	wanted.set_heat(0.0)


func _rad() -> void:
	var part: Node = main.systems["details"].parts["bikefire"]
	var me: Vector3 = main.player_pos()
	var list: Array = []
	for i in 40:                                          # die Zellen am Straßenrand füllen sich nach und nach
		list = part._near(me, 70.0)
		if list.any(func(t: Dictionary) -> bool: return t["kind"] == "bike" and t["node"] == null):
			break
		await _go(30)
	print("Zweiräder in der Nähe: ", list.map(func(t: Dictionary) -> String: return "%s%s" % [t["kind"], "" if t["node"] == null else "*"]))
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["xf"] as Transform3D).origin.distance_to(me) < (b["xf"] as Transform3D).origin.distance_to(me))
	var road: Array = list.filter(func(t: Dictionary) -> bool: return t["kind"] == "bike" and t["node"] == null)
	for kind: String in ["moped", "bike"]:
		if road.is_empty():
			print("kein Rad am Straßenrand")
			return
		var pick: Dictionary = road[0]
		if kind == "moped":                              # gleich daneben auf den Platz gestellt
			var w: Node3D = main.riding._make_wheeler("moped", Transform3D(Basis(Vector3.UP, 0.6), NavPoints.closest(main.patrol.nav_map, me + Vector3(3, 0, 3)) + Vector3(0, 0.1, 0)))
			await _go(20)
			pick = part._find(w, w.global_position)
		main.player.global_position = (pick["xf"] as Transform3D).origin + Vector3(9, 0.3, 0)
		await _go(5)
		var f: Node3D = part._light(pick, "", false)
		_free_look(f.global_position + Vector3(0, 0.6, 0), 3.4, 0.9, f)
		await _go(330)
		await _snap()
		var e: Dictionary = part.burning[-1]
		var n := 0
		while not e["melted"] and n < 900:
			await _go(1)
			n += 1
		await _go(9)
		await _snap()
		await _go(200)
		await _snap()
		e["fire"].kill()
		await _go(240)
		_free_look(f.global_position + Vector3(0, 0.25, 0), 2.1, 1.4, f)
		await _snap()
