class_name RiverSwim
extends RefCounted
## Der Spieler im Rhein (Auftrag 67, docs/wasser.md). Hängt als `player.ride` am Spieler, solange er schwimmt: `Player` ruft `move()` statt zu
## laufen, `main.player_mode()` meldet „swim“, und alles, was nur zu Fuß geht (Waffen, Handel, Zugreifen), bleibt damit von selbst aus.
## Die Augen liegen knapp über dem Wasserspiegel, der Fluss trägt ihn mit, und an Treppen, Leitern und Reifen kommt er heraus: mit E, oder
## indem er einfach darauf zuschwimmt. Ertrinken gibt es nicht, nach einer Weile wird er nur langsamer.

const B := preload("res://scripts/details/water/water_balance.gd")
const EYE := 1.68
## Hinausklettern: Zeit 0..1, Abstand vom Ufer (m, + = Land), Höhe der Füße, wie weit er sich duckt
const CLIMB := [[0.0, -0.74, -9.0, 0.0], [0.14, -0.72, -3.35, 0.0], [0.62, -0.56, -0.62, 0.05], [0.78, -0.16, 0.42, 0.34], [0.89, 0.42, 0.74, 0.5], [1.0, 1.05, 0.14, 0.12]]
const RUNGS := 0.3                          # Abstand der Leitersprossen (tools/riverside.py)

var mode := "swim"                          # `main.player_mode()`
var game: Node
var player: CharacterBody3D
var vel := Vector3.ZERO
var time := 0.0                             # so lange schon im Wasser
var climbing := {}                          # der Ausstieg, an dem er gerade hinausklettert
var u := 0.0
var under := 0.0                            # 0 Kopf oben .. 1 ganz unter Wasser (Bild)
var stats := {"entered": 0, "left": 0, "moved": 0}
var _set_pos := Vector3.ZERO
var _from := Vector3.ZERO
var _phase := 0.0
var _beat := 0
var _stroke := 0.0                          # 0 Wassertreten .. 1 zieht durch
var _push := 0.0                            # so lange schwimmt er schon auf den Ausstieg zu
var _said := false
var _ring_t := 0.0
var _clock := 0.0
var _hand_at: Array = [Vector3.ZERO, Vector3.ZERO]
var _wet_hands := 0.0


static func can_start(p: CharacterBody3D) -> bool:
	return bool(p.get("active")) and p.get("ride") == null and not bool(p.get("climbing")) and p.global_position.y < B.LEVEL - B.START_DEPTH and WaterArea.inside(p.global_position)


func start(g: Node) -> void:
	game = g
	player = g.player
	player.ride = self
	vel = player.velocity
	time = 0.0
	climbing = {}
	_push = 0.0
	_clock = randf() * 10.0
	_set_pos = player.global_position
	player.last_fall_speed = 0.0
	player.punch_kind = ""
	_stow()
	_net(false)
	stats["entered"] += 1
	Events.send("swim_started", {"pos": player.global_position})
	if not _said:
		_said = true
		game.hud.toast("Schwimm zu einer Leiter, einem Reifen oder einer Treppe am Ufer", "info")


## Waffe, Handy und Getragenes weg: Im Wasser braucht er beide Hände.
func _stow() -> void:
	var crime: Variant = game.systems.get("crime")
	if crime != null and is_instance_valid(crime) and crime.armory != null and crime.armory.armed():
		crime.armory.holster()
	var deal: Variant = game.systems.get("deal")
	if deal != null and is_instance_valid(deal) and deal.get("phone") != null and deal.phone._open:
		deal.phone.close()
	elif player.hands.mode == Hands.Mode.PHONE:
		player.hands.stop_phone()
	var act: Variant = game.systems.get("actions")
	if act != null and is_instance_valid(act) and act.get("throwing") != null and act.throwing.carry != null and act.throwing.carry.holding():
		act.throwing.carry.drop_all()
	player.hands.stop_smoke()


func _net(on: bool) -> void:
	var n: Variant = game.get("safety")
	if n != null and n is Object and is_instance_valid(n):
		n.set("enabled", on)


func grounded() -> bool:
	return false                                      # keine Schritte, kein Wippen, kein Aufprall


func tired() -> float:
	return smoothstep(B.TIRED_FROM, B.TIRED_FULL, time)


