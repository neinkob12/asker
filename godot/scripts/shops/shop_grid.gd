class_name ShopGrid
extends RefCounted
## Wegesuche im Innenraum (Auftrag 55): Im Raum gibt es kein Navigationsnetz. Dieses Raster (Zellen von `GRID_CELL` m) wird beim
## ersten Gebrauch aus Körpern der Ebene 1 gebaut (Möbel, Wände, Theke) und liefert Wegpunkte für `Pedestrian.walk_path`:
## damit läuft der Verkäufer um die Theke herum und Kunden stoßen nicht an Regale. Die Zellen sind Raumkoordinaten (Mitte 0, 0).

var _astar := AStarGrid2D.new()
var _origin := Vector2.ZERO               # Raumkoordinate der Zelle (0, 0)
var _built := false
var _w := 0.0
var _d := 0.0
var xf := Transform3D.IDENTITY            # Raum → Welt
var outline := PackedVector2Array()       # Grundriss (Raumkoordinaten x, z): Was außerhalb liegt, ist gesperrt. Leer = Rechteck


func _init(w: float, d: float, room_xf := Transform3D(Basis.IDENTITY, ShopBalance.ROOM_ORIGIN)) -> void:
	_w = w
	_d = d
	xf = room_xf


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(int(floor((p.x - _origin.x) / ShopBalance.GRID_CELL)), int(floor((p.z - _origin.y) / ShopBalance.GRID_CELL)))


func _center(c: Vector2i) -> Vector3:
	return Vector3(_origin.x + (float(c.x) + 0.5) * ShopBalance.GRID_CELL, 0.0, _origin.y + (float(c.y) + 0.5) * ShopBalance.GRID_CELL)


## Baut das Raster (einmal). `space` ist der Physikraum, `room_origin` die Weltlage der Raummitte.
func build(space: PhysicsDirectSpaceState3D) -> void:
	if _built:
		return
	_built = true
	_origin = Vector2(-_w / 2.0, -_d / 2.0)
	var nx := int(ceil(_w / ShopBalance.GRID_CELL))
	var nz := int(ceil(_d / ShopBalance.GRID_CELL))
	_astar.region = Rect2i(0, 0, nx, nz)
	_astar.cell_size = Vector2.ONE
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()
	var box := BoxShape3D.new()
	box.size = Vector3(ShopBalance.GRID_BODY, 1.1, ShopBalance.GRID_BODY)
	for x in nx:
		for z in nz:
			var c := Vector2i(x, z)
			var p := _center(c)
			if not outline.is_empty() and not Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), outline):
				_astar.set_point_solid(c, true)
				continue
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = box
			q.transform = xf * Transform3D(Basis(), Vector3(p.x, 0.95, p.z))
			q.collision_mask = 1
			if not space.intersect_shape(q, 1).is_empty():
				_astar.set_point_solid(c, true)


func _nearest_free(c: Vector2i) -> Vector2i:
	var r := _astar.region
	c = Vector2i(clampi(c.x, 0, r.size.x - 1), clampi(c.y, 0, r.size.y - 1))
	if not _astar.is_point_solid(c):
		return c
	for ring in range(1, 6):
		for dx in range(-ring, ring + 1):
			for dz in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dz)) != ring:
					continue
				var n := Vector2i(c.x + dx, c.y + dz)
				if r.has_point(n) and not _astar.is_point_solid(n):
					return n
	return c


## Nächste freie Stelle zu `p` (Raumkoordinaten, y bleibt); `p` selbst, wenn rundum nichts frei ist. Für Figuren, die aus einem Stuhl
## aufstehen und sonst in der Wand oder im Möbel stünden.
func free_near(space: PhysicsDirectSpaceState3D, p: Vector3) -> Vector3:
	build(space)
	var c := _nearest_free(_cell(p))
	if _astar.is_point_solid(c):
		return p
	var q := _center(c)
	return Vector3(q.x, p.y, q.z)


## Weg von `a` nach `b` (Raumkoordinaten) als Weltpunkte in der Welthöhe `y`; leer, wenn keiner da ist. Das Ende ist `b` selbst.
## `around` (Raumkoordinaten): jemand, um den der Weg einen Bogen macht, solange es einen anderen gibt (der Spieler, wenn Kunden fliehen).
func path(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, y: float, around := Vector3.INF) -> PackedVector3Array:
	build(space)
	_weigh(around, 40.0)
	var out := _find(a, b, y)
	_weigh(around, 1.0)
	return out


func _weigh(around: Vector3, weight: float) -> void:
	if not around.is_finite():
		return
	var mid := _cell(around)
	var n := int(ceil(ShopBalance.GRID_AROUND / ShopBalance.GRID_CELL))
	for dx in range(-n, n + 1):
		for dz in range(-n, n + 1):
			var c := Vector2i(mid.x + dx, mid.y + dz)
			if _astar.region.has_point(c) and Vector2(dx, dz).length() * ShopBalance.GRID_CELL <= ShopBalance.GRID_AROUND:
				_astar.set_point_weight_scale(c, weight)


func _find(a: Vector3, b: Vector3, y: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	# Wo einer steht oder hin will, ist frei (auch wenn die Möbel dicht stehen): die Zellen rundum öffnen wir kurz.
	var opened: Array = []
	for end in [_cell(a), _cell(b)]:
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var n := Vector2i(end.x + dx, end.y + dz)
				if _astar.region.has_point(n) and _astar.is_point_solid(n):
					_astar.set_point_solid(n, false)
					opened.append(n)
	var from := _nearest_free(_cell(a))
	var to := _nearest_free(_cell(b))
	var ids := _astar.get_id_path(from, to)
	for n in opened:
		_astar.set_point_solid(n, true)
	if ids.is_empty():
		return out
	for i in range(1, ids.size()):
		var p := _center(ids[i])
		out.append(_at(p, y))
	out.append(_at(b, y))
	return out


func _at(p: Vector3, y: float) -> Vector3:
	var q := xf * p
	return Vector3(q.x, y, q.z)
