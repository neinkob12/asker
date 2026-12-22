extends SceneTree
## Bilder zur Verfolgung im Spiel (Auftrag 56, Strang „verfolgung“): Mannschaftswagen mit Einsatzzug und Linie, geklauter Streifenwagen in
## der Fahreransicht mit aussteigender Besatzung.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
##     --resolution 960x540 --script tools/shot_chase.gd -- --bild=/abs/pfad/jagd [--teile=trupp,klau] [--stunde=14]

var main: Node
var tr: Node
var w: Node
var gs: Node
var cam: Camera3D
var out := ""


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		gs.health = 100.0
		gs.down = false


func _shot(n: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_%s.png" % [out, n])
	print("Bild gespeichert: %s_%s.png" % [out, n])


func _look(from: Vector3, to: Vector3) -> void:
	cam.make_current()
	cam.global_position = from
	cam.look_at(to, Vector3.UP)


func _run() -> void:
	out = _arg("bild", "/tmp/jagd")
	gs = root.get_node("GameState")
	gs.save_path = "user://shot_chase_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,crime,wanted,carjack,figures", "nocustomers": "1", "hour": _arg("stunde", "14"), "new": "1"}
	root.add_child(main)
	while not main.game_ready:
		await physics_frame
	tr = main.systems["traffic"]
	w = main.systems["wanted"]
	cam = Camera3D.new()
	cam.fov = 60.0
	root.add_child(cam)
	await _frames(10)
	var parts := _arg("teile", "trupp,klau").split(",")
	if "trupp" in parts:
		await _team()
	if "klau" in parts:
		await _steal()
	quit(0)


func _team() -> void:
	w.set_level(4)
	var u: Dictionary = w.dispatch_patrol_car(main.player_pos() + Vector3(18.0, 0.0, 8.0), true)
	var v = u["veh"]
	var g := 0
	while String(u["state"]) == "going" and g < 900:
		for k in 10:
			tr.sim.step(1.0 / 25.0)
		tr.call("_handle_events")
		tr.call("_sync_bodies")
		await _frames(1)
		g += 1
		if w.level < 4:
			w.set_level(4)
	main.player.global_position = Vector3(v.pos.x + v.dir.x * 30.0, 0.5, v.pos.y + v.dir.y * 30.0)
	var c := Vector3(v.pos.x, 0.0, v.pos.y)
	var fwd := Vector3(v.dir.x, 0.0, v.dir.y)
	var right := Vector3(-v.dir.y, 0.0, v.dir.x)
	await _frames(130)
	_look(c + right * 6.0 + fwd * 3.5 + Vector3(0, 2.3, 0), c + right * 1.0 + Vector3(0, 1.1, 0))
	await _shot("aussteigen")
	await _frames(260)
	_look(c + fwd * 13.0 + right * 3.0 + Vector3(0, 2.0, 0), c + fwd * 5.0 + Vector3(0, 1.1, 0))
	await _shot("linie")
	if not (u["officers"] as Array).is_empty():
		var o: Node3D = u["officers"][0]
		var f: Vector3 = o.global_transform.basis.z
		for side in [1.0, -1.0]:
			_look(o.global_position + f * 1.9 * side + right * 0.9 + Vector3(0, 1.75, 0), o.global_position + Vector3(0, 1.3, 0))
			await _shot("helm_a" if side > 0.0 else "helm_b")


func _steal() -> void:
	w._reset()
	for x in tr.emergency_vehicles():
		tr.sim.remove_vehicle(x, "test")
	await _frames(5)
	var at: Vector3 = main.player_pos()
	var v = null
	for k in 16:
		var a := TAU * k / 8.0
		v = tr.sim.spawn_at("police", Vector2(at.x + cos(a) * (15.0 + k), at.z + sin(a) * (15.0 + k)), Vector2.ZERO, 0.0)
		if v != null:
			break
	tr.call("_sync_bodies")
	tr.call("_ensure_body", v)
	main.player.global_position = v.node.global_transform * Vector3(-(v.hw + 1.2), 0.3, 0.0)
	await _frames(3)
	main._on_request_enter(v.node)
	await _frames(70)
	main.player.camera.make_current() if main.current_vehicle == null else null
	var vc: Camera3D = null
	for c in main.find_children("*", "Camera3D", true, false):
		if c != cam and (vc == null or main.current_vehicle.is_ancestor_of(c)):
			vc = c
	if vc != null:
		vc.make_current()
	await _shot("fahrer")
	var car: Node3D = main.current_vehicle
	_look(car.global_transform * Vector3(-5.5, 2.6, -5.0), car.global_position + Vector3(0, 0.8, 0))
	await _shot("besatzung")
