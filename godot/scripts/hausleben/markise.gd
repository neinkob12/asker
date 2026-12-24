class_name Markise
extends RefCounted
## Eine Markise der Stadt: Lage und Aussehen aus `data/hausleben_markisen.bin`, dazu ihr Zustand. Was sie tut, entscheidet `markisen.gd`,
## bewegt wird sie allein über `weg` im Shader. `mesh_arrays` baut das nahe Modell und rührt keinen Knoten an (läuft im Hintergrund).

const ROLL := Vector3(0.0, 2.77, 0.33)   # wie im Shader
const DIR := Vector3(0.0, -0.3652, 0.9309)
const LENGTH := 1.36
const SHORT := 0.055
const OUT := 1.59                        # so weit steht das Rohr ganz draußen vor der Hauswand
const LINK := 0.70                       # Länge eines Armglieds
const VALANCE := 0.225

var key := ""
var shop := ""
var kind := ""
var kind_def := {}
var xf := Transform3D.IDENTITY
var a := 0.0
var b := 0.0
var corner := ""
var colors: PackedColorArray = []
var stripes := 1
var light_text := true                   # helle Schrift auf dunklem Tuch
var cell := 0
var near_runs: Array = []
var far_runs: Array = []
var text_from := 0
var text_count := 0
var index := 0                           # Platz im MultiMesh der fernen
var crank := false                       # wird von Hand gekurbelt
var scallop := false                     # Volant in Bögen

var out := 0.0                           # 0 eingerollt … 1 draußen
var goal := 0.0
var hold := 0.0                          # s: so lange steht die Entscheidung
var force := -1.0                        # vom Spieler eingestellt (0 oder 1), −1 = nach Uhr und Wetter
var force_until := 0.0
var speed := 0.0
var swing := 0.0                         # Ruck, federt aus
var swing_v := 0.0
var water := 0.0
var cranked := 0.0                       # Kurbelumdrehungen, die noch anstehen (treibt jemand an der Kurbel)
var slow := false                        # wird gerade nur zehnmal je Sekunde gerechnet
var manned := false                      # an der Kurbel steht jemand: fährt nur, solange gedreht wird
var holes: Array = []                    # [Meter längs, Meter ab Rohr, Radius, Zeit]
var node: MeshInstance3D = null
var task := -1
var made: ArrayMesh = null
var mat: ShaderMaterial = null
var sound: AudioStreamPlayer3D = null
var shown := Vector4(-9, 0, 0, 0)        # zuletzt gesetzte Werte
var dist := 1e9


## Vorderkante in Weltkoordinaten; `t` 0 links bis 1 rechts, `h` über (+) dem Rohr.
func rail_point(t: float, h := 0.0) -> Vector3:
	return xf * (Vector3(lerpf(a, b, t), h, 0.0) + ROLL + DIR * reach())


func reach() -> float:
	return SHORT + (LENGTH - SHORT) * out


## Öse für die Kurbelstange, rechts am Kasten.
func eye_point() -> Vector3:
	return xf * Vector3(b - 0.10, 2.66, 0.40)


## Steht `p` (Welt) unter dem Tuch?
func covers(p: Vector3) -> bool:
	if out < 0.35:
		return false
	var q := xf.affine_inverse() * p
	return q.x > a - 0.1 and q.x < b + 0.1 and q.z > 0.0 and q.z < ROLL.z + DIR.z * reach() and q.y < 2.6


## Schnitt eines Strahls mit dem Tuch: Vector2(Meter längs, Meter ab Rohr) oder INF.
func cloth_hit(from: Vector3, dir: Vector3) -> Vector2:
	var inv := xf.affine_inverse()
	var o := inv * from
	var d := (inv.basis * dir).normalized()
	var n := Vector3(0.0, DIR.z, -DIR.y)
	var k := d.dot(n)
	if absf(k) < 0.02:
		return Vector2.INF
	var t := (ROLL - o).dot(n) / k
	if t < 0.0 or t > 60.0:
		return Vector2.INF
	var p := o + d * t
	var s := (p - ROLL).dot(DIR)
	if p.x < a or p.x > b or s < 0.02 or s > reach() - 0.02:
		return Vector2.INF
	return Vector2(p.x, reach() - s)


# --- Netz -------------------------------------------------------------------------------------------------------------------------------

const FORMAT := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT

var _v: PackedVector3Array
var _n: PackedVector3Array
var _uv: PackedVector2Array
var _c: PackedColorArray
var _e: PackedFloat32Array
var _i: PackedInt32Array


