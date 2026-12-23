extends SceneTree
## Bilder der Mitarbeiter ohne die Stadt (Auftrag 64): jeder hinter einer einfachen, 1,07 m hohen Theke, mit echter Figur und echten Handgriffen.
##   xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1600x900 --script tools/shot_clerks.gd -- /tmp/reihe.png [Angaben]
##   --raeume=doener,cafe   welche Räume (Standard: alle)       --samen=1      andere Läden der Art      --je=1  Läden je Raum
##   --blick=vorn|seite|nah|kopf|hand|oben|hinten   Kamera          --akt=wipe     diesen Handgriff erzwingen
##   --t=4  Sekunden warten     --bilder=6 --takt=0.4  mehrere Zeitpunkte als Streifen (nur ein Raum)     --ohne=theke
##   --ort=laden   in den echten Räumen: ein Bild je Raum neben dem angegebenen Pfad (…_kneipe.png), --tag=1 mit Tageslicht

var top_y := 1.07


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# erst hier laden: die Figuren brauchen die Autoloads, die es beim Übersetzen dieses Skripts noch nicht gibt
	var figure: GDScript = load("res://scripts/pedestrian.gd")
	var work: GDScript = load("res://scripts/shops/clerk_work.gd")
	var out := "/tmp/clerks.png"
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			out = a
	var rooms: PackedStringArray = Rooms.ROOMS if _arg("raeume", "") == "" else _arg("raeume", "").split(",")
	var view := _arg("blick", "vorn")
	var each := int(_arg("je", "1"))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.30, 0.31, 0.33)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.84, 0.82)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(-28), 0)
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.40, 0.38)
	ground.material_override = gm
	root.add_child(ground)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	body.add_child(cs)
	root.add_child(body)
	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)
	if _arg("ort", "") == "laden":
		await _in_shops(rooms, out, view, cam, figure, work)
		quit()
		return
	var n := rooms.size() * each
	var per_row := mini(n, 11)
	var clerks: Array = []
	var works: Array = []
	for i in n:
		var interior := rooms[i / each]
		var row := i / per_row
		var place := Node3D.new()
		place.position = Vector3(((i % per_row) - (per_row - 1) * 0.5) * 1.15, 0.0, -row * 2.6)
		root.add_child(place)
		if _arg("ohne", "") != "theke":
			_counter(place)
		var info := {"w": 5.0, "d": 7.0, "counter": Vector3(0.55, 1.23, 0.75), "clerk": Vector3.ZERO}
		var id := "%s_%s_%d" % [interior, _arg("samen", "1"), i % each]
		var c = figure.new()
		place.add_child(c)
		c.setup(7000 + (hash(id) & 0xFFFF), ClerkLook.outfit(interior, id, Color(0.75, 0.2, 0.16)), "dealer")
		c.position = Vector3(0, 0.05, 0)
		c.stand_still(false)
		c.look_yaw = 0.0
		c.stand_yaw = 0.0
		c.stand_timer = 1.0e9
		c.model.rotation.y = -c.rotation.y
		c.begin_act("idle")
		c.act_time = 1.0e9
		var w = work.attach(c, interior, info)
		if _arg("akt", "") != "":
			w.force = _arg("akt", "")
		clerks.append(c)
		works.append(w)
	var mid := Vector3(0, 1.15, -(ceili(float(n) / per_row) - 1) * 1.3)
	match view:
		"seite":
			cam.fov = 34.0
			cam.look_at_from_position(Vector3(3.2, 1.5, 0.35), Vector3(0, 1.12, 0.25))
		"nah":
			cam.fov = 36.0
			cam.look_at_from_position(Vector3(0.45, 1.62, 1.75), Vector3(0, 1.22, 0.15))
		"kopf":
			cam.fov = 26.0
			cam.look_at_from_position(Vector3(0.2, 1.66, 1.75), Vector3(0, 1.52, 0.0))
		"hand":
			cam.fov = 17.0
			cam.look_at_from_position(Vector3(0.55, 1.85, 1.6), Vector3(0, 1.15, 0.33))
		"oben":
			cam.fov = 40.0
			cam.look_at_from_position(Vector3(-0.6, 2.3, 1.2), Vector3(0, 1.1, 0.3))
		"hinten":
			cam.fov = 40.0
			cam.look_at_from_position(Vector3(-0.7, 1.7, -2.4), Vector3(0, 1.0, 0.0))
		_:
			cam.fov = 40.0
			var back := maxf(per_row * 1.15 * 0.80, 3.0)
			cam.look_at_from_position(mid + Vector3(0, 1.0 if n > per_row else 0.45, back - mid.z), mid - Vector3(0, 0.12, 0))
	await _wait(float(_arg("t", "4")))
	var shots := int(_arg("bilder", "1"))
	var step := float(_arg("takt", "0.4"))
	var strip: Image = null
	for k in shots:
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if shots == 1:
			strip = img
			break
		img.convert(Image.FORMAT_RGB8)
		var part := img.get_region(Rect2i(img.get_width() / 2 - img.get_height() / 3, 0, img.get_height() * 2 / 3, img.get_height()))
		if strip == null:
			strip = Image.create(part.get_width() * mini(shots, 6), part.get_height() * ceili(shots / 6.0), false, Image.FORMAT_RGB8)
		strip.blit_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), Vector2i((k % 6) * part.get_width(), (k / 6) * part.get_height()))
		await _wait(step)
	strip.save_png(out)
	print("Bild ", out)
	quit()


