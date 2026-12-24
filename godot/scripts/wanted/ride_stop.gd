extends Node
## Polizei gegen Fahrgast (Auftrag 63): Der Gesuchte sitzt in Bus oder Bahn. Vorher liefen die Beamten auf den Wagen zu, stellten sich
## davor und zielten, der Bus stand minutenlang; kamen sie nah genug, gab es eine Festnahme durch die Wagenwand. Jetzt gibt es zwei Fälle:
##
##  * **Sie wissen es** (Einsteigen gesehen oder durch die Scheibe erkannt): Der Bus hält an der nächsten geraden Stelle, die Bahn am
##    nächsten Bahnsteig, die Türen gehen auf, zwei Beamte steigen durch eine Tür ein und führen den Spieler hinaus. Durch die andere
##    Tür kann er fliehen.
##  * **Sie wissen es nicht**: Sie suchen dort, wo er zuletzt gesehen wurde, und machen dem Wagen Platz.
##
## Beamte im Wagen sind dieselben Figuren wie draußen; solange sie drin sind, ruht ihre Physik, und dieses System setzt sie in den
## Koordinaten des Gangs (`transit_vehicle.gd`). Beschreibung: docs/fahndung.md, Abschnitt „Im Bus und in der Bahn“.

const B := preload("res://scripts/wanted/wanted_balance.gd")

const TRAM_LEAD := 4.6                     # wie tram_balance.gd DOOR_CLOSE_LEAD

var w: Node                                # wanted_system.gd
var ride: Node = null
var knows := false                         # sie wissen, in welchem Wagen er sitzt
var phase := ""                            # "" nichts, "stop" anhalten lassen, "board" Beamte steigen ein, "lead" sie führen ihn hinaus, "off" sie steigen aus
var stats := {"stops": 0, "boarded": 0, "caught": 0, "fled": 0, "given_up": 0, "cars_moved": 0, "peeked": 0}

var _clock := 0.0
var _seen_at := -99.0                      # wann ihn draußen zuletzt jemand gesehen hat
var _peek := 0.0
var _peek_t := 0.0
var _force_at := -99.0                     # wann zuletzt Beamte in der Nähe waren
var _retry_at := 0.0
var _phase_at := 0.0
var _op_at := 0.0
var _v: Node3D = null                      # der Wagen des Einsatzes (transit_vehicle.gd)
var _door := 0                             # durch diese Tür steigen sie ein
var _cops: Array = []                      # {ped, id, mode: "walk" | "in" | "out", lp, yaw, path, t}
var _grab := 0.0
var _said := false
var _lead_out := -1.0
var _still := 0.0
var _was_aboard := false


func setup(wanted: Node) -> void:
	w = wanted
	process_priority = 62                   # nach dem Mitfahren (60): erst steht der Wagen, dann die Leute darin
	process_physics_priority = 62
	Events.on("transit_boarded", _on_boarded)
	GameState.arrested.connect(func(_g: int, _m: float) -> void:
		if phase == "lead":
			_lead_out = INF                      # festgenommen (von hier oder draußen von der Streife): nicht ein zweites Mal
			stats["caught"] += 1)


func _exit_tree() -> void:
	Events.off("transit_boarded", _on_boarded)


# ------------------------------------------------------------------------------------------------ Auskunft für die Streife (`patrol.gd`)

## Der Spieler ist an Bord: Festnahme, Schüsse und Sichtlinie der Streife ruhen, die Aufträge kommen von hier.
func active() -> bool:
	return _ride() != null and ride.vehicle != null and is_instance_valid(ride.vehicle)


func seen() -> bool:
	return knows and _clock - _force_at < 2.0


## Wohin die Verfolgung geht: zum Wagen, wenn sie es wissen, sonst zum letzten bekannten Ort.
func chase_point() -> Vector3:
	if not knows:
		return w.last_known
	return _stop_place()


