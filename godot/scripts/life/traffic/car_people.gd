class_name CarPeople
extends RefCounted
## Wer in einem Auto des Verkehrs sitzt (Auftrag 67). In den Wagen stehen keine Figuren: Ein Mensch ist hier eine Handvoll Kapseln (Kopf, Hals,
## Schultern, Rumpf, Arme, Beine) im Raum des Wagens. Dieselben Kapseln trifft der Schuss (`CarOccupant.body_ray`) und zeichnet die Scheibe
## (`autoglas.gdshader`), also trifft man genau das, was man sieht. Wer stirbt, sackt in einer guten halben Sekunde zusammen: nach vorn aufs
## Lenkrad, zur Mitte oder gegen die Seitenscheibe, je nachdem, woher der Schuss kam.
## Die Daten gehören dem Fahrzeug (`TrafficVeh.people`) und überleben es, wenn sein Körper in der Ferne verschwindet.
## Ohne `Player` und `Pedestrian` im Text (Prüfskripte laden den Verkehr ohne Autoloads).

const CAPS := 15                           # Kapseln je Person
const MAX := 4                             # so viele Leute zeichnet der Shader
const MAX_WOUNDS := 8
const HEALTH := 55.0                       # wie `Balance.PED_HEALTH`
const FRONT_SHARE := 25                    # Prozent der Autos mit Beifahrer
const TAXI_SHARE := 50                     # Prozent der Taxis mit Fahrgast
const SINK_TIME := 1.6                     # danach liegt er still
## Sorte für den Shader: 0 Haut, 1 Oberteil, 2 Hose, 3 Kopf. Dazu Knochen, Körperteil, Seite und Zone wie in `BodyHit.GROUPS`.
const PARTS := [
	[3, "DEF-head", "head", "", "head"], [0, "DEF-neck", "head", "", "head"],
	[1, "DEF-spine.002", "chest", "", "torso"], [1, "DEF-spine.001", "belly", "", "torso"],
	[1, "DEF-upper_arm.L", "arm", "L", "torso"], [1, "DEF-forearm.L", "arm", "L", "torso"], [0, "DEF-hand.L", "arm", "L", "torso"],
	[1, "DEF-upper_arm.R", "arm", "R", "torso"], [1, "DEF-forearm.R", "arm", "R", "torso"], [0, "DEF-hand.R", "arm", "R", "torso"],
	[2, "DEF-thigh.L", "leg", "L", "legs"], [2, "DEF-shin.L", "leg", "L", "legs"],
	[2, "DEF-thigh.R", "leg", "R", "legs"], [2, "DEF-shin.R", "leg", "R", "legs"],
	[0, "DEF-head", "head", "", "head"],            # Nase
]
const RADII := [0.096, 0.052, 0.082, 0.138, 0.050, 0.040, 0.036, 0.050, 0.040, 0.036, 0.078, 0.055, 0.078, 0.055, 0.014]


class Person extends RefCounted:
	var seat := 0                          # 0 Fahrer, 1 Beifahrer, 2 hinten links, 3 hinten rechts
	var seed_value := 0
	var role := "civil"
	var guest := false                     # Fahrgast eines Fahrdienstes (`RideHail`)
	var health := HEALTH
	var dead := false
	var sink := -1.0                       # Sekunden seit dem Tod
	var lean := 0.0                        # Endlage: Rumpf nach vorn, Rumpf zur Seite (rechts positiv), Kopf nach vorn, Kopf zur Seite
	var roll := 0.0
	var nod := 0.0
	var tilt := 0.0
	var jerk := Vector3.ZERO               # Ruck im ersten Augenblick (Wagenraum)
	var wounds: Array = []                 # {cap, t, n, size}
	var a: PackedVector3Array = []
	var b: PackedVector3Array = []
	var face := Vector3.FORWARD
	var colors := {}


