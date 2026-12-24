class_name HandSwing
extends RefCounted
## Hiebe und Stiche der Ego-Hände, neue Bewegung (Auftrag 59, `--anim=neu`). Reine Rechnung ohne Knoten, Beschreibung: docs/haende.md, „Neue Bewegung“.
##
## Eine Bahn besteht aus Haltungen der Waffe: `t` Sekunden, `p` Griff im Kamerabild (m), `d` Richtung zur Spitze, `e` Richtung der Schneide bzw. der
## Knöchel. Dazwischen laufen Ort und Drehung auf glatten Kurven durch alle Haltungen, das Tempo reißt nirgends ab. Die Hände eilen voraus,
## die Spitze hängt hinterher und schnellt erst kurz vor dem Treffer durch (die Haltung bei etwa zwei Dritteln des Wegs macht das).
##   fore / back / stab   Hieb von rechts, Rückhand (folgt auf einen Hieb, der durchgezogen ist), Stich
##   bounce               Bahn nach einem Treffer: Holz und Eisen prallen zurück; ohne `bounce` zieht die Klinge weiter durch
## Trefferzeit und Dauer sind die von `HandsBalance.SWING_TIMES` und `SWING_HIT_AT` (= `windup` der Waffe), die Haltung im Treffer zählt dazu.
const CHAIN := 0.4                       # so lange (s) nach einem Hieb folgt die nächste Bahn der Reihe
const SWINGS := {
	"bat": {"order": ["fore", "back"],
		"fore": [
			{"t": 0.0, "p": Vector3(0.27, -0.36, -0.44), "d": Vector3(0.16, 0.95, 0.02), "e": Vector3(0.09, 0.08, -0.99)},
			{"t": 0.1, "p": Vector3(0.44, -0.225, -0.31), "d": Vector3(0.52, 0.52, 0.68), "e": Vector3(0.25, 0.6, -0.76)},
			{"t": 0.18, "p": Vector3(0.4, -0.235, -0.41), "d": Vector3(0.87, 0.48, -0.05), "e": Vector3(-0.22, 0.25, -0.94)},
			{"t": 0.24, "p": Vector3(0.272, -0.29, -0.47), "d": Vector3(-0.55, 0.22, -0.8), "e": Vector3(0.83, 0.26, -0.5)},
			{"t": 0.3, "p": Vector3(-0.06, -0.29, -0.47), "d": Vector3(-0.95, 0.06, -0.3), "e": Vector3(0.3, 0.37, -0.88)},
			{"t": 0.42, "p": Vector3(-0.26, -0.215, -0.4), "d": Vector3(-0.84, 0.42, 0.34), "e": Vector3(-0.14, 0.42, -0.9)},
			{"t": 0.64, "p": Vector3(0.04, -0.3, -0.42), "d": Vector3(-0.3, 0.92, 0.0), "e": Vector3(0.1, 0.03, -0.99)}],
		"bounce": [
			{"t": 0.3, "p": Vector3(0.34, -0.28, -0.45), "d": Vector3(0.05, 0.42, -0.9), "e": Vector3(0.6, 0.72, -0.35)},
			{"t": 0.42, "p": Vector3(0.38, -0.31, -0.4), "d": Vector3(0.42, 0.86, -0.28), "e": Vector3(0.2, 0.22, -0.95)},
			{"t": 0.64, "p": Vector3(0.29, -0.355, -0.44), "d": Vector3(0.18, 0.95, 0.0), "e": Vector3(0.09, 0.08, -0.99)}],
		"back": [
			{"t": 0.0, "p": Vector3(0.27, -0.36, -0.44), "d": Vector3(0.16, 0.95, 0.02), "e": Vector3(0.09, 0.08, -0.99)},
			{"t": 0.1, "p": Vector3(-0.2, -0.24, -0.4), "d": Vector3(-0.72, 0.58, 0.38), "e": Vector3(-0.1, 0.45, -0.89)},
			{"t": 0.18, "p": Vector3(-0.17, -0.25, -0.46), "d": Vector3(-0.93, 0.3, -0.2), "e": Vector3(0.1, 0.6, -0.8)},
			{"t": 0.24, "p": Vector3(-0.06, -0.29, -0.5), "d": Vector3(0.12, 0.26, -0.96), "e": Vector3(-0.45, 0.87, 0.2)},
			{"t": 0.31, "p": Vector3(0.24, -0.29, -0.46), "d": Vector3(0.92, 0.22, -0.32), "e": Vector3(-0.3, 0.9, -0.3)},
			{"t": 0.43, "p": Vector3(0.4, -0.25, -0.39), "d": Vector3(0.82, 0.52, 0.22), "e": Vector3(0.05, 0.4, -0.91)},
			{"t": 0.64, "p": Vector3(0.29, -0.35, -0.44), "d": Vector3(0.2, 0.94, 0.05), "e": Vector3(0.09, 0.08, -0.99)}],
		"bounce_back": [
			{"t": 0.31, "p": Vector3(-0.1, -0.28, -0.46), "d": Vector3(-0.42, 0.45, -0.79), "e": Vector3(-0.1, 0.84, -0.5)},
			{"t": 0.43, "p": Vector3(0.02, -0.31, -0.42), "d": Vector3(-0.35, 0.88, -0.3), "e": Vector3(0.05, 0.3, -0.95)},
			{"t": 0.64, "p": Vector3(0.25, -0.36, -0.42), "d": Vector3(0.12, 0.95, 0.0), "e": Vector3(0.09, 0.08, -0.99)}]},
	"knife": {"order": ["fore", "back", "stab"],
		"fore": [
			{"t": 0.0, "p": Vector3(0.32, -0.37, -0.46), "d": Vector3(-0.15, 0.9, -0.4), "e": Vector3(0.0, -0.4, -0.9)},
			{"t": 0.05, "p": Vector3(0.41, -0.215, -0.42), "d": Vector3(0.36, 0.93, -0.05), "e": Vector3(-0.05, -0.12, -0.99)},
			{"t": 0.1, "p": Vector3(0.07, -0.185, -0.62), "d": Vector3(-0.2, 0.8, -0.56), "e": Vector3(-0.2, -0.55, -0.8)},
			{"t": 0.155, "p": Vector3(-0.19, -0.25, -0.55), "d": Vector3(-0.76, 0.5, -0.42), "e": Vector3(-0.4, -0.3, -0.87)},
			{"t": 0.23, "p": Vector3(-0.22, -0.32, -0.46), "d": Vector3(-0.85, 0.45, -0.25), "e": Vector3(-0.35, -0.2, -0.91)},
			{"t": 0.38, "p": Vector3(0.05, -0.37, -0.45), "d": Vector3(-0.4, 0.86, -0.32), "e": Vector3(-0.1, -0.38, -0.92)}],
		"back": [
			{"t": 0.0, "p": Vector3(0.32, -0.37, -0.46), "d": Vector3(-0.15, 0.9, -0.4), "e": Vector3(0.0, -0.4, -0.9)},
			{"t": 0.05, "p": Vector3(-0.17, -0.22, -0.47), "d": Vector3(-0.7, 0.68, -0.22), "e": Vector3(-0.3, -0.05, -0.95)},
			{"t": 0.1, "p": Vector3(0.02, -0.18, -0.62), "d": Vector3(-0.05, 0.82, -0.57), "e": Vector3(-0.15, -0.56, -0.81)},
			{"t": 0.155, "p": Vector3(0.27, -0.22, -0.57), "d": Vector3(0.45, 0.78, -0.43), "e": Vector3(0.1, -0.45, -0.89)},
			{"t": 0.23, "p": Vector3(0.38, -0.29, -0.47), "d": Vector3(0.42, 0.9, -0.15), "e": Vector3(0.05, -0.2, -0.98)},
			{"t": 0.38, "p": Vector3(0.33, -0.36, -0.46), "d": Vector3(-0.05, 0.92, -0.35), "e": Vector3(0.0, -0.38, -0.92)}],
		"stab": [
			{"t": 0.0, "p": Vector3(0.32, -0.37, -0.46), "d": Vector3(-0.15, 0.9, -0.4), "e": Vector3(0.0, -0.4, -0.9)},
			{"t": 0.05, "p": Vector3(0.35, -0.3, -0.36), "d": Vector3(-0.15, 0.6, -0.78), "e": Vector3(0.1, -0.79, -0.6)},
			{"t": 0.1, "p": Vector3(0.09, -0.2, -0.6), "d": Vector3(-0.17, 0.62, -0.77), "e": Vector3(0.05, -0.79, -0.6)},
			{"t": 0.14, "p": Vector3(0.06, -0.185, -0.64), "d": Vector3(-0.16, 0.56, -0.81), "e": Vector3(0.1, -0.8, -0.58)},
			{"t": 0.22, "p": Vector3(0.16, -0.27, -0.5), "d": Vector3(-0.2, 0.7, -0.68), "e": Vector3(0.05, -0.7, -0.7)},
			{"t": 0.38, "p": Vector3(0.31, -0.36, -0.44), "d": Vector3(-0.15, 0.88, -0.44), "e": Vector3(0.0, -0.44, -0.9)}]},
	"crowbar": {"order": ["fore"],
		"fore": [
			{"t": 0.0, "p": Vector3(0.29, -0.31, -0.48), "d": Vector3(-0.05, 0.93, -0.3), "e": Vector3(0.0, -0.3, -0.95)},
			{"t": 0.09, "p": Vector3(0.42, -0.11, -0.3), "d": Vector3(0.32, 0.66, 0.68), "e": Vector3(-0.1, 0.68, -0.72)},
			{"t": 0.155, "p": Vector3(0.33, -0.075, -0.42), "d": Vector3(0.2, 0.97, 0.1), "e": Vector3(-0.15, 0.06, -0.98)},
			{"t": 0.2, "p": Vector3(0.11, -0.25, -0.58), "d": Vector3(-0.23, 0.52, -0.82), "e": Vector3(-0.1, -0.83, -0.55)},
			{"t": 0.26, "p": Vector3(-0.03, -0.38, -0.55), "d": Vector3(-0.66, 0.14, -0.74), "e": Vector3(0.0, -0.85, -0.52)},
			{"t": 0.35, "p": Vector3(-0.05, -0.42, -0.48), "d": Vector3(-0.78, 0.28, -0.55), "e": Vector3(0.0, -0.75, -0.66)},
			{"t": 0.52, "p": Vector3(0.18, -0.39, -0.46), "d": Vector3(-0.38, 0.76, -0.52), "e": Vector3(0.0, -0.55, -0.83)}],
		"bounce": [
			{"t": 0.26, "p": Vector3(0.17, -0.18, -0.52), "d": Vector3(-0.1, 0.84, -0.53), "e": Vector3(-0.1, -0.52, -0.84)},
			{"t": 0.36, "p": Vector3(0.27, -0.23, -0.46), "d": Vector3(0.1, 0.98, -0.12), "e": Vector3(-0.05, -0.12, -0.99)},
			{"t": 0.52, "p": Vector3(0.29, -0.3, -0.48), "d": Vector3(-0.03, 0.94, -0.28), "e": Vector3(0.0, -0.3, -0.95)}]},
	"plank": {"order": ["fore"],
		"fore": [
			{"t": 0.0, "p": Vector3(0.27, -0.35, -0.46), "d": Vector3(0.12, 0.92, -0.32), "e": Vector3(0.09, -0.32, -0.95)},
			{"t": 0.14, "p": Vector3(0.2, -0.09, -0.32), "d": Vector3(0.13, 0.58, 0.8), "e": Vector3(0.0, 0.8, -0.6)},
			{"t": 0.24, "p": Vector3(0.15, -0.065, -0.42), "d": Vector3(0.05, 0.99, 0.0), "e": Vector3(0.0, 0.0, -1.0)},
			{"t": 0.3, "p": Vector3(0.07, -0.35, -0.5), "d": Vector3(-0.1, 0.54, -0.83), "e": Vector3(0.0, -0.83, -0.55)},
			{"t": 0.37, "p": Vector3(0.04, -0.45, -0.52), "d": Vector3(-0.17, 0.12, -0.97), "e": Vector3(0.0, -0.98, -0.2)},
			{"t": 0.5, "p": Vector3(0.05, -0.46, -0.48), "d": Vector3(-0.19, 0.2, -0.96), "e": Vector3(0.0, -0.95, -0.3)},
			{"t": 0.76, "p": Vector3(0.21, -0.4, -0.43), "d": Vector3(0.05, 0.84, -0.53), "e": Vector3(0.06, -0.52, -0.84)}],
		"bounce": [
			{"t": 0.37, "p": Vector3(0.11, -0.27, -0.46), "d": Vector3(-0.04, 0.8, -0.6), "e": Vector3(0.0, -0.6, -0.8)},
			{"t": 0.5, "p": Vector3(0.2, -0.27, -0.42), "d": Vector3(0.08, 0.98, -0.16), "e": Vector3(0.05, -0.16, -0.98)},
			{"t": 0.76, "p": Vector3(0.26, -0.34, -0.45), "d": Vector3(0.11, 0.93, -0.3), "e": Vector3(0.09, -0.3, -0.95)}]},
	"broken_bottle": {"order": ["fore"],
		"fore": [
			{"t": 0.0, "p": Vector3(0.3, -0.35, -0.45), "d": Vector3(-0.25, 0.78, -0.57), "e": Vector3(0.0, -0.58, -0.8)},
			{"t": 0.06, "p": Vector3(0.39, -0.33, -0.34), "d": Vector3(-0.08, 0.55, -0.83), "e": Vector3(0.2, -0.8, -0.55)},
			{"t": 0.13, "p": Vector3(0.08, -0.19, -0.6), "d": Vector3(-0.17, 0.58, -0.82), "e": Vector3(0.05, -0.8, -0.58)},
			{"t": 0.175, "p": Vector3(0.04, -0.175, -0.64), "d": Vector3(-0.35, 0.45, -0.82), "e": Vector3(0.25, -0.8, -0.54)},
			{"t": 0.26, "p": Vector3(0.12, -0.27, -0.5), "d": Vector3(-0.35, 0.6, -0.71), "e": Vector3(0.0, -0.75, -0.65)},
			{"t": 0.42, "p": Vector3(0.28, -0.35, -0.44), "d": Vector3(-0.25, 0.75, -0.6), "e": Vector3(0.0, -0.6, -0.78)}]},
}


