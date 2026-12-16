class_name PersonModel
extends RefCounted
## Figuren: das Skelett und die Animationen der Quaternius-Bibliothek (CC0), aber ein eigener, angezogener Körper darüber.
## Die Teile (Körper, Kleidung, Kopf, Frisur …) liegen in assets/characters/people/parts.bin (gebaut von tools/build_people.py),
## je Person setzt `instance()` daraus ein Mesh mit einer Draw-Call-Fläche und einer Palette zusammen.

const LIB_PATH := "res://assets/characters/quaternius/AnimationLibrary_Godot_Standard.gltf"
const DIR := "res://assets/characters/people/"

static var _scene: PackedScene
static var _bytes := PackedByteArray()
static var _index: Dictionary = {}
static var _bones: Array = []
static var _parts: Dictionary = {}        # Teilname -> ArrayMesh (eine Fläche)
static var _mesh_cache: Dictionary = {}   # PersonLook.key -> ArrayMesh
static var _skin: Skin
static var _shader: Shader


static func _load_lib() -> void:
	if _scene == null:
		_scene = load(LIB_PATH) as PackedScene
	if _index.is_empty():
		var f := FileAccess.open(DIR + "parts.bin", FileAccess.READ)
		_bytes = f.get_buffer(f.get_length())
		var j := JSON.parse_string(FileAccess.get_file_as_string(DIR + "parts.json")) as Dictionary
		_index = j["parts"]
		_bones = j["bones"]
		_shader = load(DIR + "person.gdshader") as Shader


static func _part(name: String) -> ArrayMesh:
	if _parts.has(name):
		return _parts[name]
	var d: Dictionary = _index[name]
	var n: int = d["v"]
	var t: int = d["t"]
	var off: int = d["off"]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var pos := _bytes.slice(off, off + n * 12).to_vector3_array()
	off += n * 12
	var wts := _bytes.slice(off, off + n * 16).to_float32_array()
	off += n * 16
	var jts := _bytes.slice(off, off + n * 16).to_int32_array()
	off += n * 16
	var cols := _bytes.slice(off, off + n * 16).to_float32_array()
	off += n * 16
	var idx := _bytes.slice(off, off + t * 12).to_int32_array()
	var ca := PackedColorArray()
	ca.resize(n)
	for i in n:
		ca[i] = Color(cols[i * 4], cols[i * 4 + 1], cols[i * 4 + 2], cols[i * 4 + 3])
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_COLOR] = ca
	arrays[Mesh.ARRAY_BONES] = jts
	arrays[Mesh.ARRAY_WEIGHTS] = wts
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_parts[name] = m
	return m


## Namen der Teile einer Person.
static func part_names(look: Dictionary) -> Array:
	var b: String = look["build"]
	var names := ["body_" + b, "head_" + String(look["sex"]), "top_%s_%s" % [look["top"], b], "bottom_%s_%s" % [look["bottom"], b],
			"shoes_" + String(look["shoes"])]
	if look["hair"] != "":
		names.append("hair_" + String(look["hair"]))
	if look["hat"] != "":
		names.append("hat_" + String(look["hat"]))
	if look["beard"] != "":
		names.append("beard_" + String(look["beard"]))
	if look["glasses"] != "":
		names.append("glasses_" + String(look["glasses"]))
	return names


static func _make_mesh(look: Dictionary) -> ArrayMesh:
	var key := PersonLook.key(look)
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in part_names(look):
		st.append_from(_part(n), 0, Transform3D.IDENTITY)
	var m := st.commit()
	_mesh_cache[key] = m
	return m


static func make_material(look: Dictionary) -> ShaderMaterial:
	var img := Image.create(PersonLook.SLOTS.size(), 1, false, Image.FORMAT_RGB8)
	var cols: Dictionary = look["colors"]
	for i in PersonLook.SLOTS.size():
		img.set_pixel(i, 0, cols[PersonLook.SLOTS[i]])
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("pal", ImageTexture.create_from_image(img))
	return m


## Skin mit den Bindungen aller Knochen aus parts.json, in der Reihenfolge der Datei.
static func _make_skin(skeleton: Skeleton3D) -> Skin:
	if _skin != null:
		return _skin
	var s := Skin.new()
	s.set_bind_count(_bones.size())
	for i in _bones.size():
		var bi := skeleton.find_bone(_bones[i])
		s.set_bind_name(i, _bones[i])
		s.set_bind_pose(i, skeleton.get_bone_global_rest(bi).affine_inverse())
	_skin = s
	return s


## Neue Kopie: Wurzel (Node3D) mit Rig/Skeleton3D, eigenem Körper und AnimationPlayer. `look` aus PersonLook.roll().
static func instance(look: Dictionary) -> Node3D:
	_load_lib()
	var root := _scene.instantiate() as Node3D
	var skeleton := root.find_child("Skeleton3D", true, false) as Skeleton3D
	var old := root.find_child("Mannequin", true, false) as MeshInstance3D
	var parent := old.get_parent()
	parent.remove_child(old)
	old.free()
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = _make_mesh(look)
	mi.skin = _make_skin(skeleton)
	mi.material_override = make_material(look)
	mi.extra_cull_margin = 1.0
	skeleton.add_child(mi)
	mi.skeleton = NodePath("..")
	mi.set_meta("look", look)
	# Laufen, Stehen usw. wiederholen sich
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for a in ["Idle", "Walk", "Jog_Fwd", "Sprint", "Sitting_Idle", "Idle_Talking", "Crouch_Idle", "Walk_Formal"]:
		if ap.has_animation(a):
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	return root
