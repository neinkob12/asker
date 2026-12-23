class_name ClimbPath
extends RefCounted
## Die Bewegung einer Klettertour als Kurven über die Zeit: Füße, Augen, Kopfneigung und wann welche Hand liegt. Reine Rechnung ohne
## Knoten; jede Kurve hat stetiges Tempo, damit die Kamera nie ruckt. Eingabe ist das Ergebnis von `ClimbProbe.find`.

const B := preload("res://scripts/climb/climb_balance.gd")
const EYE := 1.68

var kind := ""
var time := 1.0                       # Dauer (s)
var plan := {}
var from := Vector3.ZERO              # Füße beim Start
var exit_velocity := Vector3.ZERO
var lead := 0                         # Hand, die beim Drüberschwingen aufliegt (0 links, 1 rechts)
var _along: Array = []                # [u, Meter entlang des Wegs ab dem Start]
var _feet: Array = []                 # [u, Höhe der Füße]
var _eye: Array = []                  # [u, Höhe der Augen]
var _nod: Array = []                  # [u, 0..1]
var _roll: Array = []                 # [u, −1..1]
var _way := Vector3.FORWARD
var _side := Vector3.ZERO             # Versatz quer, der bis zur Kante ausgeglichen wird
var _len := 1.0


func _init(p: Dictionary, feet: Vector3, velocity: Vector3, slow := 1.0) -> void:
	plan = p
	from = feet
	kind = p["kind"]
	var land: Vector3 = p["land"]
	_way = p["way"]
	var flat := Vector3(land.x - from.x, 0.0, land.z - from.z)
	_len = maxf(flat.dot(_way), 0.05)
	_side = flat - _way * _len
	var h: float = float(p["edge"].y) - from.y           # Kante über den Füßen beim Start
	var to_edge := (Vector3(p["edge"].x, 0, p["edge"].z) - Vector3(from.x, 0, from.z)).dot(_way)
	var y1 := land.y - from.y
	var v0 := maxf(Vector3(velocity.x, 0, velocity.z).dot(_way), 0.0)
	if kind == "vault":
		_plan_vault(h, to_edge, y1, v0)
	else:
		_plan_up(h, to_edge, y1, v0, slow)


## Anlauf, Gewicht auf die Hand (dort wird man langsamer), drüber, wieder Tempo. Wie langsam es über der Hand wird, folgt aus der Dauer:
## Ein Mensch braucht dafür gut eine halbe Sekunde, auch aus dem Rennen.
func _plan_vault(h: float, to_edge: float, y1: float, v0: float) -> void:
	var v := clampf(v0, B.VAULT_MIN_SPEED, 7.4)
	var ramp := 0.12 if v0 < v - 0.3 else 0.0             # aus dem Stand: kurzer Anlauf
	var out := maxf(v * B.VAULT_KEEP, 2.6)
	var past := minf(to_edge + float(plan["depth"]) * 0.5 + 0.12, lerpf(to_edge, _len, 0.6))      # hier ist der Körper über der Hand hinweg
	var slowest := B.VAULT_SLOWEST
	var t1 := 0.0
	var t2 := 0.0
	var t3 := 0.0
	for i in 24:
		var mid := lerpf(v, slowest, i / 23.0)
		t1 = to_edge / lerpf(v, mid, 0.6) + ramp
		t2 = (past - to_edge) / mid
		t3 = (_len - past) / lerpf(mid, out, 0.4)
		time = t1 + t2 + t3
		if time >= B.VAULT_TIME:
			slowest = mid
			break
	exit_velocity = _way * (out if v0 > 1.0 else 2.2)
	var u_edge := clampf(t1 / time, 0.08, 0.8)
	var u_mid := clampf((t1 + t2) / time, u_edge + 0.05, 0.88)
	_along = [[0.0, 0.0, v0 * time], [u_edge, to_edge, slowest * time], [u_mid, past, slowest * time], [1.0, _len, out * time]]
	_feet = [[0.0, 0.0], [u_edge, h * 0.75], [u_mid, h + 0.04], [1.0, y1]]
	# Der Rumpf sinkt auf die Hand, drückt sich hoch und fällt dahinter sichtbar hinunter (die Landung federt `ClimbSystem._touch_down`)
	var over := maxf(h + 0.84, EYE + 0.02)
	_eye = [[0.0, EYE], [u_edge * 0.6, minf(EYE - 0.16, h + 0.56) if h > 0.8 else EYE - 0.24], [u_mid, over], [1.0, y1 + EYE - 0.05, -B.VAULT_FALL * time]]
	_nod = [[0.0, 0.0], [u_edge * 0.8, 1.0], [lerpf(u_edge, u_mid, 0.4), 0.9], [1.0, 0.15]]
	_roll = [[0.0, 0.0], [u_edge, 0.75], [u_mid, 1.0], [1.0, 0.2]]


