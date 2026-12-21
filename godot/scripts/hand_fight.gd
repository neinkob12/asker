class_name HandFight
extends RefCounted
## Faustkampf in Ego-Sicht (Auftrag 56, Strang „haende“): Haltungen und Schläge als Daten, dazu die reine Rechnung (ohne Knoten).
## Beschreibung und Stellschrauben: `godot/docs/haende.md`, Abschnitt „Faustkampf“.
##
## Gedacht wird **vom Bild und von der Faust aus**: Eine Haltung sagt, wo die Knöchel im Kamerabild stehen, wohin die Faust zeigt, wo
## der Handrücken hinschaut und wo der Ellbogen ist. Der Arm folgt daraus. So endet jeder Schlag auf den Zentimeter am Fadenkreuz.
##   k  Knöchel im Kamerabild (m: rechts, hoch, −Z nach vorn), x = y = 0 ist das Fadenkreuz
##   h  Richtung der Faust (vom Handgelenk zu den Knöcheln)
##   b  Richtung des Handrückens
##   e  Ort des Ellbogens im Kamerabild (gibt die Richtung des Unterarms vor)
##   c  Krümmung der Finger (0 offen, 1 Faust; fehlt = 1)
##   s  Größe der Hand (1 = echt; beim Treffer etwas größer, weil eine gestreckte Hand im weiten Blickwinkel sonst wegschrumpft)
## Alles für die rechte Hand, die linke wird gespiegelt.

# --- Haltungen ---
const REST := {"k": Vector3(0.27, -0.42, -0.42), "h": Vector3(-0.12, 0.3, -1.0), "b": Vector3(0.75, 0.65, 0.1), "e": Vector3(0.36, -0.62, -0.1), "c": 0.45}
const GUARD := {"k": Vector3(0.165, -0.13, -0.56), "h": Vector3(-0.22, 0.86, -0.46), "b": Vector3(0.7, -0.15, -0.7), "e": Vector3(0.25, -0.5, -0.4), "s": 0.92}
const BLOCK := {"k": Vector3(0.092, -0.01, -0.47), "h": Vector3(-0.1, 1.0, -0.08), "b": Vector3(0.45, 0.0, -0.9), "e": Vector3(0.155, -0.43, -0.45), "s": 0.92}
const RUN := {"k": Vector3(0.24, -0.35, -0.46), "h": Vector3(-0.25, 0.45, -0.85), "b": Vector3(0.95, 0.3, 0.0), "e": Vector3(0.36, -0.55, -0.12), "c": 0.75}
const CHARGE := {"k": Vector3(0.235, -0.15, -0.36), "h": Vector3(-0.32, 0.5, -0.8), "b": Vector3(0.75, 0.6, 0.05), "e": Vector3(0.42, -0.36, -0.12)}
const COVER := Vector3(-0.035, 0.03, 0.05)       # so weit geht die andere Faust beim Schlag zum Kinn (Zuschlag auf die Deckung)

