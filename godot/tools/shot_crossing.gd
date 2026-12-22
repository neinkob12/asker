extends SceneTree
## Bild einer Querung (Auftrag 56): stellt Leute an einen Übergang bei einem haltenden Auto und fotografiert, wenn jemand hinübergeht.
##   xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1280x720 --script res://tools/shot_crossing.gd -- --out=<Ordner> [--hour=12]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://"
	var hour := "12"
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--out="):
			out = String(a).substr(6)
		if String(a).begins_with("--hour="):
			hour = String(a).substr(7)
	root.get_node("GameState").save_path = "user://shot_crossing.json"
	root.get_node("GameState").autosave_enabled = false
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,tram", "nocustomers": "1", "hour": hour, "new": "1"}
	root.add_child(main)
	while not main.game_ready:
		await physics_frame
	main.hud.visible = false
	RenderingServer.render_loop_enabled = false          # gewartet wird ohne Bild, sonst dauert es im Software-Renderer ewig
	var guard: Node = main.peds.crossings
	var me: Vector3 = main.player.global_position
	var c: Dictionary = {}
	for k: Dictionary in guard.list:
		var l: float = Vector2(k["a"].x - k["b"].x, k["a"].z - k["b"].z).length()
		if k["road"] and not k["rail"] and l > 6.0 and l < 14.0 and (c.is_empty() or me.distance_to(k["a"]) < me.distance_to(c["a"])):
			c = k
	var a: Vector3 = c["a"]
	var b: Vector3 = c["b"]
	var way := (b - a).normalized()
	var side := way.cross(Vector3.UP)
	main.player.global_position = a - way * 1.0 + side * 6.0 + Vector3(0, 0.3, 0)
	main.player.visible = false
	for i in 60:
		await physics_frame
	var team: Array = main.peds.peds.slice(0, 4)
	for i in team.size():
		_send(guard, c, team[i], a if i % 2 == 0 else b, b if i % 2 == 0 else a, side * (0.8 * (i / 2)))
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.fov = 60.0
	cam.global_position = a - way * 1.5 + side * 7.0 + Vector3(0, 2.4, 0)
	cam.look_at((a + b) * 0.5 + side * -1.0 + Vector3(0, 0.8, 0))
	cam.make_current()
	var mid_at := Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5)
	for t in 7000:
		await physics_frame
		var there := 0
		for i in team.size():
			var p: Node = team[i]
			if p.cross.is_empty():          # drüben: gleich wieder zurück
				_send(guard, c, p, b if i % 2 == 0 else a, a if i % 2 == 0 else b, side * (0.8 * (i / 2)))
			if p.cross["phase"] == "over" and Vector2(p.global_position.x, p.global_position.z).distance_to(mid_at) < 2.5:
				there += 1
		var held := false
		for v in main.systems.get("traffic").sim.vehicles:
			held = held or v.speed < 0.6 and v.block_kind == "ped" and v.pos.distance_to(mid_at) < 13.0
		if there > 0 and (held or t > 5000):
			print("Auto hält, Bild nach ", t)
			break
	for p in main.peds.peds:
		p.set_physics_process(false)
	main.systems.get("traffic").set_physics_process(false)
	RenderingServer.render_loop_enabled = true
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join("querung.png"))
	print("Übergang ", a, " nach ", b, " ", guard.stats)
	quit()


func _send(guard: Node, c: Dictionary, p: Node, from: Vector3, to: Vector3, off: Vector3) -> void:
	p.global_position = from + off + Vector3(0, 0.2, 0)
	p.cross = {"i": guard.list.find(c), "from": from + off, "to": to + off, "road": true, "rail": false, "phase": "go", "t": 0.0}
	p.state = 0
	p.agent.target_position = from + off