var list: Array[Person] = []
var seat_front := Vector3(0.32, 1.2, 0.1)
var seat_rear := Vector3(0.32, 1.15, 1.0)
var wheel := Vector3(-0.32, 0.87, -0.06)
var floor_y := 0.3
var wide := 0.67
var has_rear := false
var rolled := false                        # Mitfahrer sind ausgewürfelt (wer weg ist, kommt nicht wieder)
var dirty := true                          # die Scheibe zeigt noch den alten Stand


## Für dieses Fahrzeug; null, wenn darin niemand als Kapsel sitzt (Bus: `SeatedPerson`, Zweirad: echte Figur).
static func of(v: TrafficVeh) -> CarPeople:
	if v.people == null and (v.kind == "car" or v.is_emergency()):
		var p := CarPeople.new()
		p._measure(glass_of(v).layout, v.model)
		v.people = p
	return v.people


static func glass_of(v: TrafficVeh) -> CarGlass:
	if v.glass == null:
		var info := CarModels.parts(v.model)
		v.glass = CarGlass.new()
		v.glass.setup(info["body"], (info["aabb"] as AABB).position.y)
	return v.glass


func _measure(lay: Dictionary, model: String) -> void:
	seat_front = lay["seat"]
	seat_rear = lay["rear"]
	var low: Vector3 = lay["cab_min"]
	var high: Vector3 = lay["cab_max"]
	floor_y = low.y + 0.03
	wide = high.x
	wheel = Vector3(-seat_front.x, float(lay["belt"]) - 0.08, low.z + 0.80)
	has_rear = bool(lay["bench"]) and model != "van"


func driver() -> Person:
	return in_seat(0)


func in_seat(i: int) -> Person:
	for p in list:
		if p.seat == i:
			return p
	return null


func living() -> Array[Person]:
	return list.filter(func(p: Person) -> bool: return not p.dead)


func seats() -> int:
	return 4 if has_rear else 2


## Gleicht ab, wer gerade darin sitzt. `guest`: ein Fahrdienst hat gerade einen Fahrgast an Bord.
func sync(v: TrafficVeh, guest := false) -> void:
	if v.is_emergency():
		var want := 0 if v.vacant else mini(v.crew, seats())
		var here := living()
		while here.size() > want:                       # ausgestiegen: der Hinterste zuerst
			var last: Person = here.pop_back()
			list.erase(last)
			dirty = true
		for i in seats():
			if here.size() >= want:
				break
			if in_seat(i) == null:
				here.append(_add(v, i, {"police": "officer", "ambulance": "crew_medic", "fire": "crew_fire"}[v.kind]))
		return
	if v.vacant:
		for p in living():
			list.erase(p)
			dirty = true
		return
	if in_seat(0) == null:
		_add(v, 0, "civil")
	if not rolled:
		rolled = true
		var dice := absi(hash([v.seed_value, "sitz"])) % 100
		if v.hail == "" and v.model == "taxi" and dice < TAXI_SHARE:
			_add(v, 3, "civil")
		elif v.hail == "" and v.model != "taxi" and dice < FRONT_SHARE:
			_add(v, 1, "civil")
	if v.hail != "":
		var g := in_seat(3)
		if guest and g == null and has_rear:
			_add(v, 3, "civil").guest = true
		elif not guest and g != null and not g.dead:
			list.erase(g)
			dirty = true


func _add(v: TrafficVeh, seat: int, role: String) -> Person:
	var p := Person.new()
	p.seat = seat
	p.role = role
	p.seed_value = (v.seed_value ^ 0x5bd1e995) + seat * 101          # der Fahrer ist derselbe, der später aussteigt
	if role == "officer":
		p.health = HEALTH * CrimeBalance.OFFICER_HEALTH_FACTOR
	list.append(p)
	pose(p)
	dirty = true
	return p


# ====================================================================================================== Haltung

func head_of(seat: int) -> Vector3:
	var s := seat_front if seat < 2 else seat_rear
	return Vector3(-s.x if seat % 2 == 0 else s.x, s.y, s.z)


