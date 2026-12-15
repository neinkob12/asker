class_name Severinstor
extends Node3D
## Die Severinstorburg: Torbau mit Durchfahrt, Turm mit Zinnen, zwei Flankentürme, Rest der Stadtmauer.
## Kein Nachbau Stein für Stein, aber die Silhouette, an der man den Platz erkennt.
## Lokale Achsen: X quer zur Durchfahrt, Z entlang der Durchfahrt (+Z = Feldseite), Y nach oben.

var stone: ShaderMaterial
var slate: StandardMaterial3D
var combiner: CSGCombiner3D


func build(width: float = 15.0, depth: float = 11.0, wing: Dictionary = {}) -> void:
	stone = ShaderMaterial.new()
	stone.shader = Mats.shader("stone")
	slate = StandardMaterial3D.new()
	slate.albedo_color = Color(0.17, 0.19, 0.22)
	slate.roughness = 0.75

	combiner = CSGCombiner3D.new()
	combiner.use_collision = false     # Kollision aus festen Körpern (_build_solids), das Netz der CSG ließ an Ecken durch
	add_child(combiner)

	var base_h := 11.5
	var tower_w := width * 0.72
	var tower_d := depth * 0.8
	var tower_h := 15.5

	_box(Vector3(width, base_h, depth), Vector3(0, base_h * 0.5, 0))
	_box(Vector3(tower_w, tower_h, tower_d), Vector3(0, base_h + tower_h * 0.5, 0))
	# Durchfahrt: Kasten plus Halbrund (Spitzbogen im Original, hier rund)
	var arch_w := 4.4
	var spring := 4.2
	_cut_box(Vector3(arch_w, spring, depth + 2.0), Vector3(0, spring * 0.5, 0))
	var cyl := CSGCylinder3D.new()
	cyl.radius = arch_w * 0.5
	cyl.height = depth + 2.0
	cyl.sides = 24
	cyl.operation = CSGShape3D.OPERATION_SUBTRACTION
	cyl.material = stone
	cyl.rotation = Vector3(PI * 0.5, 0, 0)
	cyl.position = Vector3(0, spring, 0)
	combiner.add_child(cyl)
	# Schießscharten auf der Feldseite und zur Stadt
	for z in [-1.0, 1.0]:
		for x in [-width * 0.28, 0.0, width * 0.28]:
			if absf(x) < 0.01:
				continue
			_cut_box(Vector3(0.35, 1.5, 1.2), Vector3(x, 8.5, z * (depth * 0.5)))
		for x in [-tower_w * 0.25, tower_w * 0.25]:
			_cut_box(Vector3(0.4, 1.8, 1.2), Vector3(x, base_h + 7.0, z * (tower_d * 0.5)))
	# Flankentürme an der Feldseite
	for sx in [-1.0, 1.0]:
		var t := CSGCylinder3D.new()
		t.radius = 2.7
		t.height = 9.5
		t.sides = 20
		t.position = Vector3(sx * (width * 0.5 + 0.4), 4.75, depth * 0.5 - 0.3)
		t.material = stone
		combiner.add_child(t)
		var cone := CSGCylinder3D.new()
		cone.radius = 3.1
		cone.height = 4.2
		cone.cone = true
		cone.sides = 20
		cone.position = Vector3(sx * (width * 0.5 + 0.4), 9.5 + 2.1, depth * 0.5 - 0.3)
		cone.material = slate
		combiner.add_child(cone)
	# Dach auf dem Turm: flache Pyramide aus Schiefer
	var roof := CSGCylinder3D.new()
	roof.radius = maxf(tower_w, tower_d) * 0.62
	roof.height = 4.0
	roof.cone = true
	roof.sides = 4
	roof.rotation = Vector3(0, PI * 0.25, 0)
	roof.position = Vector3(0, base_h + tower_h + 2.0, 0)
	roof.material = slate
	combiner.add_child(roof)

	_battlements(width, depth, base_h, 0.0, 0.0)
	_battlements(tower_w, tower_d, base_h + tower_h - 2.6, 0.0, 0.0, true)

	_build_solids(width, depth, base_h, spring, arch_w * 0.5, tower_w, tower_d, tower_h, wing)

	if not wing.is_empty():
		var w := _box(Vector3(wing["length"], wing["height"], wing["depth"]),
				Vector3(wing["x"], wing["height"] * 0.5, wing["z"]))
		w.rotation = Vector3(0, deg_to_rad(wing["rot_deg"]), 0)
		_battlement_row(wing["length"], wing["depth"], wing["height"], Vector3(wing["x"], 0, wing["z"]), deg_to_rad(wing["rot_deg"]))


