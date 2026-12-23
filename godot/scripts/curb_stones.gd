class_name CurbStones
extends Node3D
## Bordsteine als einzelne Steine in der Nähe des Betrachters (Auftrag 66, H). Reine Optik: Kollision, Wegenetz und Kleinleben lesen weiter die
## einfache Kante aus ground.glb. Die Lage der Steine kommt aus data/curbs.bin (tools/curbs.py, dort steht das Format). Je Zelle von 32 m
## rechnet ein anderer Faden ein Netz (ein Zeichenaufruf). Im selben Umkreis (`near_r`) lässt der Boden-Shader seine glatte Kante weg; der Umkreis
## reicht nie weiter als bis zur nächsten Zelle, die noch nicht fertig ist, so entsteht nie eine Lücke. Fehlt die Datei oder steht die Grafik auf
## „niedrig“ oder „alt“, bleibt überall die einfache Kante. `-- --steine=0` schaltet die Steine ab.

const PATH := "res://data/curbs.bin"
const MAGIC := 0x31425543
const RANGE := {2: 46.0, 1: 34.0}          # Umkreis je Güte der Grafikstufe
const KEEP := 20.0                          # so viel weiter weg wird eine Zelle erst wieder vergessen
const LOADS := 3                            # so viele Zellen rechnen zugleich
const GUTTER := 1
const LAWN := 2
const RAMP := 4
const CURVE := 8

const TOP := 0.1465                         # Oberseite im Mittel: 6 mm über dem Belag, damit nichts flimmert
const WIDTH := 0.152
const GAP := 0.004                          # halbe Fuge
const CHIP_SHARE := 0.2                    # Anteil der Steine mit ausgebrochener Ecke, ...
const NICK_SHARE := 0.1                    # ... mit einer Kerbe in der Mitte ...
const WORN_SHARE := 0.12                    # ... und rund gefahrener Kante
const GUTTER_WIDTH := 0.34

static var data := PackedByteArray()
static var index := {}                      # Zelle -> [erster Stein, Anzahl]
static var cell_size := 32.0
static var first := 0                       # Anfang der Steine in `data`

var on := true
var near_r := 0.0
var stones_shown := 0
var _cells := {}                            # Zelle -> {task, arrays, node, count}
var _mat: ShaderMaterial
var _edge: Array[ShaderMaterial] = []


static func read(path := PATH) -> bool:
	data = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	index = {}
	if data.size() < 16 or data.decode_u32(0) != MAGIC:
		data = PackedByteArray()
		return false
	var n := data.decode_u32(4)
	cell_size = data.decode_float(12)
	for i in n:
		var o := 16 + i * 12
		index[Vector2i(data.decode_s16(o), data.decode_s16(o + 2))] = [data.decode_u32(o + 4), data.decode_u32(o + 8)]
	first = 16 + n * 12
	return true


func _ready() -> void:
	_mat = Mats.curb_stone()
	_edge = [Mats.ground("curb"), Mats.ground("gutter"), _mat]
	on = read() and not OS.get_cmdline_user_args().has("--steine=0")
	_push(Vector2.ZERO)


func _exit_tree() -> void:
	for k: Vector2i in _cells:
		if int(_cells[k]["task"]) >= 0:
			WorkerThreadPool.wait_for_task_completion(int(_cells[k]["task"]))
	_cells.clear()


func wanted_range() -> float:
	if not on or not GrafikProbe.on:
		return 0.0
	var guete := 2
	if GraphicsLevel.current != null:
		guete = int(GraphicsLevel.LADDER[GraphicsLevel.current.step]["guete"])
	return float(RANGE.get(guete, 0.0))


func _process(_delta: float) -> void:
	var at := StreamCells.find_view(self, Vector3.ZERO)
	_update(Vector2(at.x, at.z), at.y)


