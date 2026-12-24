class_name RoomBatch
extends RefCounted
## Sammelt die vielen Kleinteile eines Innenraums (Flaschen, Packungen, Gläser, Möbel) in EIN Netz mit Farbe je Ecke:
## ein Knoten und ein Draw Call statt hunderter Einzelknoten. Koordinaten sind lokal zur Raummitte, mit einem Stapel aus
## Verschiebung und Drehung um Y (`push`/`pop`), damit ein Möbelstück in eigenen Koordinaten gebaut werden kann.
## Eigenleuchten: `glow` > 0 (bis 4), steht in der Alpha-Stelle der Farbe (Shader room_batch).
## Kollision kommt nur von `solid*` (ein fester Körper für alle Formen), alles andere ist reine Optik.

const LAYER := 1 << 19
const WORLD_LAYER := 1
const BEVEL_MIN := 0.035       # Quader ab dieser kleinsten Kante und
const BEVEL_LONG := 0.26       # dieser größten bekommen eine Fase (Möbel, nicht Kleinkram)

static var _material: ShaderMaterial

static var drawn: Array = []       # Prüfstand (tools/shop_lab.gd): gezeichnete Dreiecke der Kleinteile

var _pos := PackedVector3Array()
var _nor := PackedVector3Array()
var _col := PackedColorArray()
var _idx := PackedInt32Array()
var _xf := Transform3D.IDENTITY
var _stack: Array[Transform3D] = []
var _solids: Array = []     # [Shape3D, Transform3D]
var _built := false


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://shaders/room_batch.gdshader")
	return _material


## `pitch` kippt danach um die eigene X-Achse (PI/2: die Y-Achse zeigt dann nach vorn, z. B. für Scheiben an der Wand).
func push(pos: Vector3, yaw := 0.0, pitch := 0.0) -> void:
	_stack.append(_xf)
	_xf = _xf * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), pos)


func pop() -> void:
	_xf = _stack.pop_back()


func triangles() -> int:
	return int(_idx.size() / 3.0)


## Quader um die Mitte `pos`. `glow` 0 = matt. `bottom` = false lässt die Unterseite weg (steht auf dem Boden).
func box(size: Vector3, pos: Vector3, color: Color, glow := 0.0, bottom := true) -> void:
	var h := size * 0.5
	var c := Color(color.r, color.g, color.b, clampf(glow * 0.25, 0.0, 1.0))
	var b := _xf.basis
	var o := _xf * pos
	var ex := b.x * h.x
	var ey := b.y * h.y
	var ez := b.z * h.z
	# 8 Ecken: Bits x y z (1 = plus)
	var p: Array[Vector3] = [
		o - ex - ey - ez, o + ex - ey - ez, o - ex + ey - ez, o + ex + ey - ez,
		o - ex - ey + ez, o + ex - ey + ez, o - ex + ey + ez, o + ex + ey + ez]
	var nx := b.x.normalized()
	var ny := b.y.normalized()
	var nz := b.z.normalized()
	if glow == 0.0 and minf(size.x, minf(size.y, size.z)) >= BEVEL_MIN and maxf(size.x, maxf(size.y, size.z)) >= BEVEL_LONG:
		_soft_box(o, b, h, c, bottom)
		return
	# Flächen (Ecken im Uhrzeigersinn von außen, Godot-Vorderseite)
	_quad(p[1], p[3], p[7], p[5], nx, c)
	_quad(p[0], p[4], p[6], p[2], -nx, c)
	_quad(p[2], p[6], p[7], p[3], ny, c)
	_quad(p[4], p[5], p[7], p[6], nz, c)
	_quad(p[0], p[2], p[3], p[1], -nz, c)
	if bottom:
		_quad(p[0], p[1], p[5], p[4], -ny, c)


