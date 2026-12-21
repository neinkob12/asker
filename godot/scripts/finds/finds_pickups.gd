class_name FindsPickups
extends Node3D
## Fundsachen (Auftrag 56): Münzen, Scheine, Pfand, Stummel, Feuerzeug, Geldbörse. Die Orte kommen aus `FindsPlan` (fest aus Zelle
## und Tag); hier werden nur die nächsten gezeigt (eigene Netze, höchstens `SHOW_MAX`), mit kleinem Glitzern aus der Nähe.
## Münzen gehen beim Drüberlaufen mit, alles andere mit E. Was heute schon eingesammelt ist, steht in `taken`.

signal picked(find: Dictionary)

const B := preload("res://scripts/finds/finds_balance.gd")
const M := preload("res://scripts/finds/finds_models.gd")

var chunks: FindsChunks
var taken := {}                          # "x:z:i" -> true (heute)
var shown := {}                          # id -> MeshInstance3D
var extra: Array = []                    # Funde aus dem Testmenü (nicht im Spielstand)
var _extra_n := 0


func setup(c: FindsChunks) -> void:
	chunks = c


## Alle Funde in den geladenen Zellen, die noch daliegen: [id, Fund].
func available() -> Array:
	var out: Array = []
	for c in chunks.cells:
		if int(chunks.cells[c]["day"]) != chunks.day:
			continue
		var list: Array = chunks.cells[c]["loot"]
		for i in list.size():
			var id := "%d:%d:%d" % [c.x, c.y, i]
			if not taken.has(id):
				out.append([id, list[i]])
	for e in extra:
		if not taken.has(e[0]):
			out.append(e)
	return out


func refresh(at: Vector3) -> void:
	var near: Array = []
	for e in available():
		var d := PhysProps._flat_d2(at, e[1]["pos"])
		if d < B.SHOW_RADIUS * B.SHOW_RADIUS:
			near.append([d, e])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var keep := {}
	for i in mini(near.size(), B.SHOW_MAX):
		var id: String = near[i][1][0]
		keep[id] = true
		if not shown.has(id):
			shown[id] = _make(near[i][1][1])
		(shown[id].get_node("Glitzern") as Node3D).visible = float(near[i][0]) < 56.0
	for id in shown.keys():
		if not keep.has(id):
			(shown[id] as Node).queue_free()
			shown.erase(id)


func _make(f: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = M.mesh_of(f["model"])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = B.COINS_VIEW if f["kind"] == "coin" else B.SHOW_RADIUS
	add_child(mi)
	mi.position = f["pos"]
	mi.rotation.y = f["yaw"]
	var g := MeshInstance3D.new()
	g.name = "Glitzern"
	g.mesh = M.mesh_of("glint")
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.position.y = (M.parts[f["model"]]["aabb"] as AABB).size.y * 0.9 + 0.03
	mi.add_child(g)
	return mi


## Das Fundstück, auf das der Spieler schaut (oder direkt vor den Füßen): [id, Fund] oder [].
func looked_at(cam: Camera3D) -> Array:
	var fwd := -cam.global_transform.basis.z
	var best: Array = []
	var best_s := 0.0
	for id in shown:
		var f: Dictionary = find(id)
		if f.is_empty():
			continue
		var to: Vector3 = f["pos"] + Vector3(0, 0.05, 0) - cam.global_position
		var d := to.length()
		var dot := fwd.dot(to / maxf(d, 0.01))
		if d > B.PICK_RANGE + 0.5 or Vector2(to.x, to.z).length() > B.PICK_RANGE or dot < 0.72:
			continue
		var s := dot - d * 0.04
		if best.is_empty() or s > best_s:
			best_s = s
			best = [id, f]
	return best


## Münzen, über die man läuft.
func underfoot(at: Vector3) -> Array:
	var out: Array = []
	for id in shown:
		var f := find(id)
		if not f.is_empty() and f["kind"] == "coin" and PhysProps._flat_d2(at, f["pos"]) < B.COIN_RANGE * B.COIN_RANGE and absf(at.y - (f["pos"] as Vector3).y) < 1.0:
			out.append([id, f])
	return out


func find(id: String) -> Dictionary:
	if taken.has(id):
		return {}
	if id.begins_with("x"):
		for e in extra:
			if e[0] == id:
				return e[1]
		return {}
	var p := id.split(":")
	var c := Vector2i(int(p[0]), int(p[1]))
	if not chunks.cells.has(c) or int(p[2]) >= (chunks.cells[c]["loot"] as Array).size():
		return {}
	return chunks.cells[c]["loot"][int(p[2])]


func pick(id: String) -> bool:
	var f := find(id)
	if f.is_empty():
		return false
	taken[id] = true
	if shown.has(id):
		(shown[id] as Node).queue_free()
		shown.erase(id)
	picked.emit(f)
	return true


## Testmenü und Prüfungen: ein Fund genau hier.
func add_extra(kind: String, model: String, cent: int, pos: Vector3) -> String:
	_extra_n += 1
	var id := "x%d" % _extra_n
	extra.append([id, {"kind": kind, "model": model, "cent": cent, "pos": pos, "yaw": randf() * TAU}])
	return id


func clear() -> void:
	for id in shown:
		(shown[id] as Node).queue_free()
	shown.clear()
	extra.clear()