## Im Thread: das ganze Netz. `letters` sind die Ecken des Schriftzugs (x, y, Mitte des Volants = 0).
func build(letters: PackedFloat32Array) -> void:
	_v = PackedVector3Array()
	_n = PackedVector3Array()
	_uv = PackedVector2Array()
	_c = PackedColorArray()
	_e = PackedFloat32Array()
	_i = PackedInt32Array()
	_box()
	_cloth()
	_rail()
	_arms()
	_letters(letters)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _v
	arr[Mesh.ARRAY_NORMAL] = _n
	arr[Mesh.ARRAY_TEX_UV] = _uv
	arr[Mesh.ARRAY_COLOR] = _c
	arr[Mesh.ARRAY_CUSTOM0] = _e
	arr[Mesh.ARRAY_INDEX] = _i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, FORMAT)
	m.custom_aabb = AABB(Vector3(a - 1.7, 1.9, 0.0), Vector3(b - a + 3.4, 1.1, 1.9))
	made = m


func _put(p: Vector3, n: Vector3, uv: Vector2, col: Color, e: Vector4) -> int:
	_v.append(p)
	_n.append(n)
	_uv.append(uv)
	_c.append(col)
	_e.append_array([e.x, e.y, e.z, e.w])
	return _v.size() - 1


func _quads(first: int, nx: int, ny: int) -> void:
	for y in ny:
		for x in nx:
			var k := first + y * (nx + 1) + x
			_i.append_array([k, k + 1, k + nx + 1, k + 1, k + nx + 2, k + nx + 1])


## So weit wandert eine Stelle der Vorderkante bei voller Ausfahrt nach außen (auf Gehrung an einem Eckladen).
func _miter(x: float) -> float:
	var w := minf(2.0, (b - a) * 0.5)
	var e := 0.0
	if "l" in corner:
		e -= OUT * maxf(1.0 - (x - a) / w, 0.0)
	if "r" in corner:
		e += OUT * maxf(1.0 - (b - x) / w, 0.0)
	return e


func _cloth() -> void:
	var nx := clampi(ceili((b - a) / 0.16), 8, 84)
	var ny := 7
	var first := _v.size()
	for y in ny + 1:
		for x in nx + 1:
			var px := lerpf(a, b, float(x) / nx)
			_put(Vector3(px, 0, 0), Vector3.UP, Vector2(px, float(y) / ny), Color(1, 1, 1, 1), Vector4(1, _miter(px), 0, 0))
	_quads(first, nx, ny)
	first = _v.size()
	for y in 4:
		for x in nx + 1:
			var px := lerpf(a, b, float(x) / nx)
			_put(Vector3(px, -VALANCE * y / 3.0, 0), Vector3.BACK, Vector2(px, float(y) / 3.0), Color(1, 1, 1, 1), Vector4(2, _miter(px), 0, 0))
	_quads(first, nx, 3)


## Halb offener Kasten über der Rolle, innen die Rolle selbst, an den Enden Deckel und Konsolen.
func _box() -> void:
	var metal := Color(0.60, 0.61, 0.61)
	var prof: Array = [Vector2(2.70, 0.235), Vector2(2.835, 0.235), Vector2(2.852, 0.262), Vector2(2.852, 0.37), Vector2(2.836, 0.405), Vector2(2.80, 0.42), Vector2(2.752, 0.42)]
	_sweep(prof, a - 0.03, b + 0.03, metal)
	for x: float in [a - 0.03, b + 0.03]:
		var side := Vector3.LEFT if x < 0.0 else Vector3.RIGHT
		var mid := _put(Vector3(x, 2.79, 0.32), side, Vector2.ZERO, metal, Vector4.ZERO)
		var ring: Array = []
		for p: Vector2 in prof + [Vector2(2.70, 0.40)]:
			ring.append(_put(Vector3(x, p.x, p.y), side, Vector2.ZERO, metal, Vector4.ZERO))
		for k in ring.size():
			_i.append_array([mid, ring[k], ring[(k + 1) % ring.size()]])
	var roll: Array = []
	for k in 9:
		var w := TAU * k / 8.0
		roll.append(Vector2(ROLL.y + 0.036 * cos(w), ROLL.z + 0.036 * sin(w)))
	_sweep(roll, a, b, Color(0.34, 0.33, 0.31))


## Ein Querschnitt (y, z) an der Wand entlang gezogen.
func _sweep(prof: Array, x0: float, x1: float, col: Color, e := Vector4.ZERO) -> void:
	for k in prof.size() - 1:
		var p: Vector2 = prof[k]
		var q: Vector2 = prof[k + 1]
		var n := Vector3(0, q.y - p.y, -(q.x - p.x)).normalized()
		var first := _v.size()
		for pt: Vector2 in [p, q]:
			for x: float in [x0, x1]:
				_put(Vector3(x, pt.x, pt.y), n, Vector2.ZERO, col, Vector4(e.x, _miter(x) if e.x > 0.0 else 0.0, 0, 0))
		_quads(first, 1, 1)


