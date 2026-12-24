class_name HandMotion
extends RefCounted
## Bewegung der Ego-Hände, neuer Stand (Auftrag 59, Session „Ego“, Schalter `-- --anim=neu`). Beschreibung: docs/haende.md, „Neue Bewegung“.
##
## Statt Schwingungen (Sinus) und gleichmäßigen Rampen gibt es hier zwei Dinge:
##   * **Haltungen** (Hüfte, Visier, Rennen, Holster, Nachladen), zwischen denen Federn überblenden, und
##   * **Stöße** auf Federn: jeder Schritt, Schuss, jede Landung und Drehung gibt der Waffe einen Impuls, sie schwingt nach ihrem Gewicht aus.
## `Hands` fragt nach der Lage der Waffe (`weapon_frame`) und der freien Hand (`left_pose`); die Griffe bleiben, wie sie sind.
## Waffen ohne Eintrag in `WEAPONS` laufen weiter mit der alten Bewegung. Alle Orte im Kamerabild (m), Winkel in Grad (Nicken, Gieren, Rollen).

## Stärke der Kamerabewegung beim Gehen, Landen, Schießen und bei Treffern (Pausenmenü „Kamerabewegung“): aus, wenig, normal
const COMFORT := [0.0, 0.45, 1.0]
static var comfort := 2
static var _on := -1
const PATH := "user://bewegung.cfg"

const WEAPONS := HandMotionData.WEAPONS
const SHOT := HandMotionData.SHOT
## Nachladen mit Magazin (Anteile der Ladezeit)
const MAG_DROP := 0.13                   # altes Magazin fällt frei heraus
const MAG_SEEN := 0.17                   # die Linke hat das neue in der Hand
const MAG_NEAR := 0.4                    # es steht unter dem Schacht
const MAG_IN := 0.5                      # sitzt (Stoß in die Waffe)
const RACK_ON := 0.64                    # die Linke liegt am Schlitten
const RACK_BACK := 0.72                  # Schlitten hinten
const RACK_GO := 0.745                   # losgelassen: schnellt vor (Stoß)
const LEFT_AWAY := 0.92
const MAG_AXIS := Vector3(0.0, -0.966, 0.259)     # Richtung, in der das Magazin aus dem Griff kommt (Raum der Waffe)
const BELT := Vector3(-0.1, -0.56, -0.24)         # dort holt die Linke das Magazin (unter dem Bild)

const RUN_SPEED := Vector2(5.2, 6.8)     # m/s: ab hier senkt sich die Waffe, dort ist sie unten
const READY_AFTER_SHOT := 0.55           # so lange bleibt sie nach einem Schuss im Rennen oben (s)
const DIP_FREQ := 8.0                    # Tempo (1/s), mit dem der Arm nach dem Schuss etwas zu tief geht und wiederkommt
const CAM_FREQ := 19.0
const AIM_STILL := 0.22                  # Anteil von Nachlauf, Schritten und Atem, der im Visier bleibt
const MAG_LIFE := 0.8
const HAMMER_AT := 0.3                    # s nach dem Schuss (Klang `cock_time` 0,32)

var hands                                # `Hands` (ohne Typ: die beiden kennen sich gegenseitig)
var aim := 0.0                           # wirklicher Anteil des Visiers (Feder, ohne Nachladen)
var run := 0.0
var foot := -1.0                         # Seite des letzten Schritts
var since_shot := 9.0
var reload_t := -1.0
var weight := 0.0                        # Anteil der Nachlade-Haltung
var off_p: Array = [Vector3.ZERO, Vector3.ZERO]        # Übergang: Abstand jeder Hand von ihrer neuen Bahn, klingt ab
var off_r: Array = [Vector3.ZERO, Vector3.ZERO]
var cam_rot := Vector3.ZERO              # Kamera (Grad) und Versatz (m), schon mit `comfort`
var cam_pos := Vector3.ZERO
var ground := true

var _aim_v := 0.0
var _run_v := 0.0
var _off_pv: Array = [Vector3.ZERO, Vector3.ZERO]
var _off_rv: Array = [Vector3.ZERO, Vector3.ZERO]
var _bump := [false, false]
var _step_n := 0
var _speed := 0.0
var _vel := Vector3.ZERO
var _drawing := false
var _breath := 0.0
var _clock := 0.0
var _s := {}                             # Federn: Name → [Ort, Tempo]
var _rng := RandomNumberGenerator.new()
var _mag: MeshInstance3D                 # fallendes Magazin
var _mag_v := Vector3.ZERO
var _mag_age := 9.0
var daily: HandDaily                     # Handy, Übergabe, Joint, Griff nach Dingen
var loading: HandReload                     # Trommel und einzelne Patronen
var _pump_was := -1.0
var path := ""                           # Bahn des laufenden bzw. letzten Hiebs (`HandSwing`)
var since_swing := 9.0
var bounced := false
var swing_p := Vector3.ZERO              # Abstand von der Ruhe nach einem Hieb, klingt ab
var swing_r := Vector3.ZERO
var _swing_pv := Vector3.ZERO
var _swing_rv := Vector3.ZERO
var _swing_now := Transform3D.IDENTITY


