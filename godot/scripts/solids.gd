class_name Solids
extends RefCounted
## Feste Körper aus Grundrissen: Jeder Grundriss wird in konvexe Stücke zerlegt, jedes Stück ein Prisma (konvexe Form).
## Gegen die Wandfläche allein (Dreiecksnetz, nur Vorderseiten) kann die Kapsel des Spielers an Ecken durchrutschen
## (tools/check_collision.gd: 14 % der Proben an Ecken); ein konvexer Körper hält sie sicher auf.


## Ein StaticBody3D mit einem Prisma je konvexem Stück. `rings`: flache Listen (x, y, x, y …) in Daten-Koordinaten
## (x nach Osten, y nach Norden; Godot-Lage x, z = -y). Boden bei y0, Oberkante bei y0 + height.
static func prisms(rings: Array, y0: float, height: float, body_name: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = 1
	body.collision_mask = 0
	for flat in rings:
		var pts := PackedVector2Array()
		for i in range(0, flat.size(), 2):
			pts.append(Vector2(flat[i], -flat[i + 1]))
		if pts.size() < 3 or absf(_area(pts)) < 0.05:
			continue
		pts = _clean(pts)
		if pts.size() < 3:
			continue
		if _area(pts) < 0.0:
			pts.reverse()
		var pieces: Array = Geometry2D.decompose_polygon_in_convex(pts)
		# Die Stücke müssen den Umriss ganz füllen; sonst (leer, Teilergebnis) in Dreiecke zerlegen.
		var covered := 0.0
		for pc in pieces:
			covered += absf(_area(pc))
		if pieces.is_empty() or absf(covered - _area(pts)) > 0.02 * _area(pts) + 0.01:
			pieces.clear()
			var tri := Geometry2D.triangulate_polygon(pts)
			for k in range(0, tri.size(), 3):
				var t := PackedVector2Array([pts[tri[k]], pts[tri[k + 1]], pts[tri[k + 2]]])
				if absf(_area(t)) > 0.005:
					pieces.append(t)
		for piece in pieces:
			var poly: PackedVector2Array = piece
			if poly.size() < 3:
				continue
			var v := PackedVector3Array()
			for p in poly:
				v.append(Vector3(p.x, y0, p.y))
				v.append(Vector3(p.x, y0 + height, p.y))
			var shape := ConvexPolygonShape3D.new()
			shape.points = v
			var cs := CollisionShape3D.new()
			cs.shape = shape
			body.add_child(cs)
	return body


static func _area(pts: PackedVector2Array) -> float:
	var a := 0.0
	for i in pts.size():
		var p := pts[i]
		var q := pts[(i + 1) % pts.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5


## Doppelte und auf einer Geraden liegende Punkte weglassen (daran scheitert die Zerlegung in konvexe Stücke).
static func _clean(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		if out.is_empty() or out[out.size() - 1].distance_to(p) > 0.02:
			out.append(p)
	if out.size() > 1 and out[0].distance_to(out[out.size() - 1]) <= 0.02:
		out.remove_at(out.size() - 1)
	var changed := true
	while changed and out.size() > 3:
		changed = false
		for i in out.size():
			var a := out[(i + out.size() - 1) % out.size()]
			var b := out[i]
			var c := out[(i + 1) % out.size()]
			if absf((b - a).cross(c - b)) < 0.002 * maxf((c - a).length(), 0.1):
				out.remove_at(i)
				changed = true
				break
	return out
