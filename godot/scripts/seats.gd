class_name Seats
extends RefCounted
## Sitzplätze auf den Bänken der Welt (Plätze aus den Bank-Platzierungen in placement.json). Eine Bank hat zwei Plätze,
## die Figur schaut in Richtung der Vorderseite (lokal +Z der Bank; die Lehne steht bei −Z). Gemessen am Bankmodell:
## Sitzfläche 0,45 m über dem Standort, Sitztiefe von −0,32 bis +0,24 m.

const SEAT_TOP := 0.45
const SEAT_SIDE := 0.42             # Abstand der beiden Plätze von der Bankmitte (Bank ist 1,8 m lang)
const SEAT_DEPTH := -0.04

static var list: Array = []


## `placement` = placement.json, `curb` = Höhe des Gehwegs (WorldBuilder.CURB).
static func build(placement: Dictionary, curb: float) -> void:
	list.clear()
	for p in placement["props"]:
		if p["model"] != "bench":
			continue
		var phi: float = p["yaw"] + PI * 0.5
		var base := Vector3(p["x"], float(p.get("h", curb)) + 0.012, -float(p["y"]))
		var basis := Basis(Vector3.UP, phi)
		var front := basis * Vector3.BACK
		for side in [-1.0, 1.0]:
			var pos: Vector3 = base + basis * Vector3(SEAT_SIDE * side, SEAT_TOP, SEAT_DEPTH)
			list.append({"pos": pos, "front": front, "face": atan2(front.x, front.z), "taken": false})


## Freier Platz, der am nächsten liegt (innerhalb `radius`), sonst leeres Dictionary.
static func nearest_free(from: Vector3, radius: float) -> Dictionary:
	var best := {}
	var best_d := radius
	for s in list:
		if s["taken"]:
			continue
		var d := Vector2((s["pos"] as Vector3).x - from.x, (s["pos"] as Vector3).z - from.z).length()
		if d < best_d:
			best_d = d
			best = s
	return best
