class_name RoomLayout
extends RefCounted
## Einrichten nach Grundriss (Auftrag 67, docs/laeden-innen.md): Ein Laden hat die Form, die sein Haus zulässt (`plan["poly"]`, tools/build_shop_rooms.py),
## und seine Möbel suchen sich selbst einen Platz. Eine Art beschreibt nur noch, WAS sie hat; wo es steht, rechnet diese Klasse aus:
##
##   var L := RoomLayout.new(root, rng, 0.5)                       # Grundriss, Zufall und Gebrauchsspuren
##   L.shell({...})                                               # Boden, Wände, Decke
##   var c := L.counter({"len": Vector2(1.8, 3.0), ...})           # Theke mit Kasse; der Mitarbeiter steht dahinter und kommt heraus
##   c.items([...]);  c.back([...])                                # was auf der Theke steht, was dahinter an der Wand
##   L.walls([module …]);  L.islands([module …]);  L.window([…])   # Möbel an die Wände, in den Raum, ins Schaufenster
##   L.hang([…]);  L.lamps({...});  return L.finish()
##
## Ein Möbel ist ein Dictionary (`mod`): len und d (Breite an der Wand, Tiefe), h (Oberkante), front (so viel bleibt davor frei) und draw, eine
## Funktion (L, len). Sie zeichnet in Möbelkoordinaten: Mitte der Rückseite auf dem Boden, +z in den Raum, +x nach rechts. `L.m` und `L.b` sind
## schon dorthin geschoben; Warenfächer und Kundenplätze kommen mit `L.station` und `L.spot` in denselben Koordinaten.
##
## Freie Plätze sind Intervalle auf einer Linie: Wand, Möbel, Türzone und Laufweg werden in die Linie projiziert, was übrig bleibt, ist frei. Deshalb
## steckt nichts ineinander und nichts versperrt den Weg, egal wie der Raum geschnitten ist. `finish` geht den Raum am Ende noch einmal ab.

@warning_ignore_start("integer_division")

const TOP := ShopModels.TOP
const REACH := 0.75                         # so viel bleibt vor einem Regal frei
const AISLE := 0.85                         # Gang um ein Möbel mitten im Raum
const LANE := 0.45                          # halbe Breite des Wegs von der Tür zur Theke
const CELL := 0.2
const EPS := 0.012

var root: Node3D
var m: ShopModels
var b: RoomBatch
var rng: RandomNumberGenerator
var plan := {}
var poly := PackedVector2Array()            # Ecken (x, z), das Innere liegt links
var w := 0.0
var d := 0.0
var h := 0.0
var door := Vector2.ZERO                    # Mitte der Tür an der Innenseite der Vorderwand
var style := 0                              # Nummer des Ladens unter denen seiner Art: wählt Farben und Aufteilung
var walls: Array[Dictionary] = []           # {a, t, n, len, yaw, tag, xf}
var bodies: Array = []                      # [Vieleck, unten, oben, Name]: Möbel und Säulen
var keep: Array = []                        # [Vieleck, unten, oben]: hier steht nichts
var fronts: Array = []                      # [Vieleck, unten, oben]: Platz vor einem Möbel
var stations: Array = []
var spots: Array = []
var till: Counter = null
var path: Array = []                        # Laufweg: Eckpunkte (Vector2) von der Tür bis vor die Theke
var extra := {}                             # weitere Felder der Raumbeschreibung (etwa "atm")
var missing: Array = []                     # was keinen Platz fand (für tools/plan_shops.gd)
var problems: Array = []
var used := 0.0                             # Möbellänge an den Wänden (m)
var _grid := {}


func _init(root_: Node3D, rng_: RandomNumberGenerator, worn := 0.5, standard := Vector3(6.0, 6.5, 3.1)) -> void:
	root = root_
	rng = rng_
	b = RoomBatch.new()
	m = ShopModels.new(b)
	m.worn = worn
	plan = RoomKit.plan
	if plan.is_empty():                       # alte Art (Taste E, weit draußen): ein schlichtes Rechteck
		plan = box_plan(standard)
	style = int(plan.get("var", 0))
	w = float(plan["w"])
	d = float(plan["d"])
	h = float(plan["h"])
	for q: Array in plan["poly"]:
		poly.append(Vector2(q[0], q[1]))
	door = Vector2(float(plan["door_x"]), d * 0.5)
	for i in poly.size():
		var a := poly[i]
		var c := poly[(i + 1) % poly.size()]
		var t := (c - a).normalized()
		var n := Vector2(-t.y, t.x)
		var tag := "vorn" if n.y < -0.7 and a.y > d * 0.5 - 0.05 and c.y > d * 0.5 - 0.05 else ("hinten" if n.y > 0.7 else ("quer" if n.y < -0.7 else ("seite" if absf(n.x) > 0.8 else "schraeg")))
		walls.append({"a": a, "t": t, "n": n, "len": a.distance_to(c), "yaw": atan2(n.x, n.y), "tag": tag, "xf": Transform3D(Basis(Vector3.UP, atan2(n.x, n.y)), Vector3(a.x, 0, a.y))})
	for c: Array in plan.get("columns", []):
		bodies.append([rect(Vector2(c[0], c[1]), Vector2(c[2], c[2]), 0.0), 0.0, h, "saeule"])
	# Türzone, Durchgänge und Fenster
	keep.append([rect(door + Vector2(0, -0.8), Vector2(float(plan["door_w"]) * 0.5 + 0.12, 0.8), 0.0), 0.0, 2.3])
	for l: Array in plan.get("lintels", []):
		var mid := Vector2(float(l[0]) + float(l[2]), float(l[1]) + float(l[3])) * 0.5
		keep.append([rect(mid, Vector2(absf(float(l[2]) - float(l[0])) * 0.5, 0.95), 0.0), 0.0, 2.3])
	for s: Array in plan["spans"]:
		keep.append([rect(Vector2((float(s[0]) + float(s[1])) * 0.5, d * 0.5 - 0.3), Vector2((float(s[1]) - float(s[0])) * 0.5 + 0.02, 0.3), 0.0), float(plan["sill"]) + 0.02, float(plan["head"])])


## Ein rechteckiger Plan für Räume, die nicht im Haus stehen.
static func box_plan(size: Vector3) -> Dictionary:
	var x := size.x * 0.5
	var z := size.y * 0.5
	return {"w": size.x, "d": size.y, "h": size.z, "door_x": 0.0, "door_w": 1.1, "spans": [], "sill": 0.4, "head": 2.5, "front": [-x, x], "poly": [[-x, -z], [x, -z], [x, z], [-x, z]], "outer": []}


# ------------------------------------------------------------------------------------------------ Hülle

## Wie `ShopModels.shell`: floor, wall, ceil als Uniformen des Shaders, trim = Farbe der Leisten, dazu `accent_wall` (eine Wand in anderer Farbe:
## Dictionary wie wall) für die Wand hinter der Theke oder die längste.
func shell(look: Dictionary) -> void:
	RoomShell.build(self, look)


# ------------------------------------------------------------------------------------------------ Freie Plätze

static func rect(mid: Vector2, half: Vector2, yaw: float) -> PackedVector2Array:
	var ux := Vector2(cos(yaw), -sin(yaw)) * half.x
	var uz := Vector2(sin(yaw), cos(yaw)) * half.y
	return PackedVector2Array([mid - ux - uz, mid + ux - uz, mid + ux + uz, mid - ux + uz])


## Vieleck eines Kastens in Linienkoordinaten (x0..x1 längs, z0..z1 davor).
static func strip(line: Transform3D, x0: float, x1: float, z0: float, z1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for c: Vector2 in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]:
		var p := line * Vector3(c.x, 0, c.y)
		out.append(Vector2(p.x, p.z))
	return out


