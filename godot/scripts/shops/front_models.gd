class_name FrontModels
extends RefCounted
## Stuhl, Tisch und Obstkiste der Ladenfronten einzeln (Auftrag 56): dieselben Maße, Farben und derselbe Shader wie im Netz der Straße
## (tools/shop_fronts.py: `chair`, `table_set`, `goods_crates`, `goods_fruit`), damit der Wechsel vom Bild zum Körper nicht auffällt.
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
	_box(Vector3(0, 0.45, 0), Vector3(0.4, 0.035, 0.4), col)
	_box(Vector3(0, 0.76, -0.19), Vector3(0.4, 0.28, 0.03), col)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(s * 0.18, 0.44, -0.19), Vector3(0.03, 0.88, 0.03), leg)
		_box(Vector3(s * 0.18, 0.22, 0.17), Vector3(0.03, 0.44, 0.03), leg)


func _table(top: int, cup: bool) -> void:
	_tube(0.71, 0.74, 0.34, 8, top)
	_tube(0.0, 0.71, 0.03, 4, 0x403C3C)
	_box(Vector3(0, 0.015, 0), Vector3(0.4, 0.03, 0.4), 0x403C3C)
	if cup:
		_box(Vector3(0.08, 0.78, 0), Vector3(0.07, 0.09, 0.07), 0xE6EEF0)


func _fruit(col: int, style: int) -> void:
	var size := Vector3(0.6, 0.15, 0.42) if style == 0 else Vector3(0.56, 0.16, 0.38)
	_box(Vector3(0, size.y * 0.5, 0), size, 0x5484AA if style == 0 else 0x427096)
	_box(Vector3(0, size.y * 0.5 + 0.08, 0), Vector3(size.x - 0.06, 0.03, size.z - 0.06), shade(col, 0.65))
	var cols := 4 if style == 0 else 3
	for i in cols:
		for j in 3:
			var wob := sin(float(i * 7 + j * 3))         # ein wenig unordentlich, aber immer gleich
			_box(Vector3((i - (cols - 1) * 0.5) * (0.5 / cols) + wob * 0.015, size.y + 0.04, (j - 1) * 0.11), Vector3(0.1, 0.085, 0.095), shade(col, 1.0 + wob * 0.12), wob)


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


## Stehendes Rohr mit Deckel.
func _tube(y0: float, y1: float, r: float, sides: int, col: int) -> void:
	for k in sides:
		var a := TAU * k / sides
		var b := TAU * (k + 1) / sides
		var p := Vector3(sin(a), 0, cos(a)) * r
		var q := Vector3(sin(b), 0, cos(b)) * r
		var lo := Vector3(0, y0, 0)
		var hi := Vector3(0, y1, 0)
		_quad(p + lo, q + lo, q + hi, p + hi, (p + q).normalized(), col)
		_quad(hi, p + hi, (p + q) * 0.5 + hi, q + hi, Vector3.UP, col)
		_quad(lo, q + lo, (p + q) * 0.5 + lo, p + lo, Vector3.DOWN, col)


## Viereck, von vorn gesehen gegen den Uhrzeigersinn.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: int) -> void:
	var at := _v.size()
	_v.append_array([a, b, c, d])
	for k in 4:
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
