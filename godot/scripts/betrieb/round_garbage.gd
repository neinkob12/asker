extends ServiceRound
## Müllabfuhr (Auftrag 69): Der Wagen hält neben den Tonnen, zwei Leute springen vom Trittbrett, kippen sie an, rollen sie ans Heck, hängen sie ein. Die
## Schüttung hebt, rüttelt zweimal und setzt ab; die leere Tonne kommt zurück an ihren Platz. Säcke daneben fliegen hinten hinein.

const Kit := preload("res://scripts/betrieb/betrieb_kit.gd")
const HANDLES := [Vector3(0.2, 1.0, -0.41), Vector3(-0.2, 1.0, -0.41)]
const AXLE := Vector3(0, 0.08, -0.33)

var lift: Node3D
var lift_state := "idle"                 # idle, wait, up, done
var lift_t := 0.0
var hooked := {}                         # Tonne (Dictionary) -> {actor, local: Transform3D}
var picks: Array = []                    # Arbeit dieses Halts: {"c", "m", "kind", "xf", "node", "taken"}
var work_of := {}                        # RescueActor -> Eintrag aus `picks`
var mounted := {}                        # RescueActor -> steht auf dem Trittbrett
var _pivot := Vector3(0, 1.45, 3.75)
var _beacon: Node3D
var _press: AudioStreamPlayer3D


func begin() -> void:
	_pivot = Kit.point("muellwagen", "MW_Schuettung/drehpunkt", Vector3(0, 1.26, 3.5))
	lift = attach("lift", Kit.make("MW_Schuettung"), Transform3D(Basis.IDENTITY, _pivot))
	_beacon = attach("beacon", Kit.beacon("muellwagen"))
	for i in 2:
		var sx := -1.0 if i == 0 else 1.0
		var n := "lr"[i]
		spots["rear_" + n] = func() -> Dictionary: return _at(Vector3(sx * 0.42, 0, 4.02 + 1.05), 180.0)
		spots["back_" + n] = func() -> Dictionary: return _at(Vector3(sx * 0.42, 0, 4.02 + 1.02), 180.0)
		spots["ctrl_" + n] = func() -> Dictionary: return _at(Vector3(sx * 1.45, 0, 4.05), 180.0)
		spots["mount_" + n] = func() -> Dictionary: return _at(Vector3(sx * 0.99, 0, hl + 0.62), 180.0)
		grips["button_" + n] = func(_a: RescueActor) -> Dictionary: return {"at": car_xf * (Kit.point("muellwagen", "bedienkasten/%d" % i, Vector3(sx * 1.13, 1.5, 3.53)) + Vector3(0, 0, 0.04)), "style": "flat"}
	gauges["lift_free"] = func() -> float: return 1.0 if lift_state in ["idle", "wait"] else 0.0
	gauges["lift_done"] = func() -> float: return 1.0 if lift_state == "done" else 0.0
	calls = {"grab": _grab, "hook": _hook, "unhook": _unhook, "drop": _drop, "hopper": _throw, "sack": _sack_up, "aboard": _aboard, "press": func(a: RescueActor) -> void: sys.play("knopf", a.ped.global_position + Vector3.UP, -10.0, 18.0)}


func _at(p: Vector3, turn: float) -> Dictionary:
	var way := car_xf.basis * (Basis(Vector3.UP, deg_to_rad(turn)) * Vector3(0, 0, 1))
	var at := car_xf * p
	return {"at": Vector3(at.x, 0, at.z), "yaw": atan2(way.x, way.z)}


# ------------------------------------------------------------------------------------------------------ Wohin?

func _bins(from: Vector2, r: float) -> Array:
	var ch: FindsChunks = service._chunks()
	var out: Array = []
	if ch == null:
		return out
	for c: Vector2i in ch.cells:
		if Vector2(ch.cells[c]["origin"].x, ch.cells[c]["origin"].z).distance_to(from) > r + 40.0:
			continue
		for m: Dictionary in ch.cells[c]["standing"]:
			if m["gone"] or not String(m["key"]).begins_with("bin_"):
				continue
			var at: Vector3 = m["xf"].origin
			var d := Vector2(at.x, at.z).distance_to(from)
			if d < r and service.is_due(ch, at):
				out.append([d, c, m])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


