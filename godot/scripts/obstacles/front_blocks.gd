class_name FrontBlocks
extends RefCounted
## Worum Leute vor den Läden herumgehen (Auftrag 69, docs/hindernisse.md): Auslagen und Aufsteller (`ShopFronts`), die Füße der Sonnenschirme, dazu
## Kisten, Säcke und Stehtische (`Shopfront`). Nichts wird hier an- oder abgemeldet: Alle 0,2 s wird gefragt, was in der Nähe gerade wirklich dasteht.
## Umgestoßen (dann ist es ein Körper aus `physprops`), weggetragen, abends hereingeräumt oder mit dem Laden abgebaut: Es fehlt beim nächsten Mal von selbst.
## Tische und Stühle meldet `_moving_blocks` aus den Einträgen von `PhysProps`.

const B := preload("res://scripts/obstacles/obstacles_balance.gd")

var shops: ShopFronts
var _feet := {}                          # Ständer (`B.STANDS`) -> Umriss am Boden, aus dem Netz gemessen (um die Mitte seines Kastens)
var _last: Array = []                    # was beim letzten Mal dastand, und die Riegel dazu
var _bars: Array = []
var _walls := {}                         # Ort -> Wandpunkt dahinter (oder INF)
var _sacks: Array = []                   # [Körper, Strecke] der beweglichen Dinge aus `Shopfront`: Sie stehen fest, bis jemand sie anstößt


func setup(fronts: ShopFronts, tree: SceneTree, world: Node) -> void:
	shops = fronts
	for n in tree.get_nodes_in_group("movable"):
		var body := n as StaticBody3D
		if body.has_meta("home"):
			_sacks.append([body, WalkBlocks.from_box(body.get_meta("home"), (body.get_meta("mesh") as Mesh).get_aabb())])
	_put_fixed(world)
	if shops != null:
		_measure()


## Stehtische, Zeitungskästen und was `Shopfront` sonst fest auf den Gehweg stellt: einmal eintragen
func _put_fixed(world: Node) -> void:
	var data: Dictionary = (world.get("placement") as Dictionary).get("shopfront", {}) if world != null else {}
	if data.is_empty():
		return
	var scene := (load("res://assets/props/shopfront.glb") as PackedScene).instantiate()
	var list: Array = []
	for it: Array in data["items"]:
		var kind: String = data["kinds"][int(it[0])]
		if not (data["ground"] as Dictionary).has(kind) or (data["movable"] as Dictionary).has(kind):
			continue
		var mi := scene.get_node_or_null(kind) as MeshInstance3D
		if mi != null and mi.mesh.get_aabb().size.y > B.WALK_MIN_HEIGHT * 0.5:      # über eine Fußmatte geht jeder
			list.append(WalkBlocks.from_box(Transform3D(Basis(Vector3.UP, float(it[4])), Vector3(it[1], float(it[3]) + Shopfront.CURB, -float(it[2]))), mi.mesh.get_aabb()))
	scene.free()
	WalkBlocks.put("ladenfront", list)


## Der Kasten einer Auslage ist für Autos gemacht; Füße und Räder stehen teils weiter heraus. Je Art einmal am Netz gemessen (beim Laden)
func _measure() -> void:
	for it: Dictionary in shops.items:
		if not it.get("goods") is Dictionary:
			continue
		var surface := {}
		for s: Array in it["goods"]["solid"]:
			var size := Vector3(s[3], s[4], s[5])
			var kind := FrontThings.stand_kind(size)
			if kind == "" or _feet.has(kind):
				continue
			if surface.is_empty():
				surface = shops._unpack(it["goods"])
			var inv := Transform3D(Basis(Vector3.UP, float(s[6])), Vector3(s[0], s[1], s[2])).affine_inverse()
			var box := AABB(-size * 0.5, size)
			var near := box.grow(0.25)
			for v in int(surface["vertex_count"]):
				var p := ShopFronts._corner(surface, v)
				if p.y < ShopFronts.FLOOR + B.FOOT_HEIGHT:
					p = inv * p
					if near.has_point(p):
						box = box.expand(p)
			_feet[kind] = box


## Was im Umkreis `r` um `me` gerade dasteht, an `list` anhängen, dazu die Riegel über zu engen Lücken. `tables`: Tische, Stühle und Kisten als Strecken.
func collect(tree: SceneTree, me: Vector3, r: float, tables: Array, list: Array) -> void:
	var here: Array = tables
	_standing(tree, me, r, here)
	if here != _last:
		_last = here
		_bars = _close_gaps(here, tree.root.world_3d.direct_space_state)
	list.append_array(here)
	list.append_array(_bars)


