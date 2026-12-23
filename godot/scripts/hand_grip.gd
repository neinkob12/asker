class_name HandGrip
extends RefCounted
## Griff-Rechner der Ego-Hände (20.12.2026): legt die Finger einer Hand um einen Gegenstand, so wie eine echte Hand zugreift.
## Der Gegenstand ist eine Liste grober Formen im Raum der Hand (Quader und Stäbe, siehe `ModelKit.shapes`); jeder Finger
## schließt alle drei Gelenke gleichzeitig, und ein Gelenk bleibt stehen, sobald sein Glied oder eines davor anliegt. So
## umschließen die Finger einen Griff, liegen flach hinter einem Handy und knicken erst an dessen Kante um. Der Daumen kommt
## zuletzt und legt sich auf den Gegenstand oder auf die Finger. Ergebnis ist eine Haltung aus 23 Gelenkwinkeln (Grad).
## Dazu Messungen für die Prüfung (`deepest`: steckt Haut im Gegenstand, `touching`: wie viele Finger liegen an).
## Beschreibung: `godot/docs/haende.md`, Abschnitt „Griffe“.

## Aufbau einer Haltung (`PackedFloat32Array`, Grad): 0–11 Beugung (Finger · 3 + Glied), 12–15 Spreizung je Finger,
## 16–18 Daumen Beugung je Glied, 19–21 Daumen Gieren je Glied, 22 Daumen Rollen um die eigene Achse (Gegenüberstellung).
const SIZE := 23
## Nach `solve`: Rest-Abstand der Kuppen mit Zielpunkt (m; vier Finger, Daumen; −1 = ohne Zielpunkt) – für Prüfung und Abstimmung
static var last_miss := PackedFloat32Array([-1.0, -1.0, -1.0, -1.0, -1.0])
const THUMB_FLEX := 16
const THUMB_YAW := 19
const THUMB_ROLL := 22

const STEP := 2.0                 # Grad je Schritt beim Schließen
const PRESS := 0.0025             # so tief (m) darf ein Finger in den Gegenstand drücken: Haut gibt nach, Luft sähe falsch aus
const FINGER_TO := Vector3(88.0, 104.0, 72.0)     # weiteste Beugung je Glied
const FINGER_RATE := Vector3(1.0, 1.15, 0.8)      # Tempo der Glieder beim Schließen (das Mittelglied führt)
## Dicke der Glieder zur Handfläche hin (m), gemessen am Modell (`data/hand_arm.json`): Zeige-, Mittel-, Ring-, kleiner Finger
const FINGER_R := [[0.0146, 0.0142, 0.012], [0.0158, 0.0152, 0.0132], [0.0156, 0.0154, 0.013], [0.013, 0.0126, 0.0106]]
const THUMB_R := [0.019, 0.016, 0.0135]
## Die Handfläche als Quader (Mitte, halbe Maße): Fingerspitzen bleiben davor stehen
const PALM_BOX := [Vector3(0.0, 0.002, -0.044), Vector3(0.052, 0.026, 0.044)]


## Lage eines Knochens setzen. Die Modell-Hand hat je Knochen eine Ruhedrehung (`fix`, siehe `HandMesh._asset_skeleton`), die
## Beugung kommt dahinter; bei der errechneten Hand ist die Ruhedrehung null.
static func set_bone(sk: Skeleton3D, bone: int, q: Quaternion) -> void:
	if sk.has_meta("fix"):
		q = ((sk.get_meta("fix") as Array)[bone] as Quaternion) * q
	sk.set_bone_pose_rotation(bone, q)


## Haltung auf das Skelett legen (`side` 0 links, 1 rechts).
static func pose(sk: Skeleton3D, side: int, a: PackedFloat32Array) -> void:
	var sx := -1.0 if side == 0 else 1.0
	for f in 4:
		for j in 3:
			var yaw := sx * deg_to_rad(a[12 + f]) if j == 0 else 0.0
			set_bone(sk, HandMesh.bone_of_finger(f, j), Quaternion(Basis.from_euler(Vector3(deg_to_rad(-a[f * 3 + j]), yaw, 0.0))))
	for j in 3:
		var roll := sx * deg_to_rad(a[THUMB_ROLL]) if j == 0 else 0.0
		set_bone(sk, HandMesh.bone_of_thumb(j), Quaternion(Basis.from_euler(Vector3(deg_to_rad(-a[THUMB_FLEX + j]), sx * deg_to_rad(a[THUMB_YAW + j]), roll))))


