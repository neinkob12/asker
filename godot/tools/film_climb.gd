extends "res://tools/film_ego.gd"
## Film vom Klettern aus den Augen des Spielers (docs/klettern.md): Der echte Spieler läuft im Prüfraum auf ein Hindernis zu, das Skript drückt
## die Tasten. Optionen wie `film_ego.gd`:
##
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --fixed-fps 60 --resolution 640x480 \
##     --script tools/film_climb.gd -- --nur=kiste,gelaender --out=/ordner [--bogen=0.8,2.4,0.08] [--bilder-je-s=60] [--seite] [--zeitlupe=2]
##
## `--bilder-je-s` muss zu `--fixed-fps` passen (30, 45, 60). `--seite`: von der Seite, der Spieler ist dann eine rote Kapsel mit Augenpunkt.

const CLIMBS := {
	# Titel, Dauer, Abstand beim Start, Rennen, Zeit der Leertaste, Hindernis
	"gelaender": {"titel": "Geländer, aus dem Rennen", "sek": 2.4, "ab": 6.2, "tasten": ["move_forward", "sprint"], "sprung": 0.95},
	"gelaender_stand": {"titel": "Geländer, aus dem Stand", "sek": 2.2, "ab": 0.75, "tasten": [], "sprung": 0.5},
	"kiste": {"titel": "Kiste", "sek": 2.4, "ab": 3.0, "tasten": ["move_forward"], "sprung": 0.62},
	"bahnsteig": {"titel": "Bahnsteig", "sek": 2.4, "ab": 2.4, "tasten": ["move_forward"], "sprung": 0.55},
	"haube": {"titel": "Motorhaube", "sek": 2.4, "ab": 0.8, "tasten": [], "sprung": 0.5},
	"dach": {"titel": "Autodach von der Seite", "sek": 2.6, "ab": 0.8, "tasten": [], "sprung": 0.5},
	"mauer": {"titel": "Hohe Mauer", "sek": 3.2, "ab": 2.4, "tasten": ["move_forward"], "sprung": 0.55},
	"zaun": {"titel": "Zaun", "sek": 3.2, "ab": 0.9, "tasten": [], "sprung": 0.5},
	"transporter": {"titel": "Transporter", "sek": 3.2, "ab": 0.6, "tasten": [], "sprung": 0.5},
	"sprung": {"titel": "Aus dem Sprung an die Mauer", "sek": 3.2, "ab": 3.4, "tasten": ["move_forward", "sprint"], "sprung": 0.5},
}

var climb
var side_cam: Camera3D
var ghost: Node3D


func _initialize() -> void:
	await process_frame
	var out := _opt("out", "/tmp")
	var dims := _opt("groesse", "640x480").split("x")
	root.size = Vector2i(int(dims[0]), int(dims[1]))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d = Viewport.MSAA_4X
	DirAccess.make_dir_recursive_absolute(out)
	var names: PackedStringArray = PackedStringArray(CLIMBS.keys()) if _opt("nur", "alle") == "alle" else _opt("nur", "").split(",")
	for name in names:
		var dir := await _climb(name, out)
		if _opt("bogen", "") == "":
			_encode(name, ["neu"], [dir], out)
	quit()


func _car(model: String, at: Vector3, yaw: float) -> StaticBody3D:
	var mesh: ArrayMesh = (load("res://scripts/car_models.gd") as GDScript).call("merged", model)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var bb := mesh.get_aabb()
	box.size = Vector3(bb.size.x * 0.98, bb.size.y * 0.9, bb.size.z)
	cs.shape = box
	cs.position = bb.get_center() - Vector3(0, bb.size.y * 0.05, 0)
	body.add_child(cs)
	body.set_meta("parked_car", {"model": model})
	body.position = at
	body.rotation.y = yaw
	stage.add_child(body)
	return body


