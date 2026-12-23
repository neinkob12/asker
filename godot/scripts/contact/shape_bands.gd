class_name ShapeBands
extends RefCounted
## Der gezeichnete Umriss eines Netzes in Höhenbändern (Auftrag 66, docs/kontakt.md): je Band eine gewölbte Linie in der Draufsicht (x, z).
## Daraus lesen Fahrzeuge (`CarOutline`), Räder und lose Dinge (`ContactShape`), ob sie sich wirklich berühren. Alles rein, ohne Szenenbaum.

const EPS := 0.0005


## Bänder [{y0, y1, hull: PackedVector2Array}] aus Dreiecken (je drei Ecken). `cuts`: Höhen der Grenzen, aufsteigend.
static func of_triangles(tris: PackedVector3Array, cuts: PackedFloat32Array) -> Array:
	var pts: Array = []
	for i in cuts.size() - 1:
		pts.append(PackedVector2Array())
	for t in range(0, tris.size() - 2, 3):
		var a := tris[t]
		var b := tris[t + 1]
		var c := tris[t + 2]
		var lo := minf(a.y, minf(b.y, c.y))
		var hi := maxf(a.y, maxf(b.y, c.y))
		for i in cuts.size() - 1:
			var y0 := cuts[i]
			var y1 := cuts[i + 1]
			if hi < y0 or lo > y1:
				continue
			var out: PackedVector2Array = pts[i]
			for v: Vector3 in [a, b, c]:
				if v.y >= y0 and v.y <= y1:
					out.append(Vector2(v.x, v.z))
			for e: Array in [[a, b], [b, c], [c, a]]:
				var p: Vector3 = e[0]
				var q: Vector3 = e[1]
				for h: float in [y0, y1]:
					if (p.y < h) != (q.y < h):
						var m := p.lerp(q, (h - p.y) / (q.y - p.y))
						out.append(Vector2(m.x, m.z))
			pts[i] = out
	var bands: Array = []
	for i in pts.size():
		var h := hull(pts[i])
		if h.size() >= 3:
			bands.append({"y0": cuts[i], "y1": cuts[i + 1], "hull": h})
	return bands


## Gewölbte Hülle ohne den doppelten Endpunkt.
static func hull(p: PackedVector2Array) -> PackedVector2Array:
	if p.size() < 3:
		return p
	var h := Geometry2D.convex_hull(p)
	if h.size() > 1 and h[0].distance_squared_to(h[-1]) < 1e-10:
		h.remove_at(h.size() - 1)
	return h


## Lässt Ecken weg, die kaum etwas ausmachen (höchstens `tol` m nach innen), bis `most` übrig sind.
static func simplify(h: PackedVector2Array, tol: float, most: int) -> PackedVector2Array:
	var out := h.duplicate()
	while out.size() > 4:
		var best := -1
		var least := INF
		for i in out.size():
			var a := out[(i + out.size() - 1) % out.size()]
			var b := out[(i + 1) % out.size()]
			var d := out[i].distance_to(Geometry2D.get_closest_point_to_segment(out[i], a, b))
			if d < least:
				least = d
				best = i
		if least > tol and out.size() <= most:
			break
		out.remove_at(best)
	return out


## Trennung zweier gewölbter Umrisse: [Abstand, Normale von `a` nach `b`]. Unter 0 überlappen sie. Über 0 ist es eine untere Schranke
## (Ecke gegen Ecke ist etwas weiter weg), das Vorzeichen stimmt immer.
static func separation(a: PackedVector2Array, b: PackedVector2Array) -> Array:
	var best := -INF
	var normal := Vector2.RIGHT
	for turn in 2:
		var p := a if turn == 0 else b
		var q := b if turn == 0 else a
		var mid := center(p)
		for i in p.size():
			var e := p[(i + 1) % p.size()] - p[i]
			if e.length_squared() < 1e-10:
				continue
			var n := e.orthogonal().normalized()
			if n.dot(p[i] - mid) < 0.0:
				n = -n
			var top := n.dot(p[i])
			var low := INF
			for v in q:
				low = minf(low, n.dot(v))
			if low - top > best:
				best = low - top
				normal = n if turn == 0 else -n
	return [best, normal]


static func center(p: PackedVector2Array) -> Vector2:
	var s := Vector2.ZERO
	for v in p:
		s += v
	return s / maxf(p.size(), 1.0)


## Genauer Abstand zweier Umrisse in der Draufsicht (für Messungen), 0 bei Überlappung.
static func distance(a: PackedVector2Array, b: PackedVector2Array) -> float:
	if separation(a, b)[0] <= 0.0:
		return 0.0
	var best := INF
	for i in a.size():
		for k in b.size():
			var q := Geometry2D.get_closest_points_between_segments(a[i], a[(i + 1) % a.size()], b[k], b[(k + 1) % b.size()])
			best = minf(best, q[0].distance_to(q[1]))
	return best
