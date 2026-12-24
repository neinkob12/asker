extends RefCounted
## Was im Rhein treibt oder untergeht (Auftrag 67, docs/wasser.md): Autos, Busse, Zweiräder, Tonnen, Kisten, Flaschen. Jede Art ist eine Zeile in
## `WaterBalance.FLOAT`; gerechnet wird an vier Ecken, deshalb kippt ein Wagen von selbst dorthin, wo er zuerst vollläuft.

const B := preload("res://scripts/details/water/water_balance.gd")

var game: Node
var items: Array[Dictionary] = []                 # {id, kind, d, t, size, mid, ring, bub, car}
var stats := {"in": 0, "sunk": 0, "exits": 0}


static func kind_of(b: Node) -> String:
	if b.has_meta("water_kind"):
		return b.get_meta("water_kind")
	if b.is_in_group("vehicles"):
		var s: Variant = b.get("size")
		return "bus" if s is Vector3 and (s as Vector3).z > 7.5 else "car"
	if b.is_in_group("fallen_bikes") or b.is_in_group("twowheelers"):
		return "wheeler"
	var k: Variant = b.get("kind")
	if k is String and B.FLOAT.has(k):
		return k
	return "default"


func has(b: Object) -> bool:
	var id := b.get_instance_id()
	return items.any(func(e: Dictionary) -> bool: return int(e["id"]) == id)


func add(b: PhysicsBody3D) -> void:
	if has(b):
		return
	var kind := kind_of(b)
	var box := _box_of(b)
	var car := b.is_in_group("vehicles")
	if items.size() >= B.BODIES_MAX:
		_drop_oldest()
	items.append({"id": b.get_instance_id(), "kind": kind, "d": B.FLOAT[kind], "t": 0.0, "size": box.size, "mid": box.get_center(), "ring": 0.0, "bub": 1.0, "car": car, "age": 0.0})
	stats["in"] += 1
	if b is RigidBody3D:
		var rb := b as RigidBody3D
		var mass := rb.mass if not car else maxf(rb.mass, 900.0)
		SplashFx.splash(rb.global_transform * box.get_center(), absf(rb.linear_velocity.y) + 0.3 * Vector2(rb.linear_velocity.x, rb.linear_velocity.z).length(), mass, clampf(maxf(box.size.x, box.size.z) * 0.6, 0.15, 2.6))
		rb.sleeping = false
		if car:
			Events_send("vehicle_in_water", {"vehicle": b, "pos": rb.global_position})
			Events_send("fire_douse", {"pos": rb.global_position, "radius": 3.0, "amount": 100.0})
	elif b is CharacterBody3D:
		SplashFx.splash(b.global_position, absf((b as CharacterBody3D).velocity.y), 60.0, 0.9)
		b.set_physics_process(false)
		b.collision_layer = 0


## Der Autoload über den Baum: Das Skript läuft auch in Prüfungen ohne Spiel.
static func Events_send(what: String, d: Dictionary) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var ev := tree.root.get_node_or_null("Events") if tree != null else null
	if ev != null:
		ev.call("send", what, d)


static func _box_of(b: Node3D) -> AABB:
	var s: Variant = b.get("size")
	if b.is_in_group("vehicles") and s is Vector3:
		return AABB(Vector3(-(s as Vector3).x * 0.5, 0.12, -(s as Vector3).z * 0.5), Vector3((s as Vector3).x, (s as Vector3).y, (s as Vector3).z))
	var out := AABB()
	var first := true
	for c in b.get_children():
		var cs := c as CollisionShape3D
		if cs == null or cs.shape == null:
			continue
		var a := cs.transform * cs.shape.get_debug_mesh().get_aabb()
		out = a if first else out.merge(a)
		first = false
	return out if not first else AABB(Vector3(-0.2, 0, -0.2), Vector3(0.4, 0.4, 0.4))