func _obstacle(name: String) -> void:
	var metal := Color(0.45, 0.47, 0.5)
	var brick := Color(0.55, 0.36, 0.28)
	match name:
		"gelaender", "gelaender_stand":
			for x in 5:
				_block(Vector3(0.05, 0.95, 0.05), Vector3(-3.0 + x * 1.5, 0.475, -0.03), metal, 1.0)
			_block(Vector3(6.4, 0.06, 0.06), Vector3(0, 0.98, -0.03), metal, 1.0)
			_block(Vector3(6.4, 0.04, 0.04), Vector3(0, 0.5, -0.03), metal, 1.0)
		"kiste":
			_block(Vector3(1.6, 0.95, 1.2), Vector3(0, 0.475, -0.6), Color(0.6, 0.45, 0.25), 1.0)
		"bahnsteig":
			_block(Vector3(12, 0.6, 5), Vector3(0, 0.3, -2.5), Color(0.6, 0.6, 0.58), 1.0)
		"haube":
			_car("limousine", Vector3(0, 0, -2.4), PI)
		"dach":
			_car("kombi", Vector3(-0.35, 0, -0.95), PI * 0.5)
		"transporter":
			_car("van", Vector3(0.6, 0, -1.15), PI * 0.5)
		"mauer", "sprung":
			_block(Vector3(6, 1.95, 0.5), Vector3(0, 0.975, -0.25), brick, 1.0)
		"zaun":
			for x in 9:
				_block(Vector3(0.05, 1.8, 0.04), Vector3(-2.4 + x * 0.6, 0.9, -0.03), metal, 1.0)
			_block(Vector3(5.2, 0.05, 0.05), Vector3(0, 1.8, -0.03), metal, 1.0)
			_block(Vector3(5.2, 0.05, 0.05), Vector3(0, 0.3, -0.03), metal, 1.0)


func _climb(name: String, out: String) -> String:
	var sc: Dictionary = CLIMBS[name]
	_setup("neu")
	pl.position = Vector3(0, 0.05, float(sc["ab"]))
	_obstacle(name)
	climb = (load("res://scripts/climb/climb_system.gd") as GDScript).new()
	stage.add_child(climb)
	climb.setup(stage)
	climb._hint_seen = true
	if "--seite" in OS.get_cmdline_user_args():
		_side_view()
	var dir := out.path_join("%s_neu_bilder" % name)
	DirAccess.make_dir_recursive_absolute(dir)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for i in 30:
		await process_frame
	var fps := float(_opt("bilder-je-s", "60"))
	var sheet := _opt("bogen", "")
	var span := PackedFloat32Array([0.0, float(sc["sek"]), 1.0 / fps])
	if sheet != "":
		var p := sheet.split(",")
		span = PackedFloat32Array([float(p[0]), float(p[1]), float(p[2])])
	for k: String in sc["tasten"]:
		Input.action_press(k)
	var shots: Array[Image] = []
	var next := span[0]
	var n := 0
	var pressed := false
	for f in int(minf(float(sc["sek"]), span[1] + 0.001) * fps) + 1:
		var t := f / fps
		if t >= float(sc["sprung"]) and not pressed:
			pressed = true
			Input.action_press("jump")
		elif pressed and t > float(sc["sprung"]) + (1.0 if name == "sprung" else 0.12):
			Input.action_release("jump")
		if t > float(sc["sek"]) - 0.7:
			for k: String in sc["tasten"]:
				Input.action_release(k)
		if ghost != null:
			ghost.global_position = pl.global_position
			(ghost.get_child(1) as Node3D).global_position = pl.camera.global_position
		var wanted := t + 0.0001 >= next
		RenderingServer.render_loop_enabled = wanted
		await process_frame
		if wanted:
			next += span[2]
			var img := root.get_texture().get_image()
			if sheet != "":
				shots.append(img)
			else:
				img.save_jpg(dir.path_join("%05d.jpg" % n), 0.93)
				n += 1
	RenderingServer.render_loop_enabled = true
	for a in ["move_forward", "sprint", "jump"]:
		Input.action_release(a)
	print("%s: %s, Ende bei %s, grund '%s'" % [name, str(climb.stats), str(pl.global_position.snappedf(0.01)), (load("res://scripts/climb/climb_probe.gd") as GDScript).get("last_fail")])
	stage.queue_free()
	ghost = null
	await process_frame
	await process_frame
	if sheet != "":
		_contact(shots, span, out.path_join("%s.jpg" % name))
	return dir


func _encode(name: String, styles: Array, dirs: Array, out: String) -> void:
	super(name, styles, dirs, out)


func _side_view() -> void:
	side_cam = Camera3D.new()
	stage.add_child(side_cam)
	side_cam.look_at_from_position(Vector3(4.6, 1.6, 0.4), Vector3(0, 1.2, 0.2))
	side_cam.make_current()
	ghost = Node3D.new()
	stage.add_child(ghost)
	for i in 2:
		var mi := MeshInstance3D.new()
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.8, 0.15, 0.1, 0.45) if i == 0 else Color.YELLOW
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if i == 0 else BaseMaterial3D.TRANSPARENCY_DISABLED
		if i == 0:
			var c := CapsuleMesh.new()
			c.radius = 0.34
			c.height = 1.76
			mi.mesh = c
			mi.position.y = 0.88
		else:
			var s := SphereMesh.new()
			s.radius = 0.08
			s.height = 0.16
			mi.mesh = s
		mi.material_override = m
		ghost.add_child(mi)
