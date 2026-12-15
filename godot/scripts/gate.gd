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
	combiner.use_collision = true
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

	if not wing.is_empty():
		var w := _box(Vector3(wing["length"], wing["height"], wing["depth"]),
				Vector3(wing["x"], wing["height"] * 0.5, wing["z"]))
		w.rotation = Vector3(0, deg_to_rad(wing["rot_deg"]), 0)
		_battlement_row(wing["length"], wing["depth"], wing["height"], Vector3(wing["x"], 0, wing["z"]), deg_to_rad(wing["rot_deg"]))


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