# --- Schläge ---
## Zeiten in Sekunden: `wind` Ende des Ausholens, `hit` Treffer, `len` Ende (wieder in der Deckung). `keys`: `wind` Ausholen, `via`
## Stützpunkt der Bahn (macht den Bogen), `hit` Treffer am Fadenkreuz, `past` so weit geht ein Fehlschlag durch.
## `ease` Beschleunigung bis zum Treffer (1 gleichmäßig, 2 = am Ende am schnellsten). `cam`: Drehung der Kamera in Grad (Nicken hoch,
## Gieren nach links, Rollen nach links) beim Ausholen, beim Treffer und als Stoß, wenn es trifft. `side` ist die übliche Hand.
## `push` Weg, den ein Getroffener rutscht (m), `dir` Richtung des Stoßes (rechts, hoch, vorn), `stop` Halt beim Treffer (s).
const STRIKES := {
	"jab": {"side": 0, "wind": 0.045, "hit": 0.115, "len": 0.4, "ease": 1.6, "push": 0.1, "dir": Vector3(0, 0.15, 1), "stop": 0.045,
		"keys": {
			"wind": {"k": Vector3(0.155, -0.13, -0.42), "h": Vector3(-0.2, 0.6, -0.75), "b": Vector3(0.75, 0.5, -0.1), "e": Vector3(0.26, -0.46, -0.24)},
			"via": Vector3(0.09, -0.065, -0.53),
			"hit": {"k": Vector3(0.0, 0.0, -0.6), "h": Vector3(-0.1, 0.12, -1.0), "b": Vector3(0.12, 1.0, 0.12), "e": Vector3(0.125, -0.19, -0.3), "s": 1.22},
			"past": {"k": Vector3(-0.025, 0.005, -0.68), "h": Vector3(-0.14, 0.08, -1.0), "b": Vector3(0.0, 1.0, 0.1), "e": Vector3(0.11, -0.17, -0.37), "s": 1.22}},
		"cam": {"wind": Vector3(0.2, -0.5, 0.2), "hit": Vector3(-0.3, 1.0, -0.5), "shock": Vector3(1.0, -0.5, 0.6)}},
	"cross": {"side": 1, "wind": 0.07, "hit": 0.15, "len": 0.48, "ease": 1.8, "push": 0.18, "dir": Vector3(0, 0.15, 1), "stop": 0.06,
		"keys": {
			"wind": {"k": Vector3(0.2, -0.135, -0.36), "h": Vector3(-0.25, 0.55, -0.8), "b": Vector3(0.8, 0.5, 0.0), "e": Vector3(0.34, -0.42, -0.16)},
			"via": Vector3(0.14, -0.05, -0.52),
			"hit": {"k": Vector3(0.0, 0.0, -0.62), "h": Vector3(-0.16, 0.1, -1.0), "b": Vector3(0.05, 1.0, 0.1), "e": Vector3(0.155, -0.17, -0.32), "s": 1.28},
			"past": {"k": Vector3(-0.07, -0.02, -0.7), "h": Vector3(-0.26, 0.04, -1.0), "b": Vector3(-0.15, 1.0, 0.05), "e": Vector3(0.12, -0.16, -0.38), "s": 1.28}},
		"cam": {"wind": Vector3(0.3, -1.3, 0.6), "hit": Vector3(-0.6, 2.2, -1.2), "shock": Vector3(1.6, -0.8, 1.0)}},
	"hook": {"side": 0, "wind": 0.08, "hit": 0.17, "len": 0.52, "ease": 1.7, "push": 0.22, "dir": Vector3(-0.75, 0.15, 0.65), "stop": 0.07,
		"keys": {
			"wind": {"k": Vector3(0.3, -0.12, -0.38), "h": Vector3(-0.1, 0.45, -0.85), "b": Vector3(0.75, 0.6, 0.1), "e": Vector3(0.46, -0.32, -0.16)},
			"via": Vector3(0.36, 0.0, -0.66),
			"hit": {"k": Vector3(0.0, -0.005, -0.6), "h": Vector3(-1.0, 0.1, -0.3), "b": Vector3(-0.25, 0.75, -0.62), "e": Vector3(0.3, -0.1, -0.42), "s": 1.2},
			"past": {"k": Vector3(-0.17, 0.01, -0.52), "h": Vector3(-1.0, 0.1, 0.25), "b": Vector3(0.25, 0.75, -0.6), "e": Vector3(0.25, -0.12, -0.52), "s": 1.12}},
		"cam": {"wind": Vector3(0.0, -1.6, -0.8), "hit": Vector3(-0.3, 2.8, 1.6), "shock": Vector3(0.4, -1.4, -1.6)}},
	"upper": {"side": 1, "wind": 0.09, "hit": 0.185, "len": 0.56, "ease": 1.6, "push": 0.14, "dir": Vector3(0, 0.7, 0.7), "stop": 0.075,
		"keys": {
			"wind": {"k": Vector3(0.19, -0.33, -0.42), "h": Vector3(-0.15, 0.1, -1.0), "b": Vector3(0.55, -0.8, 0.0), "e": Vector3(0.3, -0.42, -0.1)},
			"via": Vector3(0.07, -0.34, -0.66),
			"hit": {"k": Vector3(0.0, 0.0, -0.6), "h": Vector3(-0.12, 1.0, -0.22), "b": Vector3(0.12, -0.2, -1.0), "e": Vector3(0.1, -0.42, -0.5), "s": 1.12},
			"past": {"k": Vector3(-0.04, 0.16, -0.54), "h": Vector3(-0.2, 1.0, 0.12), "b": Vector3(0.15, 0.1, -1.0), "e": Vector3(0.08, -0.28, -0.54), "s": 1.12}},
		"cam": {"wind": Vector3(-1.2, -1.0, 0.9), "hit": Vector3(1.8, 1.4, -0.9), "shock": Vector3(1.2, 0.0, 1.0)}},
	"heavy": {"side": 1, "wind": 0.04, "hit": 0.15, "len": 0.66, "ease": 2.1, "push": 0.0, "dir": Vector3(-0.12, 0.2, 1), "stop": 0.1,
		"keys": {
			"wind": {"k": Vector3(0.27, -0.08, -0.33), "h": Vector3(-0.3, 0.55, -0.75), "b": Vector3(0.75, 0.6, 0.05), "e": Vector3(0.46, -0.3, -0.08)},
			"via": Vector3(0.28, 0.09, -0.54),
			"hit": {"k": Vector3(0.0, 0.0, -0.6), "h": Vector3(-0.32, -0.1, -1.0), "b": Vector3(-0.15, 1.0, -0.1), "e": Vector3(0.225, -0.09, -0.32), "s": 1.36},
			"past": {"k": Vector3(-0.17, -0.12, -0.64), "h": Vector3(-0.6, -0.35, -0.85), "b": Vector3(-0.4, 0.9, -0.2), "e": Vector3(0.09, -0.1, -0.38), "s": 1.36}},
		"cam": {"wind": Vector3(0.6, -2.2, 1.2), "hit": Vector3(-1.4, 3.6, -2.2), "shock": Vector3(2.4, -1.4, 1.8)}},
	# Wurf: offene Hand schnellt über die Schulter nach vorn (nur Bild, trifft selbst nichts)
	"throw": {"side": 1, "wind": 0.0, "hit": 0.06, "len": 0.42, "ease": 1.4, "push": 0.0, "dir": Vector3(0, 0, 1), "stop": 0.0,
		"keys": {
			"wind": {"k": Vector3(0.24, -0.02, -0.34), "h": Vector3(-0.1, 1.0, 0.1), "b": Vector3(0.3, 0.1, 0.9), "e": Vector3(0.36, -0.3, -0.24), "c": 0.6},
			"via": Vector3(0.2, 0.06, -0.52),
			"hit": {"k": Vector3(0.09, -0.02, -0.64), "h": Vector3(-0.15, 0.5, -0.9), "b": Vector3(0.1, 0.9, 0.5), "e": Vector3(0.28, -0.26, -0.34), "c": 0.2},
			"past": {"k": Vector3(0.02, -0.14, -0.66), "h": Vector3(-0.3, -0.2, -1.0), "b": Vector3(0.0, 1.0, -0.2), "e": Vector3(0.26, -0.24, -0.34), "c": 0.15}},
		"cam": {"wind": Vector3(0.4, -0.8, 0.4), "hit": Vector3(-0.9, 1.4, -0.7), "shock": Vector3.ZERO}},
	# Schubsen: beide offenen Handflächen stoßen vor (die Bahn gilt für beide Hände, `both`)
	"shove": {"side": 1, "both": true, "wind": 0.06, "hit": 0.14, "len": 0.5, "ease": 1.5, "push": 0.0, "dir": Vector3(0, 0.1, 1), "stop": 0.07,
		"keys": {
			"wind": {"k": Vector3(0.14, -0.13, -0.36), "h": Vector3(-0.1, 1.0, -0.2), "b": Vector3(0.1, 0.25, 1.0), "e": Vector3(0.28, -0.45, -0.2), "c": 0.2},
			"via": Vector3(0.125, -0.15, -0.5),
			"hit": {"k": Vector3(0.1, -0.12, -0.62), "h": Vector3(-0.12, 1.0, -0.18), "b": Vector3(0.05, 0.2, 1.0), "e": Vector3(0.24, -0.36, -0.34), "c": 0.06, "s": 1.1},
			"past": {"k": Vector3(0.095, -0.12, -0.68), "h": Vector3(-0.12, 0.9, -0.45), "b": Vector3(0.05, 0.45, 0.9), "e": Vector3(0.22, -0.34, -0.38), "c": 0.06, "s": 1.1}},
		"cam": {"wind": Vector3(0.5, 0.0, 0.0), "hit": Vector3(-1.2, 0.0, 0.0), "shock": Vector3(1.6, 0.0, 0.5)}},
}

