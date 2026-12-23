class_name ClimbPeople
extends Node
## Verfolger und Fliehende klettern (docs/klettern.md): Beamte zu Fuß, Schläger und Leute auf der Flucht nehmen den geraden Weg über Geländer, Bänke,
## Autos und Bahnsteige, wenn er deutlich kürzer ist als der Weg außen herum, oder wenn der Spieler oben steht. Die Figur behält ihren
## Zustand; `Pedestrian.climber` lässt uns nur ihre Beine führen (`drive`), alles andere (Blick, Wunden, Animation) läuft weiter.

const B := preload("res://scripts/climb/climb_balance.gd")

var game: Node
var enabled := true
var stats := {"climbs": 0, "vault": 0, "mantle": 0, "refused": 0, "aborted": 0}
var last_why := ""                       # warum der Letzte nicht klettern wollte (Prüfung)
var _by := {}                            # Instanz-ID -> {phase, …}
var _next := {}                          # Instanz-ID -> Zeit der nächsten Suche
var _clock := 0.0
var _turn := 0


func setup(g: Node) -> void:
	game = g
	name = "ClimbPeople"
	add_to_group("climb_people")


func _physics_process(delta: float) -> void:
	_clock += delta
	for id: int in _by.keys():
		var o := instance_from_id(id) as Pedestrian
		if o == null or o.is_queued_for_deletion() or o.process_mode == Node.PROCESS_MODE_DISABLED or not o.is_physics_processing() or o.climber != self:
			_forget(id)
	if not enabled or not B.PEOPLE or _by.size() >= B.PEOPLE_MAX:
		return
	var all := get_tree().get_nodes_in_group("pedestrians")
	if all.is_empty():
		return
	# reihum, höchstens eine Suche je Schritt
	for k in mini(all.size(), 16):
		_turn = (_turn + 1) % all.size()
		var o := all[_turn] as Pedestrian
		if o == null or o.climber != null or o.detail > 0 or not o.is_physics_processing() or o.process_mode == Node.PROCESS_MODE_DISABLED:
			continue
		if o.state not in [Pedestrian.State.ORDER, Pedestrian.State.FIGHT, Pedestrian.State.FLEE] or not o.is_on_floor() or o.wounded or o.limp > 0.0 or o.crawling:
			continue
		if float(_next.get(o.get_instance_id(), 0.0)) > _clock:
			continue
		var goal := _goal(o)
		if goal == Vector3.INF:
			continue
		_next[o.get_instance_id()] = _clock + B.PEOPLE_EVERY
		_consider(o, goal)
		break
	if _next.size() > 200:
		_next.clear()


func _exit_tree() -> void:
	for id: int in _by.keys():
		_forget(id)


## Wohin will er in Eile? INF = gar nicht.
func _goal(o: Pedestrian) -> Vector3:
	var pl := game.player as Node3D
	match o.state:
		Pedestrian.State.FIGHT:
			return pl.global_position
		Pedestrian.State.ORDER:
			if o.order_speed < B.PEOPLE_HURRY or o.has_meta("line") or o.has_meta("block") or o.has_meta("shield"):
				return Vector3.INF
			if o.role == "officer" and pl.get("ride") == null and Vector2(o.order_target.x - pl.global_position.x, o.order_target.z - pl.global_position.z).length() < 6.0:
				return pl.global_position
			return o.order_target
		Pedestrian.State.FLEE:
			if o.look.get("old", false):
				return Vector3.INF
			return o.agent.target_position
	return Vector3.INF


func _skip(o: Pedestrian) -> Array[RID]:
	return [o.get_rid(), (game.player as CollisionObject3D).get_rid()]


func _consider(o: Pedestrian, goal: Vector3) -> void:
	var p := o.global_position
	var to := Vector3(goal.x - p.x, 0, goal.z - p.z)
	var dist := to.length()
	if dist < 1.0 or WorldDepth.apart(p, goal):
		return
	var dir := to / dist
	var space := o.get_world_3d().direct_space_state
	# das Erste, was in gerader Linie im Weg steht
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 0.9, 0.05)
	q.shape = box
	q.collision_mask = B.MASK
	q.exclude = _skip(o)
	q.transform = Transform3D(Basis.looking_at(dir), p + Vector3(0, 0.95, 0))
	q.motion = dir * minf(B.PEOPLE_AHEAD, dist + 0.6)
	var cast := space.cast_motion(q)
	if cast[1] >= 1.0:
		return
	var near := maxf(q.motion.length() * cast[0] - 0.62, 0.0)
	_refine(space, p + dir * (near + 1.0))
	var at := p + dir * near
	var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.6, 0), at + Vector3(0, -0.8, 0), 1))
	if h.is_empty():
		return
	at.y = (h["position"] as Vector3).y
	var plan := _probe(o, at, dir, 0.0)
	last_why = ClimbProbe.last_fail if plan.is_empty() else "lohnt nicht"
	if plan.is_empty() or not _worth(o, plan, goal, at):
		stats["refused"] += 1
		_next[o.get_instance_id()] = _clock + B.PEOPLE_EVERY * 3.0
		return
	for id: int in _by:                                       # nicht zwei an derselben Stelle
		if (_by[id]["at"] as Vector3).distance_to(at) < 1.1:
			return
	_by[o.get_instance_id()] = {"phase": "run", "at": at, "dir": dir, "goal": goal, "t": 0.0, "u": 0.0}
	o.climber = self


