class_name FrontThings
extends Node3D
## Was vor den Läden steht und kein Stuhl oder Tisch ist (Auftrag 66, docs/kontakt.md): Sonnenschirme und Auslagen aus dem Netz der
## Ladenfronten (`ShopFronts`), dazu Müllsäcke und Kartons aus `Shopfront`. Alles ist Bild mit festem Kasten, bis jemand nah genug kommt oder
## eine Explosion ruft (`wake_near`); dann ein loser Körper der Gruppe `physprops`, für den alle bestehenden Regeln gelten. Was unberührt
## blieb, wird wieder Bild. Was umfiel, bleibt liegen, verschwindet in der Ferne und steht wieder, wenn man lange weg war.
## (Stühle, Tische und einzelne Obstkisten macht `PhysProps`.)

const B := preload("res://scripts/obstacles/obstacles_balance.gd")
const TICK := 0.15

var game: Node
var ob: Node
var shops: ShopFronts
var loose: Array = []                     # {"body", "home" (Lage), "kind", "restore" (wieder Bild), "keep" (gibt es das Bild noch? leer = immer), "born"}
var gone: Array = []                      # Umgefahrenes, das verschwunden ist: dieselben Einträge
var _t := 0.0


## Ständer, Auslage, Sack oder Karton: kippt beim Aufprall in Fahrtrichtung, Obst fliegt auseinander.
class Stand:
	extends PhysProps.PropBody
	var owner_node: FrontThings
	var crates: Array = []

	func struck(vel: Vector3, speed: float, _at: Vector3) -> bool:
		var dir := Vector3(vel.x, 0, vel.z).normalized()
		sleeping = false
		if not crates.is_empty() and speed > B.SPILL_SPEED:
			owner_node.burst(self, vel)
		linear_velocity = vel * lerpf(0.95, 0.7, clampf(mass / 40.0, 0.0, 1.0)) + Vector3(0, minf(speed * 0.06, 1.0), 0)
		if height > 0.6 and global_basis.y.y > 0.5:
			angular_velocity = Vector3.UP.cross(dir) * clampf(1.5 + speed * 0.4, 2.0, 7.0) + Vector3.UP * randf_range(-1.5, 1.5) * minf(speed * 0.1, 1.0)
		return true


func setup(g: Node, system: Node) -> void:
	game = g
	ob = system
	add_to_group("front_things")
	shops = get_tree().get_first_node_in_group(ShopFronts.GROUP) as ShopFronts


func clear() -> void:
	for e: Dictionary in loose:
		if is_instance_valid(e["body"]):
			(e["body"] as Node).queue_free()
		(e["restore"] as Callable).call()
	for e: Dictionary in gone:
		(e["restore"] as Callable).call()
	loose.clear()
	gone.clear()


func _physics_process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or game == null or not game.game_ready:
		return
	_t = TICK
	var me: Vector3 = game.player_pos()
	var speed: float = game.player_speed()
	var riding: Variant = game.get("riding")
	var driving: bool = game.get("current_vehicle") != null or riding != null and riding.get("mounted") != null
	wake(me, B.STAND_REACH + minf(speed, 28.0) * B.STAND_LOOKAHEAD, driving, false)
	_tidy(me, B.STAND_REACH + minf(speed, 28.0) * B.STAND_LOOKAHEAD + 1.5)


## Eine Explosion (`Blast.run`, `CarFx.blast`, über die Gruppe `front_things`).
func wake_near(at: Vector3, r: float) -> void:
	wake(at, r, true, true)


## Macht alles in der Nähe zu Körpern. `all`: auch, was zu Fuß fest steht. `force`: auch über dem Budget der Physik.
func wake(at: Vector3, r: float, all: bool, force: bool) -> void:
	if shops != null:
		for p: Dictionary in shops.parasols:
			if not p["hidden"] and _gap((p["xf"] as Transform3D).origin, at) < r and shops.parasol_ready(p) and (force or not PhysBudget.over_budget()):
				loosen_parasol(p)
	for n in get_tree().get_nodes_in_group("front_goods"):
		var solid := n as StaticBody3D
		var goods := solid.get_parent() as MeshInstance3D
		if not goods.visible or _gap(solid.global_position, at) > r + 12.0:
			continue
		for i in solid.get_child_count():
			var cs := solid.get_child(i) as CollisionShape3D
			if cs == null or cs.disabled or _gap(cs.global_position, at) > r + 0.6:
				continue
			var kind := stand_kind((cs.shape as BoxShape3D).size)
			if kind != "" and (all or B.STANDS[kind]["foot"]) and (force or not PhysBudget.over_budget()):
				_loosen_goods(solid, i, kind)
	for n in get_tree().get_nodes_in_group("movable"):
		var body := n as StaticBody3D
		if body.collision_layer != 0 and _gap(body.global_position, at) < r and body.has_meta("cell_list") and (force or not PhysBudget.over_budget()):
			_loosen_sack(body)


static func _gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length() if absf(a.y - b.y) < 4.0 else INF