## Reihenfolge der Tipp-Schläge: abwechselnd links und rechts, jeder dritte ist der starke Abschluss (Haken, Aufwärtshaken).
const CHAIN := [[0, "jab"], [1, "cross"], [0, "hook"], [1, "cross"], [0, "jab"], [1, "upper"]]

# --- Stellschrauben ---
const MISS_TIME := 0.075           # so lange läuft ein Fehlschlag über den Trefferpunkt hinaus
const MISS_SLOWER := 0.1           # und so viel länger dauert dann das Zurückziehen (s)
const RETURN_DECAY := 5.2          # Zurückziehen: Dämpfung und Schwingung der Feder (größer = härter, weniger Nachfedern)
const RETURN_SWING := 4.6
const DEPTH_MIN := 0.42            # näher als das trifft die Faust nie (m vor der Kamera: sonst füllt sie das Bild)
const DEPTH_MAX := 0.78            # weiter als das reicht kein Arm
const CHAIN_WINDOW := 1.1          # so lange nach einem Schlag geht die Reihe weiter (wie `ActionsBalance.COMBO_WINDOW`)


static func has(kind: String) -> bool:
	return STRIKES.has(kind)


static func data(kind: String) -> Dictionary:
	return STRIKES.get(kind, STRIKES["jab"])


