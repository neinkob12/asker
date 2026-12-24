extends ServiceRound
## Lieferung für einen Laden (Auftrag 69): Der Fahrer lässt am Heck das Rolltor hoch und die Hebebühne herunter, fährt mit nach oben, zieht einen Rollcontainer
## heraus, fährt herunter und schiebt ihn bis vor den Laden. Der Container bleibt dort stehen, bis ihn jemand hineinholt.

const Kit := preload("res://scripts/betrieb/betrieb_kit.gd")
const PIVOT := Vector3(0, 1.05, 3.625)
const LOW := 0.09
const CAGE_IN := Vector3(0, 1.05, 3.02)

var state := ""
var shop := {}
var gate: Node3D
var deck: Node3D
var sled: Node3D
var cage: MeshInstance3D
var _hum: AudioStreamPlayer3D
var _moved := 0.0


func begin() -> void:
	gate = attach("gate", Kit.make("KO_Rolltor"), Transform3D(Basis.IDENTITY, Kit.point("koffer", "KO_Rolltor/zu", Vector3(0, 3.08, 3.5))))
	deck = attach("deck", Kit.make("KO_Buehne"))
	sled = attach("sled", Kit.make("KO_Schlitten"))
	cage = attach("cage", Kit.make("Rollcontainer"), Transform3D(Basis(Vector3.UP, PI), CAGE_IN))
	things = {"gate": 0.0, "fold": 0.0, "level": 1.0}
	for t: String in things:
		on_thing[t] = func(_x: float) -> void: _pose()
	_pose()
	spots["cab"] = func() -> Dictionary: return _at(Vector3(-hw - 0.5, 0, -2.45), 90.0)
	spots["ctrl"] = func() -> Dictionary: return _at(Kit.point("koffer", "stand_bedienen", Vector3(1.75, 0, 4.0)), -90.0)
	spots["plate"] = func() -> Dictionary: return _at(Vector3(0, 0, 4.42), 180.0)
	spots["shop"] = func() -> Dictionary: return {"at": shop["stand"], "yaw": atan2(-shop["out"].x, -shop["out"].z)}
	grips["button"] = func(_a: RescueActor) -> Dictionary: return {"at": car_xf * Kit.point("koffer", "bedienteil", Vector3(1.21, 1.2, 3.55)), "style": "flat"}
	grips["remote"] = func(a: RescueActor) -> Dictionary: return {"at": a.ped.global_position + Basis(Vector3.UP, a.ped.look_yaw) * Vector3(-0.2, 1.15, 0.32), "style": "fist"}
	gauges["ridden"] = func() -> float: return 1.0 if crew.is_empty() or ridden(crew[0]) else 0.0
	calls = {"board": _board, "reach": _reach, "pull": _pull, "back": _back_off, "push": _push, "leave": _leave, "in": _in}


func _at(p: Vector3, turn: float) -> Dictionary:
	var way := car_xf.basis * (Basis(Vector3.UP, deg_to_rad(turn)) * Vector3(0, 0, 1))
	var at := car_xf * p
	return {"at": Vector3(at.x, car_xf.origin.y, at.z), "yaw": atan2(way.x, way.z)}


func deck_y() -> float:
	return lerpf(LOW, PIVOT.y, float(things["level"]))


func _pose() -> void:
	gate.scale.y = lerpf(1.0, 0.05, float(things["gate"]))
	_rig_xf["gate"] = gate.transform
	var y := deck_y()
	deck.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(lerpf(-90.0, 0.0, float(things["fold"])))), Vector3(PIVOT.x, y, PIVOT.z))
	_rig_xf["deck"] = deck.transform
	sled.transform = Transform3D(Basis.IDENTITY, Vector3(PIVOT.x, y, PIVOT.z))
	_rig_xf["sled"] = sled.transform
	_moved = 0.25


func find_target(from: Vector2) -> Dictionary:
	var list: Array = []
	for d: Dictionary in service.shop_list():
		var at := Vector2(d["door"][0], -d["door"][1])
		var far := at.distance_to(from)
		if far > 12.0 and far < 150.0 and not service.done.has("s%s" % d["id"]) and BetriebBalance.CARGO_KINDS.has(d["kind"]):
			list.append([absf(far - 40.0), at, d])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e: Array in list.slice(0, 5):
		var at: Vector2 = e[1]
		for l: Array in lanes_at(traffic.sim.net, at, 14.0).slice(0, 2):
			var dir := traffic.sim.net.dir_at(l[1], l[2])
			if TrafficNet.right_of(dir).dot(at - traffic.sim.net.pos_at(l[1], l[2])) < 0.0:
				continue
			var s := stop_near(traffic, v, l[1], float(l[2]) + 5.0, [0.0, 4.0, -4.0, 8.0, -9.0, 12.0])
			if not s.is_empty():
				s["at"] = Vector3(at.x, 0, at.y)
				s["shop"] = e[2]
				s["out"] = Vector3(e[2]["facing"][0], 0, -float(e[2]["facing"][1])).normalized()
				return s
	return {}