func _rail() -> void:
	var prof: Array = []
	for k in 9:
		var w := TAU * k / 8.0 + 0.39
		prof.append(Vector2(0.026 * cos(w), 0.026 * sin(w)))
	var nodes := [a]
	var w0 := minf(2.0, (b - a) * 0.5)
	if w0 < b - a:
		nodes.append_array([a + w0, b - w0] if b - a > w0 * 2.0 + 0.01 else [a + w0])
	nodes.append(b)
	for k in nodes.size() - 1:
		_sweep(prof, nodes[k], nodes[k + 1], Color(0.66, 0.67, 0.67), Vector4(3, 0, 0, 0))


## Paare von Gelenkarmen, die Ellbogen eines Paars zeigen zueinander.
func _arms() -> void:
	var w := b - a
	var pairs := maxi(ceili(w / 5.2), 1)
	for k in pairs:
		var x0 := a + w * k / pairs + 0.24
		var x1 := a + w * (k + 1) / pairs - 0.24
		for s: Array in [[x0, 1.0], [x1, -1.0]]:
			_link(4, s[0], s[1], 0.022, 0.030)
			_link(5, s[0], s[1], 0.016, 0.024)
			_bracket(s[0])


func _link(teil: int, x: float, side: float, half: float, high: float) -> void:
	var col := Color(0.72, 0.72, 0.71)
	var e := Vector4(teil, x, side, LINK)
	var n := 8
	var first := _v.size()
	for k in [0.0, 1.0]:
		for j in n + 1:
			var w := TAU * j / n
			var c := Vector3(0, cos(w), sin(w))
			_put(Vector3(LINK * float(k), c.y * high * 0.6, c.z * half), c, Vector2.ZERO, col, e)
	_quads(first, n, 1)
	# Gelenk am Anfang des Glieds: eine kurze Trommel um die Hochachse
	var dark := Color(0.22, 0.22, 0.23)
	first = _v.size()
	for y: float in [-0.030, 0.030]:
		for j in n + 1:
			var w := TAU * j / n
			_put(Vector3(cos(w) * 0.027, y, sin(w) * 0.027), Vector3(cos(w), 0, sin(w)), Vector2.ZERO, dark, e)
	_quads(first, n, 1)
	for y: float in [-0.030, 0.030]:
		var mid := _put(Vector3(0, y, 0), Vector3(0, signf(y), 0), Vector2.ZERO, dark, e)
		for j in n:
			var w := TAU * j / n
			var w2 := TAU * (j + 1) / n
			var p := _put(Vector3(cos(w) * 0.027, y, sin(w) * 0.027), Vector3(0, signf(y), 0), Vector2.ZERO, dark, e)
			var q := _put(Vector3(cos(w2) * 0.027, y, sin(w2) * 0.027), Vector3(0, signf(y), 0), Vector2.ZERO, dark, e)
			_i.append_array([mid, p, q])


## Konsole, an der die Schulter eines Arms sitzt.
func _bracket(x: float) -> void:
	var col := Color(0.45, 0.46, 0.46)
	_sweep([Vector2(2.60, 0.235), Vector2(2.76, 0.235), Vector2(2.76, 0.31), Vector2(2.66, 0.36), Vector2(2.63, 0.31), Vector2(2.60, 0.235)], x - 0.035, x + 0.035, col)


func _letters(xy: PackedFloat32Array) -> void:
	var col := (Color8(240, 236, 226) if light_text else Color8(50, 46, 42)).srgb_to_linear()
	col.a = 0.0
	for k in range(0, xy.size(), 2):
		var x := xy[k]
		_i.append(_put(Vector3(x, xy[k + 1] - 0.1, 0.0035), Vector3.BACK, Vector2(x, 0), col, Vector4(2, _miter(x), 0, 0)))


## Das einfache Netz für alle fernen, in der Breite 1 (−0,5 bis 0,5).
static func far_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var quad := func(p: Array, nrm: Vector3, t: Array, teil: float) -> void:
		var k := v.size()
		for j in 4:
			v.append(p[j])
			n.append(nrm)
			uv.append(t[j])
			uv2.append(Vector2(teil, 0))
		idx.append_array([k, k + 1, k + 2, k, k + 2, k + 3])
	var t01 := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	quad.call([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0)], Vector3(0, 0.93, 0.365), t01, 1.0)
	var low := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 1), Vector2(0, 1)]
	quad.call([Vector3(-0.5, 0, 0.02), Vector3(0.5, 0, 0.02), Vector3(0.5, -0.2, 0.02), Vector3(-0.5, -0.2, 0.02)], Vector3(0, 0, 1), low, 2.0)
	quad.call([Vector3(-0.5, 2.85, 0.235), Vector3(0.5, 2.85, 0.235), Vector3(0.5, 2.85, 0.42), Vector3(-0.5, 2.85, 0.42)], Vector3.UP, t01, 0.0)
	quad.call([Vector3(-0.5, 2.85, 0.42), Vector3(0.5, 2.85, 0.42), Vector3(0.5, 2.75, 0.42), Vector3(-0.5, 2.75, 0.42)], Vector3.BACK, t01, 0.0)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