## Sekunden vom Beginn bis zum Trefferbild.
static func hit_time(kind: String) -> float:
	return float(data(kind)["hit"])


## Dauer des Schlags bis zurück in die Deckung (ohne Halt beim Treffer).
static func length(kind: String, landed: bool) -> float:
	return float(data(kind)["len"]) + (0.0 if landed else MISS_SLOWER)


## Haltung aus den Daten in Zahlen, für die linke Hand gespiegelt: {k, q (Drehung der Hand), e, c, s}.
static func resolve(p: Dictionary, side: int) -> Dictionary:
	var m := Vector3(-1.0 if side == 0 else 1.0, 1.0, 1.0)
	return {"k": (p["k"] as Vector3) * m, "q": hand_basis((p["h"] as Vector3) * m, (p["b"] as Vector3) * m).get_rotation_quaternion(),
		"e": (p["e"] as Vector3) * m, "c": float(p.get("c", 1.0)), "s": float(p.get("s", 1.0))}


## Drehung der Hand: Finger zeigen nach `h`, der Handrücken möglichst nach `b`.
static func hand_basis(h: Vector3, b: Vector3) -> Basis:
	var z := -h.normalized()
	var y := b - z * b.dot(z)
	if y.length() < 0.0001:
		y = Vector3.UP - z * z.y
	y = y.normalized()
	return Basis(y.cross(z), y, z)


static func mix(a: Dictionary, b: Dictionary, u: float) -> Dictionary:
	return {"k": (a["k"] as Vector3).lerp(b["k"], u), "q": (a["q"] as Quaternion).slerp(b["q"], clampf(u, 0.0, 1.0)), "e": (a["e"] as Vector3).lerp(b["e"], u),
		"c": lerpf(float(a["c"]), float(b["c"]), clampf(u, 0.0, 1.0)), "s": lerpf(float(a["s"]), float(b["s"]), u)}


## Weg zurück als gedämpfte Feder: 0 beim Treffer, 1 in der Deckung, schießt leicht über und schwingt nach.
static func spring_back(u: float) -> float:
	if u >= 1.0:
		return 1.0
	var f := 1.0 - exp(-RETURN_DECAY * u) * (cos(RETURN_SWING * u) + RETURN_DECAY / RETURN_SWING * sin(RETURN_SWING * u))
	return lerpf(f, 1.0, smoothstep(0.75, 1.0, u))       # am Ende genau in der Deckung


