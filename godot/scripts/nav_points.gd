class_name NavPoints
extends RefCounted
## Zufällige Punkte auf den Gehwegen, schnell (Leistung, 20.12.2026). `NavigationServer3D.map_get_random_point(map, 1, true)`
## geht bei jedem Aufruf alle Flächen des Netzes durch (gemessen rund 0,5 ms je Aufruf); Kunden, Straßenleute und Passanten
## rufen das beim Erscheinen bis zu 14-mal hintereinander, das gab Ruckler. Hier wird das Netz einmal in Dreiecke mit einer
## Summenliste der Flächen zerlegt; ein Punkt kostet dann eine Binärsuche.
## Der `PedManager` meldet sein Netz an (`setup`). Ohne Anmeldung (oder für eine andere Karte) fällt `random_point` auf den
## Navigationsserver zurück, das Ergebnis ist in beiden Fällen ein gleichverteilter Punkt auf dem Netz.

static var _map := RID()
static var _tris := PackedVector3Array()      # drei Ecken je Dreieck, in Weltkoordinaten
static var _cdf := PackedFloat32Array()       # aufsummierte Flächen
static var _total := 0.0
## Dreiecke nach Zellen (Auftrag 56): damit gibt es schnell einen Punkt in der Nähe, ohne über die ganze Karte zu würfeln.
const CELL := 32.0
static var _cells := {}                       # Vector2i -> {"tris": PackedInt32Array, "cdf": PackedFloat32Array, "total": float}


## Feines Raster für `closest` (Auftrag 56): je Zelle die Dreiecke, die sie berühren.
const FINE := 8.0
const CLOSEST_REACH := 3.0                    # so weit sucht `closest` selbst, weiter weg fragt es den Navigationsserver
static var _fine := {}                        # Vector2i -> PackedInt32Array


## Alle Flächen, auf denen jemand gehen kann (Gehweg, Übergänge, Fahrbahn, Gleise), im selben feinen Raster: für alle, die ein Ziel haben
## (`closest_any`). Schlendern, Kunden, Erscheinen bleiben auf dem Gehweg (`closest`, `random_point`).
static var _any_tris := PackedVector3Array()
static var _any_fine := {}
static var _walk_region := RID()              # Gehweg-Region: die Karte des Servers enthält auch Fahrbahn und Gleise


## Alle vier Netze anmelden (nach `setup`): `meshes` in Weltkoordinaten.
static func setup_any(meshes: Array[NavigationMesh], walk_region: RID) -> void:
	_walk_region = walk_region
	_any_tris = PackedVector3Array()
	_any_fine = {}
	for mesh in meshes:
		var verts := mesh.get_vertices()
		for i in mesh.get_polygon_count():
			var poly := mesh.get_polygon(i)
			for k in range(1, poly.size() - 1):
				var n := floori(_any_tris.size() / 3.0)
				_any_tris.append(verts[poly[0]])
				_any_tris.append(verts[poly[k]])
				_any_tris.append(verts[poly[k + 1]])
				_enter(_any_fine, n, verts[poly[0]], verts[poly[k]], verts[poly[k + 1]])


static func _enter(fine: Dictionary, i: int, a: Vector3, b: Vector3, c: Vector3) -> void:
	for fx in range(floori(minf(a.x, minf(b.x, c.x)) / FINE), floori(maxf(a.x, maxf(b.x, c.x)) / FINE) + 1):
		for fz in range(floori(minf(a.z, minf(b.z, c.z)) / FINE), floori(maxf(a.z, maxf(b.z, c.z)) / FINE) + 1):
			var fk := Vector2i(fx, fz)
			if not fine.has(fk):
				fine[fk] = PackedInt32Array()
			fine[fk].append(i)


