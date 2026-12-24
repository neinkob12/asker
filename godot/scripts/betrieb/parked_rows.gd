extends RefCounted
## Geparkte Autos für den Stadtbetrieb (Auftrag 69): Reihen finden, einzelne umkehrbar aus dem Bild nehmen (Baustelle, Abschleppen, Ausparken) und
## wieder hinstellen. Das Bild ist eine Stelle in den MultiMeshes (`WorldBuilder._add_parked_cars`), der Körper wandert solange weit nach unten.

const DOWN := Vector3(0, -400.0, 0)
const AWAY := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0, -50, 0))

const CELL := 16.0
const GAP := 8.2                         # m: weiter auseinander ist es keine Reihe mehr

static var _world := 0
static var _count := 0
static var _cells := {}
static var _next := {}                   # Instanz-ID -> das Auto davor
static var _held := {}                   # Instanz-ID des Körpers -> {body, xf, world}


static func usable(b: Variant) -> bool:
	return is_instance_valid(b) and b is Node3D and (b as Node).has_meta("parked_car") and not (b as Node).is_queued_for_deletion() and not (b as Node).has_meta("betrieb")


static func hold_out(world: Node, body: StaticBody3D) -> void:
	if _held.has(body.get_instance_id()):
		return
	_held[body.get_instance_id()] = {"body": body, "xf": body.global_transform, "world": world}
	body.set_meta("betrieb", true)
	(world.parked as Array).erase(body)
	draw(body, AWAY)
	body.global_position += DOWN


static func put_back(body: Variant, at: Variant = null) -> void:
	if not is_instance_valid(body) or not _held.has((body as Object).get_instance_id()):
		return
	var h: Dictionary = _held[(body as Object).get_instance_id()]
	_held.erase((body as Object).get_instance_id())
	var b := body as StaticBody3D
	b.remove_meta("betrieb")
	b.global_transform = at if at is Transform3D else h["xf"]
	draw(b, b.global_transform)
	if is_instance_valid(h["world"]):
		(h["world"].parked as Array).append(b)


static func home(body: StaticBody3D) -> Transform3D:
	return _held[body.get_instance_id()]["xf"] if _held.has(body.get_instance_id()) else body.global_transform


static func draw(body: Node3D, at: Transform3D) -> void:
	var info: Dictionary = body.get_meta("parked_car")
	for m: Variant in info["mmis"]:
		if is_instance_valid(m):
			(m as MultiMeshInstance3D).multimesh.set_instance_transform(int(info["mm_index"]), at if at == AWAY else (m as Node3D).global_transform.affine_inverse() * at)


## Alle geparkten Autos nach Feldern und wer vor wem steht, einmal beim Laden gerechnet (975 Autos kosten rund 9 ms). Parkende Autos rühren sich nicht; was
## inzwischen weg ist, sortiert `usable` aus.
static func index(world: Node) -> void:
	if _world == world.get_instance_id() and (world.parked as Array).size() <= _count:
		return
	_world = world.get_instance_id()
	_count = (world.parked as Array).size()
	_cells = {}
	_next = {}
	for b: Variant in world.parked:
		if is_instance_valid(b) and (b as Node).has_meta("parked_car"):
			var p := (b as Node3D).global_position
			(_cells.get_or_add(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), []) as Array).append(b)
	for c: Vector2i in _cells:
		for b: Node3D in _cells[c]:
			var f := -b.global_basis.z
			var best := GAP
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for o: Node3D in _cells.get(c + Vector2i(dx, dz), []):
						var to := o.global_position - b.global_position
						var along := to.dot(f)
						if o != b and along > 3.5 and along < best and absf(to.dot(b.global_basis.x)) < 0.45 and absf((-o.global_basis.z).dot(f)) > 0.995:
							best = along
							_next[b.get_instance_id()] = o


## Geparkte Autos im Umkreis, nur was noch steht.
static func near(world: Node, at: Vector2, r: float) -> Array:
	index(world)
	var out: Array = []
	for x in range(floori((at.x - r) / CELL), floori((at.x + r) / CELL) + 1):
		for z in range(floori((at.y - r) / CELL), floori((at.y + r) / CELL) + 1):
			for b: Variant in _cells.get(Vector2i(x, z), []):
				if usable(b):
					var p := (b as Node3D).global_position
					if Vector2(p.x, p.z).distance_squared_to(at) < r * r:
						out.append(b)
	return out


## Reihen aus `count` Autos hintereinander in einer Flucht: [[Körper, …], …], von hinten nach vorn (Fahrtrichtung −Z des ersten).
static func rows(world: Node, count: int, from: Array = []) -> Array:
	index(world)
	var out: Array = []
	for b: Variant in (from if not from.is_empty() else world.parked):
		if not usable(b):
			continue
		var row: Array = [b]
		while row.size() < count:
			var n: Variant = _next.get((row[-1] as Node).get_instance_id())
			if not usable(n) or row.has(n):
				break
			row.append(n)
		if row.size() == count:
			out.append(row)
	return out


## Das Auto als eigener Knoten (alle Teile, lackiert), um es zu bewegen.
static func model(body: Node3D) -> Node3D:
	var info: Dictionary = body.get_meta("parked_car")
	return build(String(info["model"]), info["paint"])


static func build(car: String, paint: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Wagen"
	var mi := MeshInstance3D.new()
	mi.name = "Bild"
	mi.mesh = CarModels.merged(car)
	var lin := paint.srgb_to_linear()
	var mm := MultiMesh.new()                 # der Lack kommt im geparkten Netz aus den Instanzdaten
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mi.mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_custom_data(0, Color(lin.r, lin.g, lin.b, 1.0))
	mi.free()
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Bild"
	mmi.multimesh = mm
	root.add_child(mmi)
	return root