## Auftrag für einen Beamten, solange der Spieler an Bord ist.
func order(o: Pedestrian) -> void:
	for c in _cops:
		if c["id"] == o.get_instance_id():
			return
	var patrol: Patrol = w._patrol()
	var v: Node3D = ride.vehicle
	var q: Vector3 = v.to_lane(o.global_position, v.phys)
	var hw := float(v.lay["hw"])
	if _in_way(v, q, 0.35):
		# von der Fahrbahn, quer zum Wagen, auf die Seite, auf der er steht
		var side := 1.0 if q.x >= 0.0 else -1.0
		var out: Vector3 = v.frame_at(0.0, v.phys) * Vector3(side * (hw + 4.0), 0.0, q.z)
		_send(o, NavPoints.closest(patrol.nav_map, out), 3.6)
		return
	var i: int = patrol.all_cops().find(o)
	var at := Vector3.ZERO
	if knows and q.length() < B.RIDE_FORCE_RANGE + 15.0:
		# neben den Türen, nie davor oder dahinter
		var doors: Array = v.lay["doors"]
		var z := float(doors[i % doors.size()]) + (1.5 if i % 2 == 0 else -1.5)
		at = v.to_world(Vector3(float(v.door_side) * (hw + 2.4 + 0.9 * floorf(float(i) / doors.size())), 0.0, z), v.phys)
		at = NavPoints.closest_any(patrol.nav_map, at)
	elif knows:
		at = NavPoints.closest_any(patrol.nav_map, _stop_place())
	else:
		# Suche: im Kreis um den letzten bekannten Ort, jeder an seinem Platz auf dem Gehweg
		var a := float(i) * 2.4 + floorf(_clock / 9.0) * 0.9
		at = NavPoints.closest(patrol.nav_map, w.last_known + Vector3(cos(a), 0.0, sin(a)) * (4.0 + 1.5 * float(i % 4)))
	if Vector2(o.global_position.x - at.x, o.global_position.z - at.z).length() < 1.3:
		if o.state != Pedestrian.State.STAND:
			o.stand_still(false)
		if knows:
			o.look_yaw = o.yaw_to(v.to_world(Vector3(0.0, 0.0, float(v.lay["len"]) * 0.5), v.phys))
			o.stand_yaw = o.look_yaw
		return
	_send(o, at, Balance.COP_CHASE_SPEED if knows else Balance.COP_PATROL_SPEED * 2.0)


func _send(o: Pedestrian, at: Vector3, speed: float) -> void:
	o.go_to(at, speed)


## Liegt der Punkt `q` (Gang-Koordinaten) im Fahrschlauch vor dem Wagen?
func _in_way(v: Node3D, q: Vector3, half: float) -> bool:
	return q.z < 0.4 and q.z > -B.RIDE_KEEP_CLEAR and absf(q.x) < float(v.lay["hw"]) + half + 1.0


# ------------------------------------------------------------------------------------------------ Wissen sie es?

func _ride() -> Node:
	if ride == null or not is_instance_valid(ride):
		var systems: Dictionary = w.game.get("systems") if w.game.get("systems") != null else {}
		ride = systems.get("transit")
	return ride


func _wanted() -> bool:
	var patrol: Patrol = w._patrol()
	return patrol != null and patrol.enabled and (w.level > 0 or patrol.chasing)


func _on_boarded(_d: Dictionary) -> void:
	knows = false
	_peek = 0.0
	_still = 0.0
	if not _wanted():
		return
	knows = _clock - _seen_at <= B.RIDE_SEEN_BEFORE
	if knows:
		_force_at = _clock
		GameState.toast.emit("Sie haben gesehen, wo du eingestiegen bist.", "warn")
	else:
		GameState.toast.emit("Niemand hat gesehen, wo du eingestiegen bist.", "good")


## Ein Beamter neben dem Wagen erkennt ihn durch die Scheibe.
func _tick_peek(delta: float) -> void:
	_peek_t -= delta
	if _peek_t > 0.0:
		return
	_peek_t = 0.25
	var patrol: Patrol = w._patrol()
	var p: Vector3 = w._player_pos()
	var got := false
	for o in patrol.all_cops():
		if not patrol._active(o) or w._flat(o.global_position, p) > B.RIDE_PEEK_RANGE:
			continue
		var to := Vector3(p.x - o.global_position.x, 0.0, p.z - o.global_position.z)
		if to.length() > 1.5 and patrol._facing(o).angle_to(to) > deg_to_rad(Balance.COP_VIEW_ANGLE):
			continue
		var ray := PhysicsRayQueryParameters3D.create(o.global_position + Vector3(0, Balance.COP_EYE_HEIGHT, 0), p + Vector3(0, 1.3, 0), 1)
		if patrol.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			got = true
			break
	_peek = _peek + 0.25 if got else maxf(_peek - 0.1, 0.0)
	if _peek >= B.RIDE_PEEK_TIME:
		stats["peeked"] += 1
		_learn("Ein Beamter hat dich im Wagen erkannt.")