## Tot: Endlage aus der Schussrichtung (Wagenraum) und dem festen Wurf der Person.
func kill(p: Person, dir: Vector3) -> void:
	p.dead = true
	p.health = 0.0
	p.sink = 0.0
	p.jerk = dir.normalized() * 0.09
	var inward := 1.0 if p.seat % 2 == 0 else -1.0
	var k := absi(hash([p.seed_value, "sackt"])) % 100
	var way := "fwd"
	if absf(dir.x) > absf(dir.z) * 0.8:
		way = "in" if signf(dir.x) == inward else "door"          # weg vom Schuss
	elif k < 30:
		way = "in"
	elif k < 50:
		way = "door"
	var side := 1.0 if k % 2 == 0 else -1.0
	match way:
		"fwd":
			p.lean = 0.62 if p.seat == 0 else (0.42 if p.seat == 1 else 0.36)
			p.roll = 0.08 * side
			p.nod = 0.55
			p.tilt = 0.38 * side
		"in":
			p.lean = 0.24
			p.roll = 0.52 * inward
			p.nod = 0.34
			p.tilt = 0.42 * inward
		"door":
			p.lean = 0.16
			p.roll = -0.17 * inward
			p.nod = 0.30
			p.tilt = -0.40 * inward
	dirty = true


## Lässt die Toten zusammensacken; true, solange sich etwas bewegt.
func tick(delta: float) -> bool:
	var moving := false
	for p in list:
		if p.dead and p.sink < SINK_TIME:
			p.sink += delta
			pose(p)
			moving = true
	dirty = dirty or moving
	return moving


## 0..1 mit einem kleinen Nachfedern, wenn der Körper aufkommt.
static func _fall(t: float, time: float) -> float:
	if t <= 0.0:
		return 0.0
	if t < time:
		return pow(t / time, 1.9)
	var u := t - time
	return 1.0 - 0.07 * exp(-6.0 * u) * absf(sin(15.0 * u))


func pose(p: Person) -> void:
	var s := _fall(p.sink - 0.10, 0.52) if p.dead else 0.0
	var h := _fall(p.sink - 0.03, 0.34) if p.dead else 0.0
	var kick := p.jerk * sin(clampf(p.sink / 0.16, 0.0, 1.0) * PI) if p.dead else Vector3.ZERO
	var limp := smoothstep(0.0, 0.45, p.sink) if p.dead else 0.0
	var head := head_of(p.seat)
	var hips := head + Vector3(0.0, -0.64, 0.03)
	var tb := Basis(Vector3.BACK, -p.roll * s) * Basis(Vector3.RIGHT, 0.10 - (p.lean + 0.10) * s)
	var neck := hips + tb * Vector3(0.0, 0.47, 0.0) + kick
	var hb := Basis(Vector3.BACK, -(p.roll * s + p.tilt * h)) * Basis(Vector3.RIGHT, -(p.lean * s + p.nod * h))
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	var skull := neck + hb * Vector3(0.0, 0.17, -0.02) + kick * 0.6
	a.append(skull - hb.y * 0.030)
	b.append(skull + hb.y * 0.030)
	a.append(neck - tb.y * 0.02)
	b.append(neck + hb * Vector3(0.0, 0.08, 0.0))
	a.append(hips + tb * Vector3(-0.125, 0.385, 0.0))
	b.append(hips + tb * Vector3(0.125, 0.385, 0.0))
	a.append(hips + tb * Vector3(0.0, 0.06, 0.0))
	b.append(hips + tb * Vector3(0.0, 0.30, 0.0))
	for side: float in [-1.0, 1.0]:
		var shoulder := hips + tb * Vector3(side * 0.185, 0.385, 0.0) + kick * 0.5
		var hold := wheel + Vector3(side * 0.165, 0.07, 0.03) if p.seat == 0 else hips + Vector3(side * 0.09, 0.10, -0.30)
		var hang := shoulder + Vector3(side * 0.03, -0.44, -0.12)
		hang.y = maxf(hang.y, hips.y + 0.09)
		var hand := hold.lerp(hang, limp)
		var to := hand - shoulder
		if to.length() > 0.50:
			hand = shoulder + to.normalized() * 0.50
			to = hand - shoulder
		var out := Vector3(side * 0.55, -1.0, 0.15)
		out = (out - to * (out.dot(to) / maxf(to.length_squared(), 0.0001))).normalized()
		var elbow := shoulder + to * 0.52 + out * sqrt(maxf(0.0676 - to.length_squared() * 0.25, 0.0))
		a.append_array([shoulder, elbow, hand])
		b.append_array([elbow, hand, hand + (hand - elbow).normalized() * 0.05])
	for side: float in [-1.0, 1.0]:
		var knee := hips + Vector3(side * (0.13 + 0.05 * limp), 0.05, -0.43)
		a.append_array([hips + Vector3(side * 0.085, -0.01, -0.02), knee])
		b.append_array([knee, Vector3(knee.x, maxf(hips.y - 0.34, floor_y + 0.06), knee.z - 0.17)])
	a.append(skull + hb * Vector3(0.0, 0.010, -0.084))
	b.append(skull + hb * Vector3(0.0, -0.018, -0.104))
	# nichts ragt durch Tür und Scheibe
	for i in CAPS:
		var lim: float = wide - RADII[i] + 0.02
		a[i].x = clampf(a[i].x, -lim, lim)
		b[i].x = clampf(b[i].x, -lim, lim)
	p.a = a
	p.b = b
	p.face = -hb.z


