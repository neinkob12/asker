class_name ClimbSystem
extends Node
## Klettern (docs/klettern.md): Leertaste vor einem Hindernis. `Player` fragt dieses System über seinen Haken `climb`, bevor er springt; solange
## die Tour läuft, führt es Füße, Augen und Hände (`ClimbPath`, `ClimbHands`). Ohne das System springt der Spieler wie früher.
## Ereignisse: `climb_started` {kind, height, body}, `climb_ended` {kind, done, why}.

const B := preload("res://scripts/climb/climb_balance.gd")
const FILE := "user://klettern.cfg"

var game: Node
var player: CharacterBody3D
var path: ClimbPath = null
var u := 0.0
var stats := {"vault": 0, "mantle": 0, "high": 0, "aborted": 0}
var last_why := ""
var npcs: Node = null                   # Verfolger und Fliehende (`ClimbPeople`)

var _body: Object = null
var _body_xf := Transform3D.IDENTITY
var _set_pos := Vector3.ZERO
var _known: Array[RID] = []             # Körper, die beim Losklettern schon am Weg standen (Pfosten desselben Zauns, der Spieler selbst)
var _health := 0.0
var _hold := {}                          # was vorher in der Hand war
var _shift := Vector3.ZERO               # Rest eines Versatzes der Kamera nach einem Abbruch (Welt)
var _nod := 0.0                          # Kopfneigung und Rollen (rad); klingen nach dem Klettern aus
var _roll := 0.0
var _landed := [false, false]
var _fall_from := 0.0                    # hinter einem hohen Hindernis losgelassen: Höhe, bis der Boden kommt (0 = nichts offen)
var _bow := 0.0                          # Nicken der Landung (Grad) und sein Tempo
var _bow_v := 0.0
var _gone := [false, false]              # Hand liegt schon hinter den Augen und ist losgelassen
var _said := {}
var _net_was := true
var _refine_t := 0.0
var _hint_seen := false
var _hint_t := 0.0
var _air_from := 0.0                     # Höhe, von der abgesprungen wurde
var _air_try := 0.0


func setup(g: Node) -> void:
	game = g
	name = "System_climb"
	player = g.player
	if String(g.args.get("climb", "1")) == "0":
		B.enabled = false
	if not B.enabled:
		return
	player.climb = self
	Controls.add_help(B.HELP)
	npcs = ClimbPeople.new()
	npcs.setup(g)
	add_child(npcs)
	var cfg := ConfigFile.new()
	_hint_seen = cfg.load(FILE) == OK and bool(cfg.get_value("klettern", "hinweis", false))


func _exit_tree() -> void:
	if player != null and is_instance_valid(player) and player.climb == self:
		if active():
			stop("System weg")
		player.climb = null


func active() -> bool:
	return path != null


func grounded() -> bool:
	return false


# ------------------------------------------------------------------------------------------------------------ Anfang

func _process(delta: float) -> void:
	if not B.enabled or player == null or not player.active:
		return
	if _fall_from > 0.0 and not active() and player.is_on_floor() and player.velocity.y > -0.5:      # im Bild des Loslassens gilt noch der alte Bodenkontakt
		_touch_down(_fall_from)
	# Autos in Reichweite bekommen ihre genauere Form, bevor jemand hinaufwill (neue Formen gelten erst im nächsten Schritt der Physik)
	_refine_t -= delta
	if _refine_t <= 0.0:
		_refine_t = 0.2
		_refine_near(player.global_position, 4.5)
	if not _hint_seen and not active():
		_hint_t -= delta
		if _hint_t <= 0.0:
			_hint_t = 0.4
			if _may_start() and player.is_on_floor() and not look().is_empty():
				_hint_done()
				if game.hud != null:
					game.hud.toast(B.HINT)


func _hint_done() -> void:
	_hint_seen = true
	if OS.get_cmdline_args().has("--script") or DisplayServer.get_name() == "headless":
		return
	var cfg := ConfigFile.new()
	cfg.set_value("klettern", "hinweis", true)
	cfg.save(FILE)


func _refine_near(at: Vector3, radius: float) -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = radius
	q.shape = s
	q.transform.origin = at + Vector3(0, 0.8, 0)
	q.collision_mask = 1 | 4
	for hit in player.get_world_3d().direct_space_state.intersect_shape(q, 24):
		CarProfile.refine(hit["collider"])


