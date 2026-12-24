class_name RescueHose
extends MeshInstance3D
## Der Feuerwehrschlauch: Er hängt vom Pumpenabgang zum Boden, liegt dort, wo die Person mit dem Strahlrohr gegangen ist, und steigt am Ende zum
## Strahlrohr auf. Beim Einrollen läuft das Ende den Weg zurück. Das Netz entsteht nur neu, wenn sich etwas bewegt hat.

const B := preload("res://scripts/rescue/rescue_balance.gd")
const SIDES := 6
const SLACK := 1.9                         # m vom Strahlrohr bis dorthin, wo der Schlauch den Boden berührt

var from := Vector3.ZERO                   # Pumpenabgang (Welt)
var trail := PackedVector3Array()          # Weg am Boden, erster Punkt unter dem Abgang
var tip := Vector3.ZERO                    # Ende am Strahlrohr
var tip_dir := Vector3.FORWARD             # dort läuft der Schlauch hinein
var pressure := 0.0                        # 0 leer und flach, 1 prall
var wet := false
var _drawn := Vector3.INF
var _drawn_n := -1
var _drawn_p := -1.0

static var _mat: StandardMaterial3D        # Farbe wie die Schlauchrolle in `geraete.glb`


func _init() -> void:
	name = "Schlauch"
	top_level = true
	visibility_range_end = 110.0
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(0.74, 0.70, 0.60)
		_mat.roughness = 0.75
	material_override = _mat


func begin(pump: Vector3, out: Vector3, ground: float) -> void:
	from = pump
	var foot := pump + out * 0.55
	trail = PackedVector3Array([Vector3(foot.x, ground, foot.z)])


## Der Schlauch folgt der Hand wie an der Leine: Das Ende am Boden rückt nach, sobald die Hand weiter als `reach_len` weg ist. So entstehen keine
## Schlingen, auch wenn sich die Person auf der Stelle dreht.
func drag(hand: Vector3, reach_len: float, ground: Callable) -> void:
	var last := trail[trail.size() - 1]
	var d := Vector3(hand.x - last.x, 0, hand.z - last.z)
	if d.length() < reach_len + B.HOSE_STEP:
		return
	var p := last + d.normalized() * B.HOSE_STEP
	p.y = ground.call(p + Vector3(0, 0.4, 0)) + 0.005
	trail.append(p)
	# unter Zug rutscht das Ende gerade: jede Ecke wandert ein Stück zur Mitte ihrer Nachbarn, das alte Stück bleibt liegen
	for k in range(maxi(trail.size() - 9, 1), trail.size() - 1):
		trail[k] = trail[k].lerp((trail[k - 1] + trail[k + 1]) * 0.5, 0.35)


## Das letzte Stück bis zum abgelegten Strahlrohr legt sich auf den Boden
func reach(end: Vector3) -> void:
	var a := trail[trail.size() - 1]
	var n := maxi(int(a.distance_to(end) / B.HOSE_STEP), 1)
	for k in range(1, n + 1):
		var t := float(k) / n
		var wave := (end - a).cross(Vector3.UP).normalized() * sin(t * PI * 2.0) * 0.09
		trail.append(a.lerp(end, t) + wave)


func length() -> float:
	var l := 0.0
	for k in trail.size() - 1:
		l += trail[k].distance_to(trail[k + 1])
	return l


## Punkt `d` Meter vom Wagen auf dem Weg
func at(d: float) -> Vector3:
	for k in trail.size() - 1:
		var l := trail[k].distance_to(trail[k + 1])
		if d <= l:
			return trail[k].lerp(trail[k + 1], d / maxf(l, 0.001))
		d -= l
	return trail[trail.size() - 1]


## Nur noch `d` Meter liegen (Einrollen)
func cut(d: float) -> void:
	var end := at(d)
	while trail.size() > 1 and length() > d + 0.001:
		var n := trail.size()
		if length() - trail[n - 2].distance_to(trail[n - 1]) >= d:
			trail.remove_at(n - 1)
		else:
			trail[n - 1] = end
			break


func redraw(held: bool) -> void:
	if tip.distance_to(_drawn) < 0.012 and trail.size() == _drawn_n and absf(pressure - _drawn_p) < 0.02:
		return
	_drawn = tip
	_drawn_n = trail.size()
	_drawn_p = pressure
	var r := B.HOSE_RADIUS * lerpf(0.72, 1.0, pressure)
	var up := Vector3(0, r, 0)
	var p := PackedVector3Array()
	var a := trail[0] + up
	for k in 7:                                  # vom Abgang in einem Bogen zum Boden
		var t := k / 6.0
		var c := Vector3(lerpf(from.x, a.x, 0.75), from.y, lerpf(from.z, a.z, 0.75))
		p.append(from.lerp(c, t).lerp(c.lerp(a, t), t))
	for k in range(1, trail.size()):
		p.append(trail[k] + up)
	if held:
		var b := p[p.size() - 1]
		var back := tip + tip_dir * 1.1 + Vector3(0, -0.11, 0)
		var low := Vector3(lerpf(b.x, back.x, 0.65), b.y + 0.02, lerpf(b.z, back.z, 0.65))
		for k in range(1, 9):
			var t := k / 8.0
			p.append(b.lerp(low, t).lerp(low.lerp(back, t), t))
		p.append(back.lerp(tip, 0.5))              # das Stück hinter dem Rohr hält gerade (dort greift die zweite Person)
		p.append(tip)
	_tube(p, r)


func _tube(p: PackedVector3Array, r: float) -> void:
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var ix := PackedInt32Array()
	var side := Vector3.RIGHT
	var n := p.size()
	for k in n:
		var d := (p[mini(k + 1, n - 1)] - p[maxi(k - 1, 0)])
		d = d.normalized() if d.length() > 0.0001 else Vector3.FORWARD
		side = (side - d * side.dot(d))
		side = side.normalized() if side.length() > 0.01 else d.cross(Vector3.UP).normalized()
		var u := side.cross(d)
		for s in SIDES:
			var w := TAU * s / SIDES
			var o := side * cos(w) + u * sin(w)
			v.append(p[k] + o * r)
			nm.append(o)
		if k > 0:
			var i := k * SIDES
			for s in SIDES:
				var t := (s + 1) % SIDES
				ix.append_array([i + s - SIDES, i + t, i + s, i + s - SIDES, i + t - SIDES, i + t])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_INDEX] = ix
	var m := mesh as ArrayMesh
	if m == null:
		m = ArrayMesh.new()
		mesh = m
	m.clear_surfaces()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


## Kurzes Stück zwischen zwei Punkten, hängt etwas durch (Schlauch am Feuerlöscher)
func link(a: Vector3, b: Vector3) -> void:
	if a.distance_to(_drawn) + b.distance_to(tip) < 0.004:
		return
	_drawn = a
	tip = b
	var low := (a + b) * 0.5 + Vector3(0, -0.16, 0)
	var p := PackedVector3Array()
	for k in 9:
		var t := k / 8.0
		p.append(a.lerp(low, t).lerp(low.lerp(b, t), t))
	_tube(p, 0.009)
