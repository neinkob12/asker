extends Node3D
## Was in der Luft schwebt (Auftrag 67, docs/details.md, „Luft“): Atem und Auspuff bei Kälte, Dampf aus Gullys und Küchen, Laub und Papier
## hinter fahrenden Autos. Zwei Ringpuffer; geschrieben wird nur, wenn ein Wölkchen oder Blatt entsteht, den Weg rechnet der Shader
## (`dampf.gdshader`, `laub.gdshader`). In „Niedrig“ aus.

const B := preload("res://scripts/details/air_balance.gd")

var cold := false
var stats := {"breath": 0, "exhaust": 0, "gully": 0, "kitchen": 0, "leaves": 0}
var _sys: DetailsSystem
var _now := 0.0
var _puffs: Dictionary = {}              # {mm, next, mat}
var _leaves: Dictionary = {}
var _wind := Vector2.ZERO
var _due := {}                           # Quelle → Zeitpunkt des nächsten Stoßes
var _near: Array = []                    # [Art, Knoten oder Ort] in der Nähe, alle halbe Sekunde neu
var _scan := 0.0
var _gullies: Array[Vector3] = []
var _kitchens: Array = []                # [Ort, Richtung]
var _way := {}                           # Auto → Rest der Strecke bis zum nächsten Blatt
var _rng := RandomNumberGenerator.new()


func setup(sys: DetailsSystem) -> void:
	_sys = sys
	_rng.seed = 6720
	_puffs = _ring(preload("res://shaders/dampf.gdshader"), int(B.PUFF_MAX[1]), Vector2(2, 2))
	_leaves = _ring(preload("res://shaders/laub.gdshader"), int(B.LEAF_MAX[1]), Vector2(1, 1.4))
	var world: Node = sys.game.get("world")
	if world != null and world.get("placement") is Dictionary:
		for p: Dictionary in (world.get("placement") as Dictionary).get("props", []):
			if p["model"] == "manhole":
				var at := WorldBuilder.at(p["x"], p["y"], float(p.get("h", 0.0)))
				if hash(Vector2i(roundi(at.x * 10.0), roundi(at.z * 10.0))) % 100 < int(B.GULLY_SHARE * 100.0):
					_gullies.append(at)
	_find_kitchens()
	Events.on("weather_changed", _on_weather)


func _exit_tree() -> void:
	Events.off("weather_changed", _on_weather)


func _on_weather(d: Dictionary) -> void:
	_wind = Vector2(1.0, 0.45) * float(d.get("wind", 0.2)) * 1.6
	for r: Dictionary in [_puffs, _leaves]:
		(r["mat"] as ShaderMaterial).set_shader_parameter("wind", _wind)


func _ring(shader: Shader, count: int, size: Vector2) -> Dictionary:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = size
	mm.mesh = q
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0, -50, 0)))
		mm.set_instance_custom_data(i, Color(-1e5, 1.0, 0, 0))
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.custom_aabb = AABB(Vector3(-3000, -60, -3000), Vector3(6000, 200, 6000))
	add_child(inst)
	return {"mm": mm, "next": 0, "mat": mat, "node": inst}


func _put(ring: Dictionary, limit: int, at: Vector3, vel: Vector3, end: float, data: Color) -> void:
	if limit <= 0:
		return
	var i: int = int(ring["next"]) % limit
	ring["next"] = i + 1
	var mm: MultiMesh = ring["mm"]
	mm.set_instance_transform(i, Transform3D(Basis(vel, Vector3(end, 1, 0), Vector3(_rng.randf(), 0, 1)), at))
	mm.set_instance_custom_data(i, data)


## Ein Wölkchen der Art `kind` (Zeile in `AirBalance.PUFFS`).
func puff(kind: String, at: Vector3, vel: Vector3, strength := 1.0) -> void:
	var k: Dictionary = B.PUFFS[kind]
	var s: Vector2 = k["size"]
	var spread := 0.75 + _rng.randf() * 0.5
	_put(_puffs, B.PUFF_MAX[DetailsSystem.level()], at, vel, s.y * spread, Color(_now, float(k["life"]) * spread, float(k["a"]) * strength, s.x))
	stats[kind] += 1


