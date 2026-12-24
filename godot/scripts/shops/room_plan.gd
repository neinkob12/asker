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
static var _cells := {}                    # Vector2i (Feld von CELL_M m) -> Pläne: fast jedes Haus der Stadt fragt nach seinen Läden

const CELL_M := 40.0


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
				for k: String in ["poly", "outer"]:            # als Felder: So muss sie niemand mehr umrechnen
					var pts := PackedVector2Array()
					for q: Array in r[k]:
						pts.append(Vector2(q[0], q[1]))
					r[k + "2"] = pts
				var cell := Vector2i(int(floor(float(r["x"]) / CELL_M)), int(floor(float(r["z"]) / CELL_M)))
				if not _cells.has(cell):
					_cells[cell] = []
				(_cells[cell] as Array).append(r)
	return _plans


static func of(id: String) -> Dictionary:
	return all().get(id, {})


static func xf(plan: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(plan["yaw"])), Vector3(float(plan["x"]), float(plan["y"]), float(plan["z"])))


## Tür auf Raumhöhe in Raumkoordinaten, `out` Meter vor (+) oder hinter der Innenseite der Vorderwand.
static func door(plan: Dictionary, out := 0.0) -> Vector3:
	return Vector3(float(plan["door_x"]), 0.0, float(plan["d"]) * 0.5 + out)


## Wo im Raum gegangen wird: Rechtecke (x, z) von vor der Tür bis vor die Theke, die sich an ganzen Kanten berühren. Der Raum hält diesen Weg frei
## (`RoomLayout.path`), eingetragen hat ihn tools/plan_shops.gd --eintragen (`nav`).
const NAV_OUT := 0.75
const NAV_HALF := 0.4


static func nav_rects(plan: Dictionary) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r: Array in plan.get("nav", []):
		out.append(Rect2(r[0], r[1], r[2], r[3]))
	if out.is_empty():
		var top := float(plan["d"]) * 0.5
		out.append(Rect2(float(plan["door_x"]) - NAV_HALF, top - 1.5, 2.0 * NAV_HALF, 1.5 + NAV_OUT))
	return out


## Das Ende des Wegs: der Platz vor der Kasse (Raumkoordinaten).
static func way_end(plan: Dictionary) -> Vector3:
	var from := Vector2(float(plan["door_x"]), float(plan["d"]) * 0.5)
	var best := Vector2(from.x, from.y - 1.0)
	for r in nav_rects(plan):
		if r.get_center().distance_to(from) > best.distance_to(from) and r.get_center().y < from.y:
			best = r.get_center()
	return Vector3(best.x, 0.0, best.y)


## Ein Punkt, der sicher drin ist: gleich hinter der Tür (die Raummitte liegt bei einem L-förmigen Laden vielleicht im Nachbarhaus).
static func inside(plan: Dictionary) -> Vector2:
	var p := xf(plan) * door(plan, -0.5)
	return Vector2(p.x, p.z)


## Liegt dieser Punkt (Raumkoordinaten) im Grundriss? `slack` = so weit darf er außerhalb liegen.
static func contains(plan: Dictionary, x: float, z: float, slack := 0.0) -> bool:
	var p := Vector2(x, z)
	var pts: PackedVector2Array = plan["poly2"]
	if Geometry2D.is_point_in_polygon(p, pts):
		return true
	if slack <= 0.0:
		return false
	for i in pts.size():
		if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[(i + 1) % pts.size()])) < slack * slack:
			return true
	return false


## In welchem Raum liegt dieser Weltpunkt? Leer = in keinem.
static func at(p: Vector3) -> String:
	for id: String in all():
		var plan: Dictionary = _plans[id]
		if absf(p.x - float(plan["x"])) > 12.0 or absf(p.z - float(plan["z"])) > 12.0:
			continue
		var q := xf(plan).affine_inverse() * p
		if q.y > -1.0 and q.y < float(plan["h"]) and contains(plan, q.x, q.z):
			return id
	return ""


## Umriss des Raums samt Wänden (Godot-Ebene x, z); `front` Meter über die Hauswand hinaus.
static func outline(plan: Dictionary, front := 0.0) -> PackedVector2Array:
	var pts: PackedVector2Array = plan["outer2"]
	if front > 0.0:
		var z := float(plan["d"]) * 0.5 + wall
		var f: Array = plan["front"]
		var ahead := PackedVector2Array([Vector2(float(f[0]) - side, z - 0.05), Vector2(float(f[1]) + side, z - 0.05), Vector2(float(f[1]) + side, z + front), Vector2(float(f[0]) - side, z + front)])
		var joined := Geometry2D.merge_polygons(pts, ahead)
		if joined.size() == 1:
			pts = joined[0]
	var t := xf(plan)
	var out := PackedVector2Array()
	for c in pts:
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
	all()
	var pts := PackedVector2Array()
	var cell := Vector2i(int(floor(float(ring[0]) / CELL_M)), int(floor(-float(ring[1]) / CELL_M)))
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			for plan: Dictionary in _cells.get(cell + Vector2i(dx, dz), []):
				if pts.is_empty():
					for i in range(0, ring.size(), 2):
						pts.append(Vector2(ring[i], -float(ring[i + 1])))
				if Geometry2D.is_point_in_polygon(inside(plan), pts):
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