## Haltung aus der alten Krümmung je Finger (0 offen, 1 Faust; vier Finger, dann der Daumen) und der Spreizung.
static func from_curl(f: PackedFloat32Array, spread := 0.0) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(SIZE)
	var maxes := [HandsBalance.PROX_MAX, HandsBalance.MID_MAX, HandStyle.num("dist_max", HandsBalance.DIST_MAX)]
	var cas_k := [1.0, 1.2, 0.6]
	for fi in 4:
		var c := f[fi]
		var jm: Array = HandsBalance.JOINT_SCALE[fi]
		var cas := float(HandsBalance.REST_CASCADE[fi]) * (1.0 - c)        # offene Finger hängen leicht gekrümmt, der kleine am meisten
		for j in 3:
			a[fi * 3 + j] = c * float(maxes[j]) * float(jm[j]) + cas * float(cas_k[j])
		a[12 + fi] = -float(HandsBalance.FINGER_BASE_YAW[fi]) + float(Hands.SPREAD_DIR[fi]) * HandsBalance.FINGER_SPREAD_MAX * spread
	var tc := f[4]
	var tf: Array = (HandStyle.STYLES[HandStyle.id] as Dictionary).get("thumb_fist", HandsBalance.THUMB_FIST)       # die Modell-Hand hat einen anders sitzenden Daumen
	for j in 3:
		a[THUMB_FLEX + j] = tc * float(tf[j])
	a[THUMB_YAW] = lerpf(HandsBalance.THUMB_OPEN_YAW, float(tf[3]), tc)
	a[THUMB_YAW + 1] = tc * float(tf[4])
	a[THUMB_YAW + 2] = tc * float(tf[5])
	a[THUMB_ROLL] = tc * float(tf[6]) if tf.size() > 6 else 0.0
	return a


# --- Formen ---

## Formen eines Modells (Knoten mit Meta `shapes`, auch in Kindern) in den Raum von `root`, dann mit `xf` weiter (z. B. in den
## Raum der Hand). `xf` darf gleichmäßig vergrößern. `skip` sind Namen von Teilen, die nicht zählen.
static func shapes_of(root: Node3D, xf: Transform3D, skip: Array = []) -> Array:
	var out: Array = []
	var nodes: Array = [root]
	nodes.append_array(root.find_children("*", "Node3D", true, false))
	for n in nodes:
		var node := n as Node3D
		if not node.has_meta("shapes") or skip.has(String(node.name)):
			continue
		var local := Transform3D.IDENTITY
		var cur := node
		while cur != null and cur != root:
			local = cur.transform * local
			cur = cur.get_parent() as Node3D
		out.append_array(place(node.get_meta("shapes") as Array, xf * local))
	return out


## Rohformen (`ModelKit.shapes`) mit `xf` verschieben; das Ergebnis ist fertig für `sdf`.
static func place(raw: Array, xf: Transform3D) -> Array:
	var out: Array = []
	var s := xf.basis.x.length()
	for r in raw:
		var d: Dictionary = r
		if String(d["k"]) == "box":
			var full := xf * (d["xf"] as Transform3D)
			out.append({"k": "box", "inv": full.affine_inverse(), "h": d["h"], "s": s, "c": full.origin, "rad": (d["h"] as Vector3).length() * s})
		else:
			var a: Vector3 = xf * (d["a"] as Vector3)
			var b: Vector3 = xf * (d["b"] as Vector3)
			var ra := float(d["ra"]) * s
			var rb := float(d["rb"]) * s
			out.append({"k": "rod", "a": a, "b": b, "ra": ra, "rb": rb, "c": (a + b) * 0.5, "rad": a.distance_to(b) * 0.5 + maxf(ra, rb)})
	return out


