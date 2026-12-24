class_name WorldBuilder
extends Node3D
## Baut die Welt aus den GLB-Dateien (assets/world, assets/props, assets/vehicles) und data/placement.json.

const CURB := 0.14

var placement: Dictionary
var props_scene: Node3D
var lights: Array = []          # Laternenlichter (OmniLight3D)
## Laden nach Bedarf (Auftrag 55, scripts/stream/): Zellen der Welt, Lichtbudget der Laternen. `stream_on` setzt main.gd vor `build()`.
var stream: StreamCells
var lamp_budget: StreamLights
var stream_on := true
var claimed := {}               # "<Modell>:<Nr>" von Dingen, die ein anderes Modul übernommen hat (Zweiräder die Fahrräder)
var parked: Array = []          # {body: StaticBody3D, model, paint, index}
var stats := {"tiles": 0, "props": 0, "trees": 0, "cars": 0}
## Möbel, die bewegliche Körper werden (`PhysProps`): {model, mm, mesh, aabb, xfs}. Sie bleiben als MultiMesh stehen, bis jemand nahe kommt.
var phys_sources: Array = []

const POLES := ["lantern", "mast", "bollard", "hydrant", "mailbox", "litter", "litter_park", "bin240", "signal", "sign_round",
		"sign_triangle", "sign_square", "sign_wide", "stopsign", "glasscont"]
# Sonnenschirm: steht im Loch des Tischs darunter, ein Kasten über seine ganze Höhe schluckte Tisch und Stühle (Fehlerrunde)
const LAMP_HEAD := Vector3(0.0, 4.75, 1.0)      # Lampe der Bogenlaterne (tools/square.py build_arc_lamp)
var _arc_lamp: ArrayMesh = null
const NO_COLLIDER := ["manhole", "drain", "bikewreck"]


static func at(x: float, y: float, h: float = 0.0) -> Vector3:
	return Vector3(x, h, -y)


func build() -> void:
	var f := FileAccess.open("res://data/placement.json", FileAccess.READ)
	placement = JSON.parse_string(f.get_as_text())
	_add_park_benches()
	_swap_bins()
	_make_stream()
	_add_ground()
	_add_buildings()
	_add_building_solids()
	_add_occluders()
	_add_outskirts()
	_add_gate_and_plaza()
	_add_shore_and_signs()
	_add_props()
	_add_facades()
	stats["shopfront"] = Shopfront.build(self, placement, stream)
	_add_shop_fronts()
	_add_trees()
	Greenery.build(self, placement, stream)
	_add_parked_cars()
	_add_transit()
	_add_stops()
	_add_bounds()
	stream.enabled = stream_on and StreamBalance.ENABLED
	lamp_budget.enabled = stream.enabled
	if lamp_budget.enabled and is_inside_tree():
		lamp_budget.watch_headlights(self)     # Scheinwerfer der Fahrzeuge: Engine-Abstandsfaden


## Streamer und Lichtbudget anlegen (vor allen Bauteilen, sie melden sich dort an).
func _make_stream() -> void:
	stream = StreamCells.new()
	add_child(stream)
	lamp_budget = StreamLights.new()
	add_child(lamp_budget)
	stream.lights = lamp_budget


func _tiles(path: String, shadows: bool) -> Node3D:
	var root := (load(path) as PackedScene).instantiate() as Node3D
	for tile in root.get_children():
		var mi := tile as MeshInstance3D
		if mi == null:
			continue
		var mesh := mi.mesh as ArrayMesh
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s)
			var repl := Mats.world_material(mat.resource_name if mat else "")
			if repl:
				mesh.surface_set_material(s, repl)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stats["tiles"] += 1
	add_child(root)
	return root


func _add_ground() -> void:
	var g := _tiles("res://assets/world/ground.glb", false)
	g.name = "Ground"
	var stones := CurbStones.new()         # einzelne Bordsteine in der Nähe (Auftrag 66)
	stones.name = "Bordsteine"
	add_child(stones)
	var blades := Halme.new()              # Gras in der Nähe (Auftrag 67)
	blades.name = "Halme"
	add_child(blades)


func _add_buildings() -> void:
	var b := _tiles("res://assets/world/buildings.glb", true)
	b.name = "Buildings"


## Feste Körper unter allen Häusern (konvexe Prismen nach Grundriss), damit man an Ecken nicht durch die Wand rutscht. Seit Auftrag 56
## die einzige Kollision der Häuser: Die Netze selbst (24 MB) als Kollision kosteten bei der großen Karte Sekunden beim Laden.
func _add_building_solids() -> void:
	var holder := Node3D.new()
	holder.name = "BuildingSolids"
	add_child(holder)
	var by_cell := {}
	for ring: Array in placement["footprints"]:
		var mid := Vector3.ZERO
		for i in range(0, ring.size(), 2):
			mid += Vector3(float(ring[i]), 0.0, -float(ring[i + 1]))
		var key := StreamCells.key_of(mid / maxf(ring.size() * 0.5, 1.0))
		if not by_cell.has(key):
			by_cell[key] = []
		(by_cell[key] as Array).append(ring)
	for key: Vector2i in by_cell:
		var rings: Array = by_cell[key]
		var at_cell := Vector3((key.x + 0.5) * StreamBalance.CELL, 0.0, (key.y + 0.5) * StreamBalance.CELL)
		stream.add_lazy_shapes(at_cell, func() -> void:
			var body := Solids.prisms(rings.filter(func(r: Array) -> bool: return RoomPlan.in_ring(r).is_empty()), 0.0, 14.0, "Zelle_%d_%d" % [key.x, key.y])
			for r: Array in rings:                     # Läden mit echtem Raum (Auftrag 62): unten bleibt die Stelle frei
				var plans := RoomPlan.in_ring(r)
				if plans.is_empty():
					continue
				var cut := RoomPlan.cut(r, plans)
				for part: Node in [Solids.prisms(cut[0], 0.0, cut[1], "Unten"), Solids.prisms([r], cut[1], 14.0 - float(cut[1]), "Oben")]:
					for cs in part.get_children():
						part.remove_child(cs)
						body.add_child(cs)
					part.free()
			for cs in body.get_children():
				stream.add_shape(cs as CollisionShape3D, at_cell)
			holder.add_child(body))


