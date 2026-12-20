class_name ModelKit
extends RefCounted
## Baukasten für kleine Modelle aus dem Code (Waffen, Hände): sammelt Dreiecke mit Normalen und Eckfarben und macht daraus
## ein einziges `ArrayMesh` (ein Mesh, ein Aufruf zum Zeichnen). Farbe: `rgb` ist die Farbe, `a` die Materialart
## (`POLY`, `WOOD`, `METAL`) – das liest `hand_gun.gdshader`; bei der Haut (`hand_skin.gdshader`) ist `a` die Nagelmaske.
## Formen: `box` (mit Fase, die Kanten werden heller), `cyl` (Zylinder oder Kegelstumpf), `lathe` (Drehkörper aus einem
## Profil), `tube` (Rohr entlang Z aus Querschnitten, für Finger und Arm), `prism` (Platte aus einem Umriss, für Klingen).
## Alle Dreiecke laufen durch `_emit`: Die Umlaufrichtung wird an der Normale ausgerichtet (Godot: Vorderseite im Uhrzeigersinn).

const POLY := 0.0
const WOOD := 0.5
const METAL := 1.0

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
var idx := PackedInt32Array()
## So viel heller wird die Fase gegenüber der Fläche (Kanten fangen das Licht).
var bevel_light := 0.14
## Grobe Formen des Modells für den Griff-Rechner (`HandGrip`): Quader `{"k": "box", "xf": Transform3D, "h": halbe Maße}` und
## Stäbe `{"k": "rod", "a": Vector3, "b": Vector3, "ra": float, "rb": float}` (Zylinder oder Kegelstumpf). `box`, `cyl` und
## `lathe` tragen sich von selbst ein; die Finger schließen sich später um genau diese Formen.
var shapes: Array = []


func tri_count() -> int:
	return floori(idx.size() / 3.0)


func is_empty() -> bool:
	return idx.is_empty()


func _push(p: Vector3, n: Vector3, c: Color) -> int:
	verts.append(p)
	norms.append(n)
	cols.append(c)
	return verts.size() - 1


## Ein Dreieck aus vorhandenen Ecken; die Reihenfolge wird so gedreht, dass die Vorderseite zur Normalen zeigt.
func _emit(a: int, b: int, c: int) -> void:
	var g := (verts[b] - verts[a]).cross(verts[c] - verts[a])
	if g.length_squared() < 1e-14:
		return
	var n := norms[a] + norms[b] + norms[c]
	if g.dot(n) > 0.0:
		idx.append_array([a, c, b])
	else:
		idx.append_array([a, b, c])


## Ein ebenes Viereck mit fester Normale.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	var ia := _push(a, n, col)
	var ib := _push(b, n, col)
	var ic := _push(c, n, col)
	var id := _push(d, n, col)
	_emit(ia, ib, ic)
	_emit(ia, ic, id)


func tri_flat(a: Vector3, b: Vector3, c: Vector3, col: Color, hint: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.dot(hint) < 0.0:
		n = -n
	var ia := _push(a, n, col)
	var ib := _push(b, n, col)
	var ic := _push(c, n, col)
	_emit(ia, ib, ic)


static func lighten(c: Color, amount: float) -> Color:
	return Color(minf(c.r + amount, 1.0), minf(c.g + amount, 1.0), minf(c.b + amount, 1.0), c.a)


## Quader mit Fase `bevel` (m). `basis` dreht ihn um seine Mitte `pos`.
func box(pos: Vector3, size: Vector3, col: Color, bevel := 0.0, basis := Basis.IDENTITY) -> void:
	var h := size * 0.5
	shapes.append({"k": "box", "xf": Transform3D(basis, pos), "h": h})
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.9)
	var hc := h - Vector3.ONE * b
	var edge_col := lighten(col, bevel_light)
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for s in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var c := Vector3.ZERO
			c[axis] = s * h[axis]
			var du := Vector3.ZERO
			du[u] = hc[u]
			var dv := Vector3.ZERO
			dv[v] = hc[v]
			quad(pos + basis * (c - du - dv), pos + basis * (c + du - dv), pos + basis * (c + du + dv), pos + basis * (c - du + dv), basis * n, col)
	if b <= 0.00001:
		return
	# Fasen an den zwölf Kanten
	for a in 3:
		for bb in range(a + 1, 3):
			var t := 3 - a - bb
			for sa in [-1.0, 1.0]:
				for sb in [-1.0, 1.0]:
					var pa := Vector3.ZERO
					var pb := Vector3.ZERO
					pa[a] = sa * h[a]
					pa[bb] = sb * hc[bb]
					pb[a] = sa * hc[a]
					pb[bb] = sb * h[bb]
					var along := Vector3.ZERO
					along[t] = hc[t]
					var n := Vector3.ZERO
					n[a] = sa
					n[bb] = sb
					n = n.normalized()
					quad(pos + basis * (pa - along), pos + basis * (pa + along), pos + basis * (pb + along), pos + basis * (pb - along), basis * n, edge_col)
	# Ecken
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var p1 := Vector3(sx * h.x, sy * hc.y, sz * hc.z)
				var p2 := Vector3(sx * hc.x, sy * h.y, sz * hc.z)
				var p3 := Vector3(sx * hc.x, sy * hc.y, sz * h.z)
				tri_flat(pos + basis * p1, pos + basis * p2, pos + basis * p3, edge_col, basis * Vector3(sx, sy, sz))


