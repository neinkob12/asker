class_name RunOver
extends Node3D
## Leichtes vor und unter Fahrzeugen (Auftrag 65, docs/hindernisse.md): E-Roller, Räder, Mopeds, Stühle, Tonnen, Kartons halten kein Auto auf.
## Getroffen wird nur, wen das gezeichnete Blech wirklich berührt (`ContactShape`, Auftrag 66, docs/kontakt.md). Räder und Roller gehen je nach
## Tempo, Stelle und Richtung anders kaputt (`BikeDamage`, `BikeWrecker`), Möbel werden platt, Tonnen verlieren ihre Säcke.
## Alles Leichte liegt auf Ebene 32, die ein Auto nicht sieht: Es kann nicht springen, sich verdrehen oder hängen. Was der Fahrer spürt
## (Tempo, Delle, Ruck je Achse, Ton), rechnet dieses Skript aus Masse und Tempo. Verkehr, Bus und Polizei tun dasselbe ohne Folgen für sie.
## Werte: `ObstaclesBalance` (`HIT_*`, `WRECK_*`, `FLAT`, `SPILL`).

const B := preload("res://scripts/obstacles/obstacles_balance.gd")
const NEAR := 6.5                        # m um die Wagenmitte
const TRAFFIC_RANGE := 55.0
const TOUCH_MIN := 0.12                   # m/s: so schnell muss das Blech näher kommen, sonst stand es nur daran
const TRAFFIC_TICK := 0.1

var game: Node
var ob: Node                             # das System `ObstaclesSystem`
var wrecks: Array = []                   # {body: FallenBike, t} und lose Räder
var stats := {"hits": 0, "wrecked": 0, "flattened": 0, "spilled": 0, "bumps": 0}
var _near: Array = []
var _scan := 0.0
var _traffic_t := 0.0
var _clean_t := 0.0
var _axles := {}                         # "Ding:Achse" -> Seite, auf der die Achse zuletzt war
var wrecker: BikeWrecker
var _rng := RandomNumberGenerator.new()


func setup(g: Node, system: Node) -> void:
	game = g
	ob = system
	_rng.seed = 6502
	wrecker = BikeWrecker.new()
	wrecker.setup(self)
	wrecker.warm()                       # im Hilfsfaden, damit der erste Aufprall nicht ruckelt


func _exit_tree() -> void:
	if wrecker != null:
		wrecker.done()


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
	elif _rider() != null:
		_scan -= delta
		var bike := _rider()
		if _scan <= 0.0:
			_scan = 0.08
			_near = _light_near(bike.global_position, 3.5 + bike.speed * 0.12)
		if not _near.is_empty():
			_player_bike(bike, delta)
	elif not _axles.is_empty():
		_axles.clear()
	_traffic_t -= delta
	if _traffic_t <= 0.0:
		_traffic_t = TRAFFIC_TICK
		_traffic(TRAFFIC_TICK + delta)
	_clean_t -= delta
	if _clean_t <= 0.0:
		_clean_t = 1.0
		_clean()
	for w: Dictionary in wrecks:
		w["t"] += delta
	wrecker.tick(delta)


func _light_near(at: Vector3, r: float) -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("physprops"):
		var b := n as RigidBody3D
		if b != null and b.global_position.distance_squared_to(at) < r * r and not b.has_meta("carried") and b.get("kind") != "pole" and not b.freeze:
			out.append(b)
	return out


static func _center(b: RigidBody3D) -> Vector3:
	return b.global_transform * (Vector3(0, 0.4, 0) if b is FallenBike else (b.get("com") as Vector3) if b.get("com") != null else Vector3.ZERO)


# ====================================================================================================== Das Auto des Spielers

