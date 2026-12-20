extends SceneTree
## Bild vom Bus an der Haltestelle mit offenen Türen und Fahrgästen (Auftrag 56). Aufruf wie bei `shot_traffic.gd`:
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 960x540 \
##     --script tools/shot_bus.gd -- --bild=/abs/pfad/bus
## Es entstehen <pfad>_zu.png (Türen zu, Wartende am Bordstein), <pfad>_auf.png (Türen offen) und <pfad>_weg.png.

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
	var out := _arg("bild", "")
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://shot_bus_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic", "new": "1", "hour": "14", "nohud": "1", "nocustomers": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1200:
		await physics_frame
		n += 1
	var tr: Node = main.systems.get("traffic")
	for v in tr.sim.vehicles.duplicate():
		if v.kind == "bus":
			tr.sim.remove_vehicle(v, "shot")
	tr.bus_pax.force_near = true
	tr.bus_pax.force_wait = 3
	tr.bus_pax.force_out = 2
	var bus = null
	for bi in tr.sim.net.buses.size():
		if tr.sim._spawn_bus(bi, 0.0):
			for v in tr.sim.vehicles:
				if v.kind == "bus":
					bus = v
			break
	bus.pax_aboard = 5
	bus.rs = float(bus.stops[0]) - bus.hl - 20.0
	tr.sim._locate(bus)
	tr.sim._pose(bus)
	bus.prev_pos = bus.pos
	bus.prev_dir = bus.dir
	cam = Camera3D.new()
	cam.fov = 60.0
	if _arg("ortho", "") == "1":
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL    # Maßbild von der Seite: 13 m über die Bildbreite
		cam.size = 5.9
	cam.far = 300.0
	root.add_child(cam)
	cam.make_current()
	var shots := {"zu": false, "auf": false, "weg": false}
	if _arg("ohne", "") == "1":
		shots = {"zu": true, "auf": false, "weg": true}   # nur ein Bild: Karosserie ohne die eigenen Türen
	var t := 0
	while t < 60 * 40 and not (shots["weg"] and (shots["auf"] or _arg("ohne", "") != "1")):
		await physics_frame
		t += 1
		var body = tr.bodies.get(bus.id)
		var o: float = body.door_open() if body != null else 0.0
		var want := ""
		if _arg("ohne", "") == "1" and bus.state == "dwell" and bus.speed < 0.1 and body != null and not shots["auf"]:
			want = "auf"
		elif _arg("ohne", "") == "1":
			continue
		if not shots["zu"] and bus.pax_wait == 0 and bus.speed < 0.5 and bus.state == "dwell" and o < 0.01:
			want = "zu"
		elif not shots["auf"] and o > 0.98 and tr.bus_pax.stats["boarded"] >= 1:
			want = "auf"
		elif not shots["auf"] and o > 0.98 and t % 60 == 0 and bus.dwell < 6.0:
			want = "auf"
		elif shots["auf"] and not shots["weg"] and o < 0.01 and bus.state == "drive" and t > 120:
			want = "weg"
		if want != "":
			shots[want] = true
			if _arg("ohne", "") == "1":
				var bd = tr.bodies.get(bus.id)
				if bd != null and bd._doors != null:
					bd._doors.queue_free()
					bd._doors = null
			await _take(bus, "%s_%s.png" % [out, want])
	print("Bilder: ", shots)
	quit(0)


func _take(bus: TrafficVeh, path: String) -> void:
	var right := TrafficNet.right_of(bus.dir)
	var at := Vector3(bus.pos.x, 1.3, bus.pos.y) 
	var eye := at + Vector3(right.x, 0.0, right.y) * float(_arg("abstand", "11")) + Vector3.UP * 0.6
	main.player.global_position = Vector3(eye.x, 0.3, eye.z)
	cam.global_position = eye
	cam.look_at(at, Vector3.UP)
	for i in 4:
		await process_frame
	cam.global_position = eye
	cam.look_at(at, Vector3.UP)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("Bild gespeichert: ", path)