## Möbelgroßer Quader mit gefasten Kanten (Auftrag 59): Die Fase ist etwas heller und fängt das Licht, die Ecken sind nicht mehr messerscharf.
func _soft_box(o: Vector3, b: Basis, h: Vector3, col: Color, bottom: bool) -> void:
	var e := clampf(minf(h.x, minf(h.y, h.z)) * 0.3, 0.003, 0.012)
	var i := h - Vector3(e, e, e)
	var rim := Color(minf(col.r * 1.12 + 0.015, 1.0), minf(col.g * 1.12 + 0.015, 1.0), minf(col.b * 1.12 + 0.015, 1.0), col.a)
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for s: float in [-1.0, 1.0]:
			if axis == 1 and s < 0.0 and not bottom:
				continue
			var n := Vector3.ZERO
			n[axis] = s
			var at := Vector3.ZERO
			at[axis] = s * h[axis]
			var du := Vector3.ZERO
			du[u] = i[u]
			var dv := Vector3.ZERO
			dv[v] = i[v]
			_quad(o + b * (at - du - dv), o + b * (at + du - dv), o + b * (at + du + dv), o + b * (at - du + dv), (b * n).normalized(), col)
		# Fasen entlang dieser Achse
		for su: float in [-1.0, 1.0]:
			for sv: float in [-1.0, 1.0]:
				var p := Vector3.ZERO
				p[u] = su * h[u]
				p[v] = sv * i[v]
				var q := Vector3.ZERO
				q[u] = su * i[u]
				q[v] = sv * h[v]
				var l := Vector3.ZERO
				l[axis] = i[axis]
				var m := Vector3.ZERO
				m[u] = su
				m[v] = sv
				_quad(o + b * (p - l), o + b * (p + l), o + b * (q + l), o + b * (q - l), (b * m).normalized(), rim)
	for k in 8:
		var s := Vector3(1.0 if k & 1 else -1.0, 1.0 if k & 2 else -1.0, 1.0 if k & 4 else -1.0)
		_tri(o + b * (Vector3(h.x, i.y, i.z) * s), o + b * (Vector3(i.x, h.y, i.z) * s), o + b * (Vector3(i.x, i.y, h.z) * s), (b * s).normalized(), rim)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	var i := _pos.size()
	_pos.append(a)
	_pos.append(b)
	_pos.append(c)
	_pos.append(d)
	_nor.append(n)
	_nor.append(n)
	_nor.append(n)
	_nor.append(n)
	_col.append(col)
	_col.append(col)
	_col.append(col)
	_col.append(col)
	# Vorderseite im Uhrzeigersinn: zeigt (b-a)x(c-a) mit der Normale (gegen den Uhrzeigersinn), Reihenfolge umdrehen
	if (b - a).cross(c - a).dot(n) > 0.0:
		_idx.append(i)
		_idx.append(i + 2)
		_idx.append(i + 1)
		_idx.append(i)
		_idx.append(i + 3)
		_idx.append(i + 2)
	else:
		_idx.append(i)
		_idx.append(i + 1)
		_idx.append(i + 2)
		_idx.append(i)
		_idx.append(i + 2)
		_idx.append(i + 3)


func _tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	# Vorderseite ist im Uhrzeigersinn: zeigt (b-a)x(c-a) mit der Normale, vertauschen
	var i := _pos.size()
	var cr := (b - a).cross(c - a)
	if cr.dot(n) > 0.0:
		var t := b
		b = c
		c = t
	_pos.append(a)
	_pos.append(b)
	_pos.append(c)
	_nor.append(n)
	_nor.append(n)
	_nor.append(n)
	_col.append(col)
	_col.append(col)
	_col.append(col)
	_idx.append(i)
	_idx.append(i + 1)
	_idx.append(i + 2)


func _vert(p: Vector3, n: Vector3, col: Color) -> int:
	_pos.append(p)
	_nor.append(n)
	_col.append(col)
	return _pos.size() - 1


## Vier Ecken als zwei Dreiecke, von außen gesehen gegen den Uhrzeigersinn angegeben (Godot will es andersherum).
func _link(a: int, b: int, c: int, d: int) -> void:
	_idx.append_array([a, c, b, a, d, c])


