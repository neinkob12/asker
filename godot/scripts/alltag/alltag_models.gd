class_name AlltagModels
extends RefCounted
## Netze und Material für alles, was Leute und Tiere bei sich haben (Auftrag 69 H, docs/alltag.md). Eigene Modelle kommen aus
## assets/alltag/alltag.glb, dazu lassen sich alle Modelle der Läden (`ShopModels`) unter ihrem Namen benutzen, z. B. „orange“ oder „strauss_1“.
## Jedes Ding ist ein einzelnes Netz mit einem gemeinsamen Material je Sammelbild.

const DIR := "res://assets/alltag/"

## Dünnes und Kleines: Die grobe Stufe zerfiele in Fetzen, sie bleiben immer fein
const FINE := ["rollator", "gehstock", "kopfhoerer_an", "schluesselbund", "orangennetz", "handtasche", "geigenkasten", "zeitung_offen"]

static var _own := {}                    # Name -> Mesh
static var _info := {}
static var _mats := {}
static var _loaded := false


static func warm() -> void:
	if _loaded:
		return
	_loaded = true
	if not ResourceLoader.exists(DIR + "alltag.glb"):
		return
	_info = JSON.parse_string(FileAccess.get_file_as_string(DIR + "alltag.json"))
	var scene := (load(DIR + "alltag.glb") as PackedScene).instantiate()
	for n in scene.get_children():
		var mi := n as MeshInstance3D
		if mi != null:
			_own[String(mi.name)] = mi.mesh
	scene.free()


## Alles auf einmal, im Hintergrund (`AlltagSystem._warm`)
static func warm_all() -> void:
	warm()
	for k in _own:
		material(k)
		break
	var seen := {}
	for k in ShopModels.names():
		var src := String(ShopModels._lib[k]["source"])
		if not seen.has(src):
			seen[src] = true
			material(k)


static func has(key: String) -> bool:
	warm()
	return _own.has(key) or ShopModels.has(key)


static func names() -> Array:
	warm()
	return _own.keys().filter(func(k: String) -> bool: return not k.ends_with("~fern"))


static func mesh(key: String) -> Mesh:
	warm()
	if _own.has(key):
		return _own[key]
	return (ShopModels._lib[key] as Dictionary).get("mesh") if ShopModels.has(key) else null


static func far_mesh(key: String) -> Mesh:
	warm()
	if _own.has(key + "~fern"):
		return _own[key + "~fern"]
	return (ShopModels._lib[key] as Dictionary).get("fern_mesh") if not _own.has(key) and ShopModels.has(key) else null


static func box(key: String) -> AABB:
	var m := mesh(key)
	return m.get_aabb() if m != null else AABB()


static func material(key: String) -> ShaderMaterial:
	warm()
	var path := DIR + "alltag.jpg"
	if not _own.has(key) and ShopModels.has(key):
		var src := String(ShopModels._lib[key]["source"])
		path = String(ShopModels.SOURCES[src]) + src + ".jpg"
	if not _mats.has(path):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/alltag_ding.gdshader")
		m.set_shader_parameter("bilder", load(path))
		m.set_shader_parameter("oberflaechen", load(ShopModels.DIR + "oberflaechen.jpg"))
		m.set_shader_parameter("relief", load(ShopModels.DIR + "oberflaechen_relief.jpg"))
		_mats[path] = m
	return _mats[path]


## Ein Stück: Netz mit Material, Sichtweite und (wenn es eine gibt) der groben Stufe ab `far_from` Metern.
static func make(key: String, tint := Color(0, 0, 0, 0), reach := 45.0, far_from := 9.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = key
	mi.mesh = mesh(key)
	_dress(mi, key, tint, reach)
	var fm := far_mesh(key)
	if fm != null and mi.mesh != null and not key in FINE:
		mi.visibility_range_end = far_from
		var f := MeshInstance3D.new()
		f.name = "Fern"
		f.mesh = fm
		_dress(f, key, tint, reach)
		f.visibility_range_begin = far_from
		mi.add_child(f)
	return mi


static func _dress(mi: MeshInstance3D, key: String, tint: Color, reach: float) -> void:
	mi.material_override = material(key)
	mi.visibility_range_end = reach
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if tint.a > 0.5:
		mi.set_instance_shader_parameter("farbe", tint)