func arrive() -> void:
	shop = target
	target = {}
	state = ""
	service.done["s%s" % shop["shop"]["id"]] = true
	if not near() or v.node == null:
		return
	var out: Vector3 = shop["out"]
	var at: Vector3 = shop["at"]
	var side := out.cross(Vector3.UP)
	for k: float in [1.35, -1.35, 2.0, -2.0]:              # neben der Tür, nie davor
		var p := at + side * k + out * 1.55
		p.y = ground(Vector3(p.x, car_xf.origin.y, p.z))
		if stand_free(p) and stand_free(p - out * 0.95):
			shop["stand"] = p
			break
	if not shop.has("stand") or not stand_free(car_xf * Vector3(0, 0, 5.6)):
		return
	state = "out"
	v.vacant = true
	sys.play("feel/car_door_open", car_xf * Vector3(-hw, 1.4, -2.4), -4.0, 45.0)
	var c := _at(Vector3(-hw - 0.5, 0, -2.45), 90.0)
	var a := hire("liefer", Vector3(c["at"].x, ground(c["at"]), c["at"].z), float(c["yaw"]))
	var push := {"near": "button"}
	a.begin([{"do": "act", "time": 0.5}, {"do": "go", "at": "ctrl"}, {"do": "move", "thing": "gate", "to": 1.0, "time": 2.4, "hands": push}, {"do": "move", "thing": "fold", "to": 1.0, "time": 2.6, "hands": push},
			{"do": "move", "thing": "level", "to": 0.0, "time": 2.8, "hands": push}, {"do": "go", "at": "plate"}, {"do": "call", "what": "board"}, {"do": "move", "thing": "level", "to": 1.0, "time": 2.8, "hands": {"R": "remote"}},
			{"do": "call", "what": "reach"}, {"do": "hold", "thing": "ridden", "to": 1.0, "clip": "Push_Walk", "loop": true}, {"do": "act", "time": 0.5}, {"do": "call", "what": "pull"},
			{"do": "hold", "thing": "ridden", "to": 1.0, "clip": "Pull_Walk", "loop": true}, {"do": "move", "thing": "level", "to": 0.0, "time": 2.8}, {"do": "call", "what": "back"},
			{"do": "hold", "thing": "ridden", "to": 1.0, "clip": "Pull_Walk", "loop": true}, {"do": "call", "what": "push"}, {"do": "act", "time": 0.3}, {"do": "go", "at": "shop"}, {"do": "call", "what": "leave"},
			{"do": "act", "time": 1.6}, {"do": "go", "at": "ctrl"}, {"do": "move", "thing": "level", "to": 1.0, "time": 2.4, "hands": push}, {"do": "move", "thing": "fold", "to": 0.0, "time": 2.6, "hands": push},
			{"do": "move", "thing": "gate", "to": 0.0, "time": 2.2, "hands": push}, {"do": "go", "at": "cab"}, {"do": "call", "what": "in"}])


func work(delta: float) -> bool:
	if state == "":
		service.stats["cargo"] += 1
		return true
	_moved -= delta
	if _hum == null:
		_hum = sys.loop("hydraulik", deck, -60.0, 34.0)
	_hum.volume_db = move_toward(_hum.volume_db, -8.0 if _moved > 0.0 else -60.0, delta * 160.0)
	if state == "out" and (crew.is_empty() or not crew[0].ok()):
		abort("weg")
		return true
	return state == "in"


func _frame() -> Transform3D:
	return car_xf * Transform3D(Basis.IDENTITY, Vector3(0, deck_y(), 0))


func _board(a: RescueActor) -> void:
	var z := (car_xf.affine_inverse() * a.ped.global_position).z
	ride(a, {"frame": _frame, "at": Vector3(0, 0, z), "to": Vector3(0, 0, 4.42), "speed": 0.6, "yaw": PI})


func _reach(a: RescueActor) -> void:
	rides[a]["to"] = Vector3(0, 0, CAGE_IN.z + 0.86)
	rides[a]["speed"] = 0.75


## Der Container kommt an die Hände und fährt ab jetzt vor ihm her.
func _pull(a: RescueActor) -> void:
	rigs.erase("cage")
	var xf := cage.global_transform
	cage.reparent(service)
	cage.global_transform = xf
	a.ped.set_meta("work_props", [cage])
	var g := Kit.points("zustellung", "Rollcontainer/griffe")
	haul(a, {"node": cage, "ahead": 0.86, "lean": 0.0, "axle": Vector3.ZERO, "hands": [g[1], g[0]] if g.size() == 2 else [Vector3(0.39, 1.15, 0.34), Vector3(-0.39, 1.15, 0.34)], "turn": Basis(Vector3.UP, PI),
			"floor": func() -> float: return (_frame().origin.y if rides.has(a) and _on_deck(a) else ground(a.ped.global_position)), "sound": sys.loop("container_rollt", cage, -50.0, 36.0), "db": -8.0})
	rides[a]["to"] = Vector3(0, 0, 4.9)
	rides[a]["speed"] = 0.7


func _on_deck(a: RescueActor) -> bool:
	return (rides[a]["at"] as Vector3).z < 6.0


func _back_off(a: RescueActor) -> void:
	rides[a]["to"] = Vector3(0, -LOW, 6.55)
	rides[a]["speed"] = 0.8


func _push(a: RescueActor) -> void:
	rides.erase(a)
	a.ped.global_position.y = ground(a.ped.global_position) + 0.02


func _leave(a: RescueActor) -> void:
	drop_haul(a)
	a.ped.set_meta("work_props", [])
	service.leave_cage(cage)
	service.stats["cargo"] += 1
	sys.play("tonne_steht", cage.global_position, -7.0, 28.0)
	Events.send("shop_delivery", {"shop": shop["shop"]["id"], "at": shop["at"]})
	cage = null


func _in(a: RescueActor) -> void:
	sys.play("feel/car_door_shut", a.ped.global_position + Vector3.UP, -3.0, 45.0)
	state = "in"
	v.vacant = false
	var ped := a.ped
	dismiss(a)
	crew.clear()
	service.sys.staff.give(ped)
	traffic.sim.pursuit.reroute(v, -1, 0.0)
	set_phase("leave")
	depart()


func over() -> void:
	for a in crew:
		rides.erase(a)
		var ped := a.ped
		dismiss(a)
		if is_instance_valid(ped):
			service.leave(ped)
	crew.clear()
