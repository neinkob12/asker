extends "res://scripts/betrieb/round_away.gd"
## Jemand kommt heim (Auftrag 69): fährt an der Lücke vorbei, blinkt, setzt rückwärts ein, steigt aus, nimmt vielleicht etwas aus dem Kofferraum, schließt ab
## (zweimal Blinken) und geht ins Haus. Danach steht wieder das gewöhnliche geparkte Auto da.

const GIVE_UP := 9.0                     # s: steht jemand so lange dicht hinter ihm, sucht er weiter
const TIGHT := ["Passt. Passt … passt!", "Zwei Meter Platz und keiner winkt mich ein.", "Eingeparkt in einem Zug. Hat wieder keiner gesehen."]

var parked := false
var indoors := false                     # er ist an seiner Haustür angekommen
var _lock_t := 0.0


func find_target(from: Vector2) -> Dictionary:
	_rng.randomize()
	for e: Dictionary in service.towed:                         # zuerst dorthin, wo heute jemand weggefahren ist
		if e.get("free", false) and is_instance_valid(e["body"]) and GameState.abs_hour() - float(e["t"]) > 0.75:
			var at := Rows.home(e["body"]).origin
			if Vector2(at.x, at.z).distance_to(from) < 80.0:
				var t := _slot(e["body"], parked_near(Vector2(at.x, at.z), 0.0, 14.0, 0.0)[1])
				if not t.is_empty():
					return t
	var near_ := parked_near(from, 14.0, 75.0, 32.0)
	for e: Array in (near_[0] as Array).slice(0, 6):
		if not sys.in_view((e[1] as Node3D).global_position, 70.0):    # niemand sieht, wie das Auto verschwindet
			var t := _slot(e[1], near_[1])
			if not t.is_empty():
				return t
	return {}


func _slot(b: StaticBody3D, near_: Array) -> Dictionary:
	var was := b.global_transform
	b.global_transform = Rows.home(b)
	var t := path_of(traffic.sim.net, b, near_)
	b.global_transform = was
	if t.is_empty():
		return {}
	return {"body": b, "path": ParkTrack.inbound(t), "lane": t["lane"], "s": t["s"][-1], "at": Rows.home(b).origin}


func spawn(t: Dictionary, seen: bool) -> TrafficVeh:
	var b: StaticBody3D = t["body"]
	var info: Dictionary = b.get_meta("parked_car")
	who_seed = sys.staff.peek_seed("privat")
	traffic.sim.guest = {"model": info["model"], "paint": info["paint"], "seed": who_seed ^ SEAT}
	var held := b.has_meta("betrieb")
	if not held and not Rows.usable(b):
		return null
	var veh: TrafficVeh = service._spawn("home", t, seen)
	if veh != null and not held:
		Rows.hold_out(sys.game.world, b)
		service.towed.append({"body": b, "t": GameState.abs_hour(), "free": true})
	return veh


func begin() -> void:
	CarPeople.of(v).rolled = true
	body = target["body"]
	path = target["path"]
	_spots()
	calls["unload"] = _unload
	calls["lock"] = _lock
	calls["inside"] = func(_a: RescueActor) -> void: indoors = true; closed = true


func drive_to(lane: int, at_s: float, dwell: float) -> bool:
	var ok_ := super.drive_to(lane, at_s, dwell)
	v.hail_lat = 0.0                                       # in der Spur halten, von dort setzt er zurück
	return ok_


func arrive() -> void:
	target = {}
	service.done[body] = true
	state = "in"
	var t: Dictionary = path.duplicate(true)
	var ways: PackedFloat32Array = t["len"]
	var miss: Vector2 = v.pos - t["pos"][0]
	var slip: float = v.s - t["s"][0]
	if miss.length() > 1.6:                                  # er steht nicht da, wo er soll: weiterfahren
		state = "no"
		return
	for i in ways.size():                                    # er hält nicht auf den Zentimeter: der Rest verliert sich auf dem ersten Stück
		var k := 1.0 - PoseLib.smooth01(clampf(ways[i] / (ways[-1] * 0.55), 0.0, 1.0))
		t["pos"][i] += miss * k
		t["s"][i] += slip * k
	t["stop"] = true
	v.hail_stop = -1.0
	v.track_v = 1.35
	v.track_u = 0.0
	v.still = 0.0
	v.turn_signal = int(signf(path["side"]))
	v.hazard = false
	v.track = t


