class_name RideHail
extends Node
## Fahrgäste der Fahrdienste (Auftrag 66, Beschreibung `godot/docs/fahrdienste.md`). Der Verkehr rechnet den Halt (`TrafficVeh.hail_stop`);
## hier wird entschieden, welcher Wagen wo hält, und der Fahrgast geführt: Er wartet am Bordstein, geht zur hinteren rechten Tür, setzt sich
## hinein und zieht die Tür zu, oder er steigt aus und geht als Passant weiter. Halten kann ein Wagen nur, wo zwischen ihm und dem Gehweg
## nichts steht (kein geparktes Auto, kein Mast): Das wird an der Welt gemessen. Fern vom Betrachter fahren die Wagen einfach durch.
## Andere Autos fahren am haltenden Wagen vorbei wie an einem Unfallwagen (`TrafficPursuit.steer_civil`).

const FigureReserve := preload("res://scripts/wanted/figure_reserve.gd")
const B := preload("res://scripts/life/traffic/traffic_balance.gd")
const NEAR := 75.0                        # Halte nur so nah am Betrachter (m)
const UNSEEN := 32.0                      # näher am Betrachter taucht kein Wartender in seinem Blick auf
const RIDES_MAX := 2                      # so viele Halte zugleich
const EVERY := 0.7                        # s zwischen zwei Suchen
const REST := Vector2(35.0, 90.0)         # s Pause eines Wagens zwischen zwei Halten
const AHEAD := 44.0                       # so weit voraus wird ein Platz gesucht (m)
const EDGE := 9.0                         # Abstand zu Kreuzungen (m)
const WALK_MAX := 4.6                     # so weit darf der Bordstein vom Wagen weg sein (m)
const WALK := 1.5
const STRAIGHT := 7.0                     # so lang fährt er am Ende geradeaus, sonst steht er schräg (m)
const KERB_FREE := 0.12                   # so weit bleibt jede Ecke vom Bordstein weg (m)
const PATIENCE := 11.0                    # s bis zur Tür, sonst fährt er ohne den Gast
const TURN := 1.15                        # s: hinsetzen (mit den Beinen draußen), dann hineindrehen
const SWING := 0.6
const STRAY_MIN := 6.0
const FREE_DIST := 45.0

var system: Node
var enabled := true
var rides: Array = []
var strays: Array = []
var stats := {"stops": 0, "in": 0, "out": 0, "missed": 0, "aborted": 0}
var force := ""                           # Prüfungen: "in" oder "out" statt gewürfelt
var force_near := false                   # Prüfungen: überall, auch im Blick

var _t := 0.0
var _next: Dictionary = {}                # Fahrzeug-Kennung -> frühester nächster Halt (Zeit der Simulation)
var _aboard: Dictionary = {}              # Fahrzeug-Kennung -> Fahrgäste
var _serial := 0
var _lat := 0.0


func setup(sys: Node) -> void:
	system = sys
	var args: Dictionary = sys.game.get("args") if sys.game != null and sys.game.get("args") != null else {}
	enabled = String(args.get("passengers", "1")) != "0"
	if enabled:
		FigureReserve.register(system.game, "fahrgast", self, 1, 36000)


func _physics_process(delta: float) -> void:
	if not enabled or system == null or system.sim == null:
		return
	_t -= delta
	if _t <= 0.0:
		_t = EVERY
		_look_for_stop()
	for r: Dictionary in rides.duplicate():
		_tick(r, delta)
	for s: Dictionary in strays.duplicate():
		_tick_stray(s, delta)


# ====================================================================================================== Wer hält wo?

func _look_for_stop() -> void:
	if rides.size() >= RIDES_MAX:
		return
	var sim: TrafficSim = system.sim
	var best: TrafficVeh = null
	var best_d := NEAR + AHEAD
	for v: TrafficVeh in sim.vehicles:
		if v.hail == "" or v.state != "drive" or v.hail_stop >= 0.0 or v.passing or v.em_yield or v.held_up > 0.0 or v.by_player:
			continue
		if not _next.has(v.id):                       # der erste Halt kommt nicht sofort, fest aus dem Samen
			_next[v.id] = sim.time + float(hash([v.seed_value, "halt"]) & 1023) / 1023.0 * REST.x
		if sim.time < float(_next[v.id]) and force == "":
			continue
		var d := v.pos.distance_to(sim.viewer)
		if d < best_d or (force_near and best == null):
			best = v
			best_d = d
	if best != null:
		try_stop(best)