## Schatten eines Vielecks (oder einer Strecke) auf der Linie, soweit es im Streifen z0..z1 liegt: [von, bis] oder leer.
static func _shadow(inv: Transform3D, pts: PackedVector2Array, z0: float, z1: float) -> Vector2:
	var lo := INF
	var hi := -INF
	var n := pts.size()
	var q := PackedVector2Array()
	for p in pts:
		var l := inv * Vector3(p.x, 0, p.y)
		q.append(Vector2(l.x, l.z))
	for i in (n if n > 2 else 1):
		var a := q[i]
		var c := q[(i + 1) % n]
		if maxf(a.y, c.y) <= z0 or minf(a.y, c.y) >= z1:
			continue
		var t0 := 0.0
		var t1 := 1.0
		if absf(c.y - a.y) > 1.0e-6:
			var ta := (z0 - a.y) / (c.y - a.y)
			var tb := (z1 - a.y) / (c.y - a.y)
			t0 = clampf(minf(ta, tb), 0.0, 1.0)
			t1 = clampf(maxf(ta, tb), 0.0, 1.0)
		for t: float in [t0, t1]:
			var x := lerpf(a.x, c.x, t)
			lo = minf(lo, x)
			hi = maxf(hi, x)
	return Vector2(lo, hi)


## Freie Stücke der Linie zwischen from und to: Der Streifen z0..z1 liegt dort ganz im Raum und trifft nichts aus `lists` (Höhe y0..y1).
func free_spans(line: Transform3D, from: float, to: float, z0: float, z1: float, y0: float, y1: float, lists: Array) -> Array[Vector2]:
	var inv := line.affine_inverse()
	var taken: Array[Vector2] = []
	z0 += EPS
	z1 -= EPS
	for i in poly.size():
		var s := _shadow(inv, PackedVector2Array([poly[i], poly[(i + 1) % poly.size()]]), z0, z1)
		if s.x <= s.y:
			taken.append(s)
	for list: Array in lists:
		for q: Array in list:
			if float(q[1]) >= y1 - 0.01 or float(q[2]) <= y0 + 0.01:
				continue
			var s := _shadow(inv, q[0], z0, z1)
			if s.x < s.y:
				taken.append(s)
	taken.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	var out: Array[Vector2] = []
	var x := from
	for s in taken + ([Vector2(to, to)] as Array[Vector2]):
		var end := minf(s.x, to)
		if end - x > 0.03:
			var c := line * Vector3((x + end) * 0.5, 0, (z0 + z1) * 0.5)
			if Geometry2D.is_point_in_polygon(Vector2(c.x, c.z), poly):
				out.append(Vector2(x, end))
		x = maxf(x, s.y)
	return out


static func common(a: Array[Vector2], c: Array[Vector2]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for p in a:
		for q in c:
			var s := Vector2(maxf(p.x, q.x), minf(p.y, q.y))
			if s.y - s.x > 0.03:
				out.append(s)
	return out


## Wo passt dieses Möbel an dieser Linie hin?
func _spans(q: Dictionary, line: Transform3D, from: float, to: float) -> Array[Vector2]:
	var y0 := float(q.get("y", 0.0))
	var y1 := float(q.get("h", 2.1))
	var out := free_spans(line, from, to, 0.0, float(q["d"]), y0, y1, [bodies, keep, fronts])
	var front := float(q.get("front", REACH))
	if front > 0.0:
		out = common(out, free_spans(line, from, to, 0.0, float(q["d"]) + front, 0.1, 1.9, [bodies]))
	return out


# ------------------------------------------------------------------------------------------------ Möbel

## Kurzform: L.mod(1.0, 0.4, func(l, len): …, {"front": 0.7})
func mod(length: Variant, depth: float, draw: Callable, opt := {}) -> Dictionary:
	return module(length, depth, draw, opt)


## Wie `mod`, für Bausteine ohne Raum zur Hand.
static func module(length: Variant, depth: float, draw: Callable, opt := {}) -> Dictionary:
	var q := opt.duplicate()
	q["len"] = length
	q["d"] = depth
	q["draw"] = draw
	return q


## Möbel aus einem fertigen Modell, mit dem Rücken an der Wand. `opt` wie bei `mod`, dazu:
##   turn (Drehung des Modells), scale, tint, at (Höhe: Wandstück), solid (Standard: wenn es am Boden steht), rows (Ware für `RoomSupermarkt.stocked`),
##   rack (Ware für `RetailProps.rack`), ware + sh + mid (Warenfach: Nummer, Höhe, Mitte), look (Kundenplatz in diesem Abstand), more (Funktion (L, len) danach)
func piece(key: String, opt := {}) -> Dictionary:
	var sc: Vector3 = Vector3.ONE
	if opt.has("scale"):
		sc = opt["scale"] if opt["scale"] is Vector3 else Vector3.ONE * float(opt["scale"])
	var turn := float(opt.get("turn", 0.0))
	var y := float(opt.get("at", 0.0))
	var box := Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(sc), Vector3.ZERO) * _bulk(key)
	var push_out := maxf(-box.position.z, 0.0) + 0.004
	var q := opt.duplicate()
	q["len"] = float(opt.get("len", box.size.x + 0.01))
	q["d"] = float(opt.get("d", box.end.z + push_out))
	q["y"] = maxf(y + box.position.y, 0.0) if y > 0.0 else 0.0
	q["h"] = float(opt.get("h", y + box.end.y))
	if y > 0.0 and not opt.has("front"):
		q["front"] = 0.0
	q["name"] = opt.get("name", key)
	var pos := Vector3(-(box.position.x + box.end.x) * 0.5, y, push_out)
	var put := {"solid": opt.get("solid", y < 0.01)}
	for k: String in ["scale", "tint", "shadow", "roll", "spin"]:
		if opt.has(k):
			put[k] = opt[k]
	var deep := float(q["d"])
	q["draw"] = func(L: RoomLayout, length: float) -> void:
		if opt.has("rows"):
			RoomSupermarkt.stocked(L.m, key, pos, turn, opt["rows"], L.rng, put)
		elif opt.has("rack"):
			RetailProps.rack(L.m, key, pos, turn, opt["rack"], L.rng, put)
		else:
			L.m.put(key, pos, turn, put)
		if opt.has("ware"):
			L.station(int(opt["ware"]), length * 0.94, deep, float(opt.get("sh", minf(float(q["h"]), 1.8))), float(opt.get("mid", 1.0)))
		if opt.has("look"):
			L.spot(deep, float(opt["look"]))
		if opt.has("more"):
			(opt["more"] as Callable).call(L, length)
	return q


## Grundmaß eines Modells: Bei Pflanzen und Schirmen zählt, was unten steht (`foot`), nicht die Blätter.
static func _bulk(key: String) -> AABB:
	var box := ShopModels.size_of(key)
	var i := ShopModels.info(key)
	if key.begins_with("pflanze") and i.has("foot"):
		var f: Array = i["foot"]
		var x := maxf(float(f[2]) - float(f[0]), box.size.x * 0.55)
		var z := maxf(float(f[3]) - float(f[1]), box.size.z * 0.55)
		return AABB(Vector3(-x * 0.5, 0, -z * 0.5), Vector3(x, box.end.y, z))
	return box


## Stellt ein Möbel an die Linie, Mitte bei x.
func place(q: Dictionary, line: Transform3D, x: float, length: float) -> void:
	var y0 := float(q.get("y", 0.0))
	var y1 := float(q.get("h", 2.1))
	var depth := float(q["d"])
	var front := float(q.get("front", REACH))
	var body := strip(line, x - length * 0.5, x + length * 0.5, 0.0, depth)
	bodies.append([body, y0, y1, String(q.get("name", ""))])
	if front > 0.0:
		fronts.append([strip(line, x - length * 0.5, x + length * 0.5, depth, depth + front), 0.0, 1.9])
	draw_at(line * Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)), q["draw"], length, bodies.size() - 1)


func draw_at(at: Transform3D, draw: Callable, length: float, owner_id := -1) -> void:
	var yaw := at.basis.get_euler().y
	var was := m.owner_id
	m.owner_id = owner_id
	m.push(at.origin, yaw)
	b.push(at.origin, yaw)
	draw.call(self, length)
	b.pop()
	m.pop()
	m.owner_id = was


## Warenfach in Möbelkoordinaten: `front` = Abstand der Vorderkante von der Rückseite.
func station(ware: int, width := 1.0, front := 0.34, height := 1.7, mid := 1.0, x := 0.0) -> void:
	var at := m.at()
	RoomProps2.station(stations, at * Vector3(x, 0, 0), at.basis.get_euler().y, front, width, height, ware, mid)


## Kundenplatz davor, zum Möbel gewandt.
func spot(front := 0.34, dist := 0.62, act := "browse", x := 0.0) -> void:
	var at := m.at()
	RoomProps2.spot(spots, at * Vector3(x, 0, 0), at.basis.get_euler().y, front, dist, act)


