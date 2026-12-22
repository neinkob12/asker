class_name RoomBaeckereiCafe
extends RefCounted
## Bäckerei mit Café-Bereich (Auftrag 56), nach dem Eckladen an der Bonner Straße gedacht: lange dunkle Theke mit Glasaufsatz, Brotwand aus
## Holz mit leuchtender Ähre, Sitzbank an der Wand, Tische am Fenster, Holzlatten an der Decke, viele warme Hängelampen.

const DARK_WOOD := Color(0.24, 0.17, 0.12)
const OAK := Color(0.66, 0.48, 0.3)
const AMBER := Color(0.96, 0.64, 0.2)


## Leuchtende Ähre an der Wand (Zeichen des Hauses, erfunden).
static func _ear(b: RoomBatch, pos: Vector3, s: float) -> void:
	b.box(Vector3(0.035, 1.0, 0.03) * s, pos, AMBER, 1.3, false)
	for i in 5:
		for side in [-1.0, 1.0]:
			b.sphere(0.075 * s, pos + Vector3(side * 0.1 * s, (-0.05 + i * 0.13) * s, 0.01), AMBER, Vector3(0.75, 1.5, 0.4), 1.3, 6, 3)
	b.sphere(0.075 * s, pos + Vector3(0, 0.64 * s, 0.01), AMBER, Vector3(0.75, 1.6, 0.4), 1.3, 6, 3)


static func _cup(b: RoomBatch, p: Vector3) -> void:
	b.cyl(0.07, 0.07, 0.012, p, Color(0.95, 0.94, 0.9), 0.0, 8)
	b.cyl(0.032, 0.042, 0.065, p + Vector3(0, 0.012, 0), Color(0.95, 0.94, 0.9), 0.0, 7)
	b.cyl(0.036, 0.036, 0.004, p + Vector3(0, 0.074, 0), Color(0.36, 0.22, 0.13), 0.0, 7)


