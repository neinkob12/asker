class_name Halme
extends Node3D
## Echte Halme um den Betrachter (Auftrag 67, docs/wiesen.md). data/wiese.bin sagt auf 12,5 cm genau, wo Gras wächst; je Kachel von 8 m rechnet
## ein anderer Faden die Büschel aus (fester Zufall je Kachel), jede Kachel ist ein MultiMesh. Die Büschel sind nach Rang sortiert: Mit dem Abstand
## sinkt, wie viele gezeichnet werden (`share`), und der Shader lässt genau diese vorher im Boden verschwinden. Nichts ploppt auf.
## `press` legt Halme um; das tun Spieler, Leute, Reifen und Liegende von selbst (`_walkers`).

const PATH := "res://data/wiese.bin"
const TILE := 8.0
const RECORD := 4 + 512 + 768
const STRIDE := 16                         # Zahlen je Büschel im MultiMesh: Lage (12) und eigene Werte (4)
const PRESS_SIZE := 32.0
const PRESS_CELLS := 160
const PRESS_HALF := PRESS_CELLS >> 1
const NEVER := -10000.0
const LYING := [2, 4, 12]                  # Pedestrian.State: RAGDOLL, KO, DEAD (Zahlen, weil Prüfskripte ohne Autoloads diese Datei laden)
const BONES := ["DEF-hips", "DEF-spine.002", "DEF-head", "DEF-shin.L", "DEF-shin.R", "DEF-forearm.L", "DEF-forearm.R"]

static var raw := PackedByteArray()
static var index := {}                     # Kachel -> Anfang in `raw`

static var _wet := 0.0
static var _mat: ShaderMaterial

var on := true
var tufts := 0                             # Büschel in fertigen Kacheln
var drawn := 0                             # davon gezeichnet (Rang)
var clock := 0.0
var _cells := {}                           # Kachel -> {task, data, n, node, flowers}
var _mesh: ArrayMesh
var _light: ArrayMesh                      # dieselben Halme aus je einem Dreieck, für Kacheln weiter weg
var triangles := 0                         # der Halme rundum (im Bild ist davon etwa ein Drittel)
var _flower: ArrayMesh
var _missing := 0                          # Kacheln in Reichweite, die noch niemand rechnet
var _press: Image
var _press_tex: ImageTexture
var _press_mid := Vector2i.ZERO
var _press_dirty := false
var _press_t := 0.0
var _last_foot := {}                       # Kennung -> letzte Stelle


static func read() -> bool:
	index = {}
	raw = PackedByteArray()
	var f := FileAccess.get_file_as_bytes(PATH) if FileAccess.file_exists(PATH) else PackedByteArray()
	if f.size() < 8:
		return false
	raw = f.slice(4).decompress(f.decode_u32(0), FileAccess.COMPRESSION_GZIP)
	if raw.size() < 8 or raw.slice(0, 4).get_string_from_ascii() != "WIE1":
		raw = PackedByteArray()
		return false
	for i in raw.decode_u32(4):
		var o := 8 + i * RECORD
		index[Vector2i(raw.decode_s16(o), raw.decode_s16(o + 2))] = o + 4
	return true


## Darf hier ein Halm stehen (Weltlage)?
static func grows_at(x: float, z: float) -> bool:
	var k := Vector2i(floori(x / TILE), floori(z / TILE))
	if not index.has(k):
		return false
	var fx := clampi(int((x / TILE - k.x) * 64.0), 0, 63)
	var fz := clampi(int((z / TILE - k.y) * 64.0), 0, 63)
	var bit := fz * 64 + fx
	return (raw[int(index[k]) + (bit >> 3)] >> (bit & 7)) & 1 == 1


## Steht der Baum hier in einer Wiese (und nicht in einer Baumscheibe im Pflaster)?
static func in_lawn(x: float, z: float) -> bool:
	var n := 0
	for i in 8:
		var q := Vector2.from_angle(TAU * i / 8.0) * 1.15
		if grows_at(x + q.x, z + q.y) and height_at(x + q.x, z + q.y) < 0.163:
			n += 1
	return n >= 3