func _update(p: Vector2, height: float) -> void:
	var reach := wanted_range()
	if height > reach or height < -3.0:       # von oben (Übersicht) und in der U-Bahn reicht die einfache Kante
		reach = 0.0
	var free := reach
	var running := 0
	var missing: Array = []
	if reach > 0.0:
		var lo := Vector2i(((p - Vector2.ONE * reach) / cell_size).floor())
		var hi := Vector2i(((p + Vector2.ONE * reach) / cell_size).floor())
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				var k := Vector2i(x, z)
				var d := _distance(k, p)
				if d > reach or not index.has(k):
					continue
				if not _cells.has(k):
					missing.append([d, k])
					free = minf(free, d)
				elif _cells[k]["node"] == null:
					free = minf(free, d)
	for k: Vector2i in _cells.keys():
		var c: Dictionary = _cells[k]
		if int(c["task"]) >= 0:
			if WorkerThreadPool.is_task_completed(int(c["task"])):
				WorkerThreadPool.wait_for_task_completion(int(c["task"]))
				c["task"] = -1
				_show(c)
			else:
				running += 1
		elif _distance(k, p) > reach + KEEP:
			if c["node"] != null:
				(c["node"] as Node).queue_free()
				stones_shown -= int(c["count"])
			_cells.erase(k)
	missing.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for m: Array in missing:
		if running >= LOADS:
			break
		running += 1
		var e: Array = index[m[1]]
		var c := {"task": -1, "arrays": [], "node": null, "count": e[1]}
		_cells[m[1]] = c
		c["task"] = WorkerThreadPool.add_task(func() -> void: c["arrays"] = build(m[1]), false, "Bordsteine")
	near_r = free if free > 8.0 else 0.0
	_push(p)


func _distance(k: Vector2i, p: Vector2) -> float:
	var lo := Vector2(k) * cell_size
	return p.distance_to(p.clamp(lo, lo + Vector2.ONE * cell_size))


func _push(p: Vector2) -> void:
	for m in _edge:
		m.set_shader_parameter("near_at", p)
		m.set_shader_parameter("near_r", near_r)
	visible = near_r > 0.0


func _show(c: Dictionary) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, c["arrays"])
	mesh.surface_set_material(0, _mat)
	c["arrays"] = []
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	c["node"] = mi
	stones_shown += int(c["count"])


## Netz einer Zelle (läuft im Hintergrund, fasst keine Knoten an).
static func build(k: Vector2i) -> Array:
	var out := Builder.new()
	var e: Array = index.get(k, [0, 0])
	var mid := (Vector2(k) + Vector2(0.5, 0.5)) * cell_size
	for i in int(e[1]):
		var o := first + (int(e[0]) + i) * 16
		var a := mid + Vector2(data.decode_s16(o), data.decode_s16(o + 2)) / 500.0
		var b := mid + Vector2(data.decode_s16(o + 4), data.decode_s16(o + 6)) / 500.0
		var na := Vector2.from_angle(data.decode_s16(o + 8) / 10000.0) * (data.decode_u8(o + 12) / 100.0)
		var nb := Vector2.from_angle(data.decode_s16(o + 10) / 10000.0) * (data.decode_u8(o + 13) / 100.0)
		out.stone(a, b, na, nb, data.decode_u8(o + 14), data.decode_u8(o + 15))
	return out.arrays()


