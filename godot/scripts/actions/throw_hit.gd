class_name ThrowHit
extends Node
## Wirkung eines geworfenen Dings (Auftrag 56): eine Stelle für kleine Wurfdinge (`Throwable`) und große Gegenstände
## (`PhysProps.PropBody`). Als Knoten unter einen fliegenden Körper gehängt, hört er auf dessen Berührungen, verteilt den Treffer
## nach Masse × Tempo und räumt sich weg, sobald das Ding liegt. Ereignisse: `throwable_hit`, `throwable_shattered`, `crime`.

const PED_LAYERS := 8 | 16               # Passanten und Ragdoll-Knochen: nur im Flug

var body: RigidBody3D
var kind := ""
var from := Vector3.ZERO
var age := 0.0
var _speed := 0.0
var _vel := Vector3.ZERO
var _done: Array = []
var _mask := 0
var _scared := false
var _spilled := false
var _last_at := Vector3.ZERO


static func arm(rb: RigidBody3D, item_kind: String, thrower: Vector3) -> ThrowHit:
	var h := ThrowHit.new()
	h.name = "Wurftreffer"
	h.body = rb
	h.kind = item_kind
	h.from = thrower
	h._mask = rb.collision_mask
	rb.collision_mask |= PED_LAYERS
	rb.contact_monitor = true
	rb.max_contacts_reported = maxi(rb.max_contacts_reported, 4)
	rb.continuous_cd = true
	h._speed = rb.linear_velocity.length()
	h._last_at = rb.global_position
	h._vel = rb.linear_velocity
	rb.add_child(h)
	rb.body_entered.connect(h._on_body)
	return h


func _physics_process(delta: float) -> void:
	age += delta
	if body == null or not is_instance_valid(body):
		return
	_vel = body.linear_velocity
	_speed = _vel.length()
	if body.global_position != _last_at:
		in_cabin(body, _last_at, body.global_position, _done, kind, CarryBalance.hit_damage(body.mass * _speed), from)
		_last_at = body.global_position
	if age > CarryBalance.FLIGHT_TIME or (age > 0.4 and _speed < 0.6):
		finish()


func finish() -> void:
	if body != null and is_instance_valid(body):
		body.collision_mask = _mask
		if body.body_entered.is_connected(_on_body):
			body.body_entered.disconnect(_on_body)
	queue_free()


func _on_body(other: Node) -> void:
	if body == null or not is_instance_valid(body) or not body.is_inside_tree() or is_queued_for_deletion():
		return
	var speed := maxf(_speed, body.linear_velocity.length())
	var power := body.mass * speed
	var ped := ActionRules.ped_of(other)
	if ped != null and ped.dead and not _done.has(ped):
		_done.append(ped)                              # ein Toter gibt nach, mehr nicht (Auftrag 65)
		ped.touch_point = body.global_position
		ped.take_hit(_vel.normalized(), clampf(power * 2.0, 4.0, 40.0), from)
	elif ped != null and not _done.has(ped):
		_done.append(ped)
		hit_ped(ped, kind, power, CarryBalance.hit_damage(power), _vel, body.global_position, from, speed)
	elif other.is_in_group("vehicles") and not _done.has(other) and power > 3.0:
		_done.append(other)
		hit_vehicle(other as Node3D, kind, clampf(power * CarryBalance.HIT_CAR, 0.4, CarryBalance.HIT_CAR_MAX), power >= CarryBalance.HIT_GLASS, body.global_position, speed)
	elif other is StaticBody3D and speed > 6.0 and power > 2.0:            # Auftrag 67 (`details`): ein Wurf ins Fenster
		Events.send("glass_hit", {"pos": body.global_position, "dir": _vel, "source": "throw", "player": true, "claimed": false})
	if speed > 3.0 and not _spilled and ped == null and not (other is RigidBody3D):       # Auftrag 69: Kiste streut Obst, Kasten verliert Flaschen
		_spilled = true
		Events.send("prop_crashed", {"kind": kind, "pos": body.global_position, "vel": _vel, "speed": speed, "body": body})
	if not _scared and power >= CarryBalance.SCARE_FROM:
		_scared = true
		scare(body.get_tree(), body.global_position, ped, from)
	if bool((CarryBalance.KINDS.get(kind, {}) as Dictionary).get("glass", false)) and speed >= ActionsBalance.THROW_SHATTER_SPEED:
		_break_glass()


