class_name CarjackSystem
extends Node
## System „Autoraub“ (Auftrag 55, Strang `carjack`): Wer ein Auto klaut, bekommt Gegenwehr. `main.gd` lädt es über `SYSTEMS`.
## Aufbau, Bedienung und Stellwerte: docs/autoraub.md, Zahlen in `CarjackBalance`.
##
## * Fahrer-Typen (ängstlich, wütend, Kämpfer, bewaffnet, erstarrt), fest aus dem Samen des Fahrzeugs (`CarjackTypes`).
## * Ringkampf: Erreicht ein Wütender oder Kämpfer die Fahrertür, zerrt er am Spieler (Balken, Leertaste/E hämmern, schlagen
##   oder schießen auf den Fahrer); verliert der Spieler, fliegt er aus dem Auto (`CarjackGrab`).
## * Bedrohen: Mit gezogener Waffe auf ein fahrendes Auto zielen, es hält an, der Fahrer steigt mit erhobenen Händen aus.
## * Zeugen: Wer ein geparktes Auto klaut, wird von Passanten in der Nähe gesehen (Sichtlinie) und bekommt Ärger.
## Hört auf `traffic_driver_out` (der Verkehr überlässt den Fahrer diesem System: `claimed`), `vehicle_entered`, `cheats_collect`;
## sendet `carjack_resolved {result, driver, vehicle, type}` mit result "escaped" | "pulled_out" | "driver_down", dazu
## `carjack_grab`, `carjack_held`, `carjack_shot`, `carjack_police_called`. Kennt den Verkehr nur über `has_method`/`call`
## (Gruppe `traffic_vehicles`, Methoden von `TrafficCarBody`).

const KEY_STRIKE := "attack"

var game: Node
var hud_ui: CarjackHud
var enabled := true
var cases: Array = []                     # CarjackCase
var counts := {"escaped": 0, "pulled_out": 0, "driver_down": 0, "held_up": 0, "witnesses": 0, "police_calls": 0, "shots": 0}
var forced_type := ""                     # Prüfskripte und Testmenü: der nächste Fahrer hat diesen Typ
var forced_types: Dictionary = {}         # Fahrzeug-Kennung -> Typ
var last_grab: CarjackGrab = null         # der letzte Ringkampf (Prüfskripte)
var test_aim := false                     # Prüfhaken: gilt als „zielt mit gezogener Waffe“ (ohne Maus und Tastatur)

var _wit_rng := RandomNumberGenerator.new()
var _armed_rng := RandomNumberGenerator.new()
var _aim_t := 0.0                         # so lange liegt der Blick mit gezogener Waffe auf einem Auto
var _aim_gap := 0.0
var _aim_body: Node = null
var _watch_t := 0.0
var _punch_cd := 0.0
var _last_call := -100.0
var _clock := 0.0
var _retired: Array = []                  # Fahrer, deren Fall zu Ende ist und die der Verkehr neu erzeugt hat (werden später entfernt)
var _cull_t := 0.0


func setup(g: Node) -> void:
	game = g
	name = "System_carjack"
	enabled = CarjackBalance.ENABLED and String(g.args.get("carjack", "1")) != "0"
	_wit_rng.seed = CarjackBalance.WITNESS_SEED
	_armed_rng.seed = CarjackBalance.ARMED_SEED
	hud_ui = CarjackHud.new()
	hud_ui.name = "Anzeige"
	add_child(hud_ui)
	hud_ui.setup()
	Events.on("traffic_driver_out", _on_driver_out)
	Events.on("vehicle_entered", _on_vehicle_entered)
	Events.on("cheats_collect", _on_cheats_collect)
	GameState.died.connect(_abort_all)
	GameState.gave_up.connect(func(_l: float, _h: float) -> void: _abort_all())
	GameState.arrested.connect(func(_gr: int, _m: float) -> void: _abort_all())
	GameState.new_game_started.connect(_abort_all)
	print("Autoraub: %s" % ("an" if enabled else "aus"))


func _exit_tree() -> void:
	Events.off("traffic_driver_out", _on_driver_out)
	Events.off("vehicle_entered", _on_vehicle_entered)
	Events.off("cheats_collect", _on_cheats_collect)


# ====================================================================================================== Hilfen

func _pl_pos() -> Vector3:
	return game.call("player_pos") if game.has_method("player_pos") else Vector3.ZERO


func _mode() -> String:
	return String(game.call("player_mode")) if game.has_method("player_mode") else ""


static func _hdist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Lebt der Passant noch in der Welt? Untypisiert, damit auch ein schon freigegebener Knoten keinen Fehler wirft.
func _alive(p: Variant) -> bool:
	return p != null and is_instance_valid(p) and (p as Node).is_inside_tree() and not (p as Node).is_queued_for_deletion()


## Tür des Fahrers an einem fahrbaren Auto (Weltpunkt, links vorn, knapp neben dem Wagen).
func door_of(car: Node3D) -> Vector3:
	if car.has_method("driver_door"):
		return car.call("driver_door")                  # Bus: vorn rechts (Auftrag 67)
	var size: Vector3 = car.get("size") if car.get("size") != null else Vector3(1.9, 1.4, 4.4)
	return car.global_transform * Vector3(-(size.x * 0.5 + 0.55), 0.0, -size.z * 0.08)