## Höhe des Bodens dort (nur, wo Gras wächst).
static func height_at(x: float, z: float) -> float:
	var k := Vector2i(floori(x / TILE), floori(z / TILE))
	if not index.has(k):
		return 0.0
	var c := clampi(int((z / TILE - k.y) * 16.0), 0, 15) * 16 + clampi(int((x / TILE - k.x) * 16.0), 0, 15)
	return raw[int(index[k]) + 512 + 512 + c] / 200.0


func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = Mats.shader("halm")
	Wiese.dress(_mat)
	_mat.set_shader_parameter("wetness", _wet)
	_mat.set_shader_parameter("bild", load(Wiese.DIR + "halme.png"))
	_mesh = blades(6)
	_light = blades(6, true)
	_flower = flower()
	_press = Image.create_empty(PRESS_CELLS, PRESS_CELLS, false, Image.FORMAT_RGF)
	_press.fill(Color(0, NEVER, 0))
	_press_tex = ImageTexture.create_from_image(_press)
	_mat.set_shader_parameter("druck", _press_tex)
	if index.is_empty():
		read()
	on = not index.is_empty() and not OS.get_cmdline_user_args().has("--halme=0")
	Wiese.set_wind(WieseBalance.CALM)


func _exit_tree() -> void:
	for k: Vector2i in _cells:
		if int(_cells[k]["task"]) >= 0:
			PoolWait.done(int(_cells[k]["task"]))
	_cells.clear()


static func set_wet(v: float) -> void:
	_wet = v
	if _mat != null:
		_mat.set_shader_parameter("wetness", v)


func level() -> Dictionary:
	if not on or not Wiese.on:
		return {}
	var guete := 2
	if GraphicsLevel.current != null:
		guete = int(GraphicsLevel.LADDER[GraphicsLevel.current.step]["guete"])
	return WieseBalance.LEVELS.get(guete, {})


## Anteil der Büschel, die in diesem Abstand noch stehen (gleiche Rechnung wie in halm.gdshader).
static func share(d: float, reach: float) -> float:
	return clampf(pow(clampf(1.0 - d / reach, 0.0, 1.0), 1.5) * 1.18, 0.0, 1.0)


func _process(delta: float) -> void:
	clock += delta
	var at := StreamCells.find_view(self, Vector3.ZERO)
	update(at)
	_mat.set_shader_parameter("uhr", clock)
	_press_t -= delta
	if _press_t <= 0.0 and visible:
		_press_t = WieseBalance.PRESS_EVERY
		_follow(at)
		_walkers(at)
		if _press_dirty:
			_press_tex.update(_press)
			_press_dirty = false


## Rechnet noch eine Kachel (für Prüfungen und Bilder)?
func busy() -> bool:
	return _missing > 0 or _cells.values().any(func(c: Dictionary) -> bool: return int(c["task"]) >= 0)


