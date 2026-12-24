extends CarDamage
## Schaden am Linienbus (Auftrag 67): flachere Beulen als beim Auto (großes, steifes Blech, dahinter steht der Innenraum), keine Haube, die
## aufklappt, keine Teile, die abfallen. Der Lack ist das gemeinsame Material von Bahn und Bus und wird nicht kopiert: In seiner
## Vertex-Farbe steht, welche Ecke leuchtet. Das Glas bleibt durchsichtig, dahinter steht der begehbare Innenraum.

const BusGlass := preload("res://scripts/bus_glass.gd")
const DENT_MAX := 0.16


func _init() -> void:
	glass = BusGlass.new()


func setup(src: ArrayMesh, _paint: Color, aabb: AABB) -> void:
	size = aabb.size
	base_y = aabb.position.y
	_max_dent = DENT_MAX
	for s in src.get_surface_count():
		var arrays := _source_arrays(src, s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var box := AABB(verts[0], Vector3.ZERO)
		for v in verts:
			box = box.expand(v)
		_surfaces.append({"arrays": arrays, "orig": verts.duplicate(), "cur": verts.duplicate(), "mat": src.surface_get_material(s),
			"name": src.surface_get_name(s), "box": box})
	glass.setup(src, base_y)
	hood_back_z = -size.z * 0.5
	trunk_front_z = size.z * 0.5
	hood_y = base_y + size.y
	trunk_y = hood_y
	rebuild()


func set_bend(_front: float, _rear: float, _side: float) -> void:
	rebuild()


func lose_part(_kind: String) -> void:
	pass