## Sucht voraus einen Platz am Rand und schickt den Wagen dorthin. true = er hält.
func try_stop(v: TrafficVeh) -> bool:
	var sim: TrafficSim = system.sim
	var net: TrafficNet = sim.net
	var lane := v.lane
	if net.is_arc[lane]:
		return false
	var length: float = net.length[lane]
	var side := _wants(v)
	var from := v.stopping_distance() + v.hl + 7.0
	var d := from
	while d < from + AHEAD:
		var s := v.s + d                                 # Wagenmitte beim Halt
		d += 2.5
		if s < EDGE or s > length - EDGE - v.hl:
			continue
		if _in_zone(net, lane, s, v.hl):
			continue
		var p := net.pos_at(lane, s)
		var far := p.distance_to(sim.viewer)
		if not force_near and (far > NEAR or (side == "in" and far < UNSEEN and system.call("_in_view", p))):
			continue
		var spot := _kerb_at(v, lane, s, v.lat + maxf(0.0, minf(s - v.s, B.HAIL_PULL) - STRAIGHT) * B.LAT_SLOPE * 0.6)
		if spot == Vector3.INF:
			continue
		v.hail_stop = v.rs + (s - v.s) + v.hl
		v.hail_lat = _lat
		_next[v.id] = sim.time + lerpf(REST.x, REST.y, float(hash([v.seed_value, int(sim.time)]) & 1023) / 1023.0)
		var ride := {"id": v.id, "veh": v, "kind": side, "phase": "come", "t": 0.0, "ped": null, "spot": spot, "door": null}
		if side == "in":
			ride["ped"] = _waiting(spot, p)
		rides.append(ride)
		stats["stops"] += 1
		return true
	return false


## Sitzt gerade ein Fahrgast im Wagen (Auftrag 67)? Solange er als echte Figur in der Tür zu sehen ist, nein.
func aboard(v: TrafficVeh) -> bool:
	for r: Dictionary in rides:
		if int(r["id"]) == v.id and String(r["kind"]) == "out" and String(r["phase"]) != "come" and (String(r["phase"]) != "open" or float(r["t"]) > 0.85):
			return false
	return int(_aboard.get(v.id, int(hash([v.seed_value, "gast"]) & 1))) > 0


## Der Fahrgast ist nicht mehr da (geflohen, tot).
func lose_guest(v: TrafficVeh) -> void:
	_aboard[v.id] = 0


## Wer geflohen ist, wird aufgeräumt wie ein ausgestiegener Fahrgast.
func adopt(ped: Pedestrian) -> void:
	strays.append({"ped": ped, "t": 0.0})


func _wants(v: TrafficVeh) -> String:
	if force != "":
		return force
	if not _aboard.has(v.id):
		_aboard[v.id] = int(hash([v.seed_value, "gast"]) & 1)
	return "out" if int(_aboard[v.id]) > 0 else "in"


static func _in_zone(net: TrafficNet, lane: int, s: float, hl: float) -> bool:
	for z in net.zones[lane]:
		if s + hl + 2.0 > float(z["s0"]) and s - hl - 2.0 < float(z["s1"]):
			return true
	return false


