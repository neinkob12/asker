extends Node
## Festes bleibt fest, aber man sieht es ihm an: Putz platzt ab, Ziegel liegen frei, Blech bekommt eine Delle, und wer an der Wand entlangschrammt, lässt
## Kratzer und seinen Lack daran. Gelesen werden die Berührungen, die die Physik für jedes `Vehicle` ohnehin meldet.

const B := preload("res://scripts/anprall/anprall_balance.gd")

var stats := {"hits": 0, "holes": 0, "slides": 0, "fixed": 0}
var _sys: AnprallSystem
var _state := {}                         # Auto → {v: Tempo davor, rest: Sperre, slide: {…}}
var _grind: AudioStreamPlayer3D
var _loud := 0.0
var _n := 0


func setup(sys: AnprallSystem) -> void:
	_sys = sys
	_grind = AudioStreamPlayer3D.new()
	_grind.stream = load("res://assets/audio/anprall/schleifen_0.wav")
	if _grind.stream is AudioStreamWAV:
		_grind.stream = (_grind.stream as AudioStreamWAV).duplicate()
		(_grind.stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(_grind.stream as AudioStreamWAV).loop_end = int((_grind.stream as AudioStreamWAV).get_length() * (_grind.stream as AudioStreamWAV).mix_rate)
	_grind.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	_grind.unit_size = 7.0
	add_child(_grind)


func step(delta: float, cars: Array) -> void:
	var seen := {}
	_loud = maxf(0.0, _loud - delta * 5.0)
	for car: Vehicle in cars:
		var id := car.get_instance_id()
		seen[id] = true
		if not _state.has(id):
			_state[id] = {"v": Vector3.ZERO, "rest": 0.0, "slide": {}}
		var s: Dictionary = _state[id]
		s["rest"] = maxf(0.0, float(s["rest"]) - delta)
		var before: Vector3 = s["v"]
		s["v"] = car.linear_velocity
		if car.sleeping or maxf(before.length(), car.linear_velocity.length()) < 1.0:
			continue
		var state := PhysicsServer3D.body_get_direct_state(car.get_rid())
		var touching := false
		for i in state.get_contact_count():
			var n := state.get_contact_local_normal(i)
			var body := state.get_contact_collider_object(i) as Node3D
			if absf(n.y) > 0.5 or not body is StaticBody3D or not _is_wall(body as StaticBody3D):
				continue
			n = Vector3(n.x, 0, n.z).normalized()
			var at := state.get_contact_collider_position(i)
			touching = true
			var into := maxf(-before.dot(n), -car.linear_velocity.dot(n))
			if into >= B.WALL_MARK and float(s["rest"]) <= 0.0:
				s["rest"] = 0.5
				hit(at, n, before, into, _surface(state, i, body, at, n), car)
			_slide(s, at, n, before, car, delta)
			break
		if not touching:
			s["slide"] = {}
	for id: int in _state.keys():
		if not seen.has(id):
			_state.erase(id)


## Wände sind alles Feste, was weder Baum noch Mast noch geparktes Auto ist.
static func _is_wall(body: StaticBody3D) -> bool:
	if body.has_meta("parked_car") or body.collision_layer & 1 == 0:
		return false
	var home := String(body.get_parent().name) if body.get_parent() != null else ""
	return not home in ["Staemme", "PropColliders", "Masten", "World"] or String(body.name).begins_with("Zelle") and home == "World"


static func _surface(state: PhysicsDirectBodyState3D, i: int, body: Node, at: Vector3, n: Vector3) -> String:
	return ShotSurface.of({"collider": body, "position": at, "normal": n, "shape": state.get_contact_collider_shape(i)})


## Aufprall mit `into` m/s senkrecht zur Wand
func hit(at: Vector3, n: Vector3, vel: Vector3, into: float, surface: String, car: Vehicle = null) -> void:
	_n += 1
	stats["hits"] += 1
	var look := B.mark_of(surface, into, _n)
	var along := n.cross(Vector3.UP)
	var spot := Vector3(at.x, _floor(at) + clampf(at.y - _floor(at), 0.42, 0.52), at.z)
	var made: Array = []
	if look[0] != "":
		if look[0] == "ziegel":
			stats["holes"] += 1
		made.append(_sys.fx.mark(look[0], spot, n, along, Vector2(float(look[1]), minf(float(look[1]), 0.95))))
		if car != null and into > 4.5:
			made.append(_sys.fx.mark("lack", spot + Vector3(0, 0.05, 0), n, along, Vector2(float(look[1]) * 1.3, 0.35), _paint(car), 1.0))
	if surface == "stone":
		_sys.fx.play("mauer", spot, clampf(-10.0 + into, -8.0, 4.0))
	if GunFx.current != null:
		var heavy := clampf(into / 9.0, 0.5, 1.6)
		for i in clampi(int(into * 0.5), 2, 7):
			GunFx.current.impact(surface, spot + along * randf_range(-0.6, 0.6) + Vector3(0, randf_range(-0.2, 0.4), 0), n, -n, heavy, false)
		if surface == "stone" and into > 6.0:            # Staubwolke, die einen Moment stehen bleibt
			for i in 5:
				GunFx.current.puff(spot + along * randf_range(-0.8, 0.8), n * randf_range(0.4, 1.6) + Vector3(0, 0.3, 0), 0.4, 1.8 + into * 0.08, randf_range(1.2, 2.2), Color(0.72, 0.69, 0.63, 0.4))
	_sys.tell("wall", spot, vel, into, "car")
	if into >= B.WALL_CASE and not made.is_empty():
		var ids := made.map(func(d: Decal) -> int: return d.get_instance_id())
		var size := Vector2(float(look[1]) * 1.1, minf(float(look[1]), 1.0))
		_sys.report("wall", spot + n * 0.6, func() -> void: _patch(ids, spot, n, along, size, surface))


## Am nächsten Morgen: Der Schaden ist weg, die Stelle ist frisch verputzt und etwas heller als die Wand.
func _patch(ids: Array, at: Vector3, n: Vector3, along: Vector3, size: Vector2, surface: String) -> void:
	for id: int in ids:
		var d := instance_from_id(id) as Decal
		if d != null:
			_sys.fx.drop(d)
	stats["fixed"] += 1
	if surface == "stone":
		_sys.fx.mark("flicken", at, n, along, size, Color(0.62, 0.6, 0.56, 0.92))


func _slide(s: Dictionary, at: Vector3, n: Vector3, vel: Vector3, car: Vehicle, delta: float) -> void:
	var t := vel - n * vel.dot(n)
	t.y = 0.0
	if t.length() < B.SLIDE_MIN:
		return
	_loud = minf(1.0, _loud + delta * 14.0)
	_grind.global_position = at
	_grind.pitch_scale = clampf(0.75 + t.length() * 0.025, 0.75, 1.35)
	var sl: Dictionary = s["slide"]
	if not sl.is_empty() and ((sl["n"] as Vector3).dot(n) < 0.94 or not is_instance_valid(sl["a"]) or not is_instance_valid(sl["b"]) or absf((at - sl["from"]).dot(n)) > 0.3):
		sl = {}
	if sl.is_empty():
		stats["slides"] += 1
		var h := maxf(at.y, _floor(at) + 0.55)
		var first := Vector3(at.x, h, at.z)
		sl = {"n": n, "from": first, "a": _sys.fx.mark("kratzer", first, n, t, Vector2(0.4, 0.5)), "b": _sys.fx.mark("lack", first, n, t, Vector2(0.4, 0.34), _paint(car), 1.0), "spark": 0.0}
	var from: Vector3 = sl["from"]
	var way := (at - from).dot(t.normalized())
	var long := maxf(0.4, absf(way) + 0.5)
	var mid := from + t.normalized() * way * 0.5
	AnprallFx.place(sl["a"], mid, n, t, Vector2(long, 0.5))
	AnprallFx.place(sl["b"], mid + Vector3(0, 0.06, 0), n, t, Vector2(long, 0.34))
	sl["spark"] = float(sl["spark"]) - delta
	if float(sl["spark"]) <= 0.0 and t.length() > 6.0:
		sl["spark"] = 0.09
		var w := _sys.wreck_fx()
		if w != null:
			w.sparks(at, -t.normalized() + n * 0.4, clampf(t.length() / 12.0, 0.5, 1.3))
	s["slide"] = sl if long < B.SLIDE_LONG else {}


static func _paint(car: Vehicle) -> Color:
	var c := car.paint_color
	return Color(c.r, c.g, c.b, 0.9)


func _floor(at: Vector3) -> float:
	var w := _sys.wreck_fx()
	return w.floor_under(at, at.y) if w != null else 0.0


func tick(_delta: float) -> void:
	if _loud > 0.02 and Sfx.enabled:
		if not _grind.playing:
			_grind.play()
		_grind.volume_db = linear_to_db(_loud) - 4.0
	elif _grind.playing:
		_grind.stop()


func clear() -> void:
	_state.clear()
	_loud = 0.0
	_grind.stop()
