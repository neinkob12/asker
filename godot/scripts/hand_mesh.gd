class_name HandMesh
extends RefCounted
## Geformte Teile der Ego-Hand (Auftrag 55): Fingerglieder mit runden Querschnitten und Nagel, Handfläche mit Wölbung des
## Handrückens, Daumenballen, Unterarm mit Muskelform, Ärmel mit Falten und Saum, Uhr, Armband, Ring. Alles sind `ArrayMesh`
## aus `ModelKit` (glatte Normalen), nach Maßen zwischengespeichert. Ursprung der Hand: Handgelenk, Finger zeigen nach −Z,
## der Unterarm liegt nach +Z, die Handfläche schaut nach −Y (Rücken +Y).

static var _cache := {}

## Gliedlängen der Finger (Zeige-, Mittel-, Ring-, kleiner Finger): [Grundglied, Mittelglied, Endglied] und Grundradius
const FINGER_LEN := [[0.040, 0.0235, 0.0195], [0.0445, 0.0265, 0.0205], [0.0415, 0.025, 0.0195], [0.033, 0.019, 0.0165]]
const FINGER_R := [0.0098, 0.0101, 0.0095, 0.0083]
const FINGER_X := [-0.0325, -0.0108, 0.0108, 0.0325]         # Lage der Fingerwurzeln quer (rechte Hand: Daumen bei −X)
const KNUCKLE_Z := -0.108                                    # Fingerwurzeln liegen auf dieser Höhe der Hand
const THUMB_LEN := [0.036, 0.0315, 0.0265]                    # Mittelhand, Grundglied, Endglied
const THUMB_R := [0.0125, 0.0108, 0.0098]
const THUMB_BASE := Vector3(0.037, -0.0095, -0.038)           # Wurzel des Daumens (X wird mit der Seite gespiegelt: Daumen innen)
const FOREARM_W := [[0.0, 0.0285], [0.06, 0.0305], [0.14, 0.0392], [0.24, 0.0405], [0.33, 0.0345], [0.375, 0.0285]]
const PALM_SECTIONS := [
	[0.012, 0.0265, 0.0145, -0.0155], [0.0, 0.0285, 0.0155, -0.0155], [-0.02, 0.0345, 0.0160, -0.0150], [-0.05, 0.041, 0.0170, -0.0125],
	[-0.08, 0.0445, 0.0155, -0.0112], [-0.104, 0.0452, 0.0135, -0.0112], [-0.114, 0.0425, 0.0108, -0.0102], [-0.12, 0.034, 0.0075, -0.0075],
	[-0.1235, 0.018, 0.004, -0.004],
]


static func _sec(z: float, w: float, top := 0.97, bottom := 0.9, n := 2.15) -> Dictionary:
	return {"z": z, "w": w, "yt": w * top, "yb": -w * bottom, "n": n}


static func _arm_w(z: float) -> float:
	for i in FOREARM_W.size() - 1:
		var a: Array = FOREARM_W[i]
		var b: Array = FOREARM_W[i + 1]
		if z >= float(a[0]) and z <= float(b[0]):
			var t := (z - float(a[0])) / (float(b[0]) - float(a[0]))
			return lerpf(float(a[1]), float(b[1]), smoothstep(0.0, 1.0, t))
	return float((FOREARM_W[FOREARM_W.size() - 1] as Array)[1])


## Ein Fingerglied von z = 0 nach −Länge, Radius `r0` am Gelenk zu `r1` an der Spitze, runde Kappen an beiden Enden.
## `nail`: Nagel auf dem Rücken (Endglied).
static func phalanx(r0: float, r1: float, length: float, nail := false) -> ArrayMesh:
	var key := "ph:%.4f:%.4f:%.4f:%s" % [r0, r1, length, nail]
	if _cache.has(key):
		return _cache[key]
	var secs: Array = []
	for th in [0.0, 38.0, 68.0]:
		var rad := deg_to_rad(th)
		secs.append(_sec(0.62 * r0 * cos(rad), r0 * sin(rad)))
	secs.append(_sec(0.0, r0))
	secs.append(_sec(-length * 0.5, lerpf(r0, r1, 0.5) * 0.97))
	secs.append(_sec(-length, r1))
	for ph in [32.0, 62.0, 82.0]:
		var rad := deg_to_rad(ph)
		secs.append(_sec(-length - 0.95 * r1 * sin(rad), r1 * cos(rad)))
	secs.append(_sec(-length - 0.95 * r1, 0.0))
	var kit := ModelKit.new()
	var fn := func(p: Vector3, n: Vector3) -> Color:
		var t := clampf(-p.z / length, -0.3, 1.4)
		var v := 1.0 - 0.07 * (1.0 - smoothstep(0.0, 0.16, t)) * (1.0 if n.y > 0.0 else 0.5)      # Falte am Gelenk
		var tint := Color(1.0, 1.0, 1.0)
		if n.y < -0.25:
			tint = Color(1.0, 0.94, 0.91)       # Beugeseite etwas rosiger und heller
		var a := 0.0
		if nail:
			a = smoothstep(0.55, 0.85, n.y) * smoothstep(0.34, 0.5, t) * (1.0 - smoothstep(0.95, 1.12, t))
		return Color(v * tint.r, v * tint.g, v * tint.b, a)
	kit.tube(secs, 12 if nail else 8, fn)
	var m := kit.to_mesh()
	_cache[key] = m
	return m