func _drop_oldest() -> void:
	for i in items.size():
		if not bool(items[i]["car"]):
			var n := instance_from_id(int(items[i]["id"])) as Node
			if n != null:
				n.queue_free()
			items.remove_at(i)
			return


## 0 dicht .. 1 vollgelaufen.
static func flooded(e: Dictionary) -> float:
	var d: Dictionary = e["d"]
	return clampf(float(e["t"]) / float(d["flood"]), 0.0, 1.0) if d.has("flood") else 0.0


func flooded_of(b: Object) -> float:
	for e in items:
		if int(e["id"]) == b.get_instance_id():
			return flooded(e)
	return 0.0


func physics(delta: float, player_at: Vector3) -> void:
	var i := items.size() - 1
	while i >= 0:
		var e := items[i]
		var b := instance_from_id(int(e["id"])) as PhysicsBody3D
		var keep := b != null and b.is_inside_tree() and not b.is_queued_for_deletion()
		if keep:
			keep = _step_body(e, b as RigidBody3D, delta) if b is RigidBody3D else _step_wheeler(e, b, delta)
			if keep and not bool(e["car"]) and float(e["age"]) > 45.0 and b.global_position.distance_to(player_at) > B.FAR:
				b.queue_free()
				keep = false
		if not keep:
			items.remove_at(i)
		i -= 1


func _step_body(e: Dictionary, b: RigidBody3D, delta: float) -> bool:
	if b.has_meta("carried"):
		return false
	var size: Vector3 = e["size"]
	var mid: Vector3 = e["mid"]
	var d: Dictionary = e["d"]
	e["age"] = float(e["age"]) + delta
	var xf := b.global_transform
	var g := 9.8 * b.gravity_scale
	var h := maxf(size.y, 0.12)
	var full := flooded(e)
	var wet := 0.0
	var top := -INF
	for k in 4:
		var c := Vector3((size.x if k & 1 else -size.x) * 0.42, 0.0, (size.z if k & 2 else -size.z) * 0.42)
		var low := xf * (mid + c - Vector3(0, size.y * 0.5, 0))
		var high := xf * (mid + c + Vector3(0, size.y * 0.5, 0))
		var y0 := minf(low.y, high.y)
		top = maxf(top, maxf(low.y, high.y))
		var s := clampf((B.LEVEL - y0) / h, 0.0, 1.0)
		wet += s * 0.25
		if s <= 0.0:
			continue
		var lift := float(d["lift"])
		if d.has("flood"):
			# vorn (−Z) sitzt der Motor: Dort läuft es zuerst voll, die Nase geht unter
			var lead := float(d.get("front", 0.0)) * (1.0 if c.z < 0.0 else -1.0)
			lift = lerpf(lift, float(d["lift_end"]), smoothstep(0.0, 1.0, clampf(full * (1.0 + lead), 0.0, 1.0)))
		b.apply_force(Vector3(0, b.mass * g * 0.25 * lift * s, 0), xf * (mid + c) - xf.origin)
	if wet <= 0.0:
		if xf.origin.y > B.LEVEL + 1.5 or not WaterArea.inside(xf.origin):
			return false                                  # wieder draußen (hinausgeworfen, aufgehoben)
		return true
	e["t"] = float(e["t"]) + delta * wet
	b.sleeping = false
	var stream := WaterArea.flow(xf.origin)
	var rel := b.linear_velocity - stream
	var drag := float(d["drag"]) * wet
	var v := Vector3(rel.x * exp(-drag * delta), b.linear_velocity.y * exp(-drag * (2.6 if absf(b.linear_velocity.y) > 0.4 else 1.6) * delta), rel.z * exp(-drag * delta))
	b.linear_velocity = Vector3(v.x + stream.x, v.y, v.z + stream.z)
	b.angular_velocity *= exp(-(1.3 + drag * 0.5) * delta)
	_show(e, xf * mid, delta, wet, full)
	if bool(e["car"]):
		_car(e, b, wet, full)
	var sinks := float(d.get("lift_end", d["lift"])) < 1.0            # was schwimmt, taucht nur kurz unter
	if (sinks and top < B.LEVEL - 0.5) or xf.origin.y < B.LEVEL - 6.0:
		if bool(e["car"]) and game != null and game.get("current_vehicle") == b:
			return true
		SplashFx.foam(Vector3(xf.origin.x, B.LEVEL + 0.02, xf.origin.z), maxf(size.x, size.z) * 0.9, 0.8, 4.0)
		stats["sunk"] += 1
		Events_send("thing_sunk", {"kind": e["kind"], "pos": xf.origin})
		b.queue_free()
		return false
	return true