func _init(owner = null) -> void:
	hands = owner
	loading = HandReload.new(owner, self)
	daily = HandDaily.new(owner)
	_rng.seed = 5907
	for k in ["lag_p", "lag_r", "walk_p", "walk_r", "kick_p", "kick_r", "shot_p", "shot_r", "dip_r", "body_p", "cam_p", "cam_r", "cam_kick"]:
		_s[k] = [Vector3.ZERO, Vector3.ZERO]


## Standard seit dem Ja des Spielers (23.12.2026); `-- --anim=alt` schaltet auf die alten Bewegungen zurück (zusammen mit denen der Leute).
static func enabled() -> bool:
	if _on < 0:
		_on = 0 if "--anim=alt" in OS.get_cmdline_user_args() else 1
	return _on == 1


## Für Prüfungen und Filme (gilt für Hände, die danach entstehen)
static func force(on: bool) -> void:
	_on = 1 if on else 0


## Pausenmenü „Kamerabewegung“ (nur mit der neuen Bewegung); die Wahl bleibt über das Spiel hinaus gemerkt. Prüfläufe lassen die Datei in Ruhe.
static func setup(main: Node) -> void:
	if not enabled():
		return
	var tool_run := main.get_tree().get_script() != null
	var cfg := ConfigFile.new()
	if not tool_run and cfg.load(PATH) == OK:
		comfort = clampi(int(cfg.get_value("kamera", "bewegung", 2)), 0, 2)
	main.menus.add_pause_toggle("Kamerabewegung", func() -> int: return comfort, func(v: int) -> void:
		comfort = clampi(v, 0, 2)
		if not tool_run:
			cfg.set_value("kamera", "bewegung", comfort)
			cfg.save(PATH), ["aus", "wenig", "normal"])


static func amount() -> float:
	return COMFORT[clampi(comfort, 0, 2)]


func handles(id: String) -> bool:
	return WEAPONS.has(id)


## Die Haltung springt gleich (andere Waffe, Nachladen abgebrochen): Die Hände laufen von dort, wo sie sind, weich hinüber.
func bump() -> void:
	_bump = [true, true]


func _spring(k: String, target: Vector3, freq: float, zeta: float, dt: float) -> Vector3:
	var a := HandFight.spring(_s[k][0], _s[k][1], target, freq, zeta, dt)
	_s[k] = a
	return a[0]


## Stoß von außen (Nachladen, Pumpe)
func push(k: String, v: Vector3) -> void:
	_s[k][1] += v


func _push(k: String, v: Vector3) -> void:
	_s[k][1] += v


func _val(k: String) -> Vector3:
	return _s[k][0]


# ---------------------------------------------------------------------------------------------------- Takt