func _player_car(car: RigidBody3D, delta: float) -> void:
	var model: String = car.get("model_name")
	var size := CarOutline.size_of(model)
	var from := car.global_transform
	var to := ContactShape.ahead(car, delta)
	var inv := from.affine_inverse()
	var frame := Engine.get_physics_frames()
	for b: Variant in _near:
		if not is_instance_valid(b):
			continue
		var body: RigidBody3D = b
		var l := inv * _center(body)
		if absf(l.y) > 2.5 or absf(l.x) > size.x * 0.5 + 2.0 or absf(l.z) > size.z * 0.5 + 3.0:
			continue
		if absf(l.x) < size.x * 0.5 - 0.05 and absf(l.z) < size.z * 0.5 - 0.3 and l.y < 0.6:
			_under(body, car.linear_velocity, delta)
			continue
		if frame - int(body.get_meta("hit_at", -999)) <= 42:
			continue
		var hit := ContactShape.touch(model, from, to, ContactShape.of(body), body.global_transform, ContactShape.ahead(body, delta))
		if hit.is_empty():
			continue
		# Tempo des Blechs an dieser Stelle: In der Kurve schlägt das Heck aus
		var vel := car.linear_velocity + car.angular_velocity.cross((hit["point"] as Vector3) - from.origin)
		vel.y = 0.0
		var rel := vel - Vector3(body.linear_velocity.x, 0, body.linear_velocity.z)
		var closing := rel.dot(hit["normal"])
		if closing > TOUCH_MIN or float(hit["depth"]) > 0.03 and rel.length() > TOUCH_MIN and rel.dot(from.basis * Vector3(l.x, 0, l.z)) > 0.0:
			_strike(body, vel, rel.length(), hit, car)


func _rider() -> TwoWheeler:
	var riding: Variant = game.get("riding")
	var w: Variant = riding.get("mounted") if riding != null else null
	return w if w is TwoWheeler and is_instance_valid(w) else null


## Der Spieler auf dem Zweirad: Leichtes stößt er weg und verliert Tempo, an Schwererem stürzt er wie an einer Wand (`RIDER_FALLS`).
func _player_bike(w: TwoWheeler, delta: float) -> void:
	var vel := w.travel_dir() * (w.speed - w.back)
	if vel.length() < 0.3:
		return
	var from := w.global_transform
	var to := Transform3D(from.basis, from.origin + vel * delta)
	for raw: Variant in _near:
		if not is_instance_valid(raw) or (raw as RigidBody3D).mass < 2.0:
			continue
		var b: RigidBody3D = raw
		if Engine.get_physics_frames() - int(b.get_meta("hit_at", -999)) <= 42 or b.collision_layer & 1:
			continue                                             # Ebene 1 (Tisch am Platz) hält ihn schon selbst auf
		var hit := ContactShape.touch_bike(float(w.spec.get("half_length", 0.9)), from, to, ContactShape.of(b), b.global_transform, ContactShape.ahead(b, delta))
		if hit.is_empty() or vel.dot(hit["normal"]) < TOUCH_MIN:
			continue
		_strike(b, vel, vel.length(), hit, null)
		var full := vel.normalized().dot(hit["normal"])
		if b.mass >= B.RIDER_FALLS and vel.length() * full > TwoWheeler.CRASH_SPEED:
			w.crashed.emit(vel.length(), b)
			return
		w.speed *= clampf(1.0 - b.mass / (float(w.spec.get("mass", 90.0)) + 75.0) * full, 0.3, 1.0)


