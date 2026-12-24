class_name ShopModels
extends RefCounted
## Modelle für die Innenräume (Auftrag 64, docs/laeden-innen.md): stellt Dinge aus assets/shops/*.glb in einen Raum und packt sie so, dass
## möglichst wenig zu zeichnen bleibt. Arbeitet wie RoomBatch neben ihm her:
##
##   var m := ShopModels.new(b)                                   # b = RoomBatch des Raums, bekommt die Körper
##   m.put("kasse", Vector3(1, 1.0, -1), PI)                      # Name, Lage, Drehung
##   m.put("hocker", p, 0.0, {"tint": Color.RED, "solid": true})  # Farbe der einfärbbaren Teile, Kollision aus dem Modell
##   m.line(["dose_cola", "dose_limo"], von, bis, 0.07)            # Reihe; m.push/pop wie bei RoomBatch
##   m.commit(root)                                               # vor b.commit(root)!
##
## Einmal vorhandene Dinge werden zu einem Netz je Sammelbild verschmolzen, oft vorhandene (ab MANY) sind ein MultiMesh. Ab FAR Metern steht
## dafür ein einziges grobes Netz. Unter allem, was steht, liegt ein weicher Schattenfleck. Läuft im Thread wie im Hauptthread.

const DIR := "res://assets/shops/"
const HOME := "res://assets/home/"                  # Einrichtung der eigenen Wohnung (docs/wohnung.md)
const SOURCES := {"essen": DIR, "handel": DIR, "zimmer": HOME, "kueche": HOME, "bau": HOME}      # <Ordner>/<name>.glb, .json, .jpg; fehlt eine Datei, fehlen nur ihre Modelle
const LAYER := 1 << 19
const MANY := 6                                     # ab so vielen Stücken ein MultiMesh …
const MANY_TRIS := 900                              # … wenn sie zusammen mindestens so viele Dreiecke haben
const FAR := 15.0                                   # ab hier (m) das grobe Netz (gemessen zur Mitte des Raums)
const FAR_FADE := 1.0
const TOP := 1.0                                    # Höhe der Thekenplatte

static var _lock := Mutex.new()
static var _lib := {}                                # Name -> {info, source, fest: Arrays, glas: Arrays, mesh: ArrayMesh, fern: Arrays}
static var _mats := {}
static var _loaded := false

var home := false                                    # eigene Wohnung statt Laden: normale Ebene, wirft Schatten, die Regeln der Ladenräume (RoomKit) gelten nicht
var worn := 0.5                                      # Gebrauchsspuren des Ladens: 0 = wie neu, 0,3 gepflegt, 0,6 üblich, 1 = abgerockt

var _batch: RoomBatch
var _xf := Transform3D.IDENTITY
var _stack: Array[Transform3D] = []
var _puts := {}                                      # Name -> [Array[Transform3D], Array[Color]]
var _spins: Array = []                               # [Name, Transform3D, Umdrehungen je Sekunde, Farbe]
var _shade := []                                     # [Transform3D, Vector2 Größe, Weite, Stärke]


func _init(batch: RoomBatch = null) -> void:
	_batch = batch


# ------------------------------------------------------------------------------------------------ Vorrat

## Nimmt die Sperre. Der Hauptfaden wartet nie blind: Wer sie im Hilfsfaden hält, legt vielleicht gerade Netze oder Texturen an und braucht
## dafür den Hauptfaden (wie `PoolWait`). Sonst warten beide aufeinander und das Spiel friert beim Start ein.
static func _enter() -> void:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		_lock.lock()
		return
	while not _lock.try_lock():
		RenderingServer.force_sync()
		OS.delay_usec(200)


## Liest die Modelle einmal ein (beim ersten Raum, auch im Thread).
static func warm() -> void:
	_enter()
	if not _loaded:
		for src: String in SOURCES:
			if FileAccess.file_exists(SOURCES[src] + src + ".json") and ResourceLoader.exists(SOURCES[src] + src + ".glb"):
				_read(src)
		_loaded = true
	_lock.unlock()