func move(p: CharacterBody3D, delta: float, wish: Vector3, _speed: float, acting: bool) -> void:
	if p.global_position.distance_to(_set_pos) > 2.5:
		leave(false)                                  # versetzt (Festnahme, Neues Spiel, Testmenü)
		return
	_clock += delta
	time += delta
	p.punch_cooldown = 0.4                            # im Wasser schlägt niemand
	p.last_fall_speed = 0.0
	if not climbing.is_empty():
		_climb(delta)
		return
	var fast: bool = acting and Input.is_action_pressed("sprint") and tired() < 0.6
	var want: Vector3 = wish * (B.SWIM_SPRINT if fast else B.SWIM_SPEED) * lerpf(1.0, B.TIRED_SPEED, tired())
	# Der Zug: Vortrieb kommt stoßweise, dazwischen gleitet er
	_stroke = move_toward(_stroke, 1.0 if wish.length() > 0.1 else 0.0, delta * 2.4)
	_phase += delta / (B.STROKE * (0.76 if fast else 1.0) * (1.0 if _stroke > 0.2 else 1.35))
	var ph := fposmod(_phase, 1.0)
	if floori(_phase + 0.62) != _beat:
		_beat = floori(_phase + 0.62)
		if _stroke > 0.3 and vel.y > -1.5:
			SplashFx.sound(&"swim", p.camera.global_position + Vector3(0, -0.3, 0), -9.0 if fast else -13.0)
			SplashFx.ring(Vector3(p.global_position.x, B.LEVEL + 0.02, p.global_position.z) - p.global_basis.z * 0.5, 2.4, 0.5)
	var surge := 1.0 + 0.32 * sin((ph - 0.38) * TAU) * _stroke
	var stream := WaterArea.flow(p.global_position)
	var rel := vel - stream
	rel.y = 0.0
	rel = rel.move_toward(want * surge, B.SWIM_ACCEL * delta)
	if rel.length() > 2.4:
		rel *= exp(-delta * 2.2)                      # vom Sturz her zu schnell: Das Wasser bremst
	# Höhe: Auftrieb als weiche Feder, nach einem Sprung taucht er kurz unter
	var bob := 0.035 * sin((ph - 0.1) * TAU) * _stroke + 0.02 * sin(_clock * 1.7)
	var y: float = WaterArea.level_at(p.global_position, _clock) + B.EYE_OVER - p.head.position.y + bob - 0.05 * tired()
	var off := y - p.global_position.y
	var vy := vel.y + (off * 13.0 - vel.y * 4.6) * delta if off < 0.6 else vel.y + (7.0 - vel.y * 2.2) * delta
	if off < -0.35:
		vy = vel.y - 9.8 * delta                      # noch in der Luft
	vel = Vector3(rel.x + stream.x, vy, rel.z + stream.z)
	p.velocity = vel
	p.move_and_slide()
	vel = p.velocity
	_set_pos = p.global_position
	_place_hands(ph, delta)
	_seen_from_below(delta)
	_ring_t -= delta
	if _ring_t <= 0.0 and _stroke < 0.3:
		_ring_t = 1.6
		SplashFx.ring(Vector3(p.global_position.x, B.LEVEL + 0.02, p.global_position.z), 1.8, 0.35)
	# Hinaus: Wer auf eine Leiter zuschwimmt oder daran springt, klettert von selbst
	var e := exit_here()
	if e.is_empty() or not acting:
		_push = 0.0
		return
	_push = _push + delta if wish.dot(e["land"]) > 0.45 and vel.y > -1.0 else 0.0
	if _push > 0.35 or Input.is_action_just_pressed("jump"):
		climb_out(e)


## Ausstieg in Reichweite (leer = keiner).
func exit_here() -> Dictionary:
	var e := WaterArea.exit_near(player.global_position)
	if e.is_empty() or player.global_position.y > B.LEVEL:
		return {}
	var at := WaterArea.exit_water(e)
	var d := Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length()
	return e if d < float(B.EXITS[e["kind"]]["reach"]) else {}


func hint(_p: Node) -> String:
	if not climbing.is_empty():
		return ""
	var e := exit_here()
	return String(B.EXITS[e["kind"]]["text"]) if not e.is_empty() else ""


func use(_p: Node) -> void:
	var e := exit_here()
	if climbing.is_empty() and not e.is_empty():
		climb_out(e)


# ------------------------------------------------------------------------------------------------ Hinaus