# ====================================================================================================== Treffer

## Vorderster Treffer eines Strahls (Wagenraum, Länge egal): {t in Metern, cap, position, normal} oder leer.
func ray(p: Person, from: Vector3, to: Vector3, grow := 0.0) -> Dictionary:
	var best := from.distance_to(to)
	var rd := (to - from).normalized()
	var hit := -1
	for i in CAPS:
		var t := capsule(from, rd, p.a[i], p.b[i], RADII[i] + grow)
		if t >= 0.0 and t < best:
			best = t
			hit = i
	if hit < 0:
		return {}
	var at := from + rd * best
	return {"t": best, "cap": hit, "position": at, "normal": (at - Geometry3D.get_closest_point_to_segment(at, p.a[hit], p.b[hit])).normalized()}


## Abstand bis zur Kapsel oder −1 (wie `kapsel` im Shader). Beginnt der Strahl darin, 0.
static func capsule(ro: Vector3, rd: Vector3, pa: Vector3, pb: Vector3, r: float) -> float:
	if Geometry3D.get_closest_point_to_segment(ro, pa, pb).distance_to(ro) < r:
		return 0.0
	var ba := pb - pa
	var oa := ro - pa
	var baba := ba.dot(ba)
	var bard := ba.dot(rd)
	var baoa := ba.dot(oa)
	var a := baba - bard * bard
	var b := baba * oa.dot(rd) - baoa * bard
	var c := baba * oa.dot(oa) - baoa * baoa - r * r * baba
	var y := baoa
	if a > 1e-7:
		var h := b * b - a * c
		if h < 0.0:
			return -1.0
		var t := (-b - sqrt(h)) / a
		y = baoa + t * bard
		if y > 0.0 and y < baba:
			return t if t >= 0.0 else -1.0
	elif bard < 0.0:
		y = baba
	var oc := oa if y <= 0.0 else ro - pb
	var b2 := rd.dot(oc)
	var h2 := b2 * b2 - (oc.dot(oc) - r * r)
	if h2 < 0.0:
		return -1.0
	var t2 := -b2 - sqrt(h2)
	return t2 if t2 >= 0.0 else -1.0


## Die Kapsel, die einem Punkt am nächsten ist.
func cap_at(p: Person, at: Vector3) -> int:
	var best := 3
	var best_d := INF
	for i in CAPS:
		var d: float = Geometry3D.get_closest_point_to_segment(at, p.a[i], p.b[i]).distance_to(at) - RADII[i]
		if d < best_d:
			best_d = d
			best = i
	return best