static func _read(src: String) -> void:
	var infos: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCES[src] + src + ".json"))
	for key: String in infos:
		_lib[key] = {"info": infos[key], "source": src}
	var scene := (load(SOURCES[src] + src + ".glb") as PackedScene).instantiate()
	for n in scene.get_children():
		var mi := n as MeshInstance3D
		if mi == null:
			continue
		var key := String(mi.name)
		var far := key.ends_with("~fern")
		var entry: Dictionary = _lib.get(key.trim_suffix("~fern"), {})
		if entry.is_empty():
			continue
		if far:
			entry["fern_mesh"] = mi.mesh
			continue
		entry["mesh"] = mi.mesh
	scene.free()


static func has(key: String) -> bool:
	warm()
	return _lib.has(key)


static func names() -> Array:
	warm()
	return _lib.keys()


static func info(key: String) -> Dictionary:
	warm()
	return (_lib[key] as Dictionary)["info"] if _lib.has(key) else {}


static func size_of(key: String) -> AABB:
	var i := info(key)
	if i.is_empty():
		return AABB()
	var lo := _v(i["min"])
	return AABB(lo, _v(i["max"]) - lo)


static func triangles_of(key: String) -> int:
	return int(info(key).get("tris", 0))


static func _v(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## Flächen eines Modells als Felder, einmal ausgelesen: [fest, glas] (null, wenn es die Fläche nicht gibt).
static func _arrays(key: String, far := false) -> Array:
	_enter()                                     # Laden-Raum und Wohnung können gleichzeitig entstehen
	var out := _read_arrays(key, far)
	_lock.unlock()
	return out


static func _read_arrays(key: String, far: bool) -> Array:
	var entry: Dictionary = _lib[key]
	var slot := "a_fern" if far else "a_nah"
	if entry.has(slot):
		return entry[slot]
	var out := [null, null]
	var mesh: Mesh = entry.get("fern_mesh" if far else "mesh")
	if far and mesh == null:
		mesh = entry.get("mesh")                    # kleine Dinge haben keine eigene ferne Stufe
	if mesh != null:
		for s in mesh.get_surface_count():
			var glass := mesh.surface_get_material(s) != null and mesh.surface_get_material(s).resource_name == "glas"
			var a := mesh.surface_get_arrays(s)
			out[1 if glass else 0] = [a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_COLOR], a[Mesh.ARRAY_TEX_UV], a[Mesh.ARRAY_TEX_UV2], a[Mesh.ARRAY_INDEX]]
	entry[slot] = out
	return out


static func material(src: String, glass := false, spin := 0.0) -> ShaderMaterial:
	_enter()
	var m := _make_material(src, glass, spin)
	_lock.unlock()
	return m


static func _make_material(src: String, glass: bool, spin: float) -> ShaderMaterial:
	var key := "%s|%s|%s" % [src, glass, spin]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.resource_name = "laden_" + key
		m.shader = preload("res://shaders/shop_model_glas.gdshader") if glass else (preload("res://shaders/shop_model_dreh.gdshader") if spin != 0.0 else preload("res://shaders/shop_model.gdshader"))
		m.set_shader_parameter("spuren_bild", load(DIR + "spuren.png"))
		if not glass:
			m.set_shader_parameter("bilder", load(SOURCES[src] + src + ".jpg"))
			m.set_shader_parameter("oberflaechen", load(DIR + "oberflaechen.jpg"))
			m.set_shader_parameter("relief", load(DIR + "oberflaechen_relief.jpg"))
		if spin != 0.0:
			m.set_shader_parameter("drehen", spin)
		_mats[key] = m
	return _mats[key]


static func _shadow_material() -> ShaderMaterial:
	if not _mats.has("schatten"):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/shop_shadow.gdshader")
		m.render_priority = -1
		_mats["schatten"] = m
	return _mats["schatten"]


# ------------------------------------------------------------------------------------------------ Aufstellen

func push(pos: Vector3, yaw := 0.0, pitch := 0.0) -> void:
	_stack.append(_xf)
	_xf = _xf * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), pos)


func pop() -> void:
	_xf = _stack.pop_back()


