extends RefCounted
## Alle eigenen Modelle im Raster (tools/shot_alltag.gd).

func run(tree: SceneTree, opt: Callable, out: String) -> void:
	(tree.root.get_node("Boden") as Node3D).visible = false
	var keys: Array = AlltagModels.names()
	keys.sort()
	if opt.call("nur", "") != "":
		keys = Array((opt.call("nur", "") as String).split(","))
	var cols := int(opt.call("spalten", "8"))
	var rows := ceili(float(keys.size()) / cols)
	var i := 0
	for k: String in keys:
		var mi := AlltagModels.make(k, Color(0, 0, 0, 0), 100.0, 100.0)
		var b := mi.mesh.get_aabb()
		var s := 0.8 / b.size.length()
		var holder := Node3D.new()
		holder.position = Vector3((i % cols - (cols - 1) * 0.5), ((rows - 1) * 0.5 - i / cols) * 1.0, 0)
		holder.scale = Vector3.ONE * s
		holder.rotation = Vector3(deg_to_rad(22), deg_to_rad(float(opt.call("yaw", "30"))), 0)
		mi.position = -b.get_center()
		holder.add_child(mi)
		tree.root.add_child(holder)
		var l := Label3D.new()
		l.text = k
		l.font_size = 16
		l.position = holder.position + Vector3(0, -0.46, 0.4)
		tree.root.add_child(l)
		i += 1
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(rows, cols * 9.0 / 16.0) * 1.03
	tree.root.add_child(cam)
	cam.position = Vector3(0, 0, 6)
	cam.current = true
	await tree.call("shot", out + ".png")