func _car(e: Dictionary, b: RigidBody3D, wet: float, full: float) -> void:
	if wet > B.CAR_ENGINE and not bool(b.get("flooded")):
		b.set("flooded", true)
	if full > B.CAR_OUT and game != null and game.get("current_vehicle") == b:
		stats["exits"] += 1
		Events_send("vehicle_exit_request", {"vehicle": b})
	if full > 0.12 and wet > 0.3:
		e["bub"] = float(e["bub"]) - 0.0167
		if float(e["bub"]) <= 0.0:
			e["bub"] = randf_range(0.35, 0.8)
			var size: Vector3 = e["size"]
			var nose := b.global_transform * Vector3(randf_range(-0.4, 0.4) * size.x, 0.6, -size.z * randf_range(0.2, 0.5) * (1.0 if randf() < 0.7 else -0.6))
			var at := Vector3(nose.x, B.LEVEL + 0.03, nose.z)
			SplashFx.foam(at, randf_range(1.0, 2.0), 0.9, 1.6)
			SplashFx.drops(at, 0.7)
			if randf() < 0.45:
				SplashFx.sound(&"bubbles", at, -4.0)


func _show(e: Dictionary, at: Vector3, delta: float, wet: float, full: float) -> void:
	e["ring"] = float(e["ring"]) - delta
	if float(e["ring"]) > 0.0 or wet > 0.98:
		return
	var size: Vector3 = e["size"]
	var big := maxf(size.x, size.z)
	e["ring"] = B.RING_EVERY * (3.0 if big < 0.5 else 1.6) + 0.4 * full
	SplashFx.ring(Vector3(at.x, B.LEVEL + 0.02, at.z), big * 1.5 + 0.7, 0.4 if big < 1.0 else 0.6, 2.2)


## Zweiräder sind kein Starrkörper: Sie kippen und sinken von selbst.
func _step_wheeler(e: Dictionary, b: PhysicsBody3D, delta: float) -> bool:
	e["t"] = float(e["t"]) + delta
	var t := float(e["t"])
	var stream := WaterArea.flow(b.global_position)
	b.global_position += Vector3(stream.x * 0.7, -0.35 - 0.65 * smoothstep(0.4, 2.0, t), stream.z * 0.7) * delta
	b.rotate_object_local(Vector3(0.3, 0, 1).normalized(), 0.75 * delta * exp(-t * 0.4))
	e["bub"] = float(e["bub"]) - delta
	if float(e["bub"]) <= 0.0 and t < 4.0:
		e["bub"] = 0.5
		SplashFx.foam(Vector3(b.global_position.x, B.LEVEL + 0.02, b.global_position.z), 1.0, 0.8, 1.6)
	if b.global_position.y > B.LEVEL - 2.2:
		return true
	stats["sunk"] += 1
	var riding: Variant = game.get("riding") if game != null else null
	if riding != null and riding is Object and is_instance_valid(riding) and riding.get("wheelers") is Array:
		(riding.get("wheelers") as Array).erase(b)
	b.queue_free()
	return false


## Neues Spiel: Was treibt, verschwindet.
func clear() -> void:
	for e in items:
		var n := instance_from_id(int(e["id"])) as Node
		if n != null and not bool(e["car"]):
			n.queue_free()
	items.clear()