## Ein Quader als fertige Form (Mitte, halbe Maße, Drehung) – für Requisiten ohne `ModelKit`.
static func box(center: Vector3, half: Vector3, basis := Basis.IDENTITY) -> Dictionary:
	var xf := Transform3D(basis, center)
	return {"k": "box", "inv": xf.affine_inverse(), "h": half, "s": 1.0, "c": center, "rad": half.length()}


static func rod(a: Vector3, b: Vector3, ra: float, rb := -1.0) -> Dictionary:
	var r2 := ra if rb < 0.0 else rb
	return {"k": "rod", "a": a, "b": b, "ra": ra, "rb": r2, "c": (a + b) * 0.5, "rad": a.distance_to(b) * 0.5 + maxf(ra, r2)}


## Abstand eines Punktes zur Oberfläche der Form (m, innen negativ).
static func sdf(shape: Dictionary, p: Vector3) -> float:
	if String(shape["k"]) == "box":
		var q: Vector3 = (shape["inv"] as Transform3D) * p
		var h: Vector3 = shape["h"]
		var d := q.abs() - h
		var outside := Vector3(maxf(d.x, 0.0), maxf(d.y, 0.0), maxf(d.z, 0.0)).length()
		return (outside + minf(maxf(d.x, maxf(d.y, d.z)), 0.0)) * float(shape["s"])
	var a: Vector3 = shape["a"]
	var ab: Vector3 = (shape["b"] as Vector3) - a
	var l := ab.length()
	if l < 0.00001:
		return p.distance_to(a) - float(shape["ra"])
	var dir := ab / l
	var t := (p - a).dot(dir)
	var tc := clampf(t, 0.0, l)
	var radial := ((p - a) - dir * t).length() - lerpf(float(shape["ra"]), float(shape["rb"]), tc / l)
	var over := absf(t - tc)
	if over <= 0.0:
		return maxf(radial, -minf(t, l - t))
	return Vector2(maxf(radial, 0.0), over).length()


static func nearest(shapes: Array, p: Vector3) -> float:
	var best := 9.0
	for s in shapes:
		var sh: Dictionary = s
		if p.distance_to(sh["c"] as Vector3) - float(sh["rad"]) > best:
			continue
		best = minf(best, sdf(sh, p))
	return best


# --- Schließen ---

static func _radii(c: int) -> Array:
	if c == 4:
		return THUMB_R
	if HandStyle.flag("asset"):
		return FINGER_R[c] if HandMesh.asset_radii(c).is_empty() else HandMesh.asset_radii(c)
	var r := HandMesh.finger_r(c)
	return [r, r * 0.95, r * 0.85]


static func _bones(c: int) -> Array:
	if c == 4:
		return [HandMesh.bone_of_thumb(0), HandMesh.bone_of_thumb(1), HandMesh.bone_of_thumb(2)]
	return [HandMesh.bone_of_finger(c, 0), HandMesh.bone_of_finger(c, 1), HandMesh.bone_of_finger(c, 2)]


static func _lens(c: int) -> Array:
	return HandMesh.thumb_len() if c == 4 else HandMesh.finger_len(c)


## Lage eines Knochens im Raum der Hand, selbst gerechnet aus den gesetzten Drehungen. Die Abfrage des Skeletts
## (`get_bone_global_pose`) liefert veraltete Werte, solange das Skelett frisch im Baum hängt: Der Rechner schloss die Finger
## dann um nichts (gefunden am 20.12.2026).
static func bone_xf(sk: Skeleton3D, bone: int) -> Transform3D:
	var xf := Transform3D(Basis(sk.get_bone_pose_rotation(bone)), sk.get_bone_pose_position(bone))
	var parent := sk.get_bone_parent(bone)
	while parent >= 0:
		xf = Transform3D(Basis(sk.get_bone_pose_rotation(parent)), sk.get_bone_pose_position(parent)) * xf
		parent = sk.get_bone_parent(parent)
	return xf