func find_target(from: Vector2) -> Dictionary:
	var net := traffic.sim.net
	var moving_now := v.id != 0 and not v.route.is_empty()
	var tries := 0
	for b: Array in _bins(from, BetriebBalance.BIN_LOOK):
		tries += 1
		if tries > 5:
			break
		var at: Vector3 = b[2]["xf"].origin
		for l: Array in lanes_at(net, Vector2(at.x, at.z), 11.0).slice(0, 3):
			if moving_now and l[1] != v.lane and net.dist_to(l[1])[v.lane] > 500.0:
				continue
			var side := TrafficNet.right_of(net.dir_at(l[1], l[2])).dot(Vector2(at.x, at.z) - net.pos_at(l[1], l[2]))
			if side < 0.0 and traffic.sim.pursuit.opposite(l[1]) >= 0:
				continue                                  # über die Gegenspur holt sie niemand: Der Wagen kommt auch in der anderen Richtung
			var s := stop_near(traffic, v, l[1], float(l[2]) + hl + 1.8, [0.0, 2.0, -2.0, 4.5, 7.0, -5.0], false)
			if not s.is_empty():
				s["at"] = at
				return s
	return {}


# ------------------------------------------------------------------------------------------------------ Bei der Arbeit

func arrive() -> void:
	service.stats["stops"] += 1
	picks.clear()
	target = {}
	sys.play("luftbremse", car_xf.origin + Vector3.UP, -6.0, 45.0)
	if not near():
		return
	var rear := car_xf * Vector3(0, 0, hl + 1.0)
	var reach := 6.5 if not traffic.sim.pursuit.can_be_passed(v, v.lane) else BetriebBalance.BIN_REACH
	for b: Array in _bins(Vector2(rear.x, rear.z), reach):
		if picks.size() >= BetriebBalance.BINS_PER_STOP:
			break
		if absf((b[2]["xf"] as Transform3D).origin.y - rear.y) < 0.5:
			picks.append({"kind": "bin", "c": b[1], "m": b[2], "xf": b[2]["xf"], "taken": false})
	var ch: FindsChunks = service._chunks()
	for c: Vector2i in ch.cells:
		for m: Dictionary in ch.cells[c]["movable"]:
			if picks.size() < 9 and String(m["key"]).begins_with("sack_") and not m["gone"] and flat(m["xf"].origin, rear) < reach and absf(m["xf"].origin.y - rear.y) < 0.4 and service.is_due(ch, m["xf"].origin):
				picks.append({"kind": "sack", "c": c, "m": m, "xf": m["xf"], "taken": false})
	if crew.is_empty():
		for i in 2:
			var s := _at(Vector3((-1.0 if i == 0 else 1.0) * 1.0, 0, hl + 0.7), 180.0)
			var p: Vector3 = s["at"]
			p.y = ground(Vector3(p.x, car_xf.origin.y, p.z))
			hire("muell", p, s["yaw"])
	for a in crew:
		_dismount(a)
	if _press == null and _on != null:
		_press = sys.loop("hydraulik", lift, -60.0, 38.0)


func work(delta: float) -> bool:
	if not near() or service._chunks() == null:
		_count_far()
		return true
	_tick_lift(delta)
	var left := picks.any(func(p: Dictionary) -> bool: return not p["taken"]) and not rush
	var busy := false
	for a in crew:
		if not a.ok():
			abort("weg (%s)" % (Pedestrian.State.keys()[a.ped.state] if is_instance_valid(a.ped) else "fort"))
			return true
		if not a.idle() or mounted.has(a) and mounted[a].get("off", false):
			busy = true
		elif left:
			var p := _nearest(a)
			if not p.is_empty():
				_assign(a, p)
				busy = true
				left = picks.any(func(q: Dictionary) -> bool: return not q["taken"])
		elif not mounted.has(a):
			_climb_up(a)
			busy = true
	return not busy and lift_state == "idle"


## Weit weg zählt nur das Ergebnis.
func _count_far() -> void:
	for b: Array in _bins(v.pos, BetriebBalance.BIN_REACH):
		service._chunks().hide_item(b[1], b[2])
		service.bin_emptied(b[1], b[2]["id"], b[2]["xf"])