## Sitzplatz: `pos` in Möbelkoordinaten, `yaw` = Blickrichtung (0 = in den Raum).
func seat(pos: Vector3, yaw := 0.0) -> void:
	var at := m.at()
	spots.append({"pos": at * pos, "yaw": wrapf(at.basis.get_euler().y + yaw, -PI, PI), "act": "chair"})


func text(txt: String, pos: Vector3, pixel := 0.006, color := Color(0.95, 0.9, 0.8), size := 48, yaw := 0.0) -> void:
	var at := m.at()
	RoomKit.text(root, txt, at * pos, at.basis.get_euler().y + yaw, pixel, color, size)


## Namensschild des Ladens: an der Wand hinter der Theke, sonst an der nächsten freien Wand. Vor `Counter.back` und `walls_with` aufrufen.
func sign(txt: String, face: Color, ink := Color(0.96, 0.9, 0.74), kind := "holz", widest := 2.3) -> void:
	if txt == "":
		return
	if not screened.is_empty():
		keep.append(screened)
	_sign_on(txt, face, ink, kind, widest)
	if not screened.is_empty():
		keep.pop_back()


var screened: Array = []                   # Wandstück hinter einer Leuchttafel über der Theke (wie in `bodies`)


func _sign_on(txt: String, face: Color, ink: Color, kind: String, widest: float) -> void:
	var y := minf(h - 0.36, 2.55)
	var q := mod(Vector2(1.0, widest), 0.05, func(L: RoomLayout, l: float) -> void:
		L.title(txt, Vector3(0, y, 0.006), face, ink, kind, l), {"y": y - 0.24, "h": y + 0.24, "front": 0.0, "name": "schild"})
	if till != null:
		var lo := maxf(till.from, 0.0)
		for s in free_spans(till.line, lo, minf(till.from + till.length, till.wall_len), 0.0, 0.05, y - 0.24, y + 0.24, [bodies, [screened] if not screened.is_empty() else []]):
			var l := minf(s.y - s.x, widest)
			if l >= 1.0:
				place(q, till.line, (s.x + s.y) * 0.5, l)
				return
		var p := till.xf * Vector3(till.till_x, 0, 0)
		q["near"] = Vector2(p.x, p.z)
	if not _best(q):
		q["len"] = Vector2(0.7, widest)
		if not _best(q):
			missing.append("schild")


func title(txt: String, pos: Vector3, face: Color, ink := Color(0.96, 0.9, 0.74), kind := "holz", width := 2.2) -> void:
	RetailProps.title(root, m, txt, pos, face, ink, kind, 0.0, width)
	if _sign.is_empty():
		var x := m.at()
		var a := x * (pos - Vector3(width * 0.5 + 0.2, 0, 0))
		var c := x * (pos + Vector3(width * 0.5 + 0.2, 0, 0))
		_sign = PackedVector2Array([door + Vector2(0, -0.5), Vector2(a.x, a.z), Vector2(c.x, c.z)])


## Hinge hier etwas von der Decke, verdeckte es von der Tür aus das Ladenschild.
func veils(p: Vector2) -> bool:
	return not _sign.is_empty() and Geometry2D.is_point_in_polygon(p, _sign)


var _sign := PackedVector2Array()          # Blick von der Tür auf das Schild (Dreieck)


func _length(q: Dictionary, room: float) -> float:
	var l: Variant = q["len"]
	if l is Vector2:
		return -1.0 if room < (l as Vector2).x else minf(room, rng.randf_range(lerpf((l as Vector2).x, (l as Vector2).y, 0.4), (l as Vector2).y))
	return float(l) if float(l) <= room + 0.001 else -1.0


func _pick(list: Array, room: float) -> Dictionary:
	var sum := 0.0
	var ok: Array = []
	for q: Dictionary in list:
		var need: float = (q["len"] as Vector2).x if q["len"] is Vector2 else float(q["len"])
		if need > room + 0.001 or int(q.get("_n", 0)) >= int(q.get("max", 99)):
			continue
		var g := float(q.get("w", 1.0)) / (1.0 + 0.9 * float(q.get("_n", 0)))
		ok.append([q, g])
		sum += g
	var r := rng.randf() * sum
	for e: Array in ok:
		r -= float(e[1])
		if r <= 0.0:
			return e[0]
	return ok.back()[0] if not ok.is_empty() else {}


## Möbel an die Wände. `must` kommt zuerst (und an die beste Stelle), `run` stellt mehrere gleiche nebeneinander. `opt`: tags (nur diese Wände:
## hinten, seite, schraeg, quer, vorn), share (so viel der freien Wand wird voll, 1 = alles), gap (Lücke zwischen Gruppen), near (Vector2).
func walls_with(list: Array, opt := {}) -> void:
	list = list.map(func(q: Dictionary) -> Dictionary: return q.duplicate())
	for q: Dictionary in list:
		if q.get("must", false):
			if _best(q, opt):
				q["_n"] = 1
			else:
				missing.append(String(q.get("name", "?")))
	var share := float(opt.get("share", 0.92))
	var order := range(walls.size())
	for i in order.size():
		var k := rng.randi_range(i, order.size() - 1)
		var o: int = order[i]
		order[i] = order[k]
		order[k] = o
	for i: int in order:
		if opt.has("tags") and not (opt["tags"] as Array).has(walls[i]["tag"]):
			continue
		_fill(walls[i], list, share, float(opt.get("gap", 0.12)))


func _fill(wl: Dictionary, list: Array, share: float, gap: float) -> void:
	var line: Transform3D = wl["xf"]
	var guard := 0
	var skip: Array = []
	while guard < 14:
		guard += 1
		# der Reihe nach: gewürfeltes Möbel, Platz dafür, so viele nebeneinander, wie die Gruppe will
		var pool := list.filter(func(e: Dictionary) -> bool: return not skip.has(e) and (not e.has("tags") or (e["tags"] as Array).has(wl["tag"])))
		var q := _pick(pool, float(wl["len"]))
		if q.is_empty():
			return
		var need: float = (q["len"] as Vector2).x if q["len"] is Vector2 else float(q["len"])
		var spans := _spans(q, line, 0.0, float(wl["len"])).filter(func(e: Vector2) -> bool: return e.y - e.x >= need - 0.001)
		if spans.is_empty():
			skip.append(q)
			continue
		if rng.randf() > share:
			skip.append(q)
			continue
		var s: Vector2 = spans[rng.randi() % spans.size()]
		var run: Vector2i = q.get("run", Vector2i(1, 1))
		var room := s.y - s.x
		var l := _length(q, room)
		var n := clampi(rng.randi_range(run.x, run.y), 1, maxi(int((room + 0.001) / l), 1))
		n = mini(n, int(q.get("max", 99)) - int(q.get("_n", 0)))
		var rest := room - n * l
		# bündig an ein Ende, nur wenn es allein steht, auch in die Mitte
		var x := s.x
		if rest > 0.02:
			var how := rng.randf()
			if rest < gap * 2.0 + 0.15:
				x += rest * 0.5
			elif how < 0.5:
				x += minf(gap * 0.5, rest)
			elif how < 0.9:
				x += maxf(rest - gap * 0.5, 0.0)
			else:
				x += rest * 0.5
		for k in n:
			place(q, line, x + l * (k + 0.5), l)
			used += l
		q["_n"] = int(q.get("_n", 0)) + n


## Die beste Stelle an irgendeiner Wand für ein Möbel, das da sein muss. `near`: Punkt, zu dem es gehört; sonst eher hinten.
func _best(q: Dictionary, opt := {}) -> bool:
	var best := -INF
	var at := []
	for wl in walls:
		var tags: Array = q.get("tags", opt.get("tags", []))
		if not tags.is_empty() and not tags.has(wl["tag"]):
			continue
		for s in _spans(q, wl["xf"], 0.0, float(wl["len"])):
			var l := _length(q, s.y - s.x)
			if l < 0.0:
				continue
			for x: float in [s.x + l * 0.5, s.y - l * 0.5]:
				var p := (wl["xf"] as Transform3D) * Vector3(x, 0, 0)
				var score := rng.randf() * 1.5 - (s.y - s.x - l) * 0.15
				if q.has("near"):
					score -= Vector2(p.x, p.z).distance_to(q["near"]) * 1.2
				if q.has("far"):
					score += minf(Vector2(p.x, p.z).distance_to(q["far"]), 6.0) * 0.6
				if score > best:
					best = score
					at = [wl["xf"], x, l]
	if at.is_empty():
		return false
	place(q, at[0], at[1], at[2])
	used += float(at[2])
	return true