## Gelenkpunkte einer Kette (3 Gelenke und die Spitze) im Raum der Hand, aus der Lage, die gerade auf dem Skelett liegt.
static func chain_points(sk: Skeleton3D, c: int) -> PackedVector3Array:
	var bones := _bones(c)
	var out := PackedVector3Array()
	var xf := bone_xf(sk, int(bones[0]))
	out.append(xf.origin)
	for j in [1, 2]:
		xf = xf * Transform3D(Basis(sk.get_bone_pose_rotation(int(bones[j]))), sk.get_bone_pose_position(int(bones[j])))
		out.append(xf.origin)
	out.append(xf * Vector3(0, 0, -float(_lens(c)[2])))
	return out


## Gelenkpunkte einer Kette (3 Gelenke und die Spitze) im Raum der Hand für die Haltung `a`, gerechnet ohne das Skelett zu
## verstellen (schnell: der Rechner probiert viele Haltungen durch).
static func chain_at(sk: Skeleton3D, side: int, c: int, a: PackedFloat32Array) -> PackedVector3Array:
	var sx := -1.0 if side == 0 else 1.0
	var bones := _bones(c)
	var fix: Array = sk.get_meta("fix") if sk.has_meta("fix") else []
	var xf := Transform3D.IDENTITY
	var out := PackedVector3Array()
	for j in 3:
		var b := int(bones[j])
		var q: Quaternion
		if c == 4:
			var roll := sx * deg_to_rad(a[THUMB_ROLL]) if j == 0 else 0.0
			q = Quaternion(Basis.from_euler(Vector3(deg_to_rad(-a[THUMB_FLEX + j]), sx * deg_to_rad(a[THUMB_YAW + j]), roll)))
		else:
			var yaw := sx * deg_to_rad(a[12 + c]) if j == 0 else 0.0
			q = Quaternion(Basis.from_euler(Vector3(deg_to_rad(-a[c * 3 + j]), yaw, 0.0)))
		if not fix.is_empty():
			q = (fix[b] as Quaternion) * q
		xf = xf * Transform3D(Basis(q), sk.get_bone_rest(b).origin)
		out.append(xf.origin)
	out.append(xf * Vector3(0, 0, -float(_lens(c)[2])))
	return out


## Wie tief (m, Summe über die Messpunkte) stecken die Glieder der Kette in den Formen, über das erlaubte Maß `press` hinaus?
static func _sink(pts: PackedVector3Array, c: int, shapes: Array, press: float, from_link := 0) -> float:
	var radii := _radii(c)
	var sum := 0.0
	for l in range(from_link, 3):
		var r := float(radii[l])
		for t in ([0.55, 1.0] if l == 0 else [0.33, 0.66, 1.0]):
			var rr := r * (1.0 - 0.22 * float(t)) if l == 2 else r
			sum += maxf((rr - press) - nearest(shapes, pts[l].lerp(pts[l + 1], float(t))), 0.0)
	return sum


