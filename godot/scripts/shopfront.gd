class_name Shopfront
extends RefCounted
## Ladenfronten und Feinheiten an den Erdgeschossen (tools/shopfront.py): Aufsteller, Kisten, Zeitungsständer, Müllsäcke, Kartons,
## Stehtische, Fußmatten, Klingelschilder, Hausnummern, Kellerfenster, Lüftungsgitter, Stromkästen, Plakate, Ausleger-Schilder.
## Zeichnen: ein MultiMesh je Art und Zelle (48 m), ein Material, nur in der Nähe sichtbar (Überblenden am Rand).
## Bewegliche Dinge (Aufsteller, Kisten, Säcke, Kartons) bekommen je einen StaticBody3D in der Gruppe "movable" mit den Metadaten
## `mass` (kg) und `kind`; heute fest, die Physik kann sie später zu RigidBody3D machen (das MultiMesh-Teil bleibt dann liegen
## und `instance` im Metadatum zeigt, welches es ist).

const CELL := 48.0
const RANGE := 55.0
const CURB := 0.14


## Name der Zelle als Marke am Knoten (Marken erlauben weder „|“ noch „-“).
static func meta_key(key: String) -> String:
	return key.replace("|", "_").replace("-", "m")


static func build(parent: Node3D, placement: Dictionary, stream: StreamCells) -> Dictionary:
	var stats := {"items": 0, "multimeshes": 0, "movable": 0}
	var data: Dictionary = placement.get("shopfront", {})
	if data.is_empty():
		return stats
	var kinds: Array = data["kinds"]
	var ground: Dictionary = data["ground"]
	var movable: Dictionary = data["movable"]
	var scene := (load("res://assets/props/shopfront.glb") as PackedScene).instantiate() as Node3D
	var meshes := {}
	var aabbs := {}
	for kind in kinds:
		var node := scene.get_node_or_null(kind) as MeshInstance3D
		if node == null:
			push_warning("Ladenfront fehlt: %s" % kind)
			continue
		var mesh := node.mesh as ArrayMesh
		for s in mesh.get_surface_count():
			mesh.surface_set_material(s, Mats.shopfront())
		meshes[kind] = mesh
		aabbs[kind] = mesh.get_aabb()
	var cells := {}
	var solid := StaticBody3D.new()
	solid.name = "ShopfrontSolid"
	solid.collision_layer = 1
	solid.collision_mask = 0
	var root := Node3D.new()
	root.name = "Ladenfronten"
	parent.add_child(root)
	var instance := {}
	for it in data["items"]:
		var kind: String = kinds[int(it[0])]
		if not meshes.has(kind):
			continue
		var x: float = it[1]
		var z: float = -float(it[2])
		var y: float = float(it[3]) + (CURB if ground.has(kind) else 0.0)
		var yaw: float = it[4]
		var t := Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))
		var key := "%s|%d|%d" % [kind, floori(x / CELL), floori(z / CELL)]
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(t)
		instance[kind] = int(instance.get(kind, -1)) + 1
		stats["items"] += 1
		if ground.has(kind):
			var box := BoxShape3D.new()
			var bb: AABB = aabbs[kind]
			box.size = Vector3(bb.size.x, maxf(bb.size.y, 0.3), bb.size.z)
			var centre := t * (bb.position + bb.size * 0.5)
			if movable.has(kind):
				var body := StaticBody3D.new()
				body.collision_layer = 1
				body.collision_mask = 0
				body.add_to_group("movable")
				body.set_meta("mass", float(movable[kind]))
				body.set_meta("kind", kind)
				body.set_meta("instance", int(instance[kind]))
				body.set_meta("home", t)                           # Auftrag 66: `FrontThings` macht Säcke und Kartons beim Anfahren lose
				body.set_meta("mesh", meshes[kind])
				body.set_meta("cell", meta_key(key))
				body.set_meta("cell_index", (cells[key] as Array).size() - 1)
				body.set_meta("cell_list", cells[key])
				body.transform = Transform3D(t.basis, centre)
				var cs := CollisionShape3D.new()
				cs.shape = box
				body.add_child(cs)
				root.add_child(body)
				stats["movable"] += 1
			else:
				var cs2 := CollisionShape3D.new()
				cs2.shape = box
				cs2.transform = Transform3D(t.basis, centre)
				solid.add_child(cs2)
	for key in cells:
		var kind: String = key.split("|")[0]
		var list: Array = cells[key]
		var first := (list[0] as Transform3D).origin
		stream.add_lazy(first, func() -> void:                  # Auftrag 56: erst in der Nähe
			var mmi := WorldBuilder.multimesh_node(kind, meshes[kind], list)
			mmi.set_meta("cell", meta_key(key))
			root.set_meta(meta_key(key), mmi)
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = RANGE
			mmi.visibility_range_end_margin = 8.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			root.add_child(mmi)
			stream.add_visual(mmi, first))
		stats["multimeshes"] += 1
	root.add_child(stream.split_body(solid))
	scene.free()
	return stats
