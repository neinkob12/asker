class_name RadPark
extends Node3D
## Abgestellte Räder und E-Roller am Vorzeige-Platz (Auftrag 68, docs/platz/natur.md). Das Kleinleben zeichnet sie grob in seine Zellen;
## hier stehen an denselben Plätzen feine Modelle, und die groben Ecken werden so lange auf null gelegt. Alles andere (Klauen, Umfahren,
## Kollision) bleibt beim Kleinleben: Dieser Knoten liest nur dessen Liste `standing` und folgt `gone` und `xf`.

const DIR := "res://assets/platz/natur/rad_%s.glb"
const KINDS := ["korb", "weide", "miet", "sport", "roller"]
const NEAR := {2: 7.0, 1: 3.5}               # feine Stufe bis hier (m), danach das leichtere Netz
const OUTER := 45.0                          # weiter weg bleibt das grobe Rad des Kleinlebens stehen
const SHADOW := 25.0                         # bis hier werfen sie Schatten (immer mit dem leichten Netz)
const SLOTS := 48                            # höchstens so viele je Art
const STEP := 0.25                           # so oft (s) wird die Stufe je Rad neu gewählt

var chunks: Node3D                           # FindsChunks
var active := false
var items: Array[Dictionary] = []            # {cell, m, kind, xf, near, d, blank}
var _mm := {}                                # Art -> [MultiMesh nah, leicht, Schatten]
var _due := 0.0
var _dirty := false

static var _meshes := {}


static func meshes(kind: String) -> Array:
	if not _meshes.has(kind):
		var root := (load(DIR % kind) as PackedScene).instantiate()
		var out: Array = [null, null]
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var mesh := mi.mesh as ArrayMesh
			for s in mesh.get_surface_count():
				var key := mesh.surface_get_material(s).resource_name
				mesh.surface_set_material(s, Mats.paint() if key == "paint" else AutoLook.material({"plastic": "kunst", "rubber": "rad_gummi"}.get(key, key), kind))
			out[int(String(mi.name).right(1))] = mesh
		root.free()
		_meshes[kind] = out
	return _meshes[kind]


static func kind_of(key: String) -> String:
	if key == "escooter":
		return "roller"
	return String((FindsChunks.TWO[key] as Array)[2]) if FindsChunks.TWO.has(key) and key != "moped" else ""


func setup(finds_chunks: Node3D) -> void:
	chunks = finds_chunks
	for kind: String in KINDS:
		var pair: Array = []
		for i in 3:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = meshes(kind)[mini(i, 1)]
			mm.instance_count = SLOTS
			mm.visible_instance_count = 0
			var mi := MultiMeshInstance3D.new()
			mi.name = "%s_%d" % [kind, i]
			mi.multimesh = mm
			mi.custom_aabb = AABB(PlatzLook.CENTER - Vector3(130, 2, 130), Vector3(260, 8, 260))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if i == 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			pair.append(mm)
		_mm[kind] = pair
	chunks.connect("cell_ready", _on_ready)
	chunks.connect("cell_freed", _on_freed)


func apply(on: bool) -> void:
	if on == active:
		_due = 0.0
		return
	active = on
	visible = on
	if on:
		for c: Vector2i in chunks.cells:
			_on_ready(c)
	else:
		for e in items:
			if e["blank"] and not e["m"]["gone"]:
				chunks.call("_write", e["cell"], e["m"], _verts(e))
		items.clear()
	_dirty = true


func _on_ready(c: Vector2i) -> void:
	if not active:
		return
	_on_freed(c)
	for m: Dictionary in chunks.cells[c]["standing"]:
		var kind := kind_of(m["key"])
		if kind != "" and BaumLook.in_place((m["home"] as Transform3D).origin):
			items.append({"cell": c, "m": m, "kind": kind, "xf": m["xf"], "near": false, "d": 1e9, "blank": false})
	_due = 0.0
	_dirty = true


func _on_freed(c: Vector2i) -> void:
	items = items.filter(func(e: Dictionary) -> bool: return e["cell"] != c)
	_dirty = true


func _verts(e: Dictionary) -> PackedVector3Array:
	var back := Transform3D(Basis.IDENTITY, -(chunks.cells[e["cell"]]["origin"] as Vector3))
	return back * (e["m"]["xf"] as Transform3D) * (FindsModels.parts[e["m"]["key"]]["pos"] as PackedVector3Array)


func tick(delta: float, eye: Vector3) -> void:
	if not active:
		return
	for e in items:
		var m: Dictionary = e["m"]
		if e["xf"] != m["xf"]:                         # verschoben: Das Kleinleben hat die groben Ecken neu geschrieben
			e["xf"] = m["xf"]
			e["blank"] = false
			_dirty = true
		if m["gone"]:
			if not e.get("away", false):
				e["away"] = true
				_dirty = true
			continue
		if e.get("away", false):
			e["away"] = false
			e["blank"] = false
			_dirty = true
		var want: bool = e["d"] < OUTER
		if want != e["blank"] and (chunks.cells[e["cell"]]["nodes"] as Array)[m["layer"]] != null:
			var v := _verts(e)
			if want:
				v.fill(Vector3.ZERO)
			chunks.call("_write", e["cell"], m, v)
			e["blank"] = want
			_dirty = true
	_due -= delta
	if _due <= 0.0:
		_due = STEP
		var reach: float = NEAR.get(PlatzLook.quality, 0.0)
		for e in items:
			var d: float = (e["xf"] as Transform3D).origin.distance_to(eye)
			var near: bool = d < reach + (0.8 if e["near"] else 0.0)
			if near != e["near"] or (d < SHADOW) != (e["d"] < SHADOW):
				_dirty = true
			e["near"] = near
			e["d"] = d - 3.0 if e["blank"] and d > SHADOW + 5.0 else d            # Spielraum, damit nichts hin und her springt
	if _dirty:
		_fill()


func _fill() -> void:
	_dirty = false
	var n := {}
	for kind: String in KINDS:
		n[kind] = [0, 0, 0]
	for e in items:
		if e["m"]["gone"] or not e["blank"]:
			continue
		var c: Color = (FindsChunks.TWO[e["m"]["key"]] as Array)[1]
		if e["kind"] == "roller":
			c = TwoWheeler.PAINT["scooter"]
		for i: int in ([0, 2] if e["near"] else ([1, 2] if e["d"] < SHADOW else [1])):
			var k: int = n[e["kind"]][i]
			if k >= SLOTS:
				continue
			var mm: MultiMesh = _mm[e["kind"]][i]
			mm.set_instance_transform(k, (e["xf"] as Transform3D) * FindsModels.MOPED_TURN)
			mm.set_instance_custom_data(k, c.srgb_to_linear())
			n[e["kind"]][i] = k + 1
	for kind: String in KINDS:
		for i in 3:
			(_mm[kind][i] as MultiMesh).visible_instance_count = n[kind][i]


## Zahl der Räder, die gerade fein gezeichnet werden, und aller am Platz (für Prüfungen).
func count() -> Array[int]:
	var out: Array[int] = [0, 0]
	for kind: String in KINDS:
		out[0] += (_mm[kind][0] as MultiMesh).visible_instance_count
		out[1] += (_mm[kind][0] as MultiMesh).visible_instance_count + (_mm[kind][1] as MultiMesh).visible_instance_count
	return out