## Eine Fingerkuppe an einen Punkt des Gegenstands legen (`target` im Raum der Hand): Grund- und Mittelgelenk werden gesucht,
## das Endgelenk beugt anteilig mit (`dip`), der Finger bildet so einen Bogen und sticht nicht durch den Gegenstand. Für den
## Daumen (`c` 4) werden Beugung und Gieren des Grundgelenks gesucht, die beiden Glieder davor behalten ihre Vorgabe.
## Gibt den Rest-Abstand der Kuppe zum Punkt zurück (m).
static func reach(sk: Skeleton3D, side: int, a: PackedFloat32Array, c: int, target: Vector3, shapes: Array, press: float, opts: Dictionary) -> float:
	var i0 := THUMB_FLEX if c == 4 else c * 3            # erster gesuchter Winkel
	var i1 := THUMB_YAW if c == 4 else c * 3 + 1         # zweiter gesuchter Winkel
	var lo: Vector2 = opts.get("lo", Vector2(-10.0, -55.0) if c == 4 else Vector2(-25.0, 0.0))
	var hi: Vector2 = opts.get("hi", Vector2(85.0, 45.0) if c == 4 else Vector2(92.0, 112.0))
	var dip := float(opts.get("dip", 0.65))
	var r_tip := float(_radii(c)[2]) * 0.84
	var at := float(opts.get("pad", 0.72))               # Stelle der Kuppe auf dem Endglied (0 Gelenk, 1 Spitze)
	# ab welchem Glied Eindringen zählt: Das Grundglied des Daumens steckt im Ballen; mit `deep` (fester Griff, der Ballen
	# liegt hinter dem Gegenstand) zählt nur das Endglied
	var first := int(opts.get("sink_from", (2 if bool(opts.get("deep", false)) else 1) if c == 4 else 0))
	var best := 9.0
	var bu := a[i0]
	var bv := a[i1]
	var span := Vector2(hi.x - lo.x, hi.y - lo.y)
	var mid := Vector2(lo.x + span.x * 0.5, lo.y + span.y * 0.5)
	for step in [9.0, 3.0, 1.0]:
		var nu := int(ceil(span.x * 0.5 / step))
		var nv := int(ceil(span.y * 0.5 / step))
		var cu := mid.x
		var cv := mid.y
		for iu in range(-nu, nu + 1):
			var u := clampf(cu + float(iu) * step, lo.x, hi.x)
			for iv in range(-nv, nv + 1):
				var v := clampf(cv + float(iv) * step, lo.y, hi.y)
				a[i0] = u
				a[i1] = v
				if c != 4:
					a[i0 + 2] = v * dip
				var pts := chain_at(sk, side, c, a)
				var cost := absf(pts[2].lerp(pts[3], at).distance_to(target) - (r_tip - press))
				if cost >= best:
					continue
				cost += _sink(pts, c, shapes, press, first) * 4.0
				if cost < best:
					best = cost
					bu = u
					bv = v
		mid = Vector2(bu, bv)
		span = Vector2(step * 4.0, step * 4.0)
	a[i0] = bu
	a[i1] = bv
	if c != 4:
		a[i0 + 2] = bv * dip
	return best


## Stößt die Kette `c` ab dem Glied `from_link` an eine der Formen? `press` ist die erlaubte Eindringtiefe.
static func _hits(sk: Skeleton3D, c: int, shapes: Array, from_link: int, press: float, palm: bool) -> bool:
	var pts := chain_points(sk, c)
	var radii := _radii(c)
	for l in range(from_link, 3):
		var a := pts[l]
		var b := pts[l + 1]
		var r := float(radii[l])
		for t in ([0.55, 0.78, 1.0] if l == 0 else [0.25, 0.5, 0.75, 1.0]):
			var p := a.lerp(b, float(t))
			var rr := r * (1.0 - 0.22 * float(t)) if l == 2 else r           # die Kuppe ist schmaler
			if nearest(shapes, p) < rr - press:
				return true
			if palm and l > 0:
				var q := (p - (PALM_BOX[0] as Vector3)).abs() - (PALM_BOX[1] as Vector3)
				if maxf(q.x, maxf(q.y, q.z)) < rr * 0.55:           # in der Faust drücken die Kuppen ins Fleisch der Handfläche
					return true
	return false


static func _v3(d: Dictionary, key: String, fallback: Vector3) -> Vector3:
	return d.get(key, fallback)


