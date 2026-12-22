extends SceneTree
## Vorschau der Ladenfronten ohne die Stadt (Auftrag 56): lädt data/shop_fronts_demo.bin (python3 tools/shop_fronts.py) und fotografiert
## eine Reihe oder einen einzelnen Laden bei Tag und Nacht.
##
##   godot --path godot --rendering-driver vulkan --resolution 1600x700 --script tools/shot_front.gd -- --reihe=0 --x=11 --bild=/abs/pfad.png
## Angaben: --laden=<Teil des Schlüssels oder Namens> statt --reihe, --tag=0|1, --zu=1 (Rollgitter unten), --abstand=<m>, --seite=<Grad>
## mehrere Bilder in einem Lauf: --serie="laden:tag:zu:abstand:seite:datei;…" (leere Felder = Vorgabe)

var _env: Environment
var _sun: DirectionalLight3D
var _cam: Camera3D
var _fronts: ShopFronts
var _gates: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _run() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.glow_enabled = true
	_env.glow_bloom = 0.05
	var we := WorldEnvironment.new()
	we.environment = _env
	root.add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 60.0
	_sun.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	root.add_child(_sun)
	_fronts = ShopFronts.new()
	root.add_child(_fronts)
	if not _fronts.open("res://data/shop_fronts_demo.bin"):
		push_error("data/shop_fronts_demo.bin fehlt: python3 tools/shop_fronts.py")
		quit(1)
		return
	_fronts.load_all()
	_backdrop()
	_cam = Camera3D.new()
	_cam.fov = 52.0
	root.add_child(_cam)
	_cam.make_current()
	var serie := _arg("serie", "")
	if serie == "":
		await _shot(_arg("laden", ""), _arg("tag", "1") == "1", _arg("zu", "0") == "1", float(_arg("abstand", "0")), float(_arg("seite", "0")), _arg("bild", ""))
	else:
		for part in serie.split(";", false):
			var f := part.split(":")
			await _shot(f[0], f[1] != "0", f[2] == "1", float(f[3]), float(f[4]), f[5])
	quit(0)


## Boden und schlichte Hauswände hinter den Reihen.
func _backdrop() -> void:
	var rows := {}
	for it in _fronts.items:
		rows[floorf(float(it["z"]) / 26.0) * 26.0] = true
	for z in rows:
		_box(Vector3(22.0, 0.07, z + 6.0), Vector3(60.0, 0.14, 12.0), Color(0.3, 0.3, 0.31))
		_box(Vector3(22.0, 4.5, z - 0.5), Vector3(48.0, 9.0, 1.0), Color(0.62, 0.59, 0.53))


func _box(at: Vector3, size: Vector3, color: Color) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	m.material_override = mat
	m.position = at
	root.add_child(m)


func _shot(shop: String, day: bool, closed: bool, dist: float, side: float, out: String) -> void:
	_env.background_color = Color(0.55, 0.68, 0.82) if day else Color(0.02, 0.025, 0.05)
	_env.ambient_light_color = Color(0.74, 0.78, 0.86) if day else Color(0.3, 0.38, 0.6)
	_env.ambient_light_energy = 0.55 if day else 0.3
	_env.glow_hdr_threshold = 1.1 if day else 1.0
	_sun.light_energy = 0.95 if day else 0.06
	Mats.set_night(0.0 if day else 1.0)
	for g in _gates:
		(g as Node).queue_free()
	_gates.clear()
	var x := float(_arg("x", "11"))
	var z := float(_arg("reihe", "0")) * 26.0
	var reach := 15.0
	if shop.begins_with("#"):            # "#<Reihe>,<x>"
		z = float(shop.substr(1).split(",")[0]) * 26.0
		x = float(shop.split(",")[1])
	for it in _fronts.items:
		if shop != "" and not shop.begins_with("#") and (String(it["key"]).contains(shop) or String(it["name"]).contains(shop)):
			x = float(it["x"])
			z = float(it["z"])
			reach = maxf(8.0, float(it["w"]) * 1.15)
			break
	for it in _fronts.items:
		if absf(float(it["z"]) - z) < 13.0:
			var m := _fronts.part(String(it["key"]), "gate" if closed else "goods")
			if m != null:
				root.add_child(m)
				_gates.append(m)
	if dist > 0.0:
		reach = dist
	var a := deg_to_rad(side)
	_cam.position = Vector3(x + sin(a) * reach, 1.75, z + cos(a) * reach)
	_cam.look_at(Vector3(x, 2.35, z))
	for i in 4:
		await process_frame
	if out != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out)
		print("Bild gespeichert: %s" % out)