## Kegelstumpf (Zylinder: gleiche Radien) mit der Unterkante bei `pos`, Achse Y. `segs` Seiten, rundum weich schattiert (Auftrag 59).
func cyl(r_bottom: float, r_top: float, height: float, pos: Vector3, color: Color, glow := 0.0, segs := 12, caps := true) -> void:
	var r := maxf(r_bottom, r_top)
	var least := 24 if r > 0.24 else (16 if r > 0.09 else (10 if r > 0.022 else 7))
	lathe([Vector2(r_bottom, 0.0), Vector2(r_top, height)], pos, color, glow, segs if segs <= 4 else maxi(segs, least), caps)


## Einheitskreis (x, z) mit `segs` + 1 Punkten: Drehkörper rechnen ihn am Stück um, das ist viel schneller als Ecke für Ecke.
static var _rings := {}
static func _ring(segs: int) -> PackedVector3Array:
	if not _rings.has(segs):
		var ring := PackedVector3Array()
		for i in segs + 1:
			var a := TAU * float(i) / float(segs)
			ring.append(Vector3(cos(a), 0.0, -sin(a)))
		_rings[segs] = ring
	return _rings[segs]


func _tint(count: int, c: Color) -> void:
	var tint := PackedColorArray()
	tint.resize(count)
	tint.fill(c)
	_col.append_array(tint)


## Drehkörper aus einem Profil (Radius, Höhe) von unten nach oben. Jedes Stück hat eigene Normalen: Kanten im Profil bleiben Kanten.
func lathe(prof: Array[Vector2], pos: Vector3, color: Color, glow := 0.0, segs := 12, caps := true) -> void:
	var c := Color(color.r, color.g, color.b, clampf(glow * 0.25, 0.0, 1.0))
	var o := _xf * pos
	var b := _xf.basis
	var up := b.y.normalized()
	var ring := _ring(segs)
	var row := segs + 1
	for k in prof.size() - 1:
		var p := prof[k]
		var q := prof[k + 1]
		var slope := Vector2(q.y - p.y, p.x - q.x).normalized()          # Anteil nach außen und nach oben
		var base := _pos.size()
		_pos.append_array(Transform3D(Basis(b.x * p.x, b.y, b.z * p.x), o + b.y * p.y) * ring)
		_pos.append_array(Transform3D(Basis(b.x * q.x, b.y, b.z * q.x), o + b.y * q.y) * ring)
		var normals: PackedVector3Array = Transform3D(Basis(b.x * slope.x, b.y, b.z * slope.x), up * slope.y) * ring
		_nor.append_array(normals)
		_nor.append_array(normals)
		_tint(row * 2, c)
		var w := _idx.size()
		_idx.resize(w + segs * 6)
		for i in segs:
			var at := base + i
			_idx[w] = at
			_idx[w + 1] = at + row + 1
			_idx[w + 2] = at + 1
			_idx[w + 3] = at
			_idx[w + 4] = at + row
			_idx[w + 5] = at + row + 1
			w += 6
	if caps:
		for side in 2:
			var e := prof[prof.size() - 1] if side == 0 else prof[0]
			if e.x < 0.0005:
				continue
			var base := _pos.size()
			_pos.append_array(Transform3D(Basis(b.x * e.x, b.y, b.z * e.x), o + b.y * e.y) * ring)
			var flat_n := PackedVector3Array()
			flat_n.resize(row)
			flat_n.fill(up if side == 0 else -up)
			_nor.append_array(flat_n)
			_tint(row, c)
			for i in range(1, segs - 1):
				_idx.append(base)
				_idx.append(base + i + (1 if side == 0 else 0))
				_idx.append(base + i + (0 if side == 0 else 1))


## Rundstab von `from` nach `to` (Beine, Streben, Stiele), ohne Deckel.
func rod(from: Vector3, to: Vector3, r0: float, r1: float, color: Color, segs := 7) -> void:
	var y := (to - from).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	_stack.append(_xf)
	_xf = _xf * Transform3D(Basis(x, y, x.cross(y)), from)
	lathe([Vector2(r0, 0.0), Vector2(r1, from.distance_to(to))], Vector3.ZERO, color, 0.0, segs, false)
	pop()


