class_name HandStab
extends RefCounted
## Stechen und Werfen mit dem Messer im Bild (Auftrag 66, docs/waffen.md „Messer“). Der Stich ist keine feste Bahn: Die Spitze läuft
## genau auf die Stelle am Körper zu, auf die der Spieler schaut (`target` liefert sie in jedem Bild neu), dringt auf gerader Linie ein,
## wird vom Widerstand gebremst, steht kurz und kommt auf derselben Linie wieder heraus. `Hands._weapon_frame` fragt `frame()` ab, der
## Arm folgt wie sonst auch über die IK. Gerechnet wird im Raum der Hände, deshalb stimmt es in beiden Stilen.
## Den Schaden macht `KnifeWork` (Armory), hier ist nur das Bild.

signal released                          # Wurf: Das Messer verlässt jetzt die Hand

const WIND := 0.085                      # s: zurückgenommen
const HIT := 0.15                        # s: die Spitze ist an der Haut
const DEEP := 0.215                      # s: tief drin
const HOLD := 0.3                        # s: ab hier zieht die Hand zurück
const FREE := 0.4                        # s: die Klinge ist wieder draußen
const END := 0.62                        # s: Bereitschaft
const AGAIN := 0.44                      # s: ab hier darf der nächste Stich beginnen
const BACK := 0.2                        # m: so weit holt die Spitze aus
const ROOM := 0.84                       # m vom Auge: näher holt die Spitze nicht aus, sonst knickt das Handgelenk
const HAND_FROM := Vector3(0.23, -0.36, -0.1)       # aus dieser Richtung (Kamerabild, m) kommt der Stoß
const HAND_CLOSE := Vector3(0.2, -0.6, 0.0)        # ganz nah: mehr von der Hüfte aus, sonst knickt das Handgelenk
const CLOSE := Vector2(0.95, 0.55)       # m vom Auge zur Haut: ab hier zählt `HAND_CLOSE` allmählich, dort ganz
const TWIST := 7.0                       # Grad: so weit dreht sich die Klinge beim Zustoßen
const FOLLOW := 0.5                     # m: weiter läuft die Hand dem Getroffenen nicht nach

const RAISED := {"p": Vector3(0.27, -0.02, -0.4), "d": Vector3(-0.08, 0.86, 0.5), "e": Vector3(0.05, 0.5, -0.86)}      # Messer zum Wurf erhoben
const THROW := [                         # Schlüssel des Wurfs ab `RAISED`
	{"t": 0.0, "p": Vector3(0.27, -0.02, -0.4), "d": Vector3(-0.08, 0.86, 0.5), "e": Vector3(0.05, 0.5, -0.86)},
	{"t": 0.06, "p": Vector3(0.29, 0.02, -0.33), "d": Vector3(-0.08, 0.7, 0.72), "e": Vector3(0.05, 0.72, -0.7)},
	{"t": 0.14, "p": Vector3(0.15, 0.0, -0.62), "d": Vector3(-0.1, 0.85, -0.52), "e": Vector3(0.0, -0.52, -0.85)},
	{"t": 0.24, "p": Vector3(0.0, -0.2, -0.62), "d": Vector3(-0.45, 0.62, -0.64), "e": Vector3(0.0, -0.72, -0.7)},
	{"t": 0.42, "p": Vector3(0.12, -0.42, -0.45), "d": Vector3(-0.35, 0.8, -0.48), "e": Vector3(0.0, -0.5, -0.87)}]
const RELEASE := 0.14
const RAISE_RATE := 7.0

var hands: Hands
var t := -1.0                            # Stich läuft (s), −1 = keiner
var throw_t := -1.0                      # Wurf läuft (s), −1 = keiner
var raise := 0.0                         # Messer zum Wurf erhoben (0..1)
var want_raise := false
var sabre := 0.0                         # Griff des Stichs (0 = Faustgriff, 1 = Klinge in Verlängerung des Unterarms)
var gone := false                        # das Messer ist geworfen, die Hand ist leer
var depth := 0.11                        # so tief (m) geht die Klinge hinein
var missed := false
var target := Callable()                 # () -> Vector3: Einstich in der Welt
var _from := Transform3D.IDENTITY
var _last := Transform3D.IDENTITY
var _entry := Vector3.ZERO               # Einstich im Raum der Hände
var _start := Vector3.ZERO               # Einstich (Welt) im Augenblick des Treffers
var _axis := Vector3.FORWARD
var _near := 0.0                         # 1 = das Ziel steht direkt vor dem Gesicht


func _init(h: Hands) -> void:
	hands = h


func active() -> bool:
	return t >= 0.0 or throw_t >= 0.0


## Steckt die Klinge gerade?
func inside() -> bool:
	return t >= HIT and t < FREE and not missed


func can_stab() -> bool:
	return throw_t < 0.0 and (t < 0.0 or t >= AGAIN) and raise < 0.35


## Stich beginnen. `where` liefert die Stelle in der Welt, `deep` die Tiefe (m).
func stab(where: Callable, deep: float) -> void:
	_from = hands.weapon_now()
	if hands.swing_t >= 0.0:
		hands._cancel_swing()
	target = where
	depth = deep
	t = 0.0
	missed = false
	_start = where.call()


## Antwort auf den Treffer: Stoß für die Kamera, die Klinge geht so tief wie `deep`.
func landed(deep: float) -> void:
	depth = deep
	_start = target.call()
	hands._cam_shock_v += Vector3(0.75, -0.25, 0.35) * HandsBalance.CAM_SHOCK