func _map() -> RID:
	return player.get_world_3d().navigation_map


## Darf gerade geklettert werden (Hände frei, nichts anderes im Gang)?
func _may_start() -> bool:
	if not B.enabled or active() or player.ride != null or not player.can_act() or game.busy_scene or game.player_mode() != "":
		return false
	if game.menus != null and game.menus.is_open():
		return false
	var h: Hands = player.hands
	return h.punch_t < 0.0 and (not h.is_busy() or h.mode == Hands.Mode.PHONE)


func _carry() -> Object:
	var act: Variant = game.systems.get("actions")
	return act.throwing.carry if act != null and is_instance_valid(act) else null


## Was liegt vor dem Spieler? (gemessen wie beim Klettern, ohne loszulegen)
func look() -> Dictionary:
	var carry := _carry()
	var one := false
	if carry != null and carry.holding():
		if carry.two_handed():
			return {}
		one = true
	var fwd: Vector3 = -player.global_basis.z
	var v := Vector3(player.velocity.x, 0, player.velocity.z)
	if v.length() > 2.0 and v.normalized().dot(fwd) > 0.5:
		fwd = v.normalized()
	var opts := {"skip": [player.get_rid()], "speed": maxf(v.dot(fwd), 0.0), "map": _map(), "vault_only": one, "wet": true}      # nur der Spieler klettert übers Geländer in den Rhein (Auftrag 67)
	if not player.is_on_floor():
		opts["air"] = true
		opts["ground"] = _air_from
	return ClimbProbe.find(player.get_world_3d().direct_space_state, player.global_position, fwd, opts)


## Vom Spieler jeden Schritt der Physik gerufen, bevor er läuft oder springt. true = das Klettern führt ihn.
func step(delta: float, wish: Vector3) -> bool:
	if active():
		_advance(delta)
		return true
	_shift = _shift.lerp(Vector3.ZERO, 1.0 - exp(-delta * 14.0)) if _shift.length() > 0.002 else Vector3.ZERO
	if player.is_on_floor():
		_air_from = player.global_position.y
		_air_try = 0.0
	if not Input.is_action_pressed("jump") or not _may_start():
		return false
	var fresh := Input.is_action_just_pressed("jump")
	if not fresh:
		# In der Luft genügt es, die Taste zu halten und auf die Kante zuzulaufen
		if player.is_on_floor() or wish.dot(-player.global_basis.z) < 0.3:
			return false
		_air_try -= delta
		if _air_try > 0.0:
			return false
		_air_try = 0.05
	var p := look()
	if p.is_empty():
		return false
	if not fresh and String(p["kind"]) == "vault" and player.velocity.y > 1.0 and float(p["height"]) < 0.45:
		return false                              # der Sprung trägt schon darüber
	return begin(p, delta)


func begin(p: Dictionary, delta := 1.0 / 60.0) -> bool:
	var slow := 1.0
	var act: Variant = game.systems.get("actions")
	var cost := float(B.STAMINA[p["kind"]])
	if act != null and is_instance_valid(act):
		if act.melee.can_spend(cost):
			act.melee.spend(cost)
		elif String(p["kind"]) != "vault":
			slow = B.TIRED
	path = ClimbPath.new(p, player.global_position, player.velocity, slow)
	var hands: Array = p["hands"]
	path.lead = 0 if hands[0] != null else 1
	u = 0.0
	_body = p["body"]
	_body_xf = (_body as Node3D).global_transform
	_set_pos = player.global_position
	_known = _along_the_way()
	_health = GameState.health
	_landed = [false, false]
	_gone = [false, false]
	_said = {}
	last_why = ""
	player.climbing = true
	player.last_fall_speed = 0.0
	_stow()
	_net(false)
	_hint_done()
	stats[path.kind] += 1
	_fall_from = 0.0
	Sfx.play("cloth", -6.0)
	Events.send("climb_started", {"kind": path.kind, "height": p["height"], "body": _body})
	_advance(delta)                                # noch in diesem Schritt los, sonst steht man aus dem Rennen einen Schritt lang still
	return true