## Ein Bild weiter. `speed` Lauftempo (m/s), `bob` Schrittphase (ein Schritt je Umlauf, der Fuß setzt bei 3/4 auf), `look` Drehrate der Kamera
## (rad/s: Nicken, Gieren), `vel` Geschwindigkeit des Spielers im Raum der Kamera.
func step(dt: float, speed: float, bob: float, look: Vector2, vel: Vector3, wp: Dictionary) -> void:
	_clock += dt
	since_shot += dt
	since_swing += dt
	var sw := HandFight.spring(swing_p, _swing_pv, Vector3.ZERO, 11.0, 1.0, dt)
	swing_p = sw[0]
	_swing_pv = sw[1]
	sw = HandFight.spring(swing_r, _swing_rv, Vector3.ZERO, 11.0, 1.0, dt)
	swing_r = sw[0]
	_swing_rv = sw[1]
	var d: Dictionary = WEAPONS.get(hands.weapon_id, WEAPONS["pistol"])
	var armed: bool = handles(hands.weapon_id)
	_speed = lerpf(_speed, speed if ground else speed * 0.3, 1.0 - exp(-dt * 9.0))
	var pace := clampf(_speed / 7.4, 0.0, 1.0)
	# Visier und Rennen: Federn ohne Überschwingen, an jeder Stelle umkehrbar
	var a := HandFight.spring(Vector3(aim, 0, 0), Vector3(_aim_v, 0, 0), Vector3(hands.aim_amount if armed and hands.gun_drawn else 0.0, 0, 0), 24.0, 1.0, dt)
	aim = clampf(a[0].x, 0.0, 1.0)
	_aim_v = a[1].x
	var want := smoothstep(RUN_SPEED.x, RUN_SPEED.y, _speed) if ground or run > 0.5 else 0.0
	if since_shot < READY_AFTER_SHOT or since_swing < READY_AFTER_SHOT or hands.swing_t >= 0.0 or hands.windup > 0.0 or hands.aim_amount > 0.1 or reload_t >= 0.0:
		want = 0.0
	a = HandFight.spring(Vector3(run, 0, 0), Vector3(_run_v, 0, 0), Vector3(want, 0, 0), 11.0 if want > run else (45.0 if since_shot < 0.2 else 15.0), 1.0, dt)
	run = clampf(a[0].x, 0.0, 1.0)
	_run_v = a[1].x
	# Schritte: Der Fuß setzt auf, die Waffe sackt nach und kippt zur Standseite
	var n := floori(bob / TAU - 0.75)
	if n != _step_n:
		if absi(n - _step_n) == 1 and ground and pace > 0.05:
			_footfall(pace, d)
		_step_n = n
	var still := lerpf(1.0, AIM_STILL, aim)
	var side := foot * pace
	var gear := float(d["step"])
	var pump: Vector3 = d["pump"]
	var gait := Vector3(side * 0.011, 0.004 * pace, 0.0) * gear
	gait += Vector3(side * pump.x, side * pump.y, -side * pump.z) * run
	_spring("walk_p", gait, lerpf(9.0, 13.0, run), 0.55, dt)
	_spring("walk_r", Vector3(side * 0.6 + run * side * 5.0, -side * 1.0, -side * 2.1) * gear, lerpf(8.0, 12.0, run), 0.5, dt)
	# Drehen: Die Mündung bleibt zurück, holt auf und schwingt durch
	var lag := float(d["lag"])
	var top := float(d["lag_max"])
	var lr := Vector3(clampf(-look.x * lag, -top, top), clampf(-look.y * lag, -top, top), clampf(look.y * lag * 0.7, -top, top))
	_spring("lag_r", lr, float(d["freq"]), 0.5, dt)
	_spring("lag_p", Vector3(clampf(look.y * 0.007, -0.022, 0.022), clampf(-look.x * 0.006, -0.018, 0.018), 0.0), float(d["freq"]) * 0.8, 0.62, dt)
	# Anlaufen, Bremsen, Springen, Fallen: Der Körper ist schneller als der Arm
	var acc := (vel - _vel) / maxf(dt, 0.001)
	_vel = vel
	acc = acc.limit_length(40.0)
	_push("body_p", Vector3(-acc.x * 0.02, 0.0, -acc.z * 0.024) * dt * 10.0)
	_spring("body_p", Vector3(0.0, clampf(-vel.y * 0.005, -0.03, 0.035), 0.0), 10.0, 0.6, dt)
	_spring("kick_p", Vector3.ZERO, float(d["kick_freq"]), float(d["kick_zeta"]) + 0.08, dt)
	_spring("kick_r", Vector3.ZERO, float(d["kick_freq"]), float(d["kick_zeta"]), dt)
	var shot: Dictionary = SHOT.get(hands.weapon_id, SHOT["pistol"])
	_ease("shot_p", float(shot["back"]), float(shot["rise"]), dt)
	_ease("shot_r", float(shot["back"]), float(shot["rise"]), dt)
	_spring("dip_r", Vector3.ZERO, DIP_FREQ, 1.0, dt)
	_breath = fmod(_breath + dt * lerpf(0.26, 0.55, pace), 1.0)
	_step_draw(d)
	_step_reload(dt, wp)
	for i in 2:
		var o := HandFight.spring(off_p[i], _off_pv[i], Vector3.ZERO, 17.0, 1.0, dt)
		off_p[i] = o[0]
		_off_pv[i] = o[1]
		o = HandFight.spring(off_r[i], _off_rv[i], Vector3.ZERO, 17.0, 1.0, dt)
		off_r[i] = o[0]
		_off_rv[i] = o[1]
	_step_camera(dt, bob, pace, vel, still)


func _footfall(pace: float, d: Dictionary) -> void:
	foot = -foot
	var g := float(d["step"]) * pace
	_push("walk_p", Vector3(0.0, -lerpf(0.13, 0.3, run), 0.03) * g)
	_push("walk_r", Vector3(-lerpf(14.0, 42.0, run), 0.0, 9.0 * foot) * g * _rng.randf_range(0.8, 1.2))


## Landung (0..1): Die Hände sacken durch, die Waffe nickt.
## Kraftaufwand mit dem ganzen Körper: `way` −1 geht in die Knie (Heben), +1 stößt nach vorn (Werfen).
func effort(strength: float, way: float) -> void:
	_push("cam_kick", Vector3(-16.0 if way < 0.0 else -26.0, 0.0, 5.0 * foot) * strength * amount())


func land(strength: float) -> void:
	_push("walk_p", Vector3(0.0, -0.75, 0.1) * strength)
	_push("walk_r", Vector3(-85.0, 0.0, 12.0 * foot) * strength)
	_push("cam_kick", Vector3(-24.0, 0.0, 9.0 * foot) * strength * amount())