## Prüfungen legen hier ein Feld ab und bekommen von `commit` alle Lagen: [Modell, Transform3D]. Im Spiel immer null.
static var protocol: Variant = null


## Stellt ein Modell auf. `opt`: tint (Color), scale (float oder Vector3), solid (bool, Kollision aus dem Modell), shadow (false = keiner),
## spin (Umdrehungen je Sekunde), tilt (Neigung um die eigene x-Achse), roll (um z).
func put(key: String, pos: Vector3, yaw := 0.0, opt := {}) -> void:
	warm()
	if not _lib.has(key):
		push_warning("ShopModels: Modell „%s“ gibt es nicht" % key)
		return
	var basis := Basis(Vector3.UP, yaw)
	if opt.has("tilt"):
		basis = basis * Basis(Vector3.RIGHT, float(opt["tilt"]))
	if opt.has("roll"):
		basis = basis * Basis(Vector3.BACK, float(opt["roll"]))
	var s := Vector3.ONE
	if opt.has("scale"):
		s = opt["scale"] if opt["scale"] is Vector3 else Vector3.ONE * float(opt["scale"])
		basis = basis * Basis.from_scale(s)
	var xf := _xf * Transform3D(basis, pos)
	if not home:
		if not RoomKit.plan.is_empty() and _in_the_way(key, xf, opt.get("solid", false)):
			return
		TillSpot.note(key, xf)
	var tint: Color = opt.get("tint", Color(0, 0, 0, 0))
	if float(opt.get("spin", 0.0)) != 0.0:
		_spins.append([key, xf, float(opt["spin"]), tint])
	else:
		if not _puts.has(key):
			_puts[key] = [[] as Array[Transform3D], [] as Array[Color]]
		(_puts[key][0] as Array).append(xf)
		(_puts[key][1] as Array).append(tint)
	var i: Dictionary = _lib[key]["info"]
	if opt.get("solid", false) and _batch != null:
		solids(key, pos, yaw, s)
	if opt.get("shadow", i.has("ground")) and i.has("foot"):
		_shadow_of(i, xf, s)


## Räume im echten Haus (Auftrag 65, `RoomKit.fits`): Möbel, für das kein Platz ist, oder etwas, das auf so einem Möbel läge.
func _in_the_way(key: String, xf: Transform3D, solid: bool) -> bool:
	if RoomKit.is_gone(xf.origin):
		return true
	var size := size_of(key)
	if info(key).has("foot") and size.position.y > -0.05:      # Pflanzen und Schirme: Es zählt, was unten steht, die Blätter dürfen überstehen
		var f: Array = info(key)["foot"]
		size = AABB(Vector3(f[0], size.position.y, f[1]), Vector3(float(f[2]) - float(f[0]), size.size.y, float(f[3]) - float(f[1])))
	if xf.origin.y < 0.3 and (xf * size_of(key)).end.z > RoomKit.depth(0.0) * 0.5 + 0.12:
		return true                                              # Blätter wüchsen durch die Scheibe auf die Straße
	var tall := size.size.y > 0.12 and xf.origin.y < 0.3
	if not solid and not tall:
		var hx := RoomKit.width(0.0) * 0.5 + 0.03
		var hz := RoomKit.depth(0.0) * 0.5 + 0.03
		return absf(xf.origin.x) > hx or absf(xf.origin.z) > hz
	var box := xf * size
	if RoomKit.fits(box):
		return false
	RoomKit.gone.append([box, key])
	return true


## Nur die Körper eines Modells (`put` ruft das mit `solid`).
func solids(key: String, pos: Vector3, yaw := 0.0, s := Vector3.ONE) -> void:
	var at := _xf * Transform3D(Basis(Vector3.UP, yaw), pos)
	if home:                                           # dort trägt auch der Batch schon die Lage der Wohnung
		at = _batch._xf.affine_inverse() * at
	_batch.push(at.origin, at.basis.get_euler().y)
	for q: Array in info(key).get("solids", []):
		_batch.solid(Vector3(float(q[3]), float(q[4]), float(q[5])) * s, Vector3(float(q[0]), float(q[1]), float(q[2])) * s)
	_batch.pop()


