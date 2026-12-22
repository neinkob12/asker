class_name FrontModels
extends RefCounted
## Stuhl, Tisch und Obstkiste der Ladenfronten einzeln (Auftrag 56): dieselben Maße, Farben und derselbe Shader wie im Netz der Straße
## (tools/shop_fronts.py: `chair`, `table_set`, `cup`, `crate_frame`, `goods_crates`, `goods_fruit`), damit der Wechsel vom Bild zum Körper nicht auffällt.
## Ursprung am Boden. Farben als ganze Zahl 0xBBGGRR, wie sie in der Datei stehen (`ShopFronts.pieces`, Feld `variant`).

const CHAIR_COLOR := 0x3E5A7A            # ohne Angabe: helles Holz
const TABLE_COLOR := 0xCEDADE
const FRUIT_COLOR := 0x2430CE
const KINDS := ["chair", "table", "fruitcrate"]

static var _cache := {}

var _v := PackedVector3Array()
var _c := PackedByteArray()
var _n := PackedByteArray()
var _i := PackedInt32Array()


static func mesh(kind: String, variant := 0) -> ArrayMesh:
	var key := "%s_%d" % [kind, variant]
	if _cache.has(key):
		return _cache[key]
	var m := FrontModels.new()
	var col := variant & 0xFFFFFF
	match kind:
		"chair":
			m._chair(col if col != 0 else CHAIR_COLOR)
		"table":
			m._table(col if col != 0 else TABLE_COLOR, variant >> 24 == 1)
		_:
			m._fruit(col if col != 0 else FRUIT_COLOR, variant >> 24)
	_cache[key] = m._done()
	return _cache[key]


func _chair(col: int) -> void:
	var leg := shade(col, 0.6)
	_slab(Vector3(0, 0.45, 0), Vector3(0.4, 0.035, 0.4), 0.06, col, leg)
	_box(Vector3(0, 0.415, 0.165), Vector3(0.32, 0.035, 0.016), leg)
	for s: float in [-1.0, 1.0]:
		_tube(Vector3(s * 0.178, 0, -0.205), Vector3(s * 0.172, 0.45, -0.18), 0.012, 0.0165, 6, leg)
		_tube(Vector3(s * 0.172, 0.45, -0.18), Vector3(s * 0.178, 0.895, -0.215), 0.0165, 0.0125, 6, leg, true)
		_tube(Vector3(s * 0.182, 0, 0.182), Vector3(s * 0.165, 0.435, 0.165), 0.0115, 0.0165, 6, leg)
		_tube(Vector3(s * 0.176, 0.2, -0.193), Vector3(s * 0.174, 0.2, 0.173), 0.0085, 0.0085, 6, leg)
	_tube(Vector3(-0.174, 0.2, -0.01), Vector3(0.174, 0.2, -0.01), 0.0085, 0.0085, 6, leg)
	for slat: Array in [[0.655, 0.05], [0.745, 0.05], [0.845, 0.075]]:
		var y: float = slat[0]
		var back := -0.18 - (y - 0.45) * 0.079
		for k in 4:
			var x0 := -0.18 + k * 0.09
			var x1 := x0 + 0.09
			var z0 := back - 0.034 * (1.0 - pow(x0 / 0.18, 2.0))
			var z1 := back - 0.034 * (1.0 - pow(x1 / 0.18, 2.0))
			_box(Vector3((x0 + x1) * 0.5, y, (z0 + z1) * 0.5), Vector3(Vector2(x1 - x0, z1 - z0).length() + 0.001, slat[1], 0.013), col, -atan2(z1 - z0, x1 - x0))


func _table(top: int, with_cup: bool) -> void:
	var dark := 0x403C3C
	_tube(Vector3(0, 0.712, 0), Vector3(0, 0.734, 0), 0.34, 0.34, 20, top)
	_tube(Vector3(0, 0.734, 0), Vector3(0, 0.74, 0), 0.34, 0.334, 20, top, true)
	_tube(Vector3(0, 0.706, 0), Vector3(0, 0.722, 0), 0.3415, 0.3415, 20, shade(top, 0.55))
	_tube(Vector3(0, 0.712, 0), Vector3(0, 0.7119, 0), 0.34, 0.339, 20, shade(top, 0.55), true)       # Unterseite, sichtbar beim Tragen
	_tube(Vector3(0, 0.03, 0), Vector3(0, 0.71, 0), 0.028, 0.028, 8, dark)
	_tube(Vector3(0, 0.64, 0), Vector3(0, 0.706, 0), 0.03, 0.1, 8, dark)
	_tube(Vector3.ZERO, Vector3(0, 0.014, 0), 0.215, 0.215, 14, dark)
	_tube(Vector3(0, 0.014, 0), Vector3(0, 0.05, 0), 0.215, 0.03, 14, dark)
	if with_cup:
		_cup(Vector3(0.08, 0.74, 0))