## Die Finger um die Formen schließen. `spec`: `fingers` (Liste aus vier Einträgen, jeder darf fehlen oder leer sein) mit
## `from` (Start der Beugung je Glied), `to` (Ende), `rate` (Tempo), `yaw` (Spreizung in Grad), `fixed` (Start gilt, kein
## Schließen), `add` (Zugabe nach dem Schließen); `thumb` mit `base` (Beugen, Gieren, Rollen des Grundgelenks am Start),
## `base_to` (wohin das Grundgelenk beim Schließen wandert, fehlt = bleibt), `from`/`to`/`rate` (Beugung der drei Glieder),
## `yaw` (Gieren von Mittel- und Endglied), `fixed`, `add`; `on_fingers` (der Daumen stößt auch an die Finger, Standard an).
## Mit `tip` (Punkt im Raum der Hand) legt sich die Kuppe des Fingers bzw. Daumens genau dorthin (`reach`), statt zu schließen;
## beim Daumen geben `bend` (Beugung von Mittel- und Endglied) und `yaw` die Form vor, `roll` in `base` bleibt.
## `start` ist die Haltung, von der es losgeht (fehlende Angaben kommen daher). Gibt die Haltung zurück.
static func solve(sk: Skeleton3D, side: int, shapes: Array, spec: Dictionary, start: PackedFloat32Array) -> PackedFloat32Array:
	var a := start.duplicate()
	last_miss = PackedFloat32Array([-1.0, -1.0, -1.0, -1.0, -1.0])
	var near: Array = []
	for s in shapes:
		if ((s as Dictionary)["c"] as Vector3).distance_to(Vector3(0, -0.02, -0.09)) - float((s as Dictionary)["rad"]) < 0.2:
			near.append(s)
	var fingers: Array = spec.get("fingers", [])
	for f in 4:
		var fs: Dictionary = fingers[f] if f < fingers.size() and fingers[f] != null else {}
		var from: Vector3 = _v3(fs, "from", Vector3(0.0, 4.0, 2.0))
		var to: Vector3 = _v3(fs, "to", FINGER_TO)
		var rate: Vector3 = _v3(fs, "rate", FINGER_RATE)
		if fs.has("yaw"):
			a[12 + f] = float(fs["yaw"])
		for j in 3:
			a[f * 3 + j] = from[j]
		if fs.has("tip"):
			last_miss[f] = reach(sk, side, a, f, fs["tip"], near, float(fs.get("press", PRESS)), fs)
		elif not bool(fs.get("fixed", false)):
			_close(sk, side, a, f, f * 3, to, rate, near, float(fs.get("press", PRESS)), true)
		var add: Vector3 = _v3(fs, "add", Vector3.ZERO)
		for j in 3:
			a[f * 3 + j] += add[j]
	# Daumen: zuletzt, er darf sich auf die Finger legen
	var ts: Dictionary = spec.get("thumb", {})
	var base: Vector3 = _v3(ts, "base", Vector3(a[THUMB_FLEX], a[THUMB_YAW], a[THUMB_ROLL]))
	var tfrom: Vector3 = _v3(ts, "from", Vector3(base.x, 0.0, 0.0))
	var tto: Vector3 = _v3(ts, "to", Vector3(base.x, 60.0, 70.0))
	var tyaw: Vector2 = ts.get("yaw", Vector2.ZERO)
	a[THUMB_FLEX] = base.x
	a[THUMB_YAW] = base.y
	a[THUMB_ROLL] = base.z
	a[THUMB_FLEX + 1] = tfrom.y
	a[THUMB_FLEX + 2] = tfrom.z
	a[THUMB_YAW + 1] = tyaw.x
	a[THUMB_YAW + 2] = tyaw.y
	if ts.has("bend"):
		var tb: Vector2 = ts["bend"]
		a[THUMB_FLEX + 1] = tb.x
		a[THUMB_FLEX + 2] = tb.y
	if ts.has("tip"):
		var with_fingers: Array = near.duplicate()
		if bool(ts.get("on_fingers", true)):
			for f in 4:
				var fp := chain_at(sk, side, f, a)
				var fr := _radii(f)
				for l in 3:
					with_fingers.append(rod(fp[l], fp[l + 1], float(fr[l]) * 0.92))
		last_miss[4] = reach(sk, side, a, 4, ts["tip"], with_fingers, float(ts.get("press", PRESS)), ts)
	elif not bool(ts.get("fixed", false)):
		var all: Array = near.duplicate()
		if bool(ts.get("on_fingers", true)):
			pose(sk, side, a)
			for f in 4:
				var pts := chain_points(sk, f)
				var radii := _radii(f)
				for l in 3:
					all.append(rod(pts[l], pts[l + 1], float(radii[l]) * 0.92))
		var tpress := float(ts.get("press", PRESS))
		if ts.has("base_to"):
			# das Grundgelenk wandert zuerst (der ganze Daumen schwenkt), bis er anliegt
			var bt: Vector3 = ts["base_to"]
			var steps := int(ceil(maxf(absf(bt.x - base.x), maxf(absf(bt.y - base.y), absf(bt.z - base.z))) / STEP))
			for k in range(1, steps + 1):
				var u := float(k) / float(steps)
				var trial := base.lerp(bt, u)
				var keep := Vector3(a[THUMB_FLEX], a[THUMB_YAW], a[THUMB_ROLL])
				a[THUMB_FLEX] = trial.x
				a[THUMB_YAW] = trial.y
				a[THUMB_ROLL] = trial.z
				pose(sk, side, a)
				if _hits(sk, 4, all, 0, tpress, false):
					a[THUMB_FLEX] = keep.x
					a[THUMB_YAW] = keep.y
					a[THUMB_ROLL] = keep.z
					break
		tfrom.x = a[THUMB_FLEX]
		tto.x = a[THUMB_FLEX]
		_close(sk, side, a, 4, THUMB_FLEX, tto, _v3(ts, "rate", Vector3(0.0, 1.0, 1.0)), all, tpress, false)
	var tadd: Vector3 = _v3(ts, "add", Vector3.ZERO)
	for j in 3:
		a[THUMB_FLEX + j] += tadd[j]
	pose(sk, side, a)
	return a


