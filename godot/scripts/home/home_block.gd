class_name HomeBlock
extends RefCounted
## Lädt den Häuserblock um den Hof (data/home_block.bin, gebaut von tools/build_home_block.py): Vorderhaus mit Durchfahrt und die Häuser am
## Hof, je ein Netz mit einem gemeinsamen Material.

const PATH := "res://data/home_block.bin"
const MAGIC := 0x31424B48

static var _mat: ShaderMaterial


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/home_block.gdshader")
	return _mat


## Nässe von 0 bis 1 (wie nasse Wände, Wetter).
static func set_wet(amount: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter("wetness", amount)


## Name -> Netz; leer, wenn die Datei fehlt.
static func meshes() -> Dictionary:
	var data := FileAccess.get_file_as_bytes(PATH)
	if data.size() < 8 or data.decode_u32(0) != MAGIC:
		push_warning("data/home_block.bin fehlt: python3 godot/tools/build_home_block.py")
		return {}
	data = data.slice(8).decompress(data.decode_u32(4), FileAccess.COMPRESSION_DEFLATE)
	var out := {}
	var at := 4
	for i in data.decode_u32(0):
		var part_name := data.slice(at, at + 24).get_string_from_ascii()
		var n := data.decode_u32(at + 24)
		var count := data.decode_u32(at + 28)
		at += 32
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = data.slice(at, at + n * 12).to_vector3_array()
		at += n * 12
		arr[Mesh.ARRAY_NORMAL] = data.slice(at, at + n * 12).to_vector3_array()
		at += n * 12
		var col := PackedColorArray()
		col.resize(n)
		for k in n:
			col[k] = Color8(data[at + k * 4], data[at + k * 4 + 1], data[at + k * 4 + 2], data[at + k * 4 + 3])
		arr[Mesh.ARRAY_COLOR] = col
		at += n * 4
		arr[Mesh.ARRAY_TEX_UV] = data.slice(at, at + n * 8).to_vector2_array()
		at += n * 8
		arr[Mesh.ARRAY_TEX_UV2] = data.slice(at, at + n * 8).to_vector2_array()
		at += n * 8
		arr[Mesh.ARRAY_INDEX] = data.slice(at, at + count * 4).to_int32_array()
		at += count * 4
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		am.surface_set_material(0, material())
		out[part_name] = am
	return out


static func build(root: Node3D) -> void:
	var list := meshes()
	for key: String in list:
		var mi := MeshInstance3D.new()
		mi.name = "Block_" + key
		mi.mesh = list[key]
		if key == "dinge":          # Räder, Pflanzen, Kleinteile: aus der Ferne nicht zu sehen
			mi.visibility_range_end = 60.0
		root.add_child(mi)
