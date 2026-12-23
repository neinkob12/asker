class_name FindsModels
extends RefCounted
## Modelle des Kleinlebens (Auftrag 56): Ecken, Bogen-Koordinaten und Farben je Ding aus assets/finds/finds.glb. Die Zellen
## fügen sie zu gemeinsamen Netzen zusammen; einzeln (Körper, Fundstücke) gibt es sie als `mesh_of`.

const PATH := "res://assets/finds/finds.glb"
const ATLAS := "res://assets/finds/atlas.png"
const MOPED := "res://assets/vehicles/moped.glb"
const MOPED_TURN := Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3.ZERO)      # vorn −Z wird vorn +X
const MOPED_PAINTS := [Color(0.30, 0.47, 0.50), Color(0.52, 0.06, 0.05), Color(0.80, 0.76, 0.64), Color(0.10, 0.11, 0.12), Color(0.42, 0.56, 0.42), Color(0.10, 0.20, 0.36)]
## Dinge, die aus der Ferne zählen (eigenes Netz mit Schatten); alles andere ist Kleinkram oder Auflage (`d_…`, `w_…`).
const BIG := ["sack_black0", "sack_black1", "sack_blue", "sack_yellow0", "sack_yellow1", "sack_small", "sack_torn", "carton", "carton_open",
		"carton_flat", "free_box", "mattress", "sofa", "old_tv", "shelf", "chair_broken", "cart", "umbrella", "crate_empty", "bikewreck",
		"container_blue", "container_black", "container_green", "container_full0", "container_full1", "bin_shut0", "bin_shut1", "bin_shut2",
		"bin_full0", "bin_full1", "bin_full2", "bike_black", "bike_blue", "bike_green", "bike_ochre", "bike_rent", "escooter", "moped",
		"chalkboard", "chairs_red", "parasol_shut", "barrier", "switchbox"]
enum { LAYER_BIG, LAYER_SMALL, LAYER_DECAL }

static var parts := {}                   # Name -> {pos, uv, col, aabb}
static var _meshes := {}
static var moped_mesh: ArrayMesh
static var moped_paint := 0
static var _paints := {}
static var _solid: ShaderMaterial
static var _decal: ShaderMaterial
static var _glint: ShaderMaterial


static func load_all() -> bool:
	if not parts.is_empty():
		return true
	if not ResourceLoader.exists(PATH):
		return false
	var root := (load(PATH) as PackedScene).instantiate()
	for n in root.get_children():
		var mi := n as MeshInstance3D
		if mi == null:
			continue
		var a := mi.mesh.surface_get_arrays(0)
		var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
		if a[Mesh.ARRAY_INDEX] != null and not (a[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var p2 := PackedVector3Array()
			var u2 := PackedVector2Array()
			var c2 := PackedColorArray()
			for i in idx:
				p2.append(pos[i])
				u2.append(uv[i])
				c2.append(col[i])
			pos = p2
			uv = u2
			col = c2
		_put(String(mi.name), pos, uv, col)
	root.free()
	_bake_bike()
	_load_moped()
	return not parts.is_empty()


static func _put(key: String, pos: PackedVector3Array, uv: PackedVector2Array, col: PackedColorArray) -> void:
	var box := AABB(pos[0], Vector3.ZERO)
	for p in pos:
		box = box.expand(p)
	parts[key] = {"pos": pos, "uv": uv, "col": col, "aabb": box}


## Die Fahrradleiche steht schon in den Möbeln der Welt: einmal in Ecken-Farben umrechnen (Bogen-Zelle „grime“).
static func _bake_bike() -> void:
	var path := "res://assets/props/furniture.glb"
	if not ResourceLoader.exists(path) or not parts.has("sack_black0"):
		return
	var root := (load(path) as PackedScene).instantiate()
	var mi := root.get_node_or_null("bikewreck") as MeshInstance3D
	if mi != null:
		var pos := PackedVector3Array()
		var uv := PackedVector2Array()
		var col := PackedColorArray()
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var vc: Variant = a[Mesh.ARRAY_COLOR]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
			for i in idx:
				pos.append(v[i])
				uv.append(Vector2(0.03 + 0.06 * fposmod(v[i].x, 1.0), 0.03 + 0.06 * fposmod(v[i].y, 1.0)))
				var c: Color = (vc as PackedColorArray)[i] if vc != null and not (vc as PackedColorArray).is_empty() else Color(0.05, 0.05, 0.05)
				c.a = 0.2
				col.append(c)
		_put("bikewreck", pos, uv, col)
	root.free()


## Der Motorroller hat eigene Materialien (Lack, Chrom) und bleibt ein eigenes Netz: Im gemeinsamen Netz der Zelle steht für ihn nur ein leeres
## Dreieck, die Zelle stellt `moped_mesh` daneben. Im Fund zeigt er wie alles nach +X, das Modell nach −Z.
static func _load_moped() -> void:
	if not ResourceLoader.exists(MOPED):
		return
	var root := (load(MOPED) as PackedScene).instantiate()
	var mi := root.get_node_or_null("parked") as MeshInstance3D
	if mi != null:
		moped_mesh = mi.mesh as ArrayMesh
		for s in moped_mesh.get_surface_count():
			if moped_mesh.surface_get_material(s).resource_name == "paint":
				moped_paint = s
		_put("moped", PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]), PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]),
				PackedColorArray([Color.BLACK, Color.BLACK, Color.BLACK]))
		parts["moped"]["aabb"] = MOPED_TURN * moped_mesh.get_aabb()
	root.free()