## Wandelt Länge entlang `axis` (0 X, 1 Y, 2 Z) und zwei Querwerte in einen Vektor.
static func _ax(axis: int, t: float, a: float, b: float) -> Vector3:
	match axis:
		0:
			return Vector3(t, a, b)
		1:
			return Vector3(a, t, b)
	return Vector3(a, b, t)


## Zylinder oder Kegelstumpf (`r2` am Ende bei +Länge, −1 = gleich), Achse 0/1/2, glatt an der Seite, flache Deckel.
func cyl(pos: Vector3, axis: int, r: float, length: float, col: Color, segs := 8, r2 := -1.0, caps := true, basis := Basis.IDENTITY) -> void:
	var rr2 := r if r2 < 0.0 else r2
	var half := length * 0.5
	shapes.append({"k": "rod", "a": pos + basis * _ax(axis, -half, 0.0, 0.0), "b": pos + basis * _ax(axis, half, 0.0, 0.0), "ra": r, "rb": rr2})
	var ring_a: Array[int] = []
	var ring_b: Array[int] = []
	for i in segs:
		var ang := TAU * float(i) / float(segs)
		var ca := cos(ang)
		var sa := sin(ang)
		var nrm := basis * _ax(axis, (r - rr2) / maxf(length, 0.0001), ca, sa).normalized()
		ring_a.append(_push(pos + basis * _ax(axis, -half, ca * r, sa * r), nrm, col))
		ring_b.append(_push(pos + basis * _ax(axis, half, ca * rr2, sa * rr2), nrm, col))
	for i in segs:
		var j := (i + 1) % segs
		_emit(ring_a[i], ring_a[j], ring_b[j])
		_emit(ring_a[i], ring_b[j], ring_b[i])
	if caps:
		for end in 2:
			var tt := -half if end == 0 else half
			var rad := r if end == 0 else rr2
			if rad <= 0.00001:
				continue
			var n := basis * _ax(axis, -1.0 if end == 0 else 1.0, 0.0, 0.0)
			var cap_c := _push(pos + basis * _ax(axis, tt, 0.0, 0.0), n, col)
			var cap_ring: Array[int] = []
			for i in segs:
				var ang := TAU * float(i) / float(segs)
				cap_ring.append(_push(pos + basis * _ax(axis, tt, cos(ang) * rad, sin(ang) * rad), n, col))
			for i in segs:
				_emit(cap_c, cap_ring[i], cap_ring[(i + 1) % segs])


## Drehkörper um die Achse (0, 0, 0)–(0, 1, 0) aus Profilpunkten `[[y, radius], ...]` (von unten nach oben), glatt schattiert.
## `color_fn(pos: Vector3, ring: int) -> Color` färbt je Punkt (null = `col`).
func lathe(origin: Vector3, profile: Array, col: Color, segs := 10, color_fn := Callable()) -> void:
	var rows: Array = []
	for pi in profile.size() - 1:
		var p0: Array = profile[pi]
		var p1: Array = profile[pi + 1]
		if float(p1[0]) - float(p0[0]) > 0.004:        # kurze Stufen (Kappen) braucht der Griff-Rechner nicht
			shapes.append({"k": "rod", "a": origin + Vector3(0, float(p0[0]), 0), "b": origin + Vector3(0, float(p1[0]), 0), "ra": float(p0[1]), "rb": float(p1[1])})
	for pi in profile.size():
		var pr: Array = profile[pi]
		var y := float(pr[0])
		var r := float(pr[1])
		var row: Array[int] = []
		for i in segs:
			var ang := TAU * float(i) / float(segs)
			var p := Vector3(cos(ang) * r, y, sin(ang) * r)
			var slope := 0.0
			if pi + 1 < profile.size():
				slope = (float((profile[pi + 1] as Array)[1]) - r) / maxf(float((profile[pi + 1] as Array)[0]) - y, 0.0001)
			elif pi > 0:
				slope = (r - float((profile[pi - 1] as Array)[1])) / maxf(y - float((profile[pi - 1] as Array)[0]), 0.0001)
			var n := Vector3(cos(ang), -slope, sin(ang)).normalized()
			if r < 0.0001:
				n = Vector3(0, 1.0 if pi > 0 else -1.0, 0)
			var c := col
			if color_fn.is_valid():
				c = color_fn.call(origin + p, pi)
			row.append(_push(origin + p, n, c))
		rows.append(row)
	for pi in rows.size() - 1:
		for i in segs:
			var j := (i + 1) % segs
			_emit(rows[pi][i], rows[pi][j], rows[pi + 1][j])
			_emit(rows[pi][i], rows[pi + 1][j], rows[pi + 1][i])


