extends ServiceRound
## Paketbote (Auftrag 69): hält in zweiter Reihe mit Warnblinker, steigt aus, holt ein Paket durch die Schiebetür, klingelt an einer Haustür und wartet. Macht
## jemand auf, summt die Tür und das Paket ist weg; sonst bleibt es vor der Tür liegen und wer will, nimmt es mit.

const Kit := preload("res://scripts/betrieb/betrieb_kit.gd")
const BOXES := ["Paket_a", "Paket_b", "Paket_c"]
const OUT_X := 0.62                      # m neben der Wagenseite

var left := 0                            # so viele Häuser noch auf dieser Fahrt
var state := ""
var door := {}
var box: MeshInstance3D
var tool: MeshInstance3D
var _rng := RandomNumberGenerator.new()
var _z_front := -0.9
var _z_slide := 0.35


func begin() -> void:
	_rng.seed = v.id * 7919 + GameState.day
	left = _rng.randi_range(2, 5)
	var s := CarDoor.span(v.model)
	if s.has("z0"):
		_z_front = (float(s["z0"]) + float(s["z1"])) * 0.5
	_z_slide = _z_front + 1.25
	spots["cab"] = func() -> Dictionary: return _side(-1.0, _z_front)
	spots["slide"] = func() -> Dictionary: return _side(1.0, _z_slide)
	spots["door"] = func() -> Dictionary: return {"at": door["stand"], "yaw": atan2(-door["out"].x, -door["out"].z)}
	grips["handle"] = func(_a: RescueActor) -> Dictionary: return {"at": car_xf * Vector3(hw - 0.02, 1.05, _z_slide - 0.35), "style": "grip"}
	grips["bell"] = func(_a: RescueActor) -> Dictionary: return {"at": door["bell"], "style": "push"}
	calls = {"open": _open, "box": _box, "down": _down, "ring": _ring, "scan": _scan, "answer": _answer, "shut": _shut, "in": _in}


func _side(sx: float, z: float) -> Dictionary:
	var way := car_xf.basis * Vector3(-sx, 0, 0)
	var at := car_xf * Vector3(sx * (hw + OUT_X), 0, z)
	return {"at": Vector3(at.x, car_xf.origin.y, at.z), "yaw": atan2(way.x, way.z)}


## Haustüren ohne Laden, in deren Nähe man halten kann
func find_target(from: Vector2) -> Dictionary:
	var list: Array = []
	for d: Array in service.doors_near(from, 90.0):
		var far := (d[0] as Vector2).distance_to(from)
		if far > 14.0 and far < 90.0 and not service.done.has(d[2]):
			list.append([absf(far - 45.0), d[0], d[1], d[2]])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e: Array in list.slice(0, 5):
		var at: Vector2 = e[1]
		for l: Array in lanes_at(traffic.sim.net, at, 15.0).slice(0, 2):
			var dir := traffic.sim.net.dir_at(l[1], l[2])
			if TrafficNet.right_of(dir).dot(at - traffic.sim.net.pos_at(l[1], l[2])) < 0.0:
				continue
			var s := stop_near(traffic, v, l[1], float(l[2]), [0.0, 4.0, -4.0, 9.0, -9.0])
			if not s.is_empty():
				s["at"] = Vector3(at.x, 0, at.y)
				s["out"] = e[2]
				s["key"] = e[3]
				return s
	return {}


func arrive() -> void:
	door = target
	target = {}
	state = ""
	service.done[door["key"]] = true
	if not near():
		return
	var out: Vector3 = door["out"]
	var at: Vector3 = door["at"]
	at.y = ground(Vector3(at.x, car_xf.origin.y, at.z) + out * 0.7)
	door["stand"] = at + out * 0.78
	door["bell"] = at + out * 0.1 + out.cross(Vector3.UP) * 0.62 + Vector3.UP * 1.3
	door["mat"] = at + out * 0.36 - out.cross(Vector3.UP) * 0.45
	if not stand_free(door["stand"]):
		return
	state = "out"
	_swing("door_l", 1.4)
	v.vacant = true                                       # solange er weg ist, sitzt niemand am Steuer
	var c := _side(-1.0, _z_front)
	var a := hire("post", Vector3(c["at"].x, ground(c["at"]), c["at"].z), float(c["yaw"]) + PI)
	a.begin([{"do": "act", "time": 0.7}, {"do": "go", "at": "slide"}, {"do": "act", "time": 0.35, "hands": {"near": "handle"}}, {"do": "call", "what": "open"}, {"do": "act", "time": 1.0},
			{"do": "call", "what": "box"}, {"do": "act", "time": 1.1}, {"do": "go", "at": "door"}, {"do": "call", "what": "down"}, {"do": "act", "time": 0.6},
			{"do": "act", "time": 0.5, "hands": {"near": "bell"}}, {"do": "call", "what": "ring"}, {"do": "call", "what": "scan"}, {"do": "act", "time": _rng.randf_range(2.6, 5.0)},
			{"do": "call", "what": "answer"}, {"do": "act", "time": 1.2}, {"do": "go", "at": "slide"}, {"do": "act", "time": 0.4, "hands": {"near": "handle"}}, {"do": "call", "what": "shut"},
			{"do": "go", "at": "cab"}, {"do": "call", "what": "in"}, {"do": "act", "time": 0.6}])


