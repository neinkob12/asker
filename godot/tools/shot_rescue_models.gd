extends SceneTree
## Bilder von Rettungswagen, Löschfahrzeug und Geräten ohne die Stadt (Auftrag 66):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 1280x720 --script tools/shot_rescue_models.gd -- --out=<Ordner> [--nur=rtw,offen,lf,geraete,trage] [--geraet=Defi,Kegel] [--nacht=1]
## Liest die glb-Dateien direkt (ohne Import), damit man nach dem Bauen sofort nachsehen kann.
##   rtw = Rettungswagen von allen Seiten, offen = Türen auf und Trage halb drin, lf = Löschfahrzeug mit halb und ganz offenen Rollläden,
##   geraete = jedes Gerät einzeln, trage = Trage hoch, flach, mit Decke und Gurten.

const RED := Color(0.72, 0.1, 0.08)
const CREAM := Color(0.95, 0.95, 0.92)
const VEHICLES := "assets/vehicles/"
var opts := {}
var cam: Camera3D
var out := "/tmp"
var points: Dictionary = {}
var models_c
var mats_c
var kit: Dictionary = {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	out = String(opts.get("out", "/tmp"))
	DirAccess.make_dir_recursive_absolute(out)
	models_c = load("res://scripts/car_models.gd")
	mats_c = load("res://scripts/mats.gd")
	points = JSON.parse_string(FileAccess.get_file_as_string("res://data/rescue_points.json"))
	_scene(opts.has("nacht"))
	var what: Array = Array(String(opts.get("nur", "rtw,offen,lf,geraete,trage")).split(","))
	var g := _load("assets/rescue/geraete.glb")
	for c in g.find_children("*", "MeshInstance3D", true, false):
		kit[String(c.name)] = c
	if what.has("rtw"):
		await _ambulance()
	if what.has("offen"):
		await _open()
	if what.has("lf"):
		await _truck()
	if what.has("trage"):
		await _stretchers()
	if what.has("geraete"):
		await _tools()
	g.free()
	quit()


func _load(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path("res://" + path), st)
	return doc.generate_scene(st)


func _paint(rootnode: Node, color: Color) -> void:
	for mi in rootnode.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s)
			if m.resource_name in ["paint", "door", "hatch"]:
				mi.set_surface_override_material(s, mats_c.paint(color))
			elif not m.resource_name.begins_with("hatch_"):      # die Rollläden des Löschfahrzeugs bleiben, wie sie sind (kein Lack)
				mi.set_surface_override_material(s, models_c._fix_material(m, []))


func _vehicle(n: String, color: Color, hidden := []) -> Node3D:
	var v := _load(VEHICLES + n + ".glb")
	root.add_child(v)
	_paint(v, color)
	for mi in v.find_children("*", "MeshInstance3D", true, false):
		mi.visible = (String(mi.name) == "Far") == opts.has("fern")
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s).resource_name in hidden:
				mi.set_surface_override_material(s, _invisible())
	return v


func _invisible() -> Material:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = "shader_type spatial;\nvoid fragment() { discard; }"
	return m


func _ambulance() -> void:
	var v := _vehicle("rettungswagen", CREAM)
	await _shoot(Vector3(-4.9, 1.9, -6.2), Vector3(0.1, 1.15, -0.2), 32.0, "rtw_vorn")
	await _shoot(Vector3(9.0, 1.5, 0.0), Vector3(0, 1.3, 0), 38.0, "rtw_rechts")
	await _shoot(Vector3(-9.0, 1.5, 0.0), Vector3(0, 1.3, 0), 38.0, "rtw_links")
	await _shoot(Vector3(-4.6, 2.1, 6.2), Vector3(0.1, 1.2, 0.4), 32.0, "rtw_hinten")
	await _shoot(Vector3(0.0, 1.6, 6.4), Vector3(0, 1.35, 2.9), 48.0, "rtw_heck")
	await _shoot(Vector3(2.2, 1.6, 4.6), Vector3(0.5, 1.3, 2.6), 50.0, "rtw_nah")
	await _shoot(Vector3(-3.0, 5.6, -5.0), Vector3(0, 1.6, 0), 38.0, "rtw_oben")
	v.free()


