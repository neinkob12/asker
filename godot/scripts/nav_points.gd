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


## Netz anmelden: `mesh` ist das NavigationMesh der Region, `xf` ihre Lage in der Welt, `map` die Karte, zu der sie gehört.
static func setup(mesh: NavigationMesh, xf: Transform3D, map: RID) -> void:
	_tris = PackedVector3Array()
	_cdf = PackedFloat32Array()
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
	if not _cdf.is_empty():
		_map = map


## Ist ein Netz für diese Karte angemeldet?
static func ready_for(map: RID) -> bool:
	return _map.is_valid() and map == _map and not _cdf.is_empty()


## Gleichverteilter Punkt auf dem Netz (Ebene 1) der Karte `map`.
static func random_point(map: RID) -> Vector3:
	if not ready_for(map):
		return NavigationServer3D.map_get_random_point(map, 1, true)
	var t := randf() * _total
	var i := mini(_cdf.bsearch(t), _cdf.size() - 1)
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
	_total = 0.0