func _refine(space: PhysicsDirectSpaceState3D, at: Vector3) -> void:
	var q := PhysicsPointQueryParameters3D.new()
	q.position = at + Vector3(0, 0.5, 0)
	q.collision_mask = 1 | 4
	for hit in space.intersect_point(q, 4):
		CarProfile.refine(hit["collider"])


func _probe(o: Pedestrian, at: Vector3, dir: Vector3, speed: float) -> Dictionary:
	return ClimbProbe.find(o.get_world_3d().direct_space_state, at, dir, {"skip": _skip(o), "speed": speed, "max": B.PEOPLE_MAX_HEIGHT, "map": o.get_world_3d().navigation_map})


func _length(map: RID, a: Vector3, b: Vector3) -> float:
	var path := NavigationServer3D.map_get_path(map, a, b, true, Pedestrian.NAV_ALL)
	if path.size() < 2:
		return INF
	var l := 0.0
	for i in range(1, path.size()):
		l += path[i].distance_to(path[i - 1])
	# endet der Weg woanders, zählt der Rest doppelt
	return l + 2.0 * Vector2(path[path.size() - 1].x - b.x, path[path.size() - 1].z - b.z).length()


## Lohnt es sich? Steht der Spieler oben, immer; sonst muss der Weg außen herum deutlich länger sein.
func _worth(o: Pedestrian, plan: Dictionary, goal: Vector3, at: Vector3) -> bool:
	var land: Vector3 = plan["land"]
	var up := not bool(plan["over"]) and String(plan["kind"]) != "vault"
	if up and absf(goal.y - land.y) < 0.45 and goal.y > at.y + 0.4 and Vector2(goal.x - land.x, goal.z - land.z).length() < 4.0:
		return true
	if goal.y > at.y + 0.4 and goal.y > land.y + 0.4:
		return false
	var map := o.get_world_3d().navigation_map
	if not NavPoints.ready_for(map):
		return true
	if up:
		# oben ist kein Weg: nur, wenn man auf der anderen Seite bald wieder hinunterkommt
		var on := NavPoints.closest_any(map, land)
		if on.distance_to(land) > 0.6:
			if float(plan["depth"]) > 2.3:
				return false
			land += (plan["way"] as Vector3) * (float(plan["depth"]) + 0.6)
			land.y = at.y
	var around := _length(map, o.global_position, goal)
	var over := o.global_position.distance_to(land) + _length(map, land, goal) + B.PEOPLE_COST
	return over < around


## Für andere Systeme (Beamte an Bus und Bahn): jetzt gleich in Richtung `to` hinaufklettern. false = hier geht es nicht.
func request(o: Pedestrian, to: Vector3) -> bool:
	if not enabled or not B.PEOPLE or o.climber != null or not o.is_physics_processing() or not o.is_on_floor():
		return false
	var dir := Vector3(to.x - o.global_position.x, 0, to.z - o.global_position.z)
	if dir.length() < 0.1:
		return false
	var plan := _probe(o, o.global_position, dir, 0.0)
	if plan.is_empty():
		return false
	_by[o.get_instance_id()] = {"phase": "run", "at": o.global_position, "dir": dir.normalized(), "goal": to, "t": 0.0, "u": 0.0}
	o.climber = self
	return true


func climbing(o: Pedestrian) -> bool:
	return o.climber == self and _by.has(o.get_instance_id())


# ------------------------------------------------------------------------------------------------------------ Führen

## Aus `Pedestrian._physics_process`: true = der Schritt ist erledigt, false = die Figur führt sich wieder selbst.
func drive(o: Pedestrian, delta: float) -> bool:
	var id := o.get_instance_id()
	if not _by.has(id) or o.state in [Pedestrian.State.RAGDOLL, Pedestrian.State.STAGGER, Pedestrian.State.KO, Pedestrian.State.DEAD, Pedestrian.State.GETUP, Pedestrian.State.THREAT, Pedestrian.State.SIT]:
		if _by.has(id) and _by[id]["phase"] == "climb":
			stats["aborted"] += 1
		_forget(id)
		return false
	var c: Dictionary = _by[id]
	c["t"] = float(c["t"]) + delta
	match c["phase"]:
		"run":
			return _run(o, c, delta)
		"climb":
			return _climb(o, c, delta)
		"over":
			return _over(o, c, delta)
		"top":
			return _top(o, c, delta)
	_forget(id)
	return false


