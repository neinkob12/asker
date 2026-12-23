extends SceneTree
## Ladenräume in einem Lauf aus mehreren Blicken, dazu Messwerte (Auftrag 64, docs/laeden-innen.md). Ohne die Stadt, Sekunden je Raum.
##
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 1280x720 --script tools/shot_shops.gd -- --aus=<Ordner> --raeume=doener,imbiss --blicke=tuer,links,theke
##
## --blicke   tuer | theke | oben | fenster | links | rechts | kasse | strasse, oder frei: x:y:z>x:y:z (Kamera > Ziel, optional >Öffnungswinkel)
## --plan=<kennung>  baut den Raum so, wie er in diesem echten Laden steht (data/shop_rooms.json); --samen=<n>, --tag=1, --nur=messen
## --modelle=a,b,c   statt eines Raums: Modelle aus ShopModels nebeneinander vor neutralem Grund (Ansicht der Einzelteile)

const RoomsScript = preload("res://scripts/shops/interiors/rooms.gd")

var _cam: Camera3D
var _size := 1.0


func _initialize() -> void:
	_run.call_deferred()


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _vec(s: String) -> Vector3:
	var p := s.split(":")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


func _environment(day: bool) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.62, 0.7) if day else Color(0.02, 0.02, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.6, 0.58) if day else Color(0.3, 0.4, 0.66)
	env.ambient_light_energy = 0.85 if day else 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0 if day else 1.15
	env.glow_enabled = true
	env.glow_intensity = 0.55 if day else 0.85
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1 if day else 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)


