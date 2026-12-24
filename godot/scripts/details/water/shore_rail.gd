extends Node3D
## Geländer und Kaimauer am Rhein (Auftrag 67, docs/wasser.md). Ersetzt die unsichtbare Wand aus `WorldBounds._add_shore`: Das Geländer hält zu
## Fuß auf (man klettert drüber), ein Auto mit genug Tempo bricht hindurch. Dazu Mauer, Treppen und das Schiff als Körper, damit Schwimmer
## irgendwo ankommen. Ein Feld = ein Pfosten und zwei Rohre (MultiMesh), je Feld eine Form am gemeinsamen Körper.

const B := preload("res://scripts/details/water/water_balance.gd")
const STEEL := Color(0.2, 0.23, 0.26)

var sys: Node
var fields: Array[Dictionary] = []          # {xf, len, at, shape, out}
var pieces: Array[RigidBody3D] = []
var broken := 0
var _mm: MultiMesh
var _body: StaticBody3D
var _mat: StandardMaterial3D
var _bent: MultiMesh                        # stehen gebliebene, verbogene Pfosten
var _mend_t := 0.0


func setup(s: Node) -> void:
	sys = s
	name = "Ufer_Gelaender"
	for n in get_tree().get_nodes_in_group("shore_wall"):
		(n as StaticBody3D).collision_layer = 0
	for n in get_tree().get_nodes_in_group("shore_rail"):
		(n as Node3D).visible = false
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = STEEL
	_mat.metallic = 0.4
	_mat.roughness = 0.55
	_build_rail()
	_build_quay()


func _exit_tree() -> void:
	for n in get_tree().get_nodes_in_group("shore_wall"):
		(n as StaticBody3D).collision_layer = 1
	for n in get_tree().get_nodes_in_group("shore_rail"):
		(n as Node3D).visible = true


## Ein Feld der Länge 1 längs X: Pfosten am Anfang, zwei Rohre.
static func field_mesh(post := true, bend := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if post:
		WorldBounds._rail_box(st, Transform3D(Basis.IDENTITY, Vector3(-0.5, 0.62, 0)), Vector3(0.025, 1.05, 0.06))
	var n := 1 if bend == 0.0 else 4
	for h in [0.62, 1.12]:
		for i in n:
			var x0 := -0.5 + float(i) / n
			var x1 := x0 + 1.0 / n
			var z0 := bend * sin((x0 + 0.5) * PI)
			var z1 := bend * sin((x1 + 0.5) * PI)
			var d := Vector3(x1 - x0, 0, z1 - z0)
			var b := Basis(d.normalized(), Vector3.UP, d.normalized().cross(Vector3.UP))
			WorldBounds._rail_box(st, Transform3D(b, Vector3((x0 + x1) * 0.5, h, (z0 + z1) * 0.5)), Vector3(d.length() + 0.004, 0.05, 0.05))
	st.generate_normals()
	return st.commit()


func _build_rail() -> void:
	_body = StaticBody3D.new()
	_body.name = "GelaenderKoerper"
	_body.collision_layer = 1
	add_child(_body)
	for e in WaterArea.edges:
		var n := maxi(1, roundi(float(e["len"]) / B.RAIL_LEN))
		var l: float = float(e["len"]) / n
		var along: Vector3 = e["along"]
		var turn := Basis(along, Vector3.UP, along.cross(Vector3.UP))
		for i in n:
			var at: Vector3 = (e["a"] as Vector3) + along * (l * (i + 0.5)) + (e["land"] as Vector3) * B.RAIL_OFF
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(l + 0.02, B.RAIL_TOP, 0.08)
			cs.shape = box
			cs.transform = Transform3D(turn, at + Vector3(0, B.RAIL_TOP * 0.5, 0))
			_body.add_child(cs)
			fields.append({"xf": Transform3D(turn * Basis.from_scale(Vector3(l, 1, 1)), at), "len": l, "at": at, "land": e["land"], "shape": cs, "out": false})
	_mm = _multi(field_mesh(), fields.size(), "Gelaender_Felder")
	for i in fields.size():
		_mm.set_instance_transform(i, fields[i]["xf"])
	_bent = _multi(_stub_mesh(), 24, "Gelaender_Stummel")
	_bent.visible_instance_count = 0


func _multi(mesh: Mesh, count: int, title: String) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.name = title
	mmi.multimesh = mm
	mmi.material_override = _mat
	add_child(mmi)
	return mm


## Umgeknickter Pfosten mit einem Rest Rohr: liegt übers Wasser hinaus (−Z des Netzes = Wasser, siehe `_break`).
static func _stub_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	WorldBounds._rail_box(st, Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, 0.2, -0.05)), Vector3(0.06, 0.34, 0.06))
	WorldBounds._rail_box(st, Transform3D(Basis(Vector3.RIGHT, -1.25), Vector3(0, 0.44, -0.38)), Vector3(0.06, 0.66, 0.06))
	WorldBounds._rail_box(st, Transform3D(Basis(Vector3.UP, 0.7), Vector3(-0.2, 0.52, -0.55)), Vector3(0.6, 0.05, 0.05))
	st.generate_normals()
	return st.commit()