## Eine Kette schließen: alle Gelenke gleichzeitig, jedes bleibt stehen, sobald sein Glied oder eines weiter vorn anstößt.
static func _close(sk: Skeleton3D, side: int, a: PackedFloat32Array, c: int, at: int, to: Vector3, rate: Vector3, shapes: Array, press: float, palm: bool) -> void:
	var locked := [false, false, false]
	for j in 3:
		if rate[j] <= 0.0 or a[at + j] >= to[j]:
			locked[j] = true
	pose(sk, side, a)
	for step in 90:
		var moved := false
		for j in 3:
			if locked[j]:
				continue
			var keep := a[at + j]
			var before := _sink(chain_points(sk, c), c, shapes, press, j)
			a[at + j] = minf(keep + STEP * rate[j], to[j])
			pose(sk, side, a)
			# anstoßen heißt: tiefer hinein als vorher. Ein Finger, der schon am Start etwas streift (der Mittelfinger unter dem
			# Abzugsbügel), darf weiter schließen, solange er dabei nicht tiefer eindringt.
			if _hits(sk, c, shapes, j, press, palm) and (before <= 0.0 or _sink(chain_points(sk, c), c, shapes, press, j) > before + 0.0002):
				a[at + j] = keep
				locked[j] = true
			else:
				moved = true
				if a[at + j] >= to[j]:
					locked[j] = true
		if not moved:
			break
	pose(sk, side, a)


# --- Messen (für Prüfung und Abstimmung) ---

## Wie tief steckt die Haut der Hand in den Formen (m, 0 = gar nicht)? Rechnet die Haut auf der CPU aus der Lage des
## Skeletts. Nur Hand und Finger (der Unterarm zählt nicht). Gibt `{depth, bone}` zurück.
static func deepest(sk: Skeleton3D, mesh: ArrayMesh, shapes: Array) -> Dictionary:
	var arr := mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := floori(float(bs.size()) / float(vs.size()))
	var mats: Array = []
	for b in sk.get_bone_count():
		mats.append(bone_xf(sk, b) * sk.get_bone_global_rest(b).affine_inverse())
	var worst := 0.0
	var where := -1
	for k in vs.size():
		if vs[k].z > 0.02:
			continue
		var p := Vector3.ZERO
		var top := 0
		var top_w := 0.0
		for q in per:
			var w := ws[k * per + q]
			if w <= 0.0:
				continue
			p += ((mats[bs[k * per + q]] as Transform3D) * vs[k]) * w
			if w > top_w:
				top_w = w
				top = bs[k * per + q]
		var d := -nearest(shapes, p)
		if d > worst:
			worst = d
			where = top
	return {"depth": worst, "bone": where}


## Wie viele der fünf Fingerkuppen (vier Finger, Daumen) liegen höchstens `gap` m von den Formen entfernt?
static func touching(sk: Skeleton3D, shapes: Array, gap := 0.008) -> int:
	var n := 0
	for c in 5:
		var pts := chain_points(sk, c)
		var r := float(_radii(c)[2])
		var best := 9.0
		for t in [0.4, 0.7, 1.0]:
			best = minf(best, nearest(shapes, pts[2].lerp(pts[3], float(t))) - r * (1.0 - 0.22 * float(t)))
		if best < gap:
			n += 1
	return n
