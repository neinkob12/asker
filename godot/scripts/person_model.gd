class_name PersonModel
extends RefCounted
## Das Mannequin aus der Universal Animation Library (Quaternius, CC0), eingefärbt per Maske.
## `instance()` liefert eine frische Kopie mit Skelett und AnimationPlayer; die Maske wird einmal ins Mesh gebacken.

const PATH := "res://assets/characters/quaternius/AnimationLibrary_Godot_Standard.gltf"

static var _scene: PackedScene
static var _mesh: ArrayMesh

const SKINS := [Color(0.96, 0.8, 0.68), Color(0.88, 0.68, 0.54), Color(0.74, 0.54, 0.4), Color(0.52, 0.36, 0.26), Color(0.36, 0.25, 0.18)]
const SHIRTS := [Color(0.75, 0.75, 0.72), Color(0.15, 0.2, 0.3), Color(0.55, 0.12, 0.12), Color(0.2, 0.35, 0.25), Color(0.85, 0.7, 0.3),
		Color(0.3, 0.3, 0.33), Color(0.9, 0.9, 0.92), Color(0.5, 0.3, 0.55), Color(0.2, 0.45, 0.6), Color(0.6, 0.4, 0.2)]
const PANTS := [Color(0.1, 0.12, 0.2), Color(0.08, 0.08, 0.09), Color(0.35, 0.3, 0.25), Color(0.18, 0.25, 0.4), Color(0.25, 0.25, 0.27)]
const HAIRS := [Color(0.08, 0.06, 0.05), Color(0.3, 0.2, 0.1), Color(0.6, 0.5, 0.3), Color(0.5, 0.5, 0.5), Color(0.15, 0.1, 0.07)]


static func _load() -> void:
	if _scene == null:
		_scene = load(PATH) as PackedScene


## Masken ins Mesh backen: r = Oberteil, g = Hose, b = Haare, a = Schuhe, nichts = Haut.
static func _bake(src: ArrayMesh) -> ArrayMesh:
	var arrays := src.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var cols := PackedColorArray()
	cols.resize(verts.size())
	for i in verts.size():
		var p := verts[i]
		var shirt := 0.0
		var pants := 0.0
		var hair := 0.0
		var shoe := 0.0
		var ax := absf(p.x)
		if p.y < 0.1:
			shoe = 1.0
		elif p.y < 0.98:
			pants = 1.0
		elif p.y < 1.52 and ax < 0.55:
			shirt = 1.0
		elif p.y > 1.7 and p.z < 0.06:
			hair = 1.0
		cols[i] = Color(shirt, pants, hair, shoe)
	arrays[Mesh.ARRAY_COLOR] = cols
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


static func make_material(seed_value: int) -> ShaderMaterial:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var m := ShaderMaterial.new()
	m.shader = Mats.shader("person")
	m.set_shader_parameter("skin", SKINS[rng.randi() % SKINS.size()])
	m.set_shader_parameter("shirt", SHIRTS[rng.randi() % SHIRTS.size()])
	m.set_shader_parameter("pants", PANTS[rng.randi() % PANTS.size()])
	m.set_shader_parameter("hair", HAIRS[rng.randi() % HAIRS.size()])
	return m


## Neue Kopie: Wurzel (Node3D) mit Rig/Skeleton3D/Mannequin und AnimationPlayer.
static func instance(seed_value: int) -> Node3D:
	_load()
	var root := _scene.instantiate() as Node3D
	var mi := root.find_child("Mannequin", true, false) as MeshInstance3D
	if _mesh == null:
		_mesh = _bake(mi.mesh as ArrayMesh)
	mi.mesh = _mesh
	mi.set_surface_override_material(0, make_material(seed_value))
	# Laufen, Stehen usw. wiederholen sich
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for a in ["Idle", "Walk", "Jog_Fwd", "Sprint", "Sitting_Idle"]:
		if ap.has_animation(a):
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	return root