## Sichtlinie zwischen zwei Punkten über die Welt (Ebene 1).
func _los(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return game.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Fester Würfel 0..1 aus Samen und Salz (kein Zustand, verschiebt keine andere Würfelfolge).
static func _unit(seed_value: int, salt: int) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = hash(seed_value ^ salt)
	return r.randf()


func type_for(seed_value: int, vehicle_id := -1) -> String:
	if forced_types.has(vehicle_id):
		return String(forced_types[vehicle_id])
	if forced_type != "":
		var t := forced_type
		forced_type = ""
		return t
	return CarjackTypes.of_seed(seed_value)


func _toast(text: String, kind := "info") -> void:
	if game.get("hud") != null:
		game.hud.toast(text, kind)


## Aktive Fälle in einer bestimmten Phase (für Prüfskripte).
func cases_in(phase: String) -> Array:
	var out: Array = []
	for c in cases:
		if (c as CarjackCase).phase == phase:
			out.append(c)
	return out


func active_grab() -> CarjackCase:
	for c in cases:
		if (c as CarjackCase).phase == "grab":
			return c
	return null


func case_of(driver: Node) -> CarjackCase:
	for c in cases:
		if (c as CarjackCase).driver == driver:
			return c
	return null


# ====================================================================================================== Ereignisse

## Der Verkehr meldet einen ausgestiegenen Fahrer (Diebstahl oder Rammen) und lässt uns über sein Verhalten entscheiden.
func _on_driver_out(d: Dictionary) -> void:
	if not enabled:
		return
	var driver := d.get("driver") as Pedestrian
	if driver == null:
		return
	d["claimed"] = true
	var vid := int(d.get("vehicle_id", -1))
	var seed_value := int(d.get("seed", 0))
	var c: CarjackCase = null
	if bool(d.get("held", false)):
		c = case_of(driver)
	if c == null:
		c = CarjackCase.new()
		c.driver = driver
		c.type = type_for(seed_value, vid)
		c.vehicle_id = vid
		c.calls = _unit(seed_value, 0x51ED) < float(CarjackBalance.CALL_CHANCE.get(c.type, 0.0))
		cases.append(c)
	c.rammed = bool(d.get("rammed", false))
	c.stolen = not c.rammed
	c.door = d.get("pos", driver.global_position)
	c.body = null
	if c.stolen and not bool(d.get("held", false)):
		_bystanders_look(c.door)
	if c.phase == "held":
		# Unter Waffengewalt genommen: Er wehrt sich nicht. Er rennt weg (und ruft vielleicht an).
		_flee(c)
		return
	_begin(c)


## Was ein Fall zu Beginn tut, je nach Typ des Fahrers.
func _begin(c: CarjackCase) -> void:
	var drv := c.driver
	var pl := _pl_pos()
	c.age = 0.0
	if c.calls:
		c.call_t = CarjackBalance.CALL_DELAY
	match c.type:
		"angry", "fighter":
			c.phase = "approach"
			c.retarget = 0.0
			c.react = CarjackBalance.REACT_TIME if c.stolen and not c.parked else 0.0
		"armed":
			c.phase = "armed"
			drv.build_gun()
			drv.aim_at(pl + Vector3(0, 1.2, 0))
			c.warn = 0.0
			c.fire_cd = 0.0
		"frozen":
			c.phase = "frozen"
			c.frozen_t = CarjackBalance.FROZEN_HOLD
			drv.threaten(pl)
			drv.threat_left = INF
		_:
			_flee(c)


func _flee(c: CarjackCase) -> void:
	c.phase = "flee"
	c.flee_t = 0.0
	var drv := c.driver
	if _alive(drv):
		drv.flee_min = CarjackBalance.FLEE_KEEP_AWAY
		drv.confront(_pl_pos(), false)
	if c.calls and c.call_t < 0.0:
		c.call_t = CarjackBalance.CALL_DELAY


func _on_vehicle_entered(d: Dictionary) -> void:
	if not enabled:
		return
	var v := d.get("vehicle") as Node3D
	if v == null:
		return
	var source := String(d.get("source", ""))
	if source == "parked" and bool(d.get("first_time", false)):
		_parked_theft(v)
		return
	# das fahrbare Auto dem Fall zuordnen, der gerade davor entstanden ist; Wiedereinstieg bei „reclaim“
	for c in cases:
		var cc := c as CarjackCase
		if cc.stolen and cc.vehicle == null and not cc.parked and _alive(cc.driver) and _hdist(cc.driver.global_position, v.global_position) < 8.0:
			cc.vehicle = v
		elif cc.phase == "reclaim" and cc.vehicle == v:
			cc.phase = "approach"
			cc.regrab = CarjackBalance.REGRAB_PROGRESS
			cc.lost = 0.0
			cc.reclaim_t = 0.0


## Passanten in der Nähe schauen dem Dieb nach (stehen und sehen hin; Schalter `GAWK_ENABLED`). Würfel: der feste Zeugen-Strom.
func _bystanders_look(pos: Vector3) -> void:
	if not CarjackBalance.GAWK_ENABLED:
		return
	var used := 0
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or not is_instance_valid(ped) or ped.dead or ped.role != "civil" or case_of(ped) != null:
			continue
		if not (ped.state in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE]) or _hdist(ped.global_position, pos) > CarjackBalance.GAWK_RADIUS:
			continue
		if _wit_rng.randf() < CarjackBalance.GAWK_CHANCE:
			ped.call("_begin_gawk")
			used += 1
			if used >= CarjackBalance.GAWK_MAX:
				return


