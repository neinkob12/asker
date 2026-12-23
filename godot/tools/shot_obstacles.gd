extends SceneTree
## Bilder zu „nichts ist mehr Luft“ (Auftrag 63, docs/hindernisse.md):
##   xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 960x540 --script tools/shot_obstacles.gd -- --out=<Ordner> [--was=klauen,moped,rad,laterne,poller,leute,masten,roller] [--hour=14]
##   masten: --art=lantern,sign,litter,mailbox --kmh=15,40,80; roller (mit --systems=traffic,riders,impact,finds,obstacles): --kmh=50

var opts := {}
var main: Node
var cam: Camera3D
var out := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": String(opts.get("systems", "finds,riders,obstacles")), "grafik": String(opts.get("grafik", "hoch")), "nocustomers": "1", "nopatrol": "1", "new": "1", "stern": "0"}
	root.add_child(main)
	var guard := 0
	RenderingServer.render_loop_enabled = false
	while not main.game_ready and guard < 3000:
		await process_frame
		guard += 1
	RenderingServer.render_loop_enabled = true
	print("bereit ", Time.get_ticks_msec())
	main.day_night.running = false
	main.day_night.hour = float(opts.get("hour", "14"))
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	out = String(opts.get("out", "/tmp"))
	cam = Camera3D.new()
	cam.near = 0.08
	cam.fov = 50.0
	main.add_child(cam)
	for w in String(opts.get("was", "klauen,moped,rad,laterne,poller,leute")).split(","):
		await call("_" + w)
	quit(0)


