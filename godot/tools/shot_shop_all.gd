extends SceneTree
## Jeden Laden ansehen (Auftrag 67, docs/laeden-innen.md): baut die Räume aus data/shop_rooms.json nacheinander ohne die Stadt und macht je Laden Bilder.
##
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 640x400x24" godot --path godot --rendering-driver vulkan \
##     --resolution 640x400 --script tools/shot_shop_all.gd -- --aus=<Ordner> [--teil=1/4] [--nur=kiosk,…] [--blicke=tuer,kasse,oben]
##
## `--nur` trifft Kennung oder Raumart. Blicke: tuer (wer hereinkommt), kasse (wer an der Theke steht), hinten (vom Mitarbeiter zur Tür), oben (Decke weg, von
## oben), front (von der Straße durchs Fenster). Danach macht tools/shot_sheets.py Bögen daraus.

const RoomsScript = preload("res://scripts/shops/interiors/rooms.gd")

var _cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _run() -> void:
	var out := _arg("aus", "/tmp")
	DirAccess.make_dir_recursive_absolute(out)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.62, 0.7)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.6, 0.58)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	_cam = Camera3D.new()
	_cam.near = 0.03
	root.add_child(_cam)
	_cam.make_current()
	RoomKit.light_factor = ShopBalance.LIGHT_DAY
	RoomKit.daylight = 1.0
	var part := _arg("teil", "1/1").split("/")
	var only := _arg("nur", "").split(",", false)
	var views := _arg("blicke", "tuer,kasse").split(",")
	var i := -1
	for s: Dictionary in ShopKinds.shops():
		var id := String(s["id"])
		if RoomPlan.of(id).is_empty():
			continue
		var kd := ShopKinds.def_of(s)
		var kind := ShopKinds.interior(s, kd)
		if not only.is_empty() and not Array(only).any(func(o: String) -> bool: return id == o or kind == o or id.contains(o)):
			continue
		i += 1
		if i % int(part[1]) != int(part[0]) - 1:
			continue
		await _shop(out, id, kind, s, kd, views)
	quit(0)


func _shop(out: String, id: String, kind: String, s: Dictionary, kd: Dictionary, views: PackedStringArray) -> void:
	var room := Node3D.new()
	root.add_child(room)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id) + int(RoomPlan.of(id).get("salt", 0))
	RoomKit.plan_thread = OS.get_thread_caller_id()
	var plan := RoomPlan.of(id).duplicate()
	for k in ["x", "y", "z", "yaw"]:
		plan[k] = 0.0
	RoomKit.plan = plan
	RoomKit.solids = []
	var info: Dictionary = RoomsScript.build(kind, room, String(s["name"]), rng, Color(String(kd["sign"]["bg"])))
	print(id, " ", kind, " ", info.get("problems", []), " ", info.get("missing", []))
	RoomKit.plan = {}
	RoomKit.plan_thread = -1
	var w := float(info["w"])
	var d := float(info["d"])
	var reg: Vector3 = info["counter"]
	var turn := Basis(Vector3.UP, float(info.get("counter_yaw", 0.0)))
	for v in views:
		_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		_cam.fov = 78.0
		var hidden: Array = []
		match v:
			"tuer":
				_cam.position = Vector3(float(plan["door_x"]), 1.65, d * 0.5 - 0.1)
				_cam.look_at(_middle(plan))
			"kasse":
				_cam.position = reg + turn * Vector3(0.35, 0.65, 1.25)
				_cam.look_at(reg + turn * Vector3(-0.1, 0.05, -0.3))
			"hinten":
				_cam.position = (info["clerk"] as Vector3) + Vector3(0, 1.62, 0)
				_cam.look_at(Vector3(float(plan["door_x"]), 1.1, d * 0.5))
			"front":
				_cam.position = Vector3(float(plan["door_x"]) * 0.3, 1.65, d * 0.5 + 3.2)
				_cam.look_at(Vector3(0, 1.2, 0))
			"oben":
				_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
				_cam.size = maxf(d, w * 0.625) + 0.5
				_cam.position = Vector3(0, 12.0, 0)
				_cam.rotation = Vector3(-PI / 2.0, 0, 0)
				for g: GeometryInstance3D in room.find_children("*", "GeometryInstance3D", true, false):
					var box := g.global_transform * g.get_aabb()
					if box.position.y > float(info.get("h", plan["h"])) - 0.12 or g.name == "Schatten" and false:
						hidden.append(g)
						g.visible = false
		for k in 2:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s~%s~%s.jpg" % [out, kind, id, v], 0.82)
		for g: GeometryInstance3D in hidden:
			g.visible = true
	print("Bild ", id)
	room.queue_free()
	await process_frame


## Wohin man von der Tür aus schaut: ein Stück in den Raum, zur Mitte der sichtbaren Fläche.
func _middle(plan: Dictionary) -> Vector3:
	var sum := Vector2.ZERO
	var a := Vector2(float(plan["door_x"]), float(plan["d"]) * 0.5 - 0.2)
	for k in 40:
		var p := a + Vector2(sin((k / 39.0 - 0.5) * PI), -cos((k / 39.0 - 0.5) * PI)) * 9.0
		var hit := p
		for i in (plan["poly2"] as PackedVector2Array).size():
			var pts: PackedVector2Array = plan["poly2"]
			var q: Variant = Geometry2D.segment_intersects_segment(a, p, pts[i], pts[(i + 1) % pts.size()])
			if q != null and a.distance_to(q) < a.distance_to(hit) and a.distance_to(q) > 0.05:
				hit = q
		sum += (hit - a) * a.distance_to(hit)
	var dir := sum.normalized()
	return Vector3(a.x + dir.x * 3.0, 1.15, a.y + dir.y * 3.0)