## Blatt ab `at` in Richtung `yaw`: gefaltet, erst steigend, dann überhängend, von beiden Seiten sichtbar.
## `petal` = ungefaltet und halb so viele Flächen (Blütenblätter, dichtes Laub).
func leaf(at: Vector3, yaw: float, length: float, half: float, rise: float, color: Color, petal := false) -> void:
	push(at, yaw)
	var col := Color(color.r, color.g, color.b, 0.0)
	var mid: Array[Vector3] = [Vector3.ZERO, Vector3(0, rise * 0.8, length * 0.4), Vector3(0, rise, length * 0.72), Vector3(0, rise * 0.72, length)]
	var wide := [0.12, 1.0, 0.75, 0.0]
	if petal:
		for k in 3:
			var a := mid[k]
			var d := mid[k + 1]
			var wa := Vector3(half * float(wide[k]), 0, 0)
			var wd := Vector3(half * float(wide[k + 1]), 0, 0)
			var n := (_xf.basis * Vector3(0, d.z - a.z, a.y - d.y)).normalized()
			_quad(_xf * (a - wa), _xf * (a + wa), _xf * (d + wd), _xf * (d - wd), n, col)
			_quad(_xf * (a - wa), _xf * (a + wa), _xf * (d + wd), _xf * (d - wd), -n, col.darkened(0.25))
		pop()
		return
	for s: float in [-1.0, 1.0]:
		for k in 3:
			var a := mid[k]
			var d := mid[k + 1]
			var b := a + Vector3(s * half * float(wide[k]), half * 0.35 * float(wide[k]), 0)
			var c := d + Vector3(s * half * float(wide[k + 1]), half * 0.35 * float(wide[k + 1]), 0)
			var n := (b - a).cross(d - a)
			if n.length_squared() < 1e-12:
				n = (c - a).cross(d - a)
			n = (_xf.basis * n).normalized()
			if n.y < 0.0:
				n = -n
			_quad(_xf * a, _xf * b, _xf * c, _xf * d, n, col)
			_quad(_xf * a, _xf * b, _xf * c, _xf * d, -n, col.darkened(0.25))
	pop()


## Einheitskugel als Vorlage: [Ecken, Reihenfolge].
static var _balls := {}
static func _ball(segs: int, rings: int) -> Array:
	var key := segs * 100 + rings
	if not _balls.has(key):
		var unit := PackedVector3Array()
		var order := PackedInt32Array()
		for r in rings + 1:
			var phi := PI * float(r) / float(rings)
			for s in segs + 1:
				var th := TAU * float(s) / float(segs)
				unit.append(Vector3(sin(phi) * cos(th), cos(phi), -sin(phi) * sin(th)))
		for r in rings:
			for s in segs:
				var a := r * (segs + 1) + s
				var d := a + segs + 1
				if r > 0:
					order.append_array([a, a + 1, d + 1])
				if r < rings - 1:
					order.append_array([a, d + 1, d])
		_balls[key] = [unit, order]
	return _balls[key]


## Ellipsoid (Kugel mit Maßstab `scale`) um die Mitte `pos`.
func sphere(radius: float, pos: Vector3, color: Color, scale := Vector3.ONE, glow := 0.0, segs := 10, rings := 6) -> void:
	var c := Color(color.r, color.g, color.b, clampf(glow * 0.25, 0.0, 1.0))
	var b := _xf.basis
	var base := _pos.size()
	if radius > 0.04:
		segs = maxi(segs, 9 if radius < 0.12 else 14)
		rings = maxi(rings, 5 if radius < 0.12 else 8)
	var ball := _ball(segs, rings)
	var unit: PackedVector3Array = ball[0]
	var order: PackedInt32Array = ball[1]
	var f := scale * radius
	_pos.append_array(Transform3D(Basis(b.x * f.x, b.y * f.y, b.z * f.z), _xf * pos) * unit)
	var normals: PackedVector3Array = Transform3D(Basis(b.x / scale.x, b.y / scale.y, b.z / scale.z), Vector3.ZERO) * unit
	if scale != Vector3.ONE:
		for i in normals.size():
			normals[i] = normals[i].normalized()
	_nor.append_array(normals)
	_tint(unit.size(), c)
	var w := _idx.size()
	_idx.resize(w + order.size())
	for i in order.size():
		_idx[w + i] = order[i] + base


