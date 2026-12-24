class_name LawnMap
extends RefCounted
## Wo liegt Rasen? Ein Raster aus `CELL` großen Feldern, beim Laden im Hintergrund aus den Bodennetzen gefüllt (Fläche „lawn“). Eine Abfrage kostet
## nur einen Blick ins Feld; `Sfx.surface_at` sucht dagegen alle Dreiecke einer Kachel ab (mehrere ms), das ist für vier Reifen zu langsam.

const CELL := 0.5

var _at := Vector2.ZERO
var _w := 0
var _h := 0
var _bits := PackedByteArray()
var _tris := PackedVector3Array()
var _task := -1


func setup(world: Node) -> void:
	var ground := world.get_node_or_null("Ground") as Node3D if world != null else null
	if ground == null:
		return
	for mi: MeshInstance3D in ground.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count() if mi.mesh != null else 0:
			var mat := mi.mesh.surface_get_material(s)
			if String(mi.mesh.call("surface_get_name", s)) != "lawn" and (mat == null or mat.resource_name != "lawn"):
				continue
			var a := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = mi.global_transform * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			if a[Mesh.ARRAY_INDEX] == null:
				_tris.append_array(v)
				continue
			for i: int in a[Mesh.ARRAY_INDEX]:
				_tris.append(v[i])
	if not _tris.is_empty():
		_task = WorkerThreadPool.add_task(_fill, false, "Rasen-Raster")


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task >= 0:
		PoolWait.on_delete(_task)


func _fill() -> void:
	var lo := Vector2(INF, INF)
	var hi := -lo
	for p in _tris:
		lo = lo.min(Vector2(p.x, p.z))
		hi = hi.max(Vector2(p.x, p.z))
	_at = lo
	var w := ceili((hi.x - lo.x) / CELL) + 1
	var bits := PackedByteArray()
	_h = ceili((hi.y - lo.y) / CELL) + 1
	bits.resize(w * _h)
	for t in range(0, _tris.size() - 2, 3):
		var a := (Vector2(_tris[t].x, _tris[t].z) - lo) / CELL
		var b := (Vector2(_tris[t + 1].x, _tris[t + 1].z) - lo) / CELL
		var c := (Vector2(_tris[t + 2].x, _tris[t + 2].z) - lo) / CELL
		if absf((b - a).cross(c - a)) < 0.001:
			continue
		for y in range(floori(minf(a.y, minf(b.y, c.y))), floori(maxf(a.y, maxf(b.y, c.y))) + 1):
			for x in range(floori(minf(a.x, minf(b.x, c.x))), floori(maxf(a.x, maxf(b.x, c.x))) + 1):
				if Geometry2D.point_is_inside_triangle(Vector2(x + 0.5, y + 0.5), a, b, c):
					bits[y * w + x] = 1
	_bits = bits
	_tris = PackedVector3Array()
	_w = w                                    # erst jetzt antwortet `has`


func has(p: Vector3) -> bool:
	if _w == 0 or p.y > 2.0 or p.y < -1.0:
		return false
	var x := floori((p.x - _at.x) / CELL)
	var y := floori((p.z - _at.y) / CELL)
	return x >= 0 and y >= 0 and x < _w and y < _h and _bits[y * _w + x] == 1
