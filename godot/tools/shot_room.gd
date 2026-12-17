extends SceneTree
## Raum-Vorschau: baut einen einzelnen Laden-Innenraum ohne die Stadt und speichert ein Bild. Dauert Sekunden statt Minuten.
## Das Umgebungslicht ist das der Nacht (dunkles Blau), Sonne und Mond gibt es nicht: So sieht man, was das eigene Licht leistet.
##
## Aufruf (braucht einen Bildschirm, im Container über xvfb und lavapipe):
##   godot --path godot --rendering-driver vulkan --resolution 960x540 --script tools/shot_room.gd -- --raum=kneipe --bild=/abs/pfad.png
## Weitere Angaben: --blick=tuer|theke|oben|fenster|links|rechts (Standort der Kamera), --tag=1 (Umgebungslicht und Schaufenster des Tages),
## --samen=<n> (Zufall der Laden-Kennung: ein anderer Laden der Art).

const RoomsScript = preload("res://scripts/shops/interiors/rooms.gd")


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _run() -> void:
	var interior := _arg("raum", "kneipe")
	var out := _arg("bild", "")
	var view := _arg("blick", "tuer")
	var day := _arg("tag", "0") == "1"
	var samen := int(_arg("samen", "7"))
	if not RoomsScript.has_room(interior):
		push_error("Unbekannter Raum: %s (es gibt %s)" % [interior, ", ".join(RoomsScript.ROOMS)])
		quit(1)
		return

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.03)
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

	var room := Node3D.new()
	root.add_child(room)
	var rng := RandomNumberGenerator.new()
	rng.seed = samen
	RoomKit.light_factor = ShopBalance.LIGHT_DAY if day else 1.0
	RoomKit.daylight = 1.0 if day else 0.0
	var info: Dictionary = RoomsScript.build(interior, room, "Vorschau", rng, Color(0.75, 0.2, 0.16))
	var w := float(info["w"])
	var d := float(info["d"])

	var cam := Camera3D.new()
	cam.fov = 78.0
	root.add_child(cam)
	match view:
		"theke":
			cam.position = (info["clerk"] as Vector3) + Vector3(0.0, 1.65, 0.0)
			cam.look_at(Vector3(0.0, 1.2, d / 2.0))
		"oben":
			cam.position = Vector3(w / 2.0 - 0.4, 3.0, d / 2.0 - 0.4)
			cam.look_at(Vector3(0.0, 0.6, 0.0))
		"fenster":
			cam.position = Vector3(-w / 4.0, 1.65, -d / 2.0 + 1.0)
			cam.look_at(Vector3(w / 5.0, 1.5, d / 2.0))
		"links":
			cam.position = Vector3(w / 2.0 - 0.5, 1.65, d / 2.0 - 1.4)
			cam.look_at(Vector3(-w / 2.0, 1.1, -0.5))
		"rechts":
			cam.position = Vector3(-w / 2.0 + 0.5, 1.65, d / 2.0 - 1.4)
			cam.look_at(Vector3(w / 2.0, 1.1, -0.5))
		_:
			cam.position = Vector3(0.0, 1.65, d / 2.0 - 1.4)
			cam.look_at(Vector3(0.0, 1.3, -d / 2.0))
	cam.make_current()

	for i in 8:
		await process_frame
	if out != "":
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png(out)
		print("Bild gespeichert: %s" % out)
	quit(0)