## Möbel mitten im Raum. `aisle`: Gang ringsum, `yaws`: erlaubte Drehungen, `n`: höchstens so viele, `wall`: 0 = gern in der Mitte, 1 = gern am Rand.
## Gleiche Möbel stellen sich in eine Reihe. Gibt zurück, wie viele stehen.
func islands(list: Array, opt := {}) -> int:
	list = list.map(func(q: Dictionary) -> Dictionary: return q.duplicate())
	var n := int(opt.get("n", 3))
	var done := 0
	var lines: Array = []                          # schon vergebene Lagen: [yaw, x0, z0]
	var guard := 0
	while done < n and guard < n + 6:
		guard += 1
		var q := _pick(list, 99.0)
		if q.is_empty():
			break
		if not _island(q, opt, lines):
			q["_n"] = 999
			continue
		q["_n"] = int(q.get("_n", 0)) + 1
		done += 1
	return done


func _island(q: Dictionary, opt: Dictionary, lines: Array) -> bool:
	var aisle := float(q.get("aisle", opt.get("aisle", AISLE)))
	var ends := float(q.get("ends", aisle))
	var depth := float(q["d"])
	var yaws: Array = q.get("yaws", opt.get("yaws", [0.0, PI * 0.5]))
	var best := -INF
	var at := []
	var near_wall := float(opt.get("wall", 0.0))
	for yaw: float in yaws:
		var along := w if absf(cos(yaw)) > 0.7 else d
		var deep := d if absf(cos(yaw)) > 0.7 else w
		var basis := Basis(Vector3.UP, yaw)
		var z := aisle
		while z + depth + aisle < deep + 0.001:
			var line := Transform3D(basis, basis * Vector3(-along * 0.5, 0, -deep * 0.5 + z))
			var a := free_spans(line, 0.0, along, -aisle, depth + aisle, 0.1, 1.9, [bodies])
			var c := free_spans(line, 0.0, along, 0.0, depth, float(q.get("y", 0.0)), float(q.get("h", 1.5)), [bodies, keep, fronts])
			for s in a:
				for t in c:
					var u := Vector2(maxf(s.x + ends, t.x), minf(s.y - ends, t.y))
					var l := _length(q, u.y - u.x)
					if l < 0.0:
						continue
					for x: float in [u.x + l * 0.5, (u.x + u.y) * 0.5, u.y - l * 0.5]:
						var p := line * Vector3(x, 0, depth * 0.5)
						var score := rng.randf() * 0.9 + clearance(Vector2(p.x, p.z)) * (0.5 - near_wall) * 0.8
						for o: Array in lines:
							if absf(angle_difference(float(o[0]), yaw)) < 0.01:
								score += 0.7
								if absf(float(o[1]) - x) < 0.02:
									score += 1.0
						if score > best:
							best = score
							at = [line, x, l, yaw]
			z += 0.24
	if at.is_empty():
		return false
	var was := fronts.size()
	var one := q.duplicate()
	one["front"] = 0.0
	place(one, at[0], at[1], at[2])
	fronts.resize(was)
	fronts.append([strip(at[0], float(at[1]) - float(at[2]) * 0.5 - ends * 0.7, float(at[1]) + float(at[2]) * 0.5 + ends * 0.7, -aisle * 0.8, depth + aisle * 0.8), 0.0, 1.9])
	lines.append([at[3], at[1], 0.0])
	return true


## Der Punkt mit dem größten Abstand zu allen Wänden (bei einem L-förmigen Laden liegt die Mitte vielleicht draußen).
func _deepest() -> Vector2:
	var best := 0.0
	var at := door + Vector2(0, -1.0)
	var x := -w * 0.5 + 0.4
	while x < w * 0.5:
		var z := -d * 0.5 + 0.4
		while z < d * 0.5:
			var p := Vector2(x, z)
			if Geometry2D.is_point_in_polygon(p, poly) and _wall_gap(p) - p.length() * 0.05 > best:
				best = _wall_gap(p) - p.length() * 0.05
				at = p
			z += 0.4
		x += 0.4
	return at


## Abstand eines Punkts zur nächsten Wand oder zum nächsten Möbel, höchstens 2 m.
func clearance(p: Vector2) -> float:
	var best := 2.0
	for i in poly.size():
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])))
	for q: Array in bodies:
		var pts: PackedVector2Array = q[0]
		for i in pts.size():
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[(i + 1) % pts.size()])))
	return best


## Auslage in den Fenstern, zur Straße gewandt: gezeichnet mit +z zur Straße, Ursprung unter der Fenstermitte an der Innenseite, `len` = freie Breite.
## Höher als `h` (Standard Fensterbank + 40 cm) soll nichts sein, sonst sieht man nicht mehr hinein.
func window(list: Array) -> void:
	list = list.map(func(q: Dictionary) -> Dictionary: return q.duplicate())
	for s: Array in plan["spans"]:
		var line := Transform3D(Basis.IDENTITY, Vector3(float(s[0]), 0, d * 0.5))
		var q := _pick(list, float(s[1]) - float(s[0]))
		if q.is_empty():
			continue
		var depth := float(q["d"])
		var free := free_spans(line, 0.02, float(s[1]) - float(s[0]) - 0.02, -depth, 0.0, 0.0, 1.2, [bodies, keep.filter(func(k: Array) -> bool: return float(k[1]) < 0.01)])
		for f in free:
			var l := _length(q, f.y - f.x)
			if l < 0.0:
				continue
			var x := (f.x + f.y) * 0.5
			bodies.append([strip(line, x - l * 0.5, x + l * 0.5, -depth, 0.0), 0.0, float(q.get("h", 1.0)), String(q.get("name", "fenster"))])
			draw_at(line * Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)), q["draw"], l, bodies.size() - 1)
			q["_n"] = int(q.get("_n", 0)) + 1
			break


## Bilder, Uhren, Schilder an freie Wandstücke: `y` Unterkante und `h` Oberkante gehören ins Möbel. `n`: höchstens so viele.
func hang(list: Array, n := 6, gap := 0.35) -> void:
	list = list.map(func(q: Dictionary) -> Dictionary:
		var c := q.duplicate()
		c["front"] = 0.0
		return c)
	var done := 0
	for i in n * 4:
		if done >= n:
			return
		var q := _pick(list, 99.0)
		if q.is_empty():
			return
		var sites: Array = []
		for wl in walls:
			if q.has("tags") and not (q["tags"] as Array).has(wl["tag"]):
				continue
			for s in free_spans(wl["xf"], 0.06, float(wl["len"]) - 0.06, 0.0, float(q["d"]), float(q.get("y", 1.4)), float(q.get("h", 2.1)), [bodies, keep]):
				if s.y - s.x > float(q["len"]) + 0.04:
					sites.append([wl, s])
		if sites.is_empty():
			q["_n"] = 999
			continue
		var pick: Array = sites[rng.randi() % sites.size()]
		var s: Vector2 = pick[1]
		var l := float(q["len"])
		var room := s.y - s.x - l
		place(q, (pick[0] as Dictionary)["xf"], s.x + l * 0.5 + room * (0.5 if room < 0.8 else rng.randf_range(0.12, 0.88)), l)
		if gap > 0.0:                       # Luft daneben
			var line: Transform3D = (pick[0] as Dictionary)["xf"]
			var inv := line.affine_inverse()
			var at := inv * Vector3((bodies.back()[0] as PackedVector2Array)[0].x, 0, (bodies.back()[0] as PackedVector2Array)[0].y)
			keep.append([strip(line, at.x - gap, at.x + l + gap, 0.0, 0.08), float(q.get("y", 1.4)), float(q.get("h", 2.1))])
		q["_n"] = int(q.get("_n", 0)) + 1
		done += 1


