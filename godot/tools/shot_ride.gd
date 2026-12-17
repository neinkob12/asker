extends SceneTree
## Bilder von Fahrrad und E-Roller mit Fahrer in der Welt:
##   xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1280x720 --script tools/shot_ride.gd -- --out=<Ordner> [--kind=bike|scooter] [--hour=19]
## Schreibt ride_<art>_verfolger.png (Kamera hinter dem Fahrzeug, so wie im Spiel), _seite.png, _vorn.png (Nahaufnahmen des Fahrers),
## _parkt.png (abgestellt, vor dem Aufsteigen) und _hinweis.png (Ego-Sicht mit dem Hinweis).

var opts := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none"}          # ruhige Welt ohne Verkehr, Bahn und die übrigen Systeme
	root.add_child(main)
	var guard := 0
	while not main.game_ready and guard < 3000:
		await process_frame
		guard += 1
	main.day_night.running = false
	main.day_night.hour = float(opts.get("hour", "19"))
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	var out := String(opts.get("out", "/tmp"))
	var kind := String(opts.get("kind", "bike"))
	var w: TwoWheeler = null
	for c in main.riding.wheelers:
		if c.kind == kind:
			w = c
			break
	main.customers.enabled = false if "enabled" in main.customers else true
	# Ego-Sicht mit Hinweis
	var pl = main.player
	pl.global_position = w.global_position + w.global_transform.basis.x * 1.3 + Vector3(0, 0.1, 0)
	var d: Vector3 = w.global_position - pl.global_position
	pl.rotation.y = atan2(-d.x, -d.z)
	pl.pitch = deg_to_rad(-25.0)
	pl.head.rotation.x = pl.pitch
	for i in 20:
		await physics_frame
		await process_frame
	main.hud.visible = true
	await process_frame
	await process_frame
	_save("%s/ride_%s_hinweis.png" % [out, kind])
	main.hud.visible = false
	# abgestellt (Kamera von der Seite)
	var cam := Camera3D.new()
	cam.near = 0.08
	cam.fov = 40.0
	main.add_child(cam)
	_look(cam, w, Vector3(2.6, 1.0, 0.5))
	cam.make_current()
	for i in 6:
		await process_frame
	_save("%s/ride_%s_parkt.png" % [out, kind])
	# aufsteigen und losfahren
	main.riding.mount(w)
	await physics_frame
	Input.action_press("move_forward")
	for i in 70:
		await physics_frame
	main.riding.cam.make_current()
	for i in 6:
		await process_frame
	_save("%s/ride_%s_verfolger.png" % [out, kind])
	cam.make_current()
	_look(cam, w, Vector3(2.4, 1.1, 0.2))
	for i in 4:
		await physics_frame
		await process_frame
	_look(cam, w, Vector3(2.4, 1.1, 0.2))
	await process_frame
	_save("%s/ride_%s_seite.png" % [out, kind])
	_look(cam, w, Vector3(-1.6, 1.3, -2.4))
	await process_frame
	_save("%s/ride_%s_vorn.png" % [out, kind])
	Input.action_press("move_left")
	for i in 30:
		await physics_frame
	_look(cam, w, Vector3(-2.2, 1.3, -2.0))
	await process_frame
	_save("%s/ride_%s_kurve.png" % [out, kind])
	quit()


func _look(cam: Camera3D, w: Node3D, offset: Vector3) -> void:
	cam.global_position = w.global_transform * offset
	cam.look_at(w.global_position + Vector3(0, 0.95, 0), Vector3.UP)


func _save(path: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(path)
	print("Bild ", path)