## Reihe von `from` nach `to` im Abstand `step`, der Reihe nach aus `keys` (oder gewürfelt, wenn `rng` da ist). `jitter` dreht jedes Stück ein wenig.
func line(keys: Array, from: Vector3, to: Vector3, step: float, yaw := 0.0, opt := {}, rng: RandomNumberGenerator = null, jitter := 0.0) -> int:
	var n := maxi(int(floor(from.distance_to(to) / step + 0.001)) + 1, 1)
	for i in n:
		var p := from.lerp(to, 0.5 if n == 1 else float(i) / float(n - 1))
		var key: String = keys[rng.randi() % keys.size()] if rng != null else keys[i % keys.size()]
		put(key, p, yaw + (rng.randf_range(-jitter, jitter) if rng != null else 0.0), opt)
	return n


func _shadow_of(i: Dictionary, xf: Transform3D, s: Vector3) -> void:
	var f: Array = i["foot"]
	var size := Vector2((float(f[2]) - float(f[0])) * s.x, (float(f[3]) - float(f[1])) * s.z)
	var tall := (float(i["max"][1]) - float(i["min"][1])) * s.y
	var soft := clampf(tall * 0.22, 0.008, 0.16)
	var c := Vector3((float(f[0]) + float(f[2])) * 0.5, float(i["min"][1]), (float(f[1]) + float(f[3])) * 0.5)
	shade(xf.orthonormalized() * (c * s), size + Vector2.ONE * soft * 1.5, soft, 0.62, xf.basis.get_euler().y)


## Dunkler Fleck auf einer waagerechten Fläche: Mitte (Raumkoordinaten), Größe, Weichheit in Metern, Stärke 0 bis 1.
func shade(at: Vector3, size: Vector2, soft: float, strength := 0.55, yaw := 0.0) -> void:
	_shade.append([Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, 0.002, 0)), size, soft, strength])


## Dunkle Ecken des Raums: am Boden, an der Decke und in den vier senkrechten Kanten. Wie `RoomKit.shell`: Breite, Tiefe, Höhe.
func corners(w: float, d: float, h: float, strength := 0.4) -> void:
	var r := 0.42
	for y: float in [0.004, h - 0.004]:
		var up := y > 1.0
		var k := strength * (0.8 if up else 1.0)
		for s: float in [-1.0, 1.0]:
			_strip(Vector3(0, y, s * d * 0.5), Vector3.RIGHT, Vector3(0, 0, -s), w, r, k)
			_strip(Vector3(s * w * 0.5, y, 0), Vector3.BACK, Vector3(-s, 0, 0), d, r, k)
	for sx: float in [-1.0, 1.0]:
		_strip(Vector3(sx * w * 0.5, h * 0.5, -d * 0.5 + 0.004), Vector3.UP, Vector3(-sx, 0, 0), h, r, strength * 0.7)
		_strip(Vector3(sx * (w * 0.5 - 0.004), h * 0.5, -d * 0.5), Vector3.UP, Vector3(0, 0, 1), h, r, strength * 0.7)
		_strip(Vector3(sx * (w * 0.5 - 0.034), 0.0, 0.0), Vector3.BACK, Vector3.UP, d, r * 0.8, strength * 0.7)
		_strip(Vector3(sx * (w * 0.5 - 0.004), h, 0.0), Vector3.BACK, Vector3.DOWN, d, r, strength * 0.6)
	_strip(Vector3(0, 0.0, -d * 0.5 + 0.034), Vector3.RIGHT, Vector3.UP, w, r * 0.8, strength * 0.7)
	_strip(Vector3(0, h, -d * 0.5 + 0.004), Vector3.RIGHT, Vector3.DOWN, w, r, strength * 0.6)


var _strips: Array = []


func _strip(edge: Vector3, along: Vector3, inward: Vector3, length: float, reach: float, strength: float) -> void:
	_strips.append([_xf * edge, _xf.basis * along * length * 0.5, _xf.basis * inward * reach, reach, strength])


# ------------------------------------------------------------------------------------------------ Packen