## Zeugen eines Klaus am geparkten Auto: Passanten in der Nähe mit Sichtlinie.
func _parked_theft(v: Node3D) -> void:
	var pos := v.global_position
	var found: Array = []
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or not is_instance_valid(ped) or ped.dead or ped.role != "civil" or case_of(ped) != null:
			continue
		if ped.state in [Pedestrian.State.RAGDOLL, Pedestrian.State.KO, Pedestrian.State.STAGGER, Pedestrian.State.GETUP,
				Pedestrian.State.DEAD, Pedestrian.State.FIGHT, Pedestrian.State.SIT]:
			continue
		var dist := _hdist(ped.global_position, pos)
		if dist > CarjackBalance.WITNESS_RADIUS:
			continue
		if not _los(ped.global_position + Vector3(0, CarjackBalance.WITNESS_EYE, 0), pos + Vector3(0, 1.0, 0)):
			continue
		found.append([dist, ped])
	found.sort_custom(func(a, b): return a[0] < b[0])
	var n_used := mini(found.size(), CarjackBalance.WITNESS_MAX)
	for i in n_used:
		var ped: Pedestrian = found[i][1]
		var c := CarjackCase.new()
		c.driver = ped
		c.type = CarjackTypes.pick(_wit_rng.randf())
		c.parked = true
		c.stolen = true
		c.vehicle = v
		c.calls = _wit_rng.randf() < float(CarjackBalance.CALL_CHANCE.get(c.type, 0.0))
		c.door = door_of(v)
		cases.append(c)
		counts["witnesses"] += 1
		_begin(c)


# ====================================================================================================== Takt

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	_clock += delta
	_punch_cd = maxf(_punch_cd - delta, 0.0)
	_watch_t -= delta
	if _watch_t <= 0.0:
		var step := 1.0 / 6.0
		_watch_t = step
		_watch_aim(step)
	for c in cases.duplicate():
		_tick_case(c as CarjackCase, delta)
	for i in range(cases.size() - 1, -1, -1):
		if (cases[i] as CarjackCase).phase == "done":
			cases.remove_at(i)
	_cull_t -= delta
	if _cull_t <= 0.0:
		_cull_t = CarjackBalance.CULL_EVERY
		_cull_retired()
	_update_hud()


func _tick_case(c: CarjackCase, delta: float) -> void:
	if c.phase == "done":
		return
	c.age += delta
	if c.phase == "leaving":
		_tick_leaving(c, delta)
		return
	if not _alive(c.driver):
		if c.phase == "held" and is_instance_valid(c.body):
			c.body.call("release")
		_finish(c, "escaped" if c.phase != "grab" else "driver_down")
		return
	if _driver_down(c):
		if c.phase == "held" and is_instance_valid(c.body):
			c.body.call("keep_held")
		_finish(c, "driver_down")
		return
	if c.call_t >= 0.0:
		c.call_t -= delta
		if c.call_t < 0.0:
			_call_police(c)
	if c.age > CarjackBalance.CASE_MAX_TIME and c.phase != "grab" and c.phase != "reclaim":
		_finish(c, "escaped")
		return
	match c.phase:
		"held":
			_tick_held(c, delta)
		"approach":
			_tick_approach(c, delta)
		"grab":
			_tick_grab(c, delta)
		"armed":
			_tick_armed(c, delta)
		"frozen":
			_tick_frozen(c, delta)
		"flee":
			_tick_flee(c, delta)
		"reenter":
			_tick_reenter(c, delta)
		"reclaim":
			_tick_reclaim(c, delta)


func _driver_down(c: CarjackCase) -> bool:
	var d := c.driver
	return d.dead or d.health <= 0.0 or d.state in [Pedestrian.State.RAGDOLL, Pedestrian.State.KO, Pedestrian.State.STAGGER, Pedestrian.State.DEAD]


## Fall beenden und das Ergebnis melden (nur einmal je Fall).
func _finish(c: CarjackCase, result: String) -> void:
	if c.phase == "done":
		return
	if c.phase == "grab":
		last_grab = c.grab
	if c.phase != "leaving" and c.phase != "reclaim":
		_calm(c.driver)
		_retire(c)
	c.phase = "done"
	_report(c, result)


## Wer mitten im Zielen, Bedrohtsein, Laufen oder Kämpfen stehen bleibt, wird wieder ein normaler Passant (sonst bliebe er in
## diesem Zustand hängen, etwa mit erhobenen Händen ohne Ende).
func _calm(drv: Variant) -> void:
	if _alive(drv) and not (drv as Pedestrian).dead and (drv as Pedestrian).state in [Pedestrian.State.AIM, Pedestrian.State.THREAT, Pedestrian.State.ORDER, Pedestrian.State.FIGHT]:
		(drv as Pedestrian).stand_still(false)


## Hat der Verkehr diesen Passanten neu erzeugt (Fahrer), und nicht der Passanten-Verwalter? Nur die dürfen wir später entfernen.
func _is_extra(drv: Node) -> bool:
	var pm: Variant = game.get("peds")
	if pm == null or drv == null or not is_instance_valid(drv):
		return false
	var list: Variant = (pm as Object).get("peds")
	return typeof(list) == TYPE_ARRAY and not (list as Array).has(drv)


func _retire(c: CarjackCase) -> void:
	if c.parked or not _alive(c.driver) or _retired.has(c.driver) or not _is_extra(c.driver):
		return
	_retired.append(c.driver)