func leaf(at: Vector3, vel: Vector3) -> void:
	var paper := _rng.randf() < B.LEAF_PAPER
	_put(_leaves, B.LEAF_MAX[DetailsSystem.level()], at, vel, 0.0, Color(_now, _rng.randf_range(9.0, 16.0), _rng.randf_range(0.10, 0.16) if paper else _rng.randf_range(0.06, 0.10), 0.9 if paper else _rng.randf() * 0.75))
	stats["leaves"] += 1


static func is_cold(hour: float, rain: float) -> bool:
	return hour >= B.COLD_HOURS[0] or hour < B.COLD_HOURS[1] or rain > 0.3


func tick(delta: float) -> void:
	_now += delta
	(_puffs["mat"] as ShaderMaterial).set_shader_parameter("jetzt", _now)
	(_leaves["mat"] as ShaderMaterial).set_shader_parameter("jetzt", _now)
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.5
		_look_around()
	for e: Array in _near:
		var key: Variant = e[1]
		if e[0] == "leaves":
			_swirl(key, delta)
			continue
		if float(_due.get(key, 0.0)) > _now:
			continue
		var every: Vector2 = B.PUFFS[e[0]]["every"]
		_due[key] = _now + _rng.randf_range(every.x, every.y)
		_blow(e[0], key)


func _look_around() -> void:
	_near.clear()
	var me := _sys.player_pos()
	var dn: DayNight = _sys.game.get("day_night")
	var hour := dn.hour if dn != null else 12.0
	cold = is_cold(hour, float(dn.weather.get("wet", 0.0)) if dn != null else 0.0)
	if me.y < -3.0:                                      # in der U-Bahn-Station
		return
	if cold:
		var people: Array = []
		for p in get_tree().get_nodes_in_group("pedestrians"):
			var ped := p as Node3D
			if ped != null and ped.visible and ped.global_position.distance_to(me) < B.RANGE and not bool(ped.get("dead")):
				people.append(ped)
		people.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(me) < b.global_position.distance_squared_to(me))
		for p: Node3D in people.slice(0, B.PEOPLE):
			_near.append(["breath", p.get_instance_id()])
		var gull := _gullies.filter(func(g: Vector3) -> bool: return g.distance_to(me) < B.RANGE_STEAM)
		gull.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(me) < b.distance_squared_to(me))
		for g: Vector3 in gull.slice(0, B.GULLIES):
			_near.append(["gully", g])
	for group: String in ["traffic_vehicles", "vehicles"]:
		for c in get_tree().get_nodes_in_group(group):
			var car := c as Node3D
			if car == null or car.global_position.distance_to(me) > B.RANGE_CAR or not _is_car(car):
				continue
			_near.append(["leaves", car.get_instance_id()])
			if cold and _runs(car):
				_near.append(["exhaust", car.get_instance_id()])
	if hour >= B.KITCHEN_HOURS[0] and hour < B.KITCHEN_HOURS[1]:
		var list := _kitchens.filter(func(k: Array) -> bool: return (k[0] as Vector3).distance_to(me) < B.RANGE_STEAM)
		list.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector3).distance_squared_to(me) < (b[0] as Vector3).distance_squared_to(me))
		for k: Array in list.slice(0, B.KITCHENS):
			_near.append(["kitchen", k])
	if _due.size() > 400:
		_due.clear()
	if _way.size() > 200:
		_way.clear()


## Abluft über der Tür von Küchen: seitlich über dem Schild, fest aus der Lage der Front.
func _find_kitchens() -> void:
	var fronts := get_tree().get_first_node_in_group("shop_fronts")
	if fronts == null:
		return
	for it: Dictionary in fronts.get("items"):
		if String(it["kind"]) in B.KITCHEN_SHOPS:
			var yaw := float(it.get("yaw", 0.0))
			var out := Vector3(sin(yaw), 0, cos(yaw))
			var side := Vector3(cos(yaw), 0, -sin(yaw))
			_kitchens.append([Vector3(float(it["x"]), 3.55, float(it["z"])) + out * 0.35 + side * (float(it["w"]) * 0.5 - 0.35), out])


