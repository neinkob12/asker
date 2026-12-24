extends ServiceRound
## Abschleppwagen (Auftrag 69): hält neben einem Falschparker, der Fahrer steuert vom Heck aus mit der Fernbedienung. Der Kran schwenkt aus, senkt das Kreuz
## mit den Gurten über das Auto, hebt es heraus, schwenkt es über die Pritsche und setzt es ab. Danach fehlt das Auto auf seinem Platz bis zum nächsten Tag.

const Kit := preload("res://scripts/betrieb/betrieb_kit.gd")
const Rows := preload("res://scripts/betrieb/parked_rows.gd")
const STRAP := 1.9
const BASE := Vector3(-1.04, 2.74, -1.68)      # Schulter des Krans
const L1 := 2.1639                       # Ausleger bis zum Gelenk, mit dem Versatz von 13 cm
const A1 := 0.0601
const L2 := 1.9626                       # zweiter Arm bis zum Haken, eingefahren
const REST := Vector3(0.0, 3.45, 1.2)
## Ablauf: Sekunden, Haken über {rest: Ruhe, car: am Auto, bed: auf der Pritsche}, Höhe über dem Rad, dort das Auto am Haken?
const PLAN := [["rest", 1.6, 0.0], ["car", 1.7, 4.5], ["car", 0.0, 3.4], ["car", 0.0, 3.0], ["car", 0.12, 1.2], ["car", 1.75, 3.8], ["bed", 1.05, 5.0], ["bed", 0.0, 3.2], ["bed", 0.0, 1.2]]
const HOOKED := 3                        # ab hier hängt das Auto dran

var state := ""
var body: StaticBody3D
var car: Node3D
var crane := {}
var hook := Vector3.ZERO                 # Haken im Raum des Wagens
var swing := Vector2.ZERO
var swing_v := Vector2.ZERO
var car_at := Transform3D.IDENTITY       # Auto im Raum des Wagens, bevor es hängt
var wheel := 0.33
var lead := 0.0                          # Radmitte vor der Automitte
var _hum: AudioStreamPlayer3D
var _beacon: Node3D
var _was := Vector3.ZERO


func begin() -> void:
	var up := attach("saeule", Kit.make("AB_Saeule"), Transform3D(Basis.IDENTITY, Kit.point("abschlepper", "AB_Saeule/drehpunkt", Vector3(-1.04, 1.02, -1.68))))
	crane = {"saeule": up}
	var on: Node3D = up
	for n: String in ["AB_Arm", "AB_Arm2", "AB_Schub"]:
		var m := Kit.make(n)
		on.add_child(m)
		m.position = Kit.point("abschlepper", n + "/drehpunkt")
		crane[n] = m
		on = m
	crane["kreuz"] = attach("kreuz", Kit.make("AB_Kreuz"))
	_beacon = attach("beacon", _lights())
	things = {"crane": 0.0}
	on_thing["crane"] = func(_x: float) -> void: pass
	hook = REST
	_pose()
	spots["ctrl"] = func() -> Dictionary: return _at(Vector3(0.5, 0, hl + 1.25), 0.0)
	spots["cab"] = func() -> Dictionary: return _at(Vector3(-hw - 0.45, 0, -2.55), -90.0)
	grips["box_l"] = func(a: RescueActor) -> Dictionary: return _remote(a, 0.11)
	grips["box_r"] = func(a: RescueActor) -> Dictionary: return _remote(a, -0.11)
	calls = {"in": func(_a: RescueActor) -> void: state = "in"; v.vacant = false; sys.play("feel/car_door_shut", car_xf * Vector3(-hw, 1.4, -2.5), -3.0, 45.0)}


func _remote(a: RescueActor, x: float) -> Dictionary:
	return {"at": a.ped.global_position + Basis(Vector3.UP, a.ped.look_yaw) * Vector3(x, 1.08 + 0.01 * sin(time * 7.0 + x * 40.0), 0.30), "style": "fist"}


func _lights() -> Node3D:
	var root := Node3D.new()
	var at: Vector3 = Kit.point("abschlepper", "warnbalken/hauben/0", Vector3(-0.55, 2.672, -2.95))
	for sx: float in [-1.0, 1.0]:
		var q := MeshInstance3D.new()
		var m := QuadMesh.new()
		m.size = Vector2(1.1, 1.1)
		q.mesh = m
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://shaders/betrieb_schein.gdshader")
		sm.set_shader_parameter("tint", Color(1.0, 0.6, 0.1))
		q.material_override = sm
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.visibility_range_end = 160.0
		q.position = Vector3(absf(at.x) * sx, at.y + 0.02, at.z)
		root.add_child(q)
	return root


func _at(p: Vector3, turn: float) -> Dictionary:
	var way := car_xf.basis * (Basis(Vector3.UP, deg_to_rad(turn)) * Vector3(0, 0, -1))
	var at := car_xf * p
	return {"at": Vector3(at.x, car_xf.origin.y, at.z), "yaw": atan2(way.x, way.z)}


