class_name RoomPlan
extends RefCounted
## Läden ohne Ladebild (Auftrag 62, Teil B, docs/laeden.md): Welche Läden ihren Raum wirklich im Haus haben, und wo er liegt. Die Daten
## macht tools/build_shop_rooms.py (data/shop_rooms.json). Startparameter `-- --laeden=alt` bringt überall die alte Art zurück (Taste E,
## Schwarzbild, Raum weit draußen). Mit den alten Häusern (`--fassaden=alt`) gibt es keine Öffnung in der Wand, dann gilt auch die alte Art.
##
## Raumkoordinaten: Mitte 0/0, +z zur Straße, +x rechts von der Straße aus gesehen, y = 0 der Boden.

const FILE := "res://data/shop_rooms.json"
const BODY_TOP := 0.25                    # so viel höher als die Decke ist das Haus für den Raum ausgespart

static var old_way := OS.get_cmdline_user_args().has("--laeden=alt")          # überall Taste E (auch die Prüfungen der alten Art setzen das)
static var holes := true                   # stehen gerade die neuen Häuser (mit Öffnungen)? Setzt `Fassaden`; hier bewusst ohne dessen Namen,
										   # sonst hinge RoomKit an der ganzen Welt und kein Prüfskript könnte Räume bauen
static var wall := 0.2                     # Dicke der Vorderwand
static var side := 0.1                     # Dicke der übrigen Wände
static var _plans := {}
static var _read := false


static func on() -> bool:
	return not old_way and holes and not all().is_empty()


static func all() -> Dictionary:
	if not _read:
		_read = true
		if FileAccess.file_exists(FILE):
			var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
			wall = float(d["wall"])
			side = float(d["side"])
			for r: Dictionary in d["rooms"]:
				_plans[String(r["id"])] = r
	return _plans


static func of(id: String) -> Dictionary:
	return all().get(id, {})


static func xf(plan: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(plan["yaw"])), Vector3(float(plan["x"]), float(plan["y"]), float(plan["z"])))


## Tür auf Raumhöhe in Raumkoordinaten, `out` Meter vor (+) oder hinter der Innenseite der Vorderwand.
static func door(plan: Dictionary, out := 0.0) -> Vector3:
	return Vector3(float(plan["door_x"]), 0.0, float(plan["d"]) * 0.5 + out)


## Wo im Raum gegangen wird (`lane_x`: so weit ist der Querweg frei, gemessen von tools/plan_shops.gd --eintragen): von vor der Tür gerade hinein, dann quer vor die Theke (die Räume halten diesen Weg frei). Rechtecke in
## Raumkoordinaten (x, z), die sich an ganzen Kanten berühren.
const NAV_OUT := 0.75
const NAV_HALF := 0.45


static func nav_rects(plan: Dictionary) -> Array[Rect2]:
	var dx := float(plan["door_x"])
	var top := float(plan["d"]) * 0.5 + NAV_OUT
	var lane := float(plan["lane_z"])
	var hx := float(plan["w"]) * 0.5 - 0.45
	var out: Array[Rect2] = []
	out.append(Rect2(dx - NAV_HALF, lane + NAV_HALF, 2.0 * NAV_HALF, top - lane - NAV_HALF))
	out.append(Rect2(dx - NAV_HALF, lane - NAV_HALF, 2.0 * NAV_HALF, 2.0 * NAV_HALF))
	var lane_x: Array = plan.get("lane_x", [-NAV_HALF, NAV_HALF])
	var left := maxf(-hx, minf(float(lane_x[0]), dx - NAV_HALF))
	var right := minf(hx, maxf(float(lane_x[1]), dx + NAV_HALF))
	if left < dx - NAV_HALF - 0.1:
		out.append(Rect2(left, lane - NAV_HALF, dx - NAV_HALF - left, 2.0 * NAV_HALF))
	if right > dx + NAV_HALF + 0.1:
		out.append(Rect2(dx + NAV_HALF, lane - NAV_HALF, right - dx - NAV_HALF, 2.0 * NAV_HALF))
	return out


## In welchem Raum liegt dieser Weltpunkt? Leer = in keinem.
static func at(p: Vector3) -> String:
	for id: String in all():
		var plan: Dictionary = _plans[id]
		if absf(p.x - float(plan["x"])) > 12.0 or absf(p.z - float(plan["z"])) > 12.0:
			continue
		var q := xf(plan).affine_inverse() * p
		if absf(q.x) < float(plan["w"]) * 0.5 and absf(q.z) < float(plan["d"]) * 0.5 and q.y > -1.0 and q.y < float(plan["h"]):
			return id
	return ""


## Umriss des Raums samt Wänden (Godot-Ebene x, z); `front` Meter über die Hauswand hinaus.
static func outline(plan: Dictionary, front := 0.0) -> PackedVector2Array:
	var hx := float(plan["w"]) * 0.5 + side
	var hz := float(plan["d"]) * 0.5
	var t := xf(plan)
	var out := PackedVector2Array()
	for c: Vector2 in [Vector2(-hx, -hz - side), Vector2(hx, -hz - side), Vector2(hx, hz + wall + front), Vector2(-hx, hz + wall + front)]:
		var p := t * Vector3(c.x, 0.0, c.y)
		out.append(Vector2(p.x, p.z))
	return out


## Pläne, deren Raum in diesem Grundriss (flache Liste x, y … in Datenkoordinaten) liegt.
static func in_ring(ring: Array) -> Array:
	var out := []
	if old_way:
		return out
	if ring.is_empty():
		return out
	var pts := PackedVector2Array()
	for id: String in all():
		var plan: Dictionary = _plans[id]
		if absf(float(ring[0]) - float(plan["x"])) > 80.0 or absf(-float(ring[1]) - float(plan["z"])) > 80.0:
			continue
		if pts.is_empty():
			for i in range(0, ring.size(), 2):
				pts.append(Vector2(ring[i], -float(ring[i + 1])))
		if Geometry2D.is_point_in_polygon(Vector2(float(plan["x"]), float(plan["z"])), pts):
			out.append(plan)
	return out


## Schneidet die Räume aus dem Grundriss: [Ringe unten (ohne Raum), Oberkante der Aussparung]. Ringe wieder als flache Listen.
static func cut(ring: Array, plans: Array) -> Array:
	var polys: Array = [PackedVector2Array()]
	for i in range(0, ring.size(), 2):
		(polys[0] as PackedVector2Array).append(Vector2(ring[i], -float(ring[i + 1])))
	var top := 0.0
	for plan: Dictionary in plans:
		top = maxf(top, float(plan["y"]) + float(plan["h"]) + BODY_TOP)
		var next: Array = []
		for p: PackedVector2Array in polys:
			next.append_array(Geometry2D.clip_polygons(p, outline(plan, 1.0)))
		polys = next
	var rings := []
	for p: PackedVector2Array in polys:
		var flat := []
		for q in p:
			flat.append(q.x)
			flat.append(-q.y)
		rings.append(flat)
	return [rings, top]