## Lampen: Lichter (`n`, höchstens 4) gleichmäßig verteilt, das Modell `key` auch dazwischen (`more`), jede mindestens 60 cm von der Wand.
func lamps(opt: Dictionary) -> void:
	var n := int(opt.get("n", 3))
	var more := int(opt.get("more", 0))
	var spots_: Array[Vector2] = []
	var cand: Array[Vector2] = []
	var x := -w * 0.5 + 0.6
	while x < w * 0.5 - 0.55:
		var z := -d * 0.5 + 0.6
		while z < d * 0.5 - 0.55:
			var p := Vector2(x, z)
			if Geometry2D.is_point_in_polygon(p, poly) and _wall_gap(p) > 0.55:
				cand.append(p)
			z += 0.4
		x += 0.4
	if cand.is_empty():
		cand.append(door + Vector2(0, -1.5))
	var clear := cand.filter(func(p: Vector2) -> bool: return not veils(p))
	if clear.size() > 3:
		cand.assign(clear)
	var want := mini(n + more, maxi(1, int(area() / float(opt.get("each", 5.0)))))
	# weitest weg von allen bisherigen und von der Wand
	for i in want:
		var best := -INF
		var at := cand[0]
		for p in cand:
			var dist := minf(_wall_gap(p) * 1.25, 1.9)
			for o in spots_:
				dist = minf(dist, p.distance_to(o) * 0.72)
			if dist > best + 0.001:
				best = dist
				at = p
		if i > 0 and best < 0.75:
			break
		spots_.append(at)
	for i in spots_.size():
		var p := spots_[i]
		m.lamp(root, String(opt["key"]), Vector3(p.x, h - float(opt.get("drop", 0.0)), p.y), opt.get("color", Rooms.WARM), float(opt.get("energy", 1.0)) if i < n else 0.0,
				float(opt.get("reach", 5.5)), opt.get("opt", {}), float(opt.get("yaw", 0.0)))


## Teppich auf freien Boden, möglichst auf dem Weg von der Tür zur Theke. Ist nirgends Platz, liegt keiner: nie halb unter einem Möbel.
func rug(tint: Color) -> void:
	var size := ShopModels.size_of("teppich").size
	var want := door + Vector2(0, -1.9)
	if till != null:
		var c := till.xf * Vector3(till.till_x, 0, 1.3)
		want = want.lerp(Vector2(c.x, c.z), 0.5)
	var best := INF
	var at := Vector3.ZERO
	var x := -w * 0.5 + 0.6
	while x < w * 0.5 - 0.5:
		var z := -d * 0.5 + 0.6
		while z < d * 0.5 - 0.5:
			for turn: float in [0.0, PI * 0.5]:
				var p := Vector2(x, z)
				var far := p.distance_to(want) + (0.0 if (turn > 0.0) == (style % 2 == 0) else 0.3)
				if far < best and _bare(rect(p, Vector2(size.x, size.z) * 0.5 + Vector2(0.06, 0.06), turn)):
					best = far
					at = Vector3(x, 0.031, z)
					at_turn = turn
			z += 0.2
		x += 0.2
	if best < 2.6:
		m.put("teppich", at, at_turn, {"tint": tint})


var at_turn := 0.0


## Die größte leere Stelle im Raum: [Mitte, Abstand zum nächsten Möbel oder zur Wand]. Der Weg von der Tür zählt mit, er ist immer frei.
func _hole() -> Array:
	var best := 0.0
	var at := Vector2.ZERO
	var x := -w * 0.5 + 0.4
	while x < w * 0.5 - 0.3:
		var z := -d * 0.5 + 0.4
		while z < d * 0.5 - 0.3:
			var p := Vector2(x, z)
			if Geometry2D.is_point_in_polygon(p, poly):
				var r := minf(_wall_gap(p), p.distance_to(door))
				for o: Array in bodies:
					if r > best and float(o[1]) < 1.0:
						r = minf(r, _gap_to(p, o[0]))
				if r > best:
					best = r
					at = p
			z += 0.25
		x += 0.25
	return [at, best]


static func _gap_to(p: Vector2, q: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(p, q):
		return 0.0
	var best := INF
	for i in q.size():
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, q[i], q[(i + 1) % q.size()])))
	return best


## Liegt dieses Stück Boden ganz frei (kein Möbel, keine Wand)?
func _bare(q: PackedVector2Array) -> bool:
	if not Geometry2D.intersect_polygons(q, rect(door + Vector2(0, -0.42), Vector2(float(plan["door_w"]) * 0.5, 0.4), 0.0)).is_empty():
		return false                          # nicht auf die Fußmatte
	for p in q:
		if not Geometry2D.is_point_in_polygon(p, poly) or _wall_gap(p) < 0.05:
			return false
	for o: Array in bodies:
		if float(o[1]) < 0.3 and not Geometry2D.intersect_polygons(q, o[0]).is_empty():
			return false
	return true


func _wall_gap(p: Vector2) -> float:
	var best := INF
	for i in poly.size():
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])))
	return best


func area() -> float:
	var s := 0.0
	for i in poly.size():
		s += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(s) * 0.5


## Sieht man von hier gerade dorthin (keine Wand dazwischen)?
func sees(a: Vector2, c: Vector2) -> bool:
	for i in poly.size():
		if Geometry2D.segment_intersects_segment(a, c, poly[i], poly[(i + 1) % poly.size()]) != null:
			return false
	return true


# ------------------------------------------------------------------------------------------------ Theke

## Theke mit allem, was dazugehört. `opt`:
##   len Vector2 (kürzeste, längste), front, top, face (theke_<face>), aisle (Gang dahinter), back (Tiefe der Möbel an der Wand dahinter)
##   where: Dictionary Gewicht je Lage: hinten, seite, schraeg, quer (fehlt = 0)
##   cases: [{key, w (Breite), end}] Vitrinen statt Platte im Teil, den die Kasse nicht braucht; share (Anteil)
##   leg: Winkeltheke (true: das offene Ende bekommt einen Schenkel zur Wand, wenn der andere Ausgang breit genug ist)
##   till: Modell der Kasse ("kasse", "kasse_alt", "" = keine), queue: so viel Platz davor (1.0)
## Gibt null, wenn nirgends Platz ist (das meldet die Prüfung).
func counter(opt := {}) -> Counter:
	var lens: Vector2 = opt.get("len", Vector2(1.8, 3.0))
	var back := float(opt.get("back", 0.4))
	var aisle := float(opt.get("aisle", 0.9))
	var queue := float(opt.get("queue", 1.05))
	var where: Dictionary = opt.get("where", {"hinten": 3.0, "seite": 2.0, "schraeg": 0.6, "quer": 0.4})
	var best := -INF
	var hit := []
	for hard in 5:                                   # erst mit allem Komfort, dann enger
		var bk := back if hard < 2 else minf(back, 0.36 if hard == 2 else 0.0)
		var ai := aisle if hard < 1 else 0.8
		var qu := queue if hard < 2 else 0.85
		var least: float = lens.x if hard < 3 else minf(lens.x, 1.35 if hard == 3 else 1.0)
		var out := 0.7 if hard < 4 else 0.86               # Durchgang neben der Theke
		var z := bk + ai
		for wl in walls:
			var pref := float(where.get(wl["tag"], 0.0))
			if wl["tag"] == "vorn" or pref <= 0.0 and hard < 2:
				continue
			var run: Transform3D = wl["xf"]
			var len_ := float(wl["len"])
			var spans := common(free_spans(run, -2.5, len_ + 2.5, z, z + 0.66, 0.0, 2.2, [bodies, keep]), free_spans(run, -2.5, len_ + 2.5, z, z + 0.66 + qu, 0.1, 1.9, [bodies]))
			spans = common(spans, free_spans(run, -2.5, len_ + 2.5, minf(0.3, z), z, 0.0, 2.2, [bodies, keep]))
			for s in spans:
				var room := s.y - s.x
				var l := minf(lens.y, room - out)
				if l < least:
					continue
				l = rng.randf_range(maxf(least, l * 0.78), l)
				for side: float in [-1.0, 0.0, 1.0]:
					var x := s.x + l * 0.5 if side < 0.0 else (s.y - l * 0.5 if side > 0.0 else (s.x + s.y) * 0.5)
					var gap_l := x - l * 0.5 - s.x
					var gap_r := s.y - x - l * 0.5
					if maxf(gap_l, gap_r) < 0.68:
						continue
					var p3 := run * Vector3(x, 0, z + 0.66 + 0.55)
					var p := Vector2(p3.x, p3.z)
					if not Geometry2D.is_point_in_polygon(p, poly):
						continue
					var way := p - door
					var score := pref * 0.9 + rng.randf() * 1.6 + l * 0.35 - hard * 3.0
					score += 2.5 if sees(door + Vector2(0, -0.3), p) else -2.0
					score -= absf(way.length() - 3.2) * 0.18
					if side == 0.0:
						score -= 0.8                    # mitten vor der Wand steht sie selten
					score -= 0.5 * (wl["n"] as Vector2).dot(way.normalized())      # gern zur Tür gewandt
					if score > best:
						var route := _route(p, strip(run, x - l * 0.5, x + l * 0.5, z - 0.07, z + 0.73))
						if route.is_empty():
							continue
						best = score
						hit = [wl, x, l, z, bk, gap_l, gap_r, route, s]
		if not hit.is_empty():
			break
	if hit.is_empty():
		problems.append("keine Theke")
		return null
	var wl: Dictionary = hit[0]
	var line: Transform3D = wl["xf"]
	var c := Counter.new()
	c.L = self
	c.opt = opt
	c.length = hit[2]
	c.back_depth = hit[4]
	c.stand = float(hit[3]) - float(hit[4])
	c.line = line
	c.from = float(hit[1]) - float(hit[2]) * 0.5
	c.xf = line * Transform3D(Basis.IDENTITY, Vector3(hit[1], 0, float(hit[3]) + 0.33))
	c.yaw = c.xf.basis.get_euler().y
	c.gap = Vector2(hit[5], hit[6])
	c.wall_len = float(wl["len"])
	path = hit[7]
	_reserve_path()
	c.set_up()
	till = c
	return c