func update(at: Vector3) -> void:
	var l := level()
	var reach := float(l.get("range", 0.0))
	if at.y > WieseBalance.MAX_HEIGHT or at.y < -3.0:
		reach = 0.0
	visible = reach > 0.0
	var lawn := Mats.ground("lawn")
	lawn.set_shader_parameter("weite", reach)
	lawn.set_shader_parameter("uhr", clock)
	lawn.set_shader_parameter("druck", _press_tex)
	lawn.set_shader_parameter("blick", Vector2(at.x, at.z))
	_mat.set_shader_parameter("weite", maxf(reach, 0.1))
	_mat.set_shader_parameter("blick", at)
	var p := Vector2(at.x, at.z)
	var running := 0
	var shows := WieseBalance.SHOWS_PER_FRAME
	drawn = 0
	triangles = 0
	_missing = 0
	for k: Vector2i in _cells.keys():
		var c: Dictionary = _cells[k]
		var d := _distance(k, p)
		if int(c["task"]) >= 0:
			if WorkerThreadPool.is_task_completed(int(c["task"])):
				if shows > 0:
					shows -= 1
					PoolWait.done(int(c["task"]))
					c["task"] = -1
					_show(k, c)
			else:
				running += 1
		elif d > reach + WieseBalance.KEEP or float(c["per_m2"]) != float(l.get("per_m2", 0.0)):
			for part: Node in [c["node"], c["flowers"]]:
				if part != null:
					part.queue_free()
			tufts -= int(c["n"])
			_cells.erase(k)
			continue
		if c["node"] != null:
			var node: MultiMeshInstance3D = c["node"]
			var want := ceili(share(d, reach) * int(c["n"])) if reach > 0.0 else 0
			node.visible = want > 0
			if want > 0 and node.multimesh.visible_instance_count != want:
				node.multimesh.visible_instance_count = want
			drawn += want
			var far := d > WieseBalance.LIGHT_FROM
			var mesh := _light if far else _mesh
			if node.multimesh.mesh != mesh:
				node.multimesh.mesh = mesh
			triangles += want * (6 if far else 18)
			if c["flowers"] != null:
				(c["flowers"] as Node3D).visible = d < reach
	if reach <= 0.0:
		return
	var missing: Array = []
	var lo := Vector2i(((p - Vector2.ONE * reach) / TILE).floor())
	var hi := Vector2i(((p + Vector2.ONE * reach) / TILE).floor())
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var k := Vector2i(x, z)
			if index.has(k) and not _cells.has(k):
				var d := _distance(k, p)
				if d < reach:
					missing.append([d, k])
	_missing = missing.size()
	missing.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for m: Array in missing:
		if running >= WieseBalance.JOBS:
			break
		running += 1
		var c := {"task": -1, "data": [], "n": 0, "node": null, "flowers": null, "per_m2": float(l["per_m2"])}
		var key: Vector2i = m[1]
		_cells[key] = c
		c["task"] = WorkerThreadPool.add_task(func() -> void: c["data"] = build(key, float(c["per_m2"])), false, "Halme")


static func _distance(k: Vector2i, p: Vector2) -> float:
	var lo := Vector2(k) * TILE
	return p.distance_to(p.clamp(lo, lo + Vector2.ONE * TILE))


func _show(k: Vector2i, c: Dictionary) -> void:
	var d: Array = c["data"]
	c["data"] = []
	c["n"] = int(d[1])
	tufts += int(d[1])
	if int(d[1]) == 0:
		return
	c["node"] = _instance(k, _mesh, d[0], d[1])
	if int(d[3]) > 0:
		c["flowers"] = _instance(k, _flower, d[2], d[3])