## Höhe der Handrücken-Oberfläche an der Stelle (x, z) – für aufgesetzte Tattoos.
static func palm_top(x: float, z: float) -> float:
	for i in PALM_SECTIONS.size() - 1:
		var a: Array = PALM_SECTIONS[i]
		var b: Array = PALM_SECTIONS[i + 1]
		if z <= float(a[0]) and z >= float(b[0]):
			var t := (z - float(a[0])) / (float(b[0]) - float(a[0]))
			var w := lerpf(float(a[1]), float(b[1]), t)
			var yt := lerpf(float(a[2]), float(b[2]), t)
			var u := clampf(absf(x) / maxf(w, 0.001), 0.0, 0.999)
			return yt * pow(1.0 - pow(u, 2.3), 1.0 / 2.3)
	return 0.012


## Handfläche und Handrücken (Handgelenk bis Fingerwurzeln); mit `tattoo` kleine Punkte und ein Strich auf dem Rücken.
static func palm(tattoo := false) -> ArrayMesh:
	var key := "palm:%s" % tattoo
	if _cache.has(key):
		return _cache[key]
	var secs: Array = []
	for s in PALM_SECTIONS:
		var a: Array = s
		secs.append({"z": a[0], "w": a[1], "yt": a[2], "yb": a[3], "n": 2.5})
	var kit := ModelKit.new()
	var fn := func(p: Vector3, n: Vector3) -> Color:
		var v := 1.0
		var tint := Color(1.0, 1.0, 1.0)
		if n.y < -0.3:
			tint = Color(1.0, 0.93, 0.9)                # Handfläche heller und rosiger
			v -= 0.05 * smoothstep(-0.075, -0.045, p.z) * (1.0 - smoothstep(-0.07, -0.03, p.z))   # Beugefalte
		else:
			v -= 0.06 * smoothstep(-0.095, -0.108, p.z)  # Knöchel dunkler
		return Color(v * tint.r, v * tint.g, v * tint.b, 0.0)
	kit.tube(secs, 16, fn)
	if tattoo:
		var ink := Color(0.3, 0.36, 0.5)
		for k in 3:
			var x := -0.014 + 0.014 * k
			var z := -0.078
			kit.cyl(Vector3(x, palm_top(x, z) - 0.0002, z), 1, 0.0045, 0.0012, ink, 8)
		kit.box(Vector3(0.0, palm_top(0.0, -0.05) - 0.0002, -0.05), Vector3(0.034, 0.0012, 0.0045), ink, 0.0)
		kit.box(Vector3(0.0, palm_top(0.0, -0.034) - 0.0002, -0.034), Vector3(0.026, 0.0012, 0.0035), ink, 0.0)
	var m := kit.to_mesh()
	_cache[key] = m
	return m


## Daumenballen: flacher Ellipsoid an der Daumenseite der Handfläche (Mitte im Ursprung, `rx` quer, `ry` Dicke, `rz` Länge).
static func thenar(rx := 0.0165, ry := 0.0125, rz := 0.032) -> ArrayMesh:
	var key := "thenar:%.4f" % rx
	if _cache.has(key):
		return _cache[key]
	var secs: Array = []
	for k in 9:
		var a := PI * float(k) / 8.0
		var s := sin(a)
		secs.append({"z": rz * cos(a), "w": maxf(rx * s, 0.0002), "yt": maxf(ry * s, 0.0002), "yb": -maxf(ry * s, 0.0002), "n": 2.0})
	var kit := ModelKit.new()
	kit.tube(secs, 10, func(_p: Vector3, n: Vector3) -> Color:
		return Color(1.0, 0.95, 0.92, 0.0) if n.y < 0.0 else Color.WHITE)
	var m := kit.to_mesh()
	_cache[key] = m
	return m