## Welcher Ständer steht unter diesem Kasten? Leer, wenn ihn die Tabelle nicht kennt (`check_contacts` meldet das).
static func stand_kind(box: Vector3) -> String:
	for k: String in B.STANDS:
		if (B.STANDS[k]["box"] as Vector3).distance_to(box) < 0.01:
			return k
	return ""


func loosen_parasol(p: Dictionary) -> Parasol:
	var b := Parasol.new()
	b.setup(shops.parasol_meshes(p), p["open"])
	b.broke.connect(_on_broke)
	_place(b, p["xf"])
	shops.hide_parasol(p, true)
	_add(b, "parasol", shops.hide_parasol.bind(p, false), Callable())
	return b


func _on_broke(part: RigidBody3D) -> void:
	(ob.run_over.wrecks as Array).append({"body": part, "t": 0.0})


## Legt den Körper an seinen Platz. Was ihn dort schon berührt (Stuhl am Schirmfuß, das alte feste Bild), stößt ihn nicht weg.
func _place(b: RigidBody3D, xf: Transform3D) -> void:
	add_child(b)
	b.global_transform = xf
	b.sleeping = true
	var space := get_world_3d().direct_space_state
	for ch in b.get_children():
		if not ch is CollisionShape3D:
			continue
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = (ch as CollisionShape3D).shape
		q.transform = (ch as CollisionShape3D).global_transform.translated(Vector3(0, 0.03, 0))
		q.collision_mask = 1 | PhysProps.LAYER
		q.exclude = [b.get_rid()]
		for hit in space.intersect_shape(q, 6):
			b.add_collision_exception_with(hit["collider"])


func _stand(kind: String, size: Vector3, center: Vector3, mesh: Mesh, at: Transform3D, kg: float) -> Stand:
	var b := Stand.new()
	b.owner_node = self
	b.kind = kind
	b.name = "Auslage"
	b.mass = kg
	b.height = size.y
	b.collision_layer = PhysProps.LAYER
	b.collision_mask = 1 | PhysProps.LAYER
	b.contact_monitor = true
	b.max_contacts_reported = 4
	b.linear_damp = 0.12
	b.angular_damp = 0.6
	b.com = Vector3(center.x, center.y * 0.8, center.z)
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	b.center_of_mass = b.com
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	pm.bounce = 0.05
	b.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size * 0.95
	cs.shape = box
	cs.position = center
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = at
	b.add_child(mi)
	var slab := Parasol._ring(size.x * 0.5, size.z * 0.5, center.y - size.y * 0.5, center.y + size.y * 0.5)
	b.set_meta("contact_slabs", [slab])
	b.set_meta("contact_key", "auslage|%s|%.2v" % [kind, size])
	b.set_meta("walk_box", AABB(center - size * 0.5, size))
	b.add_to_group("physprops")
	b.add_to_group("front_loose")
	return b


## Eine Auslage vor einem Laden. Stehen dort mehrere Ständer nebeneinander, wird das Netz geteilt.
func _loosen_goods(solid: StaticBody3D, i: int, kind: String) -> void:
	var goods := solid.get_parent() as MeshInstance3D
	var cs := solid.get_child(i) as CollisionShape3D
	var size := (cs.shape as BoxShape3D).size
	var key := String(solid.get_meta("front_goods"))
	if not goods.has_meta("whole"):
		goods.set_meta("whole", goods.mesh)
		goods.set_meta("out", [])
	var mesh: Mesh = goods.get_meta("whole")
	if solid.get_child_count() > 1:
		mesh = shops.goods_part(key, [_room_of(cs)], true)
	# Ursprung am Boden unter der Mitte des Kastens
	var local := Transform3D(cs.transform.basis, Vector3(cs.position.x, ShopFronts.FLOOR, cs.position.z))
	var b := _stand(kind, size, Vector3(0, size.y * 0.5, 0), mesh, local.affine_inverse(), B.STANDS[kind]["mass"])
	if B.STANDS[kind].get("crates", false):
		var taken: Array = goods.get_meta("taken", [])
		var list := shops.crates_of(key)
		for k in list.size():
			if not taken.has(k) and absf((list[k]["xf"] as Transform3D).origin.x - cs.position.x) < size.x * 0.5:
				b.crates.append({"runs": list[k]["runs"], "variant": list[k]["variant"], "xf": local.affine_inverse() * (list[k]["xf"] as Transform3D)})
	(b.get_child(1) as MeshInstance3D).material_override = Mats.shop_front_mesh()
	(goods.get_meta("out") as Array).append(i)
	_redraw(goods, solid, key)
	cs.disabled = true
	_place(b, goods.global_transform * local)
	var node_id := goods.get_instance_id()
	var crates := b.crates.duplicate()
	_add(b, kind, func() -> void:
		var g := instance_from_id(node_id) as MeshInstance3D
		if g == null or g.is_queued_for_deletion():
			return                                   # Der Laden ist weit weg und baut seine Auslage neu
		for c: Dictionary in crates:
			ShopFronts.put_crate(mesh, c)
		var st := g.get_child(0) as StaticBody3D
		(st.get_child(i) as CollisionShape3D).disabled = false
		(g.get_meta("out") as Array).erase(i)
		_redraw(g, st, key),
	func() -> bool:
		var g := instance_from_id(node_id) as MeshInstance3D
		return g != null and not g.is_queued_for_deletion() and g.visible)