## Keil: Dreiecksprisma, Querschnitt in z/y: unten hinten (−z) bis unten vorn (+z) und oben hinten. Länge in x.
## `size` = (Länge x, Höhe y, Tiefe z); `pos` = Mitte des umschließenden Quaders.
func wedge(size: Vector3, pos: Vector3, color: Color, glow := 0.0) -> void:
	var c := Color(color.r, color.g, color.b, clampf(glow * 0.25, 0.0, 1.0))
	var h := size * 0.5
	var l: Array[Vector3] = [Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, -h.z)]
	var r: Array[Vector3] = [Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, -h.z)]
	for k in 3:
		l[k] = _xf * (pos + l[k])
		r[k] = _xf * (pos + r[k])
	var nb := _xf.basis
	var nx := nb.x.normalized()
	_tri(l[0], l[1], l[2], -nx, c)
	_tri(r[0], r[1], r[2], nx, c)
	_quad(l[0], r[0], r[1], l[1], -nb.y.normalized(), c)                                       # Boden
	_quad(l[0], l[2], r[2], r[0], -nb.z.normalized(), c)                                       # Rückseite
	var sn := ((l[1] - l[2]).cross(r[2] - l[2])).normalized()
	if sn.dot(nb.y + nb.z) < 0.0:
		sn = -sn
	_tri(l[1], l[2], r[2], sn, c)
	_tri(l[1], r[2], r[1], sn, c)


## Fester Quader (Kollision) um die Mitte `pos`, mit der aktuellen Verschiebung und Drehung.
func solid(size: Vector3, pos: Vector3) -> void:
	_solids.append([size, Transform3D(_xf.basis, _xf * pos)])


## Fester Körper an einer Stelle des Raums, unabhängig von der Verschiebung.
func solid_at(size: Vector3, xf: Transform3D) -> void:
	_solids.append([size, xf])


func solid_cyl(radius: float, height: float, pos: Vector3) -> void:
	_solids.append([Vector2(radius, height), Transform3D(_xf.basis, _xf * pos)])


## Vector3 = Kasten, Vector2 = Zylinder (Radius, Höhe), PackedVector3Array = konvexe Hülle.
static func shape_of(dims: Variant) -> Shape3D:
	if dims is PackedVector3Array:
		var hull := ConvexPolygonShape3D.new()
		hull.points = dims
		return hull
	if dims is Vector3:
		var box_shape := BoxShape3D.new()
		box_shape.size = dims
		return box_shape
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = (dims as Vector2).x
	cyl_shape.height = (dims as Vector2).y
	return cyl_shape


## Netz und Kollision in den Raum hängen. Gibt das Netz zurück (oder null, wenn nichts gesammelt wurde).
func commit(parent: Node3D) -> MeshInstance3D:
	var mi: MeshInstance3D = null
	if _pos.size() > 0:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _pos
		arr[Mesh.ARRAY_NORMAL] = _nor
		arr[Mesh.ARRAY_COLOR] = _col
		arr[Mesh.ARRAY_INDEX] = _idx
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		am.surface_set_material(0, material())
		if ShopModels.protocol != null:                      # nur für den Prüfstand: Darauf liegen Sachen (check_shop_models)
			var tri := PackedVector3Array()
			for i in _idx:
				tri.append(_pos[i])
			drawn.append(tri)
		mi = MeshInstance3D.new()
		mi.name = "Kleinteile"
		mi.mesh = am
		mi.layers = LAYER
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
	if not RoomKit.plan.is_empty():
		for s: Array in _solids:
			RoomKit.add_solid(s[0], s[1])                    # Auftrag 62: Körper entstehen im Hauptthread (ShopRoom)
	elif not _solids.is_empty():
		var body := parent.get_node_or_null("Fest") as StaticBody3D
		if body == null:
			body = StaticBody3D.new()
			body.name = "Fest"
			body.collision_layer = WORLD_LAYER
			body.collision_mask = 0
			parent.add_child(body)
		for s in _solids:
			var cs := CollisionShape3D.new()
			cs.shape = shape_of(s[0])
			cs.transform = s[1]
			body.add_child(cs)
	_built = true
	return mi