## Rohr entlang −Z aus Querschnitten (Dictionary: z, w (halbe Breite), yt (Oberkante), yb (Unterkante), n (Formexponent,
## 2 = Ellipse, mehr = eckiger), xo (Versatz in X), amp/freq/ph (Falten: Radius · (1 + amp · sin(Winkel · freq + ph)))). Glatt schattiert; `color_fn(pos, normal) -> Color` färbt je Punkt.
## Die Enden schließen Querschnitte mit Breite 0 (halbrunde Kappe als eigene Querschnitte).
func tube(sections: Array, segs: int, color_fn := Callable()) -> void:
	var grid: Array = []      # [Ring][Punkt] -> Vector3
	var centers: Array[Vector3] = []
	for s in sections:
		var sd: Dictionary = s
		var z := float(sd["z"])
		var w := float(sd["w"])
		var yt := float(sd["yt"])
		var yb := float(sd["yb"])
		var ex := float(sd.get("n", 2.0))
		var xo := float(sd.get("xo", 0.0))
		var amp := float(sd.get("amp", 0.0))
		var freq := float(sd.get("freq", 3.0))
		var phase := float(sd.get("ph", 0.0))
		var cy := (yt + yb) * 0.5
		var hh := (yt - yb) * 0.5
		var ring: Array[Vector3] = []
		for i in segs:
			var ang := TAU * float(i) / float(segs)
			var ca := cos(ang)
			var sa := sin(ang)
			var x := w * signf(ca) * pow(absf(ca), 2.0 / ex)
			var y := hh * signf(sa) * pow(absf(sa), 2.0 / ex)
			if amp != 0.0:
				var mod := 1.0 + amp * sin(ang * freq + phase)       # Falten: Radius schwankt um den Umfang
				x *= mod
				y *= mod
			ring.append(Vector3(xo + x, cy + y, z))
		grid.append(ring)
		centers.append(Vector3(xo, cy, z))
	var rows: Array = []
	var rc := grid.size()
	for ri in rc:
		var row: Array[int] = []
		for i in segs:
			var p: Vector3 = (grid[ri] as Array)[i]
			var prev_r := maxi(ri - 1, 0)
			var next_r := mini(ri + 1, rc - 1)
			var du: Vector3 = ((grid[next_r] as Array)[i] as Vector3) - ((grid[prev_r] as Array)[i] as Vector3)
			var dv: Vector3 = ((grid[ri] as Array)[(i + 1) % segs] as Vector3) - ((grid[ri] as Array)[(i + segs - 1) % segs] as Vector3)
			var n := dv.cross(du)
			if n.length_squared() < 1e-14:
				n = Vector3(0, 0, -1.0 if ri == rc - 1 else 1.0)
			n = n.normalized()
			if n.dot(p - centers[ri]) < 0.0 and (p - centers[ri]).length_squared() > 1e-10:
				n = -n
			var c := Color.WHITE
			if color_fn.is_valid():
				c = color_fn.call(p, n)
			row.append(_push(p, n, c))
		rows.append(row)
	for ri in rc - 1:
		for i in segs:
			var j := (i + 1) % segs
			_emit(rows[ri][i], rows[ri][j], rows[ri + 1][j])
			_emit(rows[ri][i], rows[ri + 1][j], rows[ri + 1][i])


## Klinge: Umriss in der Y-Z-Ebene (Punkte `[y, z]`, im Kreis, `edge_idx` = Punkte auf der Schneide, dort läuft die Platte
## auf Dicke 0 aus), Dicke `t` in X; Rücken flach.
func prism(outline: Array, edge_idx: Array, t: float, col: Color) -> void:
	var n := outline.size()
	var plus: Array[Vector3] = []
	var minus: Array[Vector3] = []
	for i in n:
		var pt: Array = outline[i]
		var thick := 0.0 if edge_idx.has(i) else t * 0.5
		plus.append(Vector3(thick, float(pt[0]), float(pt[1])))
		minus.append(Vector3(-thick, float(pt[0]), float(pt[1])))
	for i in range(1, n - 1):
		tri_flat(plus[0], plus[i], plus[i + 1], col, Vector3.RIGHT)
		tri_flat(minus[0], minus[i], minus[i + 1], col, Vector3.LEFT)
	var edge_col := lighten(col, bevel_light)
	var cen := Vector3.ZERO
	for p in plus:
		cen += p / float(n)
	for i in n:
		var j := (i + 1) % n
		var mid := ((plus[i] + plus[j]) * 0.5)
		var out := Vector3(0, mid.y - cen.y, mid.z - cen.z).normalized()
		quad(plus[i], plus[j], minus[j], minus[i], out, edge_col if edge_idx.has(i) and edge_idx.has(j) else col)


func to_mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
