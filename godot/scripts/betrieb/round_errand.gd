extends "res://scripts/betrieb/round_away.gd"
## „Bin sofort wieder da“ (Auftrag 69): Jemand hält mit Warnblinker in zweiter Reihe vor einem Kiosk oder Imbiss, läuft hinein und kommt gleich wieder.
## Wird es hinter ihm eng, rennt er zurück.

const MODELS := ["klein", "kombi", "suv", "coupe", "kompakt", "limousine"]
const PAINTS := [Color(0.10, 0.11, 0.13), Color(0.62, 0.64, 0.66), Color(0.55, 0.08, 0.07), Color(0.12, 0.22, 0.38), Color(0.86, 0.86, 0.84)]
const BRIEF := ["Bin sofort wieder da!", "Zwei Minuten, ja?", "Ich hol nur kurz Kippen!", "Lass den Motor an!"]
const SORRY := ["Ja ja, ich fahr ja schon!", "Mann, eine Minute!", "Komm ja, komm ja!"]

var shop := {}


func find_target(from: Vector2) -> Dictionary:
	_rng.randomize()
	var list: Array = []
	for d: Dictionary in service.shop_list():
		var at := Vector2(d["door"][0], -d["door"][1])
		var far := at.distance_to(from)
		if far > 10.0 and far < 95.0 and BetriebBalance.ERRAND_KINDS.has(d["kind"]) and not service.done.has("e%s" % d["id"]):
			list.append([absf(far - 28.0) + _rng.randf() * 14.0, at, d])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e: Array in list.slice(0, 4):
		var at: Vector2 = e[1]
		for l: Array in lanes_at(traffic.sim.net, at, 14.0).slice(0, 2):
			var s := stop_near(traffic, v, l[1], float(l[2]) - 2.0, [0.0, 4.0, -4.0, 8.0])
			if not s.is_empty():
				s["at"] = Vector3(at.x, 0, at.y)
				s["out"] = Vector3(e[2]["facing"][0], 0, -float(e[2]["facing"][1])).normalized()
				s["id"] = e[2]["id"]
				return s
	return {}


func spawn(t: Dictionary, seen: bool) -> TrafficVeh:
	who_seed = sys.staff.peek_seed("privat")
	traffic.sim.guest = {"model": MODELS[_rng.randi() % MODELS.size()], "paint": PAINTS[_rng.randi() % PAINTS.size()], "seed": who_seed ^ SEAT}
	return service._spawn("errand", t, seen)


func begin() -> void:
	CarPeople.of(v).rolled = true
	_spots()


func arrive() -> void:
	shop = target
	target = {}
	state = "no"
	service.done["e%s" % shop["id"]] = true
	if not near() or v.node == null:
		return
	var p: Vector3 = shop["at"] + (shop["out"] as Vector3) * 0.75
	p.y = ground(Vector3(p.x, car_xf.origin.y, p.z))
	if not stand_free(p):
		return
	state = "shop"
	v.vacant = true
	spots["counter"] = func() -> Dictionary: return {"at": p, "yaw": atan2(-(shop["out"] as Vector3).x, -(shop["out"] as Vector3).z)}
	swing("door_l", 1.2)
	sys.play("feel/car_door_open", car_xf * Vector3(-hw, 0.9, -0.2), -5.0, 40.0)
	var c := _side(Vector3(-hw - 0.55, 0, -hl * 0.12), Vector3(1, 0, 0))
	var a := hire_same("privat", c["at"])
	a.ped.face(float(c["yaw"]) + PI)
	calls["say"] = func(b: RescueActor) -> void: sys.say("", BRIEF[_rng.randi() % BRIEF.size()], b.ped)
	calls["back"] = func(_b: RescueActor) -> void: v.vacant = false; state = "off"; wait_t = 0.9; sys.play("feel/car_door_shut", car_xf * Vector3(-hw, 0.9, -0.2), -3.0, 45.0)
	a.begin([{"do": "act", "time": 0.6}, {"do": "call", "what": "say"}, {"do": "go", "at": "counter", "pace": "run"}, {"do": "act", "time": _rng.randf_range(7.0, 16.0)},
			{"do": "go", "at": "door", "pace": "run"}, {"do": "call", "what": "open"}, {"do": "act", "time": 0.5}, {"do": "call", "what": "back"}])


func work(delta: float) -> bool:
	match state:
		"no":
			return true
		"shop":
			if crew.is_empty() or not crew[0].ok():
				abort("weg")
				return true
			if rush and crew[0].i < 4:
				var a := crew[0]
				sys.say("", SORRY[_rng.randi() % SORRY.size()], a.ped)
				a.begin([{"do": "act", "time": 0.2}, {"do": "act", "time": 0.1}, {"do": "act", "time": 0.1}, {"do": "act", "time": 0.1}, {"do": "go", "at": "door", "pace": "run"}, {"do": "call", "what": "open"}, {"do": "act", "time": 0.4}, {"do": "call", "what": "back"}])
		"off":
			wait_t -= delta
			if wait_t <= 0.0:
				for a in crew:
					var ped := a.ped
					dismiss(a)
					sys.staff.give(ped)
				crew.clear()
				return true
	return false


func _next() -> void:
	if state == "" and not target.is_empty() and drive_to(int(target["lane"]), float(target["s"]), 90.0):
		return
	super._next()