func add_wound(p: Person, cap: int, at: Vector3, size: float) -> void:
	var seg := p.b[cap] - p.a[cap]
	var on := Geometry3D.get_closest_point_to_segment(at, p.a[cap], p.b[cap])
	if p.wounds.size() >= 3:
		p.wounds.pop_front()
	p.wounds.append({"cap": cap, "t": on.distance_to(p.a[cap]) / maxf(seg.length(), 0.001), "n": (at - on).normalized(), "size": size})
	dirty = true


# ====================================================================================================== Bild

## Gibt der Scheibe, was sie zeigen soll. `blood` aus: Wunden bleiben unsichtbar.
func push(mat: ShaderMaterial, blood: bool) -> void:
	dirty = false
	var ca := PackedVector4Array()
	var cb := PackedVector4Array()
	var ball := PackedVector4Array()
	var span := PackedVector4Array()
	var faces := PackedVector4Array()
	var wounds := PackedVector4Array()
	var cols := {"skin": [], "hair": [], "top": [], "legs": []}
	var shown := mini(list.size(), MAX)
	for k in shown:
		var p := list[k]
		if p.colors.is_empty():
			p.colors = _colors(p)
		var box := AABB(p.a[0], Vector3.ZERO)
		for i in CAPS:
			box = box.expand(p.a[i]).expand(p.b[i])
			ca.append(Vector4(p.a[i].x, p.a[i].y, p.a[i].z, RADII[i]))
			cb.append(Vector4(p.b[i].x, p.b[i].y, p.b[i].z, k * 8 + int(PARTS[i][0])))
		var mid := box.get_center()
		var far := 0.0
		for i in CAPS:
			far = maxf(far, maxf(p.a[i].distance_to(mid), p.b[i].distance_to(mid)) + RADII[i])
		ball.append(Vector4(mid.x, mid.y, mid.z, far))
		span.append(Vector4(k * CAPS, (k + 1) * CAPS, 0, 0))
		faces.append(Vector4(p.face.x, p.face.y, p.face.z, 1.0 if p.dead else 0.0))
		for key: String in cols:
			var c0 := (p.colors[key] as Color).srgb_to_linear()
			cols[key].append(Vector3(c0.r, c0.g, c0.b))
		for w: Dictionary in p.wounds if blood else []:
			if wounds.size() < MAX_WOUNDS:
				var c := int(w["cap"])
				var at: Vector3 = p.a[c].lerp(p.b[c], w["t"]) + (w["n"] as Vector3) * RADII[c]
				wounds.append(Vector4(at.x, at.y, at.z, float(w["size"]) * (1.0 + clampf(p.sink * 0.3, 0.0, 0.45))))
	mat.set_shader_parameter("people", shown)
	mat.set_shader_parameter("wound_count", wounds.size())
	if shown == 0:
		return
	ca.resize(MAX * CAPS)
	cb.resize(MAX * CAPS)
	ball.resize(MAX)
	span.resize(MAX)
	faces.resize(MAX)
	wounds.resize(MAX_WOUNDS)
	for key: String in cols:
		var c := PackedVector3Array(cols[key])
		c.resize(MAX)
		mat.set_shader_parameter("col_" + key, c)
	mat.set_shader_parameter("cap_a", ca)
	mat.set_shader_parameter("cap_b", cb)
	mat.set_shader_parameter("ball", ball)
	mat.set_shader_parameter("span", span)
	mat.set_shader_parameter("face", faces)
	mat.set_shader_parameter("wound", wounds)


## Farben derselben Person, die später aussteigt oder herausgezogen wird.
static func _colors(p: Person) -> Dictionary:
	var look := PersonLook.roll(p.seed_value, p.role)
	var c: Dictionary = look["colors"]
	var hair: Color = c["hat"] if String(look["hat"]) != "" and String(look["hat"]) != "headphones" else c["hair"]
	if String(look["hair"]) in ["bald", "none", ""] and String(look["hat"]) == "":
		hair = c["skin"]
	var top: Color = c["layer"] if String(look["layer"]) != "" and String(look["layer"]) != "none" else c["top"]
	return {"skin": c["skin"], "hair": hair, "top": top, "legs": c["bottom"]}
