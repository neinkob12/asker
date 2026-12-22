class_name HandPunch
extends RefCounted
## Schläge als **Gelenkkette** (Auftrag 59, zweite Runde: „der Arm fliegt noch zu starr, der Winkel passt nicht“). Reine Rechnung.
##
## Bisher waren Schläge Punkte im Bild, zwischen denen die Faust wanderte; der Arm hing hinterher. Ein echter Arm bewegt sich anders: Der Rumpf dreht,
## die Schulter kommt mit, der Oberarm schwingt in ihr, der Ellbogen öffnet sich, zuletzt dreht der Unterarm die Faust ein. Darum nennt `KEYS` nur
## Haltungen, dazwischen laufen **Gelenkwinkel**, jeder mit eigenem Vorsprung (`LEAD`). Die Bögen der Faust ergeben sich daraus von selbst.
##
## Eine Haltung (rechte Hand, die linke wird gespiegelt):
##   yaw   Drehung des Rumpfs (Grad, + = die schlagende Schulter kommt vor)     lean  Rumpf verschoben (m: rechts, hoch, −Z vor)
##   k     Knöchel im Kamerabild     e  wohin der Ellbogen zeigt (Kamerabild)    b  Richtung des Handrückens    c  Faust (1 = zu)    s  Größe
##
## Vorbild sind Messungen (Quellen in docs/haende.md): Beim Geraden kommt die Schulter rund 15 cm vor und zur Mitte, der Ellbogen zeigt erst nach
## unten und kommt im Schlag auf die Linie Schulter–Faust, die Faust dreht sich in den letzten 80 ms ein. Beim Haken bleibt der Arm fast fest
## gebeugt, Unterarm auf Höhe der Faust, der Rumpf macht den Schwung. Beim Aufwärtshaken steht der Unterarm senkrecht, Handfläche zu dir.

const PIVOT := Vector3(0.0, -0.27, 0.13)          # Drehachse des Rumpfs (Raum der Hände)
const SHOULDER := Vector3(0.19, -0.27, 0.12)      # schlagende Schulter in der Deckung: 25 cm unter den Augen, fast darunter (nicht dahinter)
## So viel früher (s) kehrt ein Gelenk nach dem Ausholen um: Rumpf, Verschieben, Oberarm, Ellbogen, Hand. Der Rumpf zieht also schon, während die
## Faust noch ausholt. (Ein Vorsprung bis in den Treffer hinein bremste die Faust genau dort, wo sie am schnellsten sein muss.)
const LEAD := [0.03, 0.025, 0.014, 0.0, -0.012]
## Tempo im Treffer gegen das mittlere Tempo des Schlags (über 1 = wird bis zum Treffer schneller), je Gelenk wie `LEAD`
const DRIVE := [1.15, 0.9, 1.55, 1.7, 1.8]
const LANDED_DRIVE := 0.45                        # Anteil des Tempos gleich nach einem Treffer
const N := 13                                     # Zahlen je Haltung: Rumpf 1, Ort 3, Oberarm 3, Ellbogen 1, Hand 3, Faust, Größe
const GROUP := [0, 1, 1, 1, 2, 2, 2, 3, 4, 4, 4, 4, 4]