## Ein Schuss: Die Waffe stößt in die Hand und kippt um das Handgelenk, der Arm drückt sie ruhig zurück. Kein Nachfedern.
func fire() -> void:
	since_shot = 0.0
	if not SHOT.has(hands.weapon_id):
		return
	var d: Dictionary = SHOT[hands.weapon_id]
	var k := lerpf(1.0, 0.85, aim) * _rng.randf_range(0.86, 1.14)
	var s: Vector2 = d["var"]
	var gain := _gain(float(d["back"]), float(d["rise"]))
	_push("shot_p", (d["p"] as Vector3) * k * gain)
	_push("shot_r", ((d["r"] as Vector3) + Vector3(0.0, _rng.randf_range(-1.0, 1.0) * s.x, _rng.randf_range(-1.0, 1.0) * s.y)) * k * gain)
	_push("dip_r", Vector3(-float(d["dip"]) * k * DIP_FREQ * exp(1.0), 0.0, 0.0))
	var cam := float(d["cam"]) * amount() * GunRecoil.strength() * CAM_FREQ * 1.83      # 1,83: Die Feder (0,5) erreicht `cam` als weitesten Weg
	_push("cam_kick", Vector3(1.0, _rng.randf_range(-0.25, 0.25), _rng.randf_range(-0.4, 0.4)) * cam)


## Anstoß, mit dem `_ease` genau 1 weit kommt (steil mit `rise`, zurück mit `back`)
static func _gain(back: float, rise: float) -> float:
	var top := log(rise / back) / (rise - back)
	return (rise - back) / (exp(-back * top) - exp(-rise * top))


## Stoß, der steil ansteigt und ohne Überschwingen zurückgeht (überdämpfte Feder, geschlossene Formel: gleich bei jeder Bildrate)
func _ease(key: String, back: float, rise: float, dt: float) -> void:
	var x: Vector3 = _s[key][0]
	var v: Vector3 = _s[key][1]
	var slow := (v + x * rise) * exp(-back * dt) / (rise - back)
	var fast := (v + x * back) * exp(-rise * dt) / (rise - back)
	_s[key] = [slow - fast, fast * rise - slow * back]


## Getroffen: Der Kopf wird vom Angreifer weg gestoßen. `from` = Richtung zum Angreifer im Raum der Kamera.
func hurt(from: Vector3, strength := 1.0) -> void:
	var dir := from.normalized() if from.length() > 0.01 else Vector3.FORWARD
	_push("cam_kick", Vector3(-dir.z * 70.0, 18.0 * dir.x, 85.0 * dir.x) * strength * amount())
	_push("walk_p", Vector3(-dir.x * 0.5, -0.35, -dir.z * -0.3) * strength)
	_push("walk_r", Vector3(-40.0, 0.0, 60.0 * dir.x) * strength)


func _step_draw(_d: Dictionary) -> void:
	var up: bool = hands.gun_drawn and not hands._holstering
	if up and not _drawing and hands._draw_cur > 0.72:
		_drawing = true                  # oben angekommen: Die Waffe ist schwer, der Arm fängt sie ab
		_push("kick_r", Vector3(70.0, -30.0, -45.0))
		_push("kick_p", Vector3(-0.1, 0.22, -0.25))
	elif not up:
		_drawing = false


func _step_reload(dt: float, wp: Dictionary) -> void:
	var t: float = hands.reload_progress
	var was := reload_t
	reload_t = clampf(t, 0.0, 1.0) if t >= 0.0 else -1.0
	if was >= 0.0 and reload_t < 0.0 and (was < 0.95 or (hands._wp as Dictionary).has("l_shell")):      # die letzte Patrone endet an der Klappe, nicht am Vorderschaft
		bump()                           # abgebrochen
	var kind := String(wp.get("reload", ""))
	if kind == "shells":                     # jede Patrone zählt von vorn: Die Haltung bleibt, solange geladen wird
		weight = move_toward(weight, 1.0 if reload_t >= 0.0 else 0.0, dt / 0.2)
	else:
		weight = smoothstep(0.0, 0.13, reload_t) * (1.0 - smoothstep(0.8, 1.0, reload_t)) if reload_t >= 0.0 else 0.0
	loading.step(was, reload_t, dt, kind)
	if kind != "mag" or not handles(hands.weapon_id):
		return
	if was < tm("drop") and reload_t >= tm("drop"):
		_drop_mag()
		_push("kick_r", Vector3(26.0, 0.0, 34.0))
	if was < tm("in") and reload_t >= tm("in"):
		_push("kick_p", Vector3(0.05, 0.62, 0.0))
		_push("kick_r", Vector3(150.0, 0.0, -60.0))
	if was < tm("on") + 0.02 and reload_t >= tm("on") + 0.02:
		_push("kick_p", Vector3(0.0, 0.0, 0.35))
	if was < tm("go") and reload_t >= tm("go"):
		_push("kick_p", Vector3(0.0, -0.1, -0.7))
		_push("kick_r", Vector3(-170.0, 20.0, 0.0))
	if _mag != null and _mag_age < MAG_LIFE:
		_mag_age += dt
		_mag_v.y -= 9.8 * dt
		_mag.global_position += _mag_v * dt
		_mag.rotate_object_local(Vector3.RIGHT, 3.1 * dt)
		if _mag_age >= MAG_LIFE:
			_mag.visible = false