## Laufweg von der Tür zu einem Punkt: gerade hinein, dann quer (oder gleich hinter der Tür quer und dann hinein). Leer = nicht frei.
func _route(p: Vector2, block: PackedVector2Array) -> Array:
	var a := door + Vector2(0, -0.2)
	var tries: Array = []
	if absf(p.x - a.x) < 0.3:
		tries.append([a, Vector2(a.x, p.y)])
	tries.append([a, Vector2(a.x, p.y), Vector2(p.x, p.y)])
	for z: float in [0.9, 1.3, 1.8, 2.4, 3.0]:
		var zn := d * 0.5 - z
		if zn - p.y > 0.4:
			tries.append([a, Vector2(a.x, zn), Vector2(p.x, zn), p])
			for x: float in [0.0, -0.8, 0.8, -1.6, 1.6]:
				tries.append([a, Vector2(a.x, zn), Vector2(p.x + x, zn), Vector2(p.x + x, p.y), p])
	for t: Array in tries:
		if _open(t, block):
			return t
	return []


func _open(pts: Array, block: PackedVector2Array) -> bool:
	for i in pts.size() - 1:
		for e: Vector2 in [pts[i], pts[i + 1]]:
			if not Geometry2D.is_point_in_polygon(e, poly) and e.y < d * 0.5 - 0.3:
				return false
		var leg := _leg(pts[i], pts[i + 1], 0.41 if i == 0 else 0.4)
		if leg.is_empty():
			continue
		for k in poly.size():
			var a := poly[k]
			var c := poly[(k + 1) % poly.size()]
			if a.y > d * 0.5 - 0.08 and c.y > d * 0.5 - 0.08:      # die Front steht manchmal ein paar Zentimeter schief
				continue
			for j in 4:
				if Geometry2D.segment_intersects_segment(a, c, leg[j], leg[(j + 1) % 4]) != null:
					return false
		if not Geometry2D.intersect_polygons(block, leg).is_empty():
			return false
		for q: Array in bodies:
			if float(q[1]) < 1.9 and not Geometry2D.intersect_polygons(q[0], leg).is_empty():
				return false
	return true


static func _leg(a: Vector2, c: Vector2, half: float) -> PackedVector2Array:
	if a.distance_to(c) < 0.02:
		return PackedVector2Array()
	var dir := (c - a).normalized()
	var out := rect((a + c) * 0.5, Vector2(half, a.distance_to(c) * 0.5 + half * 0.6), atan2(dir.x, dir.y))
	return out


func _reserve_path() -> void:
	for i in path.size() - 1:
		var leg := _leg(path[i], path[i + 1], LANE)
		if not leg.is_empty():
			keep.append([leg, 0.0, 1.95])