const KEYS := {
	# Gerade mit der vorderen Hand: kaum Ausholen, aus der Deckung heraus und auf demselben Weg zurück
	"jab": {"landed": 0.5, "keys": [
		{"yaw": -8, "lean": Vector3(0.0, -0.005, 0.02), "k": Vector3(0.17, -0.12, -0.34), "e": Vector3(0.3, -0.6, -0.05), "b": Vector3(0.9, 0.1, -0.35), "c": 0.9},
		{"yaw": 32, "lean": Vector3(-0.02, 0.05, -0.05), "k": Vector3(0.0, 0.0, -0.72), "e": Vector3(0.44, -0.4, -0.3), "b": Vector3(0.3, 1.0, 0.0), "s": 1.08},
		{"yaw": 37, "lean": Vector3(-0.025, 0.055, -0.07), "k": Vector3(-0.015, 0.012, -0.77), "e": Vector3(0.44, -0.36, -0.34), "b": Vector3(0.12, 1.0, 0.0), "s": 1.08},
		{"yaw": 9, "lean": Vector3(0.0, 0.01, 0.0), "k": Vector3(0.15, -0.1, -0.47), "e": Vector3(0.32, -0.55, -0.12), "b": Vector3(0.8, 0.3, -0.4), "c": 0.92}]},
	# Rechte Gerade mit der hinteren Hand, leicht von oben: Der Rumpf dreht weit, der Ellbogen kommt außen hoch hinter die Faust
	"over": {"landed": 0.55, "keys": [
		{"yaw": -20, "lean": Vector3(0.02, 0.0, 0.0), "k": Vector3(0.26, 0.05, -0.2), "e": Vector3(0.44, -0.42, 0.03), "b": Vector3(0.95, 0.1, -0.1), "c": 0.92},
		{"yaw": 42, "lean": Vector3(-0.03, 0.05, -0.03), "k": Vector3(0.0, 0.0, -0.72), "e": Vector3(0.44, -0.27, -0.28), "b": Vector3(0.3, 1.0, 0.0), "s": 1.1},
		{"yaw": 52, "lean": Vector3(-0.045, 0.035, -0.055), "k": Vector3(-0.05, -0.05, -0.75), "e": Vector3(0.4, -0.3, -0.32), "b": Vector3(0.05, 1.0, -0.1), "s": 1.1},
		{"yaw": 16, "lean": Vector3(0.0, 0.0, -0.01), "k": Vector3(0.12, -0.17, -0.47), "e": Vector3(0.34, -0.58, -0.12), "b": Vector3(0.75, 0.3, -0.5), "c": 0.9}]},
	# Haken: eng ausholen (Faust am Kinn, Ellbogen tief), dann steigt der Ellbogen, der Unterarm klappt quer und der Rumpf reißt ihn durch die Mitte
	"hook": {"landed": 0.8, "keys": [
		{"yaw": -32, "lean": Vector3(0.02, -0.02, 0.0), "k": Vector3(0.46, 0.0, -0.21), "e": Vector3(0.5, -0.36, 0.0), "b": Vector3(0.9, 0.1, 0.1), "c": 0.92},
		{"yaw": 34, "lean": Vector3(0.0, 0.03, -0.01), "k": Vector3(0.0, 0.0, -0.57), "e": Vector3(0.62, -0.06, -0.38), "b": Vector3(0.1, 0.45, -1.0), "s": 1.08},
		{"yaw": 60, "lean": Vector3(0.0, 0.02, -0.02), "k": Vector3(-0.3, -0.03, -0.41), "e": Vector3(0.3, -0.12, -0.74), "b": Vector3(-0.3, 0.45, -0.9), "s": 1.06},
		{"yaw": 22, "lean": Vector3(0.0, 0.0, -0.01), "k": Vector3(0.1, -0.19, -0.43), "e": Vector3(0.34, -0.58, -0.12), "b": Vector3(0.4, 0.1, -0.9), "c": 0.9}]},
	# Aufwärtshaken: in die Knie, der Unterarm sinkt bis in die Waagerechte, dann drücken Beine und Rumpf die Faust senkrecht hoch
	"upper": {"landed": 0.75, "keys": [
		{"yaw": -26, "lean": Vector3(0.02, -0.07, 0.02), "k": Vector3(0.18, -0.45, -0.3), "e": Vector3(0.32, -0.56, 0.05), "b": Vector3(0.5, -1.0, -0.1), "c": 0.92},
		{"yaw": 32, "lean": Vector3(-0.03, 0.02, -0.03), "k": Vector3(0.0, 0.0, -0.53), "e": Vector3(0.14, -0.8, -0.42), "b": Vector3(0.1, -0.05, -1.0), "s": 1.06},
		{"yaw": 42, "lean": Vector3(-0.04, 0.08, -0.04), "k": Vector3(-0.05, 0.25, -0.31), "e": Vector3(0.16, -0.5, -0.66), "b": Vector3(-0.1, 0.25, -1.0), "s": 1.04},
		{"yaw": 16, "lean": Vector3(0.0, 0.02, -0.01), "k": Vector3(0.12, 0.0, -0.42), "e": Vector3(0.28, -0.5, -0.25), "b": Vector3(0.5, 0.0, -0.9), "c": 0.9}]},
	# Körperhaken: tief in die Knie, von unten außen in die Rippen
	"body": {"landed": 0.75, "keys": [
		{"yaw": -30, "lean": Vector3(0.02, -0.06, 0.02), "k": Vector3(0.47, -0.18, -0.225), "e": Vector3(0.5, -0.46, 0.0), "b": Vector3(0.9, -0.1, 0.0), "c": 0.92},
		{"yaw": 34, "lean": Vector3(-0.01, -0.04, -0.03), "k": Vector3(0.02, -0.17, -0.565), "e": Vector3(0.54, -0.36, -0.38), "b": Vector3(0.15, 0.2, -1.0), "s": 1.08},
		{"yaw": 56, "lean": Vector3(0.0, -0.02, -0.03), "k": Vector3(-0.28, -0.02, -0.32), "e": Vector3(0.3, -0.26, -0.74), "b": Vector3(-0.2, 0.3, -1.0), "s": 1.06},
		{"yaw": 22, "lean": Vector3(0.0, 0.0, -0.01), "k": Vector3(0.1, -0.14, -0.43), "e": Vector3(0.3, -0.5, -0.2), "b": Vector3(0.5, 0.0, -0.9), "c": 0.9}]},
	# Schwerer Schwinger: ganzer Körper, länger und leicht von oben
	"heavy": {"landed": 0.85, "keys": [
		{"yaw": -46, "lean": Vector3(0.03, -0.02, 0.04), "k": Vector3(0.52, 0.06, -0.13), "e": Vector3(0.58, -0.3, 0.06), "b": Vector3(0.95, 0.2, 0.1), "c": 1.0},
		{"yaw": 44, "lean": Vector3(0.0, 0.04, -0.03), "k": Vector3(0.0, 0.0, -0.68), "e": Vector3(0.64, -0.05, -0.38), "b": Vector3(0.2, 0.75, -0.8), "s": 1.12},
		{"yaw": 74, "lean": Vector3(-0.02, 0.01, -0.05), "k": Vector3(-0.3, -0.04, -0.52), "e": Vector3(0.34, -0.1, -0.7), "b": Vector3(-0.35, 0.6, -0.8), "s": 1.1},
		{"yaw": 24, "lean": Vector3(0.0, 0.0, -0.02), "k": Vector3(0.14, -0.17, -0.46), "e": Vector3(0.32, -0.6, -0.12), "b": Vector3(0.45, 0.2, -0.8), "c": 0.92}]},
}


