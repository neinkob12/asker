class_name TransitRide
extends Node3D
## Mitfahren in Bahn und Bus (Auftrag 56). Der Spieler geht zu Fuß durch eine offene Tür hinein, läuft im Wagen frei herum, setzt
## sich (E), schaut hinaus und geht am nächsten Halt wieder hinaus. Beschreibung: docs/bahn.md, Abschnitt „Mitfahren“.
##
## Warum ohne Physikkörper: Ein begehbarer, fahrender Körper aus Dreiecken ist teuer und wackelt. Stattdessen lebt der Spieler an
## Bord im **Gang** des Fahrzeugs (`transit_vehicle.gd`, Koordinaten x, Höhe, d hinter der Nase). Dieses System rechnet dort Laufen,
## Springen und Anstoßen an Sitzen und Wänden (`solids` aus data/transit_layout.json) und setzt den Spieler jedes Bild genau auf die
## gezeichnete Lage des Wagens. Er kann deshalb weder rutschen noch zittern noch durchfallen, auch nicht in Kurven und beim Bremsen.
## `Player` ruft `move()` statt seines eigenen Laufens, solange `player.ride` gesetzt ist; `main.player_mode()` meldet dann "ride".
##
## Am Kartenrand wendet das Fahrzeug unter einer Abblende (`_turn`): Bahn auf dem Gegengleis, Bus auf der Linie, die dort beginnt.
## Wer von außen versetzt wird (Festnahme, Aufgeben, Neues Spiel, Testmenü), ist damit ausgestiegen.

const B := preload("res://scripts/life/transit/transit_balance.gd")

var game: Node
var player: CharacterBody3D
var vehicle: Node3D = null              # transit_vehicle.gd, in dem der Spieler gerade ist
var lp := Vector3.ZERO                  # Lage im Gang: x rechts, y über Modell-Unterkante, z = d hinter der Nase
var vel := Vector3.ZERO                 # Tempo im Gang
var seat := -1                          # Index in lay["seats"], −1 = steht
var stats := {"boarded": 0, "left": 0, "turns": 0, "thrown": 0, "max_gap": 0.0}

var driving := false                    # sitzt am Steuer der Bahn (Auftrag 67)

var _lp_prev := Vector3.ZERO
var _yaw := 0.0
var _set_pos := Vector3.ZERO            # so stand der Spieler zuletzt: weicht er ab, hat ihn jemand versetzt
var _on_floor := true
var _glide: Array = []                  # Zielpunkte (Gang), zu denen der Spieler von selbst geht (E-Einstieg, Hinsetzen)
var _sit_k := 0.0                       # 0 steht .. 1 sitzt; daraus Augenhöhe und Höhe auf erhöhten Plätzen (Auftrag 63)
var _sit_raise := 0.0                   # so viel höher liegt der Platz, auf dem er sitzt oder gerade aufsteht
var _look_yaw := INF                    # Blickrichtung im Wagen, zu der beim Hinsetzen gedreht wird
var _out_y := INF                       # Höhe draußen vor der Tür
var _still := 0.0                       # so lange steht der Wagen schon außerhalb eines Halts
var _turning := false
var _told := ""
var _holding: Object = null


func setup(g: Node) -> void:
	game = g
	name = "System_transit"
	player = g.player
	process_priority = 60               # nach Bahn und Verkehr: erst die Fahrzeuge setzen, dann den Spieler hinein
	add_to_group("transit_ride")
	Events.on("tram_departed", _on_departed)
	Controls.add_key("tram_doors", KEY_X, "X  Türen auf / zu (am Steuer der Bahn)", true)
	Controls.add_key("tram_bell", KEY_B, "B  Klingel (am Steuer der Bahn)", true)
	for m in preload("res://scripts/life/transit/transit_models.gd").warm():
		StreamWarmup.add_mesh(m)       # Türblätter, Balg und Innenräume einmal vorab zeichnen (kein Ruckler beim ersten Halt)


func _exit_tree() -> void:
	Events.off("tram_departed", _on_departed)


func aboard() -> bool:
	return vehicle != null


func grounded() -> bool:
	return _on_floor


# ------------------------------------------------------------------------------------------------ Einsteigen