## Verdeckungskörper (Auftrag 56, Leistung; tools/build_occluders.py): grobe Hauskörper hinter den Fassaden. Was hinter einer Häuserzeile
## liegt, zeichnet Godot dann nicht. `-- --verdeckung=0` schaltet es ab (Vergleichsbilder).
func _add_occluders() -> void:
	if OS.get_cmdline_user_args().has("--verdeckung=0"):
		return
	var raw := FileAccess.get_file_as_bytes("res://data/occluders.bin")
	if raw.size() < 8:
		return
	var n := raw.decode_u32(0) * 12
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(raw.slice(8, 8 + n).to_vector3_array(), raw.slice(8 + n).to_int32_array())
	var node := OccluderInstance3D.new()
	node.name = "Verdeckung"
	node.occluder = occ
	add_child(node)
	if is_inside_tree():
		get_viewport().use_occlusion_culling = true


## Was hinter dem Rand liegt (assets/world/far.glb, tools/build_world.py): dunkle Fläche weit außen, damit dort kein Nichts ist, der Rhein
## mit Kaimauer und das andere Ufer. Ohne Kollision, der Spieler kommt nie dorthin.
func _add_outskirts() -> void:
	var root := (load("res://assets/world/far.glb") as PackedScene).instantiate() as Node3D
	root.name = "Umland"
	for c in root.get_children():
		var mi := c as MeshInstance3D
		if mi == null:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.name == "frachter":
			_sail(mi)
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if m == null:
				continue
			if m.resource_name == "river":
				var wm := ShaderMaterial.new()
				wm.shader = Mats.shader("river")
				mi.mesh.surface_set_material(s, wm)
			elif Mats.world_material(m.resource_name) != null:
				mi.mesh.surface_set_material(s, Mats.world_material(m.resource_name))
			else:
				mi.mesh.surface_set_material(s, Mats.flat_from(m))
	add_child(root)


## Das Frachtschiff zieht langsam den Rhein hinab und beginnt im Dunst von vorn (placement["barge"]: Weg in x und z).
func _sail(ship: Node3D) -> void:
	var way: Array = placement.get("barge", [])
	if way.size() < 2:
		return
	var from := ship.position
	var goal := from + Vector3(way[0], 0.0, way[1])
	ship.position = from.lerp(goal, 0.45)
	var tw := ship.create_tween()
	tw.tween_property(ship, "position", goal, from.distance_to(goal) * 0.55 / BARGE_SPEED)
	tw.tween_callback(func() -> void:
		ship.position = from
		var lap := ship.create_tween().set_loops()
		lap.tween_property(ship, "position", goal, from.distance_to(goal) / BARGE_SPEED).from(from))


## Rheinufer (tools/riverside.py): Poller, Leitern und Treppen an der Kaimauer, dazu das angelegte Schiff. Straßenschilder
## (tools/street_signs.py): je Zelle ein Netz mit einem gemeinsamen Schriftbild.
func _add_shore_and_signs() -> void:
	var shore := (load("res://assets/world/shore.glb") as PackedScene).instantiate() as Node3D
	shore.name = "Ufer"
	add_child(shore)
	for c in shore.get_children():
		var mi := c as MeshInstance3D
		if mi == null:
			continue
		_fix_prop_materials(mi.mesh as ArrayMesh)
		if mi.name != "schiff":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_set_range(mi, StreamBalance.PROP_RANGE)
		else:
			_light_ship(mi.mesh as ArrayMesh)
	var signs := (load("res://assets/world/street_signs.glb") as PackedScene).instantiate() as Node3D
	signs.name = "Strassenschilder"
	add_child(signs)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/world/street_signs.png")
	mat.roughness = 0.6
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	for c in signs.get_children():
		var mi := c as MeshInstance3D
		if mi == null:
			continue
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_set_range(mi, StreamBalance.STREET_SIGN_RANGE)


## Auftrag 56: Abends brennt im Ausflugsschiff Licht. Die Fenster stecken alle im Material "glass"; es wird nur für das Schiff kopiert.
func _light_ship(mesh: ArrayMesh) -> void:
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s) as StandardMaterial3D
		if m == null or m.resource_name != "glass":
			continue
		var lit := m.duplicate() as StandardMaterial3D
		lit.emission = Color(1.0, 0.72, 0.38)
		Mats.register_emissive(lit, 0.0, 1.1)
		mesh.surface_set_material(s, lit)


func _add_bounds() -> void:
	var area := WorldArea.RECT.grow(1.0)
	var mid := area.get_center()
	var body := StaticBody3D.new()
	body.name = "Bounds"
	for dir in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var along_x: bool = dir.x == 0.0
		var centre: Vector3 = Vector3(mid.x, 25, mid.y) + dir * ((area.size.y if along_x else area.size.x) * 0.5 + 1.0)
		var strip := Rect2(area.position.x, centre.z - 1.0, area.size.x, 2.0) if along_x else Rect2(area.position.y, centre.x - 1.0, area.size.y, 2.0)
		for pc: Vector2 in WorldBounds.pieces_around_rooms(strip, along_x):      # Lücken, wo ein Laden bis über den Rand reicht
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(pc.y - pc.x, 60, 2) if along_x else Vector3(2, 60, pc.y - pc.x)
			cs.shape = box
			cs.position = Vector3((pc.x + pc.y) * 0.5, 25, centre.z) if along_x else Vector3(centre.x, 25, (pc.x + pc.y) * 0.5)
			body.add_child(cs)
	add_child(body)