## Fahrer, die längst entkommen und weit weg sind, räumen wir weg (jeder Diebstahl erzeugt einen Passanten, das darf nicht ewig wachsen).
func _cull_retired() -> void:
	var pl := _pl_pos()
	for i in range(_retired.size() - 1, -1, -1):
		var drv: Variant = _retired[i]
		if drv == null or not is_instance_valid(drv):
			_retired.remove_at(i)
			continue
		var ped := drv as Pedestrian
		if ped.is_queued_for_deletion() or case_of(ped) != null:
			continue
		var far := _hdist(ped.global_position, pl) > CarjackBalance.CULL_DISTANCE
		var over := _retired.size() > CarjackBalance.RETIRED_MAX and i < _retired.size() - CarjackBalance.RETIRED_MAX \
				and _hdist(ped.global_position, pl) > CarjackBalance.CULL_NEAR
		if far or over:
			_retired.remove_at(i)
			ped.remove_from_group("pedestrians")
			ped.queue_free()


func _report(c: CarjackCase, result: String) -> void:
	if c.resolved:
		return
	c.resolved = true
	c.result = result
	counts[result] = int(counts.get(result, 0)) + 1
	var v: Node = c.vehicle if is_instance_valid(c.vehicle) else (c.body if is_instance_valid(c.body) else null)
	Events.send("carjack_resolved", {"result": result, "driver": c.driver if _alive(c.driver) else null, "vehicle": v, "type": c.type})


func _call_police(c: CarjackCase) -> void:
	c.call_t = -1.0
	if _clock - _last_call < 8.0:
		return
	_last_call = _clock
	counts["police_calls"] += 1
	GameState.add_attention(CarjackBalance.CALL_ATTENTION)
	_toast("Jemand hat die Polizei gerufen.", "warn")
	Events.send("carjack_police_called", {"pos": c.driver.global_position if _alive(c.driver) else _pl_pos(), "type": c.type})


func _give_up(c: CarjackCase) -> void:
	if _alive(c.driver):
		c.driver.stand_still(false)
	if c.calls and c.call_t >= 0.0:
		_call_police(c)
	_finish(c, "escaped")


# ====================================================================================================== Verfolgen und Zerren

func _tick_approach(c: CarjackCase, delta: float) -> void:
	var drv := c.driver
	var pl := _pl_pos()
	var dist := _hdist(drv.global_position, pl)
	if dist > CarjackBalance.SEE_DISTANCE:
		c.lost += delta
	else:
		c.lost = 0.0
	if c.lost >= CarjackBalance.GIVE_UP_TIME:
		_give_up(c)
		return
	if c.react > 0.0:
		c.react -= delta
		if _alive(drv) and _mode() == "car" and game.get("current_vehicle") != null:
			drv.aim_at((game.get("current_vehicle") as Node3D).global_position + Vector3(0, 1.0, 0))
		return
	c.retarget -= delta
	match _mode():
		"car":
			var car := game.get("current_vehicle") as Node3D
			if car == null:
				return
			var door := door_of(car)
			if c.retarget <= 0.0:
				c.retarget = CarjackBalance.RETARGET_EVERY
				if _hdist(drv.global_position, door) < 9.0:
					drv.walk_path(PackedVector3Array([Vector3(door.x, drv.global_position.y, door.z)]), CarjackBalance.RUN_SPEED)
				else:
					drv.go_to(door, CarjackBalance.RUN_SPEED)
			var speed := Vector2(float(car.get("linear_velocity").x), float(car.get("linear_velocity").z)).length()
			if _hdist(drv.global_position, door) <= CarjackBalance.GRAB_REACH and speed <= CarjackBalance.GRAB_MAX_SPEED \
					and (c.vehicle == null or c.vehicle == car or c.rammed) and active_grab() == null:
				_start_grab(c, car)
		"":
			if c.retarget <= 0.0:
				c.retarget = 1.0
				if drv.state != Pedestrian.State.FIGHT:
					drv.confront(pl, true)
		_:
			if c.retarget <= 0.0:
				c.retarget = CarjackBalance.RETARGET_EVERY
				drv.go_to(pl, CarjackBalance.RUN_SPEED)


func _start_grab(c: CarjackCase, car: Node3D) -> void:
	c.phase = "grab"
	c.vehicle = car
	var pull := float(CarjackBalance.GRAB_PULL_BY_TYPE.get(c.type, 1.0))
	c.grab = CarjackGrab.new(pull, c.regrab)
	last_grab = c.grab
	c.hit_cd = CarjackBalance.FIGHTER_HIT_EVERY
	c.driver.aim_at(car.global_position + Vector3(0, 1.0, 0))
	Sfx.play("thud", -4.0)
	_toast("Der Fahrer zerrt an der Tür!", "warn")
	Events.send("carjack_grab", {"driver": c.driver, "vehicle": car, "type": c.type})