## Netz anmelden: `mesh` ist das NavigationMesh der Region, `xf` ihre Lage in der Welt, `map` die Karte, zu der sie gehört.
static func setup(mesh: NavigationMesh, xf: Transform3D, map: RID) -> void:
	_tris = PackedVector3Array()
	_cdf = PackedFloat32Array()
	_cells = {}
	_fine = {}
	_total = 0.0
	_map = RID()
	if mesh == null:
		return
	var verts := mesh.get_vertices()
	for i in mesh.get_polygon_count():
		var poly := mesh.get_polygon(i)
		for k in range(1, poly.size() - 1):
			var a := xf * verts[poly[0]]
			var b := xf * verts[poly[k]]
			var c := xf * verts[poly[k + 1]]
			var area := (b - a).cross(c - a).length() * 0.5
			if area <= 1e-6:
				continue
			_tris.append(a)
			_tris.append(b)
			_tris.append(c)
			_total += area
			_cdf.append(_total)
	_cells = {}
	for i in _cdf.size():
		var m := (_tris[i * 3] + _tris[i * 3 + 1] + _tris[i * 3 + 2]) / 3.0
		var key := Vector2i(floori(m.x / CELL), floori(m.z / CELL))
		if not _cells.has(key):
			_cells[key] = {"tris": PackedInt32Array(), "cdf": PackedFloat32Array(), "total": 0.0}
		var c: Dictionary = _cells[key]
		c["total"] = float(c["total"]) + _cdf[i] - (_cdf[i - 1] if i > 0 else 0.0)
		c["tris"].append(i)
		c["cdf"].append(c["total"])
	_fine = {}
	for i in _cdf.size():
		var a := _tris[i * 3]
		var b := _tris[i * 3 + 1]
		var c := _tris[i * 3 + 2]
		_enter(_fine, i, a, b, c)
	if not _cdf.is_empty():
		_map = map


## Ist ein Netz für diese Karte angemeldet?
static func ready_for(map: RID) -> bool:
	return _map.is_valid() and map == _map and not _cdf.is_empty()


## Liegt `p` auf dem Gehweg-Netz?
static func on_walk(p: Vector3) -> bool:
	if _is_under(p):
		return true
	return _inside(_tris, _fine, p)


## Liegt `p` auf Fahrbahn, Übergang oder Gleis? (Häuser, Höfe und der Rand dazwischen gehören zu nichts davon.)
static func on_road(p: Vector3) -> bool:
	return not _is_under(p) and _inside(_any_tris, _any_fine, p) and not on_walk(p)


static func _inside(tris: PackedVector3Array, fine: Dictionary, p: Vector3) -> bool:
	var q := Vector2(p.x, p.z)
	for i in (fine.get(Vector2i(floori(p.x / FINE), floori(p.z / FINE)), PackedInt32Array()) as PackedInt32Array):
		if Geometry2D.point_is_inside_triangle(q, Vector2(tris[i * 3].x, tris[i * 3].z), Vector2(tris[i * 3 + 1].x, tris[i * 3 + 1].z), Vector2(tris[i * 3 + 2].x, tris[i * 3 + 2].z)):
			return true
	return false


## Wegenetz der U-Bahn-Station (Auftrag 62): eigene Dreiecke mit Höhe. Wer unten ist, sucht dort, nicht auf dem Gehweg über ihm.
static var _under_tris := PackedVector3Array()
static var _under_fine := {}


static func setup_under(mesh: NavigationMesh) -> void:
	_under_tris = PackedVector3Array()
	_under_fine = {}
	if mesh == null:
		return
	var v := mesh.get_vertices()
	for i in mesh.get_polygon_count():
		var poly := mesh.get_polygon(i)
		for k in range(1, poly.size() - 1):
			_enter(_under_fine, floori(_under_tris.size() / 3.0), v[poly[0]], v[poly[k]], v[poly[k + 1]])
			_under_tris.append_array([v[poly[0]], v[poly[k]], v[poly[k + 1]]])


## Der nächste Punkt auf dem Netz der Station (Höhe zählt doppelt, damit die Halle nicht den Bahnsteig darunter liefert).
static func under_point(p: Vector3) -> Vector3:
	var best := Vector3.INF
	var best_d := INF
	for r: int in [1, 3]:
		var cx := floori(p.x / FINE)
		var cz := floori(p.z / FINE)
		for fx in range(cx - r, cx + r + 1):
			for fz in range(cz - r, cz + r + 1):
				for i in (_under_fine.get(Vector2i(fx, fz), PackedInt32Array()) as PackedInt32Array):
					var q := Triangle.closest(p, _under_tris[i * 3], _under_tris[i * 3 + 1], _under_tris[i * 3 + 2])
					var d := Vector2(q.x - p.x, q.z - p.z).length_squared() + 4.0 * (q.y - p.y) * (q.y - p.y)
					if d < best_d:
						best_d = d
						best = q
		if best != Vector3.INF:
			break
	return best


static func _is_under(p: Vector3) -> bool:
	return p.y < WorldDepth.BELOW and not _under_tris.is_empty() and WorldDepth.over_station(p)


