class_name RoomFahrrad
extends RefCounted
## Fahrradladen: Räder auf Ständern und an der Wand, Werkbank mit Werkzeugtafel, Reifenregal, Helme und Zubehör (Warenfächer),
## Montageständer, Ölflecken auf dem Boden.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 5.8
	var d := 6.4
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.8, 0.8, 0.76), Color(0.62, 0.7, 0.62), Color(0.72, 0.74, 0.8)][v]
	var acc: Color = [Color(0.2, 0.55, 0.3), Color(0.85, 0.35, 0.15), Color(0.2, 0.4, 0.75)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [6, Color(0.36, 0.36, 0.38), Color(0.52, 0.52, 0.54), Color(0.2, 0.2, 0.22), 0.5],
		"wall": [13, wall_c, wall_c.darkened(0.15), acc, 0.3, 1.0],
		"ceil": [7, Color(0.88, 0.88, 0.86), Color.WHITE, Color(0.5, 0.5, 0.5), 0.6]}, rng)
	var st := []
	var sp := []
	var cz := -2.2
	var pal := [acc, Color(0.85, 0.2, 0.2), Color(0.15, 0.15, 0.17), Color(0.9, 0.8, 0.2), Color(0.3, 0.5, 0.8), Color(0.9, 0.9, 0.9)]
	var reg := RoomProps.counter(b, Vector3(-0.4, 0.0, cz), 2.2, Color(0.2, 0.22, 0.2), Color(0.7, 0.72, 0.7))
	# Räder: zwei Reihen auf der linken Seite (quer zur Wand), eines an der Wand hängend
	for i in 3:
		RoomProps2.bike(b, Vector3(-w / 2.0 + 1.0, 0.0, -1.0 + i * 1.0), 0.0, pal[(i + v) % pal.size()])
		sp.append({"pos": Vector3(-0.8, 0.0, -1.0 + i * 1.0), "yaw": -PI / 2.0, "act": "browse"})
	b.push(Vector3(0.0, 1.9, -d / 2.0 + 0.15), 0.0)
	for x in [-0.45, 0.45]:
		b.push(Vector3(x - 1.2, 0.0, 0.0), 0.0, PI / 2.0)
		b.cyl(0.34, 0.34, 0.03, Vector3.ZERO, Color(0.12, 0.12, 0.13), 0.0, 12)
		b.pop()
	b.pop()
	# Werkbank hinten rechts mit Werkzeugtafel, Schraubstock, Reifen
	b.box(Vector3(1.8, 0.95, 0.7), Vector3(w / 2.0 - 1.1, 0.475, -d / 2.0 + 0.5), Color(0.5, 0.4, 0.28), 0.0, false)
	b.solid(Vector3(1.8, 0.95, 0.7), Vector3(w / 2.0 - 1.1, 0.475, -d / 2.0 + 0.5))
	b.box(Vector3(1.8, 1.0, 0.04), Vector3(w / 2.0 - 1.1, 1.65, -d / 2.0 + 0.1), Color(0.3, 0.32, 0.35), 0.0, false)
	for i in 8:
		b.box(Vector3(0.03, 0.2 + (i % 3) * 0.05, 0.03), Vector3(w / 2.0 - 1.85 + i * 0.2, 1.65, -d / 2.0 + 0.15), Color(0.75, 0.77, 0.8), 0.0, false)
	for i in 3:
		b.push(Vector3(w / 2.0 - 0.3, 0.0, -d / 2.0 + 1.3 + i * 0.1), 0.0, PI / 2.0)
		b.cyl(0.3, 0.3, 0.1, Vector3(0, -0.1 * i, 0), Color(0.12, 0.12, 0.13), 0.0, 12)
		b.pop()
	# Zubehörregale an der rechten Wand (Warenfächer: Klingel/Licht, Schloss, Flickzeug)
	RoomProps2.shelf(b, st, sp, Vector3(w / 2.0 - 0.3, 0.0, 0.5), -PI / 2.0, Vector3(1.5, 1.8, 0.35), 5, rng, pal, "packs", 0, true, Color(0.25, 0.27, 0.25))
	RoomProps2.shelf(b, st, sp, Vector3(w / 2.0 - 0.3, 0.0, 2.2), -PI / 2.0, Vector3(1.4, 1.5, 0.35), 4, rng, pal, "mixed", 2, true, Color(0.25, 0.27, 0.25))
	# Helmständer
	b.cyl(0.02, 0.02, 1.4, Vector3(1.2, 0.0, 1.8), Color(0.3, 0.3, 0.33), 0.0, 5)
	for i in 4:
		b.sphere(0.13, Vector3(1.2 + cos(i * 1.57) * 0.0, 0.45 + i * 0.25, 1.8), pal[i % pal.size()], Vector3(1.0, 0.7, 1.1), 0.0, 7, 3)
	b.solid_cyl(0.2, 1.4, Vector3(1.2, 0.7, 1.8))
	RoomProps2.station(st, Vector3(1.2, 0.0, 1.8), 0.0, 0.2, 0.5, 1.0, 1, 0.9)
	RoomProps2.spot(sp, Vector3(1.2, 0.0, 1.8), 0.0, 0.2, 0.7)
	RoomProps.title_sign(root, b, title, Vector3(-0.4, 2.7, -d / 2.0 + 0.05), accent, 2.4)
	RoomProps.clock(b, Vector3(-w / 2.0 + 0.03, 2.4, 1.6), PI / 2.0, 0.18)
	for i in 3:
		var p := Vector3(-1.5 + i * 1.8, h - 0.04, 0.3 + (i % 2) * 1.5)
		RoomProps.ceiling_light(b, p, Color(0.95, 1.0, 1.0), 1.1)
		RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Rooms.COOL, 0.9, 6.0)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(-0.6, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