func _tick_grab(c: CarjackCase, delta: float) -> void:
	var drv := c.driver
	var car := game.get("current_vehicle") as Node3D
	if car == null or _mode() != "car":
		c.phase = "approach"            # der Spieler ist nicht mehr im Auto (etwa gestorben): weiter wie zu Fuß
		c.grab = null
		return
	var g := c.grab
	g.step(delta)
	# Der Fahrer hängt an der Tür und bremst das Auto
	var door := door_of(car)
	var p := drv.global_position
	var to := Vector3(door.x - p.x, 0.0, door.z - p.z)
	if to.length() > 0.05:
		drv.global_position += to.normalized() * minf(to.length(), 3.5 * delta)
	drv.aim_at(car.global_position + Vector3(0, 1.0, 0))
	var vel: Vector3 = car.get("linear_velocity")
	car.set("linear_velocity", vel * clampf(1.0 - CarjackBalance.GRAB_DRAG * delta, 0.0, 1.0))
	if c.type == "fighter":
		c.hit_cd -= delta
		if c.hit_cd <= 0.0:
			c.hit_cd = CarjackBalance.FIGHTER_HIT_EVERY
			drv.play_action(&"Punch_Jab")
			Sfx.play_at("punch", drv.global_position + Vector3(0, 1.3, 0), -4.0)
			var pl := game.get("player") as Player
			if pl != null:
				pl.take_damage(CarjackBalance.FIGHTER_HIT_DAMAGE, drv.global_position)
			g.hurt(CarjackBalance.FIGHTER_HIT_PUSH)
	# Der Spieler schlägt oder schießt auf den Fahrer
	if _punch_cd <= 0.0 and not g.is_over() and Input.is_action_just_pressed(KEY_STRIKE) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		strike(c)
	if g.result == "won":
		_grab_won(c, car)
	elif g.result == "lost":
		_grab_lost(c, car)


## Ein Tastendruck im Ringkampf (Leertaste oder E). Auch für Prüfskripte.
func press() -> void:
	var c := active_grab()
	if c != null and c.grab != null:
		c.grab.press()


## Der Spieler schlägt den Fahrer (oder schießt, wenn er eine geladene Waffe hat). Gibt "shot", "punch" oder "" zurück.
func strike(c: CarjackCase = null) -> String:
	if c == null:
		c = active_grab()
	if c == null or c.grab == null or not _alive(c.driver):
		return ""
	_punch_cd = CarjackBalance.GRAB_PUNCH_COOLDOWN
	var drv := c.driver
	var pl := _pl_pos()
	var dir := (drv.global_position - pl)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	if _use_bullet():
		c.grab.shoot()
		counts["shots"] += 1
		var hit_pos := drv.global_position + Vector3(0, 1.3, 0)
		var out: Dictionary = drv.take_shot(dir, CarjackBalance.SHOT_DAMAGE, pl, hit_pos)
		var crime: Node = game.systems.get("crime") if game.get("systems") != null else null
		var audio: Object = crime.get("audio") if crime != null else null
		if audio != null and audio.has_method("shot"):
			audio.call("shot", "pistol", pl + Vector3(0, 1.0, 0))
		Events.send("weapon_fired", {"pos": pl + Vector3(0, 1.0, 0), "dir": dir, "weapon": "pistol", "by": "player", "loudness": 70.0})
		Events.send("crime", {"kind": "shot", "pos": pl, "severity": 40})
		Events.send("carjack_shot", {"pos": hit_pos, "dir": dir, "ped": drv, "by": "player", "killed": bool(out.get("killed", false))})
		if bool(out.get("killed", false)):
			Events.send("crime", {"kind": "kill", "pos": drv.global_position, "severity": 100})
		else:
			drv.aim_at(_pl_pos())
		return "shot"
	c.grab.punch()
	Sfx.play("punch", -4.0)
	drv.take_hit(dir, Balance.PUNCH_DAMAGE, pl)
	if _alive(drv) and not _driver_down(c):
		var car := game.get("current_vehicle") as Node3D
		drv.aim_at((car.global_position if car != null else pl) + Vector3(0, 1.0, 0))
	Events.send("punch_hit", {"target": drv, "dir": dir, "pos": pl})
	return "punch"


## Schuss aus dem Auto: nimmt eine Patrone aus dem Magazin einer Waffe des Spielers (Überfall-System), wenn es eine gibt.
func _use_bullet() -> bool:
	var systems: Dictionary = game.get("systems") if game.get("systems") != null else {}
	var crime: Node = systems.get("crime")
	if crime == null:
		return false
	var armory: Object = crime.get("armory")
	if armory == null:
		return false
	var ammo: Variant = armory.get("ammo")
	if typeof(ammo) != TYPE_DICTIONARY:
		return false
	for id in ammo:
		var e: Dictionary = ammo[id]
		if int(e.get("mag", 0)) > 0:
			e["mag"] = int(e["mag"]) - 1
			return true
	return false


func _grab_won(c: CarjackCase, car: Node3D) -> void:
	var drv := c.driver
	last_grab = c.grab
	var away := drv.global_position - car.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.LEFT
	Sfx.play_at("punch", drv.global_position + Vector3(0, 1.2, 0), -2.0)
	drv.take_hit(away, CarjackBalance.WIN_DAMAGE, _pl_pos())
	if _alive(drv) and not _driver_down(c):
		drv.confront(_pl_pos(), false)
	_toast("Du hast den Fahrer abgewehrt.", "gain")
	_finish(c, "escaped")


func _grab_lost(c: CarjackCase, car: Node3D) -> void:
	var drv := c.driver
	last_grab = c.grab
	if game.has_method("exit_vehicle") and game.get("current_vehicle") != null:
		game.call("exit_vehicle")
	var pl := game.get("player") as Player
	if pl != null:
		pl.take_damage(CarjackBalance.PULL_DAMAGE, drv.global_position)
		pl.begin_stand_up(CarjackBalance.PULL_STUN)
		pl.damage_shake = 1.0
	if game.get("hud") != null:
		game.hud.damage_flash(CarjackBalance.PULL_FLASH)
	Sfx.play("thud", -2.0)
	_toast("Der Fahrer hat dich aus dem Auto gezerrt!", "loss")
	if car != null and car.has_meta("carjack_owner") == false:
		car.set_meta("carjack_owner", drv)
	c.phase = "reclaim"
	c.reclaim_t = 0.0
	c.retarget = 0.0
	if _alive(drv):
		drv.go_to(door_of(car), 2.2)
	_report(c, "pulled_out")