func work(delta: float) -> bool:
	match state:
		"no":
			return true
		"in":
			if v.track.is_empty():
				state = "stand"
				wait_t = 1.3
			elif v.still > GIVE_UP and v.track_u < 0.6 or v.still > 25.0:
				v.track = {}
				v.turn_signal = 0
				state = "no"
				return true
		"stand":
			wait_t -= delta
			if wait_t <= 0.0:
				_get_out()
		"walk":
			_blink_lock(delta)
			if crew.is_empty() or not crew[0].ok():
				closed = true
				_put_down()
	return false


func _get_out() -> void:
	state = "walk"
	v.vacant = true
	swing("door_l", 1.2)
	sys.play("feel/car_door_open", car_xf * Vector3(-hw, 0.9, -0.2), -5.0, 40.0)
	var c := _side(Vector3(-hw - 0.55, 0, -hl * 0.12), Vector3(1, 0, 0))
	var door := house_near(car_xf.origin)
	spots["house"] = func() -> Dictionary: return {"at": door, "yaw": atan2(door.x - car_xf.origin.x, door.z - car_xf.origin.z)}
	var a := hire_same("privat", c["at"])
	a.ped.face(float(c["yaw"]) + PI)
	if _rng.randf() < 0.25 and a.ped.global_position.distance_to(sys.player_pos()) < 18.0:
		sys.say("", TIGHT[_rng.randi() % TIGHT.size()], a.ped)
	var steps: Array = [{"do": "act", "time": 1.0}]
	if _rng.randf() < TRUNK:
		steps += [{"do": "go", "at": "trunk"}, {"do": "call", "what": "trunk"}, {"do": "act", "time": 1.0}, {"do": "call", "what": "unload"}, {"do": "act", "time": 0.7}, {"do": "call", "what": "trunk_shut"}, {"do": "act", "time": 0.3}]
	steps += [{"do": "call", "what": "lock"}, {"do": "go", "at": "house"}, {"do": "act", "time": 1.2}, {"do": "call", "what": "inside"}]
	a.begin(steps)


func _unload(a: RescueActor) -> void:
	box = Kit.make(STUFF[_rng.randi() % STUFF.size()])
	service.add_child(box)
	box.global_transform = car_xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.62, hl - 0.5))
	a.ped.set_meta("work_props", [box])
	var size: Vector3 = (box.mesh.get_aabb() as AABB).size
	haul(a, {"node": box, "ahead": 0.24 + size.z * 0.5, "lean": 0.0, "axle": Vector3.ZERO, "up": 1.0, "hands": [Vector3(size.x * 0.5, size.y * 0.4, 0), Vector3(-size.x * 0.5, size.y * 0.4, 0)]})


func _lock(_a: RescueActor) -> void:
	_lock_t = 1.5
	v.hazard = true
	sys.play("knopf", car_xf * Vector3(0, 0.8, 0), -6.0, 25.0, 1.5)


func _blink_lock(delta: float) -> void:
	if _lock_t <= 0.0:
		return
	_lock_t -= delta
	if _lock_t <= 0.0:
		v.hazard = false
		_put_down()


## Aus dem Fahrzeug des Verkehrs wird wieder das geparkte Auto.
func _put_down() -> void:
	if parked or not traffic.sim.vehicles.has(v):
		return
	parked = true
	var at := car_xf
	traffic.sim.remove_vehicle(v, "parked")
	Rows.put_back(body, Transform3D(at.basis, Vector3(at.origin.x, Rows.home(body).origin.y if body.has_meta("betrieb") else 0.0, at.origin.z)))
	service.towed = service.towed.filter(func(e: Dictionary) -> bool: return e["body"] != body)
	service.stats["homes"] = int(service.stats.get("homes", 0)) + 1


func _follow() -> void:
	if not parked:
		super._follow()


func gone() -> bool:
	return closed or not parked and not traffic.sim.vehicles.has(v)


func _next() -> void:
	if state == "no":
		v.service = ""
		set_phase("leave")
		return
	super_next()


func super_next() -> void:
	if not target.is_empty() and drive_to(int(target["lane"]), float(target["s"]), 150.0):
		return
	target = {}
	state = "no"


func over() -> void:
	if parked:
		closed = true
	if indoors:
		for a in crew:
			var ped := a.ped
			dismiss(a)
			service.leave(ped, ped.global_position.distance_to(sys.player_pos()) > 13.0 or not sys.in_view(ped.global_position))
		crew.clear()
	super.over()