func _learn(text: String) -> void:
	knows = true
	_force_at = _clock
	GameState.toast.emit(text, "warn")
	if GameState.attention < Balance.ATTENTION_SEEN_CHASE:
		GameState.set_attention(Balance.ATTENTION_SEEN_CHASE)


## Beamte auf den Beinen oder ein angekommener Wagen in der Nähe?
func _force_near() -> bool:
	var patrol: Patrol = w._patrol()
	var p: Vector3 = w._player_pos()
	for o in patrol.all_cops():
		if patrol._active(o) and w._flat(o.global_position, p) < B.RIDE_FORCE_RANGE:
			return true
	for u in w.units:
		var v: TrafficVeh = u["veh"]
		if v != null and String(u["role"]) == "patrol" and String(u["state"]) in ["going", "arrived"] and v.pos.distance_to(Vector2(p.x, p.z)) < B.RIDE_FORCE_RANGE:
			return true
	return false


# ------------------------------------------------------------------------------------------------ Ablauf

func _physics_process(delta: float) -> void:
	if w == null or not w.enabled:
		return
	_clock += delta
	var patrol: Patrol = w._patrol()
	if patrol == null:
		return
	var aboard := active()
	if not aboard:
		if patrol.last_seen and _wanted():
			_seen_at = _clock
		if _was_aboard:
			_was_aboard = false
			_left_vehicle()
	else:
		_was_aboard = true
	if phase != "":
		_tick_op(delta)
	if not aboard or not _wanted():
		if phase == "" or not aboard:
			knows = knows and phase != ""
		return
	if not knows:
		_tick_peek(delta)
	elif _force_near():
		_force_at = _clock
		w.last_known = _stop_place()
	elif _clock - _force_at > B.RIDE_FORGET and phase == "":
		knows = false
		GameState.toast.emit("Sie haben den Wagen verloren.", "good")
	else:
		w.last_known = _stop_place()
	# Im eigenen, geklauten Bus gibt es niemanden, der für die Polizei anhält (`vehicle` leer, Auftrag 67)
	if knows and phase == "" and ride.vehicle.vehicle != null and _clock >= _retry_at and _clock - _force_at < 0.5:
		_begin()
	_tick_blocked(delta)


## Die Haltestelle der Bahn (dort warten sie) oder der Bus selbst.
func _stop_place() -> Vector3:
	if ride.vehicle.kind == "tram":
		var p: Vector3 = ride.save_point()
		if p != Vector3.INF:
			return p
	return ride.vehicle.to_world(Vector3(float(ride.vehicle.door_side) * 3.5, 0.0, float(ride.vehicle.lay["len"]) * 0.5), ride.vehicle.phys)


func _set_phase(p: String) -> void:
	phase = p
	_phase_at = _clock


func _begin() -> void:
	_v = ride.vehicle
	_grab = 0.0
	_said = false
	_lead_out = -1.0
	_op_at = _clock
	_set_phase("stop")


func _held() -> bool:
	var veh: Object = _v.vehicle
	return _v.door > 0.9 and (veh.state in ["dwell", "wreck"] or bool(veh.get("hand")) and _v.speed < 0.1)       # oder nach einer Notbremsung, "wreck": herrenloser Bus (Auftrag 67)