func _pace(o: Pedestrian) -> float:
	match o.state:
		Pedestrian.State.FLEE:
			return Pedestrian.FLEE_SPEED
		Pedestrian.State.FIGHT:
			return 3.9
	return maxf(o.order_speed, B.PEOPLE_HURRY)


func _walk(o: Pedestrian, dir: Vector3, speed: float, delta: float) -> void:
	o.velocity.x = move_toward(o.velocity.x, dir.x * speed, 9.0 * delta)
	o.velocity.z = move_toward(o.velocity.z, dir.z * speed, 9.0 * delta)
	o._apply_gravity(delta)
	o.move_and_slide()
	o.speed_now = Vector2(o.velocity.x, o.velocity.z).length()
	if dir != Vector3.ZERO:
		o._turn_to(atan2(dir.x, dir.z), delta)
	o._set_move_anim(o.speed_now)


func _run(o: Pedestrian, c: Dictionary, delta: float) -> bool:
	var dir: Vector3 = c["dir"]
	var to := (c["at"] as Vector3) - o.global_position
	to.y = 0.0
	var left := to.dot(dir)
	if left > B.PEOPLE_JUMP * o.speed_now and float(c["t"]) < 2.0:
		_walk(o, to.normalized() if to.length() > 0.4 else dir, _pace(o), delta)
		return true
	var plan := _probe(o, o.global_position, dir, o.speed_now)
	if plan.is_empty() or float(c["t"]) >= 2.0:
		_next[o.get_instance_id()] = _clock + 3.0
		_forget(o.get_instance_id())
		return false
	var path := ClimbPath.new(plan, o.global_position, o.velocity)
	if path.kind == "vault":
		path.time *= B.PEOPLE_VAULT_SLOW                  # von außen sieht man das Fallen: nicht schneller, als man wirklich fällt
		path.exit_velocity *= 0.85
	path.lead = 0 if (plan["hands"] as Array)[0] != null else 1
	c["path"] = path
	c["plan"] = plan
	c["body"] = (plan["body"] as Object).get_instance_id()
	c["xf"] = (plan["body"] as Node3D).global_transform
	c["phase"] = "climb"
	c["u"] = 0.0
	c["health"] = o.health
	var pose := ClimbPose.new()
	pose.name = "ClimbPose"
	o.skeleton.add_child(pose)
	pose.start(path, (o.get_instance_id() >> 5) & 1)
	for i in 2:
		pose.feet_from[i] = o.skeleton.global_transform * o.skeleton.get_bone_global_pose(o.skeleton.find_bone("DEF-foot." + "LR"[i])).origin
		pose.feet_from[i].y = o.global_position.y
	c["pose"] = pose
	if o.foot_lock != null:
		o.foot_lock.active = false
	o.agent.avoidance_enabled = false
	stats["climbs"] += 1
	stats[path.kind] = int(stats.get(path.kind, 0)) + 1
	Sfx.play_at("cloth", o.global_position + Vector3(0, 1, 0), -8.0)
	return true


func _climb(o: Pedestrian, c: Dictionary, delta: float) -> bool:
	var path: ClimbPath = c["path"]
	var was := float(c["u"])
	var u := minf(was + delta / path.time, 1.0)
	var body := instance_from_id(int(c["body"])) as Node3D
	if body == null or not body.is_inside_tree() or body.global_position.distance_to((c["xf"] as Transform3D).origin) > B.MOVED or o.health < float(c["health"]) - 0.5:
		return _fall(o, c)
	c["u"] = u
	(c["pose"] as ClimbPose).u = u
	var next := path.feet_at(u)
	o.velocity = (next - o.global_position) / maxf(delta, 0.001)
	o.global_position = next
	var way: Vector3 = path.plan["way"]
	o._turn_to(atan2(way.x, way.z), delta, 12.0)
	o.speed_now = lerpf(1.2, Vector2(path.exit_velocity.x, path.exit_velocity.z).length(), smoothstep(0.7, 1.0, u))
	o._set_move_anim(o.speed_now)
	if was < 0.22 and u >= 0.22:
		Sfx.play_at("hand_metal" if CarProfile.model_of(body) != "" else "hand_stone", o.global_position + Vector3(0, 1, 0), -6.0)
	var on_way := path.kind != "vault" and o.state != Pedestrian.State.SIT
	if u < (B.PEOPLE_GO if on_way else 1.0):
		return true
	_free_pose(o, c)
	Sfx.npc_step(o.global_position, 3.0)
	# er bleibt oben nicht erst stehen, sondern geht aus dem Aufrichten weiter
	o.velocity = way * B.PEOPLE_GO_SPEED if on_way else path.exit_velocity
	o.has_safe = false                                   # die Ausweichrechnung kennt noch das Tempo von vor dem Klettern
	o.no_avoid_left = 0.4
	c["t"] = 0.0
	if path.kind == "vault" or bool(path.plan["over"]):
		_forget(o.get_instance_id())
		_next[o.get_instance_id()] = _clock + 0.8
		return true
	var map := o.get_world_3d().navigation_map
	if NavPoints.ready_for(map) and NavPoints.closest_any(map, o.global_position).distance_to(o.global_position) < 0.6:
		_forget(o.get_instance_id())                     # Bahnsteig: Hier geht der normale Weg weiter
		_next[o.get_instance_id()] = _clock + 0.8
		return true
	c["phase"] = "top" if absf((game.player as Node3D).global_position.y - o.global_position.y) < 0.6 and o.state != Pedestrian.State.FLEE else "over"
	return true