## Läden mit echtem Raum im Haus (Auftrag 62, Teil B): Wer dort drin ist, sucht dort. Je Raum {"xf", "inv", "rects", "hx", "z0", "z1"},
## meldet `ShopSystem` an. Ohne Raum im Haus (`RoomPlan.on()` falsch) steht dort niemand.
static var rooms: Array = []
static var rooms_owner := 0


static func room_point(p: Vector3) -> Vector3:
	for r: Dictionary in rooms:
		var o := (r["xf"] as Transform3D).origin
		if absf(p.x - o.x) > 10.0 or absf(p.z - o.z) > 10.0 or absf(p.y - o.y) > 2.5:
			continue
		var q := (r["inv"] as Transform3D) * p
		if absf(q.x) > float(r["hx"]) or q.z < float(r["z0"]) or q.z > float(r["z1"]):
			continue
		if r.has("plan") and q.z < float(r["z1"]) - 0.3 and not RoomPlan.contains(r["plan"], q.x, q.z, 0.1):
			continue                                  # Auftrag 67: der Laden ist kein Rechteck, daneben ist ein anderer
		var best := Vector2.INF
		for rect: Rect2 in r["rects"]:
			var c := Vector2(clampf(q.x, rect.position.x, rect.end.x), clampf(q.z, rect.position.y, rect.end.y))
			if c.distance_squared_to(Vector2(q.x, q.z)) < best.distance_squared_to(Vector2(q.x, q.z)):
				best = c
		return (r["xf"] as Transform3D) * Vector3(best.x, 0.0, best.y)
	return Vector3.INF