## Hält den Wagen an und offen. Der Bus bekommt einen Halt außer der Reihe, die Bahn bleibt am Bahnsteig stehen.
func _hold_open() -> void:
	var veh: Object = _v.vehicle
	if _v.kind == "bus":
		if veh.state == "drive":
			veh.stop_order = true
		elif veh.state == "dwell" and veh.dwell < 4.0:
			veh.dwell_total += 4.0 - veh.dwell
			veh.dwell = 4.0
	elif veh.hand:
		if veh.v < 0.05:
			veh.want_doors = true                # steht nach einer Notbremsung oder mit dem Spieler am Steuer: Sie öffnen die Türen von außen
	elif veh.state == "dwell" and veh.dwell_t < veh.dwell - TRAM_LEAD:
		veh.dwell = maxf(veh.dwell, veh.dwell_t + TRAM_LEAD + 2.0)


func _tick_op(delta: float) -> void:
	if _v == null or not is_instance_valid(_v) or _v.vehicle == null:
		_end()
		return
	if w.game.get("hud") != null and w.game.hud.fade_rect.color.a > 0.9 and phase in ["lead", "off"]:
		_end()                                  # Schwarzblende der Festnahme: alle Beamten wieder als normale Figuren
		return
	if not _wanted() and phase in ["stop", "board"]:
		_leave_vehicle()
	match phase:
		"stop":
			_hold_open()
			if _held():
				stats["stops"] += 1
				GameState.toast.emit("Polizeikontrolle: Der Wagen bleibt stehen.", "warn")
				_op_at = _clock
				_set_phase("board")
			elif _clock - _phase_at > 70.0:
				_give_up()
		"board":
			_hold_open()
			_pick_cops()
			_tick_grab(delta)
			var inside := false
			for c in _cops:
				inside = inside or c["mode"] == "in"
			var wait: float = B.RIDE_BOARD_WAIT_TRAM if _v.kind == "tram" else B.RIDE_BOARD_WAIT
			if (not inside and _clock - _phase_at > wait) or _clock - _op_at > B.RIDE_OP_MAX:
				_give_up()
		"lead":
			_hold_open()
			if _lead_out < 0.0 and ride.vehicle == null:
				_lead_out = _clock
			if _lead_out >= 0.0 and _clock - _lead_out > 0.35:
				w.game.player.input_enabled = true     # die Festnahme sperrt die Eingabe selbst
				var patrol: Patrol = w._patrol()
				patrol.stand_by()
				patrol.arrest_pending = true
				GameState.arrest()
			elif _clock - _phase_at > 12.0 and _lead_out != INF:
				w.game.player.input_enabled = true
				_end()
		"off":
			if not _cops.is_empty() and _clock - _phase_at < 9.0:
				_hold_open()
			else:
				_end()
	_tick_cops(delta)


## Der Spieler ist nicht mehr im Wagen: Er ist durch eine andere Tür hinaus (oder jemand hat ihn versetzt).
func _left_vehicle() -> void:
	_peek = 0.0
	if phase == "lead":
		return
	knows = false
	if phase == "board":
		stats["fled"] += 1
	if phase != "":
		_leave_vehicle()


func _give_up() -> void:
	stats["given_up"] += 1
	_retry_at = _clock + B.RIDE_RETRY
	_leave_vehicle()


## Die Beamten steigen wieder aus, der Wagen fährt weiter.
func _leave_vehicle() -> void:
	if _v != null and is_instance_valid(_v) and _v.kind == "bus" and _v.vehicle != null:
		_v.vehicle.stop_order = false
	for c in _cops.duplicate():
		if c["mode"] == "walk":
			_drop(c)
		elif c["mode"] == "in":
			_send_out(c)
	_set_phase("off")


func _send_out(c: Dictionary) -> void:
	c["mode"] = "out"
	var z := float(_v.lay["doors"][_door])
	c["path"] = [Vector3(0.0, 0.0, z), Vector3(float(_v.door_side) * (float(_v.lay["hw"]) + 0.95), 0.0, z)]


## Alles beenden (Neues Spiel, Laden, Festnahme): Die Beamten sind wieder normale Figuren.
func stop() -> void:
	_end()
	_retry_at = 0.0
	_seen_at = -99.0
	_force_at = -99.0


func _end() -> void:
	if _v != null and is_instance_valid(_v) and _v.kind == "bus" and _v.vehicle != null:
		_v.vehicle.stop_order = false
	for c in _cops.duplicate():
		_drop(c)
	_cops.clear()
	_v = null
	phase = ""
	knows = false