func _run() -> void:
	var out := _arg("aus", "/tmp")
	var day := _arg("tag", "0") == "1"
	DirAccess.make_dir_recursive_absolute(out)
	_environment(day)
	_cam = Camera3D.new()
	_cam.fov = 72.0
	_cam.near = 0.03
	root.add_child(_cam)
	_cam.make_current()
	if _arg("modelle", "") != "":
		await _models(out, _arg("modelle", "").split(","))
		quit(0)
		return
	var rooms := _arg("raeume", "doener")
	for interior: String in (RoomsScript.ROOMS if rooms == "alle" else Array(rooms.split(","))):
		var room := Node3D.new()
		root.add_child(room)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(_arg("samen", "7"))
		RoomKit.light_factor = ShopBalance.LIGHT_DAY if day else 1.0
		RoomKit.daylight = 1.0 if day else 0.0
		var plan_id := _arg("plan", "")
		if plan_id != "":
			RoomKit.plan_thread = OS.get_thread_caller_id()
			RoomKit.plan = RoomKit.mirrored(RoomPlan.of(plan_id)).duplicate()
			for k in ["x", "y", "z", "yaw"]:
				RoomKit.plan[k] = 0.0
		var t0 := Time.get_ticks_usec()
		var info: Dictionary = RoomsScript.build(interior, room, _arg("name", "Vorschau"), rng, Color(_arg("farbe", "#bf3329")))
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		RoomKit.plan = {}
		if room.has_method("_process"):
			pass
		_measure(interior, room, ms)
		if _arg("nur", "") != "messen":
			var i := 0
			for v in _arg("blicke", "tuer").split(","):
				_aim(v, info)
				for k in 6:
					await process_frame
				await RenderingServer.frame_post_draw
				var file := "%s/%s_%s.png" % [out, interior, v if not v.contains(">") else "frei%d" % i]
				root.get_texture().get_image().save_png(file)
				print("Bild %s  (Draw Calls %d, Dreiecke %d)" % [file, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
						Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
				i += 1
		room.queue_free()
		await process_frame
	quit(0)


func _measure(interior: String, room: Node3D, ms: float) -> void:
	var meshes := 0
	var draws := 0
	var tris := 0
	for g: GeometryInstance3D in room.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		var n := 1
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
		elif g is MultiMeshInstance3D:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
			n = (g as MultiMeshInstance3D).multimesh.instance_count
		else:
			draws += 1
			continue
		if g.visibility_range_begin > 0.0:
			continue                             # die ferne Stufe steht nie zugleich mit der nahen da
		meshes += 1
		draws += mesh.get_surface_count()
		for s in mesh.get_surface_count():
			tris += int(mesh.get_faces().size() / 3.0) * n if s == 0 else 0
	print("Raum %-15s Netze %3d  Draw Calls %3d  Dreiecke %7d  Lampen %d  Bauzeit %.1f ms" % [interior, meshes, draws, tris,
			room.find_children("*", "Light3D", true, false).size(), ms])


func _aim(view: String, info: Dictionary) -> void:
	var w := float(info["w"])
	var d := float(info["d"])
	_cam.fov = 72.0
	if view.contains(">"):
		var p := view.split(">")
		_cam.position = _vec(p[0])
		_cam.look_at(_vec(p[1]))
		if p.size() > 2:
			_cam.fov = float(p[2])
		return
	var reg: Vector3 = info["counter"]
	match view:
		"theke":
			_cam.position = (info["clerk"] as Vector3) + Vector3(0.0, 1.65, 0.0)
			_cam.look_at(Vector3(0.0, 1.2, d / 2.0))
		"kasse":
			_cam.position = Vector3(reg.x, 1.62, reg.z + 1.5)
			_cam.look_at(Vector3(reg.x, 1.05, reg.z - 0.3))
		"oben":
			_cam.position = Vector3(w / 2.0 - 0.4, 2.7, d / 2.0 - 0.4)
			_cam.look_at(Vector3(0.0, 0.6, 0.0))
		"fenster":
			_cam.position = Vector3(-w / 4.0, 1.65, -d / 2.0 + 1.0)
			_cam.look_at(Vector3(w / 5.0, 1.5, d / 2.0))
		"links":
			_cam.position = Vector3(w / 2.0 - 0.5, 1.65, d / 2.0 - 0.8)
			_cam.look_at(Vector3(-w / 2.0, 1.1, -0.5))
		"rechts":
			_cam.position = Vector3(-w / 2.0 + 0.5, 1.65, d / 2.0 - 0.8)
			_cam.look_at(Vector3(w / 2.0, 1.1, -0.5))
		_:
			_cam.position = Vector3(0.0, 1.65, d / 2.0 - 0.5)
			_cam.look_at(Vector3(0.0, 1.25, -d / 2.0))


## Einzelne Modelle in einer Reihe, je Modell ein Bild (Größe passt sich an).
func _models(out: String, list: PackedStringArray) -> void:
	var lib: GDScript = load("res://scripts/shops/interiors/shop_models.gd")
	var stage := Node3D.new()
	root.add_child(stage)
	var ground := RoomKit.box(stage, Vector3(30, 0.1, 30), Vector3(0, -0.05, 0), RoomKit.mat(Color(0.42, 0.42, 0.44)))
	ground.layers = 1 << 19
	for l: Array in [[Vector3(-1.6, 2.4, 2.0), Color(1.0, 0.93, 0.82), 2.2], [Vector3(2.0, 1.8, 1.4), Color(0.8, 0.88, 1.0), 1.0], [Vector3(0.0, 2.6, -2.0), Color(1, 1, 1), 1.0]]:
		var o := OmniLight3D.new()
		o.position = l[0]
		o.light_color = l[1]
		o.light_energy = l[2]
		o.omni_range = 9.0
		stage.add_child(o)
	for key in list:
		var hold := Node3D.new()
		stage.add_child(hold)
		var m: RefCounted = lib.call("new")
		var box: AABB = lib.call("size_of", key)
		m.call("put", key, Vector3(-box.get_center().x, -box.position.y, -box.get_center().z))
		m.call("commit", hold)
		var r := maxf(box.size.length() * 0.5, 0.03)
		var mid := Vector3(0, box.size.y * 0.5, 0)
		_cam.fov = 38.0
		var dir := Vector3(float(_arg("x", "0.55")), float(_arg("y", "0.45")), 1.0).normalized()
		_cam.position = mid + dir * r * 3.2
		_cam.look_at(mid)
		for k in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/m_%s.png" % [out, key])
		print("Modell %-22s %s  Dreiecke %d" % [key, str(box.size), lib.call("triangles_of", key)])
		hold.queue_free()
		await process_frame