static func has(kind: String) -> bool:
	return KEYS.has(kind)


static func _flip(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, v.z)


static func _flip_q(q: Quaternion) -> Quaternion:
	return Quaternion(q.x, -q.y, -q.z, q.w)


static func _log(q: Quaternion) -> Vector3:
	var p := q if q.w >= 0.0 else -q
	var a := p.get_angle()
	return Vector3.ZERO if a < 0.00001 else p.get_axis() * a


static func _exp(v: Vector3) -> Quaternion:
	var a := v.length()
	return Quaternion.IDENTITY if a < 0.00001 else Quaternion(v / a, a)


static func _knuckle(sc: float) -> Vector3:
	return Vector3(0.0, -0.012, HandMesh.finger_origin(1, 1.0).z - 0.012) * sc


static func _shoulder(yaw: float, lean: Vector3, sh0: Vector3) -> Vector3:
	return PIVOT + Basis(Vector3.UP, deg_to_rad(yaw)) * (sh0 - PIVOT) + lean


## Gelenke zu Schulter, Knöchel und Ellbogenrichtung (alles rechts, Raum der Hände). `q` fest (Deckung) oder leer: gerades Handgelenk, Rücken `b`.
## Gibt {yaw, lean, u (Oberarm im Rumpf), f (Grad), h (Hand im Unterarm), c, s}
static func _solve(yaw: float, lean: Vector3, sh0: Vector3, k: Vector3, pole: Vector3, b: Vector3, q0: Variant, c: float, sc: float) -> Dictionary:
	var l1 := HandFight.UPPER_ARM * sc
	var l2 := HandMesh.elbow_z() * sc
	var kn := _knuckle(sc)
	var sh := _shoulder(yaw, lean, sh0)
	var dir := (k - pole).normalized()
	var q := Basis.IDENTITY
	var elbow := pole
	for n in 8:
		q = Basis(q0 as Quaternion) if q0 != null else HandFight.hand_basis(dir, b)
		var wrist := k - q * kn
		var to := wrist - sh
		var d := to.length()
		var lim := clampf(d, absf(l1 - l2) + 0.05, (l1 + l2) * 0.985)
		if absf(lim - d) > 0.00001:                # Arm zu kurz oder zu lang: Der Rumpf geht mit
			lean += to.normalized() * (d - lim)
			sh = _shoulder(yaw, lean, sh0)
			to = wrist - sh
			d = to.length()
		var ax := to.normalized()
		var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
		var out := pole - sh
		out = out - ax * out.dot(ax)
		elbow = sh + ax * along + out.normalized() * sqrt(maxf(l1 * l1 - along * along, 0.0))
		dir = (wrist - elbow).normalized()
	var up := (elbow - sh).normalized()
	var hinge := up.cross(dir).normalized()
	var ub := Basis(hinge, up.cross(hinge), up)
	var fb := Basis(hinge, dir.cross(hinge), dir)
	return {"yaw": yaw, "lean": lean, "u": (Basis(Vector3.UP, deg_to_rad(yaw)).inverse() * ub).get_rotation_quaternion(), "f": rad_to_deg(up.angle_to(dir)),
		"h": (fb.inverse() * q).get_rotation_quaternion(), "c": c, "s": sc}