func _nearest(a: RescueActor) -> Dictionary:
	var best := {}
	var bd := INF
	for p: Dictionary in picks:
		var d := flat(p["xf"].origin, a.ped.global_position)
		if not p["taken"] and d < bd and not p["m"]["gone"]:
			bd = d
			best = p
	if best.is_empty():
		picks.clear()
	return best


func _assign(a: RescueActor, p: Dictionary) -> void:
	p["taken"] = true
	work_of[a] = p
	var n: String = "lr"[crew.find(a)]
	var xf: Transform3D = p["xf"]
	if p["kind"] == "sack":
		props["sack_" + n] = null
		spots["sack_" + n] = func() -> Dictionary:
			var to := xf.origin - a.ped.global_position
			return {"at": xf.origin - Vector3(to.x, 0, to.z).normalized() * 0.5, "yaw": atan2(to.x, to.z)}
		a.begin([{"do": "go", "at": "sack_" + n}, {"do": "call", "what": "sack"}, {"do": "take", "prop": "sack_" + n, "slot": "R", "stance": "kneel"},
				{"do": "go", "at": "back_" + n}, {"do": "act", "time": 0.25}, {"do": "call", "what": "hopper"}, {"do": "act", "time": 0.35}])
		return
	# hinter die Tonne, wo der Griff ist, oder davor, wenn dort ein Auto steht
	var back := xf * Vector3(0, 0, -0.78)
	var front := xf * Vector3(0, 0, 0.85)
	var side := back if stand_free(Vector3(back.x, xf.origin.y, back.z)) else front
	spots["bin_" + n] = func() -> Dictionary: return {"at": side, "yaw": atan2(xf.origin.x - side.x, xf.origin.z - side.z)}
	spots["home_" + n] = func() -> Dictionary: return {"at": side, "yaw": atan2(xf.origin.x - side.x, xf.origin.z - side.z)}
	a.begin([{"do": "go", "at": "bin_" + n}, {"do": "call", "what": "grab"}, {"do": "act", "time": 0.5}, {"do": "hold", "thing": "lift_free", "to": 1.0},
			{"do": "go", "at": "rear_" + n}, {"do": "call", "what": "hook"}, {"do": "go", "at": "ctrl_" + n},
			{"do": "act", "time": 0.4, "hands": {"near": "button_" + n}}, {"do": "call", "what": "press"},
			{"do": "hold", "thing": "lift_done", "to": 1.0, "hands": {"near": "button_" + n}},
			{"do": "go", "at": "back_" + n}, {"do": "call", "what": "unhook"}, {"do": "act", "time": 0.45}, {"do": "go", "at": "home_" + n}, {"do": "call", "what": "drop"}, {"do": "act", "time": 0.4}])


# --- Tonne -----------------------------------------------------------------------------------------------------------------

func _grab(a: RescueActor) -> void:
	var p: Dictionary = work_of[a]
	if p["m"]["gone"]:                                   # inzwischen umgefahren oder weggerollt
		a.begin([])
		return
	service._chunks().hide_item(p["c"], p["m"])
	var node := MeshInstance3D.new()
	node.mesh = FindsModels.mesh_of(p["m"]["key"])
	service.add_child(node)
	node.global_transform = p["xf"]
	p["node"] = node
	a.ped.set_meta("work_props", [node])
	_haul(a, node)
	sys.play("tonne_griff", node.global_position, -6.0, 30.0)


func _haul(a: RescueActor, node: Node3D) -> void:
	haul(a, {"node": node, "ahead": BetriebBalance.HAUL_AHEAD, "lean": BetriebBalance.HAUL_LEAN, "axle": AXLE, "hands": HANDLES, "sound": sys.loop("tonne_rollt", node, -50.0, 32.0), "db": -7.0})


func _hook(a: RescueActor) -> void:
	drop_haul(a)
	var p: Dictionary = work_of[a]
	var sx := -1.0 if crew.find(a) == 0 else 1.0
	hooked[p] = {"actor": a, "from": lift.global_transform.affine_inverse() * (p["node"] as Node3D).global_transform, "k": 0.0,
			"to": Transform3D(Basis(Vector3.UP, PI), Kit.point("muellwagen", "MW_Schuettung/tonne_im_teil", Vector3(0, -1.26, 0.52)) + Vector3(sx * 0.42, 0.06, 0)), "swapped": false}
	sys.play("tonne_haken", lift.global_position, -3.0, 40.0)
	if lift_state == "idle":
		lift_state = "wait"
		lift_t = 0.0


