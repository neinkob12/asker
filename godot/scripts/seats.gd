class_name Seats
extends RefCounted
## Sitzplätze auf den Bänken der Welt (Plätze aus den Bank-Platzierungen in placement.json). Eine Bank hat zwei Plätze,
## die Figur schaut in Richtung der Vorderseite (lokal +Z der Bank; die Lehne steht bei −Z). Gemessen am Bankmodell:
## Sitzfläche 0,45 m über dem Standort, Sitztiefe von −0,32 bis +0,24 m.

const SEAT_TOP := 0.45
const SEAT_SIDE := 0.42             # Abstand der beiden Plätze von der Bankmitte (Bank ist 1,8 m lang)
const SEAT_DEPTH := -0.04

## Geschwungene Bänke um die Platanen (tools/square.py, `build_benches`; Auftrag 56): Bögen aus je neun kurzen Stücken. Sie stecken in
## square.glb und stehen in placement.json nur als feste Körper, erkennbar an der Höhe. Jedes zweite Stück ist ein Platz, Blick nach außen.
const ARC_HEIGHT := 0.47
const ARC_PARTS := 9

static var list: Array = []


## `placement` = placement.json, `curb` = Höhe des Gehwegs (WorldBuilder.CURB).
static func build(placement: Dictionary, curb: float) -> void:
	list.clear()
	for p in placement["props"]:
		if not String(p["model"]).begins_with("bench"):
			continue
		var phi: float = p["yaw"] + PI * 0.5
		var base := Vector3(p["x"], float(p.get("h", curb)) + 0.012, -float(p["y"]))
		var basis := Basis(Vector3.UP, phi)
		var front := basis * Vector3.BACK
		for side in [-1.0, 1.0]:
			var pos: Vector3 = base + basis * Vector3(SEAT_SIDE * side, SEAT_TOP, SEAT_DEPTH)
			list.append({"pos": pos, "front": front, "face": atan2(front.x, front.z), "taken": false})
	_add_arcs(placement, curb)


static func _add_arcs(placement: Dictionary, curb: float) -> void:
	var mids: Array[Vector3] = []
	for e: Array in placement.get("solids", []):
		if not is_equal_approx(float(e[2]), ARC_HEIGHT) or (e[0] as Array).size() != 8:
			continue
		var m := Vector3.ZERO
		for k in 4:
			m += Vector3(float(e[0][k * 2]), 0.0, -float(e[0][k * 2 + 1])) * 0.25
		mids.append(m)
	for first in range(0, mids.size() - ARC_PARTS + 1, ARC_PARTS):
		var a := mids[first]
		var b := mids[first + ARC_PARTS - 1]
		var top := mids[first + floori(ARC_PARTS * 0.5)]
		# Mitte des Kreises aus Sehne und Bogenhöhe
		var chord := (a + b) * 0.5
		var rise := top.distance_to(chord)
		var radius := (a.distance_squared_to(b) * 0.25 + rise * rise) / (2.0 * rise)
		var center := top + (chord - top).normalized() * radius
		for k in range(1, ARC_PARTS, 2):
			var spot := mids[first + k]
			var front := (spot - center).normalized()
			list.append({"pos": Vector3(spot.x, curb + SEAT_TOP, spot.z) + front * SEAT_DEPTH, "front": front, "face": atan2(front.x, front.z), "taken": false})


## Eine Bank ist umgefahren worden (`gone` = true) oder steht wieder: Auf ihre Plätze setzt sich so lange niemand.
static func close_near(at: Vector3, gone: bool) -> void:
	for s in list:
		if Vector2((s["pos"] as Vector3).x - at.x, (s["pos"] as Vector3).z - at.z).length() < SEAT_SIDE + 0.25:
			if gone:
				s["taken"] = true
				s["gone"] = true
			elif s.has("gone"):
				s.erase("gone")
				s["taken"] = false


## Freier Platz, der am nächsten liegt (innerhalb `radius`), sonst leeres Dictionary. Nur auf demselben Stockwerk: Aus der U-Bahn-Station
## wollten sich sonst Leute auf die Bänke des Platzes darüber setzen und blieben stecken (Auftrag 63).
static func nearest_free(from: Vector3, radius: float) -> Dictionary:
	var best := {}
	var best_d := radius
	for s in list:
		if s["taken"] or s.has("gone") or absf((s["pos"] as Vector3).y - from.y) > 2.0:
			continue
		var d := Vector2((s["pos"] as Vector3).x - from.x, (s["pos"] as Vector3).z - from.z).length()
		if d < best_d:
			best_d = d
			best = s
	return best