## Feste Körper des Tors aus Quadern und Zylindern: Torbau mit offener Durchfahrt (der Bogen als Stufen von 20 cm),
## Turm, Flankentürme, Mauerflügel. Alles konvex, deshalb rutscht die Kapsel des Spielers nirgends durch.
func _build_solids(width: float, depth: float, base_h: float, spring: float, arch_r: float, tower_w: float, tower_d: float,
		tower_h: float, wing: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.name = "BurgSolids"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var half := width * 0.5
	# Seitenblöcke neben der Durchfahrt bis zum Bogenansatz
	for sx in [-1.0, 1.0]:
		_solid_box(body, Vector3(half - arch_r, spring, depth), Vector3(sx * (arch_r + (half - arch_r) * 0.5), spring * 0.5, 0))
	# Bogen: Stufen, die Öffnung wird nach oben enger
	var step := 0.2
	var y := spring
	while y < spring + arch_r - 0.001:
		var yc := y + step * 0.5
		var open := sqrt(maxf(arch_r * arch_r - (yc - spring) * (yc - spring), 0.0))
		for sx in [-1.0, 1.0]:
			_solid_box(body, Vector3(half - open, step, depth), Vector3(sx * (open + (half - open) * 0.5), y + step * 0.5, 0))
		y += step
	# über dem Bogen bis zur Oberkante des Torbaus, darauf der Turm
	var top := spring + arch_r
	_solid_box(body, Vector3(width, base_h - top, depth), Vector3(0, top + (base_h - top) * 0.5, 0))
	_solid_box(body, Vector3(tower_w, tower_h, tower_d), Vector3(0, base_h + tower_h * 0.5, 0))
	for sx in [-1.0, 1.0]:
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 2.7
		cyl.height = 9.5
		cs.shape = cyl
		cs.position = Vector3(sx * (half + 0.4), 4.75, depth * 0.5 - 0.3)
		body.add_child(cs)
	if not wing.is_empty():
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(wing["length"], wing["height"], wing["depth"])
		cs.shape = bs
		cs.position = Vector3(wing["x"], wing["height"] * 0.5, wing["z"])
		cs.rotation = Vector3(0, deg_to_rad(wing["rot_deg"]), 0)
		body.add_child(cs)


func _solid_box(body: StaticBody3D, size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	body.add_child(cs)


func _box(size: Vector3, pos: Vector3) -> CSGBox3D:
	var b := CSGBox3D.new()
	b.size = size
	b.position = pos
	b.material = stone
	combiner.add_child(b)
	return b


func _cut_box(size: Vector3, pos: Vector3) -> void:
	var b := CSGBox3D.new()
	b.size = size
	b.position = pos
	b.operation = CSGShape3D.OPERATION_SUBTRACTION
	b.material = stone     # die Schnittfläche (Innenwand der Durchfahrt) bekommt den Stein des Tors
	combiner.add_child(b)


## Zinnenkranz: abwechselnd Zinne und Lücke auf dem Umriss eines Rechtecks (nur Optik, ohne eigene Kollision).
func _battlements(w: float, d: float, y: float, ox: float, oz: float, tower: bool = false) -> void:
	var step := 1.8
	var count_x := int(w / step)
	var count_z := int(d / step)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.9, 1.1, 0.9)
	for i in range(count_x + 1):
		var x := -w * 0.5 + 0.45 + i * (w - 0.9) / maxf(count_x, 1)
		if i % 2 == 0:
			_merlon(mesh, Vector3(ox + x, y + 0.55, oz - d * 0.5 + 0.45))
			_merlon(mesh, Vector3(ox + x, y + 0.55, oz + d * 0.5 - 0.45))
	for k in range(1, count_z):
		var z := -d * 0.5 + 0.45 + k * (d - 0.9) / maxf(count_z, 1)
		if k % 2 == 0:
			_merlon(mesh, Vector3(ox - w * 0.5 + 0.45, y + 0.55, oz + z))
			_merlon(mesh, Vector3(ox + w * 0.5 - 0.45, y + 0.55, oz + z))


func _battlement_row(length: float, dep: float, h: float, centre: Vector3, rot: float) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.9, 1.0, 0.9)
	var n := int(length / 1.8)
	for i in range(n + 1):
		if i % 2 == 1:
			continue
		var x := -length * 0.5 + 0.45 + i * (length - 0.9) / maxf(n, 1)
		for zz in [-dep * 0.5 + 0.45, dep * 0.5 - 0.45]:
			var local := Vector3(x, h + 0.5, zz).rotated(Vector3.UP, rot)
			_merlon(mesh, centre + local, rot)