func _add_gate_and_plaza() -> void:
	var gp: Dictionary = placement["gate"]
	var gate := Severinstor.new()
	gate.name = "Severinstorburg"
	add_child(gate)
	gate.build(gp["width"], gp["depth"], gp["wing"])
	gate.position = at(gp["x"], gp["y"], CURB)
	gate.rotation.y = deg_to_rad(gp["angle_deg"])
	# Rest des Burg-Grundrisses als massiver Mauerblock (tools/burg.py), sonst liefe man in die Burg hinein.
	add_child(Severinstor.build_fill(gp.get("fill", []), CURB, gp.get("fill_height", 7.0)))
	add_child(stream.split_body(Solids.prisms(gp.get("fill", []), CURB, gp.get("fill_height", 7.0), "BurgSolids")))
	_add_square()


## Chlodwigplatz nach den Fotos und die Wahrzeichen der Südstadt (tools/square.py): Pavillon und Treppen der U-Bahn, geschwungene Bänke,
## Sitzmauer, Kirchtürme, Stadttürme. Feste Körper stehen als Grundrisse in placement["solids"].
func _add_square() -> void:
	var root := (load("res://assets/world/square.glb") as PackedScene).instantiate() as Node3D
	root.name = "Platz"
	add_child(root)
	for c in root.get_children():
		var mi := c as MeshInstance3D
		if mi == null:
			continue
		if mi.name == "lantern_arc":
			_arc_lamp = mi.mesh as ArrayMesh
			mi.queue_free()
			continue
		_fix_prop_materials(mi.mesh as ArrayMesh)
		if not String(mi.name).begins_with("lm_"):
			_set_range(mi, StreamBalance.TREE_RANGE)
	var body := StaticBody3D.new()
	body.name = "SquareSolids"
	for e: Array in placement.get("solids", []):
		var post := sign_post(e)
		if post != Vector3.INF:
			# Pfosten der Straßenschilder (Auftrag 63): 10 cm dünn, `Solids.prisms` verwirft so kleine Flächen, das Auto fuhr hindurch
			var pole := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.08
			cyl.height = float(e[2])
			pole.shape = cyl
			pole.position = post + Vector3(0, float(e[2]) * 0.5, 0)
			body.add_child(pole)
			continue
		var part := Solids.prisms([e[0]], e[1], e[2], "Teil")
		for cs in part.get_children():
			part.remove_child(cs)
			body.add_child(cs)
		part.free()
	add_child(stream.split_body(body))


## Fußpunkt eines Schilderpfostens aus placement["solids"], sonst Vector3.INF.
static func sign_post(e: Array) -> Vector3:
	var q: Array = e[0]
	if q.size() != 8 or absf(float(q[2]) - float(q[0])) > 0.12 or absf(float(q[5]) - float(q[1])) > 0.12:
		return Vector3.INF
	return at((float(q[0]) + float(q[2])) * 0.5, (float(q[1]) + float(q[5])) * 0.5, float(e[1]))


func _furniture_nodes() -> Node3D:
	if props_scene == null:
		props_scene = (load("res://assets/props/furniture.glb") as PackedScene).instantiate() as Node3D
	return props_scene


## `smooth`: Möbel aus tools/build_props.py bringen weiche Normalen mit (Auftrag 59), alles andere bleibt flach geschattet.
func _fix_prop_materials(mesh: ArrayMesh, smooth := false) -> ArrayMesh:
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s) as StandardMaterial3D
		if m == null:
			continue
		if m.resource_name == "light":
			Mats.register_emissive(m, 0.05, 3.0)
		elif smooth and m.resource_name != "glass":
			mesh.surface_set_material(s, Mats.prop_from(m))
		elif m.resource_name == "glass":
			m.metallic_specular = 0.9
		elif m.resource_name == "pane":            # getönte Scheibe: durchsichtig, spiegelt den Himmel (Treppen und Pavillon der U-Bahn)
			m.metallic_specular = 1.0
			m.roughness = 0.06
		elif m.emission_enabled == false and m.metallic < 0.3:
			mesh.surface_set_material(s, Mats.flat_from(m))
	return mesh


## Poller quer über den Platz vor dem Severinstor (Auftrag 63): Das Tor ist für Autos gesperrt. In den Daten der Welt fehlte die Reihe, das
## Testauto (tools/check_drive.gd) fuhr einfach durch. Von Hauswand zu Hauswand, enger als das schmalste Auto; zu Fuß und mit dem Rad kommt man durch.
const GATE_ROW := {"z": 15.0, "from": -32.0, "to": 4.0, "step": 1.5}


## Parkbänke in den Grünflächen (Auftrag 67): eigene Liste aus tools/park_benches.py, damit die Welt dafür nicht neu gebaut werden muss.
func _add_park_benches() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/park_benches.json"))
	if data is Dictionary:
		(placement["props"] as Array).append_array(data["props"])


## Mülleimer an echten Stellen (Auftrag 67, tools/litter_bins.py): nimmt die nach Regel verteilten dort heraus und stellt die gefundenen auf.
func _swap_bins() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/litter_bins.json"))
	if not (data is Dictionary):
		return
	var away := {}
	for e: Array in data["weg"]:
		away[Vector2(e[0], e[1])] = true
	var keep := []
	for p: Dictionary in placement["props"]:
		if p["model"] != "litter" or not away.has(Vector2(p["x"], p["y"])):
			keep.append(p)
	keep.append_array(data["props"])
	placement["props"] = keep


