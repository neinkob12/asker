class_name RunOver
extends Node3D
## Leichtes vor und unter Fahrzeugen (Auftrag 65, docs/hindernisse.md): E-Roller, Räder, Mopeds, Stühle, Tonnen, Kartons halten kein Auto auf.
## Räder und Roller gehen kaputt (Vorderrad ab, Gabel und Rahmen verbogen) und werden überrollt, Möbel werden platt, Tonnen verlieren ihre Säcke.
## Alles Leichte liegt auf Ebene 32, die ein Auto nicht sieht: Es kann nicht springen, sich verdrehen oder hängen. Was der Fahrer spürt
## (Tempo, Delle, Ruck je Achse, Ton), rechnet dieses Skript aus Masse und Tempo. Verkehr, Bus und Polizei tun dasselbe ohne Folgen für sie.
## Werte: `ObstaclesBalance` (`HIT_*`, `WRECK_*`, `FLAT`, `SPILL`).

const B := preload("res://scripts/obstacles/obstacles_balance.gd")
const NEAR := 6.5                        # m um die Wagenmitte
const TRAFFIC_RANGE := 55.0

var game: Node
var ob: Node                             # das System `ObstaclesSystem`
var wrecks: Array = []                   # {body: FallenBike, t} und lose Räder
var stats := {"hits": 0, "wrecked": 0, "flattened": 0, "spilled": 0, "bumps": 0}
var _near: Array = []
var _scan := 0.0
var _traffic_t := 0.0
var _clean_t := 0.0
var _axles := {}                         # "Ding:Achse" -> Seite, auf der die Achse zuletzt war
var _flat := {}                          # Netz -> plattgedrücktes Netz
var _wheel_shape: CylinderShape3D
var _rng := RandomNumberGenerator.new()


func setup(g: Node, system: Node) -> void:
	game = g
	ob = system
	_rng.seed = 6502
	_wheel_shape = CylinderShape3D.new()
	_wheel_shape.height = 0.08
	_wheel_shape.radius = 0.16
	# die Wracks von Rad und E-Roller schon beim Laden, damit der erste Aufprall nicht ruckelt
	for look: String in ["", "scooter"] + TwoWheeler.LOOKS:
		var kind := "scooter" if look == "scooter" else "bike"
		var w := TwoWheeler.new()
		w.setup(kind, Color(0, 0, 0, 0), look)
		for mi: MeshInstance3D in w.model.find_children("*", "MeshInstance3D", true, false):
			_crushed(mi.mesh, kind)
		w.free()


func clear() -> void:
	for w: Dictionary in wrecks:
		if is_instance_valid(w["body"]):
			(w["body"] as Node).queue_free()
	wrecks.clear()
	_axles.clear()


func tick(car: RigidBody3D, delta: float) -> void:
	if car != null:
		_scan -= delta
		if _scan <= 0.0:
			_scan = 0.08
			_near = _light_near(car.global_position, NEAR + car.linear_velocity.length() * 0.12)
		if not _near.is_empty():
			_player_car(car, delta)
		_ride_over(car)
	elif not _axles.is_empty():
		_axles.clear()
	_traffic_t -= delta
	if _traffic_t <= 0.0:
		_traffic_t = 0.1
		_traffic()
	_clean_t -= delta
	if _clean_t <= 0.0:
		_clean_t = 1.0
		_clean()
	for w: Dictionary in wrecks:
		w["t"] += delta


func _light_near(at: Vector3, r: float) -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("physprops"):
		var b := n as RigidBody3D
		if b != null and b.global_position.distance_squared_to(at) < r * r and not b.has_meta("carried") and b.get("kind") != "pole" and not b.freeze:
			out.append(b)
	return out


static func _reach_of(b: RigidBody3D) -> float:
	if b is FallenBike:
		return 0.85 if b.mass > 40.0 else 0.6      # halbe Länge: Das Auto darf nicht vorher an ihm anstoßen
	return clampf(float(b.get("height")) * 0.3 if b.get("height") != null else 0.3, 0.06, 0.45)


static func _center(b: RigidBody3D) -> Vector3:
	return b.global_transform * (Vector3(0, 0.4, 0) if b is FallenBike else (b.get("com") as Vector3) if b.get("com") != null else Vector3.ZERO)


# ====================================================================================================== Das Auto des Spielers