class Builder:
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var rng := RandomNumberGenerator.new()

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = pos
		a[Mesh.ARRAY_NORMAL] = nor
		a[Mesh.ARRAY_COLOR] = col
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_INDEX] = idx
		return a

	## Ein Stein von `a` nach `b`; `na`, `nb` zeigen zur Fahrbahn (mit Gehrung), `marks` und `dice` aus curbs.bin.
	func stone(a: Vector2, b: Vector2, na: Vector2, nb: Vector2, marks: int, dice: int) -> void:
		rng.seed = hash(Vector3i(roundi(a.x * 50.0), roundi(a.y * 50.0), dice))
		var ln := a.distance_to(b)
		var info := Vector2(ln, dice / 255.0)
		var ton := rng.randf()
		var moos := clampf(rng.randf_range(-0.5, 1.0), 0.0, 1.0)
		var lawn := (marks & CurbStones.LAWN) != 0
		var high := (0.2165 if lawn else CurbStones.TOP) + rng.randf_range(-0.0025, 0.005) + (rng.randf_range(0.004, 0.009) if rng.randf() < 0.1 and not lawn else 0.0)
		var tilt := rng.randf_range(-0.0025, 0.0025)
		var push := rng.randf_range(-0.003, 0.004) if not lawn else 0.012
		var r := 0.012 if lawn else rng.randf_range(0.02, 0.032)
		if not lawn and rng.randf() < CurbStones.WORN_SHARE:
			r = rng.randf_range(0.04, 0.055)
		var line := PackedVector2Array([Vector2(-CurbStones.WIDTH, high), Vector2(push - r, high), Vector2(push - r * 0.45, high - r * 0.16),
				Vector2(push - r * 0.1, high - r * 0.55), Vector2(push, high - r * 1.15), Vector2(push + 0.006, -0.02)])
		# Querschnitte entlang des Steins: [Lage 0..1, Tiefe des Bruchs]
		var cuts: Array = [[0.0, 0.0], [1.0, 0.0]]
		var free := (marks & (CurbStones.LAWN | CurbStones.RAMP)) == 0 and ln > 0.35
		var dice2 := rng.randf()
		if free and dice2 < CurbStones.CHIP_SHARE:
			var c := rng.randf_range(0.06, 0.2) / ln
			var deep := rng.randf_range(0.02, 0.065)
			cuts = [[0.0, deep], [c * 0.55, deep * rng.randf_range(0.6, 0.95)], [c, 0.0], [1.0, 0.0]]
			if rng.randf() < 0.5:
				cuts = [[0.0, 0.0], [1.0 - c, 0.0], [1.0 - c * 0.55, cuts[1][1]], [1.0, deep]]
		elif free and dice2 < CurbStones.CHIP_SHARE + CurbStones.NICK_SHARE:
			var m := rng.randf_range(0.25, 0.7)
			var w := rng.randf_range(0.03, 0.09) / ln
			cuts = [[0.0, 0.0], [m - w, 0.0], [m, rng.randf_range(0.015, 0.035)], [m + w * 0.8, 0.0], [1.0, 0.0]]
		if ln > 0.3 and not lawn:
			cuts = _rough(cuts, ln)
		var fuge := CurbStones.GAP / ln
		var start := pos.size()
		for q: Array in cuts:
			var t: float = clampf(q[0], fuge, 1.0 - fuge)
			var deep: float = q[1]
			var prof := line.duplicate()
			if deep > 0.0:
				prof[1] += Vector2(-deep, 0.0)
				prof[2] = Vector2(push - deep * 0.72, high - deep * 0.42)
				prof[3] = Vector2(push - deep * 0.3, high - deep * 0.95)
				prof[4] = Vector2(push + 0.001, high - deep * 1.35 - 0.012)
			var at := a.lerp(b, t)
			var n := na.lerp(nb, t)
			var far := 0.0
			for i in prof.size():
				var v := prof[i]
				if i > 0:
					far += v.distance_to(prof[i - 1])
				var up := Vector2.ZERO
				if i > 0:
					up += _side(v - prof[i - 1])
				if i < prof.size() - 1:
					up += _side(prof[i + 1] - v) if i > 0 else _side(prof[1] - v)
				up = up.normalized()
				var flat := n.normalized()
				pos.append(Vector3(at.x + n.x * v.x, v.y + (tilt * (t - 0.5) * 2.0 if i < 5 else 0.0), at.y + n.y * v.x))
				nor.append(Vector3(flat.x * up.x, up.y, flat.y * up.x))
				col.append(Color(0.0, ton, 1.0 if deep > 0.0 and i > 0 and i < 5 else 0.0, moos))
				uv.append(Vector2(t * ln, far))
				uv2.append(info)
		_faces(start, cuts.size(), line.size())
		# Mörtel in den Fugen, etwas zurückgesetzt
		start = pos.size()
		var bed := PackedVector2Array([Vector2(-CurbStones.WIDTH - 0.006, high - 0.02), Vector2(-0.05, high - 0.024), Vector2(-0.034, 0.03), Vector2(-0.006, -0.02)])
		for t: float in [0.0, 1.0]:
			var at := a.lerp(b, t)
			var n := na.lerp(nb, t)
			for i in 4:
				pos.append(Vector3(at.x + n.x * bed[i].x, bed[i].y, at.y + n.y * bed[i].x))
				nor.append(Vector3(0, 1, 0) if i < 2 else Vector3(n.x, 0, n.y).normalized())
				col.append(Color(1.0, ton, 0.0, moos))
				uv.append(Vector2(t * ln, 0.0))
				uv2.append(info)
		_faces(start, 2, 4)
		if (marks & CurbStones.GUTTER) != 0:
			start = pos.size()
			for t: float in [0.0, 1.0]:
				var at := a.lerp(b, t)
				var n := na.lerp(nb, t)
				for w: float in [0.0, CurbStones.GUTTER_WIDTH]:
					pos.append(Vector3(at.x + n.x * w, 0.0135 if w == 0.0 else 0.005, at.y + n.y * w))
					nor.append(Vector3(0, 1, 0))
					col.append(Color(0.5, ton, 0.0, moos))
					uv.append(Vector2(t * ln, w))
					uv2.append(info)
			_faces(start, 2, 2)

		_growth(a, b, na, nb, marks, moos, info, high)

	## Kleine Abplatzer und Unebenheiten zwischen den großen Brüchen: Keine Kante läuft schnurgerade.
	func _rough(cuts: Array, ln: float) -> Array:
		var out: Array = []
		for i in cuts.size():
			var q: Array = cuts[i]
			out.append([q[0], maxf(float(q[1]), 0.001 + 0.004 * rng.randf())])
			if i == cuts.size() - 1:
				break
			var span: float = (float(cuts[i + 1][0]) - float(q[0])) * ln
			var n := int(span / 0.2)
			for k in n:
				var t := (k + rng.randf_range(0.25, 0.75)) / n
				var deep := 0.001 + 0.006 * rng.randf() * rng.randf()
				if rng.randf() < 0.22:
					deep = rng.randf_range(0.008, 0.022)
				deep = maxf(deep, 0.0)
				out.append([lerpf(q[0], cuts[i + 1][0], t), lerpf(q[1], cuts[i + 1][1], t) + deep])
		return out

	## Was in den Fugen und am Fuß der Kante hängen bleibt: Grasbüschel, Laub, an manchen Stellen mehr, an anderen nichts.
	func _growth(a: Vector2, b: Vector2, na: Vector2, nb: Vector2, marks: int, moos: float, info: Vector2, high: float) -> void:
		var gutter := (marks & CurbStones.GUTTER) != 0
		if rng.randf() < 0.06 + 0.6 * moos * moos:
			for k in rng.randi_range(6, 14):                              # Halme: aus der Fuge oben, meist am Fuß
				var foot := rng.randf() < 0.75
				var at := a + na * (rng.randf_range(0.004, 0.02) if foot else -rng.randf_range(0.0, 0.12))
				at += (b - a).normalized() * rng.randf_range(-0.035, 0.035) * (2.0 if foot else 0.2)
				var lean := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.01, 0.04)
				if foot and lean.dot(na) < 0.0:
					lean = -lean
				_blade(at, 0.005 if foot else high - 0.015, lean, rng.randf_range(0.03, 0.085))
		if gutter and rng.randf() < 0.4:
			for k in rng.randi_range(1, 6):                              # Laub und Papierchen
				var t := rng.randf()
				var at := a.lerp(b, t) + na.lerp(nb, t) * (0.02 + 0.2 * rng.randf() * rng.randf())
				var x := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.014, 0.028)
				var y := x.orthogonal() * 0.62
				_piece([at - x, at - y, at + x, at + y], 0.019 + rng.randf() * 0.006, Vector2(-2.0, rng.randf()), Color(0, rng.randf(), 0, 0))

	func _piece(c: Array, y: float, info: Vector2, tint: Color) -> void:
		var start := pos.size()
		var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for i in 4:
			pos.append(Vector3(c[i].x, y + (0.006 if info.x == -2.0 and i % 2 == 0 else 0.0), c[i].y))
			nor.append(Vector3.UP)
			col.append(tint)
			uv.append(uvs[i])
			uv2.append(info)
		var up: bool = (c[1] - c[0]).cross(c[2] - c[0]) < 0.0
		idx.append_array([start, start + 2, start + 1, start, start + 3, start + 2] if up else [start, start + 1, start + 2, start, start + 2, start + 3])

	func _blade(at: Vector2, y: float, lean: Vector2, tall: float) -> void:
		var side := lean.orthogonal().normalized() * 0.0036
		var start := pos.size()
		var tone := rng.randf()
		var tip := at + lean
		for v: Vector3 in [Vector3(at.x - side.x, y, at.y - side.y), Vector3(at.x + side.x, y, at.y + side.y), Vector3(tip.x, y + tall, tip.y)]:
			pos.append(v)
			nor.append(Vector3(lean.x, 0.05, lean.y).normalized())
			col.append(Color(0, tone, 0, 0))
			uv.append(Vector2(0, (v.y - y) / tall))
			uv2.append(Vector2(-1, 0))
		idx.append_array([start, start + 1, start + 2, start, start + 2, start + 1])

	## Flächen zwischen aufeinanderfolgenden Querschnitten mit je `n` Punkten (hinten nach vorn), Vorderseite nach oben bzw. zur Fahrbahn.
	func _faces(start: int, sections: int, n: int) -> void:
		for s in sections - 1:
			for i in n - 1:
				var p := start + s * n + i
				idx.append_array([p, p + n, p + 1, p + 1, p + n, p + n + 1])

	static func _side(d: Vector2) -> Vector2:
		return Vector2(-d.y, d.x).normalized()        # Profil läuft von hinten nach vorn unten: links davon ist außen