## Hängt alles in den Raum. Muss vor `RoomBatch.commit` kommen (die Körper stehen im Batch).
func commit(parent: Node3D) -> void:
	if not home and RoomKit.flipped():
		for key: String in _puts:
			var xs: Array = _puts[key][0]
			for i in xs.size():
				xs[i] = RoomKit.side_xf(xs[i])
		for q: Array in _spins:
			q[1] = RoomKit.side_xf(q[1])
		for s: Array in _shade:
			s[0] = RoomKit.side_xf(s[0])
	if protocol != null:                              # nur Prüfung: wo steht welches Modell?
		for key: String in _puts:
			for x: Transform3D in _puts[key][0]:
				protocol.append([key, x])
		for q: Array in _spins:
			protocol.append([q[0], q[1]])
	var near := {}                                   # Quelle|Glas -> Weld
	var far := {}
	for key: String in _puts:
		var xfs: Array = _puts[key][0]
		var tints: Array = _puts[key][1]
		var src: String = _lib[key]["source"]
		var many := xfs.size() >= MANY and xfs.size() * triangles_of(key) >= MANY_TRIS
		if many:
			_multi(parent, key, xfs, tints)
		var a := _arrays(key)
		var f := _arrays(key, true)
		for i in xfs.size():
			if not many:
				if a[0] != null:
					_weld(near, src + "|0", a[0], xfs[i], tints[i])
				if a[1] != null:
					_weld(near, src + "|1", a[1], xfs[i], tints[i])
			if f[0] != null:
				_weld(far, src + "|0", f[0], xfs[i], tints[i])
			if f[1] != null and xfs.size() < MANY:
				_weld(far, src + "|1", f[1], xfs[i], tints[i])
	for group in [near, far]:
		for key: String in group:
			var part := key.split("|")
			var mi := MeshInstance3D.new()
			mi.name = ("Fern_" if group == far else "Modelle_") + part[0] + ("_glas" if part[1] == "1" else "")
			mi.mesh = (group[key] as Weld).mesh()
			mi.material_override = material(part[0], part[1] == "1")
			_dress(mi, group == far)
			parent.add_child(mi)
	for s: Array in _spins:
		var mi := MeshInstance3D.new()
		mi.name = "Dreht_" + String(s[0])
		mi.mesh = _lib[s[0]]["mesh"]
		mi.material_override = material(_lib[s[0]]["source"], false, s[2])
		mi.transform = s[1]
		_dress(mi, false)
		mi.visibility_range_end = 40.0
		parent.add_child(mi)
	_commit_shadows(parent)
	_puts.clear()
	_spins.clear()


func _dress(g: GeometryInstance3D, far: bool) -> void:
	if g.name != "Schatten":
		g.set_instance_shader_parameter("spuren", worn)
	g.layers = 1 if home else LAYER
	var casts := home and not far and g.name != "Schatten" and not g.name.ends_with("_glas")
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if far:
		g.visibility_range_begin = FAR
		g.visibility_range_begin_margin = FAR_FADE
	else:
		g.visibility_range_end = FAR
		g.visibility_range_end_margin = FAR_FADE


