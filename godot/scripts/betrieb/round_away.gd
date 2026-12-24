extends ServiceRound
## Jemand fährt weg (Auftrag 69): Eine Anwohnerin kommt aus dem Haus, legt vielleicht noch etwas in den Kofferraum, steigt ein, lässt an (manche Motoren
## brauchen drei Anläufe), wartet mit Blinker auf eine Lücke und fährt mit echter Lenkspur aus der Reihe. Der Platz bleibt frei, bis jemand heimkommt.

const Kit := preload("res://scripts/betrieb/betrieb_kit.gd")
const Rows := preload("res://scripts/betrieb/parked_rows.gd")
const ParkTrack := preload("res://scripts/life/traffic/park_track.gd")
const TB := preload("res://scripts/life/traffic/traffic_balance.gd")
const SEAT := 0x5bd1e995                 # so leitet der Verkehr den Fahrer aus dem Samen des Wagens ab
const TRUNK := 0.35
const STALL := 0.2                       # so viele springen schlecht an
const STUFF := ["Paket_a", "Paket_b", "Paket_c"]
const BAD := ["Komm schon … bitte.", "Nicht heute. Nicht heute!", "Ich hab doch erst die Batterie getauscht!"]
const STOLEN := ["Ey! Das ist MEIN Auto!", "Stehen bleiben! Hilfe, mein Auto!", "Der ist nicht mal abbezahlt!"]

var state := ""
var body: StaticBody3D
var path := {}
var who_seed := 0
var box: MeshInstance3D
var closed := false
var wait_t := 0.0
var _tries := 0
var _rng := RandomNumberGenerator.new()


static func seat_of(b: Node3D) -> Array:
	var d: Array = TB.DIMS[(b.get_meta("parked_car") as Dictionary)["model"]]
	return [Vector2(b.global_position.x, b.global_position.z), Vector2(-b.global_basis.z.x, -b.global_basis.z.z).normalized(), float(d[0]), float(d[1])]


## Lenkspur für dieses geparkte Auto; {} = es kommt nicht heraus. `near`: die geparkten Autos ringsum.
static func path_of(net: TrafficNet, b: Node3D, near_: Array) -> Dictionary:
	var me := seat_of(b)
	var others: Array = []
	for o: Node3D in near_:
		if o != b and o.global_position.distance_squared_to(b.global_position) < 120.0:
			others.append(seat_of(o))
	for l: Array in lanes_at(net, me[0], 4.4):
		if net.ring[l[1]] >= 0:
			continue
		var t := ParkTrack.make(net, l[1], l[2], me[0], me[1], me[2], me[3], me[2] * TB.REAR_AXLE, others)
		if not t.is_empty() and not Hail._in_zone(net, l[1], t["s"][-1], me[2]):
			return t
	return {}


## Parkende Autos um `from`, die in Frage kommen: [[Wertung, Körper], …], dazu alle in der Nähe.
func parked_near(from: Vector2, lo: float, hi: float, best: float) -> Array:
	var list: Array = []
	var all: Array = []
	for b: Variant in sys.game.world.parked:
		if not is_instance_valid(b):
			continue
		var p: Vector3 = (b as Node3D).global_position
		var d := Vector2(p.x, p.z).distance_to(from)
		if d < hi + 12.0:
			all.append(b)
			if d > lo and d < hi and Rows.usable(b) and not service.done.has(b):
				list.append([absf(d - best) + _rng.randf() * 12.0, b])
	list.sort_custom(func(a: Array, c: Array) -> bool: return a[0] < c[0])
	return [list, all]


func find_target(from: Vector2) -> Dictionary:
	_rng.randomize()
	var near_ := parked_near(from, 9.0, 60.0, 22.0)
	for e: Array in (near_[0] as Array).slice(0, 5):
		var t := path_of(traffic.sim.net, e[1], near_[1])
		if not t.is_empty():
			return {"body": e[1], "path": t, "lane": t["lane"], "s": t["s"][0], "at": (e[1] as Node3D).global_position}
	return {}