# ------------------------------------------------------------------------------------------------ Kaimauer, Treppen, Schiff

func _build_quay() -> void:
	var body := StaticBody3D.new()
	body.name = "Kaimauer"
	body.collision_layer = 1
	add_child(body)
	var h: float = B.QUAY_TOP + B.QUAY_DEEP
	for e in WaterArea.edges:
		var along: Vector3 = e["along"]
		var land: Vector3 = e["land"]
		_box(body, Vector3(float(e["len"]) + 0.3, h, 1.2), Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)),
				((e["a"] as Vector3) + (e["b"] as Vector3)) * 0.5 + land * 0.6 + Vector3(0, B.QUAY_TOP - h * 0.5, 0)))
	for x in WaterArea.exits:
		if String(x["kind"]) == "stairs":
			_stairs(body, x)
	_ship(body)


func _box(body: StaticBody3D, size: Vector3, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.transform = xf
	body.add_child(cs)


## Treppe wie in tools/riverside.py: oben eine Platte, dann hinunter nach Norden bis knapp über das Wasser, unten wieder eine Platte.
func _stairs(body: StaticBody3D, x: Dictionary) -> void:
	var top := 0.14
	var low: float = B.LEVEL + 0.25
	var w: float = B.STAIR_W * 0.5
	var u: Vector3 = x["along"]
	var land: Vector3 = x["land"]
	var turn := Transform3D(Basis(u, Vector3.UP, u.cross(Vector3.UP)), (x["mid"] as Vector3) + land * B.STAIR_V)
	var pts := PackedVector3Array()
	for v: float in [-w, w]:
		for p: Vector2 in [Vector2(-3.5, top), Vector2(-2.3, top), Vector2(2.3, low), Vector2(2.3, low - 1.2), Vector2(-3.5, low - 1.2)]:
			pts.append(Vector3(p.x, p.y, v))
	var cs := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	cs.shape = shape
	cs.transform = turn
	body.add_child(cs)
	_box(body, Vector3(1.25, 1.2, B.STAIR_W), turn * Transform3D(Basis.IDENTITY, Vector3(2.9, low - 0.6, 0)))


func _ship(body: StaticBody3D) -> void:
	var ufer: Node = sys.game.find_child("Ufer", true, false) if sys != null and sys.game != null else null
	if ufer == null:
		return
	var mi := ufer.find_child("schiff", true, false) as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	var cs := CollisionShape3D.new()
	cs.shape = mi.mesh.create_trimesh_shape()
	body.add_child(cs)
	cs.global_transform = mi.global_transform


# ------------------------------------------------------------------------------------------------ Durchbrechen

## Vor dem Schritt der Physik: Fährt ein Auto gleich ins Geländer? Dann ist das Feld weg, bevor es dagegenstößt.
func before_car(car: RigidBody3D, delta: float) -> bool:
	var v := car.linear_velocity
	v.y = 0.0
	if v.length() < B.RAIL_BREAK:
		return false
	var size: Vector3 = car.get("size") if car.get("size") is Vector3 else Vector3(1.8, 1.4, 4.4)
	var hit := false
	var half := Vector3(size.x * 0.5, 0.5, size.z * 0.5)
	for c: Vector3 in [Vector3(-half.x, 0.5, -half.z), Vector3(half.x, 0.5, -half.z), Vector3(-half.x, 0.5, half.z), Vector3(half.x, 0.5, half.z), Vector3(0, 0.5, -half.z), Vector3(0, 0.5, half.z)]:
		var p := car.global_transform * c
		if p.y > B.RAIL_TOP + 1.0 or p.y < -0.6:
			continue
		var x := WaterArea.rail_cross(p - v * delta * 2.0, p + v * delta * 3.0)
		if x.is_empty() or v.dot(-(x["land"] as Vector3)) < B.RAIL_BREAK:
			continue
		for i in fields.size():
			var f := fields[i]
			if not bool(f["out"]) and Vector2((f["at"] as Vector3).x - p.x, (f["at"] as Vector3).z - p.z).length() < float(f["len"]) * 0.5 + 0.75:
				_break(i, v)
				hit = true
	if hit:
		car.linear_velocity = Vector3(car.linear_velocity.x * B.RAIL_KEEP, car.linear_velocity.y, car.linear_velocity.z * B.RAIL_KEEP)
		SplashFx.sound(&"rail", car.global_position + Vector3(0, 0.6, 0), 2.0)
		if car.has_method("take_hit"):
			var hurt: float = v.length() * B.RAIL_HURT
			var nose := -half.z if v.dot(-car.global_basis.z) > 0.0 else half.z
			var id := car.get_instance_id()
			(func() -> void:
				var again := instance_from_id(id) as Node3D
				if again != null:
					again.call("take_hit", hurt, again.to_global(Vector3(0, 0.6, nose)), null)).call_deferred()
	return hit


func _break(i: int, vel: Vector3) -> void:
	var f := fields[i]
	f["out"] = true
	broken += 1
	(f["shape"] as CollisionShape3D).set_deferred("disabled", true)
	PhysicsServer3D.body_set_shape_disabled(_body.get_rid(), (f["shape"] as CollisionShape3D).get_index(), true)      # noch in diesem Schritt
	_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), f["at"]))
	_show_stubs()
	if DetailsSystem.level() == 3 and pieces.size() > 2:
		return
	while pieces.size() >= B.RAIL_PIECES:
		var old: RigidBody3D = pieces.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var rb := RigidBody3D.new()
	rb.name = "Gelaenderstueck"
	rb.mass = 22.0
	rb.collision_layer = PhysProps.LAYER
	rb.collision_mask = 1
	rb.set_meta("water_kind", "rail")
	var mi := MeshInstance3D.new()
	mi.mesh = field_mesh(true, 0.12 + 0.06 * (i % 3))
	mi.material_override = _mat
	mi.scale = Vector3(f["len"], 1, 1)
	mi.position.y = -0.6
	rb.add_child(mi)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(float(f["len"]) * 0.9, 0.6, 0.08)
	cs.shape = box
	rb.add_child(cs)
	add_child(rb)
	rb.global_transform = Transform3D((f["xf"] as Transform3D).basis.orthonormalized(), (f["at"] as Vector3) - (f["land"] as Vector3) * 0.5 + Vector3(0, 0.75, 0))
	rb.linear_velocity = vel * 0.8 + Vector3(0, 1.6, 0)
	rb.angular_velocity = (f["land"] as Vector3).cross(Vector3.UP) * 4.0 + Vector3(0, (i % 2) * 3.0 - 1.5, 0)
	pieces.append(rb)