func _tick_reclaim(c: CarjackCase, delta: float) -> void:
	var drv := c.driver
	var car := c.vehicle
	if car == null or not is_instance_valid(car):
		_finish(c, "pulled_out")
		return
	c.reclaim_t += delta
	c.retarget -= delta
	var door := door_of(car)
	if c.retarget <= 0.0:
		c.retarget = CarjackBalance.RETARGET_EVERY
		drv.walk_path(PackedVector3Array([Vector3(door.x, drv.global_position.y, door.z)]), 2.4)
	if (_hdist(drv.global_position, door) <= 1.0 and c.reclaim_t >= CarjackBalance.OWNER_MIN) or c.reclaim_t >= CarjackBalance.OWNER_AFTER_PULL:
		_owner_drives_off(c, car)


## Der Fahrer steigt ein und fährt davon: sein Passant verschwindet, das Auto rollt geradeaus und ist nach einer Weile weg.
func _owner_drives_off(c: CarjackCase, car: Node3D) -> void:
	if _alive(c.driver):
		c.driver.visible = false
		c.driver.process_mode = Node.PROCESS_MODE_DISABLED
		c.driver.remove_from_group("pedestrians")
		c.driver.queue_free()
	if car != null and is_instance_valid(car) and car != game.get("current_vehicle"):
		car.remove_from_group("vehicles")
		car.set("driven", true)
		car.set("test_input", Vector2(1.0, 0.0))
		c.phase = "leaving"
		c.leave_t = CarjackBalance.OWNER_DRIVE_AWAY
		Sfx.play_at("thud", car.global_position, -6.0)
	else:
		c.phase = "done"


func _tick_leaving(c: CarjackCase, delta: float) -> void:
	c.leave_t -= delta
	var car := c.vehicle
	if car == null or not is_instance_valid(car):
		c.phase = "done"
		return
	if car == game.get("current_vehicle"):
		_free_control(car)
		c.phase = "done"
		return
	if c.leave_t <= 0.0:
		car.queue_free()
		c.phase = "done"


# ====================================================================================================== Bewaffneter Fahrer

func _tick_armed(c: CarjackCase, delta: float) -> void:
	var drv := c.driver
	var pl := _pl_pos()
	var dist := _hdist(drv.global_position, pl)
	if dist > CarjackBalance.ARMED_GIVE_UP:
		c.lost += delta
		if c.lost >= CarjackBalance.GIVE_UP_TIME:
			_give_up(c)
			return
	else:
		c.lost = 0.0
	var chest := drv.global_position + Vector3(0, 1.35, 0)
	var target := pl + Vector3(0, 1.0, 0)
	if dist <= CarjackBalance.ARMED_RANGE and _los(chest, target):
		drv.aim_at(target)
		c.warn += delta
		c.fire_cd -= delta
		if c.warn >= CarjackBalance.ARMED_WARN and c.fire_cd <= 0.0:
			_armed_fire(c, chest, target, dist)
	else:
		c.warn = 0.0
		c.retarget -= delta
		if c.retarget <= 0.0:
			c.retarget = CarjackBalance.RETARGET_EVERY * 3.0
			drv.go_to(pl, 3.0)


func _armed_fire(c: CarjackCase, from: Vector3, target: Vector3, dist: float) -> void:
	var drv := c.driver
	c.fire_cd = CarjackBalance.ARMED_INTERVAL
	drv.flash_gun()
	var span := maxf(CarjackBalance.ARMED_RANGE - CarjackBalance.ARMED_HIT_NEAR_DIST, 0.1)
	var chance := lerpf(CarjackBalance.ARMED_HIT_NEAR, CarjackBalance.ARMED_HIT_FAR, clampf((dist - CarjackBalance.ARMED_HIT_NEAR_DIST) / span, 0.0, 1.0))
	if _mode() == "car":
		chance *= CarjackBalance.ARMED_HIT_VEHICLE
	var hit := _armed_rng.randf() < chance
	var dir := (target - from).normalized()
	if hit:
		var pl := game.get("player") as Player
		if pl != null:
			pl.take_damage(CarjackBalance.ARMED_DAMAGE, drv.global_position)
		if game.get("hud") != null:
			game.hud.damage_flash(0.3)
	var systems: Dictionary = game.get("systems") if game.get("systems") != null else {}
	var crime: Node = systems.get("crime")
	var audio: Object = crime.get("audio") if crime != null else null
	if audio != null and audio.has_method("shot"):
		audio.call("shot", "pistol", from)
	counts["shots"] += 1
	Events.send("carjack_shot", {"pos": from, "dir": dir, "ped": drv, "by": "driver", "hit": hit})
	# Die Umgebung hört den Knall (eigener Ruf statt `weapon_fired`, das als Schuss des Spielers gezählt würde)
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped != null and ped != drv and not ped.dead and ped.global_position.distance_to(from) < CarjackBalance.ARMED_LOUDNESS:
			ped.panic(from)


# ====================================================================================================== Erstarrt, Flucht, Bedrohung

func _tick_frozen(c: CarjackCase, delta: float) -> void:
	c.frozen_t -= delta
	if c.frozen_t <= 0.0:
		if _alive(c.driver) and c.driver.state == Pedestrian.State.THREAT:
			c.driver.release_threat()
		_flee(c)


