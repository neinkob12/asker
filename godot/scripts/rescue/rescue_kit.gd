extends RefCounted
## Geräte aus `assets/rescue/geraete.glb` und ihre Greifpunkte aus `data/rescue_points.json` (beides gebaut von `tools/build_rescue.py`). Netze und
## Material sind geteilt; geladen wird erst beim ersten Einsatz.

const MODELS := "res://assets/rescue/geraete.glb"
const POINTS := "res://data/rescue_points.json"

static var _nodes := {}                   # Name -> Mesh
static var _files := {}                   # Pfad -> Szene
static var _points := {}


static func points() -> Dictionary:
	if _points.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(POINTS))
		_points = d if d is Dictionary else {}
	return _points


static func vec(a: Variant, fallback := Vector3.ZERO) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a is Array and (a as Array).size() == 3 else fallback


static func point(thing: String, key: String, fallback := Vector3.ZERO) -> Vector3:
	return vec(((points().get("geraete", {}) as Dictionary).get(thing, {}) as Dictionary).get(key), fallback)


static func _load() -> void:
	if not _nodes.is_empty() or not ResourceLoader.exists(MODELS):
		return
	var s := (load(MODELS) as PackedScene).instantiate()
	for n in s.find_children("*", "MeshInstance3D", true, false):
		_nodes[String(n.name)] = (n as MeshInstance3D).mesh
	s.free()


static func has(thing: String) -> bool:
	_load()
	return _nodes.has(thing)


## Ein Gerät als eigener Knoten; Material und Netz sind geteilt.
static func make(thing: String) -> MeshInstance3D:
	_load()
	var mi := MeshInstance3D.new()
	mi.name = thing
	mi.mesh = _nodes.get(thing)
	mi.visibility_range_end = 90.0
	mi.set_meta("thing", thing)
	return mi


## Szene mit beweglichen Teilen eines Wagens (Türen, Rollläden, Innenraum); null, wenn es sie nicht gibt.
static func scene(path: String) -> Node3D:
	if not _files.has(path):
		_files[path] = load(path) if ResourceLoader.exists(path) else null
	return (_files[path] as PackedScene).instantiate() as Node3D if _files[path] != null else null
