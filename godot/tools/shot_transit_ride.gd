extends SceneTree
## Bilder vom Mitfahren im echten Spiel (Auftrag 56): Bahnsteig, offene Türen, im Wagen, auf dem Sitz, Bus am Bordstein und innen.
## Zwischen den Bildern zeichnet es nichts (`disable_3d`; die Zeichenschleife ganz abzuschalten ließ den Speicher volllaufen), deshalb reicht ein Lauf für alle.
##   xvfb-run godot --path godot --rendering-driver vulkan --fixed-fps 60 --script tools/shot_transit_ride.gd -- --ordner=/abs [--hour=14] [--nur=bahn|bus]

var main: Node
var player
var ride
var folder := ""
var prefix := ""


func _arg(n: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + n + "="):
			return a.get_slice("=", 1)
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func wait(n: int) -> void:
	for i in n:
		await physics_frame


func until(cond: Callable, sec: float) -> bool:
	for i in int(sec * 60.0):
		if cond.call():
			return true
		await physics_frame
	return false


func shot(name: String) -> void:
	root.disable_3d = false
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/%s%s.png" % [folder, prefix, name])
	print("Bild %s: %d Dreiecke, %d Zeichenaufrufe" % [name, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	root.disable_3d = true


## Spieler an eine Stelle neben oder in das Fahrzeug `v` (Gang-Koordinaten), Blick auf `look`.
func place(v, lane: Vector3, look: Vector3, pitch := 0.0) -> void:
	player.global_position = v.to_world(lane, v.phys)
	player.velocity = Vector3.ZERO
	aim(v, look, pitch)


func aim(v, look: Vector3, pitch := 0.0) -> void:
	var w: Vector3 = v.to_world(look, v.draw)
	var d: Vector3 = w - player.global_position
	player.rotation.y = atan2(-d.x, -d.z)
	player.pitch = pitch
	player.head.rotation.x = pitch


func _run() -> void:
	folder = _arg("ordner", "/tmp")
	prefix = _arg("vor", "")
	root.get_node("GameState").autosave_enabled = false
	root.get_node("GameState").save_path = "user://shot_ride_save.json"
	root.disable_3d = true        # auch beim Aufwärmen: sonst dauert der Start ohne Grafikkarte Minuten
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"hour": _arg("hour", "14.0"), "nopatrol": "1"}
	root.add_child(main)
	await until(func(): return main.game_ready, 60.0)
	player = main.player
	ride = main.systems["transit"]
	main.day_night.running = false
	var only := _arg("nur")
	if only == "halt":
		for k in _arg("halte", "0,3").split(","):
			await _halt(int(k))
	elif only != "bus":
		await _tram()
	if only != "bahn" and only != "halt":
		await _bus()
	print("fertig")
	quit(0)


func _tram() -> void:
	var tram = main.systems["tram"]
	tram.sim.spawn_enabled = false
	tram.clear_trains()
	await wait(2)
	var trn = tram.sim.spawn_at_stop(0, 0.0)
	await wait(3)
	var v = tram.views[trn.id].wagons[0]
	var sd := float(v.door_side)
	var hw := float(v.lay["hw"])
	place(v, Vector3(sd * (hw + 1.7), 0.35, -7.0), Vector3(0, 0, 6.0))
	await wait(20)
	await shot("1_bahnsteig_zu")
	await until(func(): return trn.doors > 0.97, 6.0)
	await wait(60)
	var d: float = v.lay["doors"][1]
	place(v, Vector3(sd * (hw + 1.9), 0.35, d - 2.4), Vector3(0, 0, d + 0.4))
	await wait(6)
	await shot("2_tuer_offen")
	place(v, Vector3(sd * (hw + 1.0), 0.35, d), Vector3(0, 0, d))
	await wait(6)
	Input.action_press("move_forward")
	await until(func(): return ride.vehicle != null and absf(ride.lp.x) < 0.35, 5.0)
	Input.action_release("move_forward")
	aim(v, Vector3(0.0, 0, 40.0))
	await wait(20)
	await shot("3_innen_halt")
	await until(func(): return trn.state == "run" and trn.v > 7.0, 60.0)
	aim(v, Vector3(0.1, 0, -20.0), -0.05)
	await shot("4_innen_fahrt")
	var seat := -1
	for i in v.lay["seats"].size():
		if absf(float(v.lay["seats"][i][1]) - ride.lp.z) < 5.0 and not v.riders.taken(i):
			seat = i
			break
	if seat >= 0 and ride.vehicle != null:
		ride.lp.z = float(v.lay["seats"][seat][1])
		ride.sit_down(seat)
		await wait(70)
		aim(v, Vector3(signf(float(v.lay["seats"][seat][0])) * 3.0, 0, ride.lp.z - 1.6), -0.02)
		await shot("5_sitz_fenster")
	# von außen: Zug in der Kurve, Spieler neben der Strecke
	ride.leave(false)
	player.global_position = main.spawn_point
	await wait(3)
	place(v, Vector3(-7.0, 0.3, -9.0), Vector3(0, 0, 14.0))
	await wait(3)
	await shot("6_aussen_fahrt")
	tram.clear_trains()
	await wait(5)


## Ein Halt auf Gleis 0 (Auftrag 56): leer vom Bahnsteig aus, mit haltendem Zug, und schräg von der Seite.
func _halt(k: int) -> void:
	var tram = main.systems["tram"]
	tram.sim.spawn_enabled = false
	tram.clear_trains()
	var rail = tram.rails[0]
	var st: Dictionary = rail.stops[k]
	var side := float(st["side"])
	var at := func(s: float, off: float) -> Vector3:
		var p: Vector3 = rail.pos_at(s)
		var d: Vector3 = rail.dir_at(s)
		return Vector3(p.x, 0.0, p.z) + Vector3(-d.z, 0.0, d.x) * side * off
	var a := float(st["a"])
	var b := float(st["b"])
	var mid := (a + b) * 0.5
	var stand := func(p: Vector3, look: Vector3, pitch: float) -> void:
		player.global_position = p
		player.velocity = Vector3.ZERO
		var d := look - p
		player.rotation.y = atan2(-d.x, -d.z)
		player.pitch = pitch
		player.head.rotation.x = pitch
	stand.call(at.call(mid - 9.0, 2.3) + Vector3(0, 0.35, 0), at.call(mid + 14.0, 2.4), -0.08)
	await wait(240)                                  # Umgebung und Wartende laden
	stand.call(at.call(mid - 9.0, 2.3) + Vector3(0, 0.35, 0), at.call(mid + 14.0, 2.4), -0.08)
	await wait(3)
	await shot("halt%d_1_bahnsteig" % k)
	tram.sim.spawn_at_stop(0, 2.5, k)
	await wait(110)
	stand.call(at.call(b + 9.0, -6.5) + Vector3(0, 0.35, 0), at.call(mid + 8.0, 0.5), 0.0)
	await wait(5)
	await shot("halt%d_2_zug" % k)
	stand.call(at.call(mid - 16.0, 2.7) + Vector3(0, 0.35, 0), at.call(mid + 6.0, 1.9), -0.03)
	await wait(5)
	await shot("halt%d_3_tuer" % k)


func _bus() -> void:
	var tr = main.systems["traffic"]
	var sim = tr.sim
	for v in sim.vehicles.duplicate():
		sim.remove_vehicle(v, "bild")
	sim.viewer = Vector2(1.0e5, 1.0e5)
	sim._spawn_bus(int(_arg("linie", "0")), 0.0)
	var bus = sim.vehicles.back()
	bus.rs = float(bus.stops[0]) - bus.hl - 30.0
	sim._locate(bus)
	sim._pose(bus)
	bus.prev_pos = bus.pos
	bus.prev_dir = bus.dir
	var r := TrafficNet.right_of(bus.dir)
	player.global_position = Vector3(bus.pos.x + r.x * 9.0, 0.4, bus.pos.y + r.y * 9.0)
	await until(func(): return bus.state == "dwell", 40.0)
	await wait(10)
	var v = bus.node.transit
	place(v, Vector3(4.6, 0.2, -4.5), Vector3(0, 0, 5.0))
	await wait(3)
	await shot("7_bus_halt")
	await until(func(): return v.door > 0.97, 8.0)
	bus.dwell += 12.0
	place(v, Vector3(3.6, 0.2, 3.2), Vector3(0, 0, 6.4))
	await wait(20)
	await shot("8_bus_tuer")
	place(v, Vector3(2.4, 0.2, 5.9), Vector3(0, 0, 5.9))
	await wait(6)
	Input.action_press("move_forward")
	await until(func(): return ride.vehicle != null and absf(ride.lp.x) < 0.2, 5.0)
	Input.action_release("move_forward")
	await until(func(): return bus.state == "drive" and bus.speed > 4.0, 60.0)
	aim(v, Vector3(0.0, 0, -20.0), -0.06)
	await shot("9_bus_innen")