## Standplatz des Fahrgasts am Bordstein neben der hinteren Tür, oder INF: zu weit weg, oder es steht etwas dazwischen. `reach` = so weit
## nach rechts kommt der Wagen bis dorthin; er soll schon wieder gerade stehen.
func _kerb_at(v: TrafficVeh, lane: int, s: float, reach := INF) -> Vector3:
	var net: TrafficNet = system.sim.net
	var dir := net.dir_at(lane, s)
	var right := TrafficNet.right_of(dir)
	var lat := minf(system.sim.pursuit.lat_range(v, lane, B.HAIL_KERB, false).y, reach)
	var space: PhysicsDirectSpaceState3D = system.get_world_3d().direct_space_state
	lat = _clear_lat(space, v, net.pos_at(lane, s), dir, right, lat)
	if lat < 0.0:
		return Vector3.INF
	_lat = lat
	var door := net.pos_at(lane, s) + right * lat - dir * _door_z(v)
	var base := _y(space, door)
	if base == INF:
		return Vector3.INF
	var x := v.hw + 0.25
	var found := INF
	while x < v.hw + WALK_MAX:
		var y := _y(space, door + right * x)
		if y != INF and y > base + 0.08:
			found = x
			break
		x += 0.15
	if found == INF:
		return Vector3.INF
	var at := door + right * (found + 0.75)
	var y1 := _y(space, at)
	if y1 == INF or absf(y1 - base) > 0.35:
		return Vector3.INF
	# Frei? Ein Streifen in Türbreite von der Wagenseite bis zum Standplatz, gegen Häuser, Autos und Straßenmöbel
	var shape := BoxShape3D.new()
	var len_x := found + 1.0 - v.hw
	shape.size = Vector3(len_x, 1.0, 1.3)
	var mid := door + right * (v.hw + 0.1 + len_x * 0.5)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1 | 4
	q.transform = Transform3D(Basis(Vector3(right.x, 0, right.y), Vector3.UP, Vector3(-dir.x, 0, -dir.y)), Vector3(mid.x, base + 0.14 + 0.62, mid.y))
	for hit: Dictionary in space.intersect_shape(q, 4):
		if not ("veh" in hit["collider"]):
			return Vector3.INF
	return Vector3(at.x, y1 + 0.02, at.y)


## Wie weit rechts der Wagen dort stehen kann, ohne mit einer Ecke auf den Bordstein zu geraten (in Kurven weniger als an der Wagenmitte), oder -1.
func _clear_lat(space: PhysicsDirectSpaceState3D, v: TrafficVeh, mid: Vector2, dir: Vector2, right: Vector2, most: float) -> float:
	var base := _y(space, mid)
	var lat := most
	while lat >= 0.0:
		var free := true
		for k: float in [1.0, 0.5, 0.0, -0.5, -1.0]:
			var y := _y(space, mid + dir * v.hl * k + right * (lat + v.hw + KERB_FREE))
			if y == INF or y > base + 0.07:
				free = false
				break
		if free:
			return lat
		lat -= 0.12
	return -1.0


func _y(space: PhysicsDirectSpaceState3D, p: Vector2) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 2.2, p.y), Vector3(p.x, -1.0, p.y), 1))
	return float(hit["position"].y) if not hit.is_empty() else INF


static func _door_z(v: TrafficVeh) -> float:
	var s := CarDoor.span(v.model)
	return (float(s["z0"]) + float(s["z1"])) * 0.5 + 0.1


# ====================================================================================================== Der Fahrgast

func _waiting(at: Vector3, road: Vector2) -> Pedestrian:
	_serial += 1
	var ped := FigureReserve.civilian(system.game, "fahrgast", self, 36000 + _serial, at)
	ped.name = "Fahrgast%d" % _serial
	_face(ped, Vector2(road.x - at.x, road.y - at.z))
	ped.begin_act("phone")
	return ped


static func _face(ped: Pedestrian, dir: Vector2) -> void:
	var yaw := atan2(dir.x, dir.y)
	ped.look_yaw = yaw
	ped.stand_yaw = yaw
	if ped.model != null:
		ped.model.rotation.y = yaw - ped.rotation.y


## Punkt neben der offenen Tür; `out` = Abstand von der Wagenseite, `back` = hinter der Türmitte.
func _beside(v: TrafficVeh, out: float, back := 0.12) -> Vector3:
	var p := v.pos - v.dir * (_door_z(v) + back) + TrafficNet.right_of(v.dir) * (v.hw + out)
	var y := _y(system.get_world_3d().direct_space_state, p)
	return Vector3(p.x, (y if y != INF else 0.0) + 0.02, p.y)


func _gone(v: TrafficVeh) -> bool:
	return v.state == "wreck" or not system.sim.vehicles.has(v)


static func _upset(ped: Pedestrian) -> bool:
	return ped.dead or ped.knocked_out or ped.state in [Pedestrian.State.RAGDOLL, Pedestrian.State.GETUP, Pedestrian.State.KO, Pedestrian.State.STAGGER,
			Pedestrian.State.DEAD, Pedestrian.State.FLEE, Pedestrian.State.THREAT, Pedestrian.State.FIGHT, Pedestrian.State.AIM]


