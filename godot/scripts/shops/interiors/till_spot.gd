class_name TillSpot
extends RefCounted
## Wo im Raum die Kasse steht und wo daneben auf der Theke Platz für Geld ist (Laden-Überfall, docs/ueberfaelle.md). `ShopModels.put` merkt
## sich beim Bauen, was auf und an der Theke steht (`placed`, wie `RoomKit.gone`: gilt für den Raum, der gerade gebaut wird); `find`
## macht daraus Zahlen im Raum: {at, yaw, kind, top, pads: [[Mitte, halbe Größe], die beste Stelle zuerst], stand?}. Eigene Schublade und Geld kommen erst beim Überfall.

const TILLS := ["kasse", "kasse_alt"]
const PADS: Array[Vector2] = [Vector2(0.15, 0.08), Vector2(0.08, 0.08)]      # halbe Größe der Ablage: zwei Bündel nebeneinander oder ein Stapel
const BAND_PAD := Vector3(0.19, 0.8645, -0.12)     # Kassentisch im Supermarkt: das Geld kommt auf den Scanner, er steht neben der Kasse
const BAND_STAND := Vector3(0.14, 0.0, -0.61)
const PLATES := ["theke", "salattheke", "kassenband"]

static var placed: Array = []                # [Modell, Transform3D (Raum, noch nicht gespiegelt)]


static func note(key: String, xf: Transform3D) -> void:
	if xf.origin.y > 0.6 and xf.origin.y < 1.6 or key in TILLS or _is_plate(key):
		placed.append([key, xf])


static func _is_plate(key: String) -> bool:
	for p: String in PLATES:
		if key.begins_with(p):
			return true
	return false


## Leer, wenn der Raum keine Kasse hat (Bank).
static func find() -> Dictionary:
	var at := Transform3D.IDENTITY
	var kind := ""
	for p: Array in placed:
		if p[0] in TILLS:
			kind = p[0]
			at = p[1]
	if kind == "":
		return {}
	var top := at.origin.y
	var c := at.origin
	var frame := Transform3D(Basis(Vector3.UP, at.basis.get_euler().y), Vector3.ZERO)      # die Theke darf in jede Richtung zeigen: gerechnet wird entlang der Kasse
	var back := frame.affine_inverse()
	for p: Array in placed:
		if p[0] == "kassenband":
			var band: Transform3D = p[1]
			return {"at": c, "kind": kind, "top": (band * BAND_PAD).y, "pads": [[band * BAND_PAD, PADS[0]]], "stand": band * BAND_STAND, "cost": 0.0, "yaw": band.basis.get_euler().y}
	c = back * c
	var plates: Array[Rect2] = []
	var stuff: Array[Rect2] = []
	for p: Array in placed:
		var box: AABB = (back * (p[1] as Transform3D)) * ShopModels.size_of(p[0])
		var flat := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		if box.position.y < 0.3:
			if _is_plate(p[0]) and box.end.y > top - 0.05 and box.end.y < top + 0.06:
				plates.append(flat)
			elif box.end.y > top + 0.03:
				stuff.append(flat)             # reicht vom Boden bis über die Platte (Salattheke, Regal)
		elif box.position.y < top + 0.22 and box.end.y > top - 0.02 and absf(box.get_center().x - c.x) < 1.6 and absf(box.get_center().z - c.z) < 0.7:
			stuff.append(flat)
	var pads: Array = []
	for half: Vector2 in PADS:
		for side: float in [1.0, -1.0]:
			for i in 18:
				for k in 10:
					var x := c.x + side * (0.24 + half.x + i * 0.02)
					var z := c.z - 0.24 + k * 0.04
					var r := Rect2(Vector2(x, z) - half, half * 2.0)
					var cost := absf(x - c.x) * 1.4 + absf(z - c.z + 0.09) * 0.8 + (0.35 if half.x < 0.1 else 0.0)
					var on := false
					for q in plates:
						on = on or minf(q.size.x, q.size.y) > 0.2 and q.grow(-0.01).encloses(r)
					if not on:
						cost += 6.0
					for q in stuff:
						var cut := q.intersection(r)
						cost += 40.0 * cut.size.x * cut.size.y + (0.7 if cut.has_area() else 0.0)
					pads.append([cost, Vector3(x, top, z), half])
	pads.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var best: Array = []
	for p: Array in pads.slice(0, 60):
		best.append([frame * (p[1] as Vector3), p[2]])
	return {"at": at.origin, "kind": kind, "top": top, "pads": best, "cost": pads[0][0], "yaw": frame.basis.get_euler().y}


static func mirror(t: Dictionary) -> void:
	if t.is_empty() or not RoomKit.flipped():
		return
	t["at"] = RoomKit.side(t["at"])
	t["pads"] = (t["pads"] as Array).map(func(p: Array) -> Array: return [RoomKit.side(p[0]), p[1]])
	if t.has("stand"):
		t["stand"] = RoomKit.side(t["stand"])