static func has(kind: String) -> bool:
	return SWINGS.has(kind)


## Schlüssel der Bahn `path`; nach einem Treffer gilt ab dem Trefferbild der Rückprall.
static func keys_of(kind: String, path: String, landed: bool) -> Array:
	var d: Dictionary = SWINGS[kind]
	var keys: Array = d[path]
	var b := "bounce_back" if path == "back" else "bounce"
	if not landed or not d.has(b):
		return keys
	var hit := float(HandsBalance.SWING_TIMES[kind]) * float(HandsBalance.SWING_HIT_AT[kind])
	return keys.filter(func(k: Dictionary) -> bool: return float(k["t"]) <= hit + 0.005) + (d[b] as Array)


static func _q(k: Dictionary) -> Quaternion:
	return Hands._melee_basis(k["d"], k["e"]).get_rotation_quaternion()


static func _near(q: Quaternion, to: Quaternion) -> Quaternion:
	return -q if q.dot(to) < 0.0 else q


## Lage der Waffe `t` Sekunden nach Beginn (Raum der Hände).
static func frame(kind: String, path: String, t: float, landed: bool) -> Transform3D:
	if path == "fore" and HandTool.has(kind):                   # Auftrag 67: aus Aufnahmen, die gesetzte Bahn gibt nur noch Ruhe, Trefferpunkt und Rückprall vor
		var dur := float(HandsBalance.SWING_TIMES[kind])
		return HandTool.frame(kind, t, landed, dur * float(HandsBalance.SWING_HIT_AT[kind]), dur, wind_time(kind, path), _set_frame.bind(kind, path, landed))
	return _set_frame(t, kind, path, landed)


