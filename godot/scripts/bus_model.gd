extends RefCounted
## Der Linienbus als fahrbares Auto (Auftrag 67): dieselben Netze wie im Verkehr (`transit_models.gd`), sortiert, wie `Vehicle` und
## `CarDamage` sie brauchen: Karosserie mit den Flächen „hull“ und „glass“, vier Räder aus dem Bauplan `data/transit_layout.json`.
## Ohne `Vehicle` im Text, damit `CarModels` es laden kann.

const Models := preload("res://scripts/life/transit/transit_models.gd")
const NAME := "bus_solo"


static func parts() -> Dictionary:
	var lay := Models.layout("bus")
	var src := Models.part(NAME, "Body")
	var body := ArrayMesh.new()
	for e: Array in [["hull", src["solid"]], ["glass", src["glass"]]]:
		body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _indexed((e[1] as ArrayMesh).surface_get_arrays(0)))
		var s := body.get_surface_count() - 1
		body.surface_set_name(s, e[0])
		body.surface_set_material(s, (e[1] as ArrayMesh).surface_get_material(0))
	var hw: float = lay["hw"]
	var half := float(lay["len"]) * 0.5
	var full := body.get_aabb()
	# ohne Spiegel: Die Maße gelten für Kollision, Verkehr und den Platz daneben
	var box := AABB(Vector3(-hw, full.position.y, -half), Vector3(hw * 2.0, full.size.y, half * 2.0))
	var wheels := []
	var wheel: ArrayMesh = Models.part("transit_wheel")["solid"]
	for a: Variant in lay["axles"]:
		var front: bool = a == lay["axles"][0]
		for side: float in [-1.0, 1.0]:
			wheels.append({"id": ("f" if front else "r") + ("l" if side < 0.0 else "r"), "pos": Vector3(side * (hw - 0.17), float(lay["wheel_r"]), float(a) - half),
				"mesh": wheel if side > 0.0 else _turned(wheel), "radius": float(lay["wheel_r"]), "steer": front, "left": side < 0.0})
	return {"body": body, "wheels": wheels, "size": box.size, "aabb": box}


static func _indexed(arr: Array) -> Array:
	if arr[Mesh.ARRAY_INDEX] == null:
		arr[Mesh.ARRAY_INDEX] = PackedInt32Array(range((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))
	return arr


static var _left_wheel: ArrayMesh


## Das Rad für die linke Seite: um die Hochachse gedreht, die Felge zeigt nach außen.
static func _turned(m: ArrayMesh) -> ArrayMesh:
	if _left_wheel == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.append_from(m, 0, Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))
		_left_wheel = st.commit()
		_left_wheel.surface_set_material(0, m.surface_get_material(0))
	return _left_wheel