func _player_car(car: RigidBody3D, delta: float) -> void:
	var v := car.linear_velocity
	v.y = 0.0
	var size: Vector3 = car.get("size")
	var inv := car.global_transform.affine_inverse()
	var lv := inv.basis * v
	for b: Variant in _near:
		if not is_instance_valid(b):
			continue
		var body: RigidBody3D = b
		var l := inv * _center(body)
		var r := _reach_of(body)
		var rel := v - Vector3(body.linear_velocity.x, 0, body.linear_velocity.z)
		var look := lv.abs() * delta * 1.6
		if absf(l.y) > 1.7 or absf(l.x) > size.x * 0.5 + r + look.x or absf(l.z) > size.z * 0.5 + r + look.z:
			continue
		var inside := absf(l.x) < size.x * 0.5 - 0.05 and absf(l.z) < size.z * 0.5 - 0.3
		if not inside and rel.length() > 0.6 and rel.dot(car.global_transform.basis * Vector3(l.x, 0, l.z)) > 0.0 and Engine.get_physics_frames() - int(body.get_meta("hit_at", -999)) > 42:
			_strike(body, v, rel.length(), absf(l.x) / (size.x * 0.5), signf(l.x) * car.global_transform.basis.x, car)
		if inside:
			_under(body)


## Ein Fahrzeug trifft das Ding. `off`: 0 = mittig vor dem Bug, 1 = an der Ecke. `side`: nach außen. `car` nur beim Auto des Spielers.
func _strike(b: RigidBody3D, vel: Vector3, speed: float, off: float, side: Vector3, car: RigidBody3D) -> void:
	b.set_meta("hit_at", Engine.get_physics_frames())
	b.sleeping = false
	stats["hits"] += 1
	var at := _center(b)
	if b is FallenBike:
		var f := b as FallenBike
		f.collision_mask = 1 | PhysProps.LAYER                   # ohne Fahrzeuge: Es rutscht unter dem Wagen durch
		if speed >= B.WRECK_SPEED and not f.wrecked:
			_wreck(f, vel)
		var share := 0.5 if off < 0.75 else 0.85
		f.linear_velocity = vel * (share if speed > 3.0 else 1.15) + side * (0.4 if off < 0.75 else 1.5 + speed * 0.12) + Vector3(0, minf(0.25 + speed * 0.05, 1.4) if off >= 0.75 else 0.2, 0)
		# es klappt schnell flach, sonst ragt es beim Überfahren durch Blech und Türen
		if speed > 1.5 and f.global_transform.basis.y.y > 0.3:
			var ax := f.global_transform.basis.z
			var turn := signf(Vector3.UP.cross(vel).dot(ax)) if absf(vel.normalized().dot(ax)) < 0.95 else -signf(f.global_transform.basis.x.y + 0.001)
			f.angular_velocity = ax * turn * clampf(4.0 + speed * 0.55, 5.0, 14.0)
			f.side = -turn
		f.angular_velocity += Vector3.UP * _rng.randf_range(-2.0, 2.0) * minf(speed * 0.2, 2.0)
	else:
		_spill(b, vel, speed)
	var heavy := b.mass
	if car == null:
		if speed > 2.0:
			ob.fx.play("crunch" if heavy > 6.0 else "dent", at, clampf(speed * 0.5 - 6.0, -8.0, 0.0))
		return
	if heavy < 2.0:
		return                                                  # Dosen, Flaschen, Papier
	var keep := maxf(1.0 - heavy / 1400.0 * B.HIT_KEEP * 2.0, B.HIT_KEEP_MIN)
	car.linear_velocity = Vector3(car.linear_velocity.x * keep, car.linear_velocity.y, car.linear_velocity.z * keep)
	var hurt := minf(heavy * speed * B.HIT_DAMAGE, B.HIT_DAMAGE_MAX)
	if speed > 4.0 and hurt > 0.4 and not b.has_meta("hurt"):
		b.set_meta("hurt", true)                                 # eine Delle je Ding, und die Lenkung bleibt gerade
		var pull: float = car.get("pull")
		var pt := car.to_local(at)
		var size: Vector3 = car.get("size")
		car.call("apply_damage", hurt, Vector3(clampf(pt.x, -size.x * 0.5, size.x * 0.5), 0.45, clampf(pt.z, -size.z * 0.5, size.z * 0.5)))
		car.set("pull", pull)
	car.call("jolt", 0.15, -minf(speed * heavy * 0.0006, 0.35))
	ob.fx.play("crunch", at, clampf(speed * 0.45 - 6.0 + heavy * 0.03, -9.0, 3.0))
	if speed > 6.0 and (b is FallenBike or heavy > 12.0):
		ob.fx.sparks(Vector3(at.x, car.global_position.y + 0.12, at.z), (vel.normalized() + Vector3.UP * 0.5).normalized(), clampf(speed * 0.1, 0.8, 2.0))