## Das leere Magazin fällt frei durch die Welt, nicht mit der Kamera.
func _drop_mag() -> void:
	var src: MeshInstance3D = hands._parts.get("Mag") as MeshInstance3D
	if src == null or not src.is_inside_tree():
		return
	if _mag == null or not is_instance_valid(_mag):
		_mag = MeshInstance3D.new()
		_mag.top_level = true
		_mag.layers = 2
		_mag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hands.add_child(_mag)
	_mag.mesh = src.mesh
	_mag.material_override = src.material_override
	_mag.global_transform = src.global_transform
	_mag.visible = true
	_mag_age = 0.0
	var down := (src.global_basis * _mag_axis()).normalized()
	_mag_v = down * 0.7
	var body = hands._player_body
	if body != null and is_instance_valid(body):
		_mag_v += body.get("velocity") as Vector3


func _step_camera(dt: float, bob: float, pace: float, vel: Vector3, still: float) -> void:
	# Kopf: nach jedem Aufsetzen kurz tief, dann hoch über das Standbein (die Kurve ist schief, kein Sinus)
	var u := fposmod(bob / TAU - 0.75, 1.0)
	var rise := sin(PI * pow(u, 0.72))
	var g := amount() * pace * (1.0 if ground else 0.0) * lerpf(1.0, 0.35, aim)
	var p := _spring("cam_p", Vector3(foot * 0.009 * (0.4 + 0.6 * rise), 0.034 * (rise - 0.55), 0.0) * g, 30.0, 1.0, dt)
	var lean := clampf(-vel.x / 7.4, -1.0, 1.0) * 0.7
	var tilt := Vector3(-0.25 * (1.0 - rise) + clampf(vel.y * 0.1, -0.7, 0.5) * (0.0 if ground else 1.0), foot * 0.12, -foot * 0.28 * rise)
	var r := _spring("cam_r", tilt * g + Vector3(0, 0, lean * amount() * still), 14.0, 1.0, dt)
	var k := _spring("cam_kick", Vector3.ZERO, CAM_FREQ, 0.5, dt)
	cam_pos = p
	cam_rot = r + k


# ---------------------------------------------------------------------------------------------------- Waffe

static func _xf(k: Dictionary) -> Transform3D:
	return Transform3D(Hands._melee_basis(k["d"], k["e"]) if k.has("d") else Hands._angles_basis(k["a"]), Hands.from_cam(k["p"]))


static func blend(a: Transform3D, b: Transform3D, u: float) -> Transform3D:
	return Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), u)), a.origin.lerp(b.origin, u))


## Haltung zur Zeit `t` aus Schlüsseln: glatte Kurve durch alle Punkte (das Tempo reißt an keinem ab).
static func track(keys: Array, t: float) -> Transform3D:
	var i := 0
	while i < keys.size() - 2 and t > float(keys[i + 1]["t"]):
		i += 1
	var a: Dictionary = keys[i]
	var b: Dictionary = keys[i + 1]
	var span := float(b["t"]) - float(a["t"])
	var u := clampf((t - float(a["t"])) / span, 0.0, 1.0)
	var out := {}
	for f in ["p", "a"]:
		var va := Vector3.ZERO
		var vb := Vector3.ZERO
		if i > 0:
			va = ((b[f] as Vector3) - (keys[i - 1][f] as Vector3)) / (float(b["t"]) - float(keys[i - 1]["t"]))
		if i + 2 < keys.size():
			vb = ((keys[i + 2][f] as Vector3) - (a[f] as Vector3)) / (float(keys[i + 2]["t"]) - float(a["t"]))
		out[f] = HandFight.arc(a[f], va, b[f], vb, span, u)
	return _xf(out)


## Anteil des Visiers, der im Bild gilt (beim Nachladen senkt sich die Waffe aus dem Visier).
func aim_shown() -> float:
	return aim * (1.0 - weight)


## Schläger und Messer: Ruhe, Ausholen (gehaltene Taste) und Hieb (`HandSwing`), dazu Gewicht, Schritte und Nachlauf.
func melee_frame() -> Transform3D:
	var id: String = hands.weapon_id
	var hold := HandSwing.rest(id)
	if hands.swing_t < 0.0 or not HandSwing.has(hands.swing_kind):
		var wu := smoothstep(0.0, 1.0, float(hands._windup_cur))
		if wu > 0.0:
			hold = blend(hold, HandSwing.cocked(id), wu)
			hold.origin += Vector3(_noise(3.0), _noise(51.0), 0.0) * 0.003 * wu       # gespannt: Der Arm zittert vor Kraft
		var w := weapon_frame(hold, hold)
		w.origin += swing_p
		w.basis = _rot(swing_r) * w.basis
		return w
	var dur := float((HandsBalance.SWING_TIMES as Dictionary)[hands.swing_kind])
	var t: float = hands.swing_t * dur
	var f := HandSwing.frame(hands.swing_kind, path, t, hands._swing_landed)
	var left := 1.0 - smoothstep(0.0, HandSwing.wind_time(hands.swing_kind, path), t)
	if left > 0.0:                           # Rest der Ausgangslage, klingt bis zum Umkehrpunkt ab
		var from: Transform3D = hands._swing_from
		f.origin += (from.origin - hold.origin) * left
		f.basis = Basis(Quaternion.IDENTITY.slerp((from.basis.orthonormalized() * hold.basis.inverse()).get_rotation_quaternion(), left)) * f.basis
	_swing_now = f
	f.origin += hands._shock + (_val("lag_p") + _val("walk_p") + _val("body_p")) * 0.35 * (1.0 - left)
	f.basis = Basis(Vector3.RIGHT, hands._shock.z * 4.0) * _rot((_val("lag_r") + _val("walk_r")) * (PI / 180.0) * 0.35 * (1.0 - left)) * f.basis
	return f