func _tick(r: Dictionary, delta: float) -> void:
	r["t"] = float(r["t"]) + delta
	var v: TrafficVeh = r["veh"]
	var ped: Pedestrian = r["ped"] if is_instance_valid(r["ped"]) else null
	var phase := String(r["phase"])
	if _gone(v) or (ped != null and _upset(ped)) or (ped == null and r["ped"] != null):
		_abort(r, ped)
		return
	if phase == "come":
		if v.state == "dwell":
			v.pax_hold = true
			_go(r, "walk" if r["kind"] == "in" else "open")
			if r["kind"] == "in":
				ped.walk_path(PackedVector3Array([_beside(v, 0.95), _beside(v, 0.55)]), WALK)
				_open_door(r, v)
			else:
				_open_door(r, v)
		elif v.hail_stop < 0.0 or float(r["t"]) > 40.0:
			v.hail_stop = -1.0
			v.hazard = false
			stats["missed"] += 1
			_abort(r, ped)
		return
	if v.state != "dwell":                                     # er fährt schon: wer noch draußen steht, bleibt
		_abort(r, ped)
		return
	var t := float(r["t"])
	match phase:
		"walk":
			var goal := _beside(v, 0.55)
			var dist := Vector2(ped.global_position.x - goal.x, ped.global_position.z - goal.z).length()
			if dist < 0.6 or (ped.state != Pedestrian.State.ORDER and dist < 1.3):
				_sit_down(ped, v)
				r["seat"] = ped.sit_to
				_go(r, "sit")
			elif t > PATIENCE:
				stats["missed"] += 1
				v.dwell = minf(v.dwell, 1.2)
				_abort(r, ped)
			elif ped.state != Pedestrian.State.ORDER:
				ped.walk_path(PackedVector3Array([goal]), WALK)
		"sit":
			if t > TURN:                                         # Beine hinein: nach vorn drehen und weiter in den Wagen
				var k := clampf((t - TURN) / SWING, 0.0, 1.0)
				ped.seat["face"] = _yaw(TrafficNet.right_of(v.dir).lerp(v.dir, k))
				ped.sit_to = (r["seat"] as Vector3) - _flat(TrafficNet.right_of(v.dir)) * 0.3 * k
				if k >= 1.0:
					_aboard[v.id] = 1
					stats["in"] += 1
					ped.queue_free()
					r["ped"] = null
					_shut_door(r, v)
					_go(r, "shut")
		"open":
			if t > 0.9:
				var out := _seated(v)
				r["ped"] = out
				r["seat"] = out.sit_to
				_go(r, "turn")
		"turn":
			var k := clampf(t / SWING, 0.0, 1.0)
			ped.seat["face"] = _yaw(v.dir.lerp(TrafficNet.right_of(v.dir), k))
			ped.sit_to = (r["seat"] as Vector3) + _flat(TrafficNet.right_of(v.dir)) * 0.3 * k
			if t > SWING + 0.15:
				ped.sit_out = _beside(v, 0.6)
				ped.act_time = 0.0
				_go(r, "stand")
		"stand":
			if ped.state != Pedestrian.State.SIT:
				_aboard[v.id] = 0
				stats["out"] += 1
				var spot: Vector3 = r["spot"]
				ped.walk_path(PackedVector3Array([_beside(v, 1.0, 0.5), spot, spot + _flat(v.dir) * (4.0 if _serial % 2 == 0 else -4.0)]), WALK)
				strays.append({"ped": ped, "t": 0.0})
				r["ped"] = null
				_go(r, "leave")
			elif t > 4.0:
				_abort(r, ped)
		"leave":
			if t > 1.0:
				_shut_door(r, v)
				_go(r, "shut")
		"shut":
			if t > CarDoor.TIME + 0.5:
				_finish(r)


static func _go(r: Dictionary, phase: String) -> void:
	r["phase"] = phase
	r["t"] = 0.0


static func _flat(d: Vector2) -> Vector3:
	return Vector3(d.x, 0, d.y)


static func _yaw(d: Vector2) -> float:
	return atan2(d.x, d.y)


## Die Rückbank als Sitzplatz (dieselbe Mechanik wie eine Parkbank): Blick nach außen, Hüfte über dem Polster.
func _seat_of(v: TrafficVeh) -> Dictionary:
	var right := TrafficNet.right_of(v.dir)
	var p := v.pos - v.dir * _door_z(v) + right * (v.hw - 0.38)
	return {"front": _flat(right), "pos": Vector3(p.x, 0.5, p.y), "face": _yaw(right), "taken": true}