## Es ist unter dem Wagen: Der schiebt es nicht länger vor sich her, sondern rollt darüber.
func _under(b: RigidBody3D) -> void:
	if b.collision_mask & 4:
		b.collision_mask &= ~4
		b.linear_velocity *= 0.5
		b.set_meta("under", true)
	if b.has_meta("flat"):
		return
	if b is FallenBike:
		var f := b as FallenBike
		if f.wrecked and f.global_transform.basis.y.y < 0.5:
			b.set_meta("flat", true)
			f.two.model.scale = Vector3(0.6, 0.94, 1.03)        # liegt auf der Seite: flach heißt schmal
			stats["flattened"] += 1
	elif B.FLAT.has(b.get("kind")):
		b.set_meta("flat", true)
		stats["flattened"] += 1
		var share: float = B.FLAT[b.get("kind")]
		for ch in b.get_children():
			if ch is MeshInstance3D and (ch as MeshInstance3D).mesh != null:
				# quer zu der Seite platt, die gerade nach oben zeigt
				var up := (b.global_transform.basis.inverse() * Vector3.UP).abs()
				var ax := up.max_axis_index()
				var sc := Vector3.ONE * 1.04
				sc[ax] = share
				var box := (ch as MeshInstance3D).mesh.get_aabb()
				var low := (b.global_transform.basis.inverse() * Vector3.DOWN)[ax] > 0.0
				var keep: float = box.end[ax] if low else box.position[ax]
				var move := Vector3.ZERO
				move[ax] = keep * (1.0 - share)
				(ch as MeshInstance3D).transform = Transform3D(Basis.from_scale(sc), move)
		ob.fx.play("crunch", b.global_position, -2.0)


# ====================================================================================================== Räder über etwas Liegendes

## Jede Achse, die über ein Rad, ein Wrack oder einen Mast rollt, gibt einen Ruck, einen Ton und nimmt etwas Tempo.
func _ride_over(car: RigidBody3D) -> void:
	var speed := Vector2(car.linear_velocity.x, car.linear_velocity.z).length()
	if speed < 0.4:
		return
	var size: Vector3 = car.get("size")
	var inv := car.global_transform.affine_inverse()
	var list: Array = ob.masts.ridges()
	for b: Variant in _near:
		if not is_instance_valid(b) or (b as RigidBody3D).mass < 6.0:
			continue
		var n: RigidBody3D = b
		var along := n.global_transform.basis.z if n is FallenBike else n.global_transform.basis.x
		var half := 0.6 if n is FallenBike else 0.3
		if n is FallenBike and n.global_transform.basis.y.y > 0.6:
			continue
		list.append({"a": n.global_position - along * half, "b": n.global_position + along * half, "h": 0.05 + n.mass * 0.0008, "id": n.get_instance_id(), "sound": "crunch"})
	for r: Dictionary in list:
		if (r["a"] as Vector3).distance_to(car.global_position) > 12.0 and (r["b"] as Vector3).distance_to(car.global_position) > 12.0:
			continue
		var a := inv * (r["a"] as Vector3)
		var b := inv * (r["b"] as Vector3)
		if minf(a.y, b.y) > 0.7 or maxf(a.y, b.y) < -1.5:
			continue
		for axle in 2:
			var z := size.z * (-0.3 if axle == 0 else 0.3)
			var key := "%d:%d" % [r["id"], axle]
			# Wo liegt es in der Spur? Mitte des Stücks, das unter der Wagenbreite liegt
			var t0 := 0.0
			var t1 := 1.0
			var dx := b.x - a.x
			var w := size.x * 0.5 + 0.05
			if absf(dx) > 0.001:
				var u := (-w - a.x) / dx
				var o := (w - a.x) / dx
				t0 = maxf(0.0, minf(u, o))
				t1 = minf(1.0, maxf(u, o))
			elif absf(a.x) > w:
				t1 = -1.0
			if t0 > t1:
				_axles.erase(key)
				continue
			var p := a.lerp(b, (t0 + t1) * 0.5)
			var now := signf(p.z - z)
			if _axles.has(key) and _axles[key] != now and absf(p.z - z) < 1.2:
				_bump(car, r, speed, axle, p.x / (size.x * 0.5))
			_axles[key] = now
	if _axles.size() > 80:
		_axles.clear()