# ------------------------------------------------------------------------------------------------------ Wohin?

func find_target(from: Vector2) -> Dictionary:
	if stops > 0:
		return {}
	var office: Node = sys.parts.get("wardens")
	var list: Array = []
	if office != null:
		for e: Dictionary in office.tickets:
			if e["tow"] and Rows.usable(e["car"]):
				list.append([0.0, e["car"]])
	for b: Variant in sys.game.world.parked:
		if Rows.usable(b):
			var d := Vector2((b as Node3D).global_position.x, (b as Node3D).global_position.z).distance_to(from)
			if d > 14.0 and d < 110.0 and int((b as Node3D).global_position.x * 7.0) % 3 == 0:
				list.append([absf(d - 35.0) + 1.0, b])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e: Array in list.slice(0, 5):
		var c: Node3D = e[1]
		var at := Vector2(c.global_position.x, c.global_position.z)
		if CarModels.merged(String((c.get_meta("parked_car") as Dictionary)["model"])).get_aabb().size.z > 5.0:
			continue
		for l: Array in lanes_at(traffic.sim.net, at, 4.6).slice(0, 2):
			var dir := traffic.sim.net.dir_at(l[1], l[2])
			var f := Vector2(-c.global_basis.z.x, -c.global_basis.z.z)
			if TrafficNet.right_of(dir).dot(at - traffic.sim.net.pos_at(l[1], l[2])) < 1.6 or absf(f.dot(dir)) < 0.97:
				continue
			var s := stop_near(traffic, v, l[1], float(l[2]) + 1.1, [0.0, 0.5, -0.5])
			if not s.is_empty():
				s["at"] = c.global_position
				s["car"] = c
				return s
	return {}


func arrive() -> void:
	var c: Variant = target.get("car")
	target = {}
	state = ""
	if not near() or v.node == null or not Rows.usable(c):
		return
	body = c
	var info: Dictionary = body.get_meta("parked_car")
	var wheels: Array = CarModels.parts(String(info["model"]))["wheels"]
	var lo := INF
	var hi := -INF
	for w: Dictionary in wheels:
		lo = minf(lo, (w["pos"] as Vector3).z)
		hi = maxf(hi, (w["pos"] as Vector3).z)
		wheel = (w["pos"] as Vector3).y
	lead = (lo + hi) * 0.5
	car_at = car_xf.affine_inverse() * body.global_transform
	var mid := car_at * Vector3(0, 0, lead)
	if Vector2(mid.x - BASE.x, mid.z - BASE.z).length() > 5.1 or mid.x < 1.6:
		return
	state = "out"
	v.vacant = true
	sys.play("luftbremse", car_xf.origin + Vector3.UP, -6.0, 45.0)
	sys.play("feel/car_door_open", car_xf * Vector3(-hw, 1.4, -2.5), -4.0, 45.0)
	var p := _at(Vector3(-hw - 0.45, 0, -2.55), -90.0)
	var a := hire("schlepp", Vector3(p["at"].x, ground(p["at"]), p["at"].z), float(p["yaw"]) + PI)
	var both := {"L": "box_l", "R": "box_r"}
	a.begin([{"do": "act", "time": 0.4}, {"do": "go", "at": "ctrl"}, {"do": "move", "thing": "crane", "to": 1.0, "time": length(), "hands": both}, {"do": "act", "time": 0.5},
			{"do": "go", "at": "cab"}, {"do": "call", "what": "in"}])


static func length() -> float:
	var s := 0.0
	for p: Array in PLAN:
		s += float(p[2])
	return s


# ------------------------------------------------------------------------------------------------------ Kran

func _goal(i: int) -> Vector3:
	var p: Array = PLAN[i]
	var up := wheel + STRAP + float(p[1])
	match p[0]:
		"car":
			var m := car_at * Vector3(0, wheel, lead)
			return Vector3(m.x, m.y - wheel + up, m.z)
		"bed":
			var b := Kit.point("abschlepper", "plattform/auto_mitte", Vector3(0, 1.0, 1.22))
			return Vector3(b.x, b.y + up, b.z)
	return REST + Vector3(0, 0.0, 0)


## Haken und Stand des Ablaufs zur Zeit `t` (s). Geschwenkt wird um die Säule, nicht quer durch das Führerhaus.
func _hook_at(t: float) -> Array:
	var i := 0
	while i + 1 < PLAN.size() - 1 and t > float(PLAN[i + 1][2]):
		t -= float(PLAN[i + 1][2])
		i += 1
	var a := _goal(i)
	var b := _goal(i + 1)
	var k := PoseLib.smooth01(clampf(t / maxf(float(PLAN[i + 1][2]), 0.01), 0.0, 1.0))
	var pa := Vector2(a.x - BASE.x, a.z - BASE.z)
	var pb := Vector2(b.x - BASE.x, b.z - BASE.z)
	var ang := lerp_angle(pa.angle(), pb.angle(), k)
	var r := lerpf(pa.length(), pb.length(), k)
	return [Vector3(BASE.x + cos(ang) * r, lerpf(a.y, b.y, k), BASE.z + sin(ang) * r), i + (1 if k >= 1.0 else 0)]