## Ein Fahrzeug trifft das Ding. `hit`: {point, normal} aus `ContactShape.touch`. `car` nur beim Auto des Spielers.
func _strike(b: RigidBody3D, vel: Vector3, speed: float, hit: Dictionary, car: RigidBody3D) -> void:
	b.set_meta("hit_at", Engine.get_physics_frames())
	b.sleeping = false
	stats["hits"] += 1
	var at: Vector3 = hit["point"]
	var normal: Vector3 = hit["normal"]
	var dir := vel.normalized() if vel.length() > 0.05 else normal
	var side := (normal - dir * normal.dot(dir))
	var edge := side.length()                                    # 0 = voll vor dem Bug, 1 = nur gestreift
	side = side.normalized() if edge > 0.05 else Vector3.ZERO
	if b is FallenBike:
		var f := b as FallenBike
		f.wake()
		f.collision_mask = 1 | PhysProps.LAYER                   # ohne Fahrzeuge: Es rutscht unter dem Wagen durch
		if not f.wrecked:
			_damage(f, vel, speed, at, dir)
		var share := lerpf(0.5, 0.85, smoothstep(0.3, 0.8, edge))
		var up := lerpf(0.2, minf(0.25 + speed * 0.05, 1.4), smoothstep(0.3, 0.8, edge))
		f.linear_velocity = vel * (share if speed > 3.0 else lerpf(1.15, 0.6, edge)) + side * edge * (0.4 + speed * 0.14) + Vector3(0, up, 0)
		# es klappt schnell flach, sonst ragt es beim Überfahren durch Blech und Türen
		var ax := f.global_transform.basis.z
		if speed > 1.5 and f.global_transform.basis.y.y > 0.3:
			var push := dir if edge < 0.7 else normal
			var turn := signf(Vector3.UP.cross(push).dot(ax)) if absf(push.dot(ax)) < 0.95 else -signf(f.global_transform.basis.x.y + 0.001)
			f.angular_velocity = ax * turn * clampf(4.0 + speed * 0.55, 5.0, 14.0)
			f.side = -turn
		elif f.global_transform.basis.y.y > 0.45:
			f.side = -signf(Vector3.UP.cross(normal).dot(ax) + 0.001)
			f.angular_velocity = ax * -f.side * 1.2
		# vorn oder hinten getroffen dreht es sich weg, mittig kaum
		var arm := at - _center(b)
		f.angular_velocity += Vector3.UP * clampf(arm.cross(vel).y * 0.9, -7.0, 7.0) + Vector3.UP * _rng.randf_range(-1.0, 1.0) * minf(speed * 0.1, 1.0)
	else:
		_spill(b, vel, speed)
	var moved: bool = b.has_method("struck") and bool(b.call("struck", vel, speed, at))      # Schirm, Ständer: wissen selbst, wie sie fallen
	var heavy := b.mass
	if car == null:
		if speed > 2.0:
			ob.fx.play("crunch" if heavy > 6.0 else "dent", at, clampf(speed * 0.5 - 6.0, -8.0, 0.0))
		return
	if not moved and not b is FallenBike and b.collision_mask & 4 == 0:
		b.linear_velocity = vel * 0.7 + side * edge * 1.5
	if heavy < 2.0:
		return                                                  # Dosen, Flaschen, Papier
	var full := lerpf(1.0, 0.35, edge)                           # ein Streifer kostet wenig
	var keep := maxf(1.0 - heavy / 1400.0 * B.HIT_KEEP * 2.0 * full, B.HIT_KEEP_MIN)
	car.linear_velocity = Vector3(car.linear_velocity.x * keep, car.linear_velocity.y, car.linear_velocity.z * keep)
	var hurt := minf(heavy * speed * B.HIT_DAMAGE, B.HIT_DAMAGE_MAX) * full
	if speed > 4.0 and hurt > 0.4 and not b.has_meta("hurt"):
		b.set_meta("hurt", true)                                 # eine Delle je Ding, und die Lenkung bleibt gerade
		var pull: float = car.get("pull")
		var pt := car.to_local(at)
		pt.y = clampf(pt.y, 0.35, 1.0)
		car.call("apply_damage", hurt, pt)
		car.set("pull", pull)
	car.call("jolt", 0.15 * full, -minf(speed * heavy * 0.0006, 0.35) * full)
	ob.fx.play("crunch", at, clampf(speed * 0.45 - 6.0 + heavy * 0.03, -9.0, 3.0))
	if speed > 6.0 and (b is FallenBike or heavy > 12.0):
		ob.fx.sparks(Vector3(at.x, car.global_position.y + 0.12, at.z), (dir + Vector3.UP * 0.5).normalized(), clampf(speed * 0.1, 0.8, 2.0))