static func _pack(p: Dictionary, ref: Dictionary) -> PackedFloat64Array:
	var u := _log((ref["u"] as Quaternion).inverse() * (p["u"] as Quaternion))
	var h := _log((ref["h"] as Quaternion).inverse() * (p["h"] as Quaternion))
	var l: Vector3 = p["lean"]
	return PackedFloat64Array([p["yaw"], l.x, l.y, l.z, u.x, u.y, u.z, p["f"], h.x, h.y, h.z, p["c"], p["s"]])


## Haltung der schlagenden Hand, gleiche Angaben und gleiches Ergebnis wie `HandFight.strike_pose`.
static func pose(kind: String, side: int, t: float, landed: bool, depth: float, home: Dictionary, home_sh: Vector3, v: Dictionary) -> Dictionary:
	var left := side == 0
	var spec: Dictionary = KEYS[kind]
	var keys: Array = spec["keys"]
	var at: Array = HandFight.data(kind)["at"]
	var ts := [0.0, float(at[0]), float(at[1]), float(at[2]), float(at[3]), HandFight.length(kind, landed)]
	var hs := _flip(home_sh) if left else home_sh
	var sh0 := SHOULDER
	var hk: Vector3 = _flip(home["k"]) if left else home["k"]
	var he: Vector3 = _flip(home["e"]) if left else home["e"]
	var hq: Quaternion = _flip_q(home["q"]) if left else home["q"]
	var hit_z := ((keys[1] as Dictionary)["k"] as Vector3).z
	var dz := 0.0 if depth <= 0.0 else -clampf(depth, HandFight.DEPTH_MIN, HandFight.DEPTH_MAX) - hit_z
	var tilt := deg_to_rad(float(v["tilt"]))
	var far := [0.0, dz, dz, dz * 0.4]
	var st: Array = []
	for i in 4:
		var p: Dictionary = keys[i]
		var k: Vector3 = p["k"]
		var swing := i == 0 or i == 2
		if swing:
			k = Vector3(k.x * float(v["wide"]), k.y + float(v["high"]), k.z)
		k = k.rotated(Vector3.BACK, tilt)              # um das Fadenkreuz gekippt: der Trefferpunkt bleibt, wo er ist
		var move := Vector3(0, 0, float(far[i]))
		var yaw := float(p["yaw"]) * (float(v["wide"]) if swing else 1.0)
		st.append(_solve(yaw, (p["lean"] as Vector3) + move, sh0, HandFight.to_hands(k + move), HandFight.to_hands((p["e"] as Vector3) + move), p["b"], null, float(p.get("c", 1.0)), float(p.get("s", 1.0))))
	var rest := _solve(0.0, Vector3.ZERO, sh0, HandFight.to_hands(hk), HandFight.to_hands(he), Vector3.UP, hq, float(home["c"]), float(home["s"]))
	var ref: Dictionary = st[1]
	var ks := [_pack(rest, ref), _pack(st[0], ref), _pack(st[1], ref), _pack(st[2], ref), _pack(st[3], ref), _pack(rest, ref)]
	if landed:
		var part := float(spec["landed"])             # der Körper bremst die Faust, der Rumpf dreht weiter
		for n in N:
			ks[3][n] = lerpf(ks[2][n], ks[3][n], lerpf(part, 1.0, 0.5) if n == 0 else part)
	var x := PackedFloat64Array()
	x.resize(N)
	for n in N:
		var g: int = GROUP[n]
		ts[1] = maxf(float(at[0]) - float(LEAD[g]), 0.03)
		var i := 0
		while i < 4 and t > float(ts[i + 1]):
			i += 1
		var span := float(ts[i + 1]) - float(ts[i])
		x[n] = _hermite(ks[i][n], _rate(ks, ts, i, n, landed and i == 2), ks[i + 1][n], _rate(ks, ts, i + 1, n, false), span, clampf((t - float(ts[i])) / span, 0.0, 1.0))
	var out := _forward(x, ref, sh0)
	# In der Deckung gilt deren Ellbogen
	var near := 1.0 - smoothstep(0.0, 1.0, minf(t / float(at[0]), (float(ts[5]) - t) / ((float(ts[5]) - float(ts[4])) * 0.8)))
	out["e"] = (out["e"] as Vector3).lerp(he, near)
	out["sh"] = (out["sh"] as Vector3).lerp(hs, near)
	if left:
		out = {"k": _flip(out["k"]), "q": _flip_q(out["q"]), "e": _flip(out["e"]), "c": out["c"], "s": out["s"], "sh": _flip(out["sh"])}
	return out