func _open() -> void:
	var v := _vehicle("rettungswagen", CREAM, ["hatch"])
	var inn := _load(VEHICLES + "rettungswagen_innen.glb")
	root.add_child(inn)
	_paint(inn, CREAM)
	var l: Node3D = inn.find_child("TuerL", true, false)
	var r: Node3D = inn.find_child("TuerR", true, false)
	await _shoot(Vector3(0.0, 1.6, 6.4), Vector3(0, 1.35, 2.9), 48.0, "rtw_blaetter_zu")
	l.rotation.y = deg_to_rad(-105)
	r.rotation.y = deg_to_rad(105)
	var lamp := OmniLight3D.new()                      # Innenlicht wie im Spiel
	lamp.position = Vector3(0, 2.3, 1.5)
	lamp.omni_range = 3.2
	lamp.light_energy = 0.7
	root.add_child(lamp)
	await _shoot(Vector3(0.35, 1.65, 5.2), Vector3(0, 1.4, 1.5), 58.0, "rtw_innen")
	await _shoot(Vector3(0.25, 1.75, 2.7), Vector3(-0.75, 1.35, 1.0), 72.0, "rtw_schrank")
	await _shoot(Vector3(-0.25, 1.75, 2.7), Vector3(0.75, 1.15, 0.9), 72.0, "rtw_bank")
	var bed := _stretcher(0.0, 0.66, true)
	bed.position.z = 2.75
	_shoot_note("Trage halb eingeschoben")
	await _shoot(Vector3(-3.0, 1.9, 6.2), Vector3(0.0, 1.1, 2.9), 44.0, "rtw_trage")
	await _shoot(Vector3(1.9, 1.7, 5.4), Vector3(0.0, 1.1, 2.6), 50.0, "rtw_trage_rechts")
	bed.position.z = float(points["rettungswagen"]["trage_z"])
	await _shoot(Vector3(0.35, 1.75, 4.6), Vector3(0, 1.1, 1.5), 55.0, "rtw_trage_drin")
	l.rotation.y = -PI
	r.rotation.y = PI
	await _shoot(Vector3(-3.6, 2.0, 6.0), Vector3(0.0, 1.35, 2.6), 42.0, "rtw_tueren_180")
	bed.free()
	lamp.free()
	inn.free()
	v.free()


func _shoot_note(t: String) -> void:
	print(t)


func _truck() -> void:
	for state in [[0.0, "zu"], [0.5, "halb"], [1.0, "offen"]]:
		var v := _vehicle("firetruck", RED, [] if state[0] == 0.0 else ["hatch_rear", "hatch_side"])
		var inn := _load(VEHICLES + "firetruck_innen.glb")
		root.add_child(inn)
		inn.visible = state[0] > 0.0
		for side in [["RolloHeck", "heck"], ["RolloSeite", "seite"]]:
			var d: Dictionary = points["firetruck"][side[1]]
			var mi: MeshInstance3D = inn.find_child(side[0], true, false)
			mi.position.y += float(d["hub"]) * float(state[0])
			for s in mi.mesh.get_surface_count():
				mi.set_surface_override_material(s, _cut(float(d["oberkante"])))
		await _shoot(Vector3(4.6, 2.0, 7.4), Vector3(0.3, 1.45, 1.9), 34.0, "lf_%s" % state[1])
		await _shoot(Vector3(0.0, 1.7, 7.0), Vector3(0, 1.6, 3.7), 40.0, "lf_heck_%s" % state[1])
		await _shoot(Vector3(3.9, 1.7, 0.5), Vector3(1.2, 1.55, 0.35), 45.0, "lf_seite_%s" % state[1])
		if state[0] == 0.0:
			await _shoot(Vector3(-6.0, 2.2, -7.0), Vector3(0, 1.4, 0), 36.0, "lf_links")
		if state[0] == 1.0:
			await _shoot(Vector3(0.5, 1.75, 5.4), Vector3(-0.05, 1.7, 3.5), 45.0, "lf_heck_nah")
		inn.free()
		v.free()