## Waffe und Handy weg, ein Ding in der einen Hand bleibt (nur Drüberschwingen).
func _stow() -> void:
	_hold = {}
	var crime: Variant = game.systems.get("crime")
	if crime != null and is_instance_valid(crime) and crime.armory != null and crime.armory.armed():
		_hold["weapon"] = crime.armory.current
		crime.armory.holster()
	var deal: Variant = game.systems.get("deal")
	if deal != null and is_instance_valid(deal) and deal.get("phone") != null and deal.phone._open:
		_hold["phone"] = true
		deal.phone.close()
	elif player.hands.mode == Hands.Mode.PHONE:
		player.hands.stop_phone()


func _take_back() -> void:
	if GameState.down or player.ride != null or not player.active:
		return
	var crime: Variant = game.systems.get("crime")
	if _hold.has("weapon") and crime != null and is_instance_valid(crime) and not crime.armory.armed():
		crime.armory.draw(_hold["weapon"])
	var deal: Variant = game.systems.get("deal")
	if _hold.has("phone") and deal != null and is_instance_valid(deal):
		deal.phone.open()
	_hold = {}


func _net(on: bool) -> void:
	var n: Variant = game.get("safety")
	if n is Object and is_instance_valid(n):
		if not on:
			_net_was = bool(n.get("enabled"))
		n.set("enabled", on and _net_was)


# ------------------------------------------------------------------------------------------------------------ Unterwegs

## Warum es jetzt nicht weitergeht, "" = alles gut.
func _trouble(next: Vector3) -> String:
	if not player.active or player.ride != null or game.player_mode() != "":
		return "weg"
	if player.global_position.distance_to(_set_pos) > B.PUSHED:
		return "versetzt"
	if GameState.down or not player.input_enabled or game.busy_scene:
		return "am Boden"
	if GameState.health < _health - 0.5:
		return "getroffen"
	if not is_instance_valid(_body) or not (_body as Node).is_inside_tree() or (_body as Node).is_queued_for_deletion():
		return "Hindernis weg"
	var now := (_body as Node3D).global_transform
	if now.origin.distance_to(_body_xf.origin) > B.MOVED or now.basis.z.angle_to(_body_xf.basis.z) > 0.05 or now.basis.y.angle_to(_body_xf.basis.y) > 0.05:
		return "Hindernis bewegt"
	if (_body as CollisionObject3D).collision_layer == 0:
		return "Hindernis weg"
	# Ist inzwischen etwas in den Weg gekommen (Auto, umgefallener Kasten)? Die Kapsel ist klein, das Hindernis selbst zählt nicht
	if u > 0.15:
		if not ClimbProbe.fits(player.get_world_3d().direct_space_state, next + Vector3(0, 0.35, 0), _known, 0.2, 0.8):
			return "Weg versperrt"
	return ""


func _along_the_way() -> Array[RID]:
	var out: Array[RID] = [player.get_rid(), (_body as CollisionObject3D).get_rid()]
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.24
	c.height = 0.9
	q.shape = c
	q.collision_mask = B.MASK
	for i in 11:
		q.transform.origin = path.feet_at(i / 10.0) + Vector3(0, 0.82, 0)
		for hit in space.intersect_shape(q, 8):
			if not out.has(hit["rid"]):
				out.append(hit["rid"])
	return out


func _advance(delta: float) -> void:
	var u1 := minf(u + delta / path.time, 1.0)
	var next := path.feet_at(u1)
	var why := _trouble(next)
	if why != "":
		stop(why)
		return
	_health = minf(_health, GameState.health) if GameState.health < _health else GameState.health
	player.velocity = (next - player.global_position) / maxf(delta, 0.001)
	player.global_position = next
	_set_pos = next
	u = u1
	_turn_head(delta)
	_place_hands()
	_sounds()
	if u >= 1.0:
		_finish()


## Der Kopf bleibt in Richtung des Hindernisses (die Hände liegen dort).
func _turn_head(delta: float) -> void:
	var way: Vector3 = path.plan["way"]
	var fwd: Vector3 = -player.global_basis.z
	var off := fwd.signed_angle_to(way, Vector3.UP)
	var limit := deg_to_rad(B.LOOK_YAW)
	if absf(off) > limit:
		player.rotate_y((off - signf(off) * limit) * (1.0 - exp(-delta * 16.0)))