static func _forward(x: PackedFloat64Array, ref: Dictionary, sh0: Vector3) -> Dictionary:
	var sc := x[12]
	var body := Basis(Vector3.UP, deg_to_rad(x[0]))
	var sh := _shoulder(x[0], Vector3(x[1], x[2], x[3]), sh0)
	var ub := body * Basis((ref["u"] as Quaternion) * _exp(Vector3(x[4], x[5], x[6])))
	var elbow := sh + ub.z * HandFight.UPPER_ARM * sc
	var fb := Basis(ub.x, deg_to_rad(x[7])) * ub
	var wrist := elbow + fb.z * HandMesh.elbow_z() * sc
	var q := fb * Basis((ref["h"] as Quaternion) * _exp(Vector3(x[8], x[9], x[10])))
	return {"k": HandFight.to_cam(wrist + q * _knuckle(sc)), "q": q.get_rotation_quaternion(), "e": HandFight.to_cam(elbow), "c": clampf(x[11], 0.0, 1.0), "s": sc, "sh": sh}


## Tempo eines Gelenks an der Haltung `i`: an Umkehrpunkten null, im Treffer mit Schwung (`DRIVE`), sonst aus den Nachbarn.
static func _rate(ks: Array, ts: Array, i: int, n: int, after_hit: bool) -> float:
	if i <= 0 or i >= 5:
		return 0.0
	var a: float = (ks[i][n] - ks[i - 1][n]) / (float(ts[i]) - float(ts[i - 1]))
	var b: float = (ks[i + 1][n] - ks[i][n]) / (float(ts[i + 1]) - float(ts[i]))
	if i == 2:
		return a * float(DRIVE[GROUP[n]]) * (LANDED_DRIVE if after_hit else 1.0)
	if a * b <= 0.0:
		return 0.0
	return 2.0 * a * b / (a + b)                      # harmonisches Mittel: schwingt nie über


static func _hermite(a: float, va: float, b: float, vb: float, span: float, u: float) -> float:
	var u2 := u * u
	var u3 := u2 * u
	return a * (2.0 * u3 - 3.0 * u2 + 1.0) + va * span * (u3 - 2.0 * u2 + u) + b * (3.0 * u2 - 2.0 * u3) + vb * span * (u3 - u2)
