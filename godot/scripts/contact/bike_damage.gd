class_name BikeDamage
extends RefCounted
## Schaden an Rad, E-Roller, Moped und Motorrad (Auftrag 66, docs/kontakt.md). Was kaputtgeht, folgt aus Tempo, Stelle und Richtung des
## Treffers (`plan`), nicht aus einem fertigen Wrack: Das Rad im Bild bekommt eine Acht, die Gabel knickt, der Rahmen verzieht sich, faltet
## oder reißt, Laufrad, Sattel, Kette, Klingel oder Spiegel gehen ab. Winkel und Beulen sind bei jedem Aufprall andere.
## Neue Folgen: ein Eintrag in `STAGES`. Die Netze biegt ein Hilfsfaden (`Job`), das Bild wechselt ein bis drei Bilder später.

enum Zone { FRONT, MID, REAR }
const ZONE_NAMES := ["vorn", "mitte", "hinten"]

## Wie viel ein Zweirad aushält: Das Tempo des Treffers zählt mit diesem Faktor.
const FRAIL := {"bike": 1.0, "scooter": 0.95, "moped": 0.62, "motorbike": 0.5}
const TOUGH_MAX := {"moped": 14.0, "motorbike": 14.0}      # so schwere Rahmen reißen nicht in zwei Teile
const SCRATCH := 1.5                                       # m/s: darunter fällt es nur um
const WRECK := 3.0                                         # m/s: ab hier fährt niemand mehr damit

## Ab welcher Härte (m/s) was passiert, je Stelle und Richtung („laengs“ = von vorn oder hinten, „quer“ = von der Seite). Größen:
##   lenker  Verdrehung des Lenkers (rad)          acht_v/acht_h  Achter im Rad (m Ausschlag)       knick  Gabel nach hinten (rad)
##   falt_v/falt_h  Rad um die Mitte geklappt (rad)   platt_v/platt_h  Rad an der Stelle eingedrückt (Anteil)
##   krumm   Rahmen zur Seite (rad)     falte  Rahmen klappt hoch (rad)     riss  Rahmen reißt in zwei Teile
##   ab      was sich löst: vorderrad, hinterrad, sattel, kette, klingel, spiegel
const STAGES := {
	"vorn|laengs": [
		[1.5, "lenker_schief", {"lenker": 0.5, "ab": ["klingel"]}],
		[3.0, "vorderrad_eingedrueckt", {"platt_v": 0.45, "lenker": 0.35, "ab": ["klingel"]}],
		[6.0, "gabel_geknickt", {"knick": 0.75, "acht_v": 0.05, "lenker": 0.6, "ab": ["klingel"]}],
		[11.0, "rahmen_hochgeklappt", {"falte": 0.75, "falt_v": 0.9, "knick": 0.5, "ab": ["sattel", "kette"]}],
		[18.0, "in_zwei_teilen", {"riss": 1.0, "falt_v": 1.0, "acht_h": 0.05, "lenker": 0.8, "ab": ["sattel", "kette", "klingel"]}],
	],
	"vorn|quer": [
		[1.5, "lenker_schief", {"lenker": 0.6}],
		[3.0, "acht_vorn", {"acht_v": 0.06, "lenker": 0.7, "ab": ["klingel"]}],
		[6.0, "vorderrad_ab", {"knick": 0.25, "lenker": 0.9, "acht_v": 0.04, "ab": ["vorderrad", "klingel"]}],
		[11.0, "vorderrad_ab_rahmen_krumm", {"krumm": 0.45, "knick": 0.5, "falt_v": 0.5, "ab": ["vorderrad", "sattel", "klingel"]}],
		[18.0, "vorderbau_abgerissen", {"riss": 1.0, "krumm": 0.3, "acht_h": 0.06, "ab": ["vorderrad", "sattel", "kette"]}],
	],
	"mitte|quer": [
		[1.5, "zerkratzt", {"lenker": 0.2, "ab": ["kette"]}],
		[3.0, "kette_ab_acht_hinten", {"acht_h": 0.035, "krumm": 0.12, "ab": ["kette"]}],
		[6.0, "rahmen_krumm", {"krumm": 0.42, "acht_h": 0.05, "lenker": 0.3, "ab": ["sattel", "kette"]}],
		[11.0, "rahmen_gefaltet", {"krumm": 1.05, "acht_v": 0.07, "falt_h": 0.5, "ab": ["sattel", "kette", "klingel"]}],
		[18.0, "in_zwei_teilen_beide_raeder_ab", {"riss": 1.0, "krumm": 0.4, "falt_h": 0.9, "ab": ["vorderrad", "hinterrad", "sattel", "kette"]}],
	],
	"hinten|quer": [
		[1.5, "zerkratzt", {"lenker": 0.15}],
		[3.0, "acht_hinten", {"acht_h": 0.065, "ab": ["kette"]}],
		[6.0, "hinterrad_gefaltet", {"falt_h": 0.85, "krumm": 0.2, "ab": ["kette"]}],
		[11.0, "hinterrad_ab", {"krumm": 0.5, "acht_h": 0.05, "ab": ["hinterrad", "sattel", "kette"]}],
		[18.0, "heck_abgerissen", {"riss": 1.0, "falt_h": 1.1, "krumm": 0.35, "ab": ["hinterrad", "sattel", "klingel"]}],
	],
	"hinten|laengs": [
		[1.5, "zerkratzt", {}],
		[3.0, "hinterrad_eingedrueckt", {"platt_h": 0.5, "ab": ["kette"]}],
		[6.0, "heck_gestaucht", {"falte": 0.35, "platt_h": 0.35, "ab": ["sattel", "kette"]}],
		[11.0, "rahmen_hochgeklappt_hinterrad_ab", {"falte": 0.95, "acht_h": 0.08, "lenker": 0.5, "ab": ["hinterrad", "kette"]}],
		[18.0, "in_zwei_teilen_hinten", {"riss": 1.0, "falte": 0.4, "falt_h": 1.0, "ab": ["sattel", "kette", "klingel"]}],
	],
}
const FALLBACK := {"mitte|laengs": "mitte|quer"}