## Lack eines abgestellten Rollers: fest aus seinem Ort, damit er beim Aufsteigen und an jedem Tag derselbe bleibt.
static func moped_color(at: Vector3) -> Color:
	return MOPED_PAINTS[absi(roundi(at.x * 7.0) * 31 + roundi(at.z * 7.0) * 17) % MOPED_PAINTS.size()]


static func moped_node(color: Color) -> MeshInstance3D:
	if not _paints.has(color):
		_paints[color] = Mats.paint(color)
	var mi := MeshInstance3D.new()
	mi.mesh = moped_mesh
	mi.set_surface_override_material(moped_paint, _paints[color])
	return mi


static func layer_of(key: String) -> int:
	if key.begins_with("d_") or key.begins_with("w_"):
		return LAYER_DECAL
	return LAYER_BIG if BIG.has(key) else LAYER_SMALL


static func solid() -> ShaderMaterial:
	if _solid == null:
		_solid = ShaderMaterial.new()
		_solid.shader = Mats.shader("finds")
		_solid.set_shader_parameter("atlas", load(ATLAS))
	return _solid


static func decal() -> ShaderMaterial:
	if _decal == null:
		_decal = ShaderMaterial.new()
		_decal.shader = Mats.shader("finds_decal")
		_decal.set_shader_parameter("atlas", load(ATLAS))
	return _decal


static func glint() -> ShaderMaterial:
	if _glint == null:
		_glint = ShaderMaterial.new()
		_glint.shader = Mats.shader("finds_glint")
		_glint.set_shader_parameter("atlas", load(ATLAS))
	return _glint


static func set_wetness(v: float) -> void:
	solid().set_shader_parameter("wetness", v)
	decal().set_shader_parameter("wetness", v)


## Mehrere Teile zu einem Netz: [[Teil, Ort, Drehung, Größe], …].
static func merged(key: String, list: Array) -> ArrayMesh:
	var pos := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	for e in list:
		var p: Dictionary = parts[e[0]]
		pos.append_array(Transform3D(Basis(Vector3.UP, float(e[2])).scaled(Vector3.ONE * float(e[3])), e[1]) * (p["pos"] as PackedVector3Array))
		uv.append_array(p["uv"])
		col.append_array(p["col"])
	_put(key, pos, uv, col)
	return mesh_of(key)


## Netz eines einzelnen Dings (für Körper, Fundstücke, wehende Tüten).
static func mesh_of(key: String) -> ArrayMesh:
	if not _meshes.has(key):
		var p: Dictionary = parts[key]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = p["pos"]
		a[Mesh.ARRAY_TEX_UV] = p["uv"]
		a[Mesh.ARRAY_COLOR] = p["col"]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(0, glint() if key == "glint" else (decal() if layer_of(key) == LAYER_DECAL else solid()))
		_meshes[key] = m
	return _meshes[key]