## Gesetzte Bahn aus `SWINGS`.
static func _set_frame(t: float, kind: String, path: String, landed: bool) -> Transform3D:
	var keys := keys_of(kind, path, landed)
	var hit := float(HandsBalance.SWING_TIMES[kind]) * float(HandsBalance.SWING_HIT_AT[kind])
	var i := 0
	while i < keys.size() - 2 and t > float(keys[i + 1]["t"]):
		i += 1
	var a: Dictionary = keys[i]
	var b: Dictionary = keys[i + 1]
	var span := float(b["t"]) - float(a["t"])
	var u := clampf((t - float(a["t"])) / span, 0.0, 1.0)
	var va := Vector3.ZERO
	var vb := Vector3.ZERO
	var qa := _q(a)
	var qb := _near(_q(b), qa)
	var wa := Vector3.ZERO                   # Drehgeschwindigkeiten (rad/s) an beiden Enden
	var wb := Vector3.ZERO
	var step := _turn(qa, qb)
	# Nach einem Treffer beginnt der Rückprall neu: Das Tempo des Hiebs geht nicht hindurch
	var fresh := landed and (SWINGS[kind] as Dictionary).has("bounce") and absf(float(a["t"]) - hit) < 0.005
	if i > 0 and not fresh:
		var pre: Dictionary = keys[i - 1]
		var s0 := float(b["t"]) - float(pre["t"])
		va = ((b["p"] as Vector3) - (pre["p"] as Vector3)) / s0
		wa = (_turn(_near(_q(pre), qa), qa) + step) / s0
	elif fresh:
		va = ((b["p"] as Vector3) - (a["p"] as Vector3)) / span * 1.8
		wa = step / span * 1.8
	if i + 2 < keys.size():
		var post: Dictionary = keys[i + 2]
		var s1 := float(post["t"]) - float(a["t"])
		vb = ((post["p"] as Vector3) - (a["p"] as Vector3)) / s1
		wb = (step + _turn(qb, _near(_q(post), qb))) / s1
	var p := HandFight.arc(a["p"], va, b["p"], vb, span, u)
	var r := HandFight.arc(Vector3.ZERO, wa, step, wb, span, u)
	var q := qa
	if r.length() > 0.00001:
		q = Quaternion(r.normalized(), r.length()) * qa
	return Transform3D(Basis(q), Hands.from_cam(p))