## Wo sich ein Teil biegt, je Art, im Raum des Teils (m): `cut` Riss im Rahmen (z), `bow` Mitte der Biegung (z), `kink` Knick der Gabel (y),
## `bar` ab dieser Höhe der Gabel dreht sich der Lenker, `seat` ab dieser Höhe des Rahmens gehört es zum Sattel (0 = bleibt dran).
const PARTS := {
	"bike": {"cut": -0.18, "bow": -0.05, "kink": -0.06, "bar": 0.2, "seat": 0.79, "half": 0.85, "small": ["klingel"], "plate": 0.78},
	"scooter": {"cut": -0.12, "bow": 0.05, "kink": 0.22, "bar": 0.8, "seat": 0.0, "half": 0.6, "small": ["klingel"], "plate": 0.72},
	"moped": {"cut": 0.0, "bow": 0.1, "kink": -0.28, "bar": 0.12, "seat": 0.0, "half": 0.85, "small": ["spiegel"], "plate": 0.72},
	"motorbike": {"cut": 0.0, "bow": 0.1, "kink": -0.25, "bar": 0.08, "seat": 0.0, "half": 1.0, "small": ["spiegel"], "plate": 0.72},
}

static var _soups := {}                 # Netz -> zerschnittene Suppe mit Nummer der Fläche
static var _chain_mesh: ArrayMesh
static var _small := {}


# ====================================================================================================== Was passiert