## Wie `TransitRide.speed_text`: Beim Schwimmen steht kein Tempo da.
func speed_text() -> String:
	return ""


func climb_out(e: Dictionary) -> void:
	climbing = e
	u = 0.0
	_from = player.global_position
	vel = Vector3.ZERO
	player.collision_mask = 0
	SplashFx.sound(&"out", player.camera.global_position, -6.0)
	SplashFx.ring(Vector3(_from.x, B.LEVEL + 0.02, _from.z), 3.2, 0.8)


func _climb(delta: float) -> void:
	var kind := String(climbing["kind"])
	u = minf(u + delta / float(B.EXITS[kind]["time"]), 1.0)
	var at: Vector3 = climbing["at"]
	var land: Vector3 = climbing["land"]
	var to := Vector3.ZERO
	var drop := 0.0
	if kind == "stairs":
		to = _from.lerp(Vector3(at.x, 0, at.z) + land * B.STAIR_V + Vector3(0, B.LEVEL + 0.26, 0), smoothstep(0.0, 1.0, u))
		to.y = lerpf(_from.y, B.LEVEL + 0.27, smoothstep(0.0, 0.85, u))
		var up: Vector3 = -(climbing["along"] as Vector3)                     # Blick die Stufen hinauf
		player.rotation.y = lerp_angle(player.rotation.y, atan2(-up.x, -up.z), 1.0 - exp(-delta * 5.0))
	else:
		var k := _key(u)
		var way := Vector3(at.x, 0, at.z) + land * k.x
		var into := smoothstep(0.0, 0.14, u)
		to = Vector3(lerpf(_from.x, way.x, into), maxf(k.y, _from.y) if k.y > -8.0 else _from.y, lerpf(_from.z, way.z, into))
		drop = k.z
		_climb_hands(kind, at, land)
		var yaw := atan2(-land.x, -land.z)
		player.rotation.y = lerp_angle(player.rotation.y, yaw, 1.0 - exp(-delta * 5.0))
		if player.pitch < 0.0 or u > 0.5:
			player.pitch = lerpf(player.pitch, 0.0 if u < 0.7 else -0.12, 1.0 - exp(-delta * 3.0))
	player.velocity = Vector3.ZERO
	player.global_position = to
	player.sit_drop = drop
	_set_pos = to
	under = 0.0
	if u >= 1.0:
		leave(true)


## Weg beim Klettern: weich durch die Stützpunkte von `CLIMB`. x = Abstand, y = Höhe der Füße, z = geduckt.
func _key(t: float) -> Vector3:
	for i in range(1, CLIMB.size()):
		if t <= float(CLIMB[i][0]):
			var a: Array = CLIMB[i - 1]
			var b: Array = CLIMB[i]
			var p0: Array = CLIMB[maxi(i - 2, 0)]
			var p1: Array = CLIMB[mini(i + 1, CLIMB.size() - 1)]
			var k := (t - float(a[0])) / (float(b[0]) - float(a[0]))
			var ya := _from.y if i == 1 else float(a[2])
			return Vector3(lerpf(a[1], b[1], smoothstep(0.0, 1.0, k)) if i < 3 else cubic_interpolate(a[1], b[1], p0[1], p1[1], k), \
				lerpf(ya, b[2], k * k if i == 1 else k) if i < 4 else cubic_interpolate(ya, b[2], p0[2], p1[2], k), lerpf(a[3], b[3], smoothstep(0.0, 1.0, k)))
	return Vector3(CLIMB[-1][1], CLIMB[-1][2], CLIMB[-1][3])