func _place_hands() -> void:
	var grips: Array = path.plan["hands"]
	var into: Vector3 = -(path.plan["n"] as Vector3)
	for i in 2:
		var t := path.hand_times(i)
		if player.hands.pin_passed(i):
			player.hands.drop_pin(i)
			_gone[i] = true
		if _gone[i]:
			continue
		if t.is_empty() or grips[i] == null or u >= float(t[3]):
			player.hands.unpin(i)
			continue
		if u < float(t[0]):
			continue
		var w := smoothstep(float(t[0]), float(t[1]), u) * (1.0 - smoothstep(float(t[2]), float(t[3]), u))
		var pose := ClimbHands.pose(i, grips[i], into, path.press_at(u), minf(0.055, float(path.plan["depth"]) * 0.5))
		player.hands.pin(i, pose, w, u >= float(t[2]))
		if u >= float(t[1]) and not _landed[i]:
			_landed[i] = true
			var car := CarProfile.model_of(_body) != ""
			if i == path.lead or path.kind != "vault":
				Sfx.play("hand_metal" if car else "hand_stone", -3.0 if i == 0 else -6.0)
			if player.hands.motion != null:
				player.hands.motion.push("cam_kick", Vector3(-7.0, 0, 5.0 if i == 1 else -5.0) * HandMotion.amount())


func _once(key: String, at: float) -> bool:
	if u < at or _said.has(key):
		return false
	_said[key] = true
	return true


func _sounds() -> void:
	match path.kind:
		"vault":
			if _once("wisch", 0.45):
				Sfx.play("whoosh", -12.0)
		"mantle":
			if _once("atem", 0.3):
				Sfx.play("effort", -7.0)
			if _once("fuss", 0.72):
				_foot_sound()
			if _once("fuss2", 0.9):
				_foot_sound()
		"high":
			if _once("sprung", 0.11):
				Sfx.step(player.global_position, true)
			if _once("schaben", 0.38):
				Sfx.play("cloth", -5.0)
			if _once("atem", 0.42):
				Sfx.play("effort", -3.0)
			if _once("fuss", 0.8):
				_foot_sound()
			if _once("fuss2", 0.93):
				_foot_sound()


func _foot_sound() -> void:
	if CarProfile.model_of(_body) != "":
		Sfx.play("hand_metal", -8.0)
	else:
		Sfx.step(player.global_position, false)


func _finish() -> void:
	var p := path
	var over := bool(p.plan["over"]) or p.kind == "vault"
	player.landing_dip = -p.drop_at(1.0)              # was dem Blick zum Stehen noch fehlt, holt die Federung auf: kein Sprung nach oben
	_end()
	player.velocity = p.exit_velocity
	var wish: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if not over and wish.length() > 0.3:
		player.velocity = (player.global_basis * Vector3(wish.x, 0, wish.y)).normalized() * 2.2
	var land: Vector3 = p.plan["land"]
	if player.global_position.y - land.y > 0.12 or p.plan.has("wet"):
		player.velocity.y = -1.5                        # der Rest ist ein normaler Fall, die Landung kommt mit dem Boden
		_fall_from = float(p.plan["height"])
	elif over:
		_touch_down(float(p.plan["height"]))
	else:
		player.landing_vel = -B.TOP_DIP
		Sfx.play("land", -11.0)
		_bow_v -= B.TOP_NOD
	_take_back()
	Events.send("climb_ended", {"kind": p.kind, "done": true, "why": ""})


## Beide Füße wieder am Boden: in die Knie, der Kopf nickt nach, die Hände sacken durch, man hört es.
func _touch_down(height: float) -> void:
	_fall_from = 0.0
	var k := clampf((height - 0.5) / 0.6, 0.0, 1.0)
	player.landing_vel = minf(player.landing_vel, -lerpf(B.LAND_DIP[0], B.LAND_DIP[1], k))
	Sfx.play("land", lerpf(-4.0, -1.0, k))
	Sfx.step(player.global_position, true)
	var motion: Variant = player.hands.motion
	if motion != null:
		motion.land(lerpf(0.35, 0.6, k))
	_bow_v -= lerpf(B.LAND_NOD[0], B.LAND_NOD[1], k)