## Der Flug des letzten Schritts gegen Leute, die in Fahrzeugen sitzen (sie haben keinen Körper in der Physik), und gegen die Wände des Wagens,
## in dem geworfen wurde (Auftrag 67). `true`: Das Ding ist im Wagen angekommen und liegt am Boden.
static func in_cabin(rb: RigidBody3D, a: Vector3, b: Vector3, done: Array, item: String, damage: float, thrower: Vector3) -> bool:
	var tree := rb.get_tree()
	var hit := BodyHit.cast(tree, a, b, [], 0.05)
	var who := hit["collider"] as Node if not hit.is_empty() else null
	if who != null and who.is_in_group(BodyHit.SEATED) and not done.has(who) and damage > 0.0:
		done.append(who)
		var dir := rb.linear_velocity.normalized()
		var alive: bool = not who.dead()
		var res: Dictionary = who.take_punch(dir, damage, thrower)
		rb.linear_velocity = -dir * 0.8 + Vector3(0, 0.6, 0)
		Sfx.play_at("hit", hit["position"], -4.0)
		Events.send("throwable_hit", {"ped": who, "kind": item, "damage": damage, "pos": hit["position"], "speed": a.distance_to(b) * Engine.physics_ticks_per_second, "power": 0.0, "fell": false})
		if alive:
			Events.send("crime", {"kind": "kill" if bool(res.get("killed", false)) else "assault", "pos": thrower, "severity": 100 if bool(res.get("killed", false)) else 25})
	var cabin := Shot.cabin_at(tree, a)
	if cabin == null:
		return false
	var wall: Dictionary = cabin.inside_hit(a, b)
	if wall.is_empty():
		return false
	var node: Node3D = wall["node"]
	var lp: Vector3 = cabin.to_lane((wall["position"] as Vector3) + (wall["normal"] as Vector3) * 0.12, cabin.draw)
	lp.y = float(cabin.lay["floor"]) + 0.01
	rb.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	rb.freeze = true
	rb.linear_velocity = Vector3.ZERO
	var rid := rb.get_instance_id()
	var nid := node.get_instance_id()
	(func() -> void:                                   # nicht mitten im Physikschritt umhängen
		var thing := instance_from_id(rid) as Node3D
		var part := instance_from_id(nid) as Node3D
		if thing != null and part != null and thing.is_inside_tree() and part.is_inside_tree():
			thing.reparent(part)
			thing.global_position = cabin.to_world(lp, cabin.draw)).call_deferred()
	return true


## Ein Ding trifft eine Figur: `power` in kg·m/s entscheidet zwischen Zucken, Taumeln und Umfallen.
static func hit_ped(ped: Pedestrian, item: String, power: float, damage: float, vel: Vector3, pos: Vector3, thrower: Vector3, speed: float) -> void:
	if ped.is_protected():
		Sfx.play_at("click", pos, -8.0)         # Hein, der Waffenhändler und Missionsfiguren nehmen keinen Schaden
		return
	if bool(ThrowList.item(item).get("soft", false)) and ThrowList.has(item):
		annoy(ped, item, vel, pos, thrower, speed)
		return
	if damage <= 0.0:
		return
	var dir := vel if vel.length() > 0.5 else pos - thrower
	dir.y = 0.0
	dir = (dir.normalized() + Vector3(0, 0.15, 0)).normalized()
	ped.touch_point = pos
	ped.take_hit(dir, damage, thrower)
	ped.touch_point = Vector3.INF
	var fell := false
	if power >= CarryBalance.HIT_FALL and not ped.dead and not (ped.state in [Pedestrian.State.RAGDOLL, Pedestrian.State.KO, Pedestrian.State.GETUP]):
		fell = true
		ped.start_ragdoll(dir * clampf(power * CarryBalance.HIT_FALL_SPEED, 2.0, 6.0) + Vector3(0, 1.2, 0))
	Events.send("throwable_hit", {"ped": ped, "kind": item, "damage": damage, "pos": pos, "speed": speed, "power": power, "fell": fell})
	Events.send("crime", {"kind": "assault", "pos": thrower, "severity": 25 if power < CarryBalance.HIT_FALL else 40})
	Sfx.play_at("hit", pos, -4.0)


