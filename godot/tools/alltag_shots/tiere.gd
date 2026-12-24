extends RefCounted
## Tiere ohne Stadt (tools/shot_alltag.gd --was=tiere): --arten=labrador,… --akte=stand,gang,trab,galopp,sitz,liegt,riecht,hebt,bellt --bilder= je Art eine Zeile

const AKTE := {
	"stand": {}, "gang": {"speed": 1.0}, "trab": {"speed": 3.0}, "galopp": {"speed": 7.0}, "sitz": {"sit": 1.0, "ears": 1.0}, "liegt": {"lie": 1.0}, "riecht": {"sniff": 1.0},
	"hebt": {"lift": 1.0, "tail_up": 0.4}, "bellt": {"jaw": 1.0, "ears": 0.6, "tail_up": 0.8}, "angst": {"crouch": 1.0, "ears": -1.0, "tail_up": -1.0}, "kratzt": {"sit": 1.0, "scratch": 1.0}, "hockt": {"squat": 1.0},
}

func run(tree: SceneTree, opt: Callable, out: String) -> void:
	var kinds: PackedStringArray = String(opt.call("arten", "labrador,schaefer,terrier,dackel,katze,fuchs,ratte")).split(",")
	var acts: PackedStringArray = String(opt.call("akte", "stand,gang,trab,sitz,liegt,riecht,hebt")).split(",")
	var cam := Camera3D.new()
	tree.root.add_child(cam)
	cam.current = true
	var yaw := deg_to_rad(float(opt.call("yaw", "55")))
	var zoom := float(opt.call("zoom", "1.0"))
	var res := tree.root.get_visible_rect().size
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var dx := 1.45
	var w := dx * acts.size() / zoom
	cam.size = w * res.y / res.x
	var rows := kinds.size()
	var dy := 1.15
	for r in rows:
		var coats: Array = AnimalData.COATS[AnimalData.LOOK.get(kinds[r], kinds[r])]
		var small := 0.56 / float(AlltagAnimal.load_kind(kinds[r])["spec"]["h"])
		if opt.call("gleich", "1") == "0":
			small = 1.0
		for i in acts.size():
			var a := AlltagAnimal.new()
			tree.root.add_child(a)
			a.setup(kinds[r], coats[(i + int(opt.call("fell", "0"))) % coats.size()], 1.0)
			var stand := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.4, 0.02, 1.4)
			stand.mesh = bm
			tree.root.add_child(stand)
			for c in tree.root.get_children():
				if c is MeshInstance3D and c != stand and (c as MeshInstance3D).mesh is PlaneMesh:
					c.visible = false
			a.scale = Vector3.ONE * minf(small, 3.2 if kinds[r] != "ratte" else 7.0)
			a.position = Vector3((i - (acts.size() - 1) * 0.5) * dx, -r * dy, 0)
			stand.position = a.position - Vector3(0, 0.01, 0)
			a.rotation.y = yaw
			var act: Dictionary = AKTE[acts[i]]
			for k: String in act:
				a.set(k, act[k] if k != "speed" else act[k] * sqrt(a.h / 0.56) * a.scale.y)
			for n in 80 + i * 4:
				a.step(1.0 / 60.0)
	cam.position = Vector3(0, -(rows - 1) * dy * 0.5 + 0.35 + 1.2, 6.0)
	cam.look_at(Vector3(0, -(rows - 1) * dy * 0.5 + 0.35, 0))
	for k in 4:
		await tree.process_frame
	await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png(out + ".png")