func _cup(at: Vector3) -> void:
	var white := 0xE6EEF0
	_tube(at, at + Vector3(0, 0.012, 0), 0.045, 0.07, 12, white, true)
	_tube(at + Vector3(0, 0.012, 0), at + Vector3(0, 0.075, 0), 0.026, 0.04, 10, white)
	_tube(at + Vector3(0, 0.066, 0), at + Vector3(0, 0.0665, 0), 0.037, 0.037, 10, 0x16223A, true)
	_box(at + Vector3(0.046, 0.046, 0), Vector3(0.02, 0.026, 0.008), white)


func _fruit(col: int, style: int) -> void:
	var size := Vector3(0.6, 0.15, 0.42) if style == 0 else Vector3(0.56, 0.16, 0.38)
	_steige(Vector3(0, size.y * 0.5, 0), size, 0x5484AA if style == 0 else 0x427096)
	_box(Vector3(0, size.y * 0.5 + 0.08, 0), Vector3(size.x - 0.06, 0.03, size.z - 0.06), shade(col, 0.65))
	var cols := 4 if style == 0 else 3
	for i in cols:
		for j in 3:
			var wob := sin(float(i * 7 + j * 3))         # ein wenig unordentlich, aber immer gleich
			_ball(Vector3((i - (cols - 1) * 0.5) * (0.5 / cols) + wob * 0.015, size.y + 0.035, (j - 1) * 0.11), Vector3(0.056, 0.05, 0.053), shade(col, 1.0 + wob * 0.12), wob)


## Obststeige: zwei Bretter je Seite mit Fuge, Eckpfosten, innen dunkel (tools/shop_fronts.py, `crate_frame`).
func _steige(at: Vector3, size: Vector3, wood: int) -> void:
	_box(at, size - Vector3(0.02, 0.012, 0.02), shade(wood, 0.42))
	for k in 2:
		var y := size.y * (0.25 if k == 1 else -0.26)
		var tone := shade(wood, 1.0 if k == 1 else 0.92)
		for s: float in [-1.0, 1.0]:
			_box(at + Vector3(0, y, s * (size.z * 0.5 - 0.005)), Vector3(size.x, size.y * 0.42, 0.01), tone)
			_box(at + Vector3(s * (size.x * 0.5 - 0.005), y, 0), Vector3(0.01, size.y * 0.42, size.z - 0.02), shade(tone, 0.94))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(at + Vector3(sx * (size.x * 0.5 - 0.022), 0.008, sz * (size.z * 0.5 - 0.022)), Vector3(0.024, size.y + 0.016, 0.024), shade(wood, 0.82))


## Liegende Platte mit runden Ecken und Fase oben.
func _slab(at: Vector3, size: Vector3, r: float, col: int, under: int) -> void:
	const CORNER := 2
	const EDGE := 0.006
	var y0 := at.y - size.y * 0.5
	var y1 := at.y + size.y * 0.5
	var mid: Array[Vector3] = []
	var dir: Array[Vector3] = []
	for q: Array in [[1.0, 1.0, 0.0], [1.0, -1.0, 0.5], [-1.0, -1.0, 1.0], [-1.0, 1.0, 1.5]]:
		for k in CORNER + 1:
			var a := PI * (float(q[2]) + 0.5 * k / CORNER)
			mid.append(Vector3(at.x + float(q[0]) * (size.x * 0.5 - r), 0, at.z + float(q[1]) * (size.z * 0.5 - r)))
			dir.append(Vector3(sin(a), 0, cos(a)))
	var n := mid.size()
	var top: Array[Vector3] = []
	var low: Array[Vector3] = []
	for k in n:
		top.append(mid[k] + dir[k] * (r - EDGE) + Vector3(0, y1, 0))
		low.push_front(mid[k] + dir[k] * r + Vector3(0, y0, 0))
	for k in n:
		var j := (k + 1) % n
		var a := mid[k] + dir[k] * r
		var b := mid[j] + dir[j] * r
		var e := Vector3(0, y1 - EDGE, 0)
		_smooth([a + Vector3(0, y0, 0), b + Vector3(0, y0, 0), b + e, a + e], [dir[k], dir[j], dir[j], dir[k]], col)
		_smooth([a + e, b + e, top[j], top[k]], [dir[k] + Vector3.UP, dir[j] + Vector3.UP, dir[j] + Vector3.UP, dir[k] + Vector3.UP], col)
	_fan(top, Vector3.UP, col)
	_fan(low, Vector3.DOWN, under)