func _add_gate_bollards() -> void:
	var x: float = GATE_ROW["from"]
	while x <= float(GATE_ROW["to"]):
		placement["props"].append({"model": "bollard", "x": x, "y": -float(GATE_ROW["z"]), "yaw": 0.0})
		x += float(GATE_ROW["step"])


func _add_props() -> void:
	_add_gate_bollards()
	var root := Node3D.new()
	root.name = "Props"
	add_child(root)
	var groups := {}
	for p in placement["props"]:
		var model: String = p["model"]
		if not groups.has(model):
			groups[model] = []
		groups[model].append(p)
	var furn := _furniture_nodes()
	var colliders := Node3D.new()          # je Zelle ein Körper (StreamCells.cell_body)
	colliders.name = "PropColliders"
	var lamp_heads: Array = []
	for model in groups:
		var node := furn.get_node_or_null(model) as MeshInstance3D
		if node == null:
			push_warning("Möbel fehlt: %s" % model)
			continue
		# Laternen sind Bogenlampen (Auftrag 56, square.py): der Schirm hängt LAMP_HEAD vor dem Mast zur Straße hin
		# (tools/build_props.py, `lantern_arc`; die aus square.glb ist nur die Reserve)
		var fine := furn.get_node_or_null("lantern_arc") as MeshInstance3D if model == "lantern" else null
		var arc: bool = fine != null or (model == "lantern" and _arc_lamp != null)
		var mesh := _fix_prop_materials(fine.mesh as ArrayMesh, true) if fine != null else _fix_prop_materials(_arc_lamp if arc else node.mesh as ArrayMesh, not arc)
		var list: Array = groups[model]
		var aabb := mesh.get_aabb()
		var is_phys := PhysProps.is_physical(model)
		var phys_xfs: Array = []
		var by_cell := {}                      # Vector2i -> Array[Transform3D] (nur Dinge, die fest bleiben)
		var all_xfs: Array = []
		for i in list.size():
			var p: Dictionary = list[i]
			var phi: float = p["yaw"] + PI * 0.5
			# "h" ist die Höhe des Standorts (Gullydeckel liegen auf der Fahrbahn, sonst Bordsteinhöhe).
			var base_h: float = p.get("h", CURB)
			var pos := at(p["x"], p["y"], base_h + (0.012 if model != "lantern" and base_h > 0.0 else 0.0))
			var t := Transform3D(Basis(Vector3.UP, phi), pos)
			all_xfs.append(t)
			var ck := StreamCells.key_of(pos, StreamBalance.CELL)
			if not by_cell.has(ck):
				by_cell[ck] = []
			(by_cell[ck] as Array).append(t)
			if model == "lantern":
				var head: Vector3 = t * LAMP_HEAD if arc else pos + Vector3(0, 4.9, 0)
				_add_lamp_light(root, head)
				lamp_heads.append(head)
			if is_phys:
				phys_xfs.append(t)
			elif not NO_COLLIDER.has(model):
				var cs := _add_prop_collider(StreamCells.cell_body(colliders, pos), model, t, aabb)
				stream.add_shape(cs, pos)
		if is_phys:
			# Bewegliche Möbel (PhysProps) bleiben ein MultiMesh für die ganze Karte: der Körper-Tausch arbeitet mit dem Index darin.
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = all_xfs.size()
			for i in all_xfs.size():
				mm.set_instance_transform(i, all_xfs[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.name = model
			root.add_child(mmi)
			phys_sources.append({"model": model, "mm": mm, "mesh": mesh, "aabb": aabb, "xfs": phys_xfs})
		else:
			# Je Zelle ein MultiMesh mit Sichtweite: wird als Ganzes vom Blickkegel und von der Reichweite abgeschnitten.
			var range_end := _prop_range(model)
			for ck in by_cell:
				var xfs: Array = by_cell[ck]
				var first := (xfs[0] as Transform3D).origin
				stream.add_lazy(first, func() -> void:
					var mmi := multimesh_node("%s_%d_%d" % [model, ck.x, ck.y], mesh, xfs)
					_set_range(mmi, range_end)
					root.add_child(mmi)
					stream.add_visual(mmi, first))
		stats["props"] += list.size()
	root.add_child(colliders)
	_add_lamp_glows(root, lamp_heads)


const BARGE_SPEED := 3.2            # Frachtschiff auf dem Rhein, m/s
const KIT_CELL := Fassaden.KIT_CELL
const KIT_KINDS := Fassaden.KIT_KINDS
## Fassadenteile und neue Häuser (Auftrag 61): scripts/fassaden.gd
func _add_facades() -> void:
	Fassaden.build(self)


## Ladenfronten der Stadt (Auftrag 56, scripts/shops/shop_fronts.gd): Schilder, Schaufenster, Markisen, Tische. Lädt sich selbst nach.
func _add_shop_fronts() -> void:
	var fronts := ShopFronts.new()
	if not fronts.open("res://data/shop_fronts.bin"):
		push_warning("data/shop_fronts.bin fehlt oder passt nicht: python3 godot/tools/build_shops.py")
		fronts.free()
		return
	fronts.name = "ShopFronts"
	add_child(fronts)
	var sp: Dictionary = placement["spawn"]
	fronts.load_near(at(sp["x"], sp["y"]))
	fronts.follow = true
	stats["shop_fronts"] = fronts.items.size()


## Ein MultiMesh aus fertigen Lagen, noch nicht im Baum.
static func multimesh_node(node_name: String, mesh: Mesh, xfs: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	return mmi


## Sichtweite je Möbelart (Meter), aus den Stellwerten in `StreamBalance`.
func _prop_range(model: String) -> float:
	if model == "lantern" or model == "mast" or model == "signal":
		return StreamBalance.PROP_RANGE_LANTERN
	if ["hydrant", "bollard", "mailbox", "litter", "litter_park", "manhole", "drain", "bikestand", "glasscont", "ticket", "sign_round", "sign_square", "sign_triangle"].has(model):
		return StreamBalance.PROP_RANGE_SMALL
	return StreamBalance.PROP_RANGE


## Sichtweite mit Überblenden am Rand (Dither). Weit genug unter dem Zellenradius, damit der Rand nie sichtbar abgeschnitten wird.
func _set_range(g: GeometryInstance3D, range_end: float) -> void:
	g.visibility_range_end = range_end
	g.visibility_range_end_margin = StreamBalance.FADE_MARGIN
	g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _add_prop_collider(body: StaticBody3D, model: String, t: Transform3D, aabb: AABB) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	if POLES.has(model):
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.12 if model == "lantern" else clampf(minf(aabb.size.x, aabb.size.z) * 0.5, 0.09, 0.25)
		cyl.height = aabb.size.y
		cs.shape = cyl
		cs.transform = Transform3D(Basis.IDENTITY, t.origin + Vector3(0, aabb.size.y * 0.5, 0))
	else:
		var box := BoxShape3D.new()
		box.size = aabb.size
		cs.shape = box
		cs.transform = Transform3D(t.basis, t * (aabb.position + aabb.size * 0.5))
	body.add_child(cs)
	return cs


const GLOW_CELL := 64.0
const CONE_HEIGHT := 3.6            # Länge des Lichtkegels unter einer Laterne
const LAMP_LIGHT_FADE := 32.0       # echte Lichter nur in der Nähe (Rest: Lichtschein ohne Lichtquelle)

## Lichtschein der Laternen: ein Fleck auf dem Boden (Lichtkegel) und ein Heiligenschein am Kopf, je Zelle ein MultiMesh.
func _add_lamp_glows(parent: Node3D, heads: Array) -> void:
	var pool_mesh := QuadMesh.new()
	pool_mesh.size = Vector2(11.0, 11.0)
	pool_mesh.orientation = PlaneMesh.FACE_Y
	pool_mesh.material = Mats.lamp_glow(false)
	var halo_mesh := QuadMesh.new()
	halo_mesh.size = Vector2(2.6, 2.6)
	halo_mesh.material = Mats.lamp_glow(true)
	var cone_mesh := CylinderMesh.new()        # Lichtkegel im Dunst (Auftrag 57)
	cone_mesh.top_radius = 0.16
	cone_mesh.bottom_radius = 2.1
	cone_mesh.height = CONE_HEIGHT
	cone_mesh.radial_segments = 20
	cone_mesh.rings = 1
	cone_mesh.cap_top = false
	cone_mesh.cap_bottom = false
	cone_mesh.material = Mats.lamp_cone()
	var pools := {}
	for h in heads:
		var v: Vector3 = h
		var key := Vector2i(floori(v.x / GLOW_CELL), floori(v.z / GLOW_CELL))
		if not pools.has(key):
			pools[key] = []
		(pools[key] as Array).append(v)
	for key in pools:
		var list: Array = pools[key]
		for pass_i in 3:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = [pool_mesh, halo_mesh, cone_mesh][pass_i]
			mm.instance_count = list.size()
			for i in list.size():
				var head: Vector3 = list[i]
				var pos := Vector3(head.x, CURB + 0.05, head.z) if pass_i == 0 else head
				if pass_i == 2:
					pos.y -= CONE_HEIGHT * 0.5 + 0.05
				mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "LampGlow%d" % pass_i
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = [110.0, 200.0, 90.0][pass_i]
			mmi.custom_aabb = AABB(Vector3(key.x * GLOW_CELL - 6, -1, key.y * GLOW_CELL - 6), Vector3(GLOW_CELL + 12, 8, GLOW_CELL + 12))
			parent.add_child(mmi)


func _add_lamp_light(parent: Node3D, pos: Vector3, tone := Color(1.0, 0.78, 0.5)) -> void:
	var l := OmniLight3D.new()
	l.distance_fade_enabled = true
	l.distance_fade_begin = LAMP_LIGHT_FADE
	l.distance_fade_length = 12.0
	l.position = pos
	l.omni_range = 15.0
	l.light_color = tone
	l.light_energy = 0.0
	l.omni_attenuation = 1.6
	l.shadow_enabled = false
	parent.add_child(l)
	lights.append(l)
	lamp_budget.add_lamp(l)           # Budget: nur die nächsten brennen (scripts/stream/stream_lights.gd)


func _add_trees() -> void:
	var scene := (load("res://assets/props/trees.glb") as PackedScene).instantiate() as Node3D
	var root := Node3D.new()
	root.name = "Trees"
	add_child(root)
	var platz_root := Node3D.new()         # Bäume am Vorzeige-Platz (Auftrag 68): eigene Gruppe, das neue Bild blendet sie aus
	platz_root.name = "TreesPlatz"
	platz_root.add_to_group("platz_alte_baeume")
	add_child(platz_root)
	var by_variant := {}
	for t in placement["trees"]:
		var v: int = t["variant"]
		if not by_variant.has(v):
			by_variant[v] = []
		by_variant[v].append(t)
	var trunks := Node3D.new()
	trunks.name = "Staemme"
	var feet := {}                         # Zelle -> Fußpunkte der Stämme
	for v in by_variant:
		var variant := scene.get_child(v) as Node3D
		var list: Array = by_variant[v]
		# Modell-Höhe dieser Art (Oberkante Laub) in Modelleinheiten; daraus der Maßstab je Baum.
		var model_top := 0.0
		for part in variant.get_children():
			model_top = maxf(model_top, (part as MeshInstance3D).mesh.get_aabb().end.y)
		# Bäume je Zelle gruppieren: ein MultiMesh je Teil (Stamm, Krone) und Zelle mit Sichtweite
		var by_cell := {}
		for t in list:
			var cell := StreamCells.key_of(at(t["x"], t["y"], 0.0), StreamBalance.CELL)
			var ck := Vector3i(cell.x, cell.y, 1 if BaumLook.replaces(t) else 0)
			if not by_cell.has(ck):
				by_cell[ck] = []
			(by_cell[ck] as Array).append(t)
		for part in variant.get_children():
			var mi := part as MeshInstance3D
			for si in mi.mesh.get_surface_count():
				var tm := mi.mesh.surface_get_material(si) as StandardMaterial3D
				if tm:
					mi.mesh.surface_set_material(si, Mats.leaves(not String(mi.name).begins_with("Tufts")) if tm.resource_name == "leaves" else Mats.prop_from(tm))
			var fine := String(mi.name).begins_with("Tufts")          # einzelne Blätter nur in der Nähe, ohne eigenen Schatten
			for ck in by_cell:
				var cell_trees: Array = by_cell[ck]
				var first := at(cell_trees[0]["x"], cell_trees[0]["y"], 0.0)
				var mesh := mi.mesh
				var node_name := "Baum%d_%s_%d_%d" % [v, mi.name, ck.x, ck.y]
				var holder := platz_root if ck.z == 1 else root
				stream.add_lazy(first, func() -> void:
					var xfs: Array = cell_trees.map(func(t: Dictionary) -> Transform3D:
						var sv: float = t["height"] / model_top
						return Transform3D(Basis(Vector3.UP, t["yaw"]).scaled(Vector3(sv, sv, sv)), at(t["x"], t["y"], CURB)))
					var mmi := multimesh_node(node_name, mesh, xfs)
					_set_range(mmi, StreamBalance.TUFTS_RANGE if fine else StreamBalance.TREE_RANGE)
					if fine:
						mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					holder.add_child(mmi)
					stream.add_visual(mmi, first))
		for t in list:
			var foot := at(t["x"], t["y"], CURB + 1.3)
			var foot_key := StreamCells.key_of(foot)
			if not feet.has(foot_key):
				feet[foot_key] = []
			(feet[foot_key] as Array).append(foot)
		stats["trees"] += list.size()
	# Stamm bis zur ersten Krone: kräftig genug, dass niemand durch ihn hindurch läuft.
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.4
	cyl.height = 2.6
	for foot_key: Vector2i in feet:
		var spots: Array = feet[foot_key]
		stream.add_lazy_shapes(spots[0], func() -> void:
			var body := StaticBody3D.new()
			body.collision_layer = 1
			body.collision_mask = 0
			for foot: Vector3 in spots:
				var cs := CollisionShape3D.new()
				cs.shape = cyl
				cs.position = foot
				body.add_child(cs)
				stream.add_shape(cs, foot)
			trunks.add_child(body))
	root.add_child(trunks)
	scene.free()


## Geparkte Autos: je Modell und 64-m-Zelle zwei MultiMeshes, nah (8 000 Dreiecke, Schatten, bis 38 m) und fern (700 Dreiecke,
## ohne Schatten, bis 220 m). Ein MultiMesh zeichnet immer alle Instanzen; mit Zellen und Sichtweite bleibt die Zahl klein.
const CAR_NEAR_RANGE := StreamBalance.CAR_NEAR_RANGE
const CAR_FAR_RANGE := StreamBalance.CAR_FAR_RANGE
const CAR_CELL := StreamBalance.CAR_CELL         # klein (Auftrag 55): die feine Stufe zeichnet nur Autos, die selbst nahe sind


func _add_parked_cars() -> void:
	var root := Node3D.new()
	root.name = "ParkedCars"
	add_child(root)
	var groups := {}
	for i in placement["cars"].size():
		var c: Dictionary = placement["cars"][i]
		c["model"] = CarModels.parked_model(c["model"], i)          # Auftrag 56: seltene Sportwagen, fest aus dem Index
		var key := "%s|%d|%d" % [c["model"], floori(c["x"] / CAR_CELL), floori(c["y"] / CAR_CELL)]
		if not groups.has(key):
			groups[key] = {"model": c["model"], "idx": []}
		groups[key]["idx"].append(i)
	for key in groups:
		var model: String = groups[key]["model"]
		var idxs: Array = groups[key]["idx"]
		var near := _car_multimesh(CarModels.merged(model), idxs.size(), true)
		var far := _car_multimesh(CarModels.far(model), idxs.size(), false)
		# Schatten wirft die grobe Stufe (Auftrag 56, Leistung): Die feine kostete in jeder der vier Schattenlagen alle Dreiecke noch einmal
		near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shade := _car_multimesh(CarModels.far(model), idxs.size(), true)
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		shade.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		var aabb := (near.multimesh as MultiMesh).mesh.get_aabb()
		for k in idxs.size():
			var c: Dictionary = placement["cars"][idxs[k]]
			var t := Transform3D(Basis(Vector3.UP, c["yaw"] - PI * 0.5), at(c["x"], c["y"], 0.0))
			var pc: Array = c["paint"]
			var lin := Color(pc[0], pc[1], pc[2], 1.0).srgb_to_linear()   # placement: sRGB, Shader: linear
			for mmi in [near, far, shade]:
				mmi.multimesh.set_instance_transform(k, t)
				mmi.multimesh.set_instance_custom_data(k, lin)
			var body := StaticBody3D.new()
			body.transform = t
			body.collision_layer = 1
			var cs := CollisionShape3D.new()
			cs.shape = CarOutline.whole(model, aabb.position.y + aabb.size.y * 0.9)       # gezeichneter Umriss, runde Ecken (Auftrag 66)
			body.add_child(cs)
			stream.add_shape(cs, t.origin)
			body.set_meta("parked_car", {"model": model, "paint": Color(pc[0], pc[1], pc[2]), "mm_index": k, "mmis": [near, far, shade]})
			root.add_child(body)
			parked.append(body)
		near.name = "%s_nah" % key
		far.name = "%s_fern" % key
		root.add_child(near)
		shade.name = "%s_schatten" % key
		root.add_child(far)
		root.add_child(shade)
		var c0: Dictionary = placement["cars"][idxs[0]]
		stream.add_visual(near, at(c0["x"], c0["y"], 0.0), CAR_CELL * 0.5)
		stream.add_visual(far, at(c0["x"], c0["y"], 0.0), CAR_CELL * 0.5)
		stream.add_visual(shade, at(c0["x"], c0["y"], 0.0), CAR_CELL * 0.5)
		stats["cars"] += idxs.size()


func _car_multimesh(mesh: Mesh, count: int, is_near: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	# Die nahe und die ferne Stufe blenden ineinander über (kein Umspringen bei 38 m).
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if is_near:
		mmi.visibility_range_end = CAR_NEAR_RANGE
		mmi.visibility_range_end_margin = 8.0
	else:
		mmi.visibility_range_begin = CAR_NEAR_RANGE
		mmi.visibility_range_begin_margin = 8.0
		mmi.visibility_range_end = CAR_FAR_RANGE
		mmi.visibility_range_end_margin = 20.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


## Nimmt ein geparktes Auto aus der Kulisse (wird zum fahrbaren Auto).
func take_parked(body: StaticBody3D) -> Dictionary:
	var info: Dictionary = body.get_meta("parked_car")
	for mmi in info["mmis"]:
		(mmi as MultiMeshInstance3D).multimesh.set_instance_transform(info["mm_index"], Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0, -50, 0)))
	var result := {"model": info["model"], "paint": info["paint"], "transform": body.global_transform}
	parked.erase(body)
	body.queue_free()
	return result


func _add_transit() -> void:
	var tram: Dictionary = placement["tram"]
	var root := Node3D.new()
	root.name = "Stadtbahn"
	add_child(root)
	var cab := CarModels.merged("tram_nf_cab")
	var mid := CarModels.merged("tram_nf_mid")
	var base := Transform3D(Basis(Vector3.UP, tram["yaw"] - PI * 0.5), at(tram["x"], tram["y"], 0.02))
	# Wagenfolge: Führerstand, Mittelteil, Führerstand (hinten umgedreht), je Teil entlang -Z
	var cab_len := cab.get_aabb().size.z
	var mid_len := mid.get_aabb().size.z
	var offsets := [0.0, cab_len * 0.5 + mid_len * 0.5, cab_len * 0.5 + mid_len + cab_len * 0.5]
	var meshes := [cab, mid, cab]
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[i]
		var local := Transform3D(Basis.IDENTITY, Vector3(0, 0, offsets[i]))
		if i == 2:
			local = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, offsets[i]))
		mi.transform = base * local
		root.add_child(mi)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var a: AABB = (meshes[i] as Mesh).get_aabb()
		box.size = a.size
		cs.shape = box
		cs.position = a.position + a.size * 0.5
		body.add_child(cs)
		mi.add_child(body)
	if placement.has("bus"):
		var bus: Dictionary = placement["bus"]
		var bm := CarModels.merged("bus_solo")
		var bmi := MeshInstance3D.new()
		bmi.mesh = bm
		bmi.transform = Transform3D(Basis(Vector3.UP, bus["yaw"] - PI * 0.5), at(bus["x"], bus["y"], 0.0))
		# Eigener Knoten "Bus" (Auftrag 54): Das Verkehrssystem nimmt den abgestellten Bus heraus, das Bahnsystem die "Stadtbahn".
		var bus_root := Node3D.new()
		bus_root.name = "Bus"
		add_child(bus_root)
		bus_root.add_child(bmi)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var a: AABB = bm.get_aabb()
		box.size = a.size
		cs.shape = box
		cs.position = a.position + a.size * 0.5
		body.add_child(cs)
		bmi.add_child(body)