# ------------------------------------------------------------------------------------------------ Die beiden Beamten

func _pick_cops() -> void:
	if _cops.size() >= 2:
		return
	var patrol: Patrol = w._patrol()
	var hw := float(_v.lay["hw"])
	var best: Pedestrian = null
	var best_d := B.RIDE_FORCE_RANGE
	for o in patrol.all_cops():
		if not patrol._active(o) or _cops.any(func(c: Dictionary) -> bool: return c["id"] == o.get_instance_id()):
			continue
		var d: float = _v.distance_to_point(o.global_position)
		if d < best_d:
			best_d = d
			best = o
	if best == null:
		return
	if _cops.is_empty():
		# die Tür, die ihnen am nächsten ist; bei Gleichstand nicht die, an der er steht
		var q: Vector3 = _v.to_lane(best.global_position, _v.phys)
		var bd := INF
		for k in _v.lay["doors"].size():
			var z := float(_v.lay["doors"][k])
			var cost := absf(z - q.z) + (4.0 if absf(z - ride.lp.z) < 1.5 else 0.0)
			if cost < bd:
				bd = cost
				_door = k
	best.set_meta("keep_live", true)
	_cops.append({"ped": best, "id": best.get_instance_id(), "mode": "walk", "lp": Vector3.ZERO, "yaw": 0.0, "path": [], "t": _clock, "go": 0.0, "last": best.global_position, "still": 0.0, "x": hw})


func _tick_cops(delta: float) -> void:
	var patrol: Patrol = w._patrol()
	for i in range(_cops.size() - 1, -1, -1):
		var c: Dictionary = _cops[i]
		var o: Pedestrian = instance_from_id(c["id"]) as Pedestrian
		if o == null or o.is_queued_for_deletion():
			_cops.remove_at(i)
			continue
		if o.process_mode == Node.PROCESS_MODE_DISABLED or not o.visible or not patrol._active(o):
			_drop(c)                             # zurück im Vorrat oder getroffen: ab hier wieder eine normale Figur
			continue
		if c["mode"] == "walk":
			_walk_to_door(c, o, i, delta)
		else:
			_walk_inside(c, o, i, delta)


## Draußen zur Tür. Auf den letzten Metern geht er geradeaus, aber erst, wenn er auf der Höhe der Tür steht: Auf den Bahnsteig (0,60 m)
## führt der Weg im Navigationsnetz über Rampe oder Stufen.
func _walk_to_door(c: Dictionary, o: Pedestrian, i: int, delta: float) -> void:
	var side := float(_v.door_side)
	var z := float(_v.lay["doors"][_door])
	var at: Vector3 = _v.to_world(Vector3(side * (float(_v.lay["hw"]) + 0.55), 0.1, z), _v.phys)
	var d: float = w._flat(o.global_position, at)
	c["still"] = float(c["still"]) + delta if o.global_position.distance_to(c["last"]) < 0.4 * delta else 0.0
	c["last"] = o.global_position
	var free: bool = i == 0 or _cops[0]["mode"] != "walk" or d > 2.2
	# hinter dem Bahnsteig auf der Straße: die Kante hoch (0,60 m), statt außen herum zur Rampe
	var below: bool = _v.kind == "tram" and d < 3.6 and _ground(at) - o.global_position.y > 0.25 and _v.to_lane(o.global_position, _v.phys).x * side > 0.0
	if below:
		# Auftrag „Klettern“: Er drückt sich an der Kante hoch und geht dann oben zur Tür. Ohne das System (oder wenn er festhängt) wie bisher
		var climbers := o.get_tree().get_first_node_in_group("climb_people")
		if climbers != null and (climbers.climbing(o) or climbers.request(o, at)):
			return
		below = climbers == null or float(c["still"]) > 1.0
		if not below and d > 0.8:
			if _clock >= float(c["go"]):
				c["go"] = _clock + 0.6
				o.walk_path(PackedVector3Array([at]), Balance.COP_CHASE_SPEED * 0.8)
			return
	if (d < 0.8 or below or (d < 2.6 and float(c["still"]) > 1.5)) and free and _held():
		_go_in(c, o)
		return
	if _clock >= float(c["go"]):
		c["go"] = _clock + 0.6
		var level: bool = absf(o.global_position.y - _ground(at)) < 0.25
		if d < 7.0 and (level or below or _v.kind == "bus"):
			o.walk_path(PackedVector3Array([at]), Balance.COP_CHASE_SPEED * 0.8)
		else:
			o.go_to(NavPoints.closest_any((w._patrol() as Patrol).nav_map, at), Balance.COP_CHASE_SPEED)


