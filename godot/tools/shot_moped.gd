extends "res://tools/shot_cars.gd"
## Bilder vom Motorroller ohne die Stadt, in Sekunden:
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 1280x720 --script tools/shot_moped.gd -- --out=<Ordner> [--glb=<Ordner>] [--fahrer=1] [--reihe=1] [--nacht=1] [--blick=vorn,seite,…]
## `--glb` lädt moped.glb direkt aus einem Ordner (ohne Import, zum Bauen), sonst steht dort das Fahrzeug aus dem Spiel; `--fahrer=1` setzt jemanden darauf.

const VIEWS := {"vorn": [Vector3(-1.9, 1.25, -2.6), 27.0], "seite": [Vector3(-3.6, 0.75, 0.0), 27.0], "rechts": [Vector3(3.6, 0.9, 0.3), 27.0], "hinten": [Vector3(1.9, 1.2, 2.5), 27.0],
	"oben": [Vector3(-0.9, 2.2, 0.9), 40.0], "front": [Vector3(0, 0.8, -3.4), 27.0], "heck": [Vector3(0, 0.8, 3.4), 27.0], "ego": [Vector3(0.0, 1.62, 0.32), 75.0], "nah": [Vector3(-1.1, 0.75, -0.9), 24.0], "stehend": [Vector3(-1.1, 1.65, -1.2), 60.0]}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	_scene(opts.has("nacht"))
	var out := String(opts.get("out", "/tmp"))
	if opts.has("reihe"):                      # so, wie sie am Straßenrand stehen: alle Lacke
		var fm = load("res://scripts/finds/finds_models.gd")
		fm.load_all()
		for i in fm.MOPED_PAINTS.size():
			var n: Node3D = fm.moped_node(fm.MOPED_PAINTS[i])
			n.position.x = i * 1.0 - 2.5
			n.rotation.y = 0.5
			root.add_child(n)
		await _shoot(Vector3(-2.6, 1.7, -5.2), Vector3(-0.1, 0.45, 0), 42.0, out + "/moped_reihe.png")
		await _shoot(Vector3(-3.0, 1.7, 5.0), Vector3(-0.1, 0.45, 0), 42.0, out + "/moped_reihe_hinten.png")
		quit()
		return
	if opts.has("glb"):
		var c := _car("moped", load("res://scripts/car_models.gd"), load("res://scripts/mats.gd"))
		for n in c.find_children("parked", "", true, false):
			n.visible = false
	else:
		var w: Node3D = load("res://scripts/two_wheeler.gd").new()
		root.add_child(w)
		w.setup("moped")
		if opts.has("fahrer"):
			w.set_rider(load("res://scripts/person_look.gd").roll(7))
			w.set_mounted(true)
		load("res://scripts/mats.gd").set_night(1.0 if opts.has("nacht") else 0.0)
		for i in 30:
			await process_frame
	for v: String in String(opts.get("blick", "vorn,seite,rechts,hinten,oben,front")).split(","):
		await _shoot(VIEWS[v][0], Vector3(0, 0.9, -0.6) if v == "ego" else Vector3(-0.1, 0.42, 0.1) if v == "nah" else Vector3(0, 0.62 if not opts.has("fahrer") else 0.85, 0.0), VIEWS[v][1], "%s/moped_%s.png" % [out, v])
	quit()