func _is_open(v: Node3D) -> bool:
	return v.door >= B.RIDE_DOOR_MIN and v.speed < 0.1


## Türen auf und der Spieler läuft in die Öffnung: Er ist drin, ohne Sprung (die Wand berührt er bei Halbbreite + Spielerradius).
func _physics_process(_delta: float) -> void:
	if game == null or player == null:
		return
	if vehicle != null:
		if not _valid():
			_thrown_out()
			return
		if not _turning:
			_watch_edge()
		return
	if player.ride != null or not player.active or not player.can_act() or game.player_mode() != "" or game.busy_scene:
		_hold(null)
		return
	var wish := _wish()
	var near: Object = null
	for v in get_tree().get_nodes_in_group("transit_vehicles"):
		if not _is_open(v) or v.distance_to_point(player.global_position) > B.RIDE_HOLD_REACH:
			continue
		var q: Vector3 = v.to_lane(player.global_position, v.phys)
		if signf(q.x) != float(v.door_side) or v.door_at(q.z, -0.25) < 0:
			continue
		# In der Tür hält man sie immer auf, ein Stück davor nur, wenn man darauf zugeht (Fahrgäste drängeln vor)
		var inward: Vector3 = v.frame_at(q.z, v.phys).basis.x * -float(v.door_side)
		if absf(q.x) > float(v.lay["hw"]) + 1.2 and wish.dot(inward) <= 0.25:
			continue
		near = v
		if v.door_at(q.z, B.RIDE_DOOR_EDGE) < 0 or absf(q.x) > float(v.lay["hw"]) + B.RIDE_IN:
			continue
		if q.y < -0.6 or q.y > 1.2:
			continue
		if wish.dot(inward) > 0.25:
			_enter(v, q)
			break
	_hold(near)


func _wish() -> Vector3:
	var d := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	return player.global_transform.basis * Vector3(d.x, 0.0, d.y)


## Wer in der Tür steht, hält sie auf (die Bahn wartet höchstens `DOOR_HOLD_MAX`, der Bus `BUS_HOLD_MAX`).
func _hold(v: Object) -> void:
	var veh: Object = v.vehicle if v != null else null
	if _holding != null and _holding != veh:
		_set_hold(_holding, false)
	_holding = veh
	if veh != null:
		_set_hold(veh, true)


func _set_hold(veh: Object, on: bool) -> void:
	if "hold_doors" in veh:
		veh.set("hold_doors", on)
	elif "ride_hold" in veh:
		veh.set("ride_hold", on)


func _enter(v: Node3D, q: Vector3) -> void:
	vehicle = v
	lp = Vector3(clampf(q.x, -float(v.lay["hw"]) - 0.42, float(v.lay["hw"]) + 0.42), maxf(q.y, 0.0), q.z)
	_lp_prev = lp
	var b: Basis = v.frame_at(lp.z, v.phys).basis
	vel = b.inverse() * player.velocity
	seat = -1
	_glide = []
	_sit_k = 0.0
	_sit_raise = 0.0
	_look_yaw = INF
	_out_y = q.y
	_told = ""
	_still = 0.0
	_on_floor = true
	_yaw = v.yaw_at(lp.z, v.draw)
	player.ride = self
	player.collision_mask = 0
	player.collision_layer = 0
	_set_pos = player.global_position
	_lock(true)
	_net(false)
	driving = false
	stats["boarded"] += 1
	Events.send("rain_shelter", {"on": true})
	Events.send("transit_boarded", {"kind": v.kind, "line": v.line, "dest": v.dest})


## E vor einer offenen Tür: der Spieler geht von selbst hinein.
func board_at(v: Node3D) -> void:
	if not _is_open(v) or vehicle != null:
		return
	var q: Vector3 = v.to_lane(player.global_position, v.phys)
	var best := _nearest_door(v, q.z)
	if signf(q.x) != float(v.door_side) or absf(q.z - best) > B.RIDE_E_REACH:
		return
	_enter(v, q)
	var side := float(v.door_side)
	lp.x = side * maxf(absf(q.x), float(v.lay["hw"]) + 0.3)
	_glide = [Vector3(side * (float(v.lay["hw"]) + 0.3), 0.0, best), Vector3(side * 0.55, 0.0, best)]