## Weiches (Ei, Tomate, Ball, Papier) tut nicht weh, ist aber eine Frechheit (Auftrag 69): Der Kopf geht mit, dann entscheidet der Charakter der
## Figur. Mit Dreck beworfen wird fast jeder wütend, ein Papierknäuel lässt die meisten nur schauen. Ein Beamter versteht keinen Spaß.
static func annoy(ped: Pedestrian, item: String, vel: Vector3, pos: Vector3, thrower: Vector3, speed: float) -> void:
	var spec := ThrowList.item(item)
	var filthy := float(spec["breaks"]) > 0.0
	var dir := Vector3(vel.x, 0.0, vel.z).normalized()
	if LosesAudio.current != null and not filthy:
		LosesAudio.current.play_at(String(spec["sound"]), pos, -4.0)
	ped._jolt_head(dir * clampf(speed * 0.06, 0.15, 0.9))
	var mood := "schaut"
	if ped.role == "officer":
		if filthy:
			Events.send("crime", {"kind": "assault", "pos": thrower, "severity": 25})
			mood = "beamter"
	elif ped.on_feet() and not (ped.state in [Pedestrian.State.FIGHT, Pedestrian.State.FLEE, Pedestrian.State.THREAT]):
		var before := int(ped.get_meta("beworfen", 0))              # beim zweiten Mal reicht es jedem
		ped.set_meta("beworfen", before + 1)
		if before > 0 or _roll(ped, "beworfen") < (0.75 if filthy else 0.25):
			var fight: bool = ped.temper == "fight" or (ped.temper != "flee" and _roll(ped, "wut") < 0.35 + 0.25 * before)
			mood = "wütend" if fight else "läuft"
			ped.play_action(&"Hit_Chest")
			ped.confront(thrower, fight)
		else:
			ped.flee_from = thrower
			ped.phone_mode = false
			ped._stop_all()
			ped._begin_gawk()
	Events.send("throwable_hit", {"ped": ped, "kind": item, "damage": 0.0, "pos": pos, "speed": speed, "power": 0.0, "fell": false, "mood": mood})


## Fest je Person. Nicht `Pedestrian._fight_roll`: Dort liegen Leute mit benachbarten Nummern fast gleich.
static func _roll(ped: Pedestrian, key: String) -> float:
	return float(absi(hash([key, int(ped.look.get("seed", 1)), 691])) % 1000) / 1000.0


## Ein Ding trifft ein Auto: Beule, bei genug Wucht springt die Scheibe.
static func hit_vehicle(v: Node3D, item: String, damage: float, cracks: bool, pos: Vector3, speed: float) -> void:
	var local := v.to_local(pos)
	if damage > 0.0 and v.has_method("apply_damage"):
		v.call("apply_damage", damage, local)
	if cracks and local.y > 0.8 and v is Vehicle:
		CarFx.glass_thrown(v as Vehicle, pos)
	Events.send("throwable_hit", {"vehicle": v, "kind": item, "pos": pos, "speed": speed, "window": local.y > 0.8, "damage": damage})


## Ein schweres Ding kracht auf: Wer daneben steht, rennt weg.
static func scare(tree: SceneTree, pos: Vector3, victim: Pedestrian, thrower: Vector3) -> int:
	var n := 0
	for q in tree.get_nodes_in_group("pedestrians"):
		var p := q as Pedestrian
		if p == null or p == victim or p.dead or p.global_position.distance_to(pos) > CarryBalance.SCARE_RADIUS:
			continue
		p.panic(thrower)
		n += 1
	return n


## Glasflaschen der Welt zersplittern wie die Wurfflasche.
func _break_glass() -> void:
	var b := body
	body = null
	Events.send("throwable_shattered", {"pos": b.global_position, "kind": kind})
	Sfx.play_at("hit", b.global_position, -8.0)
	Throwable.burst(b.get_parent(), b.global_position)
	b.queue_free()
