class_name MopedModel
extends RefCounted
## Der abgestellte Motorroller des Kleinlebens (assets/finds/finds.glb, `moped`) in fahrbaren Teilen: Rahmen, Räder, Gabel mit Lenker.
## So sieht er beim Aufsteigen genauso aus wie vorher am Straßenrand. Im Fund zeigt er nach +X, ein `TwoWheeler` nach −Z.
## Die Reihenfolge der Dreiecke stammt aus tools/build_finds.py (`new("moped")`): erst das Hinterrad, dann das Vorderrad (je 70), dann der Rest.

const AXLE_R := Vector3(0.0, 0.22, 0.58)
const AXLE_F := Vector3(0.0, 0.22, -0.6)
const WHEEL_TRIS := 70
const BODY_BOXES := 4                    # Verkleidung, Sitzbank, Trittbrett, Beinschild: gehören zum Rahmen, auch weit vorn

static var _parts := {}


## {"Frame", "WheelF", "WheelR", "Fork"} -> [Netz, Ursprung]; leer ohne die Fund-Modelle.
static func parts() -> Dictionary:
	if not _parts.is_empty() or not FindsModels.load_all() or not FindsModels.parts.has("moped"):
		return _parts
	var src: Dictionary = FindsModels.parts["moped"]
	var turn := Basis(Vector3.UP, PI * 0.5)
	var pos: PackedVector3Array = Transform3D(turn, Vector3.ZERO) * (src["pos"] as PackedVector3Array)
	var origin := {"Frame": Vector3.ZERO, "WheelF": AXLE_F, "WheelR": AXLE_R, "Fork": AXLE_F}
	var corners := {"Frame": PackedInt32Array(), "WheelF": PackedInt32Array(), "WheelR": PackedInt32Array(), "Fork": PackedInt32Array()}
	for t in floori(pos.size() / 3.0):
		var c := (pos[t * 3] + pos[t * 3 + 1] + pos[t * 3 + 2]) / 3.0
		var part := "Frame"
		if t < WHEEL_TRIS:
			part = "WheelR"
		elif t < WHEEL_TRIS * 2:
			part = "WheelF"
		elif t >= WHEEL_TRIS * 2 + BODY_BOXES * 12 and c.z < -0.2:
			part = "Fork"
		corners[part].append_array(PackedInt32Array([t * 3, t * 3 + 1, t * 3 + 2]))
	for k: String in origin:
		var v := PackedVector3Array()
		var uv := PackedVector2Array()
		var col := PackedColorArray()
		for i: int in corners[k]:
			v.append(pos[i] - origin[k])
			uv.append(src["uv"][i])
			col.append(src["col"][i])
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_COLOR] = col
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(0, FindsModels.solid())
		_parts[k] = [m, origin[k]]
	return _parts
