class_name HomeBau
extends RefCounted
## Ausbau von Wohnung und Treppenhaus: Leisten, Türrahmen, Türen, Fenster, Geländer, Briefkästen (Maße des Hauses, siehe HomeBalance).
## Modelle: tools/home_bau.py -> assets/home/bau.glb (docs/wohnung.md).

const B := preload("res://scripts/home/home_balance.gd")
const Y := HomeBalance.FLOOR_Y


## Fußleisten, Türrahmen, Geländer, Briefkästen.
static func fill(m: ShopModels, b: RoomBatch, home: Dictionary) -> void:
	var sk := Color(0.92, 0.91, 0.87)
	var y1 := Y + 0.12
	var t := 0.018
	HomeBuilder.flat_push(b)
	for e: Array in [
			[Vector3(B.ROOM_X0, Y, B.ROOM_Z0), Vector3(B.SPLIT_X, y1, B.ROOM_Z0 + t)], [Vector3(B.ROOM_X0, Y, B.ROOM_Z0), Vector3(B.ROOM_X0 + t, y1, B.ROOM_Z1)],
			[Vector3(B.ROOM_X0, Y, B.ROOM_Z1 - t), Vector3(B.FLAT_DOOR.x - B.FLAT.origin.z - 0.1, y1, B.ROOM_Z1)],
			[Vector3(B.FLAT_DOOR.y - B.FLAT.origin.z + 0.1, Y, B.ROOM_Z1 - t), Vector3(B.SLANT.x, y1, B.ROOM_Z1)],
			[Vector3(B.SPLIT_X - t, Y, B.ROOM_Z0), Vector3(B.SPLIT_X, y1, B.KITCHEN_DOOR.x - 0.1)], [Vector3(B.SPLIT_X - t, Y, B.KITCHEN_DOOR.y + 0.1), Vector3(B.SPLIT_X, y1, 0.58)],
			[Vector3(B.KITCHEN_X1 - t, Y, B.KITCHEN_Z0), Vector3(B.KITCHEN_X1, y1, B.BATH_DOOR.x - 0.1)], [Vector3(B.KITCHEN_X1 - t, Y, B.BATH_DOOR.y + 0.1), Vector3(B.KITCHEN_X1, y1, B.KITCHEN_Z1)],
			[Vector3(B.KITCHEN_X0, Y, B.KITCHEN_Z1 - t), Vector3(B.KITCHEN_X1, y1, B.KITCHEN_Z1)], [Vector3(B.KITCHEN_X0, Y, B.KITCHEN_DOOR.y + 0.1), Vector3(B.KITCHEN_X0 + t, y1, B.KITCHEN_Z1)]]:
		var a: Vector3 = e[0]
		var c: Vector3 = e[1]
		b.box((c - a).abs(), (a + c) * 0.5, sk)
	HomeBuilder.slant_push(b)
	b.box(Vector3(B.SLANT_LEN, 0.12, t), Vector3(B.SLANT_LEN * 0.5, Y + 0.06, -t * 0.5), sk)
	b.pop()
	b.pop()
	# Türrahmen: [Mitte x, Mitte z, lichte Breite, Höhe, in den Maßen des Hauses?, Wanddicke, Farbe]
	var fr := Color(0.92, 0.91, 0.87)
	var f0 := (B.FLAT_DOOR.x + B.FLAT_DOOR.y) * 0.5
	var k0 := (B.KITCHEN_DOOR.x + B.KITCHEN_DOOR.y) * 0.5
	var b0 := (B.BATH_DOOR.x + B.BATH_DOOR.y) * 0.5
	for f: Array in [[(B.KITCHEN_X1 + B.BATH_X0) * 0.5, b0, B.BATH_DOOR.y - B.BATH_DOOR.x, 2.05, false, 0.17, Color(0.93, 0.84, 0.66)], [(B.SPLIT_X + B.KITCHEN_X0) * 0.5, k0, B.KITCHEN_DOOR.y - B.KITCHEN_DOOR.x, 2.1, false, 0.17, fr],
			[(B.HALL_X1 + B.WALL_X) * 0.5, f0, B.FLAT_DOOR.y - B.FLAT_DOOR.x, 2.12, true, 0.47, HomeBuilder.HALL_DOOR]]:
		if f[4]:                         # Wohnungstür: Maße des Hauses
			b.push(Vector3(f[0], Y, f[1]), PI * 0.5)
		else:
			b.push(B.FLAT * Vector3(f[0], Y, f[1]), 0.0)
		var w: float = f[2]
		var h: float = f[3]
		var d: float = float(f[5]) + 0.02
		for s: float in [-1.0, 1.0]:
			b.box(Vector3(0.02, h, d), Vector3(s * (w * 0.5 - 0.009), h * 0.5, 0), f[6])
			for z: float in [-1.0, 1.0]:
				b.box(Vector3(0.11, h + 0.11, 0.022), Vector3(s * (w * 0.5 + 0.05), (h + 0.11) * 0.5, z * d * 0.5), f[6])
		b.box(Vector3(w, 0.02, d), Vector3(0, h - 0.008, 0), f[6])
		for z: float in [-1.0, 1.0]:
			b.box(Vector3(w, 0.11, 0.022), Vector3(0, h + 0.055, z * d * 0.5), f[6])
		b.pop()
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
	# Tür des Nachbarn auf dem Podest und hinten im Gang (zu)
	for p: Array in [[Vector3(18.0, Y + 1.8 + 1.0, B.HALL_Z0 + 0.03), 0.0], [Vector3(19.9, Y + 1.0, B.HALL_Z0 + 0.03), 0.0]]:
		b.push(p[0], p[1])
		b.box(Vector3(1.06, 2.12, 0.04), Vector3(0, 0.03, -0.01), HomeBuilder.HALL_DOOR)
		b.box(Vector3(0.86, 2.0, 0.05), Vector3.ZERO, HomeBuilder.HALL_DOOR.darkened(0.12))
		for x: float in [-0.2, 0.2]:
			b.box(Vector3(0.28, 0.9, 0.012), Vector3(x, 0.4, 0.028), HomeBuilder.HALL_DOOR.darkened(0.03))
			b.box(Vector3(0.28, 0.55, 0.012), Vector3(x, -0.55, 0.028), HomeBuilder.HALL_DOOR.darkened(0.03))
		b.box(Vector3(0.12, 0.02, 0.03), Vector3(0.33, 0.02, 0.05), Color(0.7, 0.62, 0.42))
		b.pop()
	# Briefkästen an der Hofwand rechts neben der Haustür
	for i in 6:
		var at := Vector3(20.38 + (i % 2) * 0.33, Y + 1.5 - floorf(i / 2.0) * 0.3, B.HALL_Z1 - 0.07)
		b.box(Vector3(0.31, 0.28, 0.13), at, Color(0.55, 0.57, 0.58))
		b.box(Vector3(0.22, 0.03, 0.01), at + Vector3(0, 0.07, -0.068), Color(0.12, 0.12, 0.13))
		b.box(Vector3(0.12, 0.03, 0.01), at + Vector3(0, -0.02, -0.068), Color(0.92, 0.91, 0.85))
	# Lampe, Fußmatte vor der Wohnungstür
	b.cyl(0.13, 0.17, 0.1, Vector3(19.5, B.HALL_H - 0.1, -2.4), Color(1.0, 0.86, 0.6), 1.7, 14)
	b.box(Vector3(0.42, 0.015, 0.72), Vector3(20.68, Y + 0.008, f0), Color(0.22, 0.19, 0.16))
	# Fensterbänke und Griffe
	var white := Color(0.93, 0.93, 0.9)
	for e: Array in [["room", 0.0], ["kitchen", B.KITCHEN_Z1]]:
		var o: Array = home["openings"][e[0]]
		var h := float(o[3]) - float(o[2])
		HomeBuilder.flat_push(b)
		if e[0] == "room":
			HomeBuilder.slant_push(b)
		b.push(Vector3((float(o[0]) + float(o[1])) * 0.5, 0, e[1]), PI * 0.5)        # nach innen: +x'
		b.box(Vector3(0.24, 0.035, float(o[1]) - float(o[0]) + 0.12), Vector3(-0.04, float(o[2]) - 0.01, 0), white)
		b.box(Vector3(0.03, 0.11, 0.022), Vector3(-0.17, float(o[2]) + h * 0.36, 0.02), Color(0.75, 0.75, 0.77))
		b.pop()
		if e[0] == "room":
			b.pop()
		b.pop()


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