## Beschriftung der Tafeln an der Haltestelle (Daten placement["stops"]["boards"], echte Haltestellennamen, ohne Logo): Plakat im
## Wartehäuschen, Haltestellenname unter dem Schild, Abfahrtstafel mit zwei Zeilen. Je Tafel zwei Seiten.
const STOP_NAME := "Chlodwigplatz"
const BOARD_TEXT := {
	"ad": {"text": "KAISER\nKühl & frisch\nseit 1893", "size": 44, "color": Color(0.42, 0.08, 0.06), "w": 0.95, "emit": 0.0},
	"stopname": {"text": STOP_NAME, "size": 30, "color": Color(0.06, 0.32, 0.16), "w": 0.5, "emit": 0.0},
	"shelter": {"text": STOP_NAME, "size": 60, "color": Color(0.95, 0.95, 0.92), "w": 2.5, "emit": 0.5},
	"screen": {"text": "15 Chorweiler  2 min\n16 Niehl       6 min", "size": 26, "color": Color(1.0, 0.6, 0.12), "w": 0.8, "emit": 0.7},
}


func _add_stop_boards(root: Node3D) -> void:
	for b in placement["stops"].get("boards", []):
		var spec: Dictionary = BOARD_TEXT.get(String(b[0]), {})
		if spec.is_empty():
			continue
		var lbl := Label3D.new()
		lbl.text = String(b[6]) if b.size() > 6 else String(spec["text"])      # Name des Halts aus den Daten (Auftrag 56)
		lbl.font_size = int(spec["size"])
		lbl.pixel_size = 0.0016 if b[0] == "screen" else 0.0032 if b[0] == "ad" else 0.0022
		lbl.modulate = spec["color"]
		lbl.outline_size = 0
		lbl.double_sided = false
		lbl.shaded = true if float(spec["emit"]) == 0.0 else false
		lbl.width = float(spec["w"]) / lbl.pixel_size
		lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		lbl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lbl.position = Vector3(b[1], b[2], b[3])
		lbl.rotation.y = atan2(float(b[4]), float(b[5]))          # Text schaut nach +Z, die Normale zeigt aus der Tafel
		root.add_child(lbl)