func spawn(t: Dictionary, _seen: bool) -> TrafficVeh:
	var b: StaticBody3D = t["body"]
	if not Rows.usable(b):
		return null
	var info: Dictionary = b.get_meta("parked_car")
	who_seed = sys.staff.peek_seed("privat")
	traffic.sim.guest = {"model": info["model"], "paint": info["paint"], "seed": who_seed ^ SEAT}
	var veh := traffic.sim.add_parked(t["path"], "service_away")
	if veh == null:
		return null
	veh.vacant = true
	Rows.hold_out(sys.game.world, b)
	service.towed.append({"body": b, "t": GameState.abs_hour(), "free": true})
	service.done[b] = true
	return veh


func begin() -> void:
	body = target["body"]
	path = target["path"]
	target = {}
	set_phase("work")
	state = "come"
	_spots()
	var from := house_near(car_xf.origin, true)
	var a := hire_same("privat", from)
	var steps: Array = [{"do": "act", "time": 0.4}]
	if _rng.randf() < TRUNK:
		box = Kit.make(STUFF[_rng.randi() % STUFF.size()])
		service.add_child(box)
		a.ped.set_meta("work_props", [box])
		var size: Vector3 = (box.mesh.get_aabb() as AABB).size
		haul(a, {"node": box, "ahead": 0.24 + size.z * 0.5, "lean": 0.0, "axle": Vector3.ZERO, "up": 1.0, "hands": [Vector3(size.x * 0.5, size.y * 0.4, 0), Vector3(-size.x * 0.5, size.y * 0.4, 0)]})
		steps += [{"do": "go", "at": "trunk"}, {"do": "call", "what": "trunk"}, {"do": "act", "time": 0.9}, {"do": "call", "what": "load"}, {"do": "act", "time": 1.1}, {"do": "call", "what": "trunk_shut"}, {"do": "act", "time": 0.4}]
	steps += [{"do": "go", "at": "door"}, {"do": "call", "what": "open"}, {"do": "act", "time": 0.7}, {"do": "call", "what": "in"}, {"do": "act", "time": 9.0}]
	a.begin(steps)


func _spots() -> void:
	spots["door"] = func() -> Dictionary: return _side(Vector3(-hw - 0.55, 0, -hl * 0.12), Vector3(1, 0, 0))
	spots["trunk"] = func() -> Dictionary: return _side(Vector3(0, 0, hl + 0.55), Vector3(0, 0, -1))
	calls = {"open": func(_a: RescueActor) -> void: swing("door_l", 1.3), "in": _in, "trunk": func(_a: RescueActor) -> void: swing("trunk", 30.0), "load": _load,
			"trunk_shut": func(_a: RescueActor) -> void: swing("trunk", 0.05); sys.play("feel/car_door_shut", car_xf * Vector3(0, 0.8, hl), -3.0, 40.0)}


func _side(p: Vector3, look: Vector3) -> Dictionary:
	var way := car_xf.basis * look
	var at := car_xf * p
	return {"at": Vector3(at.x, car_xf.origin.y, at.z), "yaw": atan2(way.x, way.z)}


## Haustür in der Nähe; `hidden`: lieber eine, auf die der Spieler gerade nicht schaut. Ohne Haustür irgendwo auf dem Gehweg.
func house_near(at: Vector3, hidden := false) -> Vector3:
	var best := Vector3.INF
	var score := INF
	for d: Array in service.doors:
		var p: Vector2 = d[0]
		var far := p.distance_to(Vector2(at.x, at.z))
		if far > 34.0:
			continue
		var q := Vector3(p.x, 0.0, p.y) + (d[1] as Vector3) * 0.7
		if hidden and q.distance_to(sys.player_pos()) < 25.0 and sys.in_view(q):
			far += 40.0
		if far < score:
			score = far
			best = q
	if best == Vector3.INF:
		best = at + car_xf.basis * Vector3(9.0, 0, 7.0)
	return NavPoints.closest(traffic.get_world_3d().navigation_map, best)


