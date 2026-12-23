extends "res://tools/film_climb.gd"
## Film von Leuten, die klettern (docs/klettern.md), von außen: dieselben Hindernisse wie `film_climb.gd`, die Figur rennt darauf zu.
##   … --script tools/film_climb_people.gd -- --nur=gelaender,kiste,bahnsteig,haube,dach,bank --out=/ordner [--blick=seite|vorn|hinten]
##     [--bogen=0.4,1.8,0.1] [--bilder-je-s=60] [--seed=104] [--art=flucht|polizei|schlaeger] [--ab=3.5]

var ped


func _names() -> PackedStringArray:
	return PackedStringArray(["gelaender", "kiste", "bahnsteig", "haube", "dach"]) if _opt("nur", "alle") == "alle" else _opt("nur", "").split(",")


func _initialize() -> void:
	await process_frame
	var out := _opt("out", "/tmp")
	root.size = Vector2i(640, 480)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d = Viewport.MSAA_4X
	DirAccess.make_dir_recursive_absolute(out)
	for name in _names():
		var dir := await _people(name, out)
		if _opt("bogen", "") == "":
			_encode("leute_" + name, ["neu"], [dir], out)
	quit()


## Raum mit Hindernis, Spieler weit dahinter und eine Figur davor; gibt sie zurück.
func _with_ped(name: String, ab: float, kind: String, seed_value := 104, far := 7.0) -> void:
	_setup("neu")
	pl.position = Vector3(0, 0.05, -far)
	_obstacle(name)
	climb = (load("res://scripts/climb/climb_system.gd") as GDScript).new()
	stage.add_child(climb)
	climb.setup(stage)
	climb._hint_seen = true
	ped = (load("res://scripts/pedestrian.gd") as GDScript).new()
	ped.setup(seed_value, {}, "officer" if kind == "polizei" else "civil")
	ped.position = Vector3(0, 0.02, ab)
	stage.add_child(ped)
	ped.curious = false
	ped.look_yaw = PI
	ped.rotation.y = 0.0


func _send(kind: String) -> void:
	match kind:
		"polizei":
			ped.walk_path(PackedVector3Array([pl.global_position]), 4.6)       # der Prüfraum hat kein Wegenetz
		"schlaeger":
			ped.confront(pl.global_position, true)
		_:
			ped.panic(ped.global_position + Vector3(0, 0, 3))
			ped.agent.target_position = pl.global_position
			ped.motion.panic_want = 0.0


func _people(name: String, out: String) -> String:
	var kind := _opt("art", "polizei")
	_with_ped(name, float(_opt("ab", "3.5")), kind, int(_opt("seed", "104")))
	var fps := float(_opt("bilder-je-s", "60"))
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.fov = 42.0
	var eye: Vector3 = {"seite": Vector3(5.2, 1.5, 0.4), "vorn": Vector3(1.6, 1.6, -5.4), "hinten": Vector3(1.8, 1.8, 5.6)}[_opt("blick", "seite")]
	cam.look_at_from_position(eye, Vector3(0, 0.95, -0.1))
	cam.make_current()
	for i in 20:
		await process_frame
	_send(kind)
	var sheet := _opt("bogen", "")
	var span := PackedFloat32Array([0.0, float(_opt("sek", "3")), 1.0 / fps])
	if sheet != "":
		var p := sheet.split(",")
		span = PackedFloat32Array([float(p[0]), float(p[1]), float(p[2])])
	var dir := out.path_join("leute_%s_neu_bilder" % name)
	DirAccess.make_dir_recursive_absolute(dir)
	var shots: Array[Image] = []
	var next := span[0]
	var n := 0
	for f in int(span[1] * fps) + 1:
		var wanted := f / fps + 0.0001 >= next
		RenderingServer.render_loop_enabled = wanted
		await process_frame
		if not wanted:
			continue
		next += span[2]
		var img := root.get_texture().get_image()
		if sheet != "":
			shots.append(img)
		else:
			img.save_jpg(dir.path_join("%05d.jpg" % n), 0.93)
			n += 1
	RenderingServer.render_loop_enabled = true
	print("%s: %s, Ende %s, grund '%s'" % [name, str(climb.npcs.stats), str(ped.global_position.snappedf(0.01)), (load("res://scripts/climb/climb_probe.gd") as GDScript).get("last_fail")])
	stage.queue_free()
	await process_frame
	await process_frame
	if sheet != "":
		_contact(shots, span, out.path_join("leute_%s.jpg" % name))
	return dir