class Counter:
	extends RefCounted
	## Eine aufgestellte Theke. Thekenkoordinaten: Mitte auf dem Boden, +z zu den Kunden; die Kasse steht bei `till_x`, der Mitarbeiter bei `clerk_x`.
	var L: RoomLayout
	var opt := {}
	var length := 2.4
	var back_depth := 0.4                    # Möbel an der Wand dahinter
	var stand := 0.9                         # Gang dahinter
	var line := Transform3D.IDENTITY         # Linie der Wand dahinter
	var from := 0.0                          # Anfang der Theke auf der Linie
	var xf := Transform3D.IDENTITY           # Thekenkoordinaten → Raum
	var yaw := 0.0
	var gap := Vector2.ZERO                  # Lücke links und rechts
	var wall_len := 0.0
	var till_x := 0.0
	var clerk_x := 0.0
	var card := 1.0                          # Seite des Kartengeräts, der Mitarbeiter steht auf der anderen
	var free: Array[Vector2] = []            # freie Stücke der Platte
	var cases: Array = []                    # [x, Breite, Modell] der Vitrinen

	func set_up() -> void:
		var r := L.rng
		var has_till: bool = String(opt.get("till", "kasse")) != ""
		# Kasse: irgendwo zwischen den Enden, eher zum Ausgang des Mitarbeiters oder zur Tür hin, nie ganz am Rand
		card = 1.0 if r.randf() < 0.5 else -1.0
		var lo := -length * 0.5 + (0.86 if card > 0.0 else 0.5)
		var hi := length * 0.5 - (0.5 if card > 0.0 else 0.86)
		if hi < lo:
			lo = (lo + hi) * 0.5
			hi = lo
		till_x = [lo, hi, lerpf(lo, hi, r.randf()), lerpf(lo, hi, r.randf_range(0.15, 0.85))][r.randi() % 4]
		if not opt.get("cases", []).is_empty():
			till_x = [lo, hi][r.randi() % 2]
		clerk_x = till_x - card * 0.52
		var res := Vector2(minf(till_x - 0.27, minf(clerk_x - 0.24, till_x + card * 0.46)), maxf(till_x + 0.27, maxf(clerk_x + 0.24, till_x + card * 0.46)))
		if not has_till:
			res = Vector2(till_x, till_x)
		_plates(res)
		free = [Vector2(-length * 0.5 + 0.03, res.x), Vector2(res.y, length * 0.5 - 0.03)]
		for c: Array in cases:
			var cut: Array[Vector2] = []
			for f in free:
				for s: Vector2 in [Vector2(f.x, minf(f.y, float(c[0]) - float(c[1]) * 0.5)), Vector2(maxf(f.x, float(c[0]) + float(c[1]) * 0.5), f.y)]:
					if s.y - s.x > 0.06:
						cut.append(s)
			free = cut
		if has_till:
			L.m.push(xf.origin, yaw)
			L.m.put(String(opt.get("till", "kasse")), Vector3(till_x, L.TOP, 0.0))
			L.m.put("kartengeraet", Vector3(till_x + card * 0.34, L.TOP, 0.16), 0.15 * card)
			L.m.pop()
		# Körper, Platz dahinter und davor
		L.bodies.append([RoomLayout.strip(xf, -length * 0.5, length * 0.5, -0.33, 0.33), 0.0, 1.35, "theke"])
		L.keep.append([RoomLayout.strip(xf, -length * 0.5 - gap_open(-1.0), length * 0.5 + gap_open(1.0), -0.33 - stand, -0.33), 0.0, 2.2])
		for side: float in [-1.0, 1.0]:                   # hier kommt der Mitarbeiter heraus
			if gap_open(side) > 0.0:
				var x := side * (length * 0.5 + gap_open(side) * 0.5)
				L.keep.append([RoomLayout.strip(xf, x - gap_open(side) * 0.5, x + gap_open(side) * 0.5, -0.4, 0.75), 0.0, 2.2])
		L.fronts.append([RoomLayout.strip(xf, -length * 0.5, length * 0.5, 0.33, 0.33 + 0.95), 0.0, 1.9])
		if bool(opt.get("leg", false)):
			_leg_piece()

	## So breit bleibt der Ausgang auf dieser Seite (0 = zu).
	func gap_open(side: float) -> float:
		var g := gap.x if side < 0.0 else gap.y
		return minf(g, 0.8) if g >= 0.6 else 0.0

	func _plates(res: Vector2) -> void:
		var face := String(opt.get("face", "holz"))
		var top := String(opt.get("top", "stein"))
		var tint: Color = opt.get("front", Color(0.45, 0.3, 0.2))
		var list: Array = opt.get("cases", [])
		L.m.push(xf.origin, yaw)
		L.b.push(xf.origin, yaw)
		var plates: Array[Vector2] = [Vector2(-length * 0.5, length * 0.5)]
		if not list.is_empty():
			# Vitrinen von dem Ende her, an dem die Kasse nicht steht
			var side := -1.0 if till_x > 0.0 else 1.0
			var room := (res.x + length * 0.5) if side < 0.0 else (length * 0.5 - res.y)
			var most := room if float(opt.get("share", 1.0)) >= 1.0 else room * float(opt.get("share", 1.0))
			var q: Dictionary = list[L.rng.randi() % list.size()]
			var one := float(q.get("w", 1.0))
			var n := int((most + 0.02) / one)
			var x := side * length * 0.5
			for i in n:
				var key: String = (q["keys"] as Array)[i % (q["keys"] as Array).size()]
				var cx := x - side * one * (i + 0.5)
				cases.append([cx, one, key])
				L.m.put(key, Vector3(cx, 0, float(q.get("z", 0.0))), 0.0, {"solid": true}.merged(q.get("opt", {})))
				if q.has("draw"):
					(q["draw"] as Callable).call(L, cx, key)
			if n > 0:
				if q.has("end"):
					L.m.put(String(q["end"]), Vector3(x, 0, float(q.get("z", 0.0))), 0.0 if side > 0.0 else PI, {"shadow": false})
					L.m.put(String(q["end"]), Vector3(x - side * one * n, 0, float(q.get("z", 0.0))), 0.0 if side < 0.0 else PI, {"shadow": false})
				plates = [Vector2(x - side * one * n, -side * length * 0.5)]
				if plates[0].x > plates[0].y:
					plates = [Vector2(plates[0].y, plates[0].x)]
		for s in plates:
			var l := s.y - s.x
			if l < 0.1:
				continue
			var n := maxi(int(round(l)), 1)
			var k := l / float(n)
			for i in n:
				var at := Vector3(s.x + (float(i) + 0.5) * k, 0, 0)
				L.m.put("theke_" + face, at, 0.0, {"tint": tint, "scale": Vector3(k, 1, 1)})
				L.m.put("platte_" + top, at, 0.0, {"scale": Vector3(k, 1, 1)})
			for e: float in [s.x, s.y]:
				if absf(absf(e) - length * 0.5) < 0.01 and (gap.x if e < 0.0 else gap.y) > 0.05:
					L.m.put("theke_ende", Vector3(e, 0, 0), 0.0 if e > 0.0 else PI, {"tint": tint, "shadow": false})
		L.b.solid(Vector3(length + 0.02, L.TOP, 0.66), Vector3(0, L.TOP * 0.5, 0))
		L.b.pop()
		L.m.pop()

	## Schenkel zur Wand: macht aus der geraden eine Winkeltheke.
	func _leg_piece() -> void:
		var side := 1.0 if gap.y > gap.x else -1.0
		if gap_open(-side) < 0.68 or (gap.x if side < 0.0 else gap.y) < 1.4:
			return
		var deep := stand + back_depth - 0.02
		var tint: Color = opt.get("front", Color(0.45, 0.3, 0.2))
		var x := side * (length * 0.5 - 0.33)
		var n := maxi(int(round(deep)), 1)
		var k := deep / float(n)
		L.m.push(xf * Vector3(x, 0, -0.33 - deep * 0.5), yaw + side * PI * 0.5)
		for i in n:
			var cx := (float(i) + 0.5) * k - deep * 0.5
			L.m.put("theke_" + String(opt.get("face", "holz")), Vector3(cx, 0, 0), 0.0, {"tint": tint, "scale": Vector3(k, 1, 1)})
			L.m.put("platte_" + String(opt.get("top", "stein")), Vector3(cx, 0, 0), 0.0, {"scale": Vector3(k, 1, 1)})
		L.m.pop()
		L.b.push(xf * Vector3(x, 0, -0.33 - deep * 0.5), yaw)
		L.b.solid(Vector3(0.66, L.TOP, deep), Vector3(0, L.TOP * 0.5, 0))
		L.b.pop()
		L.bodies.append([RoomLayout.strip(xf, minf(x - 0.33, x + 0.33), maxf(x - 0.33, x + 0.33), -0.33 - deep, -0.33), 0.0, 1.35, "theke"])
		opt["leg_side"] = side

	## Dinge auf die Platte: [{key oder draw, w (Breite), z, yaw, opt, max, d}] der Reihe nach auf die freien Stücke, solange Platz ist. `n`: höchstens so viele.
	func items(list: Array, n := 99) -> void:
		var done := 0
		for q: Dictionary in list:
			if done >= n:
				return
			var size := ShopModels.size_of(String(q.get("key", ""))).size
			var wide := float(q.get("w", maxf(size.x, 0.05)))
			for i in free.size():
				if free[i].y - free[i].x < wide + 0.05:
					continue
				# von außen nach innen: Das Hohe steht am Ende der Theke, die Mitte bleibt frei
				var left := free[i].x + free[i].y < 2.0 * till_x
				var x := free[i].x + 0.03 + wide * 0.5 if left else free[i].y - 0.03 - wide * 0.5
				free[i] = Vector2(free[i].x + wide + 0.05, free[i].y) if left else Vector2(free[i].x, free[i].y - wide - 0.05)
				var at := Vector3(x, L.TOP, float(q.get("z", 0.0)))
				if q.has("draw"):
					L.draw_at(xf * Transform3D(Basis.IDENTITY, at), q["draw"], wide)
				else:
					L.m.push(xf.origin, yaw)
					L.m.put(q["key"], at, float(q.get("yaw", 0.0)) + L.rng.randf_range(-0.08, 0.08), q.get("opt", {}))
					L.m.pop()
				done += 1
				break

	## Möbel an der Wand hinter der Theke (Tiefe höchstens `back_depth`). `list` wie bei `walls_with`; das erste mit `mid` hängt mittig.
	func back(list: Array, share := 1.0) -> void:
		var lo := maxf(from - gap_open(-1.0) * 0.0, 0.0)
		var hi := minf(from + length, wall_len)
		list = list.map(func(q: Dictionary) -> Dictionary:
			var c := q.duplicate()
			c["front"] = 0.0
			return c).filter(func(q: Dictionary) -> bool: return q.get("must", false) or float(q["d"]) <= maxf(back_depth, back_depth + stand - 0.74) + 0.01 or float(q.get("y", 0.0)) > 1.8)      # der Gang bleibt frei
		for q: Dictionary in list:
			if q.get("must", false):
				var spans := L.free_spans(line, lo, hi, 0.0, float(q["d"]), float(q.get("y", 0.0)), float(q.get("h", 2.1)), [L.bodies, _still()])
				var best := Vector2.ZERO
				for s in spans:
					if s.y - s.x > best.y - best.x:
						best = s
				var l := L._length(q, best.y - best.x)
				if l > 0.0:
					var x := (best.x + best.y) * 0.5 if q.get("mid", false) or best.y - best.x - l < 0.5 else (best.x + l * 0.5 if L.rng.randf() < 0.5 else best.y - l * 0.5)
					L.place(q, line, x, l)
					q["_n"] = 1
				else:
					L.missing.append(String(q.get("name", "hinten")))
		for i in 12:
			if L.rng.randf() > share:
				return
			var any := false
			for t in 4:
				var q := L._pick(list, hi - lo)
				if q.is_empty():
					return
				var need: float = (q["len"] as Vector2).x if q["len"] is Vector2 else float(q["len"])
				var spans := L.free_spans(line, lo, hi, 0.0, float(q["d"]), float(q.get("y", 0.0)), float(q.get("h", 2.1)), [L.bodies, _still()]).filter(func(e: Vector2) -> bool: return e.y - e.x >= need - 0.001)
				if spans.is_empty():
					continue
				var s: Vector2 = spans[0]
				var l := L._length(q, s.y - s.x)
				var rest := s.y - s.x - l
				L.place(q, line, s.x + l * 0.5 + (rest * 0.5 if rest < 0.3 else 0.0), l)
				q["_n"] = int(q.get("_n", 0)) + 1
				any = true
				break
			if not any:
				return

	func _still() -> Array:
		return L.keep.slice(0, 1 + (L.plan.get("lintels", []) as Array).size())

	func spot_root(x: float, z: float, y := 0.0) -> Vector3:
		return xf * Vector3(x, y, z)

	## Große Leuchttafel über der Theke: Schild und Lampen weichen ihr aus.
	func screen(key: String, z: float, put_opt := {}) -> void:
		var half := ShopModels.size_of(key).size.x * 0.5 * float(put_opt.get("scale", 1.0)) + 0.1
		L.m.push(xf.origin, yaw)
		L.m.put(key, Vector3(0, L.h - 0.62, z), 0.0, put_opt)
		L.m.pop()
		var pts := PackedVector2Array()
		for q: Vector2 in [Vector2(-half, z), Vector2(half, z), Vector2(half, -3.5), Vector2(-half, -3.5)]:
			var at := xf * Vector3(q.x, 0, q.y)
			pts.append(Vector2(at.x, at.z))
		L.screened = [pts, L.h - 1.2, L.h]

	## Lampen über der Theke: `n` Stück, eine davon mit Licht.
	func lamps(key: String, n := 2, color := Color(1.0, 0.78, 0.5), energy := 1.1, reach := 4.0, lamp_opt := {}, z := 0.05, drop := 0.0) -> void:
		if not L.screened.is_empty():                      # vor der Leuchttafel hinge jede Lampe im Bild: nur ihr Schein
			RoomKit.lamp(L.root, xf * Vector3(0, L.h - 0.75, 0.1), color, energy, reach)
			return
		L.m.push(xf.origin, yaw)
		for i in n:
			var x := (float(i) - float(n - 1) * 0.5) * (length - 0.5) / maxf(float(n) - 1.0, 1.0)      # außen, damit sie das Schild in der Mitte nicht verdecken
			var p := xf * Vector3(x, 0, z)
			if i == n / 2 and L.veils(Vector2(p.x, p.z)):       # die Hauptlampe rückt zur Seite, bis der Name des Ladens frei ist
				for k in range(1, 40):
					var side := x + (0.1 if k % 2 == 1 else -0.1) * float((k + 1) / 2)
					var q := xf * Vector3(side, 0, z)
					if absf(side) < length * 0.5 - 0.2 and L._wall_gap(Vector2(q.x, q.z)) > 0.3 and not L.veils(Vector2(q.x, q.z)):
						x = side
						p = q
						break
				if L.veils(Vector2(p.x, p.z)):                      # nirgends Platz: nur ihr Schein
					RoomKit.lamp(L.root, Vector3(p.x, L.h - 0.75, p.z), color, energy, reach)
					continue
			if L._wall_gap(Vector2(p.x, p.z)) < 0.22 or L.veils(Vector2(p.x, p.z)):
				continue
			L.m.lamp(L.root, key, Vector3(x, L.h - drop, z), color, energy if i == n / 2 else 0.0, reach, lamp_opt)
		L.m.pop()