## Haltung der schlagenden Hand `t` Sekunden nach Beginn (ohne Halt). `landed`: getroffen (sonst geht der Schlag durch), `depth`:
## Tiefe des Trefferpunkts vor der Kamera (m, 0 = aus den Daten), `home`: Deckung (aufgelöst), dorthin geht es zurück.
static func strike_pose(kind: String, side: int, t: float, landed: bool, depth: float, home: Dictionary) -> Dictionary:
	var d := data(kind)
	var keys: Dictionary = d["keys"]
	var hit := _at_depth(keys["hit"], keys["hit"], depth)
	var tw := float(d["wind"])
	var th := float(d["hit"])
	var wind := resolve(keys["wind"], side)
	var hp := resolve(hit, side)
	if t <= tw:
		return mix(home, wind, smoothstep(0.0, 1.0, t / maxf(tw, 0.0001)))
	if t <= th:
		var u := pow((t - tw) / maxf(th - tw, 0.0001), float(d["ease"]))
		var out := mix(wind, hp, u)
		var m := Vector3(-1.0 if side == 0 else 1.0, 1.0, 1.0)
		var via := (keys["via"] as Vector3) * m
		var a: Vector3 = wind["k"]
		var b: Vector3 = hp["k"]
		out["k"] = a * (1.0 - u) * (1.0 - u) + via * 2.0 * u * (1.0 - u) + b * u * u      # Bogen über den Stützpunkt
		return out
	var from := hp
	var t0 := th
	if not landed:
		var past := resolve(_at_depth(keys["past"], keys["hit"], depth), side)
		if t <= th + MISS_TIME:
			var u2 := (t - th) / MISS_TIME
			return mix(hp, past, u2 * (2.0 - u2))
		from = past
		t0 = th + MISS_TIME
	return mix(from, home, spring_back((t - t0) / maxf(length(kind, landed) - t0, 0.0001)))


## Den Schlüssel `p` in die Tiefe schieben, in der der Treffer `hit_key` bei `depth` liegt (Ellbogen geht zum Teil mit).
static func _at_depth(p: Dictionary, hit_key: Dictionary, depth: float) -> Dictionary:
	if depth <= 0.0:
		return p
	var dz := -clampf(depth, DEPTH_MIN, DEPTH_MAX) - (hit_key["k"] as Vector3).z
	var out := p.duplicate()
	out["k"] = (p["k"] as Vector3) + Vector3(0, 0, dz)
	out["e"] = (p["e"] as Vector3) + Vector3(0, 0, dz * 0.6)
	return out


## Wie weit der Körper in den Schlag geht: −1 ausgeholt, +1 beim Treffer, danach zurück auf 0 (für Kamera und Schulter).
static func body(kind: String, t: float, landed: bool) -> float:
	var d := data(kind)
	var tw := float(d["wind"])
	var th := float(d["hit"])
	if t <= tw:
		return -smoothstep(0.0, 1.0, t / maxf(tw, 0.0001))
	if t <= th:
		return lerpf(-1.0, 1.0, (t - tw) / maxf(th - tw, 0.0001))
	if not landed and t <= th + MISS_TIME:
		return 1.0 + 0.6 * (t - th) / MISS_TIME        # der Fehlschlag zieht den Körper weiter mit
	var t0 := th + (0.0 if landed else MISS_TIME)
	return (1.0 if landed else 1.6) * (1.0 - smoothstep(0.0, 1.0, (t - t0) / maxf(length(kind, landed) - t0, 0.0001)))


## Kameradrehung (Grad) zum Körper-Wert `b`: beim Ausholen die eine Seite, beim Treffer die andere. Für links gespiegelt.
static func cam_target(kind: String, side: int, b: float) -> Vector3:
	var cam: Dictionary = data(kind)["cam"]
	var v: Vector3 = (cam["wind"] as Vector3) * -b if b < 0.0 else (cam["hit"] as Vector3) * b
	return mirror_rot(v, side, kind)


static func cam_shock(kind: String, side: int) -> Vector3:
	return mirror_rot((data(kind)["cam"] as Dictionary)["shock"], side, kind)


static func mirror_rot(v: Vector3, side: int, _kind := "") -> Vector3:
	return Vector3(v.x, -v.y, -v.z) if side == 0 else v


## Feder mit Dämpfung, exakt gelöst (bei jeder Schrittweite stabil). `x`, `v`, Ziel; gibt [x, v] zurück. `freq` in 1/s (Kreisfrequenz),
## `zeta` unter 1 = schwingt nach.
static func spring(x: Vector3, v: Vector3, target: Vector3, freq: float, zeta: float, dt: float) -> Array:
	var d := x - target
	if zeta >= 0.999:
		var e := exp(-freq * dt)
		var tmp := (v + d * freq) * dt
		return [target + (d + tmp) * e, (v - tmp * freq) * e]
	var wd := freq * sqrt(1.0 - zeta * zeta)
	var decay := exp(-zeta * freq * dt)
	var c := cos(wd * dt)
	var s := sin(wd * dt)
	var a := (v + d * zeta * freq) / wd
	var nx := (d * c + a * s) * decay
	var nv := (-d * wd * s + a * wd * c) * decay - nx * zeta * freq
	return [target + nx, nv]