func hire_same(kind_: String, at: Vector3) -> RescueActor:
	sys.staff.want_seed = who_seed
	var way := car_xf.origin - at
	var a := hire(kind_, Vector3(at.x, ground(at), at.z), atan2(way.x, way.z))
	sys.staff.want_seed = 0
	return a


func swing(kind_: String, hold: float) -> void:
	if v.node != null and is_instance_valid(v.node):
		Events.send("car_door", {"node": v.node, "kinds": [kind_], "hold": hold})


func _load(a: RescueActor) -> void:
	drop_haul(a)
	a.ped.set_meta("work_props", [])
	var tw := box.create_tween()
	tw.tween_property(box, "global_transform", car_xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.62, hl - 0.75)), 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(box.queue_free).set_delay(1.6)
	sys.play("paket", car_xf * Vector3(0, 0.7, hl - 0.6), -6.0, 22.0)


func _in(a: RescueActor) -> void:
	state = "start"
	phase_t = 0.0
	wait_t = 1.4
	v.vacant = false
	CarPeople.of(v).rolled = true
	sys.play("feel/car_door_shut", car_xf * Vector3(-hw, 0.9, -0.2), -3.0, 45.0)
	var ped := a.ped
	dismiss(a)
	crew.erase(a)
	sys.staff.give(ped)
	_tries = _rng.randi_range(2, 3) if _rng.randf() < STALL else 1


func work(delta: float) -> bool:
	if state == "come":
		return crew.is_empty() or not crew[0].ok()
	wait_t -= delta
	match state:
		"start":
			if wait_t <= 0.0:
				_tries -= 1
				sys.play("anlasser", car_xf * Vector3(0, 0.6, -hl * 0.7), -4.0, 40.0, _rng.randf_range(0.9, 1.12))
				wait_t = 1.9
				if _tries <= 0:
					state = "wait"
				elif _tries == 1:
					_stutter()
		"wait":
			v.turn_signal = -int(signf(path["side"]))
			if wait_t <= 0.0 and (lane_free() or phase_t > 40.0):
				v.track = path
				v.track_u = 0.0
				state = "go"
		"go":
			return v.track.is_empty()
	return false


func _stutter() -> void:
	sys.play("fehlzuendung", car_xf * Vector3(hw * 0.5, 0.3, hl), -1.0, 70.0)
	sys.say("", BAD[_rng.randi() % BAD.size()], null, car_xf * Vector3(-0.4, 1.2, 0))
	Events.send("car_backfire", {"at": car_xf * Vector3(hw * 0.5, 0.3, hl)})


## Kommt gerade niemand? Wer schon wartet oder ihn vorlässt, zählt nicht.
func lane_free() -> bool:
	var s0: float = path["s"][0]
	for o: TrafficVeh in traffic.sim.vehicles:
		if o == v or o.pos.distance_squared_to(v.pos) > 1600.0:
			continue
		if o.lane == int(path["lane"]) and o.s < s0 + 8.0 and s0 - o.s < 9.0 + o.speed * 3.2 and o.speed > 0.4:
			return false
	return true


func _next() -> void:
	v.service = ""
	set_phase("leave")


func gone() -> bool:
	return closed or super.gone()


func over() -> void:
	for a in crew:
		var ped := a.ped
		dismiss(a)
		if is_instance_valid(ped):
			if not closed and ped.global_position.distance_to(sys.player_pos()) < 30.0:
				sys.say("", STOLEN[_rng.randi() % STOLEN.size()], ped)
			service.leave(ped)
	crew.clear()
	if is_instance_valid(box) and not box.is_queued_for_deletion():
		box.queue_free()