static func _room_of(cs: CollisionShape3D) -> AABB:
	var size := (cs.shape as BoxShape3D).size
	return AABB(Vector3(cs.position.x - size.x * 0.5 - 0.06, -0.1, -0.5), Vector3(size.x + 0.12, 3.0, 4.0))


## Das Bild der Auslage ohne die Ständer, die gerade Körper sind.
func _redraw(goods: MeshInstance3D, solid: StaticBody3D, key: String) -> void:
	var out: Array = goods.get_meta("out")
	if out.is_empty():
		goods.mesh = goods.get_meta("whole")
	elif out.size() == solid.get_child_count():
		goods.mesh = null
	else:
		goods.mesh = shops.goods_part(key, out.map(func(k: int) -> AABB: return _room_of(solid.get_child(k))), false)


## Obst beim Aufprall: Die Kisten fliegen einzeln weiter.
func burst(b: Stand, vel: Vector3) -> void:
	var props := game.get("physprops") as PhysProps
	if props == null:
		return
	var mi := b.get_child(1) as MeshInstance3D
	for c: Dictionary in b.crates:
		if PhysBudget.over_budget():
			break
		ShopFronts.take_crate(mi, c)
		var box := props.make_body("fruitcrate", b.global_transform * (c["xf"] as Transform3D), int(c["variant"]))
		box.collision_mask = 1 | PhysProps.LAYER
		box.add_collision_exception_with(b)
		box.set_meta("hit_at", Engine.get_physics_frames())
		box.linear_velocity = vel * randf_range(0.55, 0.95) + Vector3(randf_range(-1.8, 1.8), randf_range(0.6, 2.4), randf_range(-1.8, 1.8))
		box.angular_velocity = Vector3(randf_range(-5, 5), randf_range(-3, 3), randf_range(-5, 5))
		(ob.run_over.wrecks as Array).append({"body": box, "t": 0.0})
	b.crates.clear()


## Müllsäcke und Kartons (`Shopfront`, Gruppe `movable`): Bild ist eine Stelle in einem MultiMesh.
func _loosen_sack(body: StaticBody3D) -> void:
	var mesh: Mesh = body.get_meta("mesh")
	var box := mesh.get_aabb()
	var b := _stand(body.get_meta("kind"), box.size, box.get_center(), mesh, Transform3D.IDENTITY, body.get_meta("mass"))
	var home: Transform3D = body.get_meta("home")
	body.collision_layer = 0
	_draw_sack(body, Transform3D(Basis.from_scale(Vector3.ZERO), home.origin))
	_place(b, home)
	_add(b, b.kind, func() -> void:
		body.collision_layer = 1
		_draw_sack(body, home), Callable())


## Das MultiMesh der Zelle entsteht erst in der Nähe, aus derselben Liste.
static func _draw_sack(body: StaticBody3D, xf: Transform3D) -> void:
	var i: int = body.get_meta("cell_index")
	(body.get_meta("cell_list") as Array)[i] = xf
	var mmi: Variant = body.get_parent().get_meta(body.get_meta("cell"), null)
	if mmi != null and is_instance_valid(mmi):
		(mmi as MultiMeshInstance3D).multimesh.set_instance_transform(i, xf)


func _add(b: RigidBody3D, kind: String, restore: Callable, keep: Callable) -> void:
	loose.append({"body": b, "home": b.global_transform, "kind": kind, "restore": restore, "keep": keep, "born": Time.get_ticks_msec()})


func _tidy(me: Vector3, reach: float) -> void:
	for i in range(loose.size() - 1, -1, -1):
		var e: Dictionary = loose[i]
		var home: Transform3D = e["home"]
		if not is_instance_valid(e["body"]):
			loose.remove_at(i)
			gone.append(e)
			continue
		var b: RigidBody3D = e["body"]
		if b.has_meta("carried"):
			continue
		var d := Vector2(b.global_position.x - me.x, b.global_position.z - me.z).length()
		var still := b.global_position.distance_to(home.origin) < 0.05 and b.global_basis.y.y > 0.995 and b.global_basis.z.dot(home.basis.z) > 0.99 and not b.has_meta("hit_at")
		if still and b.linear_velocity.length() < 0.05 and Time.get_ticks_msec() - int(e["born"]) > 400:
			if d > reach or (e["keep"] as Callable).is_valid() and not bool((e["keep"] as Callable).call()):
				b.queue_free()
				loose.remove_at(i)
				(e["restore"] as Callable).call()
		elif d > B.STAND_DROP or b.global_position.y < PhysicsBalance.PROP_KILL_Y:
			b.queue_free()
			loose.remove_at(i)
			gone.append(e)
	for i in range(gone.size() - 1, -1, -1):
		if ((gone[i]["home"] as Transform3D).origin).distance_to(me) > B.STAND_MEND:
			(gone[i]["restore"] as Callable).call()
			gone.remove_at(i)