static func _rot(v: Vector3) -> Basis:
	return Basis(v.normalized(), v.length()) if v.length() > 0.00001 else Basis.IDENTITY


## Der Hieb ist vorbei: Von dort, wo die Waffe ist, geht sie in Ruhe zurück (der nächste Hieb kann jederzeit dazwischen).
func swing_done() -> void:
	var hold := HandSwing.rest(hands.weapon_id)
	swing_p = _swing_now.origin - hold.origin
	swing_r = HandSwing._turn(hold.basis.get_rotation_quaternion(), _swing_now.basis.get_rotation_quaternion())
	_swing_pv = Vector3.ZERO
	_swing_rv = Vector3.ZERO
	since_swing = 0.0
	bounced = hands._swing_landed and (HandSwing.SWINGS[hands.weapon_id] as Dictionary).has("bounce")


func swing_start(kind: String) -> void:
	path = HandSwing.next_path(kind, path, since_swing, bounced)
	HandTool.pick += 1


## Die freie Linke bei Waffen in einer Hand: atmet und wippt mit, geht beim Hieb als Gegengewicht zurück.
func free_left(pose: Dictionary) -> Dictionary:
	var o := free_offset(0)
	var c := 0.0
	if hands.swing_t >= 0.0:
		var at: float = hands._swing_hit_at()
		c = smoothstep(at * 0.3, at, hands.swing_t) * (1.0 - smoothstep(at + 0.15, 1.0, hands.swing_t)) - 0.5 * sin(PI * clampf(hands.swing_t / at, 0.0, 1.0))
	var out := pose.duplicate()
	var back := Vector3(-0.05, -0.035, 0.1) * c
	out["p"] = (pose["p"] as Vector3) + (o[0] as Vector3) + back
	out["e"] = (pose["e"] as Vector3) + (o[0] as Vector3) + back * 0.8
	out["r"] = (pose["r"] as Vector3) + (o[1] as Vector3)
	return out


## Lage der Waffe im Raum der Hände (wie `Hands._weapon_frame`).
func weapon_frame(hip: Transform3D, ads: Transform3D) -> Transform3D:
	var d: Dictionary = WEAPONS[hands.weapon_id]
	var w := hip
	if run > 0.001:
		w = blend(w, _xf(d["run"]), run)
	if weight > 0.001 and d.has("reload"):
		w = blend(w, track(d["reload"], reload_t), weight)
	var ae := aim_shown()
	if ae > 0.0:
		w = blend(w, ads, ae)
		var arc := sin(PI * ae)
		w.origin += Vector3(0.006, -0.014, 0.012) * arc            # auf einem Bogen ins Visier, nicht geradewegs
		w.basis = Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(5.0 * arc))) * w.basis
	var u: float = hands._draw_cur
	if u < 1.0:
		var way := blend(_xf(d["holster"]), _xf(d["mid"]), smoothstep(0.0, 0.62, u))
		w = blend(way, w, smoothstep(0.3, 1.0, u))
	# Stöße und Nachlauf
	var still := lerpf(1.0, AIM_STILL, ae)
	# Atem: schnell ein, langsam aus, kurze Pause; dazu ein Hauch Unruhe, die sich nie wiederholt
	var b := smoothstep(0.0, 0.36, _breath) * (1.0 - smoothstep(0.42, 0.9, _breath))
	var drift := Vector3(_noise(0.0), _noise(17.0), _noise(41.0))
	var p := (_val("lag_p") + _val("walk_p") + _val("body_p") + Vector3(0.0, 0.0055 * b, 0.0015 * b) + drift * 0.0016) * still
	p += _val("kick_p") + _val("shot_p")
	var r: Vector3 = (_val("lag_r") + _val("walk_r") + Vector3(0.55 * b, 0.0, 0.3 * b) + Vector3(drift.z, drift.x, drift.y) * 0.4) * still
	r += _val("kick_r") + _val("shot_r") + _val("dip_r")
	w.origin += p
	w.basis = Basis.from_euler(r * (PI / 180.0)) * w.basis
	return w


## Glattes Rauschen −1..1 (Wert je halbe Sekunde, dazwischen weich)
func _noise(seed_: float) -> float:
	var t := _clock * 1.3 + seed_
	var i := floorf(t)
	var f := t - i
	f = f * f * (3.0 - 2.0 * f)
	return lerpf(_hash(i), _hash(i + 1.0), f) * 2.0 - 1.0