## Aus Tempo (m/s, relativ), Treffer (Welt) und Richtung wird ein Schaden: {name, stage, zone, along, wreck, …Größen}.
static func plan(kind: String, at: Transform3D, speed: float, point: Vector3, dir: Vector3, rng: RandomNumberGenerator) -> Dictionary:
	var hard := speed * float(FRAIL.get(kind, 1.0))
	hard = minf(hard, float(TOUGH_MAX.get(kind, 99.0)))
	var l := at.affine_inverse() * point
	var half: float = PARTS.get(kind, PARTS["bike"])["half"]
	var zone := Zone.FRONT if l.z < -half * 0.38 else (Zone.REAR if l.z > half * 0.38 else Zone.MID)
	var d := (at.basis.inverse() * dir).normalized()
	var along := absf(d.z) > 0.72
	if along and zone == Zone.MID:
		zone = Zone.FRONT if d.z > 0.0 else Zone.REAR      # genau von vorn oder hinten trifft es immer zuerst das Rad dort
	var row: Array = STAGES["%s|%s" % [ZONE_NAMES[zone], "laengs" if along else "quer"]]
	var out := {"name": "umgefallen", "stage": 0, "zone": zone, "along": along, "wreck": hard >= WRECK, "ab": [], "side": 1.0 if d.x >= 0.0 else -1.0, "hard": hard}
	for i in row.size():
		if hard < float(row[i][0]):
			break
		out["stage"] = i + 1
		out["name"] = row[i][1]
		out["_"] = row[i][2]
	var spec: Dictionary = out.get("_", {})
	out.erase("_")
	for k: String in spec:
		if k == "ab":
			out["ab"] = (spec[k] as Array).duplicate()
		elif k == "riss":
			out[k] = true
		else:
			out[k] = float(spec[k]) * rng.randf_range(0.75, 1.3)
	for one: String in ["klingel"]:                       # Kleinteile: Klingel am Rad, Spiegel an Moped und Motorrad
		if (out["ab"] as Array).has(one):
			(out["ab"] as Array).erase(one)
			(out["ab"] as Array).append_array(PARTS[kind]["small"])
	if kind != "bike":
		(out["ab"] as Array).erase("kette")
		(out["ab"] as Array).erase("sattel")
	return out


# ====================================================================================================== Netze

static var _corners := {}               # Netz -> seine äußersten Punkte
static var _prep := {}                  # Netz -> laufende Vorarbeit {task, box}


## Vorarbeit beim Laden, im Hilfsfaden: Rahmen und Gabel an den Biegestellen zerschneiden. Ein glattes Rohr aus zwei langen Dreiecken kann
## sich nicht biegen.
static func warm(two: TwoWheeler) -> void:
	for mi: MeshInstance3D in parts_of(two):
		var mesh: Mesh = mi.get_meta("heil", mi.mesh)
		if _soups.has(mesh) or _prep.has(mesh):
			continue
		var s := WreckMesh.soup(mesh)
		for i in s.size():
			s[i]["si"] = i
		var box: Array = []
		var part := String(mi.name).substr(0, 4)
		var kind := two.kind
		_prep[mesh] = {"box": box, "task": WorkerThreadPool.add_task(func() -> void: box.append(_cut(s, part, PARTS[kind])); box.append(corners(box[0])), false, "Zweirad zerschneiden")}


static func soup_of(mesh: Mesh) -> Array:
	if _prep.has(mesh):
		WorkerThreadPool.wait_for_task_completion(_prep[mesh]["task"])
		_soups[mesh] = _prep[mesh]["box"][0]
		_corners[mesh] = _prep[mesh]["box"][1]
		_prep.erase(mesh)
	return _soups[mesh]


## Fertige Vorarbeit einsammeln, auch vor dem Beenden.
static func settle(wait := false) -> void:
	for mesh: Mesh in _prep.keys():
		if wait or WorkerThreadPool.is_task_completed(_prep[mesh]["task"]):
			soup_of(mesh)


## Die äußersten Punkte in 26 Richtungen: der Körper, auf dem ein verbogenes Teil liegt.
static func corners(s: Array) -> PackedVector3Array:
	var dirs: Array[Vector3] = []
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				if x != 0 or y != 0 or z != 0:
					dirs.append(Vector3(x, y, z))
	var best: Array[Vector3] = []
	var far := PackedFloat32Array()
	for d in dirs:
		best.append(Vector3.ZERO)
		far.append(-INF)
	for e: Dictionary in s:
		var v: PackedVector3Array = e["v"]
		for i in range(0, v.size(), 2 if v.size() > 3000 else 1):
			for k in dirs.size():
				var h := v[i].dot(dirs[k])
				if h > far[k]:
					far[k] = h
					best[k] = v[i]
	var out := PackedVector3Array()
	for k in dirs.size():
		if far[k] > -INF and not out.has(best[k]):
			out.append(best[k])
	return out