## Kelchlaternen der Bahnsteige (Auftrag 66, placement["stops"]["lamps"]: x, y, Höhe des Lichts, Richtung, Zahl der Kelche): fester Kern,
## kaltweißes Licht aus demselben Budget wie die Straßenlaternen, dazu der Schein am Kelch.
const STOP_LIGHT := Color(0.8, 0.9, 1.0)
func _add_stop_lamps(root: Node3D, cores: Node3D) -> void:
	var glows := {}                        # Zelle -> Köpfe
	for q in placement["stops"].get("lamps", []):
		var foot := at(q[0], q[1], 0.0)
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.08
		cyl.height = 4.4
		var cs := CollisionShape3D.new()
		cs.shape = cyl
		cs.position = foot + Vector3(0, 2.2, 0)
		StreamCells.cell_body(cores, foot).add_child(cs)
		stream.add_shape(cs, foot)
		_add_lamp_light(root, foot + Vector3(0, float(q[2]), 0), STOP_LIGHT)
		var key := Vector2i(floori(foot.x / GLOW_CELL), floori(foot.z / GLOW_CELL))
		if not glows.has(key):
			glows[key] = []
		for k in int(q[5]):
			var side := (k * 2 - 1) * 0.42 if int(q[5]) > 1 else 0.0
			glows[key].append(Transform3D(Basis.IDENTITY, foot + Vector3(float(q[3]) * side, float(q[2]), -float(q[4]) * side)))
	var halo := QuadMesh.new()
	halo.size = Vector2(1.9, 1.9)
	halo.material = Mats.lamp_glow(true, STOP_LIGHT)
	for key in glows:
		var mmi := multimesh_node("KelchSchein_%d_%d" % [key.x, key.y], halo, glows[key])
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 200.0
		mmi.custom_aabb = AABB(Vector3(key.x * GLOW_CELL - 3, 0, key.y * GLOW_CELL - 3), Vector3(GLOW_CELL + 6, 8, GLOW_CELL + 6))
		root.add_child(mmi)