## Zwei Glieder und der Schub: die Winkel, mit denen der Haken bei `h` hängt.
func _pose() -> void:
	var d := hook - BASE
	var r := Vector2(d.x, d.z).length()
	var dist := Vector2(r, d.y).length()
	var out := clampf(dist - (L1 + L2 - 0.55), 0.0, 1.2)
	var l2 := L2 + out
	dist = clampf(dist, absf(L1 - l2) + 0.01, L1 + l2 - 0.005)
	var to := atan2(d.y, r)
	var in1 := acos(clampf((L1 * L1 + dist * dist - l2 * l2) / (2.0 * L1 * dist), -1.0, 1.0))
	var in2 := acos(clampf((L1 * L1 + l2 * l2 - dist * dist) / (2.0 * L1 * l2), -1.0, 1.0))
	var arm := to + in1 + A1
	(crane["saeule"] as Node3D).rotation.y = atan2(-d.x, -d.z)
	_rig_xf["saeule"] = (crane["saeule"] as Node3D).transform
	(crane["AB_Arm"] as Node3D).rotation.x = arm
	(crane["AB_Arm2"] as Node3D).rotation.x = in2 - PI - A1 + 0.1 / l2
	(crane["AB_Schub"] as Node3D).position.z = Kit.point("abschlepper", "AB_Schub/drehpunkt").z - out
	var k: Node3D = crane["kreuz"]
	k.transform = Transform3D(_cross(), hook)
	_rig_xf["kreuz"] = k.transform


## Das Kreuz hängt lotrecht, steht wie das Auto und pendelt ein wenig.
func _cross() -> Basis:
	var yaw := 0.0
	if state != "" and body != null:
		var full := car_at.basis.get_euler().y
		full = wrapf(full, -PI * 0.5, PI * 0.5)
		var p := float(things["crane"]) * length()
		yaw = full * smoothstep(0.0, 4.0, p) * (1.0 - smoothstep(16.0, 20.5, p))
	return Basis(Vector3.RIGHT, swing.y) * Basis(Vector3.BACK, swing.x) * Basis(Vector3.UP, yaw)


func work(delta: float) -> bool:
	if state == "":
		return true
	if _hum == null:
		_hum = sys.loop("hydraulik", crane["saeule"], -60.0, 45.0)
	if state == "out" and (crew.is_empty() or not crew[0].ok()):
		abort("weg")
		return true
	var h := _hook_at(float(things["crane"]) * length())
	var vel := ((h[0] as Vector3) - hook) / maxf(delta, 0.001)
	hook = h[0]
	var acc := (vel - _was) / maxf(delta, 0.001)
	_was = vel
	var want := Vector2(-acc.x, acc.z) * (0.045 if delta > 0.0 else 0.0)      # Pendel: Der Haken eilt voraus, die Last kommt nach
	swing_v += (want.limit_length(0.12) - swing) * 9.0 * delta - swing_v * 1.1 * delta
	swing += swing_v * delta
	swing = swing.limit_length(0.12)
	if car != null and int(h[1]) >= PLAN.size() - 2:
		swing = swing.move_toward(Vector2.ZERO, delta * 0.2)
	_hum.volume_db = move_toward(_hum.volume_db, -7.0 if vel.length() > 0.05 else -60.0, delta * 120.0)
	if car == null and int(h[1]) >= HOOKED:
		_grab()
	_pose()
	if car != null:
		var up := (crane["kreuz"] as Node3D).transform
		var turn := 0.0 if absf(car_at.basis.get_euler().y) < PI * 0.5 else PI
		car.transform = up * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, -STRAP - wheel, -lead))
		_rig_xf["last"] = car.transform
	return state == "in"


func _grab() -> void:
	if not Rows.usable(body):
		abort("fort")
		return
	car = attach("last", Rows.model(body))
	Rows.hold_out(sys.game.world, body)
	service.towed.append({"body": body, "t": GameState.abs_hour()})
	service.stats["towed"] = int(service.stats.get("towed", 0)) + 1
	sys.play("tonne_haken", car_xf * hook + Vector3.DOWN * 1.5, -2.0, 45.0)
	Events.send("car_towed", {"at": body.get_meta("parked_car")["model"], "pos": car_xf * hook})
	service.comment(car_xf * hook)


func tick(delta: float) -> bool:
	var alive := super.tick(delta)
	if alive and _beacon != null and is_instance_valid(_beacon):
		var on := phase == "work"
		for i in 2:
			(_beacon.get_child(i) as Node3D).visible = on and fposmod(time * 1.6 + i * 0.5, 1.0) < 0.45
	return alive


func over() -> void:
	for a in crew:
		var ped := a.ped
		dismiss(a)
		if is_instance_valid(ped):
			service.leave(ped, false)
	crew.clear()