func _bump(car: RigidBody3D, r: Dictionary, speed: float, axle: int, x: float) -> void:
	stats["bumps"] += 1
	var h: float = minf(r["h"], 0.12)
	var hard := clampf(speed / 9.0, 0.35, 1.2)
	car.call("jolt", h * 11.0 * hard, (1.0 if axle == 0 else -1.0) * h * 5.0 * hard, -x * h * 4.0 * hard)
	car.linear_velocity = Vector3(car.linear_velocity.x * 0.985, car.linear_velocity.y, car.linear_velocity.z * 0.985)
	ob.fx.play(r["sound"], car.global_transform * Vector3(x * 0.8, 0.0, 0.0), clampf(speed * 0.4 - 9.0, -9.0, -1.0))
	if speed > 7.0:
		ob.fx.sparks(car.global_transform * Vector3(x * 0.8, 0.05, 1.0), Vector3.UP, 0.7)


# ====================================================================================================== Kaputt

## Aus einem Rad oder Roller wird ein Wrack: verbogen, das Vorderrad fliegt weg. Es bleibt liegen, hält niemanden auf und verschwindet später.
func _wreck(f: FallenBike, vel: Vector3) -> void:
	f.wrecked = true
	stats["wrecked"] += 1
	var h := get_tree().get_first_node_in_group("riders_handler")
	if h != null and h.get("bikes") is Array:
		(h.get("bikes") as Array).erase(f)
	for e: Dictionary in (ob.loose as Array).duplicate():
		if e["bike"] == f:
			(ob.loose as Array).erase(e)
	f.parked = false
	f.tips = true
	f.is_settled = false
	f.remove_from_group("fallen_bikes")
	f.remove_from_group("road_obstacles")
	var two := f.two
	if two.wheel_f != null:
		_loose_wheel(two, vel)
	for mi: MeshInstance3D in two.model.find_children("*", "MeshInstance3D", true, false):
		if two.kind in ["bike", "scooter"]:
			mi.mesh = _crushed(mi.mesh, two.kind)
	var bend := _rng.randf_range(0.7, 1.2) * (1.0 if _rng.randf() < 0.5 else -1.0)
	if two.fork != null:
		two.fork.rotate_object_local(Vector3.UP, bend)
		two.fork.rotate_object_local(Vector3.RIGHT, _rng.randf_range(0.1, 0.35))
	if two.wheel_r != null:
		two.wheel_r.transform.basis = Basis(Vector3.UP, 0.25 * signf(bend)) * two.wheel_r.transform.basis * Basis.from_scale(Vector3(1.0, 0.86, 1.05))
	wrecks.append({"body": f, "t": 0.0})


func _loose_wheel(two: TwoWheeler, vel: Vector3) -> void:
	var w := two.wheel_f
	var xf := w.global_transform
	w.get_parent().remove_child(w)
	two.wheel_f = null
	var b := PhysProps.PropBody.new()
	b.name = "LosesRad"
	b.kind = "light"
	b.height = 0.2
	b.mass = 1.8
	b.collision_layer = PhysProps.LAYER
	b.collision_mask = 1
	b.linear_damp = 0.15
	b.angular_damp = 0.4
	b.contact_monitor = true
	b.max_contacts_reported = 2
	var cs := CollisionShape3D.new()
	cs.shape = _wheel_shape if float(two.spec["wheel_r"]) < 0.2 else _wide_wheel(float(two.spec["wheel_r"]))
	cs.rotation.z = PI * 0.5
	b.add_child(cs)
	add_child(b)
	b.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin + Vector3(0, 0.05, 0))
	w.transform = Transform3D(Basis.from_scale(Vector3(1.0, 0.92, 1.04)), Vector3.ZERO)
	b.add_child(w)
	b.linear_velocity = vel * _rng.randf_range(1.0, 1.25) + Vector3(_rng.randf_range(-1.5, 1.5), 1.2 + vel.length() * 0.05, _rng.randf_range(-1.5, 1.5))
	b.angular_velocity = Vector3(_rng.randf_range(-6, 6), _rng.randf_range(-4, 4), _rng.randf_range(-6, 6))
	wrecks.append({"body": b, "t": 0.0})


static func _wide_wheel(r: float) -> CylinderShape3D:
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = 0.08
	return s


func _crushed(mesh: Mesh, kind: String) -> Mesh:
	if not _flat.has(mesh):
		_flat[mesh] = WreckMesh.build(WreckMesh.crush(WreckMesh.soup(mesh), 0.96, 0.035 if kind == "scooter" else 0.045, 1.3))
	return _flat[mesh]


