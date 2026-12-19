class_name RoomKleidung
extends RefCounted
## Modegeschäft: Kleiderstangen mit Bügeln, Tische mit gefalteten Pullovern, Schuhregal, Spiegel, Umkleide mit Vorhang, Kasse mit
## Taschen, Schaufensterpuppen. Warenfächer: Stange (Kapuzenpulli), Tisch (Mütze), Tasche, Socken.


static func _mannequin(b: RoomBatch, pos: Vector3, shirt: Color) -> void:
	b.cyl(0.14, 0.14, 0.03, pos, Color(0.2, 0.2, 0.22), 0.0, 8)
	b.cyl(0.015, 0.015, 0.8, pos + Vector3(0, 0.03, 0), Color(0.6, 0.6, 0.62), 0.0, 5)
	b.box(Vector3(0.36, 0.55, 0.2), pos + Vector3(0, 1.1, 0), shirt, 0.0, false)
	b.sphere(0.09, pos + Vector3(0, 1.5, 0), Color(0.85, 0.85, 0.82), Vector3(1, 1.2, 1), 0.0, 7, 4)
	b.box(Vector3(0.14, 0.4, 0.14), pos + Vector3(-0.1, 0.5, 0), Color(0.25, 0.3, 0.45), 0.0, false)
	b.box(Vector3(0.14, 0.4, 0.14), pos + Vector3(0.1, 0.5, 0), Color(0.25, 0.3, 0.45), 0.0, false)
	b.solid_cyl(0.2, 1.6, pos + Vector3(0, 0.8, 0))


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 5.6
	var d := 6.2
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.9, 0.88, 0.84), Color(0.3, 0.32, 0.36), Color(0.86, 0.8, 0.8)][v]
	var floor_c: Color = [Color(0.55, 0.42, 0.3), Color(0.35, 0.34, 0.36), Color(0.6, 0.55, 0.5)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [2, floor_c, floor_c.darkened(0.12), Color(0.12, 0.1, 0.08), 0.18],
		"wall": [13, wall_c, wall_c.darkened(0.08), wall_c.darkened(0.3), 0.3, 1.0],
		"ceil": [7, Color(0.92, 0.9, 0.88), Color.WHITE, Color(0.6, 0.58, 0.55), 0.6]}, rng)
	var st := []
	var sp := []
	var cz := -2.0
	var pal := [Color(0.2, 0.3, 0.5), Color(0.75, 0.25, 0.2), Color(0.9, 0.88, 0.8), Color(0.25, 0.5, 0.35), Color(0.15, 0.15, 0.17), Color(0.85, 0.65, 0.2), Color(0.55, 0.35, 0.6)]
	var reg := RoomProps.counter(b, Vector3(-1.2, 0.0, cz), 2.2, Color(0.25, 0.22, 0.2), Color(0.85, 0.82, 0.78))
	# Taschen und Papiertüten hinter der Kasse
	for i in 3:
		b.box(Vector3(0.22, 0.3, 0.1), Vector3(-1.9 + i * 0.28, 1.2, cz + 0.2), pal[i], 0.0, false)
	# Kleiderstangen links und rechts, Tische in der Mitte weg vom Weg
	RoomProps2.clothes_rack(b, st, sp, Vector3(-w / 2.0 + 0.5, 0.0, 1.4), PI / 2.0, 1.4, rng, pal, 0)
	RoomProps2.clothes_rack(b, st, sp, Vector3(w / 2.0 - 0.5, 0.0, 0.2), -PI / 2.0, 1.4, rng, pal, 0)
	RoomProps2.clothes_rack(b, st, sp, Vector3(w / 2.0 - 0.5, 0.0, 1.9), -PI / 2.0, 1.2, rng, pal, 3)
	RoomProps2.display_table(b, st, sp, Vector3(-1.4, 0.0, 0.2), 0.0, Vector2(1.1, 0.8), Color(0.6, 0.45, 0.3), pal, 1, rng, 0.09)
	RoomProps2.spinner(b, st, sp, Vector3(1.4, 0.0, 1.9), rng, pal, 1)
	# Taschenregal an der Rückwand links (Fach Tasche)
	RoomProps2.shelf(b, st, sp, Vector3(1.0, 0.0, -d / 2.0 + 0.25), 0.0, Vector3(1.8, 1.9, 0.4), 4, rng, pal, "packs", 2, false, Color(0.4, 0.3, 0.22))
	# Umkleide mit Vorhang rechts hinten, Spiegel
	b.box(Vector3(1.1, 2.2, 0.06), Vector3(w / 2.0 - 0.7, 1.1, -d / 2.0 + 1.5), Color(0.5, 0.2, 0.3), 0.0, false)
	b.box(Vector3(0.06, 2.2, 1.4), Vector3(w / 2.0 - 1.25, 1.1, -d / 2.0 + 0.8), Color(0.3, 0.3, 0.33), 0.0, false)
	b.solid(Vector3(1.1, 2.2, 0.1), Vector3(w / 2.0 - 0.7, 1.1, -d / 2.0 + 1.5))
	RoomProps2.mirror(b, Vector3(-w / 2.0 + 0.05, 1.3, 2.6), PI / 2.0, 0.8, 1.7)
	_mannequin(b, Vector3(-0.2, 0.0, 2.3), pal[rng.randi() % pal.size()])
	_mannequin(b, Vector3(0.5, 0.0, 2.3), pal[rng.randi() % pal.size()])
	RoomProps.title_sign(root, b, title, Vector3(-1.2, 2.65, -d / 2.0 + 0.05), accent, 2.4)
	RoomProps.clock(b, Vector3(-w / 2.0 + 0.03, 2.4, -2.2), PI / 2.0, 0.18)
	for i in 3:
		var p := Vector3(-1.5 + i * 1.5, h - 0.04, 0.5 + (i % 2) * 1.2)
		RoomProps.ceiling_light(b, p, Color(1.0, 0.96, 0.9), 0.8)
		RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Rooms.WARM, 0.9, 5.5)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(-1.4, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