func _plan_up(h: float, to_edge: float, y1: float, v0: float, slow: float) -> void:
	var stand := (Vector3(plan["stand"].x, 0, plan["stand"].z) - Vector3(from.x, 0, from.z)).dot(_way)
	var over := bool(plan["over"])
	exit_velocity = _way * 1.0 if over else Vector3.ZERO
	if kind == "mantle":
		time = (B.MANTLE_TIME + B.MANTLE_TIME_PER_M * (h - 1.0)) * slow
		time = maxf(time, 0.62)
		_along = [[0.0, 0.0, v0 * time * 0.8], [0.26, maxf(stand, 0.0)], [0.44, maxf(stand, 0.0) + 0.04], [0.66, to_edge - 0.02], [1.0, _len]]
		_feet = [[0.0, 0.0], [0.2, 0.0], [0.62, h * 0.9], [0.78, h + 0.02], [1.0, y1]]
		var lock := maxf(h + 0.72, EYE - 0.22)                 # Arme durchgedrückt, Hüfte an der Kante
		_eye = [[0.0, EYE], [0.2, EYE - 0.24], [0.5, lock], [0.68, maxf(h + 0.95, lock + 0.05)], [0.9, h + EYE - 0.07], [1.0, y1 + EYE]]
		_nod = [[0.0, 0.0], [0.28, 0.95], [0.5, 1.0], [0.74, 0.55], [1.0, 0.0]]
		_roll = [[0.0, 0.0], [0.2, -0.25], [0.52, 1.0], [0.74, -0.7], [1.0, 0.0]]
	else:
		time = (B.HIGH_TIME + B.HIGH_TIME_PER_M * (h - 1.8)) * slow
		time = maxf(time, 1.0)
		var s := maxf(stand, 0.0)
		_along = [[0.0, 0.0, v0 * time * 0.7], [0.18, s], [0.5, s + 0.02], [0.66, to_edge - 0.16], [0.82, lerpf(to_edge, _len, 0.45)], [1.0, _len]]
		_feet = [[0.0, 0.0], [0.1, 0.0], [0.26, h * 0.12], [0.36, h * 0.1], [0.72, h * 0.8], [0.86, h + 0.02], [1.0, y1]]
		# Absprung, Hängen (die Arme fangen das Gewicht, der Körper sackt nach), Ziehen, Stützen, Aufstehen
		var hang := maxf(h - 0.3, 1.2)
		_eye = [[0.0, EYE], [0.1, minf(EYE - 0.2, hang)], [0.24, hang + 0.05], [0.36, hang - 0.05], [0.58, h + 0.27], [0.74, h + 0.8], [0.9, h + EYE - 0.12], [1.0, y1 + EYE]]
		_nod = [[0.0, 0.0], [0.2, -0.8], [0.38, -1.0], [0.52, 0.0], [0.66, 1.0], [0.8, 0.6], [1.0, 0.0]]
		_roll = [[0.0, 0.0], [0.3, 0.35], [0.5, -0.7], [0.66, 0.9], [0.82, -0.7], [1.0, 0.0]]
	if over:
		# oben ist kein Platz zum Stehen: Das Bein geht hinüber, der Körper lässt sich auf der anderen Seite hinunter
		time *= 1.12
		var peak := maxf(h, y1)
		(_feet[-2] as Array)[1] = peak + 0.06
		(_eye[-2] as Array)[1] = peak + 1.05
		_feet[-1] = [1.0, maxf(y1, h - 0.9)]
		_eye[-1] = [1.0, maxf(y1, h - 0.9) + EYE - 0.15]


## Kurve durch Schlüssel [u, Wert, (Steigung)]: monotone kubische Stücke, vorn und hinten ruhig, wenn keine Steigung dasteht.
static func curve(keys: Array, u: float) -> float:
	var n := keys.size()
	if u <= float(keys[0][0]):
		return keys[0][1]
	if u >= float(keys[n - 1][0]):
		return keys[n - 1][1]
	var i := 0
	while i < n - 2 and u > float(keys[i + 1][0]):
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[i + 1]
	var w := float(b[0]) - float(a[0])
	var t := (u - float(a[0])) / w
	var ma := _slope(keys, i) * w
	var mb := _slope(keys, i + 1) * w
	var t2 := t * t
	var t3 := t2 * t
	return (2 * t3 - 3 * t2 + 1) * float(a[1]) + (t3 - 2 * t2 + t) * ma + (-2 * t3 + 3 * t2) * float(b[1]) + (t3 - t2) * mb


static func _slope(keys: Array, i: int) -> float:
	if (keys[i] as Array).size() > 2:
		return keys[i][2]
	if i == 0 or i == keys.size() - 1:
		return 0.0
	var l := (float(keys[i][1]) - float(keys[i - 1][1])) / (float(keys[i][0]) - float(keys[i - 1][0]))
	var r := (float(keys[i + 1][1]) - float(keys[i][1])) / (float(keys[i + 1][0]) - float(keys[i][0]))
	if l * r <= 0.0:
		return 0.0
	return 2.0 * l * r / (l + r)


func feet_at(u: float) -> Vector3:
	var s := curve(_along, u)
	var side := smoothstep(0.0, 0.7, u)
	return from + _way * s + _side * side + Vector3(0, curve(_feet, u), 0)


## So weit liegen die Augen tiefer als im Stehen (kann kurz negativ sein).
func drop_at(u: float) -> float:
	return curve(_feet, u) + EYE - curve(_eye, u)


func nod_at(u: float) -> float:
	return clampf(curve(_nod, u), -1.0, 1.0)


func roll_at(u: float) -> float:
	return curve(_roll, u)


## Wann Hand `i` greift, liegt und loslässt: [hin von, liegt ab, los von, weg bis], leer = bleibt frei.
func hand_times(i: int) -> Array:
	if kind == "vault":
		if i != lead:
			return []
		var e := float(_along[1][0])
		var m := float(_feet[2][0])
		return [0.0, maxf(e * 0.5, 0.08), lerpf(e, m, 0.85), m + (1.0 - m) * 0.45]
	if kind == "mantle":
		return [0.02, 0.2, 0.7 if i == 1 else 0.76, 0.9 if i == 1 else 0.95]
	return [0.04, 0.23, 0.8 if i == 1 else 0.84, 0.94 if i == 1 else 0.98]


## 0 = die Finger hängen über der Kante, 1 = die Handfläche drückt von oben.
func press_at(u: float) -> float:
	return smoothstep(0.46, 0.62, u) if kind == "high" else 1.0
