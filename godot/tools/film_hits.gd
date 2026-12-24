extends SceneTree
## Bilderbogen „Alle treffbar“ (Auftrag 67) im laufenden Spiel: Schuss durch die Scheibe, Zusammensacken, Panik, Totmann, Fahrerplatz, Fahrt;
## `laden`: Der Verkäufer stirbt mit dem Geld in den Händen.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --fixed-fps 60 --script tools/film_hits.gd -- --out=/ordner [--was=gast|fahrer|laden]
## Schreibt treffer_<was>.png, je Feld ein Zeitpunkt (links oben zuerst).

var main: Node
var player
var shots: Array[Image] = []


func _opt(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--" + k + "="):
			return String(a).substr(k.length() + 3)
	return d


func _initialize() -> void:
	_run.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await physics_frame
		root.get_node("GameState").health = 100.0


func _look(p: Vector3) -> void:
	var to: Vector3 = p - player.camera.global_position
	player.rotation.y = atan2(-to.x, -to.z)
	player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	player.head.rotation.x = player.pitch


func _snap(cam: Camera3D = null) -> void:
	if cam != null:
		cam.make_current()
	else:
		player.camera.make_current()
	root.disable_3d = false
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(800, 450, Image.INTERPOLATE_LANCZOS)
	shots.append(img)
	root.disable_3d = true
	player.camera.make_current()


func _aboard(v, lp: Vector3) -> void:
	var ride = main.systems["transit"]
	if ride.vehicle != null:
		ride.leave(false)
	lp.y = float(v.lay["floor"])
	player.global_position = v.to_world(lp, v.phys)
	ride._enter(v, lp)
	ride._glide = []


func _hit(who, from: Vector3) -> void:
	var shot := load("res://scripts/weapons/shot.gd") as GDScript
	var dir: Vector3 = (who.chest() - from).normalized()
	var hit: Dictionary = shot.cast(main.get_world_3d().direct_space_state, from, dir, 40.0, [player.get_rid()])
	if not hit.is_empty():
		shot.apply(hit, dir, (load("res://scripts/weapons/weapon_defs.gd") as GDScript).get_def("pistol"), from, main.systems["crime"].gore, 1.0)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var gs := root.get_node("GameState")
	gs.save_path = "user://film_hits.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	var was := _opt("was", "gast")
	main.args = {"systems": "shops,crime,actions" if was == "laden" else "traffic,tram,transit,impact,crime,actions", "nocustomers": "1", "nopatrol": "1", "hour": "13", "new": "1"}
	root.disable_3d = true
	root.add_child(main)
	while not main.game_ready:
		await physics_frame
	root.disable_3d = true
	main.day_night.running = false
	player = main.player
	if was == "laden":
		await _shop()
		_save(was)
		return
	var tram = main.systems["tram"]
	tram.sim.spawn_enabled = false
	tram.clear_trains()
	await physics_frame
	var trn = tram.sim.spawn_at_stop(0, 3.0)
	await physics_frame
	var v = tram.views[trn.id].wagons[0]
	player.global_position = v.to_world(Vector3(float(v.door_side) * 3.4, 0.7, 5.35), v.phys)
	for i in 240:
		await process_frame
		if v.driver_body != null and v.riders.figures() == v.riders.count():
			break
	var a = main.systems["crime"].armory
	a.give("pistol")
	var cam := Camera3D.new()
	cam.fov = 68
	root.add_child(cam)
	if was == "gast":
		var who = null
		for r in v.riders.recs:
			if r["fig"] != null and r["mode"] == "sit" and who == null:
				who = r["fig"].get_node("Treffbar")
		var lp: Vector3 = v.to_lane(who.chest(), v.draw)
		_aboard(v, Vector3(0, 0, lp.z + (2.0 if lp.z < 8.0 else -2.0)))
		a.draw("pistol")
		await _wait(40)
		_look(who.chest())
		await _snap()
		var out: Vector3 = v.to_world(Vector3(signf(lp.x) * 6.0, lp.y + 0.45, lp.z), v.draw)
		while not who.dead():
			_hit(who, out)
			await _wait(4)
		await _snap()
		await _wait(22)
		await _snap()
		await _wait(200)
		await _snap()
		cam.global_position = v.to_world(Vector3(signf(lp.x) * 3.6, 1.9, lp.z + 0.5), v.draw)
		cam.look_at(who.chest() + Vector3(0, 0.4, 0))
		await _snap(cam)
		cam.global_position = v.to_world(Vector3(float(v.door_side) * 9.0, 2.6, 2.0), v.draw)
		cam.look_at(v.to_world(Vector3(0, 1.4, 11.0), v.draw))
		await _snap(cam)
	else:
		_aboard(v, Vector3(0, 0, 3.0))
		a.draw("pistol")
		await _wait(40)
		_look(v.driver_body.chest())
		await _snap()
		while not v.driver_body.dead():
			_hit(v.driver_body, v.to_world(Vector3(0.3, 2.1, 3.0), v.draw))
			await _wait(6)
		await _wait(150)
		_look(v.driver_body.chest())
		await _snap()
		_aboard(v, Vector3(0, 0, 2.6))
		main.systems["transit"].use(player)
		await _wait(130)
		await _snap()
		cam.global_position = v.to_world(Vector3(0.5, 2.25, 6.6), v.draw)
		cam.look_at(v.to_world(Vector3(0, 0.7, 3.6), v.draw))
		await _snap(cam)
		Input.action_press("move_forward")
		await _wait(60 * 12)
		await _snap()
		cam.global_position = v.to_world(Vector3(-4.5, 3.0, -8.0), v.draw)
		cam.look_at(v.to_world(Vector3(0, 1.4, 5.0), v.draw))
		await _snap(cam)
	_save(was)


func _shop() -> void:
	main.day_night.hour = 13.0
	root.get_node("GameState").weekday = 2
	var shops = main.systems["shops"]
	var crime = main.systems["crime"]
	var r = shops.rooms["chlodwigplatz-9-kiosk"]
	player.global_position = r.door_at(2.5) + Vector3(0, 0.1, 0)
	for i in 900:
		await process_frame
		if r.is_up():
			break
	player.global_position = r.door_at(-1.0) + Vector3(0, 0.1, 0)
	for i in 400:
		await process_frame
		if shops.current_shop() != null and is_instance_valid(r.place.clerk):
			break
	var clerk = r.place.clerk
	var spot: Dictionary = clerk.get_meta("till", {})
	var room := clerk.get_parent() as Node3D
	player.global_position = room.global_transform * (spot["at"] as Vector3 + Vector3(0.5, 0, 1.5))
	player.global_position.y = room.global_position.y + 0.1
	await _wait(30)
	crime.armory.give("pistol")
	crime.armory.draw("pistol")
	await _wait(40)
	crime.robbery.begin(clerk)
	for i in 900:
		_look(clerk.global_position + Vector3(0, 1.15, 0))
		await _wait(1)
		if crime.robbery.act != null and crime.robbery.act.pile.held:
			break
	await _wait(6)
	await _snap()
	var shot := load("res://scripts/weapons/shot.gd") as GDScript
	for k in 6:
		if clerk.dead:
			break
		var chest: Vector3 = clerk.skeleton.global_transform * clerk.skeleton.get_bone_global_pose(clerk.skeleton.find_bone("DEF-spine.003")).origin
		var from: Vector3 = player.camera.global_position
		var dir := (chest - from).normalized()
		var hit: Dictionary = shot.cast(main.get_world_3d().direct_space_state, from, dir, 6.0, [player.get_rid()])
		if not hit.is_empty():
			shot.apply(hit, dir, (load("res://scripts/weapons/weapon_defs.gd") as GDScript).get_def("pistol"), from, crime.gore, 1.0)
		await _wait(2)
	await _wait(8)
	await _snap()
	await _wait(12)
	await _snap()
	await _wait(100)
	_look(clerk.global_position + Vector3(0, 0.6, 0))
	await _snap()


func _save(was: String) -> void:
	var sheet := Image.create(800 * 2, 450 * ceili(shots.size() / 2.0), false, Image.FORMAT_RGB8)
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(0, 0, 800, 450), Vector2i(800 * (i % 2), 450 * (i / 2)))
	sheet.save_png(_opt("out", "/tmp") + "/treffer_%s.png" % was)
	print("Bild: fertig")
	root.get_node("GameState").delete_save()
	quit(0)
