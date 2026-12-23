extends SceneTree
## Bildfolge eines Fahrdienst-Halts im ganzen Spiel (Auftrag 66): Kamera auf dem Gehweg hinter dem Wagen, zwei Bilder je Sekunde ab dem Halten.
##   xvfb-run … godot --fixed-fps 60 --path godot --rendering-driver vulkan --resolution 960x540 --script res://tools/film_ride_hail.gd -- --out=<Ordner> [--art=out|in] [--stunde=13] [--jede=30]

var opts := {}
var main: Node
var sys: Node


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _run() -> void:
	var out := String(opts.get("out", "/tmp"))
	DirAccess.make_dir_recursive_absolute(out)
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://film_ride_hail.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "nocustomers": "1", "nopatrol": "1", "systems": "traffic,feel,life,figures"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	root.get_viewport().disable_3d = true
	sys = main.systems["traffic"]
	main.player.set_physics_process(false)
	main.day_night.running = false
	if GraphicsLevel.current != null:               # ohne Grafikkarte schaltete die Automatik nach dem ersten Bild auf „niedrig“
		GraphicsLevel.current.set_process(false)
		GraphicsLevel.current.apply(0)
	main.day_night.hour = float(opts.get("stunde", "13"))
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	gs.hour = main.day_night.hour
	main.hud.visible = false
	main.systems["life"].set_weather("clear", true)
	var cam := Camera3D.new()
	cam.fov = 50
	root.add_child(cam)
	cam.make_current()
	var kind := String(opts.get("art", "out"))
	sys.hail.force = kind
	sys.hail.force_near = true
	var shot := 0
	var eye := Vector3.ZERO
	for tries in 6:
		var r: Dictionary = {}
		for i in 2400:
			for v: TrafficVeh in sys.sim.vehicles:
				if v.kind == "car" and v.state == "drive" and v.hail == "" and HailBrand.MODELS.has(v.model) and v.pos.distance_to(sys.sim.viewer) < 60.0:
					v.hail = "rueber" if v.id % 2 == 0 else "flitz"
					v.paint = HailBrand.paint_of(v.hail)
					sys._drop_body(v)
			for q: Dictionary in sys.hail.rides:
				if q["phase"] == "come" and (q["veh"] as TrafficVeh).hail_stop > 0.0:
					r = q
			if not r.is_empty():
				break
			await physics_frame
		if r.is_empty():
			break
		var v: TrafficVeh = r["veh"]
		var spot: Vector3 = r["spot"]
		main.player.global_position = spot + Vector3(-v.dir.x, 0.2, -v.dir.y) * 7.0
		var t := 0
		while sys.hail.rides.has(r) and shot < 40:
			await physics_frame
			if r["phase"] == "come":
				continue
			t += 1
			if t % int(opts.get("jede", "30")) == 1:
				var right := TrafficNet.right_of(v.dir)
				var mid := Vector3(v.pos.x, 0.75, v.pos.y) - Vector3(v.dir.x, 0, v.dir.y) * 0.4 + Vector3(right.x, 0, right.y) * 1.3
				if t == 1:
					eye = _free_eye(v, mid)
				cam.look_at_from_position(eye, mid)
				root.get_viewport().disable_3d = false
				await process_frame
				await process_frame
				root.get_viewport().get_texture().get_image().save_png("%s/%s_%02d_%s.png" % [out, kind, shot, r["phase"]])
				root.get_viewport().disable_3d = true
				shot += 1
		print("Fahrt %d: %d Bilder, %s" % [tries, shot, sys.hail.stats])
		if int(sys.hail.stats[kind]) > 0:
			break
	OS.kill(OS.get_process_id())


## Ein Platz mit freiem Blick auf die Tür: weder Baum noch Schirm noch Mast in der Sichtlinie.
func _free_eye(v: TrafficVeh, mid: Vector3) -> Vector3:
	var f := Vector3(v.dir.x, 0, v.dir.y)
	var r := Vector3(TrafficNet.right_of(v.dir).x, 0, TrafficNet.right_of(v.dir).y)
	var space := main.get_viewport().world_3d.direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = 0.5
	for o: Vector2 in [Vector2(-3.9, 2.6), Vector2(-3.0, 3.4), Vector2(-1.5, 4.2), Vector2(0.5, 4.4), Vector2(2.5, 3.8), Vector2(-4.5, 1.2), Vector2(3.8, 2.4)]:
		var from := mid + f * o.x + r * o.y + Vector3(0, 0.95, 0)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.collision_mask = 1 | 4
		q.transform.origin = from
		q.motion = (mid - from) * 0.55
		if space.intersect_shape(q, 1).is_empty() and space.cast_motion(q)[0] > 0.99:
			return from
	return mid - f * 3.9 + r * 2.6 + Vector3(0, 0.95, 0)
