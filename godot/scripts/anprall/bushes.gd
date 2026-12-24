extends Node
## Hecken und Büsche: Man fährt hinein, sie rascheln, bremsen weich, liegen platt und richten sich langsam wieder auf (nicht ganz). Zu Fuß rascheln sie nur.

const B := preload("res://scripts/anprall/anprall_balance.gd")
const GREEN := Color(0.62, 0.95, 0.5)

var stats := {"pressed": 0, "rustled": 0}
var pressed := {}                        # Nummer → {b, low, at, parts}
var _sys: AnprallSystem
var _list: Array = []                    # {i, pos, ivy, rest}
var _near: Array = []
var _scan := 0.0


func setup(sys: AnprallSystem) -> void:
	_sys = sys
	var i := 0
	for it: Array in sys.game.world.placement.get("bushes", []):
		_list.append({"i": i, "pos": Vector3(it[0], WorldBuilder.CURB, -float(it[1])), "ivy": float(it[5]) < 0.4, "rest": 0})
		i += 1


func step(delta: float, cars: Array) -> void:
	for b: Dictionary in _near:
		for car: Vehicle in cars:
			var speed := Vector2(car.linear_velocity.x, car.linear_velocity.z).length()
			if speed < 0.6 or b["ivy"]:
				continue
			var p := car.global_transform.affine_inverse() * (b["pos"] as Vector3)
			if absf(p.x) < car.size.x * 0.5 + 0.35 and absf(p.z) < car.size.z * 0.5 + 0.35 and absf(p.y) < 1.5:
				press(b, speed)
				if speed > 2.0:
					var k := exp(-B.BUSH_DRAG * delta)
					car.linear_velocity = Vector3(car.linear_velocity.x * k, car.linear_velocity.y, car.linear_velocity.z * k)


func press(b: Dictionary, speed: float) -> void:
	if not pressed.has(b["i"]):
		var parts: Array = []
		for shape in ["Busch", "Hecke"]:
			parts.append_array(AnprallSystem.instances(_sys.game.world.get_node_or_null("Gruen"), shape, b["pos"]))
		pressed[b["i"]] = {"b": b, "low": 1.0, "t": 0.0, "parts": parts}
		stats["pressed"] += 1
	var e: Dictionary = pressed[b["i"]]
	e["t"] = 0.0
	e["goal"] = B.BUSH_LOW
	if Time.get_ticks_msec() > int(b["rest"]):
		b["rest"] = Time.get_ticks_msec() + 450
		var at: Vector3 = b["pos"] + Vector3(0, 0.6, 0)
		_sys.fx.play("laub", at, clampf(-10.0 + speed, -8.0, 3.0))
		_sys.fx.leaves(at, 0.7, int(clampf(speed * 3.0, 8.0, 36.0)), b["pos"].y, GREEN)
		_sys.tell("bush", b["pos"], Vector3.ZERO, speed, "car")


func tick(delta: float) -> void:
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.5
		_near = _list.filter(func(b: Dictionary) -> bool: return _sys.near(b["pos"], 45.0))
		var me := _sys.eye()
		for b: Dictionary in _near:                    # zu Fuß durchs Gestrüpp
			if Vector2(me.x - b["pos"].x, me.z - b["pos"].z).length() < B.BUSH_REACH and Time.get_ticks_msec() > int(b["rest"]) and _sys.game.current_vehicle == null and (_sys.game.player.velocity as Vector3).length() > 0.8:
				b["rest"] = Time.get_ticks_msec() + 1200
				stats["rustled"] += 1
				_sys.fx.play("laub", b["pos"] + Vector3(0, 0.5, 0), -14.0, 4.0)
	for i: int in pressed.keys():
		var e: Dictionary = pressed[i]
		e["t"] = float(e["t"]) + delta
		var was: float = e["low"]
		if float(e["t"]) < 0.4:
			e["low"] = lerpf(was, B.BUSH_LOW, 1.0 - exp(-16.0 * delta))
		elif was < B.BUSH_BACK:
			e["low"] = minf(B.BUSH_BACK, was + delta * (B.BUSH_BACK - B.BUSH_LOW) / B.BUSH_RISE)
		if absf(float(e["low"]) - was) > 0.0001:
			_pose(e, e["low"])
		elif float(e["t"]) > 90.0 and not _sys.near(e["b"]["pos"], 80.0):        # inzwischen nachgewachsen
			_pose(e, 1.0)
			pressed.erase(i)


func _pose(e: Dictionary, low: float) -> void:
	for p: Array in e["parts"]:
		var xf: Transform3D = p[2]
		var ground := (e["b"]["pos"] as Vector3).y
		(p[0] as MultiMesh).set_instance_transform(p[1], Transform3D(Basis.from_scale(Vector3(1.0 + (1.0 - low) * 0.35, low, 1.0 + (1.0 - low) * 0.35)) * xf.basis, Vector3(xf.origin.x, ground + (xf.origin.y - ground) * low, xf.origin.z)))


func clear() -> void:
	for i: int in pressed:
		_pose(pressed[i], 1.0)
	pressed.clear()
