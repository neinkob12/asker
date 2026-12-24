extends RefCounted
## Geparkte Autos für den Stadtbetrieb (Auftrag 69): Reihen finden, einzelne umkehrbar aus dem Bild nehmen (Baustelle, Abschleppen, Ausparken) und
## wieder hinstellen. Das Bild ist eine Stelle in den MultiMeshes (`WorldBuilder._add_parked_cars`), der Körper wandert solange weit nach unten.

const DOWN := Vector3(0, -400.0, 0)
const AWAY := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0, -50, 0))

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


## Reihen aus `count` Autos hintereinander in einer Flucht: [[Körper, …], …], von hinten nach vorn (Fahrtrichtung −Z des ersten).
static func rows(world: Node, count: int, gap := 8.2) -> Array:
	var cells := {}
	for b: Variant in world.parked:
		if usable(b):
			var p := (b as Node3D).global_position
			var c := Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))
			if not cells.has(c):
				cells[c] = []
			cells[c].append(b)
	var next := {}
	for c: Vector2i in cells:
		for b: Node3D in cells[c]:
			var f := -b.global_basis.z
			var best := gap
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for o: Node3D in cells.get(c + Vector2i(dx, dz), []):
						var to := o.global_position - b.global_position
						var along := to.dot(f)
						if o != b and along > 3.5 and along < best and absf(to.dot(b.global_basis.x)) < 0.45 and absf((-o.global_basis.z).dot(f)) > 0.995:
							best = along
							next[b] = o
	var out: Array = []
	for b: Node3D in next:
		var row: Array = [b]
		while row.size() < count and next.has(row[-1]):
			row.append(next[row[-1]])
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