static func _cafe_table(b: RoomBatch, pos: Vector3, seat: Color, rng: RandomNumberGenerator, sp: Array, bench_side := 0.0) -> void:
	RoomProps.table(b, pos, Vector2(0.72, 0.72), OAK, false, true)
	for s in [-1.0, 1.0]:
		if s == bench_side:
			continue
		RoomProps.chair(b, pos + Vector3(s * 0.62, 0, 0), -s * PI / 2.0, seat)
	if rng.randf() < 0.75:
		_cup(b, pos + Vector3(-0.15, 0.755, 0.1))
	if rng.randf() < 0.5:
		b.cyl(0.09, 0.09, 0.012, pos + Vector3(0.14, 0.755, -0.08), Color(0.95, 0.94, 0.9), 0.0, 9)
		b.sphere(0.045, pos + Vector3(0.14, 0.79, -0.08), RoomBaeckerei.CRUST, Vector3(1.3, 0.7, 0.9), 0.0, 6, 3)
	b.cyl(0.03, 0.03, 0.1, pos + Vector3(0.02, 0.755, 0.0), Color(0.85, 0.88, 0.86), 0.0, 6)
	b.sphere(0.04, pos + Vector3(0.02, 0.9, 0.0), Color(0.45, 0.6, 0.35), Vector3.ONE, 0.0, 6, 3)
	if bench_side == 0.0:
		sp.append({"pos": pos + Vector3(0.62, 0, 0), "yaw": -PI / 2.0, "act": "sit"})


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 9.0
	var d := 7.6
	var h := 3.2
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.86, 0.78, 0.66), Color(0.74, 0.7, 0.62), Color(0.9, 0.86, 0.78)][v]
	var seat: Color = [Color(0.55, 0.28, 0.16), Color(0.28, 0.36, 0.32), Color(0.34, 0.26, 0.22)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, Color(0.5, 0.44, 0.37), Color(0.46, 0.4, 0.33), Color(0.28, 0.24, 0.2), 0.6],
		"wall": [11, wall_c, DARK_WOOD.lightened(0.12), DARK_WOOD, 0.16, 1.0],
		"ceil": [7, Color(0.36, 0.3, 0.25), Color(0.4, 0.33, 0.27), Color(0.2, 0.17, 0.14), 0.6]}, rng)
	var st := []
	var sp := []
	var flip := -1.0 if rng.randf() < 0.5 else 1.0        # Café-Bereich links (1) oder rechts (-1)
	var cx := flip * 1.3
	var cz := -1.35

	# Theke mit Glasaufsatz: Kuchen unten, Teilchen oben, Preisschilder
	var reg := RoomProps.counter(b, Vector3(cx, 0, cz), 5.2, DARK_WOOD, Color(0.2, 0.19, 0.18))
	for i in 5:                           # beleuchtete Vitrine in der Thekenfront
		b.box(Vector3(0.9, 0.5, 0.02), Vector3(cx - 2.08 + i * 1.04, 0.62, cz + 0.37), Color(0.95, 0.82, 0.58), 0.55, false)
		for k in 4:
			b.sphere(0.07, Vector3(cx - 2.4 + i * 1.04 + k * 0.21, 0.5, cz + 0.385), RoomBaeckerei.CRUST.lerp(Color(0.88, 0.68, 0.38), rng.randf()), Vector3(1.2, 0.8, 0.35), 0.0, 6, 3)
			b.sphere(0.055, Vector3(cx - 2.4 + i * 1.04 + k * 0.21, 0.74, cz + 0.385), RoomBaeckerei.CRUST.lerp(Color(0.9, 0.7, 0.4), rng.randf()), Vector3(1.4, 0.7, 0.35), 0.0, 6, 3)
	for part in [[-1.55, 1.9], [1.95, 1.1]]:                 # links und rechts der Kasse
		var px: float = cx + float(part[0])
		var pw: float = part[1]
		b.box(Vector3(pw, 0.02, 0.5), Vector3(px, 1.5, cz + 0.05), Color(0.8, 0.9, 0.95), 0.25)
		b.box(Vector3(pw - 0.06, 0.02, 0.4), Vector3(px, 1.28, cz + 0.05), Color(0.92, 0.92, 0.9))
		for sx in [-pw / 2.0, pw / 2.0]:
			b.box(Vector3(0.025, 0.44, 0.5), Vector3(px + sx, 1.28, cz + 0.05), Color(0.7, 0.78, 0.8), 0.1, false)
		var n := int(pw / 0.27)
		for i in n:
			var x := px - pw / 2.0 + 0.16 + i * 0.27
			RoomBaeckerei._cake(b, Vector3(x, 1.075, cz + 0.08), rng)
			RoomBaeckerei._bread(b, Vector3(x, 1.295, cz + 0.05), 4 if i % 2 == 0 else 3, rng)
			b.box(Vector3(0.09, 0.055, 0.01), Vector3(x, 1.34, cz + 0.27), Color(0.12, 0.12, 0.12), 0.0, false)

	# Brotwand: schräge Holzfächer mit Laiben, darüber Ähre und Name
	var bw := 4.6
	b.box(Vector3(bw, 2.0, 0.05), Vector3(cx, 1.25, -d / 2.0 + 0.05), OAK.lightened(0.18), 0.12, false)
	b.solid(Vector3(bw, 2.2, 0.4), Vector3(cx, 1.1, -d / 2.0 + 0.2))
	b.box(Vector3(bw, 0.5, 0.42), Vector3(cx, 0.25, -d / 2.0 + 0.21), DARK_WOOD, 0.0, false)
	for r in 4:
		var y := 0.62 + r * 0.42
		b.box(Vector3(bw, 0.03, 0.36), Vector3(cx, y, -d / 2.0 + 0.22), OAK)
		b.box(Vector3(bw, 0.06, 0.02), Vector3(cx, y + 0.02, -d / 2.0 + 0.41), OAK.lightened(0.12), 0.0, false)
		b.box(Vector3(bw - 0.1, 0.02, 0.02), Vector3(cx, y + 0.38, -d / 2.0 + 0.1), Color(1.0, 0.86, 0.62), 1.6, false)
		for i in 15:
			RoomBaeckerei._bread(b, Vector3(cx - bw / 2.0 + 0.2 + i * 0.3, y + 0.015, -d / 2.0 + 0.24), r % 2 if r < 3 else 2, rng)
	RoomProps.title_sign(root, b, title, Vector3(cx + 0.25, 2.62, -d / 2.0 + 0.1), DARK_WOOD.lerp(accent, 0.25), 3.4)
	_ear(b, Vector3(cx - 1.85, 2.5, -d / 2.0 + 0.1), 0.5)

	# Kaffee: Siebträger, Tassen, Mühle auf dem Rückbuffet neben der Brotwand
	var kx := -flip * 1.95
	b.box(Vector3(1.4, 0.92, 0.55), Vector3(kx, 0.46, -d / 2.0 + 0.3), DARK_WOOD, 0.0, false)
	b.solid(Vector3(1.4, 0.92, 0.55), Vector3(kx, 0.46, -d / 2.0 + 0.3))
	b.box(Vector3(0.75, 0.42, 0.45), Vector3(kx - 0.2, 1.13, -d / 2.0 + 0.3), Color(0.74, 0.76, 0.78))
	b.box(Vector3(0.75, 0.05, 0.47), Vector3(kx - 0.2, 1.36, -d / 2.0 + 0.3), Color(0.16, 0.16, 0.17))
	for i in 5:
		_cup(b, Vector3(kx - 0.46 + i * 0.13, 1.385, -d / 2.0 + 0.3))
	b.cyl(0.07, 0.09, 0.25, Vector3(kx + 0.42, 0.92, -d / 2.0 + 0.3), Color(0.15, 0.15, 0.16), 0.0, 8)
	b.cyl(0.09, 0.06, 0.16, Vector3(kx + 0.42, 1.17, -d / 2.0 + 0.3), Color(0.5, 0.34, 0.2), 0.0, 8)
	RoomProps.menu_board(root, b, Vector3(kx, 2.15, -d / 2.0 + 0.05), ["Kaffee 2,60", "Milchkaffee 3,40", "Kakao 3,20", "Frühstück 7,90"], 0.0, Vector2(1.5, 0.95),
			Color(0.1, 0.1, 0.1), OAK)

	# Café-Bereich: Bank an der Seitenwand mit Kissen, Tische davor und am Fenster
	var bx := -flip * (w / 2.0 - 0.3)
	b.box(Vector3(0.55, 0.42, 4.2), Vector3(bx, 0.21, 0.6), DARK_WOOD, 0.0, false)
	b.box(Vector3(0.55, 0.08, 4.2), Vector3(bx, 0.46, 0.6), seat)
	b.box(Vector3(0.12, 0.55, 4.2), Vector3(bx - flip * 0.2, 0.8, 0.6), seat.darkened(0.12))
	b.solid(Vector3(0.55, 0.5, 4.2), Vector3(bx, 0.25, 0.6))
	for i in 4:
		b.box(Vector3(0.12, 0.32, 0.36), Vector3(bx - flip * 0.08, 0.68, -1.0 + i * 1.05), [AMBER.darkened(0.1), Color(0.88, 0.84, 0.74)][i % 2])
	for i in 3:
		_cafe_table(b, Vector3(bx + flip * 0.75, 0, -0.75 + i * 1.35), seat.lightened(0.08), rng, sp, -flip)
		sp.append({"pos": Vector3(bx + flip * 1.37, 0, -0.75 + i * 1.35), "yaw": -flip * PI / 2.0, "act": "sit"})
	_cafe_table(b, Vector3(flip * 2.4, 0, 2.55), seat.lightened(0.08), rng, sp)
	_cafe_table(b, Vector3(flip * 3.4, 0, 1.1), seat.lightened(0.08), rng, sp)
	for i in 3:
		RoomProps.picture(b, Vector3(-flip * (w / 2.0 - 0.04), 1.85, -0.7 + i * 1.3), flip * PI / 2.0, Vector2(0.75, 0.55 + 0.15 * (i % 2)), rng)
	# Zeitungen und Tablettwagen an der anderen Wand
	var tx := flip * (w / 2.0 - 0.28)
	b.box(Vector3(0.06, 1.0, 1.0), Vector3(tx + flip * 0.2, 1.35, 2.5), OAK.darkened(0.2), 0.0, false)
	for i in 4:
		b.box(Vector3(0.03, 0.42, 0.2), Vector3(tx + flip * 0.14, 1.4, 2.15 + i * 0.23), Color(0.9, 0.88, 0.82).darkened(0.05 * i), 0.0, false)
	for px in [-0.21, 0.21]:
		for pz in [-0.28, 0.28]:
			b.box(Vector3(0.03, 1.3, 0.03), Vector3(tx + px, 0.65, -0.6 + pz), Color(0.6, 0.62, 0.65), 0.0, false)
	b.solid(Vector3(0.45, 1.3, 0.6), Vector3(tx, 0.65, -0.6))
	for i in 5:
		b.box(Vector3(0.4, 0.02, 0.5), Vector3(tx - flip * 0.05, 0.2 + i * 0.22, -0.6), OAK.lightened(0.1), 0.0, false)
	RoomProps.plant(b, Vector3(flip * (w / 2.0 - 0.45), 0, d / 2.0 - 0.5), rng, true)
	RoomProps.clock(b, Vector3(flip * (w / 2.0 - 0.03), 2.3, 0.6), -flip * PI / 2.0, 0.24)

	# Holzlatten an der Decke, Hängelampen über Theke und Tischen
	for i in 11:
		b.box(Vector3(0.07, 0.12, d - 0.4), Vector3(-w / 2.0 + 0.6 + i * 0.78, h - 0.07, 0), OAK.darkened(0.1), 0.0, true)
	for i in 5:
		RoomProps.pendant(b, Vector3(cx - 2.0 + i * 1.0, h - 0.48, cz + 0.1), h, Color(0.1, 0.1, 0.1), 0.16, 1.7)
	for i in 3:
		RoomProps.pendant(b, Vector3(bx + flip * 0.75, h - 1.2, -0.75 + i * 1.35), h, AMBER.darkened(0.25), 0.2, 1.6)
	RoomKit.lamp(root, Vector3(cx, h - 0.9, cz - 0.7), Rooms.WARM, 1.5, 6.5)
	RoomKit.lamp(root, Vector3(-flip * 3.0, h - 1.2, 0.8), Rooms.WARM, 1.3, 5.5)
	RoomKit.lamp(root, Vector3(flip * 2.8, h - 1.1, 1.7), Rooms.WARM, 1.0, 5.0)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(reg.x - 0.1, 0.0, cz - 0.8), "clerk_yaw": PI, "stations": st, "spots": sp}