## Jeder Raum einmal mit seinem Mitarbeiter, gesehen von einem Kunden vor der Theke.
func _in_shops(rooms: Array, out: String, view: String, cam: Camera3D, figure: GDScript, work: GDScript) -> void:
	var day := _arg("tag", "1") == "1"
	for n in root.find_children("*", "DirectionalLight3D", true, false):
		n.queue_free()
	for we in root.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = we.environment
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.62, 0.6, 0.58) if day else Color(0.3, 0.4, 0.66)
		env.ambient_light_energy = 0.85 if day else 0.34
	RoomKit.light_factor = ShopBalance.LIGHT_DAY if day else 1.0
	RoomKit.daylight = 1.0 if day else 0.0
	for interior: String in rooms:
		var id := "%s_%s_0" % [interior, _arg("samen", "1")]
		var room := Node3D.new()
		root.add_child(room)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(id)
		var accent := Color(0.75, 0.2, 0.16)
		var info: Dictionary = Rooms.build(interior, room, "Vorschau", rng, accent)
		var c = figure.new()
		room.add_child(c)
		c.setup(7000 + (hash(id) & 0xFFFF), ClerkLook.outfit(interior, id, accent), "dealer")
		c.position = (info["clerk"] as Vector3) + Vector3(0, 0.05, 0)
		c.stand_still(false)
		c.look_yaw = 0.0
		c.stand_yaw = 0.0
		c.stand_timer = 1.0e9
		c.model.rotation.y = -c.rotation.y
		c.begin_act("idle")
		c.act_time = 1.0e9
		var w = work.attach(c, interior, info)
		w.force = _arg("akt", "")
		var at: Vector3 = info["clerk"]
		cam.fov = 50.0
		cam.look_at_from_position(at + Vector3(0.55, 1.68, 2.15), at + Vector3(0.05, 1.18, 0.1))
		if view == "oben":
			cam.look_at_from_position(at + Vector3(-0.25, 2.5, -0.05), at + Vector3(0, 1.07, 0.5))
		await _wait(float(_arg("t", "4")))
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.replace(".png", "_%s.png" % interior))
		print("Bild ", interior, " ", w.act)
		room.queue_free()
		await process_frame


## Wartet Spielzeit ab (die Software-Grafik ist langsam: in Physikschritten gezählt, nicht in Bildern).
func _wait(sec: float) -> void:
	for i in int(sec * Engine.physics_ticks_per_second):
		await physics_frame


func _counter(place: Node3D) -> void:
	for b: Array in [[Vector3(1.05, 1.0, 0.7), Vector3(0, 0.5, 0.75), Color(0.33, 0.22, 0.15)], [Vector3(1.1, 0.07, 0.85), Vector3(0, 1.035, 0.75), Color(0.62, 0.58, 0.52)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[0]
		mi.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = b[2]
		mi.material_override = m
		mi.position = b[1]
		place.add_child(mi)