func _tick_flee(c: CarjackCase, delta: float) -> void:
	c.flee_t += delta
	var dist := _hdist(c.driver.global_position, _pl_pos())
	if dist > CarjackBalance.FLEE_FAR or c.flee_t > CarjackBalance.FLEE_MAX:
		_finish(c, "escaped")


## Wie lange liegt der Blick mit gezogener Waffe auf einem Auto des Verkehrs? Nach `THREAT_HOLD` hält es an.
func _watch_aim(step: float) -> void:
	var pl := game.get("player") as Player
	_refresh_held(pl)
	var aiming := pl != null and ((pl.weapon_drawn and pl.aiming) or test_aim) and _mode() == "" and not GameState.down and pl.active
	var body: Node = null
	if aiming:
		var cam := pl.camera
		var from := cam.global_position
		var dir := -cam.global_transform.basis.z
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * CarjackBalance.THREAT_RANGE, 1 | 4)
		q.exclude = [pl.get_rid()]
		var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var col := hit["collider"] as Node
			if col != null and col.has_method("hold") and col.has_method("driver_seed") and not bool(col.get("held")):
				body = col
	if body != null and body == _aim_body:
		_aim_t += step
		_aim_gap = 0.0
	elif body != null:
		_aim_body = body
		_aim_t = step
		_aim_gap = 0.0
	else:
		_aim_gap += step
		if _aim_gap > CarjackBalance.AIM_MEMORY:
			_aim_body = null
			_aim_t = 0.0
	if _aim_body != null and _aim_t >= CarjackBalance.THREAT_HOLD:
		var b := _aim_body
		_aim_body = null
		_aim_t = 0.0
		hold_up(b)


## Das Auto wird bedroht (der Blick lag lang genug darauf). Auch für Prüfskripte und Testmenü.
func hold_up(body: Node) -> CarjackCase:
	if not enabled or body == null or not body.has_method("hold") or bool(body.get("held")):
		return null
	if body.has_method("emergency_kind") and String(body.call("emergency_kind")) != "":
		# Auftrag 56: Einsatzkräfte heben nicht die Hände. Der Wagen hält, die Besatzung steigt aus; was sie tut, regelt `wanted`
		if bool(body.call("crew_alarm")):
			_toast("Die Besatzung springt heraus!", "warn")
		return null
	var vid := int(body.call("vehicle_id"))
	var type := type_for(int(body.call("driver_seed")), vid)
	if not bool(body.call("hold")):
		return null
	var drv := body.call("exit_driver") as Pedestrian
	if drv == null:
		body.call("release")
		return null
	var c := CarjackCase.new()
	c.driver = drv
	c.type = type
	c.vehicle_id = vid
	c.body = body as Node3D
	c.calls = _unit(int(body.call("driver_seed")), 0x51ED) < float(CarjackBalance.CALL_CHANCE.get(type, 0.0))
	cases.append(c)
	counts["held_up"] += 1
	var pl := _pl_pos()
	if type == "armed":
		# Der Bewaffnete lässt sich nicht bedrohen: Er steigt aus und zielt zurück.
		body.set("held", false)
		c.phase = "armed"
		drv.build_gun()
		drv.aim_at(pl + Vector3(0, 1.2, 0))
		_toast("Der Fahrer greift zur Waffe!", "warn")
	else:
		c.phase = "held"
		drv.threaten(pl)
		drv.threat_left = INF
		_toast("Fahrer hält an. Hände hoch.", "info")
	Events.send("carjack_held", {"driver": drv, "vehicle": body, "type": type})
	return c


func _tick_held(c: CarjackCase, delta: float) -> void:
	var body := c.body
	if body == null or not is_instance_valid(body):
		_flee(c)                          # das Auto ist weg (aus der Welt genommen): der Fahrer läuft weg statt ewig die Hände hochzuhalten
		return
	body.call("keep_held")
	c.lost += delta                       # `_refresh_held` setzt es zurück, solange die Waffe auf ihn zeigt
	if c.age > CarjackBalance.HELD_HANDS_MAX or c.lost > CarjackBalance.THREAT_LOST:
		_held_snap(c)


## Solange der Spieler mit gezogener Waffe in Richtung eines bedrohten Fahrers schaut (grob, ohne Strahl), bleibt dieser still.
func _refresh_held(pl: Player) -> void:
	if pl == null or not (pl.weapon_drawn or test_aim) or _mode() != "" or GameState.down:
		return
	var cam := pl.camera
	var fwd := -cam.global_transform.basis.z
	for c in cases:
		var cc := c as CarjackCase
		if cc.phase != "held" or not _alive(cc.driver):
			continue
		var to := cc.driver.global_position + Vector3(0, 1.0, 0) - cam.global_position
		if to.length() <= CarjackBalance.THREAT_RANGE * 1.5 and to.length() > 0.1 and fwd.dot(to.normalized()) > 0.6:
			cc.lost = 0.0


## Die Waffe ist weg (oder die Zeit ist um): Wütende und Kämpfer greifen an, die anderen steigen wieder ein.
func _held_snap(c: CarjackCase) -> void:
	var drv := c.driver
	if _alive(drv) and drv.state == Pedestrian.State.THREAT:
		drv.release_threat()
	if CarjackTypes.attacks(c.type):
		c.phase = "approach"
		c.retarget = 0.0
		c.lost = 0.0
		c.age = 0.0
		return
	c.phase = "reenter"
	c.reclaim_t = 0.0
	c.retarget = 0.0


