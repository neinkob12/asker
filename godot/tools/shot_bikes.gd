extends "res://tools/shot_cars.gd"
## Die Ausführungen des Fahrrads ohne die Stadt, in Sekunden: oben die abgestellten Räder vom Straßenrand, davor die fahrbaren.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 1280x720 --script tools/shot_bikes.gd -- --out=<Ordner> [--fahrer=1]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	_scene(false)
	var out := String(opts.get("out", "/tmp"))
	var fm = load("res://scripts/finds/finds_models.gd")
	fm.load_all()
	var two: Dictionary = load("res://scripts/finds/finds_chunks.gd").TWO
	var i := 0
	for key: String in ["bike_rent", "bike_black", "bike_green", "bike_blue", "bike_ochre"]:
		var x := i * 1.15 - 2.3
		var old := MeshInstance3D.new()
		old.mesh = fm.mesh_of(key)
		old.material_override = fm.solid()
		old.position = Vector3(x, 0, 2.2)
		old.rotation.y = PI * 0.5
		root.add_child(old)
		var w: Node3D = load("res://scripts/two_wheeler.gd").new()
		root.add_child(w)
		w.setup("bike", two[key][1], two[key][2])
		w.position = Vector3(x, 0, 0)
		if opts.has("fahrer"):
			w.set_rider(load("res://scripts/person_look.gd").roll(7 + i))
			w.set_mounted(true)
		i += 1
	for k in 30:
		await process_frame
	await _shoot(Vector3(-3.4, 2.1, -4.2), Vector3(0, 0.55, 0.6), 48.0, out + "/raeder.png")
	await _shoot(Vector3(-3.5, 1.35, -1.6), Vector3(-2.1, 0.6, -0.1), 45.0, out + "/raeder_miet.png")
	await _shoot(Vector3(-1.5, 1.6, -1.9), Vector3(-0.6, 0.7, -0.2), 45.0, out + "/raeder_korb.png")
	quit()