## Drehung von `a` nach `b` als Drehvektor (rad).
static func _turn(a: Quaternion, b: Quaternion) -> Vector3:
	var d := (b * a.inverse()).normalized()
	if d.w < 0.0:
		d = -d
	var ang := d.get_angle()
	return d.get_axis() * ang if ang > 0.00001 else Vector3.ZERO


static func rest(kind: String) -> Transform3D:
	return _xf_key(((SWINGS[kind] as Dictionary)["fore"] as Array)[0])


static func cocked(kind: String) -> Transform3D:
	return _xf_key(((SWINGS[kind] as Dictionary)["fore"] as Array)[1])


static func _xf_key(k: Dictionary) -> Transform3D:
	return Transform3D(Basis(_q(k)), Hands.from_cam(k["p"]))


## Dauer des Ausholens (bis dahin ist die Ausgangslage aufgebraucht).
static func wind_time(kind: String, path: String) -> float:
	return float((((SWINGS[kind] as Dictionary)[path] as Array)[1] as Dictionary)["t"])


## Welche Bahn folgt: Wer durchgezogen hat, schlägt aus dem Schwung zurück; wer abgeprallt ist, holt neu aus.
static func next_path(kind: String, last: String, since: float, bounced: bool) -> String:
	var order: Array = (SWINGS[kind] as Dictionary)["order"]
	if last == "" or since > CHAIN or bounced:
		return order[0]
	return order[(order.find(last) + 1) % order.size()]