## Zwischen Tisch, Stuhl, Schirm und Hauswand bleiben Lücken, in die jemand hineinläuft und nicht mehr herausfindet. Wo keiner hindurchpasst, liegt
## ein Riegel: So wirkt eine Terrasse wie ein einziges Hindernis, und alle gehen außen herum. Wer selbst dorthin will (Gast, Bedienung), ist davon
## nicht betroffen: Was sein Ziel umgibt, zählt in `WalkBlocks.steer` nicht. Der sechste Wert kennzeichnet sie: Für `WalkDetour` gibt es sie nicht, sonst
## käme nie heraus, wer schon dahinter steht.
func _close_gaps(here: Array, space: PhysicsDirectSpaceState3D) -> Array:
	var out: Array = []
	for i in here.size():
		var a: PackedFloat32Array = here[i]
		var a0 := Vector2(a[0], a[1])
		var a1 := Vector2(a[2], a[3])
		for k in range(i + 1, here.size()):
			var b: PackedFloat32Array = here[k]
			if absf(a[0] - b[0]) > 4.0 or absf(a[1] - b[1]) > 4.0:
				continue
			var c := Geometry2D.get_closest_points_between_segments(a0, a1, Vector2(b[0], b[1]), Vector2(b[2], b[3]))
			var gap := c[0].distance_to(c[1]) - a[4] - b[4]
			if gap > -0.1 and gap < B.WALK_GAP:
				out.append(PackedFloat32Array([c[0].x, c[0].y, c[1].x, c[1].y, minf(a[4], b[4]) * 0.8, 1.0]))
		var mid := (a0 + a1) * 0.5
		var wall := _wall_behind(mid, space)
		if wall != Vector2.INF:
			var near := Geometry2D.get_closest_point_to_segment(wall, a0, a1)
			if near.distance_to(wall) - a[4] < B.WALK_GAP:
				out.append(PackedFloat32Array([near.x, near.y, wall.x, wall.y, minf(a[4], 0.3), 1.0]))
	return out


## Hauswand hinter einem Ding, quer zur nächsten Ladenfront gesucht; INF, wenn dort keine nahe ist
func _wall_behind(at: Vector2, space: PhysicsDirectSpaceState3D) -> Vector2:
	var key := Vector2i(roundi(at.x * 10.0), roundi(at.y * 10.0))
	if _walls.has(key):
		return _walls[key]
	var best := 20.0
	var back := Vector3.ZERO
	for it: Dictionary in shops.items:
		var d := Vector2(float(it["x"]), float(it["z"])).distance_to(at)
		if d < best:
			best = d
			back = Basis(Vector3.UP, float(it["yaw"])) * Vector3.FORWARD
	var wall := Vector2.INF
	if back != Vector3.ZERO:
		var from := Vector3(at.x, 1.6, at.y)                     # über Tischen und Auslagen hinweg
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + back * 2.6, 1))
		if not hit.is_empty():
			wall = Vector2(hit["position"].x, hit["position"].z)
	_walls[key] = wall
	return wall


func _standing(tree: SceneTree, me: Vector3, r: float, list: Array) -> void:
	for e: Array in _sacks:
		var body: StaticBody3D = e[0]
		if body.collision_layer != 0 and _near(body.global_position, me, r):
			list.append(e[1])
	if shops == null:
		return
	for p: Dictionary in shops.parasols:
		var at: Vector3 = (p["xf"] as Transform3D).origin
		if not p["hidden"] and _near(at, me, r):
			list.append(PackedFloat32Array([at.x, at.z, at.x, at.z, B.PARASOL_FOOT]))
	for n in tree.get_nodes_in_group("front_goods"):
		var solid := n as StaticBody3D
		if not (solid.get_parent() as Node3D).visible or not _near(solid.global_position, me, r + 4.0):
			continue
		for c in solid.get_children():
			var cs := c as CollisionShape3D
			if cs == null or cs.disabled:
				continue
			var size := (cs.shape as BoxShape3D).size
			list.append(WalkBlocks.from_box(cs.global_transform, _feet.get(FrontThings.stand_kind(size), AABB(-size * 0.5, size))))


static func _near(a: Vector3, b: Vector3, r: float) -> bool:
	return absf(a.x - b.x) < r and absf(a.z - b.z) < r