func _save(n: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
	print("Bild ", n)


func _frames(n: int) -> void:
	RenderingServer.render_loop_enabled = false          # nur zeichnen, was auch gespeichert wird
	for i in n:
		await physics_frame
	RenderingServer.render_loop_enabled = true


func _look(from: Vector3, to: Vector3) -> void:
	cam.look_at_from_position(from, to)
	cam.make_current()


func _find(key: String) -> Transform3D:
	var ch = main.systems["finds"].chunks
	for round in 12:
		for c in ch.cells:
			for m in ch.cells[c]["standing"]:
				if m["key"] == key and not m["gone"] and (m["xf"] as Transform3D).basis.y.y > 0.7:
					return m["xf"]
		main.player.global_position = Vector3(-40.0 + 60.0 * (round % 4), 0.4, -60.0 + 60.0 * floorf(round / 4.0))
		await _frames(50)
	return Transform3D()


func _ego(at: Vector3, from_dir: Vector3) -> void:
	var pl = main.player
	pl.global_position = at + from_dir * 1.5 + Vector3(0, 0.1, 0)
	pl.rotation.y = atan2(from_dir.x, from_dir.z)
	pl.pitch = deg_to_rad(-22.0)
	pl.head.rotation.x = pl.pitch
	pl.head.get_viewport().get_camera_3d()
	for c in pl.find_children("*", "Camera3D", true, false):
		c.make_current()
		break
	await _frames(20)


func _klauen() -> void:
	for key in ["moped", "escooter", "bike_blue"]:
		var xf: Transform3D = await _find(key)
		await _ego(xf.origin, xf.basis.z.normalized())
		await _save("klauen_" + key)


func _moped() -> void:
	var xf: Transform3D = await _find("moped")
	await _ego(xf.origin, xf.basis.z.normalized())
	main.riding.use(main.riding.reachable())
	await _frames(5)
	var w = main.riding.mounted
	main.hud.visible = false
	_look(w.global_position + w.global_transform.basis * Vector3(2.5, 1.2, 0.2), w.global_position + Vector3(0, 0.8, 0))
	await _save("moped_sitzt")
	_look(w.global_position + w.global_transform.basis * Vector3(-1.5, 1.4, -2.3), w.global_position + Vector3(0, 0.8, 0))
	await _save("moped_vorn")
	main.riding.force_dismount()
	main.hud.visible = true


func _car(start: Vector3, d: Vector3, speed: float):
	var car = main.spawn_vehicle("van", Color(0.2, 0.3, 0.6), Transform3D(Basis.looking_at(d, Vector3.UP), start))
	await _frames(2)
	main.enter_vehicle(car)
	await _frames(15)
	main.hud.visible = false
	car.linear_velocity = d * speed
	return car


func _gone(car) -> void:
	if main.current_vehicle != null:
		main.exit_vehicle()
	main.vehicles.remove_child(car)
	car.queue_free()
	await _frames(5)


func _free_way(at: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	for i in 24:
		var d := Vector3(cos(i * PI / 12.0), 0, sin(i * PI / 12.0))
		var s := d.cross(Vector3.UP)
		var free := true
		for o: float in [-1.2, 0.0, 1.2]:
			for h: float in [0.3, 1.2]:
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(at - d * 12.0 + s * o + Vector3(0, h, 0), at - d * 0.8 + s * o + Vector3(0, h, 0), 1 | 4 | 32)).is_empty() \
						or not space.intersect_ray(PhysicsRayQueryParameters3D.create(at + d * 9.0 + s * o + Vector3(0, h, 0), at + d * 0.8 + s * o + Vector3(0, h, 0), 1 | 4 | 32)).is_empty():
					free = false
		if free:
			return d
	return Vector3.ZERO


func _hit(at: Vector3, d: Vector3, speed: float, label: String) -> void:
	var car = await _car(at - d * 9.0 + Vector3(0, 0.1, 0), d, speed)
	var s := d.cross(Vector3.UP)
	_look(at + s * 6.5 - d * 2.0 + Vector3(0, 2.6, 0), at + d * 1.5 + Vector3(0, 1.4, 0))
	await _save(label + "_1_vorher")
	for n in 3:
		await _frames([12, 14, 60][n])
		await _save("%s_%d" % [label, n + 2])
	await _gone(car)


func _rad() -> void:
	var ch = main.systems["finds"].chunks
	for c in ch.cells.keys():
		for m in ch.cells[c]["standing"]:
			if String(m["key"]).begins_with("bike_") and not m["gone"]:
				var at: Vector3 = m["xf"].origin
				var d := _free_way(at)
				if d != Vector3.ZERO:
					main.player.global_position = at - d * 9.0 + Vector3(0, 0.3, 0)
					await _frames(40)
					await _hit(at, d, 13.0, "rad")
					return


func _laterne() -> void:
	for p in main.world.placement["props"]:
		if p["model"] == "lantern":
			var at := Vector3(p["x"], p.get("h", 0.14), -p["y"])
			if at.length() > 90.0:
				continue
			var d := _free_way(at)
			if d != Vector3.ZERO:
				main.player.global_position = at - d * 9.0 + Vector3(0, 0.3, 0)
				await _frames(40)
				await _hit(at, d, 16.0, "laterne")
				return


func _poller() -> void:
	main.hud.visible = false
	_look(Vector3(-15.0, 5.0, 29.0), Vector3(-15.5, 1.5, 12.0))
	await _save("poller")


func _leute() -> void:
	for p in main.world.placement["props"]:
		if p["model"] != "bin240":
			continue
		var at := Vector3(p["x"], p.get("h", 0.14), -p["y"])
		var d := _free_way(at)
		if d == Vector3.ZERO:
			continue
		main.player.global_position = at + d.cross(Vector3.UP) * 6.0 + Vector3(0, 0.3, 0)
		await _frames(40)
		var ped = load("res://scripts/pedestrian.gd").new()
		main.peds.add_child(ped)
		ped.setup(4242)
		ped.global_position = at - d * 3.0
		await _frames(10)
		ped.walk_path(PackedVector3Array([at + d * 3.0]), 1.4)
		main.hud.visible = false
		var s := d.cross(Vector3.UP)
		_look(at + s * 1.0 - d * 4.5 + Vector3(0, 3.0, 0), at + Vector3(0, 0.6, 0))
		for n in 4:
			await _frames([50, 40, 35, 40][n])
			await _save("leute_%d" % (n + 1))
		return


## Demolierte Masten (Auftrag 65): Bildfolge je Art und Tempo, danach der Stumpf aus der Nähe.
func _masten() -> void:
	for art: String in String(opts.get("art", "lantern,sign,litter,mailbox")).split(","):
		for kmh: String in String(opts.get("kmh", "15,40,80")).split(","):
			var done := false
			for c in main.systems["obstacles"].masts.cells.values():
				for p: Dictionary in c:
					if done or p["kind"] != art or p.has("shot") or (p["pos"] as Vector3).length() > 260.0:
						continue
					var at: Vector3 = p["pos"]
					var d := _free_way(at)
					if d == Vector3.ZERO:
						continue
					p["shot"] = true
					main.player.global_position = at - d * 14.0 + Vector3(0, 0.3, 0)
					await _frames(30)
					print("Ort ", at, " ", Time.get_ticks_msec())
					if _free_way(at) == Vector3.ZERO:
						continue
					done = true
					await _film(at, d, float(kmh) / 3.6, "%s_%s" % [art, kmh])
					var s := d.cross(Vector3.UP)
					_look(at + s * 1.3 - d * 1.1 + Vector3(0, 1.1, 0), at + Vector3(0, 0.25, 0))
					await _save("%s_%s_stumpf" % [art, kmh])


func _film(at: Vector3, d: Vector3, speed: float, label: String, car = null) -> void:
	if car == null:
		car = await _car(at - d * maxf(6.0, speed * 0.55) + Vector3(0, 0.1, 0), d, speed)
	var s := d.cross(Vector3.UP)
	_look(at + s * 8.0 - d * 4.0 + Vector3(0, 2.8, 0), at + d * 2.5 + Vector3(0, 1.5, 0))
	var step := int(opts.get("schritt", "9"))
	var size := root.size
	var strip := Image.create(size.x * 3, size.y * 3, false, Image.FORMAT_RGB8)
	var start := false
	RenderingServer.render_loop_enabled = false
	var k := 0
	for i in 400:
		car.test_input = Vector2(1.0 if car.forward_speed() < speed else 0.0, 0.0)
		await physics_frame
		var gap: float = (at - car.global_position).dot(d) - car.size.z * 0.5
		if gap < 1.2:
			start = true
		if start and i % step == 0:
			RenderingServer.render_loop_enabled = true
			await RenderingServer.frame_post_draw
			RenderingServer.render_loop_enabled = false
			print("  ", k, " ", Time.get_ticks_msec())
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(size.x, size.y)
			strip.blit_rect(img, Rect2i(Vector2i.ZERO, size), Vector2i(size.x * (k % 3), size.y * (k / 3)))
			k += 1
			if k == 9:
				break
	RenderingServer.render_loop_enabled = true
	strip.save_png("%s/%s.png" % [out, label])
	print("Film ", label)
	await _gone(car)


## E-Roller mit Fahrer auf der Straße, von hinten angefahren.
func _roller() -> void:
	for kmh: String in String(opts.get("kmh", "50")).split(","):
		main.player.global_position = Vector3(12, 0.3, 100)
		await _frames(60)
		var body = main.systems["riders"].spawn_rider(String(opts.get("art", "scooter")), Vector3(12, 0, 100), Vector3.ZERO, 0.0)
		if body == null:
			print("kein Fahrer")
			continue
		await _frames(5)
		main.systems["traffic"].set_physics_process(false)
		var d := Vector3(body.veh.dir.x, 0, body.veh.dir.y)
		var at: Vector3 = body.global_position
		var speed := float(kmh) / 3.6
		var car = await _car(at - d * maxf(6.0, speed * 0.55) + Vector3(0, 0.1, 0), d, speed)
		main.systems["traffic"].set_physics_process(true)
		await _film(at, d, speed, "roller_%s" % kmh, car)
		for b in main.systems["obstacles"].run_over.wrecks:
			if is_instance_valid(b["body"]):
				var w: Vector3 = b["body"].global_position
				_look(w + Vector3(1.6, 1.4, 1.2), w)
				await _save("roller_%s_wrack" % kmh)
				break