func _end() -> void:
	path = null
	_body = null
	player.climbing = false
	player.hands.unpin(0)
	player.hands.unpin(1)
	_net(true)


## Abbrechen: Vor der Kante fällt man zurück, dahinter ist man fast oben und bleibt es.
func stop(why: String) -> void:
	if not active():
		return
	var p := path
	last_why = why
	stats["aborted"] += 1
	var moved := why == "versetzt" or why == "weg"
	_shift = Vector3.ZERO
	var drop := p.drop_at(u)
	_end()
	if not moved:
		var pos: Vector3 = player.global_position
		var skip: Array[RID] = [player.get_rid()]
		var space := player.get_world_3d().direct_space_state
		var n: Vector3 = p.plan["n"]
		var to := pos
		if not ClimbProbe.fits(space, pos, skip):
			var front: Vector3 = p.plan["front"]
			var back := Vector3(front.x, pos.y, front.z) + n * (ClimbProbe.RADIUS + 0.06)
			var land: Vector3 = p.plan["land"]
			var spots: Array[Vector3] = [Vector3(land.x, maxf(land.y, pos.y), land.z) + Vector3(0, 0.05, 0), back, Vector3(back.x, p.from.y + 0.05, back.z), p.from + Vector3(0, 0.05, 0)]
			if pos.y < float(p.plan["edge"].y) - 0.05:
				spots = [back, Vector3(back.x, p.from.y + 0.05, back.z), p.from + Vector3(0, 0.05, 0)]
			to = p.from + Vector3(0, 0.05, 0)
			for s in spots:
				if ClimbProbe.fits(space, s, skip):
					to = s
					break
		player.global_position = to
		_shift = pos - to - Vector3(0, drop, 0)
		player.velocity = n * 1.1 + Vector3(0, -0.5, 0) if to.distance_to(p.plan["land"]) > 0.4 else Vector3.ZERO
	player.last_fall_speed = 0.0
	_hold.erase("phone")
	if why != "am Boden":
		_take_back()
	Events.send("climb_ended", {"kind": p.kind, "done": false, "why": why})


# ------------------------------------------------------------------------------------------------------------ Kamera

func eye_drop() -> float:
	return path.drop_at(u) if active() else 0.0


## Nach allem, was die Kamera sonst bewegt: Kopfneigung, Rest eines Versatzes, und die Hände noch einmal genau auf ihre Punkte.
func after_camera(camera: Camera3D) -> void:
	if absf(_bow) + absf(_bow_v) > 0.01:
		var b := HandFight.spring(Vector3(_bow, 0, 0), Vector3(_bow_v, 0, 0), Vector3.ZERO, B.LAND_SPRING[0], B.LAND_SPRING[1], player.get_physics_process_delta_time())
		_bow = (b[0] as Vector3).x
		_bow_v = (b[1] as Vector3).x
		camera.rotation.x += deg_to_rad(_bow) * HandMotion.amount()
	if _shift != Vector3.ZERO:
		camera.global_position += _shift
	if not active():
		if absf(_nod) + absf(_roll) > 0.0005:
			var keep := exp(-player.get_physics_process_delta_time() * 9.0)
			_nod *= keep
			_roll *= keep
			camera.rotation.x += _nod
			camera.rotation.z += _roll
		return
	var g := HandMotion.amount()
	# je niedriger die Kante, desto weiter unten liegen die Hände
	var low := B.LOOK_LOW * clampf((0.95 - float(path.plan["height"])) / 0.35, 0.0, 1.0) if path.kind == "mantle" else 0.0
	var want := -float(B.LOOK_DOWN[path.kind]) - low
	var k := path.nod_at(u)
	var most: float = B.NOD_VAULT if path.kind == "vault" else B.NOD + low
	var nod := clampf(want - rad_to_deg(player.pitch), -most, 0.0) * maxf(k, 0.0)
	nod += clampf(B.NOD_UP - rad_to_deg(player.pitch), 0.0, B.NOD_UP) * maxf(-k, 0.0)
	var side := -1.0 if path.lead == 0 else 1.0
	_nod = deg_to_rad(nod) * g
	_roll = deg_to_rad(float(B.ROLL[path.kind]) * path.roll_at(u) * -side) * g
	camera.rotation.x += _nod
	camera.rotation.z += _roll
	player.hands.repin()