func _instance(k: Vector2i, mesh: Mesh, buffer: PackedFloat32Array, n: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.buffer = buffer
	mm.custom_aabb = AABB(Vector3(-0.4, -0.1, -0.4), Vector3(TILE + 0.8, 0.8, TILE + 0.8))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(k.x * TILE, 0.0, k.y * TILE)
	add_child(mi)
	return mi


## Büschel und Blümchen einer Kachel (läuft im Hintergrund, fasst keine Knoten an): [Puffer, Zahl, Puffer der Blümchen, Zahl].
static func build(k: Vector2i, per_m2: float) -> Array:
	var o := int(index[k])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k)
	var tries := int(per_m2 * TILE * TILE)
	var out := PackedFloat32Array()
	out.resize(tries * STRIDE)
	var flowers := PackedFloat32Array()
	var n := 0
	var nf := 0
	for i in tries:
		var bit := rng.randi() & 4095
		if (raw[o + (bit >> 3)] >> (bit & 7)) & 1 == 0:
			continue
		var fx := bit & 63
		var fz := bit >> 6
		var c := (fz >> 2) * 16 + (fx >> 2)
		var worn := raw[o + 512 + c] / 255.0
		if rng.randf() < worn * 0.85:
			continue
		var x := (fx + rng.randf()) * 0.125
		var z := (fz + rng.randf()) * 0.125
		var leaves := raw[o + 768 + c] / 255.0
		var h := (0.75 + 0.55 * rng.randf()) * (1.0 - 0.5 * worn) * (1.0 - 0.15 * leaves)
		if rng.randf() < 0.025:
			h *= 1.8                                  # ein paar wilde Büschel, die der Mäher stehen ließ
		var y := raw[o + 1024 + c] / 200.0
		_put(out, n * STRIDE, x, y, z, rng, float(i) / tries, h)
		n += 1
		if worn < 0.3 and rng.randf() < WieseBalance.FLOWER_SHARE and _patch(k.x * TILE + x, k.y * TILE + z):
			flowers.resize((nf + 1) * STRIDE)
			_put(flowers, nf * STRIDE, x, y, z, rng, rng.randf() * 0.35, 0.8 + 0.5 * rng.randf())
			flowers[nf * STRIDE + 15] = 0.0
			nf += 1
	out.resize(n * STRIDE)
	return [out, n, flowers, nf]


static func _put(out: PackedFloat32Array, o: int, x: float, y: float, z: float, rng: RandomNumberGenerator, rank: float, h: float) -> void:
	var a := rng.randf() * TAU
	var s := rng.randf_range(0.85, 1.25)
	var co := cos(a) * s
	var si := sin(a) * s
	out[o] = co
	out[o + 2] = si
	out[o + 3] = x
	out[o + 5] = 1.0
	out[o + 7] = y
	out[o + 8] = -si
	out[o + 10] = co
	out[o + 11] = z
	out[o + 12] = rank
	out[o + 13] = h
	out[o + 14] = rng.randf()
	out[o + 15] = 1.0 if rng.randf() < 0.05 + 0.12 * WieseBalance.HERBST else 0.0      # trockenes Büschel


## Blümchen stehen in Flecken beieinander.
static func _patch(x: float, z: float) -> bool:
	return sin(x * 0.31 + 1.3 * sin(z * 0.17)) + sin(z * 0.27 + 1.7 * sin(x * 0.13)) > 1.05


## Ein Büschel: `count` gebogene Halme, je drei Dreiecke (`light`: eines, gleicher Fuß und gleiche Spitze). UV zeigt auf einen Halm im Bild, UV2.x = Höhe 0 bis 1.
static func blades(count: int, light := false) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 67
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in count:
		var a := TAU * (b + rng.randf_range(-0.3, 0.3)) / count
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-out.z, 0.0, out.x).rotated(Vector3.UP, rng.randf_range(-0.9, 0.9))
		var foot := out * rng.randf_range(0.015, 0.14)
		var h := rng.randf_range(0.045, 0.115)
		var lean := out * h * rng.randf_range(0.15, 0.7)
		var w := rng.randf_range(0.0045, 0.0075)
		var u := (rng.randi() % 8) / 8.0
		var pts: Array = []
		for t: Array in [[0.0, 1.0], [0.55, 0.85], [1.0, 0.0]]:
			var f: float = t[0]
			var mid := foot + lean * f * f + Vector3(0.0, h * f, 0.0)
			for s: float in ([-1.0, 1.0] if t[1] > 0.0 else [0.0]):
				pts.append([mid + side * w * s * float(t[1]), Vector2(u + 0.0625 + 0.05 * s, 1.0 - f * 0.96 - 0.02), f])
		for i: int in ([0, 1, 4] if light else [0, 1, 3, 0, 3, 2, 2, 3, 4]):
			st.set_color(Color(1, 1, 1, 0))
			st.set_normal(side.cross(Vector3.UP).normalized())
			st.set_uv(pts[i][1])
			st.set_uv2(Vector2(pts[i][2], 0.0))
			st.add_vertex(pts[i][0])
	st.index()
	return st.commit()