func _tick_reenter(c: CarjackCase, delta: float) -> void:
	var body := c.body
	var drv := c.driver
	if body == null or not is_instance_valid(body):
		_flee(c)
		return
	c.reclaim_t += delta
	c.retarget -= delta
	var door: Vector3 = body.global_transform * Vector3(-1.6, 0.0, 0.0)
	if c.retarget <= 0.0:
		c.retarget = CarjackBalance.RETARGET_EVERY
		drv.walk_path(PackedVector3Array([Vector3(door.x, drv.global_position.y, door.z)]), 2.2)
	if _hdist(drv.global_position, door) <= 1.1 or c.reclaim_t > 8.0:
		drv.visible = false
		drv.remove_from_group("pedestrians")
		drv.queue_free()
		body.call("driver_back")
		body.call("release")
		c.phase = "done"
		_report(c, "escaped")


# ====================================================================================================== Anzeige

func _update_hud() -> void:
	var g := active_grab()
	if g != null and g.grab != null:
		var col := Glass.MONEY_CLEAN if g.grab.progress > 0.55 else (Glass.MONEY_DIRTY if g.grab.progress > 0.25 else Glass.DANGER)
		hud_ui.set_bar(true, "Der Fahrer zerrt dich raus!", g.grab.progress,
				"Leertaste oder E hämmern  ·  Linke Maustaste schlagen oder schießen", col)
		hud_ui.set_hint("")
		return
	if _aim_body != null and _aim_t > 0.0:
		hud_ui.set_bar(true, "Fahrer bedrohen …", _aim_t / CarjackBalance.THREAT_HOLD, "", Glass.ACCENT)
	else:
		hud_ui.set_bar(false)
	var pl := game.get("player") as Player
	var hint := ""
	if pl != null and pl.focus_target != null:
		for c in cases:
			var cc := c as CarjackCase
			if cc.phase == "held" and cc.body != null and pl.focus_target == cc.body:
				hint = "Fahrer bedroht: E  Auto nehmen, er wehrt sich nicht"
	hud_ui.set_hint(hint)


func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event.is_action_pressed("jump") or event.is_action_pressed("interact"):
		var c := active_grab()
		if c == null or c.grab == null:
			return
		c.grab.press()
		if event.is_action_pressed("interact"):
			get_viewport().set_input_as_handled()        # E soll im Ringkampf nicht aus dem Auto aussteigen lassen


func _abort_all() -> void:
	for c in cases:
		_restore(c as CarjackCase)
	cases.clear()
	_aim_body = null
	_aim_t = 0.0
	hud_ui.set_bar(false)
	hud_ui.set_hint("")


## Ein Fall wird abgebrochen (Tod, Aufgeben, Festnahme, neues Spiel): Fahrer und Auto kehren in einen normalen Zustand zurück.
func _restore(c: CarjackCase) -> void:
	var drv := c.driver
	match c.phase:
		"held", "reenter":
			# unter Waffengewalt ausgestiegen: der Fahrer sitzt wieder im Auto, es fährt weiter
			var body := c.body
			if body != null and is_instance_valid(body):
				if _alive(drv):
					drv.remove_from_group("pedestrians")
					drv.queue_free()
					body.call("driver_back")
				body.call("release")
			else:
				_calm(drv)
		"leaving":
			var car := c.vehicle
			if car != null and is_instance_valid(car) and car != game.get("current_vehicle"):
				car.queue_free()
		_:
			_calm(drv)
	if c.phase != "done":
		_retire(c)


## Ein Auto, das jemand ohne Fahrer „von Hand“ gesteuert hat (`test_input`), gehört wieder der Tastatur.
func _free_control(car: Node) -> void:
	if car != null and is_instance_valid(car) and car.get("test_input") != null:
		car.set("test_input", Vector2(INF, 0))


# ====================================================================================================== Testmenü

func _on_cheats_collect(d: Dictionary) -> void:
	var add: Callable = d.get("add", Callable())
	if not add.is_valid():
		return
	var names := {"angry": "wütendem", "scared": "ängstlichem", "fighter": "kämpferischem", "armed": "bewaffnetem", "frozen": "erstarrtem"}
	for type in ["angry", "scared", "fighter", "armed", "frozen"]:
		var t: String = type
		add.call("Autoraub", "Auto mit %s Fahrer erzeugen" % names[t], func() -> String:
			var body := spawn_test_car(t)
			if body == null:
				return "Kein Platz für ein Auto (näher an die Straße gehen)"
			return "%s Fahrer: Auto steht vor dir (E nehmen, oder mit gezogener Waffe zielen)" % CarjackTypes.label(t))


## Ein stehendes Auto mit dem Fahrer-Typ `type` auf der Straße vor dem Spieler (Testmenü, Prüfskripte). Gibt den Körper zurück.
func spawn_test_car(type: String) -> Node3D:
	var systems: Dictionary = game.get("systems") if game.get("systems") != null else {}
	var traffic: Node = systems.get("traffic")
	if traffic == null or not traffic.has_method("spawn_standing_car"):
		return null
	var pl := game.get("player") as Player
	var origin: Vector3 = _pl_pos()
	var fwd := -pl.global_transform.basis.z if pl != null else Vector3.FORWARD
	var body := traffic.call("spawn_standing_car", origin + fwd * 8.0) as Node3D
	if body != null and body.has_method("vehicle_id"):
		if forced_types.size() > 32:
			forced_types.clear()          # nur Testautos; die Liste wächst sonst mit jedem Klick im Testmenü
		forced_types[int(body.call("vehicle_id"))] = type
	return body
