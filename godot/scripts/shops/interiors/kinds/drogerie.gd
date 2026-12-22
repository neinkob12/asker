class_name RoomDrogerie
extends RefCounted
## Drogerie (Auftrag 56): helle Regalwände mit farbigen Köpfen je Abteilung, halbhohe Gondeln, Kasse mit Laufband, Schminktisch mit
## Spiegel, Aktionskorb, Körbe am Eingang. Kühles, gleichmäßiges Licht. Warenfächer: 0 Shampoo, 1 Pflaster, 2 Deo, 3 Vitamine, 4 Riegel.


## Regal mit farbigem Kopfschild, wie es Abteilungen trennt.
static func _bay(root: Node3D, b: RoomBatch, st: Array, sp: Array, pos: Vector3, yaw: float, width: float, label: String, head: Color, pal: Array,
		kind: String, ware: int, rng: RandomNumberGenerator) -> void:
	RoomProps2.shelf(b, st, sp, pos, yaw, Vector3(width, 1.95, 0.42), 5, rng, pal, kind, ware, true, Color(0.9, 0.91, 0.92))
	b.push(pos, yaw)
	b.box(Vector3(width, 0.3, 0.46), Vector3(0, 2.12, 0.0), head, 0.12)
	b.box(Vector3(width - 0.06, 0.03, 0.02), Vector3(0, 1.94, 0.22), Color(1, 1, 0.97), 1.4, false)      # Lichtleiste
	b.pop()
	RoomKit.text(root, label, pos + Vector3(0, 2.12, 0) + RoomProps2.fwd(yaw) * 0.24, yaw, 0.0042, Color(1, 1, 1), 40)