## Hinweis an einem Wagen (über `transit_vehicle.interact_hint`): leer, wenn er gerade nicht offen steht.
func hint_for(v: Node3D) -> String:
	if vehicle != null or not _is_open(v):
		return ""
	var q: Vector3 = v.to_lane(player.global_position, v.phys)
	if signf(q.x) != float(v.door_side) or absf(q.z - _nearest_door(v, q.z)) > B.RIDE_E_REACH:
		return ""
	return "E  Einsteigen (%s %s)" % [v.line, v.dest]


func _nearest_door(v: Node3D, d: float) -> float:
	var best := 0.0
	var bd := INF
	for x in v.lay["doors"]:
		if absf(float(x) - d) < bd:
			bd = absf(float(x) - d)
			best = float(x)
	return best


# ------------------------------------------------------------------------------------------------ Bewegung an Bord (ruft Player._physics_process)

func move(p: CharacterBody3D, delta: float, wish: Vector3, speed: float, acting: bool) -> void:
	if not _valid():
		_thrown_out()
		return
	# Jemand hat den Spieler versetzt (Festnahme, Respawn, Testmenü): dann ist er nicht mehr hier
	if p.global_position.distance_to(_set_pos) > B.RIDE_MOVED:
		leave(false)
		return
	var v := vehicle
	var lay: Dictionary = v.lay
	_lp_prev = lp
	var b: Basis = v.frame_at(lp.z, v.phys).basis
	var w := b.inverse() * wish
	_ease_sit(delta)
	if driving:
		_drive(delta, acting)
	elif seat >= 0:
		_sit(delta, w.length() > 0.5 and acting)
	elif not _glide.is_empty():
		_step_glide(delta)
	else:
		var t := w * minf(speed, B.RIDE_SPEED_MAX)
		var accel := 30.0 if _on_floor else 6.0
		vel.x = move_toward(vel.x, t.x, accel * delta)
		vel.z = move_toward(vel.z, t.z, accel * delta)
		if _on_floor and acting and Input.is_action_just_pressed("jump"):
			vel.y = B.RIDE_JUMP
			_on_floor = false
		if not _on_floor:
			vel.y -= p.gravity * delta
		var steps := maxi(1, int(ceil(Vector2(vel.x, vel.z).length() * delta / 0.08)))
		for i in steps:
			lp += Vector3(vel.x, 0.0, vel.z) * delta / steps
			_collide(lay)
		lp.y += vel.y * delta
		_floor(lay, delta)
	# in der Tür: aufhalten, und draußen aussteigen
	var hw: float = lay["hw"]
	var in_door := absf(lp.x) > float(lay["inner"]) - 0.15
	_hold(v if in_door else null)
	p.velocity = b * Vector3(vel.x, 0.0, vel.z)
	if absf(lp.x) > hw + B.RIDE_OUT and _glide.is_empty():      # beim E-Einstieg kommt er von draußen
		leave(true)
		return
	p.global_position = v.to_world(lp, v.phys)
	_set_pos = p.global_position
	if v.riders != null:
		v.riders.player_lp = lp
	# steht der Wagen lange auf der Strecke, darf man die Notöffnung nehmen
	_still = _still + delta if (v.speed < 0.1 and v.door < 0.05) else 0.0


## Wände, Sitze, Führerstand: Kreis gegen Rechtecke im Gang. In einer offenen Tür endet die Wand.
func _collide(lay: Dictionary) -> void:
	var r: float = B.RIDE_RADIUS
	for s in lay["solids"]:
		var x0: float = s[0]
		var x1: float = s[1]
		var z0: float = s[2]
		var z1: float = s[3]
		if lp.z + r <= z0 or lp.z - r >= z1 or lp.x + r <= x0 or lp.x - r >= x1:
			continue
		var cx := clampf(lp.x, x0, x1)
		var cz := clampf(lp.z, z0, z1)
		var off := Vector2(lp.x - cx, lp.z - cz)
		var l := off.length()
		if l >= r:
			continue
		if l > 0.0001:
			off *= (r - l) / l
			lp.x += off.x
			lp.z += off.y
		else:
			# Mitte im Kasten: auf dem kürzesten Weg hinaus
			var dx := x1 - lp.x + r if lp.x > (x0 + x1) * 0.5 else -(lp.x - x0 + r)
			var dz := z1 - lp.z + r if lp.z > (z0 + z1) * 0.5 else -(lp.z - z0 + r)
			if absf(dx) < absf(dz):
				lp.x += dx
			else:
				lp.z += dz
	var wall: float = float(lay["inner"]) - r
	if absf(lp.x) > wall:
		var side := signf(lp.x)
		var di: int = vehicle.door_at(lp.z, 0.0) if side == float(vehicle.door_side) else -1
		var open: bool = vehicle.door >= 0.45 and vehicle.speed < 0.3
		if di >= 0 and (open or absf(lp.x) > float(lay["hw"])):
			# in der Türöffnung: seitlich begrenzt durch den Rahmen
			var c: float = lay["doors"][di]
			var half: float = float(lay["door_w"]) * 0.5 - r
			if absf(lp.x) > wall + 0.06:
				lp.z = clampf(lp.z, c - half, c + half)
			elif absf(lp.z - c) > half:
				lp.x = side * wall
		else:
			lp.x = side * wall
			vel.x = 0.0


