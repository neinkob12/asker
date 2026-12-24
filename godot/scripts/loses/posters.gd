class_name Posters
extends Node3D
## Plakate an Kästen, Masten und Wänden abreißen (Auftrag 69): E reißt den Bogen herunter, die Fetzen segeln davon, Kleister und Papierreste
## bleiben kleben. Die Plakate selbst gehören dem Kleinleben (`FindsChunks`, Liste `pasted`), abgerissen fehlen sie für den Rest des Tages.

const B := preload("res://scripts/loses/loses_balance.gd")
const REST := {"color": Color(0.8, 0.78, 0.72, 0.85), "core": Color(0.62, 0.58, 0.5), "cell": [7], "size": 0.55, "gloss": 0.12, "run": 0.0, "time": 900.0}

var torn := 0
var _sys: Node
var _aim := {}                           # {cell, item, pos, normal}


func setup(sys: Node) -> void:
	_sys = sys
	add_to_group("loose_reach")


func _chunks() -> Object:
	var systems: Variant = _sys.get("game").get("systems")
	var finds: Variant = (systems as Dictionary).get("finds") if systems is Dictionary else null
	return finds.get("chunks") if finds != null else null


## Das Plakat, auf das jemand schaut: {} oder {cell, item, pos, normal}.
func aimed(eye: Vector3, dir: Vector3) -> Dictionary:
	var ch := _chunks()
	if ch == null:
		return {}
	var best := {}
	var near := B.POSTER_REACH
	for c: Vector2i in ch.get("cells"):
		var e: Dictionary = ch.get("cells")[c]
		if absf((e["origin"] as Vector3).x - eye.x) > 40.0 or absf((e["origin"] as Vector3).z - eye.z) > 40.0:
			continue
		for m: Dictionary in e.get("pasted", []):
			if bool(m["gone"]):
				continue
			var xf: Transform3D = m["xf"]
			if absf(xf.origin.x - eye.x) > 3.0 or absf(xf.origin.z - eye.z) > 3.0:
				continue
			var n := xf.basis.z.normalized()
			var facing := dir.dot(n)
			if absf(facing) < 0.12:
				continue
			var t := (xf.origin - eye).dot(n) / facing
			if t < 0.0 or t > near:
				continue
			var at := xf.affine_inverse() * (eye + dir * t)      # im Maß des Plakats, 0,60 × 0,84 m
			if absf(at.x) < 0.33 and absf(at.y) < 0.46:
				near = t
				best = {"cell": c, "item": m, "pos": xf.origin, "normal": n if facing < 0.0 else -n, "scale": xf.basis.x.length()}
	return best


func reach_hint(eye: Vector3, dir: Vector3) -> String:
	_aim = aimed(eye, dir)
	return "E  Plakat abreißen" if not _aim.is_empty() else ""


func reach() -> bool:
	if _aim.is_empty():
		return false
	tear(_aim)
	_aim = {}
	return true


func tear(a: Dictionary) -> void:
	var ch := _chunks()
	if ch == null or bool(a["item"]["gone"]):
		return
	ch.call("hide_item", a["cell"], a["item"])
	torn += 1
	var pos: Vector3 = a["pos"]
	var n: Vector3 = a["normal"]
	(_sys.get("audio") as LosesAudio).play_at("rip", pos)
	_sys.call("scatter", "fetzen", pos + n * 0.18, n * 1.5 + Vector3(0, 0.5, 0), 3, 0.9)
	if Splats.current != null:
		var row := REST.duplicate()
		row["size"] = 0.62 * float(a["scale"]) + 0.12
		Splats.current.put("kleister", pos + n * 0.004, n, row["color"], row["core"], null, row)
	get_node("/root/Events").call("send", "poster_torn", {"pos": pos, "count": torn})


func clear() -> void:
	_aim = {}