func _fan(pts: Array[Vector3], n: Vector3, col: int) -> void:
	for k in range(1, pts.size() - 2, 2):
		_quad(pts[0], pts[k], pts[k + 1], pts[k + 2], n, col)


## Kugel oder Ei mit den Halbmessern `r`, unten offen (liegt auf).
func _ball(at: Vector3, r: Vector3, col: int, yaw: float) -> void:
	const SEG := 7
	const RINGS := 3
	var dirs: Array = []
	for i in RINGS + 1:
		var t := PI * 0.7 * i / RINGS
		var row: Array[Vector3] = []
		for k in SEG:
			var a := yaw + TAU * k / SEG
			row.append(Vector3(sin(t) * sin(a), cos(t), sin(t) * cos(a)))
		dirs.append(row)
	for i in RINGS:
		for k in SEG:
			var j := (k + 1) % SEG
			var q: Array[Vector3] = [dirs[i + 1][k], dirs[i + 1][j], dirs[i][j], dirs[i][k]]
			_smooth([at + q[0] * r, at + q[1] * r, at + q[2] * r, at + q[3] * r], [q[0] / r, q[1] / r, q[2] / r, q[3] / r], col)


func _box(at: Vector3, size: Vector3, col: int, yaw := 0.0) -> void:
	var b := Basis(Vector3.UP, yaw)
	var h := size * 0.5
	for axis in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var w := n.cross(u)
			_quad(at + b * ((n - u - w) * h), at + b * ((n + u - w) * h), at + b * ((n + u + w) * h), at + b * ((n - u + w) * h), b * n, col)


## Rohr oder Kegelstumpf von `a` nach `b`, weich schattiert.
func _tube(a: Vector3, b: Vector3, r0: float, r1: float, sides: int, col: int, cap := false) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := axis.cross(u)
	var lean := axis * ((r0 - r1) / a.distance_to(b))
	var hi: Array[Vector3] = []
	for k in sides:
		var d := u * cos(TAU * k / sides) + w * sin(TAU * k / sides)
		var e := u * cos(TAU * (k + 1) / sides) + w * sin(TAU * (k + 1) / sides)
		_smooth([a + d * r0, a + e * r0, b + e * r1, b + d * r1], [d + lean, e + lean, e + lean, d + lean], col)
		hi.append(b + d * r1)
	if cap:
		_fan(hi, axis, col)


## Viereck, von vorn gesehen gegen den Uhrzeigersinn.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: int) -> void:
	_smooth([a, b, c, d], [n, n, n, n], col)


## Dasselbe mit eigener Normale je Ecke.
func _smooth(pts: Array[Vector3], normals: Array[Vector3], col: int) -> void:
	var at := _v.size()
	_v.append_array(pts)
	for k in 4:
		var n := normals[k].normalized()
		_c.append_array([col & 0xFF, (col >> 8) & 0xFF, (col >> 16) & 0xFF, 63])       # 63: Anteil vom Licht der Schaufenster, wie auf der Straße
		_n.append_array([roundi(n.x * 127.0 + 128.0), roundi(n.y * 127.0 + 128.0), roundi(n.z * 127.0 + 128.0), 0])
	_i.append_array([at, at + 2, at + 1, at, at + 3, at + 2])


func _done() -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _v
	arr[Mesh.ARRAY_CUSTOM0] = _c
	arr[Mesh.ARRAY_CUSTOM1] = _n
	arr[Mesh.ARRAY_INDEX] = _i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	m.surface_set_material(0, Mats.shop_front_mesh())
	return m


static func shade(col: int, k: float) -> int:
	var out := 0
	for s: int in [0, 8, 16]:
		out |= clampi(roundi(((col >> s) & 0xFF) * k), 0, 255) << s
	return out