func _sit_down(ped: Pedestrian, v: TrafficVeh) -> void:
	ped.call("_clear_act")
	ped.seat = _seat_of(v)
	ped.call("_begin_sit")
	ped.act_time = 99.0
	SeatGhost.add(ped, v)                                     # auch durch Tür und Scheibe treffbar (Auftrag 67)


## Jemand sitzt schon im Wagen und will hinaus.
func _seated(v: TrafficVeh) -> Pedestrian:
	_serial += 1
	var ped := FigureReserve.civilian(system.game, "fahrgast", self, 36000 + _serial, _beside(v, 0.6))
	ped.name = "Fahrgast%d" % _serial
	_sit_down(ped, v)
	ped.sit_to -= _flat(TrafficNet.right_of(v.dir)) * 0.3
	ped.global_position = ped.sit_to
	ped.sit_stage = 1
	ped.seat["face"] = _yaw(v.dir)
	_face(ped, v.dir)
	PedAnim.playback(ped.anim_tree).start(&"Sit")
	return ped


# ====================================================================================================== Tür, Ende

func _open_door(r: Dictionary, v: TrafficVeh) -> void:
	if v.node == null or not is_instance_valid(v.node):
		return
	var d := CarDoor.new()
	v.node.add_child(d)
	d.setup(v.model, HailBrand.material(v.hail, v.model))
	d.target = 1.0
	r["door"] = d
	_sound("car_door_open", d.global_position)


func _shut_door(r: Dictionary, _v: TrafficVeh) -> void:
	if is_instance_valid(r["door"]):
		(r["door"] as CarDoor).target = 0.0
		_sound("car_door_shut", (r["door"] as Node3D).global_position)


func _sound(name_: String, at: Vector3) -> void:
	var feel: Node = system.game.systems.get("feel") if system.game.get("systems") != null else null
	if feel == null or not Sfx.enabled:
		return
	var s: AudioStream = feel.call("stream", name_)
	if s == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = "Effects"
	p.unit_size = 6.0
	p.max_distance = 45.0
	add_child(p)
	p.global_position = at + Vector3(0, 0.9, 0)
	p.finished.connect(p.queue_free)
	p.play()


func _finish(r: Dictionary) -> void:
	var v: TrafficVeh = r["veh"]
	v.pax_hold = false
	v.dwell = minf(v.dwell, 0.8)
	if is_instance_valid(r["door"]):
		(r["door"] as Node).queue_free()
	rides.erase(r)


## Der Wagen ist weg (geklaut, Unfall) oder der Gast hat anderes im Sinn: Er bleibt als gewöhnlicher Passant, niemand wird festgehalten.
func _abort(r: Dictionary, ped: Pedestrian) -> void:
	stats["aborted"] += 1
	if ped != null:
		if ped.state == Pedestrian.State.SIT:
			ped.call("_leave_seat_now")
			ped.global_position = r["spot"]
		if not _upset(ped):
			ped.state = Pedestrian.State.PAUSE
			ped.pause_time = 1.0
			strays.append({"ped": ped, "t": 0.0})
	_finish(r)


## Wer ausgestiegen ist, läuft als Passant weiter und verschwindet erst, wenn niemand hinsieht.
func _tick_stray(s: Dictionary, delta: float) -> void:
	if not is_instance_valid(s["ped"]):
		strays.erase(s)
		return
	var ped: Pedestrian = s["ped"]
	s["t"] = float(s["t"]) + delta
	if ped.dead or ped.knocked_out:
		strays.erase(s)                                        # gehört jetzt anderen Systemen
		return
	if ped.state == Pedestrian.State.STAND and float(s["t"]) > 2.0:
		ped.state = Pedestrian.State.PAUSE
		ped.pause_time = 1.0
	var cam := get_viewport().get_camera_3d()
	var p := ped.global_position
	var unseen: bool = cam == null or cam.global_position.distance_to(p) > FREE_DIST or not cam.is_position_in_frustum(p + Vector3.UP)
	if float(s["t"]) > STRAY_MIN and unseen and not _upset(ped):
		strays.erase(s)
		ped.queue_free()