func _tick_lift(delta: float) -> void:
	lift_t += delta
	var angle := 0.0
	match lift_state:
		"wait":
			var more := crew.any(func(a: RescueActor) -> bool: return hauls.has(a) and flat(a.ped.global_position, car_xf * Vector3(0, 0, hl)) < 5.0)
			var pressed := hooked.values().all(func(h: Dictionary) -> bool: return h["actor"].step().get("thing", "") == "lift_done")
			if pressed and (hooked.size() > 1 or not more or lift_t > BetriebBalance.LIFT_WAIT + 4.0):
				lift_state = "up"
				lift_t = 0.0
				sys.play("schuettung", lift.global_position, -1.0, 55.0)
		"up":
			var t := lift_t / BetriebBalance.LIFT_TIME
			angle = lift_angle(t)
			if t > 0.45:
				for p: Dictionary in hooked:
					if not hooked[p]["swapped"]:
						hooked[p]["swapped"] = true
						(p["node"] as MeshInstance3D).mesh = FindsModels.mesh_of("bin_shut" + String(p["m"]["key"]).right(1))
						sys.play("muell_faellt", lift.global_position + Vector3.UP, -2.0, 45.0)
						service.stats["emptying"] = int(service.stats.get("emptying", 0)) + 1
			if t >= 1.0:
				lift_state = "done"
		"done":
			if hooked.is_empty():
				lift_state = "idle"
	if _press != null and is_instance_valid(_press):
		_press.volume_db = move_toward(_press.volume_db, -8.0 if lift_state == "up" else -34.0, delta * 60.0)
	lift.transform = Transform3D(Basis(Vector3.RIGHT, -angle), _pivot)
	for p: Dictionary in hooked:
		var h: Dictionary = hooked[p]
		h["k"] = minf(float(h["k"]) + delta / 0.5, 1.0)
		(p["node"] as Node3D).global_transform = lift.global_transform * (h["from"] as Transform3D).interpolate_with(h["to"], PoseLib.smooth01(float(h["k"])))


## Winkel der Schüttung über den Ablauf 0..1: hoch, zweimal rütteln, herunter
static func lift_angle(t: float) -> float:
	var up := smoothstep(0.0, 0.36, t) * (1.0 - smoothstep(0.62, 1.0, t))
	var shake := sin((t - 0.4) * 62.0) * 0.09 * smoothstep(0.4, 0.43, t) * (1.0 - smoothstep(0.55, 0.6, t))
	return BetriebBalance.LIFT_ANGLE * up + shake


func _unhook(a: RescueActor) -> void:
	var p: Dictionary = work_of[a]
	hooked.erase(p)
	_haul(a, p["node"])


func _drop(a: RescueActor) -> void:
	drop_haul(a)
	var p: Dictionary = work_of[a]
	var node: MeshInstance3D = p["node"]
	var tw := node.create_tween()
	tw.tween_property(node, "global_transform", p["xf"], 0.3).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void:
		service.bin_emptied(p["c"], p["m"]["id"], p["xf"])
		node.queue_free())
	a.ped.set_meta("work_props", [])
	work_of.erase(a)
	sys.play("tonne_steht", p["xf"].origin, -5.0, 30.0)


# --- Säcke -----------------------------------------------------------------------------------------------------------------

func _sack_up(a: RescueActor) -> void:
	var p: Dictionary = work_of[a]
	if p["m"]["gone"]:
		a.begin([])
		return
	var key: String = p["m"]["key"]
	service._chunks().hide_item(p["c"], p["m"])
	var node := MeshInstance3D.new()
	node.mesh = FindsModels.mesh_of(key)
	service.add_child(node)
	node.global_transform = p["xf"]
	var n: String = "sack_" + "lr"[crew.find(a)]
	props[n] = node
	prop_grips[n] = Vector3(0, (FindsModels.parts[key]["aabb"] as AABB).end.y - 0.04, 0)
	p["node"] = node
	a.ped.set_meta("work_props", [node])


