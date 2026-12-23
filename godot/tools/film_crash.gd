extends "res://tools/film_koerper.gd"
## Sturz mit dem Zweirad und Leute umfahren als Bildbogen, ohne die Stadt (Auftrag 66). Aufruf wie `film_hits.gd`, Skript tools/film_crash.gd:
##   --art=moped,bike  --ziel=wand|auto|mast|stufe|person|liegend  --tempo=40  --sicht=seite|spiel  --jedes=5 --bilder=16 --weg=7 --winkel=0 --versatz=0
## Legt je Fall `crash_<art>_<ziel>_<sicht>.png` ab.

const HitLab = preload("res://tools/hit_lab.gd")


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	lab = HitLab.new()
	await lab.full(self, true)
	_scene()
	for kind in o("art", "moped").split(","):
		for goal in o("ziel", "wand").split(","):
			for s in o("sicht", "seite").split(","):
				await _crash(kind, goal, s)
				await lab.clear()
	quit()


func _solid(size: Vector3, at: Vector3) -> Node3D:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	(c.shape as BoxShape3D).size = size
	b.add_child(c)
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	(m.mesh as BoxMesh).size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.42, 0.36)
	m.material_override = mat
	b.add_child(m)
	b.position = at
	root.add_child(b)
	return b


func _crash(kind: String, goal: String, sight: String) -> void:
	var v0 := float(o("tempo", "40")) / 3.6
	var extra: Node3D = null
	var ped = null
	match goal:
		"wand": extra = _solid(Vector3(12, 3, 0.4), Vector3(0, 1.5, -0.2))
		"mast": extra = _solid(Vector3(0.16, 5, 0.16), Vector3(0, 2.5, -0.08))
		"stufe": extra = _solid(Vector3(12, 0.45, 40), Vector3(0, 0.225, -20.0))
		"auto":
			var car = lab.traffic_vehicle("car", "klein", Vector3(0, 0, -0.95), 0.0)
			car.dir = Vector2(1, 0)
			car.state = "dwell"
			car.snap_pose()
			car.node.apply_pose(1.0)
		"person", "liegend":
			ped = lab.ped(Vector3(float(o("versatz", "0")), 0, 0), PI * 0.5, int(o("seed", "9311")))
	if goal == "liegend":
		for i in 5:
			await physics_frame
		ped.take_hit(Vector3(1, 0.2, 0), 60.0, Vector3(-1, 1, 0))
	var w = lab.seat_player(kind, Vector3(0, 0, 2.0 + v0 * 0.6), 0.0)
	for i in (150 if goal == "liegend" else 20):
		await physics_frame
	w.speed = v0
	Input.action_press("move_forward")
	if sight == "seite":
		cam.make_current()
	var hit := -1
	var i := 0
	while shots.size() < int(o("bilder", "16")) and i < 900:
		await physics_frame
		i += 1
		if hit < 0 and (lab.impact.you.active() or w.global_position.z < 1.2):
			hit = i
		if (hit < 0 and w.global_position.z < v0 * 0.2 + 1.2 and shots.size() < 2 and i % 3 == 0) or (hit >= 0 and (i - hit) % int(o("jedes", "5")) == 0):
			if sight == "seite":
				var at: Vector3 = lab.impact.you.hips() if lab.impact.you.active() else w.global_position
				_view(Vector3(at.x, 0, at.z), float(o("weg", "6")), 1.6, deg_to_rad(float(o("winkel", "0"))))
			await _snap()
	Input.action_release("move_forward")
	if extra != null:
		extra.queue_free()
	await _sheet("crash_%s_%s_%s" % [kind, goal, sight])