func miss() -> void:
	missed = true


func throw_away() -> bool:
	if active() or gone:
		return false
	_from = hands.weapon_now()
	throw_t = 0.0
	return true


func cancel() -> void:
	t = -1.0
	throw_t = -1.0
	raise = 0.0
	want_raise = false


func step(delta: float) -> void:
	raise = move_toward(raise, 1.0 if want_raise and t < 0.0 else 0.0, delta * RAISE_RATE) if throw_t < 0.0 else raise
	sabre = smoothstep(0.0, WIND * 0.6, t) * (1.0 - smoothstep(FREE, END, t)) if t >= 0.0 else 0.0
	if t >= 0.0:
		t += delta
		if t >= END:
			t = -1.0
			_finish()
	if throw_t >= 0.0:
		var before := throw_t
		throw_t += delta
		if before < RELEASE and throw_t >= RELEASE:
			throw_t = RELEASE                  # genau im Bild des Loslassens fliegt es los
			released.emit()
			gone = true
		if throw_t >= float(THROW[4]["t"]):
			throw_t = -1.0
			raise = 0.0
			_finish()


## Von hier läuft die Hand mit der Feder von `HandMotion` in Bereitschaft (alter Stil: über das Glätten in `Hands`).
func _finish() -> void:
	if hands.motion != null:
		hands.motion._swing_now = _last
		hands.motion.swing_done()


## Lage der Waffe im Raum der Hände; `rest` ist die ruhige Lage.
func frame(rest: Transform3D) -> Transform3D:
	var out := rest
	if t >= 0.0:
		out = _stab_frame(rest)
	elif throw_t >= 0.0:
		out = _throw_frame()
	elif raise > 0.0:
		var u := smoothstep(0.0, 1.0, raise)
		out = _mix(rest, _key(RAISED), u)
		out.origin += Vector3(sin(hands.sway_t * 1.9), sin(hands.sway_t * 2.7), 0.0) * 0.0025 * u
	_last = out
	return out


func _throw_frame() -> Transform3D:
	var i := 1
	while i < THROW.size() - 1 and throw_t > float(THROW[i]["t"]):
		i += 1
	var a: Dictionary = THROW[i - 1]
	var b: Dictionary = THROW[i]
	var u := clampf((throw_t - float(a["t"])) / (float(b["t"]) - float(a["t"])), 0.0, 1.0)
	if i == 1:
		u = smoothstep(0.0, 1.0, u)
	elif i == 2:
		u = pow(u, 1.5)                          # wird bis zum Loslassen schneller
	elif i == 4:
		u = 1.0 - (1.0 - u) * (1.0 - u)
	var out := _mix(_key(a), _key(b), u)
	var left := 1.0 - smoothstep(0.0, float(THROW[1]["t"]), throw_t)
	return _mix(out, _from, left) if left > 0.0 else out


func _stab_frame(rest: Transform3D) -> Transform3D:
	var world: Vector3 = target.call() if target.is_valid() else _start
	if t > HIT:
		world = _start + (world - _start).limit_length(FOLLOW)
	var e: Vector3 = hands.to_local(world)
	if t < HIT:
		_entry = e
		_near = clampf(inverse_lerp(CLOSE.x, CLOSE.y, hands.global_position.distance_to(world)), 0.0, 1.0)
		_axis = (e - Hands.from_cam(HAND_FROM.lerp(HAND_CLOSE, _near))).normalized()
	else:
		_entry = _entry.lerp(e, 0.6)
	var back := clampf(hands.global_position.distance_to(world) - ROOM, 0.04, BACK)
	var s := 0.0                                 # Spitze entlang der Achse: 0 = Haut, + = drin
	if t < WIND:
		s = -back
	elif t < HIT:
		var u := (t - WIND) / (HIT - WIND)
		s = -back * (1.0 - u * u)
	elif t < DEEP:
		var u := (t - HIT) / (DEEP - HIT)
		s = depth * (1.0 - pow(1.0 - u, 2.2))    # der Körper bremst
	elif t < HOLD:
		s = depth + sin(t * 95.0) * 0.0012
	else:
		var u := clampf((t - HOLD) / (FREE - HOLD), 0.0, 1.0)
		s = lerpf(depth, -0.07, u * u * (3.0 - 2.0 * u) if missed else pow(u, 1.7))       # sitzt erst fest, löst sich dann
	var twist := TWIST * smoothstep(WIND, DEEP, t)
	var b := Hands._melee_basis(_axis, Vector3(-0.12, -1.0, 0.0)).rotated(_axis, deg_to_rad(twist))
	var tip := hands.weapon_tip()
	var out := Transform3D(b, _entry + _axis * s - b * tip)
	if t < WIND:
		out = _mix(_from, out, smoothstep(0.0, 1.0, t / WIND))
	elif t > FREE:
		out = _mix(out, rest, smoothstep(0.0, 1.0, (t - FREE) / (END - FREE)))
	return out


static func _key(k: Dictionary) -> Transform3D:
	return Transform3D(Hands._melee_basis(k["d"], k["e"]), Hands.from_cam(k["p"]))


static func _mix(a: Transform3D, b: Transform3D, u: float) -> Transform3D:
	return Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), u)), a.origin.lerp(b.origin, u))
