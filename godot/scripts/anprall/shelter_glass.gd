extends Node3D
## Wartehäuschen: Jede Scheibe ist einzeln (aus dem gemeinsamen Netz `Haltestelle/StopGlass` herausgelesen). Autos, Schüsse, Würfe und Explosionen lassen sie
## zerspringen, die Krümel bleiben liegen. Zu Fuß geht man nicht mehr hindurch.

const B := preload("res://scripts/anprall/anprall_balance.gd")

var panes: Array = []                    # {tris, mid, side, half, n, broken, body, pile}
var stats := {"broken": 0}
var _sys: AnprallSystem
var _glass: MeshInstance3D
var _whole: Mesh
var _near: Array = []
var _scan := 0.0


func setup(sys: AnprallSystem) -> void:
	_sys = sys
	var root: Node = sys.game.world.get_node_or_null("Haltestelle")
	_glass = root.get_node_or_null("StopGlass") as MeshInstance3D if root != null else null
	Events.on("glass_hit", _on_glass)
	Events.on("vehicle_exploded", _on_blast)
	Events.on("vehicle_blast", _on_blast)
	if _glass == null:
		return
	_whole = _glass.mesh
	for tris: PackedInt32Array in _split(_whole):
		_add(tris)


func _exit_tree() -> void:
	Events.off("glass_hit", _on_glass)
	Events.off("vehicle_exploded", _on_blast)
	Events.off("vehicle_blast", _on_blast)


## Zusammenhängende Stücke des Netzes: Listen von Dreiecksnummern
static func _split(mesh: Mesh) -> Array:
	var a := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var parent := {}
	var root_of := func(k: Vector3i) -> Vector3i:
		while parent[k] != k:
			k = parent[k]
		return k
	var key := func(p: Vector3) -> Vector3i: return Vector3i((p * 500.0).round())
	for t in range(0, idx.size(), 3):
		var ks: Array = []
		for j in 3:
			var k: Vector3i = key.call(v[idx[t + j]])
			if not parent.has(k):
				parent[k] = k
			ks.append(root_of.call(k))
		parent[ks[1]] = ks[0]
		parent[root_of.call(ks[2])] = root_of.call(ks[0])
	var groups := {}
	for t in range(0, idx.size(), 3):
		var r: Vector3i = root_of.call(key.call(v[idx[t]]))
		if not groups.has(r):
			groups[r] = PackedInt32Array()
		(groups[r] as PackedInt32Array).append(t)
		groups[r] = groups[r]
	return groups.values()


func _add(tris: PackedInt32Array) -> void:
	var a := _whole.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var pts := PackedVector3Array()
	for t in tris:
		for j in 3:
			pts.append(_glass.global_transform * v[idx[t + j]])
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	var mid := (lo + hi) * 0.5
	var far := Vector3.ZERO                      # waagerechte Richtung der langen Seite
	for p in pts:
		var d := Vector3(p.x - mid.x, 0, p.z - mid.z)
		if d.length() > far.length():
			far = d
	if hi.y - lo.y < 0.4 or far.length() < 0.2:            # Dachplatte: nur das Bild
		return
	var side := far.normalized()
	var wide := 0.0
	for p in pts:
		wide = maxf(wide, absf((p - mid).dot(side)))
	var pane := {"tris": tris, "mid": mid, "side": side, "n": side.cross(Vector3.UP), "half": Vector2(wide, (hi.y - lo.y) * 0.5), "broken": false, "pile": null, "body": null}
	var body := StaticBody3D.new()
	body.name = "StopScheibe%d" % panes.size()
	body.collision_layer = 32                    # zu Fuß und für Schüsse fest; Autos fahren hindurch (`step`)
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(wide * 2.0, hi.y - lo.y, 0.03)
	cs.shape = box
	body.add_child(cs)
	add_child(body)
	body.global_transform = Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), mid)
	pane["body"] = body
	panes.append(pane)


func step(_delta: float, cars: Array) -> void:
	for p: Dictionary in _near:
		if p["broken"]:
			continue
		for car: Vehicle in cars:
			if car.linear_velocity.length() < 0.8:
				continue
			for k in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var q: Vector3 = car.global_transform.affine_inverse() * ((p["mid"] as Vector3) + (p["side"] as Vector3) * (p["half"] as Vector2).x * k)
				if absf(q.x) < car.size.x * 0.5 + 0.08 and absf(q.z) < car.size.z * 0.5 + 0.1 and absf(q.y) < 3.0:
					smash(p, car.linear_velocity, "car")
					break


func tick(delta: float) -> void:
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.4
		_near = panes.filter(func(p: Dictionary) -> bool: return _sys.near(p["mid"], 60.0))


func _on_glass(d: Dictionary) -> void:
	if bool(d.get("claimed", false)):
		return
	for p: Dictionary in _near:
		if p["broken"]:
			continue
		var to: Vector3 = (d["pos"] as Vector3) - p["mid"]
		if absf(to.dot(p["n"])) < 0.25 and absf(to.dot(p["side"])) < (p["half"] as Vector2).x + 0.05 and absf(to.y) < (p["half"] as Vector2).y + 0.05:
			d["claimed"] = true
			smash(p, d.get("dir", Vector3.ZERO), "shot")
			return


func _on_blast(d: Dictionary) -> void:
	for p: Dictionary in panes:
		if not p["broken"] and (p["mid"] as Vector3).distance_to(d["pos"]) < 11.0 * float(d.get("blast", 1.0)):
			smash(p, (p["mid"] as Vector3) - d["pos"], "blast")


func smash(p: Dictionary, dir: Vector3, by: String) -> void:
	p["broken"] = true
	stats["broken"] += 1
	var mid: Vector3 = p["mid"]
	(p["body"] as StaticBody3D).collision_layer = 0
	_redraw()
	var w := _sys.wreck_fx()
	if w != null:
		var low := w.floor_under(mid - Vector3(0, (p["half"] as Vector2).y * 0.7, 0), mid.y - (p["half"] as Vector2).y)
		p["pile"] = w.glass(mid, low)
	if GunFx.current != null:
		for i in 6:
			GunFx.current.impact("glass", mid + (p["side"] as Vector3) * randf_range(-1, 1) * (p["half"] as Vector2).x + Vector3(0, randf_range(-1, 1) * (p["half"] as Vector2).y, 0), dir.normalized(), dir.normalized(), 1.0, false)
	_sys.tell("shelter_glass", mid, dir, dir.length(), by)
	_sys.report("glass", mid, func() -> void: _heal(p))


func _redraw() -> void:
	var gone := {}
	for p: Dictionary in panes:
		if p["broken"]:
			for t in (p["tris"] as PackedInt32Array):
				gone[t] = true
	if gone.is_empty():
		_glass.mesh = _whole
		return
	var a := _whole.surface_get_arrays(0)
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))
	var keep := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if not gone.has(t):
			keep.append_array(idx.slice(t, t + 3))
	if keep.is_empty():
		_glass.mesh = null
		return
	a[Mesh.ARRAY_INDEX] = keep
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, _whole.surface_get_material(0))
	_glass.mesh = m


func _heal(p: Dictionary) -> void:
	if not p["broken"]:
		return
	p["broken"] = false
	(p["body"] as StaticBody3D).collision_layer = 32
	if p["pile"] != null and is_instance_valid(p["pile"]):
		(p["pile"] as Node).queue_free()
	p["pile"] = null
	_redraw()


func clear() -> void:
	for p: Dictionary in panes:
		_heal(p)