static func _is_car(car: Node3D) -> bool:
	var v: Variant = car.get("veh")
	return v == null or not String(v.kind) in ["bike", "scooter", "ebike"]


static func _runs(car: Node3D) -> bool:
	return car.get("veh") != null or bool(car.get("driven")) or (car is RigidBody3D and (car as RigidBody3D).linear_velocity.length() > 0.5)


static func _length(car: Node3D) -> float:
	var v: Variant = car.get("veh")
	if v != null:
		return v.hl * 2.0
	var s: Variant = car.get("size")
	return (s as Vector3).z if s is Vector3 else 4.2


func _blow(kind: String, key: Variant) -> void:
	match kind:
		"breath":
			var ped := instance_from_id(key) as Node3D
			if ped == null:
				return
			var fwd: Vector3 = _face_dir(ped)
			var v: Vector3 = ped.get("velocity") if ped.get("velocity") is Vector3 else Vector3.ZERO
			for i in 3:
				puff("breath", ped.global_position + Vector3(0, _mouth(ped), 0) + fwd * 0.16, v * 0.75 + fwd * (0.55 + 0.2 * i) + Vector3(0, 0.05, 0), 1.0 - 0.2 * i)
		"exhaust":
			var car := instance_from_id(key) as Node3D
			if car == null:
				return
			var back := car.global_basis.z.normalized() * _back_sign(car)
			var speed := absf(float(car.get("speed")) if car.get("speed") != null else 0.0)
			puff("exhaust", car.global_position + back * (_length(car) * 0.5 + 0.02) + car.global_basis.x * 0.42 + Vector3(0, 0.28, 0), back * (0.9 - minf(speed, 9.0) * 0.1) + Vector3(0, 0.12, 0), clampf(1.1 - speed * 0.07, 0.25, 1.0))
		"gully":
			puff("gully", (key as Vector3) + Vector3(_rng.randf_range(-0.18, 0.18), 0.05, _rng.randf_range(-0.18, 0.18)), Vector3(0, _rng.randf_range(0.55, 0.95), 0))
		"kitchen":
			puff("kitchen", key[0], (key[1] as Vector3) * _rng.randf_range(0.5, 0.8) + Vector3(0, 0.55, 0))


## Vorn ist bei Autos −z; Körper des Verkehrs schauen nach `veh.dir`.
static func _back_sign(car: Node3D) -> float:
	var v: Variant = car.get("veh")
	if v == null:
		return 1.0
	var d: Vector2 = v.dir
	return -1.0 if car.global_basis.z.dot(Vector3(d.x, 0, d.y)) > 0.0 else 1.0


static func _face_dir(ped: Node3D) -> Vector3:
	var m: Variant = ped.get("model")
	if m is Node3D and is_instance_valid(m):
		return (m as Node3D).global_basis.z.normalized()
	return -ped.global_basis.z


static func _mouth(ped: Node3D) -> float:
	var m: Variant = ped.get("model")
	return 1.56 * ((m as Node3D).scale.y if m is Node3D else 1.0)


## Laub hinter einem schnellen Auto: je Meter Weg, nicht je Bild.
func _swirl(id: int, delta: float) -> void:
	var car := instance_from_id(id) as Node3D
	if car == null:
		return
	var speed := absf(float(car.get("speed")) if car.get("speed") != null else 0.0)
	if car is RigidBody3D:
		speed = maxf(speed, (car as RigidBody3D).linear_velocity.length())
	if speed < B.LEAF_SPEED:
		return
	var left: float = float(_way.get(id, 0.0)) - speed * delta * B.LEAF_RATE
	while left < 0.0:
		left += _rng.randf_range(0.5, 1.5)
		var back := car.global_basis.z.normalized() * _back_sign(car)
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var at := car.global_position + back * (_length(car) * 0.5 - _rng.randf() * 1.5) + car.global_basis.x * side * _rng.randf_range(0.7, 1.15)
		leaf(Vector3(at.x, car.global_position.y, at.z), -back * speed * 0.45 + car.global_basis.x * side * _rng.randf_range(0.4, 1.8) + Vector3(0, _rng.randf_range(0.6, 1.9), 0))
	_way[id] = left


func clear() -> void:
	_near.clear()
	_due.clear()
	_way.clear()