func _throw(a: RescueActor) -> void:
	a.pose.detach("R")
	a.pose.free_hands()
	var p: Dictionary = work_of[a]
	var node: Node3D = p["node"]
	a.ped.set_meta("work_props", [])
	work_of.erase(a)
	service.stats["sacks"] += 1
	var from := node.global_position
	var to := car_xf * Kit.point("muellwagen", "wanne/wurfziel", Vector3(0, 1.3, 2.95))
	var spin := node.quaternion
	var tw := node.create_tween()
	tw.tween_method(func(t: float) -> void:
		node.global_position = from.lerp(to, t) + Vector3.UP * sin(t * PI) * 0.75
		node.quaternion = spin * Quaternion(Vector3.RIGHT, t * 2.6), 0.0, 1.0, 0.5)
	tw.tween_callback(func() -> void:
		sys.play("finds/bag_1", to, -2.0, 30.0)
		node.queue_free())


# --- Trittbrett --------------------------------------------------------------------------------------------------------------

func _climb_up(a: RescueActor) -> void:
	var n: String = "lr"[crew.find(a)]
	a.begin([{"do": "go", "at": "mount_" + n}, {"do": "call", "what": "aboard"}])


func _aboard(a: RescueActor) -> void:
	mounted[a] = {"from": a.ped.global_position, "k": 0.0}


func _dismount(a: RescueActor) -> void:
	if not mounted.has(a):
		return
	a.pose.free_hands()
	var p: Vector3 = _at(Vector3((-1.0 if crew.find(a) == 0 else 1.0) * 1.05, 0, hl + 0.8), 180.0)["at"]
	mounted[a]["off"] = true
	mounted[a]["from"] = Vector3(p.x, ground(Vector3(p.x, car_xf.origin.y, p.z)), p.z)


## Mitfahren hinten auf dem Trittbrett, eine Hand an der Stange
func _ride(delta: float) -> void:
	for a: RescueActor in mounted.keys():
		if not a.ok():
			continue
		var i := crew.find(a)
		var sx := -1.0 if i == 0 else 1.0
		var m: Dictionary = mounted[a]
		var off: bool = m.get("off", false)
		m["k"] = clampf(float(m["k"]) + delta / (0.4 if not off else -0.4), 0.0, 1.0)
		var to := car_xf * Kit.point("muellwagen", "trittbrett/%d/fuss" % i, Vector3(sx * 0.99, 0.47, 3.62))
		var k := PoseLib.smooth01(float(m["k"]))
		a.ped.velocity = Vector3.ZERO
		a.ped.global_position = (m["from"] as Vector3).lerp(to, k) + Vector3.UP * sin(k * PI) * 0.12
		if off:
			if float(m["k"]) <= 0.0:
				mounted.erase(a)
			continue
		a.ped.face(car_xf.basis.get_euler().y + PI)
		var side := "L" if sx < 0.0 else "R"
		a.pose.hold(side, "bar", car_xf * Kit.point("muellwagen", "trittbrett/%d/griff_aussen" % i, Vector3(sx * 1.265, 1.75, 3.49)), (car_xf.basis * Vector3(-sx * 0.7, 0, -0.7)), Vector3.UP, 0.95)
		a.pose.hold("R" if side == "L" else "L", "bar2", car_xf * (Kit.point("muellwagen", "trittbrett/%d/griff_heck" % i, Vector3(sx * 1.12, 2.0, 3.55)) + Vector3(-sx * 0.25, -0.35, 0)), (car_xf.basis * Vector3(0, 0, -1)), Vector3.UP, 0.8)


func tick(delta: float) -> bool:
	var alive := super.tick(delta)
	if alive:
		_ride(delta)
		Kit.spin(_beacon, time, phase != "leave")
	return alive


func over() -> void:
	for a in crew:
		drop_haul(a)
	for p: Dictionary in picks:                            # was gerade unterwegs war, steht wieder an seinem Platz
		var node: Variant = p.get("node")
		if node != null and is_instance_valid(node) and p["kind"] == "bin" and not (service.emptied.get(p["c"], {}) as Dictionary).has(p["m"]["id"]):
			(node as Node).queue_free()
			service._chunks().move_item(p["c"], p["m"]["id"], p["xf"])
	hooked.clear()
	picks.clear()
	for a in crew:
		var ped := a.ped
		var riding: bool = mounted.has(a)
		dismiss(a)
		if is_instance_valid(ped):
			service.leave(ped, riding and gone())
	crew.clear()
	mounted.clear()