static func _hash(x: float) -> float:
	return fposmod(sin(x * 127.1) * 43758.5453, 1.0)


# ---------------------------------------------------------------------------------------------------- Freie Hand und bewegliche Teile

## Zeit eines Handgriffs beim Magazinwechsel (Anteil der Ladezeit), je Waffe
const MAG_TIMES := {"drop": MAG_DROP, "seen": MAG_SEEN, "near": MAG_NEAR, "in": MAG_IN, "on": RACK_ON, "back": RACK_BACK, "go": RACK_GO, "away": LEFT_AWAY}


func tm(k: String) -> float:
	var d: Dictionary = WEAPONS.get(hands.weapon_id, WEAPONS["pistol"])
	return float((d.get("mag", MAG_TIMES) as Dictionary)[k])


func _mag_axis() -> Vector3:
	return (WEAPONS.get(hands.weapon_id, WEAPONS["pistol"]) as Dictionary).get("mag_axis", MAG_AXIS)


## Weg der Pumpe 0..1 (`u` = Anteil der Pumpzeit): reißt zurück, schlägt an, schnellt vor. Beide Anschläge stoßen die Waffe.
func pump_path(u: float) -> float:
	if _pump_was < 0.28 and u >= 0.28:
		_push("kick_p", Vector3(0.0, -0.12, 0.75))
		_push("kick_r", Vector3(-55.0, 30.0, 40.0))
	if _pump_was < 0.84 and u >= 0.84:
		_push("kick_p", Vector3(0.0, 0.08, -0.7))
		_push("kick_r", Vector3(45.0, -20.0, -30.0))
	_pump_was = u
	if u < 0.0:
		return 0.0
	if u < 0.28:
		return pow(u / 0.28, 1.6)
	var f := clampf((u - 0.42) / 0.42, 0.0, 1.0)
	return 1.0 - f * f * (2.2 - 1.2 * f)


## Haltung der Linken beim Nachladen: vom Gürtel mit dem Magazin zum Schacht, dann über den Schlitten, dann zurück.
func left_pose(w: Transform3D, idle: Dictionary, wp: Dictionary) -> Dictionary:
	if reload_t < 0.0 or not wp.has("l_mag"):
		if reload_t >= 0.0 and wp.has("l_open"):
			return loading.cylinder_left(w, idle, wp, reload_t)
		if reload_t >= 0.0 and wp.has("l_shell"):
			return loading.shells_left(w, idle, wp, reload_t)
		return idle
	var t := reload_t
	var pose := idle
	if t < tm("on"):
		var held: Dictionary = hands._hand_at(w * _mag_offset(t, float(wp["scale"])), String(wp["l_mag"]), 0)
		var belt := held.duplicate()
		belt["p"] = Hands.from_cam(BELT)
		pose = Hands._mix(idle, belt, smoothstep(0.0, tm("seen"), t))
		pose = Hands._mix(pose, held, smoothstep(tm("seen") - 0.02, tm("near") - 0.06, t))
		pose["g"] = held["g"]
	if wp.has("l_rack") and t > tm("in"):
		var rack: Dictionary = hands._hand_at(w, String(wp["l_rack"]), 0, Vector3(0, 0, slide(float(wp["slide_back"]))))
		var gone := smoothstep(tm("go"), tm("away"), t)
		if t > tm("go"):                          # losgelassen: Die Hand fliegt nach hinten weg und fällt dann
			rack = hands._hand_at(w, String(wp["l_rack"]), 0, Vector3(-0.01, 0.02 * sin(PI * minf(gone * 2.0, 1.0)), float(wp["slide_back"]) + 0.06 * smoothstep(0.0, 0.5, gone)))
		var on := smoothstep(tm("in") + 0.03, tm("on"), t)
		var lift := sin(PI * on) if t < tm("on") else 0.0
		pose = Hands._mix(pose, rack, on)
		pose["p"] = (pose["p"] as Vector3) + Vector3(-0.07, 0.0, 0.03) * lift      # außen herum, nicht durch die Waffe
		pose["g"] = rack["g"]
		if gone > 0.0:
			pose = Hands._mix(pose, idle, gone)
	return pose


## Abstand des neuen Magazins von seinem Platz (Raum der Waffe, m)
func _mag_offset(t: float, scale: float) -> Transform3D:
	var far := 1.0 - smoothstep(tm("seen"), tm("near"), t)
	var up := clampf((t - tm("near")) / (tm("in") - tm("near")), 0.0, 1.0)
	var out := lerpf(0.105, 0.0, up * up * up)
	return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-16.0 * far)), _mag_axis() * (out + 0.1 * far) * scale + Vector3(-0.05, 0.0, 0.03) * far)


## Hahn des Revolvers: 0 = abgeschlagen, 1 = gespannt. Er fällt mit dem Schuss und wird kurz darauf mit dem Daumen gespannt.
func hammer() -> float:
	return smoothstep(HAMMER_AT, HAMMER_AT + 0.09, since_shot)


