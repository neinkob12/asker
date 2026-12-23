extends SceneTree
## Einzelbilder vom Verkehr in Bewegung (Auftrag 63), alle 0,2 s eines: `--szene=kurve` ein Auto biegt rechts ab, von oben;
## `--szene=hupe` vier Leute stehen vor dem eigenen Wagen, nach 0,6 s wird gehupt.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
##     --resolution 960x540 --fixed-fps 30 --script tools/film_traffic.gd -- --out=/ordner --szene=kurve [--bei=158,116] [--bilder=30]

var main: Node
var tr: Node


func _opt(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--" + k + "="):
			return String(a).substr(k.length() + 3)
	return d


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://film_traffic_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,figures", "new": "1", "hour": "13", "nohud": "1", "nocustomers": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	tr = main.systems.get("traffic")
	tr.sim.enabled_density = 0.0
	for v in tr.sim.vehicles.duplicate():
		tr.sim.remove_vehicle(v, "film")
	for i in tr.sim._bus_next.size():
		tr.sim._bus_next[i] = 1.0e9
	var cam := Camera3D.new()
	cam.far = 220.0
	root.add_child(cam)
	if _opt("szene", "kurve") == "hupe":
		await _horn(cam)
	else:
		await _curve(cam)
	quit()


func _shoot(count: int, at: Callable = Callable()) -> void:
	for i in count:
		if at.is_valid():
			at.call(i)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%02d.png" % [_opt("out", "/tmp"), _opt("szene", "kurve"), i])
		for k in 6:
			await process_frame


## Der engste rechtwinklige Rechtsbogen einer Nebenstraße in der Nähe des Starts.
func _curve(cam: Camera3D) -> void:
	var net: Object = tr.net
	var arc := -1
	var best := INF
	for l in net.count:
		if not net.is_arc[l] or net.source[l] < 0:
			continue
		var a: Vector2 = net.dir_at(l, 0.0)
		var b: Vector2 = net.dir_at(l, net.length[l])
		var turn := a.angle_to(b)
		var p: Vector2 = net.pos_at(l, net.length[l] * 0.5)
		if turn < 1.35 or turn > 1.8 or net.length[int(net.source[l])] < 22.0 or p.length() > 260.0:
			continue
		var note: float = net.length[l]
		if _opt("bei", "") != "":                 # dieselbe Ecke wie in einem anderen Stand: --bei=158,116
			var at := _opt("bei", "").split(",")
			note = p.distance_to(Vector2(float(at[0]), float(at[1])))
		if note < best:
			best = note
			arc = l
	var src := int(net.source[arc])
	var target: int = net.next[arc][0]
	var mid: Vector2 = net.pos_at(arc, net.length[arc] * 0.5)
	print("Bogen %d, %.1f m, bei %s" % [arc, net.length[arc], mid])
	main.player.global_position = Vector3(mid.x + 22.0, 0.5, mid.y + 22.0)
	cam.global_position = Vector3(mid.x, 27.0, mid.y + 0.1)
	cam.look_at(Vector3(mid.x, 0.0, mid.y), Vector3(0, 0, -1))
	cam.fov = 42.0
	cam.current = true
	var v = tr.sim._try_place(src, net.length[src] - 15.0, "car", true)
	var way: Array[int] = [src, arc, target]
	tr.sim.pursuit._set_route(v, way, v.s)
	v.speed = 6.0
	for i in 8:
		await physics_frame
	cam.current = true
	await _shoot(int(_opt("bilder", "30")))


func _horn(cam: Camera3D) -> void:
	var net: Object = tr.net
	var lane := -1
	var best := INF
	for l in net.count:
		if net.is_arc[l] or net.length[l] < 60.0 or not net.zones[l].is_empty():
			continue
		var a: Vector2 = net.pos_at(l, 6.0)
		if a.distance_to(net.pos_at(l, 54.0)) > 47.8 and a.length() < best:
			best = a.length()
			lane = l
	var p2: Vector2 = net.pos_at(lane, 6.0)
	var d2: Vector2 = net.dir_at(lane, 6.0)
	var base := Vector3(p2.x, 0, p2.y)
	var fwd := Vector3(d2.x, 0, d2.y)
	var side := fwd.cross(Vector3.UP).normalized()
	var car: Node = main.spawn_vehicle("klein", Color(0.55, 0.12, 0.1), Transform3D(Basis.looking_at(fwd), base + Vector3(0, 0.3, 0)))
	main.enter_vehicle(car)
	car.test_input = Vector2.ZERO
	var k := 0
	for o: Vector2 in [Vector2(5.5, 0.1), Vector2(7.5, -0.6), Vector2(10.0, 0.7), Vector2(13.0, 0.0), Vector2(8.0, 3.6)]:
		k += 1
		var p: Node = (load("res://scripts/pedestrian.gd") as GDScript).new()
		main.peds.add_child(p)
		p.setup(9300 + k, {}, "civil")
		p.global_position = base + fwd * o.x + side * o.y + Vector3(0, 0.1, 0)
		p.stand_still(false)
		p.act_time = 60.0
	cam.global_position = base - fwd * 6.5 + Vector3(0, 3.6, 0) - side * 1.0
	cam.look_at(base + fwd * 8.0 + Vector3(0, 0.6, 0))
	cam.fov = 60.0
	cam.current = true
	for i in 70:
		await physics_frame
	cam.current = true
	await _shoot(int(_opt("bilder", "24")), func(i: int) -> void:
		if i == 3:
			tr.horn.honk_player())
