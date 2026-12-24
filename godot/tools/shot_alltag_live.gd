extends SceneTree
## Alltag in der echten Stadt (Auftrag 69 H, docs/alltag.md); die ganze Stadt lädt mit:
##   … godot --path godot --rendering-driver vulkan --fixed-fps 60 --resolution 960x540 --script tools/shot_alltag_live.gd -- --aus=/abs/ordner --szenen=hund,schach,lager,schlange,katze,spatzen,moewen,rempeln [--stunde=15]
## Gezeichnet werden nur die gespeicherten Bilder (alltag_<szene>.png)

var main: Node
var sys: Node
var opts := {"aus": "/tmp", "stunde": "15", "szenen": "hund,schach,lager,schlange,katze,spatzen,rempeln", "tag": "1"}
var cam: Camera3D


func _go(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		await process_frame


func _snap(key: String, from: Vector3, to: Vector3, fov := 50.0) -> void:
	main.player.hands.visible = false
	cam.fov = fov
	cam.look_at_from_position(from, to)
	cam.make_current()
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await process_frame
		cam.make_current()
	var img := root.get_texture().get_image()
	img.save_png(String(opts["aus"]) + "/alltag_%s.png" % key)
	print("Bild ", key, " nach ", Time.get_ticks_msec() / 1000, " s")
	RenderingServer.render_loop_enabled = false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs := root.get_node("GameState")
	gs.save_path = "user://shot_alltag_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "systems": "details,shops,obstacles,figures,life,feel,alltag", "nopatrol": "1", "nocustomers": "1", "hour": opts["stunde"], "weather": "clear"}
	root.add_child(main)
	RenderingServer.render_loop_enabled = false
	while not main.game_ready:
		await process_frame
	main.day_night.running = false
	main.day_night.hour = float(opts["stunde"])
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	gs.hour = main.day_night.hour
	main.hud.visible = false
	sys = main.systems["alltag"]
	print("Stadt steht nach ", Time.get_ticks_msec() / 1000, " s")
	if sys._task >= 0:                                          # ohne Zeichnen leert niemand die Schlange der Grafik: gleich hier abholen
		load("res://scripts/pool_wait.gd").done(sys._task)
		sys._task = -1
		sys.ready_now = true
	cam = Camera3D.new()
	cam.far = 900.0
	main.add_child(cam)
	for key: String in String(opts["szenen"]).split(","):
		await call("_" + key)
	print("Zähler ", sys.stats)
	OS.kill(OS.get_process_id())


func _to(p: Vector3) -> void:
	main.player.global_position = p
	main.player.velocity = Vector3.ZERO
	cam.look_at_from_position(p + Vector3(0, 1.6, 0), p + Vector3(0, 1.4, 5))
	cam.make_current()


func _free_one(reach := 60.0) -> Node:
	for i in 1500:
		for e: Array in sys.near(main.player.global_position, reach):
			if sys.is_free(e[1]) and e[1].cross.is_empty():
				return e[1]
		await process_frame
	return null


func _side(ped: Node3D, m: float, ang := 0.9, h := 1.3) -> Vector3:
	return ped.global_position + Vector3(sin(ped.look_yaw + ang) * m, h, cos(ped.look_yaw + ang) * m)


func _hund() -> void:
	var an: Node = sys.part("animals")
	for k: String in ["schaefer", "dackel"]:
		var ped: Node = await _free_one()
		_to(ped.global_position + Vector3(6, 0.1, 0))
		var b: Dictionary = an.dog_for(ped, k)
		await _go(200)
		await _snap("hund_" + k, _side(ped, 3.4), ped.global_position + Vector3(0, 0.75, 0))
		b["next"] = -1.0
		await _go(130)
		await _snap("hund_%s_riecht" % k, _side(b["a"].get_parent() if false else ped, 3.6, -0.9, 1.0), b["a"].global_position + Vector3(0, 0.3, 0), 42.0)
		await _go(130)
		await _snap("hund_%s_hebt" % k, _side(ped, 3.6, -0.9, 1.0), b["a"].global_position + Vector3(0, 0.3, 0), 42.0)
	an.clear()


func _place(key: String) -> void:
	var pl: Node = sys.part("places")
	pl._t = 1.0e9
	for s: Dictionary in pl.sites:
		if s["key"] != key:
			continue
		var f := Vector3(sin(s["yaw"]), 0, cos(s["yaw"]))
		_to(Vector3(s["pos"].x, 0.6, s["pos"].z) + f * 6.0)
		await _go(20)
		if pl.open_site(s):
			await _go(260)
			var l: Dictionary = pl.live[0]
			var side := f.cross(Vector3.UP)
			await _snap(key, l["pos"] + f * 2.7 + side * 1.9 + Vector3(0, 1.5, 0), l["pos"] + Vector3(0, 0.6, 0))
			pl.clear()
			return
	print("kein Platz für ", key)


func _schach() -> void:
	await _place("schach")


func _lager() -> void:
	await _place("lager")


func _schlange() -> void:
	var pl: Node = sys.part("places")
	for q: Dictionary in pl._doors:
		if q["pos"].length() > 120.0 or not q["kind"] in ["eis", "doener", "kiosk"]:
			continue
		_to(Vector3(q["pos"].x, 0.4, q["pos"].z) + q["face"] * 5.0)
		await _go(200)
		pl._next_queue = 0.0
		pl._start_queue(1.0)
		if pl.queue.is_empty():
			continue
		pl.queue["t"] = 30.0
		await _go(900)
		var at: Vector3 = pl.queue["pos"]
		await _snap("schlange", at + pl.queue["face"] * 4.5 + pl.queue["dir"] * 3.0 + Vector3(0, 1.7, 0), at + pl.queue["dir"] * 1.1 + Vector3(0, 1.0, 0), 55.0)
		return


func _katze() -> void:
	var an: Node = sys.part("animals")
	for i in 60:
		if an._new_cat():
			break
		await process_frame
	var l: Array = an.of("cat")
	if l.is_empty():
		print("keine Katze")
		return
	var a: Node3D = l[0]["a"]
	_to(a.global_position + Vector3(sin(l[0]["yaw"]), 0, cos(l[0]["yaw"])) * 4.0)
	await _go(150)
	if an.beasts.has(l[0]):
		await _snap("katze", a.global_position + Vector3(sin(l[0]["yaw"] + 0.5) * 1.7, 0.45, cos(l[0]["yaw"] + 0.5) * 1.7), a.global_position + Vector3(0, 0.15, 0), 45.0)


func _spatzen() -> void:
	var ped: Node = await _free_one()
	_to(ped.global_position + Vector3(0, 0.1, 5))
	var at: Vector3 = ped.global_position + Vector3(0, 0, 0)
	at.y = sys.ground(at)
	sys.part("animals").birds.sparrows_at(at, 11)
	await _go(100)
	await _snap("spatzen", at + Vector3(0, 0.6, 2.0), at, 45.0)
	sys.part("animals").birds.scare(at + Vector3(0, 0, 1), 5.0)
	await _go(24)
	await _snap("spatzen_auf", at + Vector3(0, 0.7, 2.6), at + Vector3(0, 0.7, 0), 60.0)


func _moewen() -> void:
	_to(Vector3(590, 1.0, 160))
	var p: Vector3 = sys.part("animals").birds._bank(Vector3(590, 0, -160))
	_to(p + Vector3(-9, 2.0, 0))
	await _go(240)
	await _snap("moewen", p + Vector3(-9, 2.2, 0), p + Vector3(8, 6.5, 0), 70.0)


func _rempeln() -> void:
	var ped: Node = await _free_one()
	var carry: Node = sys.part("carry")
	carry.strip(ped)
	carry.has[ped.get_instance_id()] = {"ped": ped, "items": [], "state": ped.state}
	carry.give(ped, "einkauf_papier")
	_to(ped.global_position + Vector3(0, 0.1, 1.6))
	await _go(4)
	sys.part("notice").bump(ped, Vector3(0, 0, -5))
	await _go(60)
	await _snap("rempeln", ped.global_position + Vector3(1.6, 1.5, 2.8), ped.global_position + Vector3(0, 0.55, -0.4))
	await _go(330)
	await _snap("rempeln_hebt", ped.global_position + Vector3(1.8, 1.3, 2.4), ped.global_position + Vector3(0, 0.5, 0))