func _go_in(c: Dictionary, o: Pedestrian) -> void:
	c["mode"] = "in"
	c["lp"] = _v.to_lane(o.global_position, _v.phys)
	c["yaw"] = o.look_yaw
	var z := float(_v.lay["doors"][_door])
	c["path"] = [Vector3(float(_v.door_side) * (float(_v.lay["hw"]) + 0.55), 0.0, z), Vector3(0.0, 0.0, z)]
	o.stand_still(false)
	o._clear_act()
	o.model.position = Vector3.ZERO
	o.velocity = Vector3.ZERO
	o.set_physics_process(false)
	o.remove_from_group("pedestrians")          # der Bus soll nicht vor den Leuten bremsen, die in ihm stehen
	o.agent.avoidance_enabled = false
	if o.foot_lock != null:
		o.foot_lock.active = false
	stats["boarded"] += 1
	if _cops[0] == c:
		Sfx.play("alert", -6.0)
		GameState.toast.emit("Polizei! Sitzen bleiben!", "warn")


func _walk_inside(c: Dictionary, o: Pedestrian, i: int, delta: float) -> void:
	var lp: Vector3 = c["lp"]
	var goal := lp
	if not (c["path"] as Array).is_empty():
		goal = c["path"][0]
	elif c["mode"] == "in" and ride.vehicle == _v:
		# durch den Gang auf ihn zu, der Zweite dahinter
		var from := signf(lp.z - float(ride.lp.z))
		goal = Vector3(0.0, 0.0, float(ride.lp.z) + (from if from != 0.0 else 1.0) * (0.75 + 0.85 * float(i)))
		if phase == "lead":
			goal.z = float(ride.lp.z) + (from if from != 0.0 else 1.0) * (0.7 + 0.8 * float(i))
	elif c["mode"] == "in" and phase == "lead":
		_send_out(c)
		return
	var to := Vector2(goal.x - lp.x, goal.z - lp.z)
	var speed := 0.0
	if to.length() > 0.06:
		speed = minf(B.RIDE_WALK, to.length() / maxf(delta, 0.001))
		var dir := to.normalized()
		lp.x += dir.x * speed * delta
		lp.z += dir.y * speed * delta
		c["yaw"] = lerp_angle(float(c["yaw"]), _v.yaw_at(lp.z, _v.phys) + atan2(dir.x, dir.y), clampf(delta * 9.0, 0.0, 1.0))
	else:
		if not (c["path"] as Array).is_empty():
			(c["path"] as Array).pop_front()
			if (c["path"] as Array).is_empty() and c["mode"] == "out":
				_drop(c)
				return
		if ride.vehicle == _v:
			c["yaw"] = lerp_angle(float(c["yaw"]), o.yaw_to(w._player_pos()), clampf(delta * 8.0, 0.0, 1.0))
	var in_car := absf(lp.x) < float(_v.lay["hw"])
	lp.y = move_toward(lp.y, float(_v.lay["floor"]) if in_car else _outside_y(lp), 2.0 * delta)
	c["lp"] = lp
	o.global_position = _v.to_world(lp, _v.phys)
	o.look_yaw = float(c["yaw"])
	o.model.rotation.y = o.look_yaw - o.rotation.y
	o.speed_now = move_toward(o.speed_now, speed, 7.0 * delta)
	o._set_move_anim(o.speed_now)
	# Bewegung und Haltung laufen sonst in der Physik der Figur mit, die hier ruht
	o._update_look(delta)
	o._update_layers(delta)
	if o.layers != null:
		var grabs: bool = c["mode"] == "in" and i == 0 and ride.vehicle == _v and absf(lp.z - float(ride.lp.z)) < B.RIDE_GRAB_DIST + 0.3
		o.layers.set_arm("main", "grab" if grabs else "")
	o._update_lod(delta)