## Farbe aus den Ecken, über der Oberkante abgeschnitten (Muster für das Spiel).
func _cut(top: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = "shader_type spatial;\nuniform float top;\nvarying float h;\nvoid vertex() { h = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }\nvoid fragment() { if (h > top) { discard; } ALBEDO = COLOR.rgb * vec3(0.74, 0.76, 0.78); METALLIC = 0.6; ROUGHNESS = 0.45; }"
	m.set_shader_parameter("top", top)
	return m


func _part(n: String, parent: Node3D, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var c := (kit[n] as MeshInstance3D).duplicate() as MeshInstance3D
	parent.add_child(c)
	c.position = pos
	c.rotation = rot
	return c


## Ganze Trage; `deg` Winkel der Schere, `ground` Höhe des Bodens unter den Rädern.
func _stretcher(deg: float, ground: float, dressed: bool) -> Node3D:
	var h := Node3D.new()
	root.add_child(h)
	var a := deg_to_rad(deg)
	var pivot := ground + 0.65 * sin(a) + float(points["geraete"]["Trage_Rad"]["radius"])
	var frame := pivot + 0.65 * sin(a) - float(points["geraete"]["Trage_Bett"]["laufschiene_y"])
	_part("Trage_Bett", h, Vector3(0, frame, 0))
	var la := _part("Trage_BeinA", h, Vector3(0, pivot, 0), Vector3(-a, 0, 0))
	var lb := _part("Trage_BeinB", h, Vector3(0, pivot, 0), Vector3(a, 0, 0))
	for e in [[la, "Trage_BeinA"], [lb, "Trage_BeinB"]]:
		for w: Array in points["geraete"][e[1]]["rad"]:
			_part("Trage_Rad", h, (e[0] as Node3D).transform * Vector3(w[0], w[1], w[2]))
	if dressed:
		_part("Trage_Decke", h, Vector3(0, frame, 0))
		_part("Trage_Gurte", h, Vector3(0, frame, 0))
		_part("Infusion", h, Vector3(0.6, frame + 0.9, -0.5))
		h.get_child(h.get_child_count() - 1).free()
	return h


func _stretchers() -> void:
	var a := _stretcher(33.0, 0.0, false)
	await _shoot(Vector3(-1.9, 1.5, -1.9), Vector3(0, 0.55, 0), 48.0, "trage_hoch")
	await _shoot(Vector3(-2.8, 0.8, 0.0), Vector3(0, 0.5, 0), 48.0, "trage_seite")
	await _shoot(Vector3(-0.9, 0.5, -1.4), Vector3(-0.1, 0.25, -0.4), 50.0, "trage_raeder")
	a.free()
	var b := _stretcher(33.0, 0.0, true)
	await _shoot(Vector3(1.7, 1.6, 1.9), Vector3(0, 0.75, 0), 48.0, "trage_decke")
	await _shoot(Vector3(-1.5, 1.6, -1.8), Vector3(0, 0.8, 0), 46.0, "trage_decke_kopf")
	b.free()
	var c := _stretcher(4.0, 0.0, false)
	await _shoot(Vector3(-1.9, 1.1, -1.8), Vector3(0, 0.12, 0), 48.0, "trage_flach")
	c.free()


func _tools() -> void:
	var names: Array = Array(String(opts.get("geraet", ",".join(PackedStringArray(kit.keys())))).split(","))
	for n: String in names:
		if n.begins_with("Trage_") and not opts.has("geraet"):
			continue
		var h := Node3D.new()
		root.add_child(h)
		var mi := _part(n, h)
		var box := mi.get_aabb()
		h.position.y = -box.position.y + 0.002
		var mid := h.position + box.get_center()
		var size := box.size.length()
		await _shoot(mid + Vector3(-0.75, 0.62, 0.95).normalized() * size * 1.75, mid, 36.0, "g_" + n)
		if opts.has("geraet") or n in ["Rucksack", "Strahlrohr", "Defi", "Loescher"]:
			await _shoot(mid + Vector3(0.95, 0.35, -0.75).normalized() * size * 1.75, mid, 36.0, "g_" + n + "_b")
		h.free()


func _scene(night: bool) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.03, 0.04, 0.09) if night else Color(0.28, 0.42, 0.62)
	psm.sky_horizon_color = Color(0.10, 0.10, 0.16) if night else Color(0.72, 0.74, 0.76)
	psm.ground_bottom_color = Color(0.1, 0.1, 0.1)
	psm.ground_horizon_color = psm.sky_horizon_color
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.glow_enabled = night
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_normal_bias = 1.2
	sun.shadow_bias = 0.04
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(float(opts.get("sonne", "-20"))), 0)
	sun.light_energy = 0.12 if night else 1.3
	sun.light_color = Color(1.0, 0.94, 0.85)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 25.0
	root.add_child(sun)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 120)
	fm.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.21, 0.21, 0.22)
	fmat.roughness = 0.9
	fm.material_override = fmat
	root.add_child(fm)
	cam = Camera3D.new()
	cam.near = 0.02
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X


func _shoot(from: Vector3, to: Vector3, fov: float, name: String) -> void:
	cam.global_position = from
	cam.look_at(to)
	cam.fov = fov
	for i in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("Bild: ", name)
