class_name HomeBau
extends RefCounted
## Ausbau von Wohnung und Treppenhaus: Leisten, Türrahmen, Türen, Fenster, Geländer, Briefkästen (Maße des Hauses, siehe HomeBalance).
## Modelle: tools/home_bau.py -> assets/home/bau.glb (docs/wohnung.md).

const B := preload("res://scripts/home/home_balance.gd")
const Y := HomeBalance.FLOOR_Y


## Ein Stück Leiste von `a` nach `c` (Maße der Wohnung); der Raum liegt links von der Laufrichtung, dorthin schaut sie.
static func _rail(m: ShopModels, key: String, a: Vector2, c: Vector2) -> void:
	var d := c - a
	m.put(key, Vector3((a.x + c.x) * 0.5, Y, (a.y + c.y) * 0.5), atan2(-d.y, d.x), {"scale": Vector3(d.length(), 1, 1)})


## Leisten, Rahmen, Türen, Briefkästen, Fensterbänke, Schalter; die Türblätter hängen in ihren Angeln (`blade`).
static func fill(m: ShopModels, b: RoomBatch, home: Dictionary) -> void:
	var f0 := (B.FLAT_DOOR.x + B.FLAT_DOOR.y) * 0.5
	var k0 := (B.KITCHEN_DOOR.x + B.KITCHEN_DOOR.y) * 0.5
	var b0 := (B.BATH_DOOR.x + B.BATH_DOOR.y) * 0.5
	var oz := B.FLAT.origin.z
	var g := 0.093                       # bis zur Bekleidung der Tür
	m.push(B.FLAT.origin, -PI * 0.5)
	for e: Array in [
			[Vector2(B.ROOM_X0, B.ROOM_Z0), Vector2(B.SPLIT_X, B.ROOM_Z0)], [Vector2(B.ROOM_X0, B.ROOM_Z1), Vector2(B.ROOM_X0, B.ROOM_Z0)],
			[Vector2(B.FLAT_DOOR.x - oz - g, B.ROOM_Z1), Vector2(B.ROOM_X0, B.ROOM_Z1)], [Vector2(B.SLANT.x, B.ROOM_Z1), Vector2(B.FLAT_DOOR.y - oz + g, B.ROOM_Z1)],
			[Vector2(B.SPLIT_X, B.ROOM_Z0), Vector2(B.SPLIT_X, B.KITCHEN_DOOR.x - g)], [Vector2(B.SPLIT_X, B.KITCHEN_DOOR.y + g), Vector2(B.SPLIT_X, 0.58)],
			[Vector2(B.SPLIT_X, 0.58), Vector2(B.SLANT.x, B.ROOM_Z1)],
			[Vector2(B.KITCHEN_X1, B.KITCHEN_Z0), Vector2(B.KITCHEN_X1, B.BATH_DOOR.x - g)], [Vector2(B.KITCHEN_X1, B.BATH_DOOR.y + g), Vector2(B.KITCHEN_X1, B.KITCHEN_Z1)],
			[Vector2(B.KITCHEN_X1, B.KITCHEN_Z1), Vector2(B.KITCHEN_X0, B.KITCHEN_Z1)], [Vector2(B.KITCHEN_X0, B.KITCHEN_Z1), Vector2(B.KITCHEN_X0, B.KITCHEN_DOOR.y + g)]]:
		_rail(m, "bau_leiste", e[0], e[1])
	m.put("bau_zarge_kueche", Vector3((B.SPLIT_X + B.KITCHEN_X0) * 0.5, Y, k0), PI * 0.5)
	m.put("bau_zarge_bad", Vector3((B.KITCHEN_X1 + B.BATH_X0) * 0.5, Y, b0), PI * 0.5)
	# Fensterbänke und Griffe
	for e: Array in [["room", 0.0], ["kitchen", B.KITCHEN_Z1]]:
		var o: Array = home["openings"][e[0]]
		var w := float(o[1]) - float(o[0])
		if e[0] == "room":
			m.push(Vector3(B.SLANT.x, 0, B.SLANT.y), PI * 0.25)
		m.push(Vector3((float(o[0]) + float(o[1])) * 0.5, float(o[2]), e[1]), PI)
		m.put("bau_bank", Vector3(0, 0.012, 0), 0.0, {"scale": Vector3(w + 0.10, 1, 1)})
		m.put("bau_olive", Vector3(0.03, (float(o[3]) - float(o[2])) * 0.42, -0.155))
		m.pop()
		if e[0] == "room":
			m.pop()
	m.pop()
	m.put("bau_zarge_wohnung", Vector3((B.HALL_X1 + B.WALL_X) * 0.5, Y, f0), PI * 0.5)
	# Treppenhaus: Steinsockel, Tür hinten im Gang (zu), Briefkästen, Aushang, Schalter, Matten
	var od: Array = home["openings"]["house_door"]
	for e: Array in [
			[Vector2(B.HALL_X1, B.HALL_Z0), Vector2(B.HALL_X1, B.FLAT_DOOR.x - g)], [Vector2(B.HALL_X1, B.FLAT_DOOR.y + g), Vector2(B.HALL_X1, B.HALL_Z1)],
			[Vector2(B.HALL_X1, B.HALL_Z1), Vector2(float(od[1]) + 0.01, B.HALL_Z1)], [Vector2(float(od[0]) - 0.01, B.HALL_Z1), Vector2(B.HALL_X0, B.HALL_Z1)],
			[Vector2(B.HALL_X0, B.HALL_Z1), Vector2(B.HALL_X0, -1.88)], [Vector2(HomeBuilder.STAIR_X, B.HALL_Z0), Vector2(19.9 - 0.54, B.HALL_Z0)], [Vector2(19.9 + 0.54, B.HALL_Z0), Vector2(B.HALL_X1, B.HALL_Z0)]]:
		_rail(m, "bau_sockel", e[0], e[1])
	for at: Vector3 in [Vector3(19.9, Y, B.HALL_Z0), Vector3(18.0, Y + 1.8, B.HALL_Z0)]:
		m.put("bau_zarge_nachbar", at + Vector3(0, 0, 0.0))
		m.put("bau_tuer_nachbar", at + Vector3(-0.43, 0.01, 0.012))
	for i in 6:
		m.put("bau_briefkasten%d" % i, Vector3(20.75 - (i % 2) * 0.325, Y + 1.52 - floorf(i / 2.0) * 0.297, B.HALL_Z1), PI)
	m.put("bau_aushang", Vector3(B.HALL_X1, Y + 1.55, -2.75), -PI * 0.5)
	m.put("bau_schalter", Vector3(B.HALL_X1, Y + 1.12, B.FLAT_DOOR.x - 0.24), -PI * 0.5)
	m.put("bau_fussmatte", Vector3(20.66, Y, f0), PI * 0.5)
	# Geländer: dünne Stäbe, schwarzer Handlauf, unten in einem Bogen auslaufend
	var iron := Color(0.2, 0.19, 0.17)
	for i in 20:
		var z := -1.96 - i * 0.125
		var y := Y + 0.18 * (floorf(i * 0.5) + 1.0)
		b.box(Vector3(0.014, 0.9 - 0.045 * (1 - i % 2) + 0.05, 0.014), Vector3(HomeBuilder.STAIR_X - 0.03, y + 0.46, z), iron)
	b.rod(Vector3(HomeBuilder.STAIR_X - 0.03, Y + 1.02, -1.85), Vector3(HomeBuilder.STAIR_X - 0.03, Y + 1.8 + 0.98, -4.36), 0.022, 0.022, Color(0.07, 0.06, 0.055), 8)
	b.rod(Vector3(HomeBuilder.STAIR_X - 0.03, Y + 1.02, -1.85), Vector3(HomeBuilder.STAIR_X - 0.03, Y + 0.72, -1.68), 0.022, 0.018, Color(0.07, 0.06, 0.055), 8)
	b.rod(Vector3(HomeBuilder.STAIR_X - 0.03, Y + 0.72, -1.68), Vector3(HomeBuilder.STAIR_X - 0.03, Y, -1.72), 0.016, 0.016, iron, 8)
	b.rod(Vector3(HomeBuilder.STAIR_X - 0.03, Y + 2.78, -4.36), Vector3(HomeBuilder.STAIR_X - 0.03, Y + 2.78, B.HALL_Z0), 0.022, 0.022, Color(0.07, 0.06, 0.055), 8)
	for i in 13:
		b.box(Vector3(0.014, 0.98, 0.014), Vector3(HomeBuilder.STAIR_X - 0.03, Y + 1.8 + 0.49, -4.42 - i * 0.125), iron)
	for i in 10:          # Kantenschutz der Stufen
		b.box(Vector3(HomeBuilder.STAIR_X - B.HALL_X0, 0.012, 0.03), Vector3((HomeBuilder.STAIR_X + B.HALL_X0) * 0.5, Y + 0.18 * (i + 1) + 0.002, -1.915 - i * 0.25), Color(0.2, 0.17, 0.14))


