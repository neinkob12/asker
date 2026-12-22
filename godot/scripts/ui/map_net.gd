class_name MapNet
extends RefCounted
## Straßennamen und Wegsuche für Karte und Anzeige (Auftrag 56, Strang hud), aus `data/map_net.json` (`tools/build_map_vector.py`).
## Punkte sind Vector2 (Welt-x, Welt-z). Zwei Netze: zu Fuß (alles, Straßen und Wege) und im Fahrzeug (nur Fahrbahnen; Einbahnstraßen
## beachtet die Linie nicht). Gerechnet wird mit `AStar2D`.

const PATH := "res://data/map_net.json"
const CELL := 40.0
const JOIN := 45.0                       # weiter weg vom Netz als das: die Linie beginnt trotzdem am nächsten Punkt

static var _shared: MapNet

var ok := false
var names: Array = []
var labels: Array = []                   # [Name, x, z, Winkel in Grad, Rang der Straße, Länge in m]
var points := PackedVector2Array()
var edges := PackedInt32Array()          # je Kante: a, b, Klasse, Name (−1 ohne)
var drive_classes := 5
var walk := AStar2D.new()
var drive := AStar2D.new()
var _grid := {}                          # Zelle -> PackedInt32Array (Kanten)


static func shared() -> MapNet:
	if _shared == null:
		_shared = MapNet.new()
		_shared._load()
	return _shared


func _load() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not (d is Dictionary):
		return
	names = d["names"]
	labels = d["labels"]
	drive_classes = int(d["drive"])
	var raw: Array = d["points"]
	for i in range(0, raw.size(), 2):
		points.append(Vector2(float(raw[i]), float(raw[i + 1])))
	for v in d["edges"]:
		edges.append(int(v))
	for i in points.size():
		walk.add_point(i, points[i])
	for e in range(0, edges.size(), 4):
		var a := edges[e]
		var b := edges[e + 1]
		walk.connect_points(a, b)
		if edges[e + 2] < drive_classes:
			for p in [a, b]:
				if not drive.has_point(p):
					drive.add_point(p, points[p])
			drive.connect_points(a, b)
		var n := maxi(1, ceili(points[a].distance_to(points[b]) / (CELL * 0.5)))
		for k in n + 1:
			var c := Vector2i((points[a].lerp(points[b], float(k) / n) / CELL).floor())
			if not _grid.has(c):
				_grid[c] = PackedInt32Array()
			var list: PackedInt32Array = _grid[c]
			if not list.has(e):
				list.append(e)
				_grid[c] = list
	ok = points.size() > 1


## Die nächste Kante zu `p`: {edge, point, dist, name} oder {}. `named` = nur Straßen mit Namen, `road` = nur Fahrbahnen.
func nearest(p: Vector2, named := false, road := false, max_dist := 80.0) -> Dictionary:
	var c := Vector2i((p / CELL).floor())
	var best := {}
	var best_d := max_dist
	for ring in ceili(max_dist / CELL) + 1:
		if not best.is_empty() and best_d < (ring - 1) * CELL:
			break
		for x in range(c.x - ring, c.x + ring + 1):
			for y in range(c.y - ring, c.y + ring + 1):
				if maxi(absi(x - c.x), absi(y - c.y)) != ring or not _grid.has(Vector2i(x, y)):
					continue
				for e in (_grid[Vector2i(x, y)] as PackedInt32Array):
					if (named and edges[e + 3] < 0) or (road and edges[e + 2] >= drive_classes):
						continue
					var q := Geometry2D.get_closest_point_to_segment(p, points[edges[e]], points[edges[e + 1]])
					var d := q.distance_to(p)
					if d < best_d:
						best_d = d
						best = {"edge": e, "point": q, "dist": d, "name": String(names[edges[e + 3]]) if edges[e + 3] >= 0 else ""}
	return best


func street_at(p: Vector2) -> String:
	return String(nearest(p, true).get("name", ""))


## Weg von `from` nach `to` als Linienzug, erster Punkt auf dem Netz neben `from`, letzter bei `to`. Leer ohne Verbindung.
func route(from: Vector2, to: Vector2, by_car := false) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not ok or not from.is_finite() or not to.is_finite():
		return out
	var a := nearest(from, false, by_car, 400.0)
	var b := nearest(to, false, by_car, 400.0)
	if a.is_empty() or b.is_empty():
		return out
	var pa: Vector2 = a["point"]
	var pb: Vector2 = b["point"]
	if a["edge"] == b["edge"]:
		out = PackedVector2Array([pa, pb])
	else:
		var star := drive if by_car else walk
		var best := INF
		for s in 2:
			var na := edges[int(a["edge"]) + s]
			for t in 2:
				var nb := edges[int(b["edge"]) + t]
				var way := star.get_point_path(na, nb)
				if way.is_empty():
					continue
				var total := pa.distance_to(way[0]) + pb.distance_to(way[way.size() - 1])
				for i in way.size() - 1:
					total += way[i].distance_to(way[i + 1])
				if total < best:
					best = total
					out = PackedVector2Array([pa])
					out.append_array(way)
					out.append(pb)
		if out.is_empty():
			return route(from, to, false) if by_car else out       # Insel im Fahrnetz (Hof, Fußgängerzone): der Fußweg hilft weiter
	if out.size() > 0 and to.distance_to(out[out.size() - 1]) > 1.0:
		out.append(to)
	return out


static func length_of(line: PackedVector2Array) -> float:
	var s := 0.0
	for i in line.size() - 1:
		s += line[i].distance_to(line[i + 1])
	return s


## Der Rest des Weges ab der Stelle, die `p` am nächsten liegt: {line, off} (`off` = Abstand von der Linie in Metern).
static func trim(line: PackedVector2Array, p: Vector2) -> Dictionary:
	var best := INF
	var at := 0
	var q := p
	for i in line.size() - 1:
		var c := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
		var d := c.distance_to(p)
		if d < best - 0.01:
			best = d
			at = i
			q = c
	var out := PackedVector2Array([q])
	out.append_array(line.slice(at + 1))
	return {"line": out, "off": best}