func _show_stubs() -> void:
	var n := 0
	for f in fields:
		if not bool(f["out"]) or n >= _bent.instance_count:
			continue
		var b := (f["xf"] as Transform3D).basis.orthonormalized()
		if b.z.dot(f["land"]) < 0.0:                         # +Z des Netzes ist Land
			b = Basis(-b.x, b.y, -b.z)
		_bent.set_instance_transform(n, Transform3D(b, (f["at"] as Vector3) - (f["xf"] as Transform3D).basis.x * 0.5))
		n += 1
	_bent.visible_instance_count = n


## Weit weg vom Spieler steht es wieder (sonst fehlte es für immer).
func tick(delta: float, player_at: Vector3) -> void:
	_mend_t -= delta
	if broken == 0 or _mend_t > 0.0:
		return
	_mend_t = 2.0
	for f in fields:
		if bool(f["out"]) and (f["at"] as Vector3).distance_to(player_at) > B.RAIL_MEND:
			_mend(f)


func _mend(f: Dictionary) -> void:
	f["out"] = false
	broken -= 1
	(f["shape"] as CollisionShape3D).disabled = false
	_mm.set_instance_transform(fields.find(f), f["xf"])
	_show_stubs()


func clear() -> void:
	for f in fields:
		if bool(f["out"]):
			_mend(f)
	for p in pieces:
		if is_instance_valid(p):
			p.queue_free()
	pieces.clear()
