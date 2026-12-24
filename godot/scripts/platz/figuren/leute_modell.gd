class_name LeuteModell
extends RefCounted
## Vorzeige-Platz, Leute: zieht einer Figur (`PersonModel.instance`) das realistische Aussehen an und wieder aus. Dieselben drei Knoten
## „Body“, „BodyL1“, „BodyL2“ bekommen andere Netze und Materialien; Skelett, Bewegungen, Treffer und Wunden merken davon nichts.
## Was vorher dran war, liegt als Marke am Knoten und kommt beim Ausziehen unverändert zurück.

const DIR := LeuteDaten.DIR
const SHADER := {
	"skin": preload("res://shaders/platz/leute_haut.gdshader"),
	"eye": preload("res://shaders/platz/leute_auge.gdshader"),
	"hair": preload("res://shaders/platz/leute_haar.gdshader"),
	"brow": preload("res://shaders/platz/leute_braue.gdshader"),
	"cloth": preload("res://shaders/platz/leute_stoff.gdshader"),
}
const NODES := ["Body", "BodyL1", "BodyL2"]
const NEAR := 8.0            # bis hier die feine Stufe
const MID := 24.0            # bis hier die mittlere
const MARGIN := 1.0
const BONES := ["DEF-hips", "DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-neck", "DEF-head"]
const SIDED := ["DEF-shoulder", "DEF-upper_arm", "DEF-forearm", "DEF-hand", "DEF-thigh", "DEF-shin", "DEF-foot", "DEF-toe",
	"DEF-thumb.01", "DEF-thumb.02", "DEF-thumb.03", "DEF-f_index.01", "DEF-f_index.02", "DEF-f_index.03", "DEF-f_middle.01", "DEF-f_middle.02", "DEF-f_middle.03",
	"DEF-f_ring.01", "DEF-f_ring.02", "DEF-f_ring.03", "DEF-f_pinky.01", "DEF-f_pinky.02", "DEF-f_pinky.03"]

static var _skin: Skin
static var _tex := {}
static var _mesh := {}


## Für Bilder ohne Grafikkarte (`shot_leute.gd`): Bilder entpackt und um `step` Stufen kleiner in den Zwischenspeicher legen.
static func raw(step: int) -> void:
	for f in ResourceLoader.list_directory(DIR):
		if not f.ends_with(".webp"):
			continue
		var img := (load(DIR + f) as Texture2D).get_image()
		img.decompress()
		if step > 1:
			img.resize(img.get_width() >> (step - 1), img.get_height() >> (step - 1))
		img.generate_mipmaps()
		_tex[f.get_basename()] = ImageTexture.create_from_image(img)


static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = load(DIR + name + ".webp")
	return _tex[name]


static func mesh(id: String, lv: int) -> ArrayMesh:
	var k := "%s_%d" % [id, lv]
	if not _mesh.has(k):
		_mesh[k] = load(DIR + k + ".res")
	return _mesh[k]


static func skin_of(sk: Skeleton3D) -> Skin:
	if _skin == null:
		var names := BONES.duplicate()
		for b: String in SIDED:
			names.append(b + ".L")
			names.append(b + ".R")
		_skin = Skin.new()
		_skin.set_bind_count(names.size())
		for i in names.size():
			_skin.set_bind_name(i, names[i])
			_skin.set_bind_pose(i, sk.get_bone_global_rest(sk.find_bone(names[i])).affine_inverse())
	return _skin


## Materialien einer Person: Fläche -> ShaderMaterial (je Figur eigene, wegen Nässe und Nacht).
static func materials(id: String, kinds: Array, colors := {}) -> Dictionary:
	var p: Dictionary = LeuteDaten.PEOPLE[id]
	var b: Dictionary = LeuteDaten.BODIES[p["body"]]
	var hair: Color = colors.get("hair", b["hair"])
	var out := {}
	for k: String in kinds:
		if out.has(k):
			continue
		var m := ShaderMaterial.new()
		m.shader = SHADER.get(k, SHADER["cloth"])
		match k:
			"skin":
				m.set_shader_parameter("farbe", tex("haut_" + b["skin"]))
				m.set_shader_parameter("relief", tex("haut_" + b["skin"] + "_n"))
				m.set_shader_parameter("bart", tex("bart"))
				m.set_shader_parameter("ton", b["tone"])
				m.set_shader_parameter("haar", hair)
				m.set_shader_parameter("stoppel", b["stubble"])
			"eye":
				m.set_shader_parameter("iris", tex("augen"))
				m.set_shader_parameter("farbton", b["eye"])
			"hair":
				m.set_shader_parameter("strang", tex("haar"))
				m.set_shader_parameter("haar", hair)
				m.set_shader_parameter("spitze", hair.lerp(hair * 1.7, 0.7))
				m.set_shader_parameter("grau", b.get("grey", 0.0))
			"brow":
				m.set_shader_parameter("bild", tex("brauen"))
				m.set_shader_parameter("haar", hair)
			_:
				m.set_shader_parameter("farbe", tex("stoff_" + k))
				m.set_shader_parameter("relief", tex("stoff_" + k + "_n"))
				var f: Dictionary = LeuteDaten.FABRICS.get(k, {})
				for q: String in f:
					m.set_shader_parameter(q, f[q])
				if colors.has(k):
					m.set_shader_parameter("ton", colors[k])
					m.set_shader_parameter("faerben", 1.0)
		out[k] = m
	return out


static func dressed(model: Node) -> bool:
	return model.has_meta("leute")


static func dress(model: Node, id: String, colors := {}) -> void:
	if dressed(model):
		undress(model)
	var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
	var mats := {}
	for lv in 3:
		var mi := sk.get_node_or_null(NODES[lv]) as MeshInstance3D
		if mi == null:
			continue
		mi.set_meta("alt", [mi.mesh, mi.skin, mi.material_override, mi.visibility_range_begin, mi.visibility_range_end, mi.visibility_range_begin_margin, mi.visibility_range_end_margin])
		var m := mesh(id, lv)
		var kinds := []
		for i in m.get_surface_count():
			kinds.append(m.surface_get_name(i))
		for k: String in kinds:
			if not mats.has(k):
				mats.merge(materials(id, [k], colors))
		mi.material_override = null
		mi.mesh = m
		mi.skin = skin_of(sk)
		for i in kinds.size():
			mi.set_surface_override_material(i, mats[kinds[i]])
		mi.visibility_range_begin = [0.0, NEAR, MID][lv]
		mi.visibility_range_end = [NEAR, MID, 0.0][lv]
	model.set_meta("leute", id)
	model.set_meta("leute_mats", mats.values())


static func undress(model: Node) -> void:
	if not dressed(model):
		return
	var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
	for n: String in NODES:
		var mi := sk.get_node_or_null(n) as MeshInstance3D
		if mi == null or not mi.has_meta("alt"):
			continue
		var a: Array = mi.get_meta("alt")
		for i in mi.get_surface_override_material_count():
			mi.set_surface_override_material(i, null)
		mi.mesh = a[0]
		mi.skin = a[1]
		mi.material_override = a[2]
		mi.visibility_range_begin = a[3]
		mi.visibility_range_end = a[4]
		mi.visibility_range_begin_margin = a[5]
		mi.visibility_range_end_margin = a[6]
		mi.remove_meta("alt")
	model.remove_meta("leute")
	model.remove_meta("leute_mats")