static func corners_of(mi: MeshInstance3D) -> PackedVector3Array:
	if mi.has_meta("ecken"):
		return mi.get_meta("ecken")
	var mesh: Mesh = mi.get_meta("heil", mi.mesh)
	if _prep.has(mesh):
		soup_of(mesh)
	return _corners.get(mesh, PackedVector3Array())


static func _cut(s: Array, part: String, p: Dictionary) -> Array:
	if part == "Fram":
		for z: float in [p["cut"], p["bow"] - 0.15, p["bow"] - 0.05, p["bow"] + 0.05, p["bow"] + 0.15]:
			s = _slice(s, 2, z)
		if p["seat"] > 0.0:
			s = _slice(s, 1, p["seat"])
	elif part == "Fork":
		for y: float in [p["kink"] - 0.08, p["kink"], p["kink"] + 0.08, p["bar"]]:
			s = _slice(s, 1, y)
	return s


static func parts_of(two: TwoWheeler) -> Array:
	var out: Array = []
	for n: Node in [two.model, two.fork]:
		if n == null:
			continue
		for ch in ([n] if n == two.fork else []) + n.get_children():
			if ch is MeshInstance3D and (ch as MeshInstance3D).mesh != null and not out.has(ch) and not String(ch.name).begins_with("Lose"):
				for k: String in ["Frame", "Fork", "Wheel", "Crank", "Stand"]:
					if String(ch.name).begins_with(k):
						out.append(ch)
	return out


## Teilt alle Dreiecke an der Ebene Achse = h. Die Hälften bleiben in einer Suppe.
static func _slice(s: Array, axis: int, h: float) -> Array:
	var out: Array = []
	for e: Dictionary in s:
		var o := {"mat": e["mat"], "si": e["si"]}
		for k: String in ["v", "n", "uv", "c"]:
			o[k] = null if e[k] == null else e[k].slice(0, 0)
		var v: PackedVector3Array = e["v"]
		for t in range(0, v.size() - 2, 3):
			var up := int(v[t][axis] > h) + int(v[t + 1][axis] > h) + int(v[t + 2][axis] > h)
			if up == 0 or up == 3:
				for i in 3:
					WreckMesh._push(o, e, t + i)
				continue
			var alone := 0
			for i in 3:
				if (v[t + i][axis] > h) == (up == 1):
					alone = i
			var a := t + alone
			var b := t + (alone + 1) % 3
			var c := t + (alone + 2) % 3
			var fb := (h - v[a][axis]) / (v[b][axis] - v[a][axis])
			var fc := (h - v[a][axis]) / (v[c][axis] - v[a][axis])
			WreckMesh._push(o, e, a)
			WreckMesh._mix(o, e, a, b, fb)
			WreckMesh._mix(o, e, a, c, fc)
			WreckMesh._mix(o, e, a, b, fb)
			WreckMesh._push(o, e, b)
			WreckMesh._push(o, e, c)
			WreckMesh._mix(o, e, a, b, fb)
			WreckMesh._push(o, e, c)
			WreckMesh._mix(o, e, a, c, fc)
		out.append(o)
	return out


## Behält nur die Dreiecke, deren Mitte über (`above`) bzw. unter `h` liegt.
static func _half(s: Array, axis: int, h: float, above: bool, z_from := -INF) -> Array:
	var out: Array = []
	for e: Dictionary in s:
		var o := {"mat": e["mat"], "si": e["si"]}
		for k: String in ["v", "n", "uv", "c"]:
			o[k] = null if e[k] == null else e[k].slice(0, 0)
		var v: PackedVector3Array = e["v"]
		for t in range(0, v.size() - 2, 3):
			var m := (v[t] + v[t + 1] + v[t + 2]) / 3.0
			if (m[axis] > h and m.z > z_from) == above:
				for i in 3:
					WreckMesh._push(o, e, t + i)
		out.append(o)
	return out