func _floor(lay: Dictionary, delta: float) -> void:
	var fl: float = lay["floor"]
	var ax := absf(lp.x)
	var hw: float = lay["hw"]
	if ax > float(lay["inner"]):
		if _out_y == INF:
			_out_y = _ground_out()
		fl = lerpf(fl, _out_y, smoothstep(hw - 0.05, hw + 0.35, ax))
	elif ax < float(lay["inner"]) - 0.3:
		_out_y = INF
	fl += _raise()                       # steht gerade von einem erhöhten Platz auf
	var top: float = float(lay["ceil"]) - B.RIDE_HEAD
	if lp.y > top and vel.y > 0.0:
		lp.y = maxf(top, fl)
		vel.y = 0.0
	if _on_floor:
		lp.y = move_toward(lp.y, fl, 2.6 * delta)       # Schwelle zwischen Bahnsteig und Wagenboden weich
	elif lp.y <= fl:
		lp.y = fl
		vel.y = 0.0
		_on_floor = true


## Höhe des Bodens vor der Tür, im Gang gemessen.
func _ground_out() -> float:
	var side := float(vehicle.door_side)
	var w: Vector3 = vehicle.to_world(Vector3(side * (float(vehicle.lay["hw"]) + 0.5), 0.9, lp.z), vehicle.phys)
	var q := PhysicsRayQueryParameters3D.create(w, w + Vector3(0, -2.5, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return float(hit["position"].y) - (w.y - 0.9) if not hit.is_empty() else 0.0


func _step_glide(delta: float) -> void:
	var g: Vector3 = _glide[0]
	var to := Vector2(g.x - lp.x, g.z - lp.z)
	var step: float = B.RIDE_GLIDE * delta
	vel = Vector3.ZERO
	if to.length() <= step:
		lp.x = g.x
		lp.z = g.z
		_glide.pop_front()
	else:
		var d := to.normalized()
		lp.x += d.x * step
		lp.z += d.y * step
		vel = Vector3(d.x, 0.0, d.y) * B.RIDE_GLIDE
	_floor(vehicle.lay, delta)


# ------------------------------------------------------------------------------------------------ Sitzen

## Hinsetzen und Aufstehen auf einer Kurve (Auftrag 63): weich los, weich an. Vorher blieb `sit_drop` nach dem Aufstehen stehen, der Spieler
## war 47 cm zu klein, bis er den Wagen verließ.
func _ease_sit(delta: float) -> void:
	_sit_k = move_toward(_sit_k, 1.0 if seat >= 0 or driving else 0.0, delta / B.RIDE_SIT_TIME)
	player.sit_drop = B.RIDE_SIT_DROP * smoothstep(0.0, 1.0, _sit_k)


## Höhe der Füße über dem Wagenboden, solange er sitzt oder aufsteht (Rückbank im Bus).
func _raise() -> float:
	return _sit_raise * smoothstep(0.0, 1.0, _sit_k)


func _sit(delta: float, wants_up: bool) -> void:
	var s: Array = vehicle.lay["seats"][seat]
	var goal := Vector2(float(s[0]), float(s[1]) - 0.10 * float(s[2]))
	vel = Vector3.ZERO
	var at := Vector2(lp.x, lp.z).move_toward(goal, 2.4 * delta)
	lp = Vector3(at.x, float(vehicle.lay["floor"]) + _raise(), at.y)
	if _look_yaw != INF:
		var now: float = wrapf(player.rotation.y - vehicle.yaw_at(lp.z, vehicle.draw), -PI, PI)
		var d := angle_difference(now, _look_yaw)
		player.rotate_y(clampf(d, -4.0 * delta, 4.0 * delta))
		if absf(d) < 0.03:
			_look_yaw = INF
	if wants_up and _sit_k >= 0.9:
		stand_up()


# ------------------------------------------------------------------------------------------------ Am Steuer der Bahn (Auftrag 67)

## Ist der Fahrerplatz frei und der Spieler davor?
func _cab_free() -> bool:
	return vehicle != null and vehicle.kind == "tram" and vehicle.index == 0 and not driving and seat < 0 and lp.z < B.CAB_REACH and not vehicle.has_driver()


func take_cab() -> void:
	var v := vehicle
	if v.driver_body != null:
		v.driver_body.lay_down(Vector3(0.0, float(v.lay["floor"]), B.CAB_BODY))       # der Tote kommt aus dem Sitz in den Gang
	elif bool(v.driver_state.get("dead", false)):
		v.driver_state["lp"] = Vector3(0.0, float(v.lay["floor"]), B.CAB_BODY)
	driving = true
	_glide = []
	_sit_raise = 0.0
	_look_yaw = 0.0
	v.owner_node.get_parent().take_over(v.vehicle)
	stats["driven"] = int(stats.get("driven", 0)) + 1
	Events.send("crime", {"kind": "car_theft", "pos": player.global_position, "severity": 40})
	Events.send("transit_driving", {"kind": v.kind, "on": true})
	game.hud.toast("Du fährst die Bahn: W fahren, S bremsen, Leertaste Notbremse, X Türen, B Klingel, E aufstehen.")


## Aufstehen: Der Zug bremst (Totmann) und bleibt stehen.
func leave_cab(walk := true) -> void:
	if not driving:
		return
	driving = false
	_look_yaw = INF
	game.hud.set_speed("")
	if vehicle != null and is_instance_valid(vehicle) and vehicle.owner_node != null and is_instance_valid(vehicle.owner_node):
		vehicle.owner_node.get_parent().hand_back(vehicle.vehicle)
		if walk:
			_glide = [Vector3(0.0, 0.0, B.CAB_OUT)]
	Events.send("transit_driving", {"kind": "tram", "on": false})


func _drive(delta: float, acting: bool) -> void:
	var trn: Object = vehicle.vehicle
	var at: Vector3 = vehicle.driver_seat()
	vel = Vector3.ZERO
	var to := Vector2(lp.x, lp.z).move_toward(Vector2(at.x, at.z), 2.6 * delta)
	lp = Vector3(to.x, float(vehicle.lay["floor"]), to.y)
	if _look_yaw != INF:
		var now: float = wrapf(player.rotation.y - vehicle.yaw_at(lp.z, vehicle.draw), -PI, PI)
		player.rotate_y(clampf(angle_difference(now, 0.0), -5.0 * delta, 5.0 * delta))
		if absf(now) < 0.03:
			_look_yaw = INF
	if GameState.down:
		leave_cab(false)
		return
	trn.throttle = Input.get_axis("move_back", "move_forward") if acting else 0.0
	trn.hard_brake = acting and Input.is_action_pressed("jump")
	if acting and Input.is_action_just_pressed("tram_doors") and trn.v < 0.05:
		trn.want_doors = not trn.want_doors
	if trn.throttle > 0.05 and trn.want_doors and trn.v < 0.05:
		trn.want_doors = false                         # wer losfahren will, schließt erst die Türen
	if acting and Input.is_action_just_pressed("tram_bell"):
		vehicle.owner_node.ring()
		var rail: Object = vehicle.owner_node.track
		Events.send("horn", {"pos": rail.pos_at(trn.s), "dir": rail.dir_at(trn.s), "hl": 0.0, "hw": 1.25, "speed": trn.v, "who": "player", "id": 0})


## Tempo für die Anzeige, solange der Spieler selbst fährt.
func speed_text() -> String:
	return "%d km/h" % roundi(vehicle.vehicle.v * 3.6) if driving and vehicle != null else ""

func sit_down(i: int) -> void:
	seat = i
	_sit_raise = float(vehicle.lay["seats"][i][3])
	_look_yaw = 0.0 if float(vehicle.lay["seats"][i][2]) > 0.0 else PI
	if vehicle.riders != null:
		vehicle.riders.player_spot = i


func stand_up() -> void:
	if seat < 0:
		return
	var s: Array = vehicle.lay["seats"][seat]
	seat = -1
	_look_yaw = INF
	if vehicle.riders != null:
		vehicle.riders.player_spot = -1
	# auf erhöhten Plätzen (Rückbank im Bus) erst nach vorn in den Gang
	var z: float = float(s[1]) if float(s[3]) < 0.1 else _bench_front(float(s[1]))
	_glide = [Vector3(0.0, 0.0, z)]


func _bench_front(d: float) -> float:
	var z := d
	for s in vehicle.lay["solids"]:
		if float(s[0]) < 0.0 and float(s[1]) > 0.0 and d > float(s[2]) - 0.1 and d < float(s[3]) + 0.1:
			z = float(s[2]) - B.RIDE_RADIUS - 0.03
	return z


## Freier Sitz in Reichweite, auf den der Spieler schaut (Index), sonst −1.
func _seat_in_view() -> int:
	var eye: Vector3 = player.camera.global_position
	var fwd: Vector3 = -player.camera.global_transform.basis.z
	var best := -1
	var best_c := 0.62
	for i in vehicle.lay["seats"].size():
		var s: Array = vehicle.lay["seats"][i]
		if absf(float(s[1]) - lp.z) > 1.7:
			continue
		var w: Vector3 = vehicle.to_world(Vector3(float(s[0]), float(vehicle.lay["floor"]) + float(s[3]) + 0.55, float(s[1])), vehicle.draw)
		var to := w - eye
		if to.length() > B.RIDE_SEAT_REACH:
			continue
		var c := fwd.dot(to.normalized())
		if c > best_c and (vehicle.riders == null or not vehicle.riders.taken(i)):
			best_c = c
			best = i
	return best


## Hinweis für die Anzeige, solange der Spieler an Bord ist.
func hint(_p: Node) -> String:
	if vehicle == null or not _glide.is_empty() or _turning:
		return ""
	if driving:
		var g := String(vehicle.vehicle.guard)
		if g == "obstacle":
			return "Etwas steht im Gleis · E  Aufstehen"
		return "Zug voraus · E  Aufstehen" if g == "train" else "E  Aufstehen"
	if seat >= 0:
		return "E  Aufstehen"
	if _cab_free():
		return "E  Fahrerplatz übernehmen"
	if _at_bus_wheel():
		return vehicle.owner_node.drive_hint()
	if _can_force():
		return "E  Notöffnung: aussteigen"
	if _seat_in_view() >= 0:
		return "E  Hinsetzen"
	return ""


## E an Bord.
func use(_p: Node) -> void:
	if vehicle == null or not _glide.is_empty() or _turning:
		return
	if driving:
		leave_cab()
		return
	if seat >= 0:
		stand_up()
		return
	if _cab_free():
		take_cab()
		return
	if _at_bus_wheel():
		vehicle.owner_node.take_wheel()
		return
	if _can_force():
		_force_out()
		return
	var i := _seat_in_view()
	if i >= 0:
		sit_down(i)


## Steht der Spieler im Bus vorn beim Fahrerplatz (Auftrag 67)? Was E dort tut, weiß der Besitzer des Wagens (`TrafficBody`, `bus_vehicle.gd`).
func _at_bus_wheel() -> bool:
	if vehicle.kind != "bus" or vehicle.owner_node == null or not vehicle.owner_node.has_method("drive_hint"):
		return false
	var s: Vector3 = vehicle.driver_seat()
	return Vector2(lp.x - s.x, lp.z - s.z).length() < B.WHEEL_REACH


## Die Polizei führt den Spieler zur Tür `k` hinaus (Auftrag 63): Er steht auf, geht durch den Gang und steigt aus.
func escort(k: int) -> void:
	if vehicle == null:
		return
	if driving:
		leave_cab()
	elif seat >= 0:
		stand_up()
	else:
		_glide = [Vector3(0.0, 0.0, lp.z)]
	var side := float(vehicle.door_side)
	var z := float(vehicle.lay["doors"][k])
	_glide.append(Vector3(0.0, 0.0, z))
	_glide.append(Vector3(side * (float(vehicle.lay["hw"]) + 0.95), 0.0, z))


func _can_force() -> bool:
	return _still > B.RIDE_FORCE_AFTER and absf(lp.x) > 0.35 and vehicle.door_at(lp.z, 0.1) >= 0


func _force_out() -> void:
	var side := signf(lp.x)
	if side not in _door_sides():
		side = float(vehicle.door_side)
	lp.x = side * (float(vehicle.lay["hw"]) + 0.6)
	leave(true)


func _door_sides() -> Array:
	var out := []
	for s in vehicle.lay["door_sides"]:
		out.append(float(s))
	return out


# ------------------------------------------------------------------------------------------------ Aussteigen

## Ende der Fahrt. `step_out`: der Spieler steht draußen neben der Tür; sonst hat ihn schon jemand anders versetzt.
func leave(step_out: bool) -> void:
	leave_cab(false)
	var v := vehicle
	_hold(null)
	_lock(false)
	vehicle = null
	seat = -1
	_glide = []
	_look_yaw = INF
	_sit_k = 0.0
	player.ride = null
	player.sit_drop = 0.0
	player.collision_layer = 2
	player.collision_mask = 1 | 4 | 8 | PhysProps.LAYER
	_net(true)
	if v != null and is_instance_valid(v) and v.riders != null:
		v.riders.player_spot = -1
		v.riders.player_lp = Vector3.INF
	if step_out and v != null:
		var w: Vector3 = v.to_world(lp, v.phys)
		var q := PhysicsRayQueryParameters3D.create(w + Vector3(0, 0.8, 0), w + Vector3(0, -2.0, 0), 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			w.y = float(hit["position"].y) + 0.01
		player.global_position = w
		player.velocity = v.frame_at(lp.z, v.phys).basis * Vector3(vel.x, 0.0, vel.z)
		stats["left"] += 1
	else:
		player.velocity = Vector3.ZERO
		stats["thrown"] += 1
	player.last_fall_speed = 0.0
	player.was_on_floor = true
	Events.send("rain_shelter", {"on": false})
	Events.send("transit_left", {"kind": v.kind if v != null and is_instance_valid(v) else "", "on_foot": step_out})


func _valid() -> bool:
	return vehicle != null and is_instance_valid(vehicle) and vehicle.is_inside_tree() and not vehicle.is_queued_for_deletion() \
			and vehicle.owner_node != null and is_instance_valid(vehicle.owner_node) and not vehicle.owner_node.is_queued_for_deletion()


## Der Wagen ist weg (Prüfskript, Verkehr abgeschaltet): der Spieler steht an der nächsten Haltestelle.
func _thrown_out() -> void:
	var p := save_point()
	vehicle = null
	leave(false)
	if p != Vector3.INF:
		player.global_position = p


## Solange der Spieler an Bord ist, räumt niemand das Fahrzeug weg.
func _lock(on: bool) -> void:
	if vehicle == null or not is_instance_valid(vehicle):
		return
	var veh: Object = vehicle.vehicle
	if veh != null and "ride_lock" in veh:
		veh.set("ride_lock", on)


func _net(on: bool) -> void:
	var n: Variant = game.get("safety")
	if n != null and n is Object and is_instance_valid(n):
		n.set("enabled", on)


## Punkt für den Spielstand: Wer an Bord speichert, steht nach dem Laden an der Haltestelle, die als Nächstes kommt (oder kam).
var _save_at := Vector3.INF


func save_point() -> Vector3:
	if not _valid():
		return _save_at
	var veh: Object = vehicle.vehicle
	var out := Vector3.INF
	if vehicle.kind == "tram":
		var rail: Object = vehicle.owner_node.track
		var k: int = clampi(veh.next_stop, 0, rail.stops.size() - 1)
		var s: float = float(rail.stops[k]["s"]) - 24.0
		var d: Vector3 = rail.dir_at(s)
		out = rail.pos_at(s) + Vector3(-d.z, 0.0, d.x) * float(rail.stops[k]["side"]) * 2.6
	else:
		var body: Node = vehicle.owner_node
		if body.system != null and body.system.has_method("bus_stop_point"):
			out = body.system.bus_stop_point(veh)
	if out == Vector3.INF:
		return _save_at
	var q := PhysicsRayQueryParameters3D.create(out + Vector3(0, 1.6, 0), out + Vector3(0, -2.0, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	out.y = (float(hit["position"].y) if not hit.is_empty() else 0.3) + 0.05
	_save_at = out
	return out


# ------------------------------------------------------------------------------------------------ Bild

## Nach Bahn und Verkehr: den Spieler genau dorthin, wo der Wagen gerade gezeichnet wird, und mit ihm drehen.
func _process(_delta: float) -> void:
	if vehicle == null or not _valid():
		return
	if player.ride != self:
		return
	if player.global_position.distance_to(_set_pos) > B.RIDE_MOVED:
		leave(false)
		return
	var f := Engine.get_physics_interpolation_fraction()
	var p := _lp_prev.lerp(lp, f)
	var yaw: float = vehicle.yaw_at(p.z, vehicle.draw)
	player.rotate_y(angle_difference(_yaw, yaw))
	_yaw = yaw
	player.global_position = vehicle.to_world(p, vehicle.draw)
	_set_pos = player.global_position
	if vehicle.door < 0.02 and _told != vehicle.next_stop_text and vehicle.next_stop_text != "":
		_told = vehicle.next_stop_text
		game.hud.toast("Nächster Halt: %s" % _told)


func _on_departed(_d: Dictionary) -> void:
	_told = ""


# ------------------------------------------------------------------------------------------------ Kartenrand

## Kommt der Spieler dem Kartenrand nahe, wendet das Fahrzeug unter einer Abblende.
func _watch_edge() -> void:
	var o: Node = vehicle.owner_node
	var left := INF
	if vehicle.kind == "tram":
		var rail: Object = o.track
		left = rail.length - rail.ext - (vehicle.vehicle.s - float(vehicle.index) * (float(vehicle.lay["len"]) + B.COUPLER) - lp.z)
	elif o.system != null and o.system.has_method("bus_way_left"):
		left = o.system.bus_way_left(vehicle.vehicle)          # der Bus als Ganzes: am Ende seiner Linie verschwände er
	if left < B.RIDE_EDGE:
		_turn()


func _turn() -> void:
	_turning = true
	var busy: bool = game.busy_scene
	if not busy:
		game.busy_scene = true
		var text := "Endstation. %s wendet.\n%d Minuten später" % ["Die Bahn" if vehicle.kind == "tram" else "Der Bus", int(B.RIDE_TURN_MINUTES)]
		await game.hud.fade_to(1.0, B.RIDE_TURN_FADE, text).finished
	if _valid():
		var o: Node = vehicle.owner_node
		var ok := false
		var rel_yaw: float = player.rotation.y - _yaw
		if vehicle.kind == "tram":
			ok = o.get_parent().turn_around(vehicle.vehicle, float(vehicle.index) * (float(vehicle.lay["len"]) + B.COUPLER) + lp.z)
		else:
			ok = o.system.turn_bus(vehicle.vehicle)
		if ok and _valid():
			stats["turns"] += 1
			_reorient(rel_yaw)
			game.day_night.advance_hours(B.RIDE_TURN_MINUTES / 60.0)
			_told = ""
		elif _valid():
			_thrown_out()                                    # kein Rückweg vorhanden: an der Haltestelle absetzen
	if not busy:
		await get_tree().create_timer(B.RIDE_TURN_HOLD).timeout
		game.hud.fade_to(0.0, 0.9, "")
		game.busy_scene = false
	_turning = false


## Nach dem Wenden sitzt der Spieler am selben Platz und schaut im Wagen in dieselbe Richtung.
func _reorient(rel_yaw: float) -> void:
	player.rotation.y = rel_yaw + vehicle.yaw_at(lp.z, vehicle.draw)
	_yaw = vehicle.yaw_at(lp.z, vehicle.draw)
	player.global_position = vehicle.to_world(lp, vehicle.phys)
	_set_pos = player.global_position
	_lp_prev = lp
