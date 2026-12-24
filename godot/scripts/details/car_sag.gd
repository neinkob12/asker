class_name CarSag
extends RefCounted
## So neigt sich ein Auto über platten Reifen (Auftrag 67): die Ebene, die den abgesackten Ecken am nächsten kommt.

const DROP := 0.92                       # Anteil, um den die Ecke sinkt


## `wheels` wie in `CarModels.parts`, `flat`: Nummern der platten Räder. Ergebnis: x Nicken (rad), y Heben (m), z Wanken (rad).
static func tilt(wheels: Array, flat: Array) -> Vector3:
	if flat.is_empty() or wheels.is_empty():
		return Vector3.ZERO
	var h := 0.0
	var xy := 0.0
	var zy := 0.0
	var xx := 0.0001
	var zz := 0.0001
	var cz := 0.0
	for w: Dictionary in wheels:
		cz += (w["pos"] as Vector3).z / wheels.size()
	for i in wheels.size():
		var p: Vector3 = wheels[i]["pos"]
		var y := -float(CarWheel.flat_info(wheels[i])["drop"]) * DROP if flat.has(i) else 0.0
		h += y / wheels.size()
		xy += p.x * y
		zy += (p.z - cz) * y
		xx += p.x * p.x
		zz += (p.z - cz) * (p.z - cz)
	var pitch := -zy / zz
	return Vector3(pitch, h + pitch * cz, xy / xx)


static func pose(t: Vector3) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(t.x, 0.0, t.z)), Vector3(0, t.y, 0))