## Es ist unter dem Wagen: Der schiebt es nicht länger vor sich her, sondern rollt darüber.
func _under(b: RigidBody3D, vel: Vector3, delta: float) -> void:
	# Lenker und Pedale haken am Unterboden: Es schleift ein Stück mit, mal länger, mal kürzer
	if b is FallenBike:
		if not b.has_meta("drag"):
			b.set_meta("drag", _rng.randf_range(0.2, 0.7))
		var left: float = b.get_meta("drag")
		if left > 0.0 and vel.length() > 1.0:
			b.set_meta("drag", left - delta)
			b.sleeping = false
			var want := Vector3(vel.x, 0, vel.z) * 0.45
			var now := Vector3(b.linear_velocity.x, 0, b.linear_velocity.z)
			if now.dot(vel) < want.dot(vel):
				now = now.move_toward(want, 25.0 * delta)
				b.linear_velocity = Vector3(now.x, b.linear_velocity.y, now.z)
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
			wrecker.refit(f)
			stats["flattened"] += 1
	elif B.FLAT.has(b.get("kind")):
		b.set_meta("flat", true)
		stats["flattened"] += 1
		if b.has_method("crush"):
			b.call("crush")
		var share: float = B.FLAT[b.get("kind")]
		# quer zu der Seite platt, die gerade nach oben zeigt; mehrere Teile (Schirm) gemeinsam
		var ax := (b.global_transform.basis.inverse() * Vector3.UP).abs().max_axis_index()
		var low := (b.global_transform.basis.inverse() * Vector3.DOWN)[ax] > 0.0
		var sc := Vector3.ONE * 1.04
		sc[ax] = share
		var parts := b.get_children().filter(func(ch: Node) -> bool: return ch is MeshInstance3D and (ch as MeshInstance3D).mesh != null)
		var keep := -INF if low else INF
		for mi: MeshInstance3D in parts:
			var box := mi.transform * mi.mesh.get_aabb()
			keep = maxf(keep, box.end[ax]) if low else minf(keep, box.position[ax])
		var move := Vector3.ZERO
		move[ax] = keep * (1.0 - share)
		for mi: MeshInstance3D in parts:
			mi.transform = Transform3D(Basis.from_scale(sc), move) * mi.transform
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
		if n.has_method("ridge"):
			var ends: Array = n.call("ridge")
			if not ends.is_empty():
				list.append({"a": ends[0], "b": ends[1], "h": 0.06, "id": n.get_instance_id(), "sound": "crunch"})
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

## Schaden nach Tempo, Stelle und Richtung. Ab `BikeDamage.WRECK` ist es ein Wrack: Es bleibt liegen, hält niemanden auf und verschwindet
## später; darunter kann man es aufheben und weiterfahren.
func _damage(f: FallenBike, vel: Vector3, speed: float, at: Vector3, dir: Vector3) -> void:
	var d := BikeDamage.plan(f.kind, f.global_transform, speed, at, dir, _rng)
	if d["wreck"]:
		_retire(f)
	if int(d["stage"]) > 0:
		wrecker.apply(f, d, vel)
		for b: RigidBody3D in wrecker.bodies:
			b.set_meta("hit_at", Engine.get_physics_frames())
			wrecks.append({"body": b, "t": 0.0})
		wrecker.bodies.clear()
	Events.send("bike_damaged", {"bike": f, "kind": f.kind, "damage": d["name"], "stage": d["stage"], "speed": speed, "pos": at})


func _retire(f: FallenBike) -> void:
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
	wrecks.append({"body": f, "t": 0.0})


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

func _traffic(ahead: float) -> void:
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
			if absf(l) > v.hl + 2.0 + absf(v.speed) * ahead or absf(q) > v.hw + 1.4:
				continue
			var b := n as RigidBody3D
			var vel := Vector3(v.dir.x, 0, v.dir.y) * float(v.speed)
			if n is RigidBody3D and absf(l) < v.hl - 0.4 and absf(q) < v.hw - 0.05 and n.global_position.y < 0.6:
				_under(b, vel, TRAFFIC_TICK)
				break
			if b != null and Engine.get_physics_frames() - int(b.get_meta("hit_at", -999)) <= 42:
				break
			if n is TwoWheeler and absf(v.speed) < B.WRECK_SPEED:
				break                            # er rollt noch aus oder steht davor
			var from := _drawn(v)
			var shape_at := n.global_transform
			if n is TwoWheeler:
				shape_at = shape_at * (n as TwoWheeler).model.transform
			var hit := ContactShape.touch(v.model, from, Transform3D(from.basis, from.origin + vel * ahead), ContactShape.of(n), shape_at, shape_at)
			if hit.is_empty() or vel.dot(hit["normal"]) < TOUCH_MIN and (float(hit["depth"]) < 0.02 or l * float(v.speed) < 0.0):
				continue                         # er steht nur daran oder ist schon vorbei
			if n is TwoWheeler:
				var had: int = ob.loose.size()
				ob._loosen_own(n)                    # lag fest auf der Straße: wird Körper und gleich getroffen
				if ob.loose.size() <= had:
					break
				b = ob.loose[-1]["bike"]
			_strike(b, vel, absf(v.speed), hit, null)
			break


## Lage des Fahrzeugs, wie es gezeichnet ist.
static func _drawn(v: Variant) -> Transform3D:
	if v.node != null and is_instance_valid(v.node):
		return (v.node as Node3D).global_transform
	return Transform3D(Basis(Vector3.UP, atan2(-v.dir.x, -v.dir.y)), Vector3(v.pos.x, 0.0, v.pos.y))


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