## Behälter: Der Deckel geht auf, die Säcke fliegen heraus.
func _spill(b: RigidBody3D, vel: Vector3, speed: float) -> void:
	var kind := String(b.get("kind")) if b.get("kind") != null else ""
	if speed < B.SPILL_SPEED or not B.SPILL.has(kind) or b.has_meta("spilled"):
		return
	b.set_meta("spilled", true)
	stats["spilled"] += 1
	for e: Array in B.SPILL[kind]:
		if not FindsModels.parts.has(e[0]):
			continue
		for i in int(e[1]):
			if PhysBudget.over_budget():
				return
			var box: AABB = FindsModels.parts[e[0]]["aabb"]
			var s := PhysProps.PropBody.new()
			s.name = "Sack"
			s.kind = "sack"
			s.mass = 4.0
			s.height = box.size.y
			s.collision_layer = PhysProps.LAYER
			s.collision_mask = 1 | PhysProps.LAYER
			s.linear_damp = 0.6
			s.angular_damp = 1.2
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = box.size * 0.8
			cs.shape = sh
			cs.position = box.get_center()
			s.add_child(cs)
			var mi := MeshInstance3D.new()
			mi.mesh = FindsModels.mesh_of(e[0])
			s.add_child(mi)
			s.add_to_group("physprops")
			add_child(s)
			s.global_position = _center(b) + Vector3(_rng.randf_range(-0.2, 0.2), 0.35 + 0.25 * i, _rng.randf_range(-0.2, 0.2))
			s.linear_velocity = vel * _rng.randf_range(0.5, 0.85) + Vector3(_rng.randf_range(-1.6, 1.6), _rng.randf_range(1.0, 2.4), _rng.randf_range(-1.6, 1.6))
			s.angular_velocity = Vector3(_rng.randf_range(-4, 4), 0, _rng.randf_range(-4, 4))
			wrecks.append({"body": s, "t": 0.0})


# ====================================================================================================== Verkehr, Bus und Polizei

func _traffic() -> void:
	var me: Vector3 = game.player_pos()
	var cars: Array = []
	for n in get_tree().get_nodes_in_group("traffic_vehicles"):
		var t := n as Node3D
		var veh: Variant = n.get("veh")
		if t == null or veh == null or absf(veh.speed) < 1.0 or veh.hl < 1.5 or t.global_position.distance_squared_to(me) > TRAFFIC_RANGE * TRAFFIC_RANGE:
			continue
		cars.append(veh)
	if cars.is_empty():
		return
	var things: Array = []
	for b: RigidBody3D in _light_near(me, TRAFFIC_RANGE + 5.0):
		if b.mass >= 2.0:
			things.append(b)
	var riding: Node = game.get("riding")
	if riding != null:
		for w: TwoWheeler in riding.get("wheelers"):
			if is_instance_valid(w) and not w.mounted and w.fallen > 0.0:
				things.append(w)
	for n: Node3D in things:
		var at := Vector2(n.global_position.x, n.global_position.z)
		for v: Variant in cars:
			var off: Vector2 = at - v.pos
			var l: float = off.dot(v.dir)
			var q: float = off.cross(v.dir)
			if absf(l) > v.hl + 0.4 + v.speed * 0.1 or absf(q) > v.hw + 0.25:
				continue
			var b := n as RigidBody3D
			if n is TwoWheeler:
				if absf(v.speed) < B.WRECK_SPEED:
					break                            # er rollt noch aus oder steht davor
				var had: int = ob.loose.size()
				ob._loosen_own(n)                    # lag fest auf der Straße: wird Körper und gleich getroffen
				if ob.loose.size() <= had:
					break
				b = ob.loose[-1]["bike"]
				l = maxf(absf(l), v.hl) * signf(v.speed)
			var vel := Vector3(v.dir.x, 0, v.dir.y) * float(v.speed)
			if absf(l) < v.hl - 0.4:
				_under(b)
			elif l * v.speed > 0.0 and Engine.get_physics_frames() - int(b.get_meta("hit_at", -999)) > 42:
				_strike(b, vel, absf(v.speed), absf(q) / v.hw, Vector3(v.dir.y, 0, -v.dir.x) * signf(q), null)
			break


# ====================================================================================================== Aufräumen

func _clean() -> void:
	var me: Vector3 = game.player_pos()
	for i in range(wrecks.size() - 1, -1, -1):
		var raw: Variant = wrecks[i]["body"]
		if not is_instance_valid(raw):
			wrecks.remove_at(i)
			continue
		var b: Node3D = raw
		var d := b.global_position.distance_to(me)
		if b.global_position.y < -6.0 or (float(wrecks[i]["t"]) > 90.0 and d > B.WRECK_KEEP) or d > 160.0:
			b.queue_free()
			wrecks.remove_at(i)
	var k := 0
	while wrecks.size() > B.WRECK_MAX * 3 and k < wrecks.size():
		if float(wrecks[k]["t"]) > 8.0:
			(wrecks[k]["body"] as Node).queue_free()
			wrecks.remove_at(k)
		else:
			k += 1