## Halbhohe Gondel, von zwei Seiten bestückt (Längsseite in z).
static func _gondola(b: RoomBatch, st: Array, sp: Array, pos: Vector3, length: float, pal: Array, ware_l: int, ware_r: int, rng: RandomNumberGenerator) -> void:
	for s in [-1.0, 1.0]:
		RoomProps2.shelf(b, st, sp, pos + Vector3(s * 0.17, 0, 0), s * PI / 2.0, Vector3(length, 1.3, 0.34), 3, rng, pal, "mixed" if s > 0.0 else "packs",
				ware_r if s > 0.0 else ware_l, true, Color(0.9, 0.91, 0.92))
	for e in [-1.0, 1.0]:                # Kopfseiten mit Aktionsfarbe
		b.box(Vector3(0.68, 1.34, 0.04), pos + Vector3(0, 0.67, e * (length / 2.0 + 0.02)), Color(0.94, 0.95, 0.96), 0.0, false)
		b.box(Vector3(0.5, 0.3, 0.02), pos + Vector3(0, 1.05, e * (length / 2.0 + 0.05)), Color(0.93, 0.3, 0.28), 0.1, false)


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 7.0
	var d := 7.2
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var head: Color = [Color(0.2, 0.36, 0.62), Color(0.16, 0.5, 0.48), Color(0.56, 0.24, 0.42)][v]
	var floor_c: Color = [Color(0.86, 0.87, 0.87), Color(0.82, 0.8, 0.76), Color(0.78, 0.8, 0.83)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, floor_c, floor_c.darkened(0.05), floor_c.darkened(0.22), 0.6],
		"wall": [10, Color(0.95, 0.95, 0.93), Color(0.9, 0.92, 0.93), Color(0.75, 0.78, 0.8), 0.3, 0.3],
		"ceil": [7, Color(0.96, 0.97, 0.98), Color.WHITE, Color(0.72, 0.74, 0.76), 0.6]}, rng)
	var st := []
	var sp := []
	var side := -1.0 if rng.randf() < 0.5 else 1.0        # Pflege links oder rechts
	var care := [Color(0.95, 0.96, 0.97), Color(0.3, 0.6, 0.85), Color(0.95, 0.6, 0.7), Color(0.4, 0.75, 0.6), Color(0.95, 0.85, 0.5)]
	var health := [Color(0.95, 0.95, 0.93), Color(0.35, 0.65, 0.4), Color(0.9, 0.5, 0.25), Color(0.3, 0.45, 0.75)]
	var home := [Color(0.95, 0.8, 0.2), Color(0.2, 0.45, 0.8), Color(0.85, 0.25, 0.25), Color(0.5, 0.8, 0.35)]
	var snack := [Color(0.75, 0.45, 0.2), Color(0.5, 0.65, 0.3), Color(0.9, 0.75, 0.35), Color(0.6, 0.25, 0.25)]
	var wx := w / 2.0 - 0.24
	var bays := [["Haarpflege", care, "bottles", 0], ["Körper", care, "mixed", 2], ["Gesundheit", health, "packs", 3], ["Haushalt", home, "bottles", -1]]
	for i in bays.size():                 # vier Abteilungen, zwei je Wand
		var s := side if i < 2 else -side
		var e: Array = bays[i]
		_bay(root, b, st, sp, Vector3(s * wx, 0, 1.15 - (i % 2) * 2.1), -s * PI / 2.0, 2.0, e[0], head, e[1], e[2], e[3], rng)
	_gondola(b, st, sp, Vector3(-1.75, 0, 0.75), 2.0, care, 0, 2, rng)
	_gondola(b, st, sp, Vector3(1.75, 0, 0.75), 2.0, health, 1, 3, rng)

	# Kasse mit Laufband und Süßem davor
	var cz := -1.75
	var reg := RoomProps.counter(b, Vector3(0.2, 0, cz), 2.6, Color(0.9, 0.91, 0.92), head.lightened(0.15))
	b.box(Vector3(1.2, 0.02, 0.5), Vector3(-0.35, 1.08, cz), Color(0.13, 0.13, 0.14))
	b.box(Vector3(0.05, 0.05, 0.5), Vector3(-0.2, 1.11, cz), Color(0.95, 0.75, 0.15))                     # Warentrenner
	for i in 3:
		b.box(Vector3(0.12, 0.1 + 0.05 * i, 0.1), Vector3(-0.75 + i * 0.17, 1.14 + 0.025 * i, cz + 0.05), care[i + 1])
	RoomProps.shelf_unit(b, Vector3(1.95, 0, cz + 0.05), 0.0, Vector3(0.7, 1.1, 0.4), 3, rng, snack, "packs", true, true, Color(0.9, 0.91, 0.92))
	RoomProps2.station(st, Vector3(1.95, 0, cz + 0.05), 0.0, 0.2, 0.7, 0.9, 4, 0.6)
	RoomProps2.spot(sp, Vector3(1.95, 0, cz + 0.05), 0.0, 0.2, 0.75)

	# Rückwand: Düfte hinter der Kasse, Schminkspiegel in der Ecke
	RoomProps.shelf_unit(b, Vector3(0.2, 0, -d / 2.0 + 0.2), 0.0, Vector3(3.0, 1.9, 0.34), 5, rng, [Color(0.9, 0.8, 0.5), Color(0.8, 0.6, 0.75), Color(0.6, 0.75, 0.85), Color(0.95, 0.93, 0.88)],
			"bottles", false, true, Color(0.84, 0.86, 0.88))
	RoomProps.title_sign(root, b, title, Vector3(0.2, 2.45, -d / 2.0 + 0.06), accent.lerp(head, 0.8), 3.2)
	var mx := -side * (w / 2.0 - 0.75)
	b.box(Vector3(1.1, 0.06, 0.5), Vector3(mx, 0.86, -d / 2.0 + 0.3), Color(0.96, 0.95, 0.95))
	b.box(Vector3(1.0, 0.82, 0.42), Vector3(mx, 0.42, -d / 2.0 + 0.28), head.lightened(0.25), 0.0, false)
	b.solid(Vector3(1.1, 0.9, 0.5), Vector3(mx, 0.45, -d / 2.0 + 0.3))
	RoomProps2.mirror(b, Vector3(mx, 1.5, -d / 2.0 + 0.06), 0.0, 0.9, 1.0, Color(0.94, 0.94, 0.95))
	for i in 4:                           # Lampen am Spiegel
		b.sphere(0.035, Vector3(mx - 0.5, 1.15 + i * 0.24, -d / 2.0 + 0.1), Color(1, 0.93, 0.8), Vector3.ONE, 1.6, 6, 3)
		b.sphere(0.035, Vector3(mx + 0.5, 1.15 + i * 0.24, -d / 2.0 + 0.1), Color(1, 0.93, 0.8), Vector3.ONE, 1.6, 6, 3)
	for i in 9:                           # Lippenstifte in Reihe
		b.box(Vector3(0.025, 0.09, 0.025), Vector3(mx - 0.4 + i * 0.1, 0.93, -d / 2.0 + 0.32), Color(0.75 + rng.randf() * 0.2, 0.15 + rng.randf() * 0.4, 0.3 + rng.randf() * 0.3), 0.0, false)

	# Am Eingang: Körbe, Aktionskorb, Pflaster-Ständer
	var ex := side * (w / 2.0 - 0.55)
	for i in 5:
		b.box(Vector3(0.42, 0.05, 0.3), Vector3(ex, 0.12 + i * 0.07, d / 2.0 - 0.55), Color(0.85, 0.2, 0.22) if i % 2 == 0 else Color(0.72, 0.16, 0.18))
	b.solid(Vector3(0.45, 0.5, 0.35), Vector3(ex, 0.25, d / 2.0 - 0.55))
	RoomProps2.display_table(b, st, sp, Vector3(-side * (w / 2.0 - 0.7), 0, 2.85), -side * 0.0 + PI, Vector2(0.95, 0.65), Color(0.95, 0.95, 0.94), care, 0, rng, 0.12)
	RoomKit.text(root, "Aktion", Vector3(-side * (w / 2.0 - 0.7), 0.55, 2.5), PI, 0.005, Color(0.95, 0.35, 0.3), 44)
	for i in 3:                           # Schilder hängen über den Gängen
		var hx := -1.75 + i * 1.75
		if i == 1:
			continue
		b.box(Vector3(1.1, 0.28, 0.03), Vector3(hx, 2.62, 0.75), head, 0.1, false)
		RoomKit.text(root, "Pflege" if (i == 0) else "Gesund", Vector3(hx, 2.62, 0.78), 0.0, 0.0042, Color(1, 1, 1), 40)
	for x in [-1.75, 1.75]:
		for z in [-1.9, 1.3]:
			RoomProps.ceiling_light(b, Vector3(x, h - 0.03, z), Color(0.96, 0.99, 1.0), 1.5)
	RoomKit.lamp(root, Vector3(-1.6, h - 0.45, 0.6), Rooms.COOL, 1.1, 6.5)
	RoomKit.lamp(root, Vector3(1.6, h - 0.45, -1.6), Rooms.COOL, 1.1, 6.5)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(0.75, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