## Eine Hand nach der anderen: Sprossen bzw. Reifen und Kante, am Ende das Geländer.
func _climb_hands(kind: String, at: Vector3, land: Vector3) -> void:
	var right := land.cross(Vector3.UP)
	var eye: float = player.global_position.y + player.head.position.y
	for i in 2:
		var sx := -1.0 if i == 0 else 1.0
		var grip := {}
		var press := 0.0
		var goal := Vector3.ZERO
		if u > 0.5 + 0.05 * i:
			goal = at + land * B.RAIL_OFF + right * sx * 0.24 + Vector3(0, B.RAIL_TOP, 0)
			press = smoothstep(0.62, 0.78, u)
		else:
			var step := RUNGS * 2.0
			var over := eye + 0.3 - (step * 0.5 if i == 1 else 0.0)
			goal = at - land * 0.1 + right * sx * (0.14 if kind == "ladder" else 0.2)
			goal.y = clampf(floorf((over - B.LEVEL) / step) * step + B.LEVEL + (step * 0.5 if i == 1 else 0.0), B.LEVEL + 0.1, B.QUAY_TOP + 0.04)
			if kind == "tyre" and goal.y > B.LEVEL + 1.3:
				goal = at + right * sx * 0.2 + Vector3(0, 0.14, 0)      # über dem Reifen kommt gleich die Kante
		if _hand_at[i] == Vector3.ZERO:
			_hand_at[i] = goal
		_hand_at[i] = (_hand_at[i] as Vector3).lerp(goal, 1.0 - exp(-player.get_physics_process_delta_time() * 13.0))
		grip = {"at": _hand_at[i], "up": Vector3.UP}
		var w := smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.86, 0.96, u))
		if w > 0.0:
			player.hands.pin(i, ClimbHands.pose(i, grip, land, press, 0.03), w, u > 0.86)
		else:
			player.hands.unpin(i)


## Brustschwimmen aus den Augen gesehen: Hände vor, außen herum, unter die Brust. Die Hände stehen in der Welt auf Höhe des Wassers.
func _place_hands(ph: float, _delta: float) -> void:
	if vel.y < -2.0:
		return
	_wet_hands = move_toward(_wet_hands, 1.0, _delta * 2.5)
	var eye: Vector3 = player.camera.global_position
	var fwd: Vector3 = -player.global_basis.z
	var right: Vector3 = player.global_basis.x
	for i in 2:
		var sx := -1.0 if i == 0 else 1.0
		var reach := smoothstep(0.0, 0.3, ph) * (1.0 - smoothstep(0.42, 0.8, ph))
		var out := smoothstep(0.34, 0.62, ph) * (1.0 - smoothstep(0.72, 0.98, ph))
		var swim := Vector3(0.13 + 0.42 * out, -0.2 - 0.09 * out - 0.05 * (1.0 - reach), 0.33 + 0.33 * reach)
		var t := _clock * 2.1 + i * PI
		var tread := Vector3(0.36 + 0.1 * sin(t), -0.25 + 0.015 * sin(t * 2.0), 0.46 + 0.06 * cos(t))
		var q := tread.lerp(swim, _stroke)
		var at := eye + right * sx * q.x + Vector3(0, q.y, 0) + fwd * q.z
		var turn := 0.25 - 0.95 * out * _stroke
		var fingers := fwd.rotated(Vector3.UP, turn * sx) + Vector3(0, -0.12, 0)
		var up := (Vector3.UP + right * -sx * 0.55 * out * _stroke).normalized()
		player.hands.pin(i, {"at": at, "basis": HandFight.hand_basis(fingers, up), "palm": Vector3(0, -0.02, -0.05), "j": ClimbHands._press_fingers()}, _wet_hands)


func _seen_from_below(delta: float) -> void:
	var deep: float = B.LEVEL - player.camera.global_position.y
	under = move_toward(under, clampf(deep * 8.0, 0.0, 1.0), delta * 9.0)


## Ende: `on_land` er steht am Ufer, sonst hat ihn jemand versetzt.
func leave(on_land: bool) -> void:
	if player.ride != self:
		return
	var was := climbing
	climbing = {}
	player.ride = null
	player.sit_drop = 0.0
	under = 0.0
	_wet_hands = 0.0
	_hand_at = [Vector3.ZERO, Vector3.ZERO]
	player.collision_mask = 1 | 4 | 8 | PhysProps.LAYER
	player.hands.unpin(0)
	player.hands.unpin(1)
	player.velocity = Vector3.ZERO
	player.last_fall_speed = 0.0
	player.was_on_floor = true
	_net(true)
	stats["left" if on_land else "moved"] += 1
	if on_land and not was.is_empty():
		player.landing_dip = -0.1 if String(was["kind"]) != "stairs" else 0.0
		SplashFx.drops(player.global_position + Vector3(0, 0.4, 0), 0.6)
	Events.send("swim_ended", {"pos": player.global_position, "on_land": on_land})


## Wer im Wasser speichert, steht nach dem Laden oben am Kai.
func save_point() -> Vector3:
	var sh := WaterArea.shore(player.global_position)
	return (sh["at"] as Vector3) + (sh["land"] as Vector3) * 1.5 + Vector3(0, 0.2, 0) if not sh.is_empty() else Vector3.INF