## Biegung an der Stelle `t` entlang des Teils: gibt die Lage eines Querschnitts zurück. Für Rahmen (entlang z) und Gabel (entlang −y).
static func bent(p: Vector3, op: Dictionary) -> Transform3D:
	var pivot: Vector3 = op["pivot"]
	var axis: Vector3 = op["axis"]
	var run: Vector3 = op["run"]
	var t := clampf(((p - pivot).dot(run) + float(op["ramp"])) / (2.0 * float(op["ramp"])), 0.0, 1.0)
	var turn := Basis(axis, float(op["angle"]) * t)
	return Transform3D(turn, pivot - turn * pivot)


## Rechnet die Verformungen eines Netzes (läuft im Hilfsfaden).
static func bend_soup(base: Array, ops: Array) -> Array:
	var s := base
	for op: Dictionary in ops:
		if op["do"] == "keep":
			s = _half(s, op["on"], op["at"], op["above"], op.get("z", -INF))
			continue
		var out: Array = []
		for e: Dictionary in s:
			var o := e.duplicate()
			var v: PackedVector3Array = (e["v"] as PackedVector3Array).duplicate()
			var n: PackedVector3Array = e["n"].duplicate() if e["n"] != null else PackedVector3Array()
			for i in v.size():
				var p := v[i]
				match op["do"]:
					"bend":
						var x := bent(p, op)
						v[i] = x * p
						if not n.is_empty():
							n[i] = x.basis * n[i]
					"twist":
						if p.y > op["y"]:
							v[i] = (op["turn"] as Basis) * p
							if not n.is_empty():
								n[i] = (op["turn"] as Basis) * n[i]
					"acht":
						var r := Vector2(p.y, p.z).length()
						v[i].x += float(op["amp"]) * sin(2.0 * atan2(p.y, p.z) + float(op["phase"])) * r / float(op["r"])
					"falt":
						var u: Vector2 = op["u"]
						var d := p.y * u.x + p.z * u.y
						var a: float = op["angle"]
						v[i] = Vector3(p.x + absf(d) * sin(a) * float(op["side"]), p.y + u.x * d * (cos(a) - 1.0), p.z + u.y * d * (cos(a) - 1.0))
					"platt":
						var u: Vector2 = op["u"]
						var d := p.y * u.x + p.z * u.y
						var from: float = float(op["r"]) * 0.15
						if d > from:
							var less := (d - from) * float(op["share"])
							v[i] = Vector3(p.x + less * 0.35 * sin(p.y * 17.0 + p.z * 11.0), p.y - u.x * less, p.z - u.y * less)
					"beule":
						v[i] = p + Vector3(sin(p.z * 9.0 + float(op["phase"])), 0.6 * sin(p.x * 13.0 + p.z * 7.0 + float(op["phase"])), 0.5 * sin(p.y * 11.0)) * float(op["amp"])
			o["v"] = v
			o["n"] = n if not n.is_empty() else null
			out.append(o)
		s = out
	return s


## Ein Netz in Arbeit: im Hilfsfaden gerechnet, im Hauptfaden eingesetzt (`RunOver._jobs`).
class Job:
	var mi: MeshInstance3D
	var base: Array
	var ops: Array
	var soup: Array = []
	var paint: Array = []                # Lack je alter Fläche
	var ends := PackedVector3Array()
	var task := -1

	func start() -> void:
		task = WorkerThreadPool.add_task(func() -> void:
			soup = BikeDamage.bend_soup(base, ops)
			ends = BikeDamage.corners(soup), true, "Zweirad verbiegen")

	func ready() -> bool:
		return WorkerThreadPool.is_task_completed(task)

	func finish() -> void:
		WorkerThreadPool.wait_for_task_completion(task)
		if not is_instance_valid(mi):
			return
		for i in mi.get_surface_override_material_count():
			mi.set_surface_override_material(i, null)
		mi.mesh = WreckMesh.build(soup)
		mi.set_meta("ecken", ends)
		var k := 0
		for e: Dictionary in soup:
			if (e["v"] as PackedVector3Array).is_empty():
				continue
			var m: Variant = paint[e["si"]] if int(e["si"]) < paint.size() else null
			if m != null:
				mi.set_surface_override_material(k, m)
			k += 1


