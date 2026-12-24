extends RefCounted
## Schach, Lager, Zeitung, Karneval und Rempeln ohne Stadt (tools/shot_alltag.gd --was=orte --szene=schach|lager|rempeln|kopf --bilder=4 --takt=1.0)

const STAGE := preload("res://tools/alltag_shots/stage_game.gd")

func run(tree: SceneTree, opt: Callable, out: String) -> void:
	var game := STAGE.new()
	tree.root.add_child(game)
	game.setup()
	var sys := AlltagSystem.new()
	game.add_child(sys)
	game.args = {"alltag": "carry,drops,doings,notice,places"}
	sys.setup(game)
	sys._ticks = sys._ticks.filter(func(t: Array) -> bool: return t[0] in ["drops", "doings", "notice", "places"])
	var places: AlltagPlaces = sys.part("places")
	places._t = 1.0e9
	(sys.part("doings") as AlltagDoings)._next = 1.0e9
	var cam := Camera3D.new()
	tree.root.add_child(cam)
	cam.current = true
	cam.fov = 32.0
	var scene: String = opt.call("szene", "schach")
	game.player.global_position = Vector3(0, 0, 5)
	cam.position = Vector3(1.9, 1.75, 3.2)
	cam.look_at(Vector3(0, 0.7, 0))
	var look := Vector3(0, 0.7, 0)
	match scene:
		"schach", "lager":
			var l: bool = places.open_site({"key": scene, "pos": Vector3(0, 0.0, 0), "yaw": 0.5 if scene == "schach" else 0.0})
			if not l:
				print("ging nicht auf")
		"kopf":
			cam.position = Vector3(0.2, 1.6, 3.0)
			var i := 0
			for k: String in ["narrenkappe", "rote_nase", "kopfhoerer", "zeitung"]:
				var p := STAGE.person(game, 40 + i, Vector3(-1.1 + 0.75 * i, 0.02, 0), 0.4)
				sys.hold_still(p)
				sys.carry_give(p, k)
				i += 1
			look = Vector3(0, 1.45, 0)
		"rempeln":
			cam.position = Vector3(2.6, 1.9, 4.2)
			look = Vector3(0, 0.6, 0)
	cam.look_at(look)
	var ped: Pedestrian = null
	if scene == "rempeln":
		ped = STAGE.person(game, int(opt.call("seed", "44")), Vector3(0, 0.02, 0), 0.6)
		sys.hold_still(ped)
		sys.carry_give(ped, opt.call("ding", "einkauf_papier"))
	for k in 30:
		await tree.process_frame
	if ped != null:
		ped.act = "idle"
		(sys.part("notice") as AlltagNotice).bump(ped, Vector3(-1.5, 0, -4.8))
	var shots := int(opt.call("bilder", "4"))
	var step := int(float(opt.call("takt", "1.0")) * 60.0)
	var sheet: Image = null
	for f in shots:
		RenderingServer.render_loop_enabled = false
		for k in step - 2:
			await tree.process_frame
		RenderingServer.render_loop_enabled = true
		for k in 2:
			await tree.process_frame
		await RenderingServer.frame_post_draw
		var im := tree.root.get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		if sheet == null:
			sheet = Image.create(im.get_width() * mini(shots, 3), im.get_height() * ceili(shots / 3.0), false, Image.FORMAT_RGB8)
		sheet.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(im.get_width() * (f % 3), im.get_height() * int(f / 3.0)))
	sheet.save_png(out + ".png")
	print("Zähler ", sys.stats, " Klänge ", sys.audio.played)
