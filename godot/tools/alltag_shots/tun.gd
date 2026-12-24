extends RefCounted
## Kleine Handlungen als Bildfolge (tools/shot_alltag.gd --was=tun --tun=niesen,schuh,umarmung --bilder=6 --takt=0.6): je Handlung eine Spalte, je Zeit eine Zeile

const STAGE := preload("res://tools/alltag_shots/stage_game.gd")

func run(tree: SceneTree, opt: Callable, out: String) -> void:
	var game := STAGE.new()
	tree.root.add_child(game)
	game.setup()
	var sys := AlltagSystem.new()
	game.add_child(sys)
	game.args = {"alltag": "carry,drops,doings"}
	sys.setup(game)
	sys._ticks = sys._ticks.filter(func(t: Array) -> bool: return t[0] != "carry")
	game.player.global_position = Vector3(0, 0, 30)
	var doings: AlltagDoings = sys.part("doings")
	doings._next = 1.0e9
	var keys := Array((opt.call("tun", "niesen,schuh,schluessel,foto") as String).split(","))
	var gap := float(opt.call("abstand", "1.9"))
	var n := keys.size()
	var cam := Camera3D.new()
	tree.root.add_child(cam)
	cam.current = true
	cam.fov = 14.0
	cam.position = Vector3(0, 1.4, maxf(n * gap * float(tree.root.size.y) / tree.root.size.x, 2.2) * 0.5 / tan(deg_to_rad(7.0)))
	cam.look_at(Vector3(0, 0.95, 0))
	var yaw := float(opt.call("yaw", "0.7"))
	var todo: Array = []
	for i in n:
		var d: Dictionary = DoingsData.DOINGS[keys[i]]
		var x := (i - (n - 1) * 0.5) * gap
		var a := STAGE.person(game, int(opt.call("seed", "40")) + i * 3, Vector3(x - (0.5 if d.has("two") else 0.0), 0.02, 0), yaw)
		sys.hold_still(a)
		if d.has("needs"):
			sys.carry_give(a, d["needs"][0])
		var pool := [[1.0, a]]
		if d.has("two"):
			var b := STAGE.person(game, int(opt.call("seed", "40")) + 60 + i * 3, Vector3(x + 0.62, 0.02, 0), -PI * 0.5)
			sys.hold_still(b)
			pool.append([1.2, b])
		todo.append([a, keys[i], pool])
	for k in 20:
		await tree.process_frame
	for t: Array in todo:
		for e: Array in t[2]:
			(e[1] as Pedestrian).stand_timer = 1.0e9
			(e[1] as Pedestrian).act = "idle"
		var p: Pedestrian = t[0]
		var at := p.global_position
		if not doings.start(t[0], t[1], t[2], [at, at + Vector3(sin(yaw), 0.1, cos(yaw)) * 8.0]):
			print("startet nicht: ", t[1])
	var shots := int(opt.call("bilder", "6"))
	var step := int(float(opt.call("takt", "0.6")) * 60.0)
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
		var h := int(im.get_height() * 0.74)
		if sheet == null:
			sheet = Image.create(im.get_width(), h * shots, false, Image.FORMAT_RGB8)
		sheet.blit_rect(im, Rect2i(0, int(im.get_height() * 0.16), im.get_width(), h), Vector2i(0, h * f))
	sheet.save_png(out + ".png")
	print("Zähler ", sys.stats, " Klänge ", sys.audio.played)
