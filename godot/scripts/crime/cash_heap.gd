class_name CashHeap
extends Node3D
## Zusammengerafftes Geld (docs/ueberfaelle.md): lose, geknickte und zerknüllte Scheine. Erst liegen sie in den Fächern der Lade, dann stecken
## sie als Knäuel zwischen den Händen (`clutch`), dann fallen sie als Haufen auf die Theke (`spill`). Der Knoten steht auf der Ablage.

const SIZE := Vector2(0.066, 0.128)
const COLORS := [Color(0.80, 0.55, 0.36), Color(0.45, 0.57, 0.70), Color(0.74, 0.46, 0.42), Color(0.55, 0.64, 0.46)]
const KINDS := 6                       # verschieden geknickte Formen je Farbe

static var _meshes := {}
static var _bunch: ArrayMesh

var notes: Array[MeshInstance3D] = []
var ball: Array[Transform3D] = []      # Lage im Knäuel
var rest: Array[Transform3D] = []      # Lage im Haufen
var held := false
var frame := Transform3D.IDENTITY      # Mitte des Knäuels in der Welt, solange es gehalten wird
var _move: Array = []                  # [Schein, von, Dauer, Verzug, t, Ziel-Nummer]


## `count` Scheine in die Fächer der Lade legen. `half` = halbe Ablage, der Haufen bleibt darauf.
func fill(count: int, seed_value: int, tray: Node3D, slot: Callable, half: Vector2) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d|scheine" % seed_value)
	for i in count:
		var m := note(r.randi() % COLORS.size(), 0 if r.randf() < 0.2 else 1 + r.randi() % (KINDS - 1))
		tray.add_child(m)
		m.transform = (slot.call(i) as Transform3D) * Transform3D(Basis(Vector3.UP, r.randf_range(-0.12, 0.12)), Vector3(0, 0, r.randf_range(-0.008, 0.008)))
		notes.append(m)
		var dir := Vector3(r.randfn(), r.randfn(), r.randfn()).normalized()
		ball.append(Transform3D(Basis(Quaternion(dir, r.randf_range(0.5, 2.6))), Vector3(r.randf_range(-0.026, 0.026), r.randf_range(-0.05, 0.035), r.randf_range(-0.05, 0.05))))
	_heap(r, half)


## Den Haufen aufschichten: Jeder Schein legt sich schief auf das, was schon da liegt.
func _heap(r: RandomNumberGenerator, half: Vector2) -> void:
	var high := {}
	var room := Vector2(maxf(half.x - 0.045, 0.02), maxf(half.y - 0.03, 0.015))
	for i in notes.size():
		var spin := Basis(Vector3.UP, r.randf() * TAU) * Basis(Vector3(r.randfn(), 0, r.randfn()).normalized(), r.randf_range(0.05, 0.55))
		if r.randf() < 0.3:
			spin = spin * Basis(Vector3.RIGHT, PI)
		var at := Vector2(r.randfn(), r.randfn()) * 0.34
		at = at.limit_length(1.0) * room
		var up := 0.0
		var pts: PackedVector3Array = _points(notes[i].mesh)
		for p in pts:
			var q := spin * p + Vector3(at.x, 0, at.y)
			up = maxf(up, float(high.get(Vector2i(roundi(q.x / 0.022), roundi(q.z / 0.022)), 0.0)) + 0.0006 - q.y)
		var t := Transform3D(spin, Vector3(at.x, up, at.y))
		for p in pts:
			var q := t * p
			var c := Vector2i(roundi(q.x / 0.022), roundi(q.z / 0.022))
			high[c] = maxf(float(high.get(c, 0.0)), minf(q.y, up * 0.5 + 0.004) if q.y > 0.02 else q.y)
		rest.append(t)


static func _points(m: Mesh) -> PackedVector3Array:
	return m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


## Beide Hände greifen zu: Die Scheine rutschen in `time` s zu einem Knäuel zusammen.
func clutch(at: Transform3D, time: float) -> void:
	held = true
	frame = at
	_move.clear()
	for i in notes.size():
		notes[i].reparent(self)
		_move.append([notes[i], notes[i].global_transform, time * (0.6 + 0.4 * fposmod(i * 0.37, 1.0)), 0.0, 0.0, i])


## Fallen lassen: Der Haufen entsteht auf der Ablage.
func spill() -> void:
	held = false
	_move.clear()
	for i in notes.size():
		var far := fposmod(i * 0.618, 1.0)
		_move.append([notes[i], notes[i].global_transform, 0.15 + 0.13 * far, 0.05 * far, 0.0, i])