## Gänseblümchen: Stängel, weiße Blütenblätter, gelbe Mitte.
static func flower() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add := func(p: Vector3, c: Color, f: float) -> void:
		st.set_color(c)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.05, 0.5))
		st.set_uv2(Vector2(f, 0.0))
		st.add_vertex(p)
	var top := Vector3(0.006, 0.105, 0.004)
	for p: Vector3 in [Vector3(-0.0016, 0, 0), Vector3(0.0016, 0, 0), top]:
		add.call(p, Color(0.09, 0.13, 0.035, 1.0), p.y / 0.105)
	for i in 9:
		var a := TAU * i / 9.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x) * 0.0042
		var tip := top + dir * 0.0135 + Vector3(0, 0.0015, 0)
		for p: Vector3 in [top, tip - side, tip + side]:
			add.call(p, Color(0.78, 0.76, 0.72, 1.0), 1.0)
	for i in 5:
		var a := TAU * i / 5.0
		var b := TAU * (i + 1) / 5.0
		for p: Vector3 in [top + Vector3(0, 0.004, 0), top + Vector3(cos(a) * 0.0048, 0.002, sin(a) * 0.0048), top + Vector3(cos(b) * 0.0048, 0.002, sin(b) * 0.0048)]:
			add.call(p, Color(0.8, 0.5, 0.04, 1.0), 1.0)
	st.index()
	return st.commit()


# ---------------------------------------------------------------------------------------------------- Tritte

## Legt die Halme um `at` in Richtung `dir` um. `force` 0 bis 1: ein Schritt richtet sich in Sekunden wieder auf, eine Reifenspur bleibt eine Weile.
func press(at: Vector3, radius: float, dir: Vector3, force := 0.95) -> void:
	if absf(at.y - height_at(at.x, at.z)) > 0.45:
		return
	var step := PRESS_SIZE / PRESS_CELLS
	var c := Vector2(at.x, at.z) / step
	var r := maxf(radius / step, 0.7)
	var ahead := atan2(dir.z, dir.x)
	for x in range(floori(c.x - r), floori(c.x + r) + 1):
		for z in range(floori(c.y - r), floori(c.y + r) + 1):
			if absi(x - _press_mid.x) >= PRESS_HALF or absi(z - _press_mid.y) >= PRESS_HALF:
				continue
			var q := Vector2(x + 0.5, z + 0.5) - c
			if q.length() > r:
				continue
			var ang := lerp_angle(ahead, q.angle(), 0.35 if q.length() > 0.3 else 0.0)
			_press.set_pixel(posmod(x, PRESS_CELLS), posmod(z, PRESS_CELLS), Color(floorf(fposmod(ang, TAU) / TAU * 254.0) + clampf(force, 0.02, 0.98), clock, 0.0))
			_press_dirty = true


## Die Druckkarte wandert mit: Was neu hineinkommt, ist unberührt.
func _follow(at: Vector3) -> void:
	var step := PRESS_SIZE / PRESS_CELLS
	var mid := Vector2i(floori(at.x / step), floori(at.z / step))
	var by := mid - _press_mid
	if by == Vector2i.ZERO:
		return
	_press_dirty = true
	if absi(by.x) >= PRESS_CELLS or absi(by.y) >= PRESS_CELLS:
		_press.fill(Color(0, NEVER, 0))
	else:
		var half := PRESS_HALF
		for i in absi(by.x):
			var x := _press_mid.x + half + i if by.x > 0 else _press_mid.x - half - 1 - i
			_press.fill_rect(Rect2i(posmod(x, PRESS_CELLS), 0, 1, PRESS_CELLS), Color(0, NEVER, 0))
		for i in absi(by.y):
			var z := _press_mid.y + half + i if by.y > 0 else _press_mid.y - half - 1 - i
			_press.fill_rect(Rect2i(0, posmod(z, PRESS_CELLS), PRESS_CELLS, 1), Color(0, NEVER, 0))
	_press_mid = mid