# ------------------------------------------------------------------------------------------------ Abschluss

## Begehbare Zellen (CELL m) ab der Tür: Vector2i -> true. Ein Mensch ist hier 48 cm breit.
func walk() -> Dictionary:
	if not _grid.is_empty():
		return _grid
	var nx := int(ceil(w / CELL))
	var nz := int(ceil(d / CELL))
	var solid := {}
	var body := 0.24
	for q: Array in bodies:
		if float(q[1]) > 1.7 or float(q[2]) < 0.12:
			continue
		var pts: PackedVector2Array = q[0]
		var box := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			box = box.expand(p)
		box = box.grow(body)
		var grown: Array = Geometry2D.offset_polygon(pts, body - 0.02, Geometry2D.JOIN_MITER)
		for x in range(maxi(int((box.position.x + w * 0.5) / CELL), 0), mini(int((box.end.x + w * 0.5) / CELL) + 1, nx)):
			for z in range(maxi(int((box.position.y + d * 0.5) / CELL), 0), mini(int((box.end.y + d * 0.5) / CELL) + 1, nz)):
				var p := cell_mid(Vector2i(x, z))
				if box.has_point(p) and (grown.is_empty() or Geometry2D.is_point_in_polygon(p, grown[0])):
					solid[Vector2i(x, z)] = true
	var start := cell_of(door + Vector2(0, -0.4))
	var todo: Array[Vector2i] = [start]
	_grid[start] = true
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for s: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + s
			if n.x < 0 or n.y < 0 or n.x >= nx or n.y >= nz or _grid.has(n) or solid.has(n):
				continue
			var p := cell_mid(n)
			if not Geometry2D.is_point_in_polygon(p, poly) or _wall_gap(p) < 0.2 and absf(p.x - door.x) + (d * 0.5 - p.y) > 0.7:
				continue
			_grid[n] = true
			todo.append(n)
	return _grid


func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor((p.x + w * 0.5) / CELL)), int(floor((p.y + d * 0.5) / CELL)))


func cell_mid(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * CELL - w * 0.5, (c.y + 0.5) * CELL - d * 0.5)


## Kommt man bis auf `near` m an diese Stelle?
func reach_to(p: Vector2, near := 0.3) -> bool:
	var g := walk()
	var c := cell_of(p)
	var n := int(ceil(near / CELL))
	for x in range(-n, n + 1):
		for z in range(-n, n + 1):
			if g.has(c + Vector2i(x, z)) and cell_mid(c + Vector2i(x, z)).distance_to(p) <= near + 0.02:
				return true
	return false


## Hängt alles in den Raum und gibt die Beschreibung für `ShopSystem` zurück. Fächer und Plätze, an die niemand herankommt, fallen weg.
func finish() -> Dictionary:
	var ok: Array = []
	for s: Dictionary in stations:
		var p: Vector3 = s["pos"]
		var f := Vector2(p.x, p.z) + Vector2(sin(float(s["yaw"])), cos(float(s["yaw"]))) * 0.55
		if reach_to(f, 0.42):
			ok.append(s)
		else:
			problems.append("Fach unerreichbar")
	stations = ok
	var good: Array = []
	for s: Dictionary in spots:
		var p: Vector3 = s["pos"]
		var chair: bool = String(s.get("act", "")) == "chair"
		if not reach_to(Vector2(p.x, p.z), 0.75 if chair else 0.24):
			problems.append("Platz unerreichbar")
			continue
		var clash := false
		for o: Dictionary in good:
			clash = clash or (o["pos"] as Vector3).distance_to(p) < 0.55
		if not clash and (chair or Vector2(p.x, p.z).distance_to(door) > 1.3):
			good.append(s)
	spots = good
	m.commit(root)
	b.commit(root)
	var out := {"w": w, "d": d, "h": h, "stations": stations, "spots": spots, "layout": true, "middle": _deepest()}
	if till != null:
		out["counter"] = till.xf * Vector3(till.till_x, TOP, 0.0)
		out["clerk"] = till.xf * Vector3(till.clerk_x, 0.0, -0.75)
		out["clerk_yaw"] = wrapf(till.yaw + PI, -PI, PI)        # wie bisher: PI = Blick zur Straße, siehe Pedestrian.face
		out["counter_yaw"] = till.yaw
		out["counter_len"] = till.length
		out["counter_xf"] = till.xf
		if not reach_to(Vector2(out["clerk"].x, out["clerk"].z), 0.3):
			problems.append("Mitarbeiter kommt nicht heraus")
		var c := till.xf * Vector3(till.till_x, 0, 0.95)
		if not reach_to(Vector2(c.x, c.z), 0.3):
			problems.append("Kasse unerreichbar")
		if not sees(door + Vector2(0, -0.4), Vector2(c.x, c.z)):
			problems.append("Theke von der Tür nicht zu sehen")
	out.merge(extra, true)
	out["problems"] = problems
	out["missing"] = missing
	if ShopModels.protocol != null:                      # nur für den Prüfstand (tools/shop_lab.gd)
		out["bodies"] = bodies
		out["path"] = path
		out["used"] = used
		out["hole"] = _hole()
		var sum := 0.0
		for wl in walls:
			sum += float(wl["len"]) if wl["tag"] != "vorn" else 0.0
		out["wall_len"] = sum
	return out