## Höhe des Bodens draußen neben der Tür, in Gang-Koordinaten.
func _outside_y(lp: Vector3) -> float:
	var p: Vector3 = _v.to_world(Vector3(lp.x, 0.0, lp.z), _v.phys)
	return _ground(p) - p.y


func _ground(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.2, 0), p + Vector3(0, -2.0, 0), 1)
	var hit: Dictionary = (w._patrol() as Patrol).get_world_3d().direct_space_state.intersect_ray(q)
	return float(hit["position"].y) if not hit.is_empty() else p.y


## Der Beamte ist wieder eine normale Figur; war er im Wagen, steht er draußen neben der Tür.
func _drop(c: Dictionary) -> void:
	_cops.erase(c)
	var o: Pedestrian = instance_from_id(c["id"]) as Pedestrian
	if o == null or o.is_queued_for_deletion():
		return
	o.remove_meta("keep_live")
	if c["mode"] == "walk":
		return
	o.set_physics_process(true)
	if o.layers != null:
		o.layers.set_arm("main", "")
	if o.foot_lock != null:
		o.foot_lock.active = true
	if o.process_mode == Node.PROCESS_MODE_DISABLED or not o.visible:
		return                                   # liegt schon im Vorrat, der setzt ihn beim nächsten Einsatz selbst zurück
	o.agent.avoidance_enabled = true
	o.add_to_group("pedestrians")
	if _v != null and is_instance_valid(_v):
		var lp: Vector3 = c["lp"]
		if absf(lp.x) < float(_v.lay["hw"]) + 0.4:
			lp = Vector3(float(_v.door_side) * (float(_v.lay["hw"]) + 0.95 + 0.7 * float(int(c["id"]) % 2)), 0.0, float(_v.lay["doors"][_door]))
		var p: Vector3 = _v.to_world(lp, _v.phys)
		p.y = _ground(p) + 0.02
		o.global_position = p
		o.reset_physics_interpolation()


func _tick_grab(delta: float) -> void:
	if ride.vehicle != _v:
		return
	var near := false
	for c in _cops:
		if c["mode"] == "in" and Vector2((c["lp"] as Vector3).x - ride.lp.x, (c["lp"] as Vector3).z - ride.lp.z).length() < B.RIDE_GRAB_DIST:
			near = true
	_grab = _grab + delta if near else maxf(_grab - delta * 0.7, 0.0)
	if near and not _said:
		_said = true
		GameState.toast.emit("„Aufstehen, mitkommen!“", "warn")
	if _grab >= B.RIDE_GRAB_TIME:
		w.game.player.input_enabled = false
		ride.escort(_door)
		_set_phase("lead")


# ------------------------------------------------------------------------------------------------ Der Weg bleibt frei

## Steht der Wagen auf der Strecke, weil ein Einsatzwagen im Weg ist, macht der Platz. An einer Straßensperre schauen die Beamten hinein.
func _tick_blocked(delta: float) -> void:
	var v: Node3D = ride.vehicle
	if v.speed > 0.1 or v.vehicle.state == "dwell":
		_still = 0.0
		return
	_still += delta
	if _still < B.RIDE_CAR_MOVE:
		return
	for u in w.units:
		var car: TrafficVeh = u["veh"]
		if car == null:
			continue
		var q: Vector3 = v.to_lane(Vector3(car.pos.x, 0.0, car.pos.y), v.phys)
		if not (q.z < 0.0 and q.z > -18.0 and absf(q.x) < float(v.lay["hw"]) + car.hl + 0.6):
			continue
		if String(u["role"]) == "block" and not knows and not (u["officers"] as Array).is_empty():
			_learn("Straßensperre: Die Beamten schauen in den Wagen.")
		elif not u.has("made_way"):
			u["made_way"] = true
			stats["cars_moved"] += 1
			w._release_unit(u)
		elif _still > B.RIDE_CAR_FORCE and String(u["state"]) != "leaving":
			for o in u.get("boarding", []):
				if is_instance_valid(o):
					(w._patrol() as Patrol).take_back(o)
			u["boarding"] = []
			w._drive_home(u)