## Unterarm aus Haut vom Handgelenk (z = 0) bis zum Ellbogen (z ≈ 0.4) mit Muskelbauch; Tattoo-Bänder, wenn gewünscht.
static func forearm(tattoo := false) -> ArrayMesh:
	var key := "forearm:%s" % tattoo
	if _cache.has(key):
		return _cache[key]
	var secs: Array = []
	var zs := [0.012, 0.045, 0.07, 0.0895, 0.0905, 0.1075, 0.1085, 0.14, 0.19, 0.24, 0.29, 0.335, 0.37, 0.39, 0.4]
	for z in zs:
		var w := _arm_w(minf(float(z), 0.375))
		if float(z) > 0.375:
			w = lerpf(0.0285, 0.0003, smoothstep(0.375, 0.4, float(z)))
		secs.append(_sec(float(z), w, 0.6, 0.6, 2.3))
	var kit := ModelKit.new()
	kit.tube(secs, 14, func(p: Vector3, n: Vector3) -> Color:
		var v := 1.0
		if tattoo and n.y > -0.3:
			if (p.z > 0.0895 and p.z < 0.0905) or (p.z > 0.1075 and p.z < 0.1085) or (p.z > 0.0905 and p.z < 0.1075 and absi(int(floor(p.x * 700.0))) % 2 == 0):
				return Color(0.34, 0.4, 0.54, 0.0)
		# leichte Sehnenzeichnung am Handgelenk: zwei dunkle Linien auf dem Rücken
		if n.y > 0.5 and p.z < 0.05 and absf(absf(p.x) - 0.007) < 0.0035:
			v -= 0.035
		return Color(v, v, v, 0.0))
	var m := kit.to_mesh()
	_cache[key] = m
	return m


## Ärmel (ohne Cache: hängt von der Farbe ab). `kind` "jacket" oder "hoodie"; `z0` Beginn (Handgelenkseite, 0.04 = lang,
## größere Werte = hochgekrempelt). Enthält Saum, Falten und die Kuppe am Ellbogen.
static func sleeve(kind: String, sleeve_col: Color, cuff_col: Color, z0: float) -> ArrayMesh:
	var hoodie := kind == "hoodie"
	var clear := 0.0155 if hoodie else 0.0105
	var secs: Array = []
	var zs: Array = [z0 - 0.006, z0, z0 + 0.008, z0 + 0.02, z0 + 0.034]
	var z := z0 + 0.05
	while z < 0.36:
		zs.append(z)
		z += 0.032
	zs.append_array([0.36, 0.38])
	for zz in zs:
		var zf := float(zz)
		var w := _arm_w(minf(zf, 0.375)) + clear
		var amp := 0.0
		var frq := 3.0
		var near := clampf(1.0 - (zf - z0) / 0.2, 0.0, 1.0)           # Falten stauen sich am Handgelenk
		amp = (0.05 if hoodie else 0.036) * near + 0.012
		frq = 5.0 if hoodie else 4.0
		if zf <= z0 - 0.005:
			w = _arm_w(z0) + 0.0008                                     # innen am Handgelenk anliegend
			amp = 0.0
		elif zf <= z0 + 0.001:
			w = _arm_w(z0) + clear * 0.55                               # Saumkante
			amp = 0.0
		elif zf < z0 + 0.034:
			w = _arm_w(zf) + clear * (0.8 if hoodie else 0.65)           # Bündchen liegt enger
			amp = 0.0
		var sec := _sec(zf, w, 0.8, 0.8, 2.25)
		sec["amp"] = amp
		sec["freq"] = frq
		sec["ph"] = zf * 38.0
		secs.append(sec)
	# Ellbogenkuppe
	for k in 3:
		var ang := deg_to_rad(40.0 + 24.0 * k)
		secs.append(_sec(0.38 + 0.045 * sin(ang), (_arm_w(0.36) + clear) * cos(ang) + 0.001, 0.8, 0.8, 2.2))
	var kit := ModelKit.new()
	var sleeve_c := sleeve_col
	var cuff_c := cuff_col
	kit.tube(secs, 16, func(p: Vector3, _n: Vector3) -> Color:
		var fold := 0.5 + 0.5 * sin(atan2(p.y, p.x) * (5.0 if hoodie else 4.0) + p.z * 38.0)
		var near := clampf(1.0 - (p.z - z0) / 0.2, 0.0, 1.0)
		var shade := 1.0 - 0.12 * fold * (0.35 + near * 0.65)
		var c := sleeve_c
		if p.z < z0 + 0.036:
			var rib := 0.5 + 0.5 * sin(p.z * 520.0 + atan2(p.y, p.x) * 0.0)
			c = cuff_c.lerp(cuff_c * 0.82, rib * (0.6 if hoodie else 0.35))
			c.a = 1.0
			shade = 1.0 - 0.05 * rib
		# Naht am Unterarm unten
		if absf(atan2(p.y, p.x) + PI * 0.5) < 0.12 and p.z > z0 + 0.04:
			shade -= 0.08
		return Color(c.r * shade, c.g * shade, c.b * shade, 0.0))
	return kit.to_mesh()


