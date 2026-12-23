extends SceneTree
## Kontaktbogen „Polizei fährt an“ (Auftrag 65): oben aus den Augen des Spielers mit Anzeige und Minikarte, unten der nächste Polizeiwagen von außen.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --fixed-fps 60 --script tools/film_wanted.gd -- --out=/ordner [--stern=2] [--zeiten=6,14,24,40]
## `--schuss=30,45` tötet zu diesen Sekunden den nächsten Beamten. Schreibt wanted_<stern>.png; je Spalte ein Zeitpunkt.

var main: Node
var gs: Node


func _opt(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--" + k + "="):
			return String(a).substr(k.length() + 3)
	return d


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	gs = root.get_node("GameState")
	gs.save_path = "user://film_wanted.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "game,traffic,crime,wanted,impact", "nocustomers": "1", "hour": "13", "new": "1", "seed": "7"}
	root.disable_3d = true                  # erst rechnen, dann zeichnen: jedes Bild kostet in Software Sekunden
	root.add_child(main)
	while not main.game_ready:
		await physics_frame
	root.disable_3d = true
	main.day_night.running = false
	var w = main.systems.get("wanted")
	var star := int(_opt("stern", "2"))
	var times := Array(_opt("zeiten", "6,14,24,40").split(",")).map(func(s: String) -> int: return int(s))
	var kills := Array(_opt("schuss", "").split(",", false)).map(func(s: String) -> int: return int(s))
	var sheet := Image.create(640 * times.size(), 720, false, Image.FORMAT_RGB8)
	var cam := Camera3D.new()
	cam.fov = 60
	root.add_child(cam)
	w.set_level(star)
	var k := 0
	for s in range(1, int(times.max()) + 1):
		for i in 60:
			gs.health = 100.0
			main.patrol.arrest_pending = true
			await physics_frame
		if w.level < star:
			w.set_level(star)
		w._last_seen_t = w._clock
		if kills.has(s):
			_kill_nearest()
			for i in 3:
				await physics_frame
		if not times.has(s):
			continue
		var p: Vector3 = main.player_pos()
		_look_at_police(p)
		root.disable_3d = false
		# unten: der Polizeiwagen, der dem Spieler am nächsten ist, vom Spieler aus gesehen über die Straße hinweg
		var car := p
		var gap := INF
		var from := []
		for u in w.units:
			if not w._is_on_duty(u):
				continue
			var at := Vector3(u["veh"].pos.x, 0.0, u["veh"].pos.y)
			from.append("%s %s %.0f m, %.0f Grad" % [u["role"], u["state"], at.distance_to(p), rad_to_deg(atan2(at.x - p.x, at.z - p.z))])
			if at.distance_to(p) < gap:
				gap = at.distance_to(p)
				car = at
		print("   ", from)
		cam.global_position = car + (p - car).normalized() * 17.0 + Vector3(0, 9, 0)
		cam.look_at(car + Vector3(0, 1, 0))
		for view in 2:
			(main.player.camera if view == 0 else cam).make_current()
			paused = true
			for i in 3:
				await process_frame
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(640, 360, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i(640 * k, 360 * view))
			paused = false
		main.player.camera.make_current()
		root.disable_3d = true
		k += 1
		print("Bild %d: %d s, Lage %d, %d Sterne, %d Polizeiwagen im Einsatz, %d Beamte" % [k, s, w.stage, w.level, w._on_duty(), main.patrol.all_cops().size()])
	sheet.save_png("%s/wanted_%d.png" % [_opt("out", "."), star])
	print("Bild fertig")
	quit()


func _nearest() -> Node3D:
	var best: Node3D = null
	for o in main.patrol.all_cops():
		if best == null or o.global_position.distance_to(main.player_pos()) < best.global_position.distance_to(main.player_pos()):
			best = o
	return best


func _look_at_police(p: Vector3) -> void:
	var o := _nearest()
	if o != null:
		main.player.rotation.y = atan2(p.x - o.global_position.x, p.z - o.global_position.z)


func _kill_nearest() -> void:
	var o := _nearest()
	if o != null:
		var at: Vector3 = o.global_position + Vector3(0, 1.3, 0)
		o.take_shot((at - main.player_pos()).normalized(), 900.0, main.player_pos(), at)