## Oben ohne Weg (Autodach): geradeaus weiter und auf der anderen Seite hinunter.
func _over(o: Pedestrian, c: Dictionary, delta: float) -> bool:
	var plan: Dictionary = c["plan"]
	_walk(o, plan["way"], minf(_pace(o), 3.4), delta)
	var down := o.is_on_floor() and o.global_position.y < float((plan["edge"] as Vector3).y) - 0.35
	if down or float(c["t"]) > 2.0:
		_next[o.get_instance_id()] = _clock + 1.0
		_forget(o.get_instance_id())
		return false
	return true


## Der Spieler steht auch oben: ran an ihn, bis er wieder hinunterspringt.
func _top(o: Pedestrian, c: Dictionary, delta: float) -> bool:
	var pl := game.player as Node3D
	var to := pl.global_position - o.global_position
	var up := absf(to.y) < 0.7
	to.y = 0.0
	var calm := o.state not in [Pedestrian.State.FIGHT, Pedestrian.State.ORDER, Pedestrian.State.AIM] and o.role != "officer"
	if calm or not up or to.length() > 5.0 or GameState.down or o.state == Pedestrian.State.FLEE:
		c["phase"] = "over"
		c["t"] = 0.0
		if to.length() > 0.3:
			(c["plan"] as Dictionary)["way"] = to.normalized()
		return true
	if o.state == Pedestrian.State.FIGHT and to.length() < Balance.PED_PUNCH_REACH * 0.8:
		o._do_fight(delta)                                # in Reichweite schlägt er selbst zu
		return true
	var gap := Balance.PED_PUNCH_REACH * 0.7 if o.state == Pedestrian.State.FIGHT else 1.0
	_walk(o, to.normalized() if to.length() > gap else Vector3.ZERO, 2.0, delta)
	if to.length() <= gap:
		o._turn_to(atan2(to.x, to.z), delta)
	return true


## Mittendrin getroffen oder das Hindernis ist weg: zurück vor die Kante, der Rest ist ein normaler Fall.
func _fall(o: Pedestrian, c: Dictionary) -> bool:
	stats["aborted"] += 1
	var path: ClimbPath = c["path"]
	if not ClimbProbe.fits(o.get_world_3d().direct_space_state, o.global_position, _skip(o), 0.28, 1.7):
		var front: Vector3 = path.plan["front"]
		var n: Vector3 = path.plan["n"]
		var back := Vector3(front.x, o.global_position.y, front.z) + n * 0.36
		o.global_position = back if ClimbProbe.fits(o.get_world_3d().direct_space_state, back, _skip(o), 0.28, 1.7) else path.from
	o.velocity = (path.plan["n"] as Vector3) * 0.8
	_next[o.get_instance_id()] = _clock + 4.0
	_forget(o.get_instance_id())
	return false


func _free_pose(o: Pedestrian, c: Dictionary) -> void:
	var pose: Variant = c.get("pose")
	if pose != null and is_instance_valid(pose):
		(pose as Node).queue_free()
	c.erase("pose")
	if o != null and o.foot_lock != null:
		o.foot_lock._forget()
		o.foot_lock.active = true
	if o != null and o.agent != null:
		o.agent.avoidance_enabled = o.detail < 2


func _forget(id: int) -> void:
	if not _by.has(id):
		return
	var c: Dictionary = _by[id]
	_by.erase(id)
	var o := instance_from_id(id) as Pedestrian
	if c.has("pose"):
		_free_pose(o, c)
	if o != null and o.climber == self:
		o.climber = null
