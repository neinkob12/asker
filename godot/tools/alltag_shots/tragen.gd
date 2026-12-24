extends RefCounted
## Je Ding eine Person, die es trägt (tools/shot_alltag.gd --was=tragen): --dinge=a,b  --gehen=1  --blick=vorn|seite|hinten  --sek=1.6  --film=<Bilder>
## --nah=1 zeigt nur Hände und Ding

const STAGE := preload("res://tools/alltag_shots/stage_game.gd")

func run(tree: SceneTree, opt: Callable, out: String) -> void:
	GraphicsLevel.current = null
	var game := STAGE.new()
	tree.root.add_child(game)
	game.setup()
	var sys := AlltagSystem.new()
	game.add_child(sys)
	game.args = {"alltag": "carry,drops"}
	sys.setup(game)
	var keys: Array = CarryData.KINDS.keys()
	if opt.call("dinge", "") != "":
		keys = Array((opt.call("dinge", "") as String).split(","))
	var walk: bool = opt.call("gehen", "0") == "1"
	var view: String = opt.call("blick", "vorn")
	var gap := float(opt.call("abstand", "1.05"))
	var n := keys.size()
	var cam := Camera3D.new()
	tree.root.add_child(cam)
	cam.current = true
	var yaw := {"vorn": 0.35, "seite": PI * 0.5, "hinten": PI - 0.4}.get(view, 0.35) as float
	var width := n * gap
	cam.fov = 14.0 if opt.call("nah", "0") != "1" else 9.0
	var dist := maxf(width * 9.0 / 16.0, 2.0) * 0.5 / tan(deg_to_rad(cam.fov * 0.5)) * 1.02
	if opt.call("nah", "0") == "1":
		dist = 6.0
	cam.position = Vector3(0, 1.35, dist)
	cam.look_at(Vector3(0, 0.95, 0))
	var people: Array = []
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	for i in n:
		var k: Dictionary = CarryData.KINDS[keys[i]]
		var s := int(opt.call("seed", "40")) + i
		while true:                                            # eine passende Person suchen
			var l := PersonLook.roll(s, "civil")
			if (not k.has("sex") or k["sex"] == l["sex"]) and (not k.has("age") or (2 in k["age"]) == bool(l["old"])) and String(l["bag"]) == "" and (k["hold"] != "head" or l["hat"] == ""):
				break
			s += 100
		var at := Vector3((i - (n - 1) * 0.5) * gap, 0.02, 0)
		var speed := 1.25
		var ped := STAGE.person(game, s, at - (fwd * speed * float(opt.call("sek", "1.6")) if walk else Vector3.ZERO), yaw)
		sys.hold_still(ped)
		sys.carry_give(ped, keys[i])
		people.append(ped)
		var l3 := Label3D.new()
		l3.text = keys[i]
		l3.font_size = 26
		l3.pixel_size = 0.0035
		l3.position = Vector3(at.x, 0.02, 0.9)
		tree.root.add_child(l3)
	for k in 12:
		await tree.process_frame
	if walk:
		for i in n:
			var p: Pedestrian = people[i]
			p.walk_path(PackedVector3Array([p.global_position + fwd * 12.0]), 1.25)
	RenderingServer.render_loop_enabled = false
	for k in int(float(opt.call("sek", "1.6")) * 60.0):
		await tree.process_frame
	var shots := int(opt.call("film", "1"))
	for f in shots:
		RenderingServer.render_loop_enabled = false
		for k in int(opt.call("dichte", "6")):
			await tree.process_frame
		RenderingServer.render_loop_enabled = true
		for k in 2:
			await tree.process_frame
		await RenderingServer.frame_post_draw
		tree.root.get_texture().get_image().save_png(out + (".png" if shots == 1 else "_%02d.png" % f))