## Weg des Schlittens nach hinten (m, Raum der Waffe)
func slide(back: float) -> float:
	var z := 0.0
	var c: Vector2 = (SHOT.get(hands.weapon_id, SHOT["pistol"]) as Dictionary)["cycle"]
	if since_shot < c.x:
		z = back
	elif since_shot < c.x + c.y:
		var u := (since_shot - c.x) / c.y
		z = back * (1.0 - u * u)
	if String(hands._wp.get("reload", "")) != "mag":
		return z
	if reload_t >= tm("on") and reload_t < tm("go"):
		z = maxf(z, back * smoothstep(tm("on"), tm("back"), reload_t))
	elif reload_t >= tm("go") and reload_t < tm("go") + 0.03:
		z = maxf(z, back * (1.0 - (reload_t - tm("go")) / 0.03))
	return z


## Magazin: sichtbar? und seine Lage (Raum des Modells). `left` = Lage der linken Hand im Raum der Hände.
func mag_visible() -> bool:
	return reload_t < tm("drop") or reload_t >= tm("seen")


func mag_xf(w: Transform3D, left: Transform3D, wp: Dictionary) -> Transform3D:
	if reload_t < tm("drop") or reload_t >= tm("in"):
		return Transform3D.IDENTITY
	var s := float(wp["scale"])
	var m: Transform3D = w.affine_inverse() * left * hands._hand_in_item(String(wp["l_mag"]), s).affine_inverse()
	return Transform3D(m.basis.orthonormalized(), m.origin / s)


## Leere Hände und kleine Dinge: was Schritte, Atem, Landung und Umsehen mit der Hand `i` machen (Ort, Winkel in Grad).
func free_offset(i: int) -> Array:
	var sx := -1.0 if i == 0 else 1.0
	var u := fposmod(_breath + 0.06 * i, 1.0)
	var b := smoothstep(0.0, 0.36, u) * (1.0 - smoothstep(0.42, 0.9, u))
	var drift := Vector3(_noise(5.0 + 60.0 * i), _noise(23.0 + 60.0 * i), _noise(47.0 + 60.0 * i))
	var w := _val("walk_p")
	var p := Vector3(w.x, w.y * 1.25, w.z) + _val("body_p") * (1.0 if i == 1 else 0.8) + _val("lag_p") * 1.2
	p += Vector3(0.0, 0.006 * b, 0.0) + drift * 0.0028 + Vector3(0.0, 0.0, foot * sx * 0.012 * clampf(_speed / 7.4, 0.0, 1.0))
	var r := _val("walk_r") * 0.8 + _val("lag_r") * 0.45 + Vector3(0.5 * b, 0.0, 0.0) + Vector3(drift.y, drift.z, drift.x) * 0.9
	return [p, r]


## Deckung: Gewicht wechselt von Fuß zu Fuß, die Fäuste federn nach jedem Aufsetzen nach (kein Kreisen).
func guard_offset(i: int) -> Vector3:
	var u := fposmod(_clock * 1.55 + _noise(90.0) * 0.12, 2.0)
	var side := 1.0 if u < 1.0 else -1.0
	var h := fposmod(u, 1.0)
	var hop := 4.0 * h * (1.0 - h)                  # Flug zwischen zwei Tritten: eine Parabel
	var sx := -1.0 if i == 0 else 1.0
	return Vector3(side * 0.005 * smoothstep(0.0, 0.5, h), 0.009 * hop - 0.004, side * sx * 0.006 * hop) + Vector3(_noise(7.0 + i * 9.0), _noise(31.0 + i * 9.0), 0.0) * 0.004


# ---------------------------------------------------------------------------------------------------- Übergang

## Ziel einer Hand → Lage im Bild. Nach `bump` startet der Weg dort, wo die Hand gerade ist.
func settle(i: int, p: Vector3, b: Basis, cur_p: Vector3, cur_b: Basis) -> Transform3D:
	if _bump[i]:
		_bump[i] = false
		off_p[i] = cur_p - p
		_off_pv[i] = Vector3.ZERO
		var q := (cur_b * b.inverse()).get_rotation_quaternion()
		if q.w < 0.0:
			q = -q
		off_r[i] = q.get_axis() * q.get_angle() if q.get_angle() > 0.0001 else Vector3.ZERO
		_off_rv[i] = Vector3.ZERO
	var r: Vector3 = off_r[i]
	var nb := Basis(r.normalized(), r.length()) * b if r.length() > 0.0001 else b
	return Transform3D(nb, p + (off_p[i] as Vector3))


func sane() -> bool:
	var good := is_finite(aim) and is_finite(run) and cam_rot.is_finite() and cam_pos.is_finite() and is_finite(_speed) and swing_p.is_finite() and swing_r.is_finite()
	for k in _s:
		good = good and (_s[k][0] as Vector3).is_finite() and (_s[k][1] as Vector3).is_finite()
	for i in 2:
		good = good and (off_p[i] as Vector3).is_finite() and (off_r[i] as Vector3).is_finite()
	return good