## Türblatt in seiner Angel: das Modell reicht nach +x, für Blätter nach −x steht es gedreht.
static func blade(door: HomeDoor, key: String) -> void:
	hang(door, [[key, Vector3.ZERO, 0.0 if door.side > 0.0 else PI]])


## Ein paar Modelle an einen Knoten hängen: [[Modell, Ort, Drehung], …]
static func hang(parent: Node3D, list: Array, node_name := "Blatt") -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	var m := ShopModels.new(null)
	m.home = true
	m.worn = HomeRooms.WORN
	for e: Array in list:
		m.put(e[0], e[1], e[2])
	m.commit(node)
	HomeRooms.reflect(node, HomeRooms.DOOR_SHINE)
	parent.add_child(node)
	return node


## Fenster: Scheiben, Fensterbänke, Griffe (die Rahmen gehören zum Häuserblock).
static func windows(root: Node3D, home: Dictionary) -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.75, 0.85, 0.9, 0.13)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	glass.metallic_specular = 0.6
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var milk := glass.duplicate() as StandardMaterial3D
	milk.albedo_color = Color(0.8, 0.88, 0.93, 0.8)
	milk.roughness = 0.5
	# [Öffnung, Lage, Innenseite der Wand (z)]: das Fenster in der Schräge des Zimmers und das der Küche, unten Milchglas
	for e: Array in [["room", HomeBuilder.slant_frame(), 0.0], ["kitchen", B.FLAT, B.KITCHEN_Z1]]:
		var o: Array = home["openings"][e[0]]
		var w := float(o[1]) - float(o[0])
		var h := float(o[3]) - float(o[2])
		var mid := (float(o[0]) + float(o[1])) * 0.5
		var z: float = e[2]
		for part: Array in ([[0.7, 0.0, milk], [0.3, 0.7, glass]] if e[0] == "kitchen" else [[1.0, 0.0, glass]]):
			var pane := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(w - 0.06, h * float(part[0]) - 0.06)
			pane.mesh = q
			pane.material_override = part[2]
			pane.transform = (e[1] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(mid, float(o[2]) + h * float(part[1]) + 0.03 + q.size.y * 0.5, z + 0.22))
			pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(pane)