## Haltestelle (Bahnsteige, Wartehäuschen, Schild, Tafel, Masten) aus assets/world/stops.glb und der Fahrdraht aus
## placement["stops"]["wires"]. Alles Feste bekommt Kollision, das Glas nicht.
func _add_stops() -> void:
	var scene := (load("res://assets/world/stops.glb") as PackedScene).instantiate() as Node3D
	var root := Node3D.new()
	root.name = "Haltestelle"
	add_child(root)
	for node in scene.get_children():
		var mi := node as MeshInstance3D
		if mi == null:
			continue
		var mesh := mi.mesh as ArrayMesh
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s) as StandardMaterial3D
			if m == null:
				continue
			if m.resource_name == "ticket":      # Auftrag 56: das Rot der Automaten blendete in der Sonne
				m.albedo_color = Color(0.36, 0.05, 0.045)
				m.roughness = 0.7
			if m.emission_enabled:
				# Abends gedämpft (Tafel und Anzeige blendeten mit Energie 2,2 weiß über, mit Glow noch stärker)
				match m.resource_name:
					"ad": Mats.register_emissive(m, 0.0, 0.7)
					"screen": Mats.register_emissive(m, 0.05, 1.0)
					"cup": Mats.register_emissive(m, 0.0, 1.7)
					_: Mats.register_emissive(m, 0.1, 0.8)
			elif Mats.PLATFORM_KINDS.has(m.resource_name):
				mesh.surface_set_material(s, Mats.platform(m))
			elif m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				mesh.surface_set_material(s, Mats.flat_from(m))
		var copy := MeshInstance3D.new()
		copy.name = node.name
		copy.mesh = mesh
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if node.name in ["StopGlass", "Platform"] else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(copy)
		if node.name != "StopGlass":
			copy.create_trimesh_collision()
	scene.free()
	# Masten der Oberleitung (Auftrag 63): Das Netz ist nur eine dünne Haut, dazu bekommt jeder einen festen Kern wie die Laternen
	var cores := Node3D.new()
	cores.name = "MastKerne"
	for q in placement["stops"].get("masts", []):
		var foot := at(q[0], q[1], 0.0)
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.1
		cyl.height = 6.4
		var cs := CollisionShape3D.new()
		cs.shape = cyl
		cs.position = foot + Vector3(0, 3.2, 0)
		StreamCells.cell_body(cores, foot).add_child(cs)
		stream.add_shape(cs, foot)
	_add_stop_lamps(root, cores)
	root.add_child(cores)
	# Fahrdraht: dünne Linien in 5,5 m Höhe, ein Mesh für beide Gleise
	var verts := PackedVector3Array()
	for wire in placement["stops"]["wires"]:
		var n: int = wire.size() / 3
		for k in range(n - 1):
			verts.append(Vector3(wire[k * 3], wire[k * 3 + 1], wire[k * 3 + 2]))
			verts.append(Vector3(wire[k * 3 + 3], wire[k * 3 + 4], wire[k * 3 + 5]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var wm := ArrayMesh.new()
	wm.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var wmat := StandardMaterial3D.new()
	wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wmat.albedo_color = Color(0.06, 0.06, 0.07)
	wm.surface_set_material(0, wmat)
	_add_stop_boards(root)
	var wi := MeshInstance3D.new()
	wi.name = "Fahrdraht"
	wi.mesh = wm
	wi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(wi)