## `n` Scheine gehen unterwegs verloren und trudeln auf den Boden (`floor_at`: Höhe unter einem Punkt), sie gehören dann `to`.
func lose(n: int, to: Node3D, floor_at: Callable) -> void:
	for k in mini(n, notes.size() - 3):
		var m: MeshInstance3D = notes.pop_back()
		ball.pop_back()
		rest.pop_back()
		_move = _move.filter(func(e: Array) -> bool: return e[0] != m)
		m.reparent(to)
		var a := m.global_position + Vector3(0.05 - 0.13 * k, 0, 0)
		var y: float = floor_at.call(a)
		var fall := m.create_tween()
		var time := clampf((a.y - y) * 0.95, 0.12, 1.1)
		fall.set_parallel(true)
		fall.tween_property(m, "global_position:y", y + 0.004, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		fall.tween_property(m, "global_position:x", a.x, time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		fall.tween_property(m, "quaternion", Quaternion(Vector3.UP, 1.3 + 2.0 * k), time)


## Der Spieler rafft den Haufen zusammen, `u` 0..1.
func gather(u: float) -> void:
	_move.clear()
	for i in notes.size():
		if is_instance_valid(notes[i]):
			notes[i].transform = rest[i].interpolate_with(Transform3D(ball[i].basis, ball[i].origin * 0.7), u)


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	for e: Array in _move:
		if not is_instance_valid(e[0]):
			continue
		e[4] = float(e[4]) + delta
		var u := clampf((float(e[4]) - float(e[3])) / float(e[2]), 0.0, 1.0)
		var goal := frame * ball[e[5]] if held else global_transform * rest[e[5]]
		var n := e[0] as MeshInstance3D
		if held:
			n.global_transform = (e[1] as Transform3D).interpolate_with(goal, PoseLib.smooth01(u))
		else:
			var x := (e[1] as Transform3D).interpolate_with(goal, u)
			x.origin.y = lerpf((e[1] as Transform3D).origin.y, goal.origin.y, u * u)
			n.global_transform = x
	if not held:
		_move = _move.filter(func(e: Array) -> bool: return is_instance_valid(e[0]) and float(e[4]) - float(e[3]) < float(e[2]))


func settled() -> bool:
	return not held and _move.is_empty()


# --- Scheine ----------------------------------------------------------------------------------------------------------------------------

static func note(color: int, kind: int) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = "Schein"
	m.mesh = mesh_of(color, kind)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	HoldupAct.light_up(m)
	return m


## Ein Schein, lange Seite entlang Z. `kind` 0 glatt, sonst gewellt und geknickt, die letzten beiden zerknüllt.
static func mesh_of(color: int, kind: int) -> ArrayMesh:
	var key := color * 16 + kind
	if not _meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		add_note(st, COLORS[color], kind, Transform3D.IDENTITY)
		st.generate_normals()
		st.set_material(ClerkProps._material(false))
		_meshes[key] = st.commit()
	return _meshes[key]


static func add_note(st: SurfaceTool, col: Color, kind: int, xf: Transform3D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 900 + kind
	var nx := 6
	var nz := 10
	var bend := r.randf_range(3.0, 9.0) * (1.0 if kind % 2 == 0 else -1.0) if kind > 0 else 0.6
	var fold := r.randf_range(-0.02, 0.02)
	var steep := r.randf_range(0.35, 0.75) if kind > 0 else 0.0
	var wrinkle := 0.0085 if kind >= KINDS - 2 else (0.0018 if kind > 0 else 0.0003)
	var shrink := 0.80 if kind >= KINDS - 2 else 1.0
	var grid: Array[Vector3] = []
	for j in nz + 1:
		for i in nx + 1:
			var x := (float(i) / nx - 0.5) * SIZE.x * shrink
			var z := (float(j) / nz - 0.5) * SIZE.y * shrink
			grid.append(xf * Vector3(x, bend * z * z * 0.8 + maxf(z - fold, 0.0) * steep + r.randf_range(-wrinkle, wrinkle), z))
	st.set_smooth_group(-1)
	for j in nz:
		for i in nx:
			# Rand hell, Bild in der Mitte, Zahlenfeld dunkel: aus der Nähe ein Schein, erfunden
			var c := col.lightened(0.16)
			if i in [0, nx - 1] or j in [0, nz - 1]:
				c = col.lightened(0.42)
			elif j in [6, 7, 8]:
				c = col.lightened(0.58)
			elif j == 1 and i < 3:
				c = col.darkened(0.42)
			elif j in [3, 4]:
				c = col.darkened(0.08)
			st.set_color(c)
			var a := grid[j * (nx + 1) + i]
			var b := grid[j * (nx + 1) + i + 1]
			var d := grid[(j + 1) * (nx + 1) + i]
			var e := grid[(j + 1) * (nx + 1) + i + 1]
			for p: Vector3 in [a, b, d, b, e, d]:
				st.add_vertex(p)


## Ein Griff voll Scheine, wie man sie aus der Börse reißt: zusammengedrückt, nach vorn (−Z) aufgefächert.
static func bunch_mesh() -> ArrayMesh:
	if _bunch == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var r := RandomNumberGenerator.new()
		r.seed = 66
		for i in 5:
			var turn := Basis(Vector3.UP, (i - 2) * 0.24 + r.randf_range(-0.12, 0.12)) * Basis(Vector3(0, 0, 1), r.randf_range(-0.5, 0.5)) * Basis(Vector3.RIGHT, r.randf_range(-0.22, 0.22))
			add_note(st, COLORS[i % COLORS.size()], [1, 3, 4, 2, 5][i], Transform3D(turn, Vector3(0, 0, 0.045) + turn * Vector3(0, (i - 2) * 0.004, -0.055)))
		st.generate_normals()
		st.set_material(ClerkProps._material(false))
		_bunch = st.commit()
	return _bunch