## Wer gerade auf dem Gras geht, fährt oder liegt.
func _walkers(at: Vector3) -> void:
	var seen := {}
	for n: Node3D in get_tree().get_nodes_in_group("player"):
		if n.get_parent().get("current_vehicle") == null:       # im Auto drücken die Reifen, nicht die Füße
			_foot(n, n.global_position, WieseBalance.FOOT, seen)
	for n: Node3D in get_tree().get_nodes_in_group("pedestrians"):
		if not n.visible or n.global_position.distance_squared_to(at) > WieseBalance.PRESS_RANGE * WieseBalance.PRESS_RANGE:
			continue
		if int(n.get("state")) in LYING:
			_body(n, seen)
		else:
			_foot(n, n.global_position, WieseBalance.FOOT, seen)
	for n: Node3D in get_tree().get_nodes_in_group("vehicles"):
		if n.global_position.distance_squared_to(at) < 400.0:
			for w: Variant in (n.get("wheels") if n.get("wheels") is Array else []):
				var wheel := w as Node3D
				if wheel != null:
					_foot(wheel, wheel.global_position - Vector3(0, float(wheel.get("wheel_radius")), 0), WieseBalance.TYRE, seen)
	for n: Node3D in get_tree().get_nodes_in_group("twowheelers"):
		if n.global_position.distance_squared_to(at) < 400.0:
			for key: String in ["wheel_f", "wheel_r"]:
				var wheel := n.get(key) as Node3D
				if wheel != null:
					_foot(wheel, Vector3(wheel.global_position.x, n.global_position.y, wheel.global_position.z), WieseBalance.BIKE, seen)
	for id: int in _last_foot.keys():
		if not seen.has(id):
			_last_foot.erase(id)


func _foot(n: Node3D, p: Vector3, how: Array, seen: Dictionary) -> void:
	var id := n.get_instance_id()
	seen[id] = true
	if not index.has(Vector2i(floori(p.x / TILE), floori(p.z / TILE))):
		_last_foot.erase(id)
		return
	var from: Vector3 = _last_foot.get(id, p)
	var way := p - from
	way.y = 0.0
	var gone := way.length()
	if _last_foot.has(id) and gone < 0.05:
		if clock - float(_last_foot.get(-id, NEVER)) > 1.0:                 # steht: bleibt gedrückt
			_last_foot[-id] = clock
			seen[-id] = true
			press(p, how[1], n.global_basis.z, how[0])
		else:
			seen[-id] = true
		return
	_last_foot[id] = p
	if gone > 4.0:
		return
	var dir := way / gone if gone > 0.01 else n.global_basis.z
	for i in clampi(ceili(gone / 0.2), 1, 12):
		press(p - way * (float(i) / maxf(ceilf(gone / 0.2), 1.0)), how[1], dir, how[0])


## Liegende: Becken, Brust, Kopf, Knie.
func _body(n: Node3D, seen: Dictionary) -> void:
	var id := n.get_instance_id()
	seen[id] = true
	if clock - float(_last_foot.get(-id, NEVER)) < 0.4:
		seen[-id] = true
		return
	_last_foot[-id] = clock
	seen[-id] = true
	var sk := n.get("skeleton") as Skeleton3D
	if sk == null:
		return
	var sim := n.get("ragdoll") as PhysicalBoneSimulator3D
	if int(n.get("state")) != 2:
		sim = null
	for bone: String in BONES:
		var b := sk.find_bone(bone)
		if b >= 0:
			var p := (sk.global_transform * sk.get_bone_global_pose(b)).origin
			if sim != null:
				p = Ragdoll.bone_world(sim, sk, bone).origin
			press(Vector3(p.x, minf(p.y, n.global_position.y + 0.3), p.z), WieseBalance.BODY[1], n.global_basis.x, WieseBalance.BODY[0])