## Nächster Punkt eines Dreiecks in der Ebene, mit der Höhe des Dreiecks dort.
class Triangle:
	static func closest(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
		var q := Vector2(p.x, p.z)
		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(b.x, b.z)
		var c2 := Vector2(c.x, c.z)
		if not Geometry2D.point_is_inside_triangle(q, a2, b2, c2):
			var best := q
			var best_d := INF
			for e: Array in [[a2, b2], [b2, c2], [c2, a2]]:
				var s := Geometry2D.get_closest_point_to_segment(q, e[0], e[1])
				if s.distance_squared_to(q) < best_d:
					best_d = s.distance_squared_to(q)
					best = s
			q = best
		var n := (b - a).cross(c - a)
		return Vector3(q.x, a.y - (n.x * (q.x - a.x) + n.z * (q.y - a.z)) / n.y if absf(n.y) > 1e-6 else a.y, q.y)


## Gleichverteilter Punkt auf dem Netz (Ebene 1) der Karte `map`.
static func random_point(map: RID) -> Vector3:
	if not ready_for(map):
		return NavigationServer3D.map_get_random_point(map, 1, true)
	var t := randf() * _total
	return _in_triangle(mini(_cdf.bsearch(t), _cdf.size() - 1))


## Zufälliger Punkt auf dem Netz, `r0` bis `r1` Meter (in der Ebene) von `centre` entfernt (Auftrag 56). Findet sich keiner, kommt der
## nächste begehbare Punkt zu `centre` zurück.
static func random_point_near(map: RID, centre: Vector3, r0: float, r1: float) -> Vector3:
	if not ready_for(map):
		for _try in 40:
			var q := NavigationServer3D.map_get_random_point(map, 1, true)
			var dq := Vector2(q.x - centre.x, q.z - centre.z).length()
			if dq >= r0 and dq <= r1:
				return q
		return NavigationServer3D.map_get_closest_point(map, centre)
	var list: Array = []
	var sums := PackedFloat32Array()
	var sum := 0.0
	for cx in range(floori((centre.x - r1) / CELL), floori((centre.x + r1) / CELL) + 1):
		for cz in range(floori((centre.z - r1) / CELL), floori((centre.z + r1) / CELL) + 1):
			var key := Vector2i(cx, cz)
			if not _cells.has(key):
				continue
			var off := Vector2((float(cx) + 0.5) * CELL - centre.x, (float(cz) + 0.5) * CELL - centre.z).length()
			if off > r1 + CELL or off < r0 - CELL:
				continue
			list.append(_cells[key])
			sum += float(_cells[key]["total"])
			sums.append(sum)
	if list.is_empty():
		return _server_walk(map, centre)
	for _try in 40:
		var c: Dictionary = list[mini(sums.bsearch(randf() * sum), list.size() - 1)]
		var cdf: PackedFloat32Array = c["cdf"]
		var k := mini(cdf.bsearch(randf() * float(c["total"])), cdf.size() - 1)
		var p := _in_triangle((c["tris"] as PackedInt32Array)[k])
		var d := Vector2(p.x - centre.x, p.z - centre.z).length()
		if d >= r0 and d <= r1:
			return p
	return closest(map, centre)


## Der nächste Punkt auf dem Netz, wie `NavigationServer3D.map_get_closest_point`, aber schnell, wenn `p` auf dem Netz oder nahe daran
## liegt: Der Server geht bei jedem Aufruf alle Flächen der Karte durch (auf der großen Karte über 1 ms), hier sind es die paar Dreiecke
## der Nachbarschaft. Die Höhe von `p` zählt nicht mit (das Netz hat nur eine Ebene).
static func closest(map: RID, p: Vector3) -> Vector3:
	if _is_under(p):
		return under_point(p)
	if not rooms.is_empty():
		var in_shop := room_point(p)
		if in_shop != Vector3.INF:
			return in_shop
	if not ready_for(map):
		return NavigationServer3D.map_get_closest_point(map, p)
	var q := _near(_tris, _fine, p)
	return q if q != Vector3.INF else _server_walk(map, p)


## Wie `closest`, aber auch auf Fahrbahn, Übergängen und Gleisen: für alle, die ein Ziel haben (Polizei, Verfolger, Rettungsdienst).
static func closest_any(map: RID, p: Vector3) -> Vector3:
	if _is_under(p):
		return under_point(p)
	if not rooms.is_empty():
		var in_shop := room_point(p)
		if in_shop != Vector3.INF:
			return in_shop
	if not ready_for(map) or _any_fine.is_empty():
		return NavigationServer3D.map_get_closest_point(map, p)
	var q := _near(_any_tris, _any_fine, p)
	return q if q != Vector3.INF else NavigationServer3D.map_get_closest_point(map, p)


static func _server_walk(map: RID, p: Vector3) -> Vector3:
	return NavigationServer3D.region_get_closest_point(_walk_region, p) if _walk_region.is_valid() else NavigationServer3D.map_get_closest_point(map, p)


## Der nächste Punkt auf den Dreiecken im Umkreis von `CLOSEST_REACH`, sonst `Vector3.INF`.
static func _near(tris: PackedVector3Array, fine: Dictionary, p: Vector3) -> Vector3:
	var q := Vector2(p.x, p.z)
	var best := Vector3.INF
	var best_d := CLOSEST_REACH * CLOSEST_REACH
	var home := Vector2i(floori(p.x / FINE), floori(p.z / FINE))
	for i in (fine.get(home, PackedInt32Array()) as PackedInt32Array):
		var a := tris[i * 3]
		var b := tris[i * 3 + 1]
		var c := tris[i * 3 + 2]
		if Geometry2D.point_is_inside_triangle(q, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)):
			return Vector3(p.x, a.y, p.z)
	for fx in range(floori((p.x - CLOSEST_REACH) / FINE), floori((p.x + CLOSEST_REACH) / FINE) + 1):
		for fz in range(floori((p.z - CLOSEST_REACH) / FINE), floori((p.z + CLOSEST_REACH) / FINE) + 1):
			for i in (fine.get(Vector2i(fx, fz), PackedInt32Array()) as PackedInt32Array):
				for k in 3:
					var a := tris[i * 3 + k]
					var b := tris[i * 3 + (k + 1) % 3]
					var s := Geometry2D.get_closest_point_to_segment(q, Vector2(a.x, a.z), Vector2(b.x, b.z))
					var d := s.distance_squared_to(q)
					if d < best_d:
						best_d = d
						best = Vector3(s.x, a.y, s.y)
	return best


static func _in_triangle(i: int) -> Vector3:
	var a := _tris[i * 3]
	var b := _tris[i * 3 + 1]
	var c := _tris[i * 3 + 2]
	var r1 := sqrt(randf())
	var r2 := randf()
	return a * (1.0 - r1) + b * (r1 * (1.0 - r2)) + c * (r1 * r2)


## Netz vergessen (Prüfskripte, Neustart der Welt).
static func clear() -> void:
	_map = RID()
	_tris = PackedVector3Array()
	_cdf = PackedFloat32Array()
	_cells = {}
	_fine = {}
	_total = 0.0
	_any_tris = PackedVector3Array()
	_any_fine = {}
	_walk_region = RID()