static func job(mi: MeshInstance3D, base_mesh: Mesh, ops: Array, paint: Array) -> Job:
	var j := Job.new()
	j.mi = mi
	j.base = soup_of(base_mesh)
	j.ops = ops
	j.paint = paint
	return j


static func paint_of(mi: MeshInstance3D) -> Array:
	var out: Array = []
	for i in mi.get_surface_override_material_count():
		out.append(mi.get_surface_override_material(i))
	return out


## Verformungen eines Laufrads aus dem Schaden. `end`: "v" oder "h", `away`: Richtung im Rad (y, z), aus der der Stoß kam.
static func wheel_ops(d: Dictionary, end: String, r: float, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var phase := rng.randf() * TAU
	if d.has("platt_" + end):
		out.append({"do": "platt", "u": Vector2(rng.randf_range(-0.4, 0.4), -1.0 if end == "v" else 1.0).normalized(), "share": clampf(d["platt_" + end], 0.2, 0.7), "r": r})
	if d.has("falt_" + end):
		out.append({"do": "falt", "u": Vector2.from_angle(phase), "angle": minf(d["falt_" + end], 1.15), "side": d["side"]})
	if d.has("acht_" + end):
		out.append({"do": "acht", "amp": float(d["acht_" + end]) * minf(r / 0.3, 1.0), "phase": phase, "r": r})
	return out


# ====================================================================================================== Kleinteile

## Die abgesprungene Kette: eine schlaffe Schlaufe unter Kurbel und Hinterrad.
static func chain() -> ArrayMesh:
	if _chain_mesh != null:
		return _chain_mesh
	var e := {"mat": WreckMesh.torn_material(), "v": PackedVector3Array(), "n": PackedVector3Array(), "uv": null, "c": PackedColorArray()}
	var pts: Array[Vector3] = []
	for i in 23:
		var t := i / 22.0
		pts.append(Vector3(0.045 + 0.05 * sin(t * 9.0), lerpf(0.33, 0.3, t) - 0.2 * sin(t * PI) - 0.03 * sin(t * 14.0), lerpf(0.02, 0.62, t)))
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var up := (b - a).cross(Vector3.RIGHT).normalized() * 0.007
		var col := Color(0.09, 0.085, 0.08) if i % 2 == 0 else Color(0.2, 0.19, 0.17)
		WreckMesh._quad(e, a - up, b - up, b + up, a + up, Vector3.RIGHT, col, col)
		var side := Vector3(0.004, 0, 0)
		WreckMesh._quad(e, a - side, b - side, b + side, a + side, up.normalized(), col, col)
	_chain_mesh = WreckMesh.build([e])
	return _chain_mesh


## Klingel und Spiegel, winzig.
static func small(what: String) -> Mesh:
	if not _small.has(what):
		var st := SurfaceTool.new()
		if what == "klingel":
			var bell := SphereMesh.new()
			bell.radius = 0.028
			bell.height = 0.032
			bell.is_hemisphere = false
			bell.radial_segments = 8
			bell.rings = 3
			st.append_from(bell, 0, Transform3D.IDENTITY)
		else:
			var disc := CylinderMesh.new()
			disc.top_radius = 0.055
			disc.bottom_radius = 0.045
			disc.height = 0.02
			disc.radial_segments = 8
			disc.rings = 0
			st.append_from(disc, 0, Transform3D.IDENTITY)
			var rod := CylinderMesh.new()
			rod.top_radius = 0.005
			rod.bottom_radius = 0.005
			rod.height = 0.16
			rod.radial_segments = 5
			rod.rings = 0
			st.append_from(rod, 0, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.1, 0, 0)))
		var m := st.commit()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.62, 0.62, 0.6) if what == "klingel" else Color(0.1, 0.1, 0.11)
		mat.metallic = 0.8 if what == "klingel" else 0.1
		mat.roughness = 0.35
		m.surface_set_material(0, mat)
		_small[what] = m
	return _small[what]