## Uhr am Handgelenk (Band, Gehäuse, Zifferblatt mit Leuchtzeichen); Ursprung wie die Hand, Band bei z = 0.03.
static func watch(strap: Color, case_col: Color) -> ArrayMesh:
	var kit := ModelKit.new()
	var secs: Array = []
	for z in [0.0175, 0.019, 0.046, 0.0475]:
		var w := _arm_w(float(z)) + (0.0008 if (float(z) < 0.018 or float(z) > 0.047) else 0.0022)
		secs.append(_sec(float(z), w, 0.6, 0.6, 2.3))
	kit.tube(secs, 14, func(_p: Vector3, _n: Vector3) -> Color: return strap)
	var top := _arm_w(0.03) * 0.6 + 0.0022
	kit.box(Vector3(0, top + 0.0032, 0.0325), Vector3(0.034, 0.0075, 0.036), case_col, 0.0022)
	kit.cyl(Vector3(0, top + 0.0073, 0.0325), 1, 0.0138, 0.0016, Color(0.05, 0.06, 0.08, ModelKit.POLY), 14)
	kit.box(Vector3(0.0, top + 0.0083, 0.0325), Vector3(0.0016, 0.0008, 0.011), Color(0.8, 0.85, 0.8, ModelKit.POLY), 0.0)     # Zeiger
	kit.box(Vector3(0.0035, top + 0.0083, 0.0325), Vector3(0.007, 0.0008, 0.0016), Color(0.8, 0.85, 0.8, ModelKit.POLY), 0.0)
	kit.box(Vector3(0.0188, top + 0.0032, 0.0325), Vector3(0.004, 0.003, 0.004), case_col, 0.0008)                               # Krone
	return kit.to_mesh()


## Armband (Schnur mit zwei Perlen) am Handgelenk.
static func bracelet(col: Color, bead: Color) -> ArrayMesh:
	var kit := ModelKit.new()
	var secs: Array = []
	for z in [0.0165, 0.0175, 0.0285, 0.0295]:
		secs.append(_sec(float(z), _arm_w(float(z)) + (0.0004 if (float(z) < 0.017 or float(z) > 0.029) else 0.0016), 0.6, 0.6, 2.3))
	kit.tube(secs, 12, func(_p: Vector3, _n: Vector3) -> Color: return col)
	var top := _arm_w(0.023) * 0.6 + 0.0016
	for k in 2:
		kit.cyl(Vector3(-0.004 + 0.008 * k, top + 0.002, 0.023), 1, 0.0036, 0.0045, bead, 8)
	return kit.to_mesh()


## Ring um ein Fingerglied (Radius `r`), mit flachem Siegel oben.
static func ring(r: float, col: Color) -> ArrayMesh:
	var kit := ModelKit.new()
	var secs: Array = []
	for z in [-0.004, -0.0035, 0.0035, 0.004]:
		secs.append(_sec(float(z), r + (0.0004 if absf(float(z)) > 0.0037 else 0.0014), 0.97, 0.9, 2.15))
	kit.tube(secs, 12, func(_p: Vector3, _n: Vector3) -> Color: return col)
	kit.box(Vector3(0, r * 0.97 + 0.0022, 0.0), Vector3(0.0105, 0.0035, 0.0095), col, 0.0012)
	return kit.to_mesh()