func work(_delta: float) -> bool:
	if state == "":
		service.stats["parcels"] += 1
		return true
	if state == "out" and (crew.is_empty() or not crew[0].ok()):
		abort("weg")
		return true
	if state == "in" and phase_t > 1.0:
		return true
	if rush and box == null and not _going_back():        # hinter ihm wird es eng: ohne Klingeln zurück zum Wagen
		var a := crew[0]
		a.begin([{"do": "go", "at": "slide"}, {"do": "call", "what": "shut"}, {"do": "go", "at": "cab"}, {"do": "call", "what": "in"}])
		state = "back"
	return false


func _going_back() -> bool:
	return state != "out" or crew[0].step().is_empty() or crew[0].steps.slice(crew[0].i).size() < 8


# ------------------------------------------------------------------------------------------------------ Rufe

func _swing(kind_: String, hold: float) -> void:
	if v.node != null and is_instance_valid(v.node):
		Events.send("car_door", {"node": v.node, "kinds": [kind_], "hold": hold})


func _open(_a: RescueActor) -> void:
	_swing("door_rr", 40.0)


func _shut(_a: RescueActor) -> void:
	_swing("door_rr", 0.05)
	sys.play("feel/car_door_shut", car_xf * Vector3(hw, 1.0, _z_slide), -4.0, 45.0)


func _box(a: RescueActor) -> void:
	var n: String = BOXES[_rng.randi() % BOXES.size()]
	box = Kit.make(n)
	service.add_child(box)
	box.global_transform = Transform3D(car_xf.basis * Basis(Vector3.UP, PI * 0.5), car_xf * Vector3(hw - 0.35, 0.85, _z_slide))
	a.ped.set_meta("work_props", [box])
	var size: Vector3 = (box.mesh.get_aabb() as AABB).size
	haul(a, {"node": box, "ahead": 0.24 + size.z * 0.5, "lean": 0.0, "axle": Vector3.ZERO, "up": 1.0, "hands": [Vector3(size.x * 0.5, size.y * 0.4, 0), Vector3(-size.x * 0.5, size.y * 0.4, 0)]})
	sys.play("paket", box.global_position, -6.0, 20.0)


func _down(a: RescueActor) -> void:
	drop_haul(a)
	a.ped.set_meta("work_props", [])
	var to := Transform3D(Basis(Vector3.UP, a.ped.look_yaw + _rng.randf_range(-0.25, 0.25)), door["mat"])
	var tw := box.create_tween()
	tw.tween_property(box, "global_transform", to, 0.45).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(sys.play.bind("paket", to.origin, -4.0, 22.0))


func _ring(_a: RescueActor) -> void:
	sys.play("feel/doorbell", door["bell"], -9.0, 24.0)


func _scan(a: RescueActor) -> void:
	if tool == null:
		tool = Kit.make("Scannergeraet", 30.0)
		service.add_child(tool)
	tool.visible = true
	tool.global_position = a.ped.global_position + Vector3.UP
	a.pose.attach("R", tool, Kit.point("zustellung", "Scannergeraet/griff", Vector3(0, 0, 0.03)))
	sys.play("scanner", a.ped.global_position + Vector3.UP, -10.0, 16.0)


func _answer(a: RescueActor) -> void:
	a.pose.detach("R")
	if tool != null:
		tool.visible = false
	service.stats["parcels"] += 1
	var home := _rng.randf() < 0.55 and GameState.hour > 8.5
	if home:                                                # Türsummer: Das Paket verschwindet im Hausflur
		sys.play("feel/buzzer", door["bell"], -8.0, 22.0)
		sys.play("feel/voice_%s_%d" % ["f" if _rng.randf() < 0.5 else "m", _rng.randi() % 4], door["bell"], -12.0, 18.0)
		var b := box
		var tw := b.create_tween()
		tw.tween_interval(0.5)
		tw.tween_property(b, "global_position", (door["at"] as Vector3) - (door["out"] as Vector3) * 0.5 + Vector3.UP * (b.global_position.y - (door["at"] as Vector3).y), 0.9).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(b.queue_free)
	else:
		service.leave_parcel(box, door["at"])
	Events.send("parcel_delivered", {"at": door["at"], "taken_in": home})
	box = null


func _in(a: RescueActor) -> void:
	_swing("door_l", 0.8)
	state = "in"
	phase_t = 0.0
	v.vacant = false
	left -= 1
	var ped := a.ped
	dismiss(a)
	crew.clear()
	service.sys.staff.give(ped)
	if left <= 0:
		traffic.sim.pursuit.reroute(v, -1, 0.0)
		set_phase("leave")
		depart()


func over() -> void:
	for a in crew:
		var ped := a.ped
		a.pose.detach("R")
		dismiss(a)
		if is_instance_valid(ped):
			service.leave(ped)
	crew.clear()
	if tool != null and is_instance_valid(tool):
		tool.queue_free()
	if box != null and is_instance_valid(box) and not box.is_queued_for_deletion():
		box.queue_free()
	box = null