func _merlon(mesh: BoxMesh, pos: Vector3, rot: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = stone
	mi.position = pos
	mi.rotation.y = rot
	add_child(mi)


## Mauerblock für den Teil des Grundrisses, den das Tor nicht deckt (tools/burg.py): massiv, mit Kollision.
## `rings` sind Umrisse in Daten-Koordinaten (x Osten, y Norden, flache Listen), Godot-Lage x = x, z = -y.
static func build_fill(rings: Array, base_y: float, height: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Burgmauer"
	var stone_mat := ShaderMaterial.new()
	stone_mat.shader = Mats.shader("stone")
	for flat in rings:
		var pts := PackedVector2Array()
		for i in range(0, flat.size(), 2):
			pts.append(Vector2(flat[i], -flat[i + 1]))     # (x, z) in Godot
		var tri := Geometry2D.triangulate_polygon(pts)
		if tri.is_empty():
			push_warning("Burgmauer: Umriss lässt sich nicht zerlegen")
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Dach: Godot zählt im Uhrzeigersinn als Vorderseite, also muss (b-a) x (c-a) nach unten zeigen, die Normale nach oben.
		for k in range(0, tri.size(), 3):
			var a := Vector3(pts[tri[k]].x, height, pts[tri[k]].y)
			var b := Vector3(pts[tri[k + 1]].x, height, pts[tri[k + 1]].y)
			var c := Vector3(pts[tri[k + 2]].x, height, pts[tri[k + 2]].y)
			if (b - a).cross(c - a).y > 0.0:
				var t := b
				b = c
				c = t
			for v in [a, b, c]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(v.x, v.z))
				st.add_vertex(v)
		# Wände: Normale nach außen (vom Inneren des Umrisses weg).
		var inside := Vector2.ZERO
		for p in pts:
			inside += p
		inside /= pts.size()
		for i in pts.size():
			var p0 := pts[i]
			var p1 := pts[(i + 1) % pts.size()]
			var edge := p1 - p0
			if edge.length() < 0.01:
				continue
			var n2 := Vector2(edge.y, -edge.x).normalized()
			if Geometry2D.is_point_in_polygon(p0 + edge * 0.5 + n2 * 0.05, pts):
				n2 = -n2
			var n := Vector3(n2.x, 0, n2.y)
			var q := [Vector3(p0.x, 0, p0.y), Vector3(p1.x, 0, p1.y), Vector3(p1.x, height, p1.y), Vector3(p0.x, height, p0.y)]
			var order := [0, 1, 2, 0, 2, 3]
			if (q[1] - q[0]).cross(q[2] - q[0]).dot(n) > 0.0:
				order = [0, 2, 1, 0, 3, 2]
			for idx in order:
				st.set_normal(n)
				st.set_uv(Vector2(q[idx].x + q[idx].z, q[idx].y))
				st.add_vertex(q[idx])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = stone_mat
		root.add_child(mi)
		mi.create_trimesh_collision()
	root.position = Vector3(0, base_y, 0)
	return root
