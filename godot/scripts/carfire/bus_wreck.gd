class_name BusWreck
extends RefCounted
## Zerlegt einen Bus (Auftrag 66, docs/autobrand.md) wie `CarWreck` ein Auto: Dach und Seiten in Feldern, Front und Heck, darunter Spanten.

const W := preload("res://scripts/carfire/wreck_balance.gd")

var _task := -1
var _surfaces: Array = []
var _hl := 6.0
var _hw := 1.3
var _out := {}
var _held := {}
var _rng := RandomNumberGenerator.new()


func _init(mesh: Mesh, hl: float, hw: float) -> void:
	_hl = hl
	_hw = hw
	for i in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(i)
		_surfaces.append([a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_INDEX], (mesh as ArrayMesh).surface_get_name(i)])
	_task = WorkerThreadPool.add_task(_cut)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)


func _part(c: Vector3) -> String:
	var field := clampi(int((c.z + _hl) / (_hl * 2.0) * W.BUS_FIELDS), 0, W.BUS_FIELDS - 1)
	if c.y > 2.55:
		return "roof_%d" % field
	if c.y < 0.55:
		return ""
	if c.z < -_hl + 0.35:
		return "front"
	if c.z > _hl - 0.35:
		return "rear"
	if absf(c.x) > _hw * 0.86:
		return ("left_%d" if c.x < 0.0 else "right_%d") % field
	return ""


func _cut() -> void:
	var gone: Array = []
	for list: Array in W.BUS_BLASTS:
		gone.append_array(list)
	var bins := {"": _bin()}
	for e: Array in _surfaces:
		var name := String(e[3])
		if name.contains("glass") or name.contains("light"):
			continue
		var verts: PackedVector3Array = e[0]
		var norms: PackedVector3Array = e[1]
		var idx := _split(verts, norms, e[2] if e[2] != null else PackedInt32Array(range(verts.size())))
		var col := Color(1, 0, 0) if name.contains("paint") else Color(0, 0, 0)
		var maps := {}
		for t in range(0, idx.size() - 2, 3):
			var kind := _part((verts[idx[t]] + verts[idx[t + 1]] + verts[idx[t + 2]]) / 3.0)
			if not gone.has(kind):
				kind = ""
			if not bins.has(kind):
				bins[kind] = _bin()
			if not maps.has(kind):
				maps[kind] = {}
			var b: Array = bins[kind]
			var map: Dictionary = maps[kind]
			for q in 3:
				var i := idx[t + q]
				if not map.has(i):
					map[i] = (b[0] as PackedVector3Array).size()
					b[0].append(verts[i] + CarDamage._wave(verts[i]) * 0.07)
					b[1].append(norms[i])
					b[2].append(col)
				b[3].append(map[i])
	_ribs(bins[""])
	for kind: String in bins:
		var b: Array = bins[kind]
		var verts: PackedVector3Array = b[0]
		if verts.is_empty():
			continue
		var hull := AABB(verts[0], Vector3.ZERO)
		for p in verts:
			hull = hull.expand(p)
		var mid := Vector3.ZERO if kind == "" else hull.get_center()
		for i in verts.size():
			verts[i] -= mid
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = verts
		a[Mesh.ARRAY_NORMAL] = b[1]
		a[Mesh.ARRAY_COLOR] = b[2]
		a[Mesh.ARRAY_INDEX] = b[3]
		_out[kind] = [a, mid]


## Dach und Seiten sind im Modell lange Flächen. Geteilt wird an der längsten Kante, bis kein Dreieck länger als `FACE` ist: So reißt das Blech
## gezackt an den Feldgrenzen, statt sich durch den ganzen Bus zu ziehen.
const FACE := 0.8

static func _split(verts: PackedVector3Array, norms: PackedVector3Array, idx: PackedInt32Array) -> PackedInt32Array:
	var done := PackedInt32Array()
	var open := idx.duplicate()
	var mids := {}
	while open.size() >= 3:
		var n := open.size()
		var t := [open[n - 3], open[n - 2], open[n - 1]]
		open.resize(n - 3)
		var k := 0
		var far := 0.0
		for q in 3:
			var l := verts[t[q]].distance_to(verts[t[(q + 1) % 3]])
			if l > far:
				far = l
				k = q
		if far <= FACE:
			done.append_array(PackedInt32Array(t))
			continue
		var a: int = t[k]
		var b: int = t[(k + 1) % 3]
		var c: int = t[(k + 2) % 3]
		var key := Vector2i(mini(a, b), maxi(a, b))
		if not mids.has(key):
			mids[key] = verts.size()
			verts.append((verts[a] + verts[b]) * 0.5)
			norms.append((norms[a] + norms[b]).normalized())
		var m: int = mids[key]
		open.append_array(PackedInt32Array([a, m, c, m, b, c]))
	return done


static func _bin() -> Array:
	return [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]


## Spanten, Längsträger und Boden: das, was von einem ausgebrannten Bus stehen bleibt.
func _ribs(b: Array) -> void:
	var w := _hw * 0.93
	CarWreck.box(b, Vector3(0, 0.42, 0), Vector3(w * 1.9, 0.06, _hl * 1.9))
	var n := 8
	for i in n + 1:
		var z := lerpf(-_hl + 0.25, _hl - 0.25, float(i) / n)
		var sag := 0.10 * sin(float(i) / n * PI)
		for sx: float in [-w, w]:
			CarWreck.bar(b, Vector3(sx, 0.42, z), Vector3(sx, 2.62 - sag, z), 0.07)
		CarWreck.bar(b, Vector3(-w, 2.62 - sag, z), Vector3(w, 2.62 - sag, z), 0.06)
	for sx: float in [-w, w]:
		CarWreck.bar(b, Vector3(sx, 1.15, -_hl + 0.25), Vector3(sx, 1.15, _hl - 0.25), 0.06)
		CarWreck.bar(b, Vector3(sx, 2.54, -_hl + 0.25), Vector3(sx, 2.54, _hl - 0.25), 0.06)


## Tauscht das Netz des Busses gegen Gerippe und lose Bleche.
func strip(mi: MeshInstance3D, paint: Color) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for kind: String in _out:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _out[kind][0])
		mesh.surface_set_material(0, CarWreck.material())
		var part := mi
		if kind != "":
			part = MeshInstance3D.new()
			mi.add_child(part)
			part.position = _out[kind][1]
			_held[kind] = part
		else:
			for i in mi.get_surface_override_material_count():
				mi.set_surface_override_material(i, null)
		part.mesh = mesh
		CarWreck.dress(part, _out[kind][1], paint)
	mi.material_overlay = null
	var tw := mi.create_tween()
	tw.tween_method(func(k: float) -> void: mi.set_instance_shader_parameter("heat", k), 1.0, 0.0, W.COOL_TIME)


func burst(body: CollisionObject3D, index: int, from: Vector3, kick: float) -> void:
	for kind: String in W.BUS_BLASTS[index]:
		if _held.has(kind):
			CarWreck.fling(body, kind, _held[kind], from, kick, _rng)
			_held.erase(kind)