func _multi(parent: Node3D, key: String, xfs: Array, tints: Array) -> void:
	var mesh: ArrayMesh = _lib[key]["mesh"]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _dressed(key, mesh)
	mm.instance_count = xfs.size()
	# Lage gemeinsam um die Mitte: Die Sichtweite misst zur Mitte des Knotens
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_custom_data(i, tints[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Viele_" + key
	mi.multimesh = mm
	_dress(mi, false)
	parent.add_child(mi)


## Das Netz eines Modells mit unseren Materialien (fürs MultiMesh: Glas und Festes sind zwei Flächen).
static func _dressed(key: String, mesh: ArrayMesh) -> ArrayMesh:
	var entry: Dictionary = _lib[key]
	if not entry.has("dressed"):
		for s in mesh.get_surface_count():
			var glass := mesh.surface_get_material(s) != null and mesh.surface_get_material(s).resource_name == "glas"
			_arrays(key)                               # vorher auslesen: danach heißt das Material anders
			mesh.surface_set_material(s, material(entry["source"], glass))
		entry["dressed"] = true
	return mesh


## Sammler für ein verschmolzenes Netz.
class Weld:
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()

	func add(a: Array, xf: Transform3D, tint: Color, glass: bool) -> void:
		var base := pos.size()
		var from_pos: PackedVector3Array = a[0]
		var from_nor: PackedVector3Array = a[1]
		var from_col: PackedColorArray = a[2]
		var from_uv: PackedVector2Array = a[3]
		var from_uv2: PackedVector2Array = a[4]
		var from: PackedInt32Array = a[5]
		pos.append_array(xf * from_pos)
		nor.append_array(Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * from_nor)
		if tint.a > 0.5:
			var own := from_col.duplicate()
			for i in own.size():
				if int(from_uv2[i].x) & 128:
					var l := 1.0 if glass else own[i].get_luminance()
					own[i] = Color(tint.r * l, tint.g * l, tint.b * l, own[i].a)
			col.append_array(own)
		else:
			col.append_array(from_col)
		uv.append_array(from_uv)
		uv2.append_array(from_uv2)
		var w := idx.size()
		idx.resize(w + from.size())
		for i in from.size():
			idx[w + i] = from[i] + base

	func mesh() -> ArrayMesh:
		for i in nor.size():
			nor[i] = nor[i].normalized()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_NORMAL] = nor
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		arr[Mesh.ARRAY_INDEX] = idx
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return am


static func _weld(group: Dictionary, key: String, a: Array, xf: Transform3D, tint: Color) -> void:
	if not group.has(key):
		group[key] = Weld.new()
	(group[key] as Weld).add(a, xf, tint, key.ends_with("1"))


func _commit_shadows(parent: Node3D) -> void:
	if _shade.is_empty() and _strips.is_empty():
		return
	var pos := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	for s: Array in _shade:
		var xf: Transform3D = s[0]
		var size: Vector2 = s[1]
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			pos.append(xf * Vector3(c.x * size.x * 0.5, 0.0, c.y * size.y * 0.5))
			uv.append(c)
			uv2.append(size)
			col.append(Color(minf(float(s[2]), minf(size.x, size.y) * 0.5), 0, 0, s[3]))
	for s: Array in _strips:
		var e: Vector3 = s[0]
		var a: Vector3 = s[1]
		var n: Vector3 = s[2]
		# quer: an der Kante voll, nach innen aus; längs ohne Auslaufen
		for c: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			pos.append(e + a * c.x + n * c.y)
			uv.append(Vector2(0.0, c.y))
			uv2.append(Vector2(100.0, 2.0 * float(s[3])))
			col.append(Color(float(s[3]), 0, 0, s[4]))
	for i in range(0, pos.size(), 4):
		idx.append_array([i, i + 1, i + 2, i, i + 2, i + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = "Schatten"
	mi.mesh = am
	mi.material_override = _shadow_material()
	_dress(mi, false)
	parent.add_child(mi)
	_shade.clear()
	_strips.clear()


# ------------------------------------------------------------------------------------------------ Hülle

## Boden, Wände und Decke mit echten Fliesen, Dielen oder Putz (shaders/shop_shell.gdshader) statt der einfachen Muster. Baut `RoomKit.shell` und
## tauscht nur die Materialien. `style`: floor, wall, ceil = Dictionary mit den Uniformen des Shaders (art, farbe1, farbe2, fuge, mass, reihe, rau,
## sockel_…); trim = Farbe der Leisten; weg = Querweg z der Laufspur (Standard Mitte). Vorher `worn` setzen. Ruft auch `corners`.
func shell(root: Node3D, w: float, d: float, h: float, style: Dictionary, rng: RandomNumberGenerator) -> void:
	var wall: Dictionary = style["wall"]
	var trim: Color = style.get("trim", (wall["farbe1"] as Color).darkened(0.45))
	RoomKit.shell(root, _batch, w, d, h, {"floor": [0, Color.GRAY], "wall": [0, Color.GRAY], "ceil": [0, Color.GRAY], "trim": trim}, rng)
	var door := Vector2(RoomKit.side(Vector3(RoomKit.door_x(), 0, 0)).x, d * 0.5)
	var mats := {}
	for part: String in ["floor", "wall", "ceil"]:
		var m := ShaderMaterial.new()
		m.resource_name = "huelle_" + part
		m.shader = preload("res://shaders/shop_shell.gdshader")
		m.set_shader_parameter("spuren_bild", load(DIR + "spuren.png"))
		m.set_shader_parameter("oberflaechen", load(DIR + "oberflaechen.jpg"))
		m.set_shader_parameter("putz", load("res://assets/materials/farbe.jpg"))
		m.set_shader_parameter("putz_relief", load("res://assets/materials/flaeche.jpg"))
		for key: String in style[part]:
			m.set_shader_parameter(key, style[part][key])
		if part == "floor":
			m.set_shader_parameter("weg", Vector4(door.x, door.y, float(style.get("weg", RoomKit.plan.get("lane_z", 0.0))), 1.0))
		mats[part] = m
	var old: Shader = RoomKit.surface(0, Color.GRAY).shader
	for n in root.get_children():
		var mi := n as MeshInstance3D
		if mi == null or not mi.material_override is ShaderMaterial or (mi.material_override as ShaderMaterial).shader != old:
			continue
		mi.material_override = mats["floor" if mi.position.y < 0.0 else ("ceil" if mi.position.y > h else "wall")]
		mi.set_instance_shader_parameter("versatz", mi.position)
		mi.set_instance_shader_parameter("spuren", worn)
	corners(w, d, h)


# ------------------------------------------------------------------------------------------------ Fertige Bausteine

## Theke aus Feldern von rund einem Meter. `pos` = Mitte auf dem Boden, Kundenseite +z. `style`: „holz“, „kachel“, „stahl“, „lack“, „latten“;
## `front` färbt die Verkleidung, `top` = „stein“ | „holz“ | „stahl“. Gibt den Platz für die Kasse zurück (rechts, auf der Platte).
func counter(pos: Vector3, length: float, style := "holz", front := Color(0.45, 0.3, 0.2), top := "stein", yaw := 0.0) -> Vector3:
	push(pos, yaw)
	var n := maxi(int(round(length)), 1)
	var s := length / float(n)
	for i in n:
		var x := (float(i) - float(n - 1) * 0.5) * s
		put("theke_" + style, Vector3(x, 0, 0), 0.0, {"tint": front, "scale": Vector3(s, 1, 1)})
		put("platte_" + top, Vector3(x, 0, 0), 0.0, {"scale": Vector3(s, 1, 1)})
	for e: float in [-1.0, 1.0]:
		put("theke_ende", Vector3(e * length * 0.5, 0, 0), 0.0 if e > 0.0 else PI, {"tint": front, "shadow": false})
	if _batch != null:
		var at := _xf.origin
		_batch.push(at, _xf.basis.get_euler().y)
		_batch.solid(Vector3(length + 0.04, TOP, 0.7), Vector3(0, TOP * 0.5, 0))
		_batch.pop()
	var reg := _xf * Vector3(length * 0.5 - 0.45, TOP, 0.0)
	pop()
	return reg


## Kasse mit Kundenanzeige, Bondrucker und Kartengerät, Bedienseite −z (dort steht der Verkäufer).
func register(at: Vector3, yaw := 0.0, card_side := -1.0) -> void:
	push(at, yaw)
	put("kasse", Vector3.ZERO)
	put("kartengeraet", Vector3(0.33 * card_side, 0, 0.16), 0.15 * card_side)
	pop()


## Lampe samt Licht. `key`: Modell mit dem Punkt „licht“ (Hängelampen hängen mit ihrem Ursprung an der Decke). `energy` 0 = nur das Modell.
func lamp(root: Node3D, key: String, pos: Vector3, color := Color(1.0, 0.84, 0.62), energy := 1.2, reach := 6.0, opt := {}, yaw := 0.0) -> void:
	put(key, pos, yaw, opt)
	if energy > 0.0:
		var marks: Dictionary = info(key).get("marks", {})
		var at := _v(marks["licht"]) if marks.has("licht") else Vector3(0, -0.2, 0)
		RoomKit.lamp(root, _xf * (pos + at), color, energy, reach)
