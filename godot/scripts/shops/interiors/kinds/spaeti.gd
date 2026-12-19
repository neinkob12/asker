class_name RoomSpaeti
extends RefCounted
## Späti: eng, bunt, lange offen. Kühlschrank mit Bier und Mate, Regale mit Chips und Süßem, Theke mit Drehzeug und Feuerzeugen,
## Leuchtreklame, Zeitschriften, Tütenständer. Warenfächer: Kühlschrank (Getränke), Chipsregal, Theken-Aufsteller.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 3.8
	var d := 4.6
	var h := 2.8
	var b := RoomBatch.new()
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.78, 0.72, 0.6), Color(0.62, 0.74, 0.7), Color(0.8, 0.66, 0.58)][v]
	var wain: Color = [Color(0.3, 0.2, 0.18), Color(0.2, 0.3, 0.4), Color(0.25, 0.3, 0.22)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [6, Color(0.38, 0.36, 0.33), Color(0.6, 0.58, 0.53), Color(0.25, 0.24, 0.22), 0.5],
		"wall": [13, wall_c, wain, wall_c.darkened(0.4), 0.3, 0.9],
		"ceil": [7, Color(0.88, 0.88, 0.84), Color.WHITE, Color(0.55, 0.55, 0.52), 0.6]}, rng)
	var st := []
	var sp := []
	var cz := -1.1
	var pal := RoomProps.PRODUCTS
	var reg := RoomProps.counter(b, Vector3(-0.3, 0.0, cz), 2.4, Color(0.2, 0.2, 0.24), Color(0.75, 0.7, 0.6))
	# Rückwand: Zigaretten-Verbot-freie Regalwand mit Spirituosen, Kühlschrank rechts mit Bier (Warenfach 0)
	RoomProps.shelf_unit(b, Vector3(-0.3, 0.0, -d / 2.0 + 0.25), 0.0, Vector3(2.8, 2.2, 0.35), 5, rng, pal, "bottles", true, false)
	b.solid(Vector3(2.8, 2.2, 0.35), Vector3(-0.3, 1.1, -d / 2.0 + 0.25))
	var swap := rng.randf() < 0.5
	var fx := w / 2.0 - 0.4
	RoomProps.fridge(b, Vector3(fx, 0.0, 0.2), -PI / 2.0, 1.0, 1.95, rng, pal, Color(0.85, 0.87, 0.9), 5)
	RoomProps2.station(st, Vector3(fx, 0.0, 0.2), -PI / 2.0, 0.32, 1.0, 1.5, 0, 1.0)
	RoomProps2.spot(sp, Vector3(fx, 0.0, 0.2), -PI / 2.0, 0.32, 0.8)
	RoomProps.fridge(b, Vector3(fx, 0.0, 1.5), -PI / 2.0, 0.8, 1.95, rng, pal, Color(0.85, 0.87, 0.9), 5)
	RoomProps2.station(st, Vector3(fx, 0.0, 1.5), -PI / 2.0, 0.32, 0.8, 1.5, 1, 1.0)
	# Chipsregal links, Süßes
	RoomProps2.shelf(b, st, sp, Vector3(-w / 2.0 + 0.3, 0.0, 0.6 if not swap else 1.3), PI / 2.0, Vector3(1.3, 1.7, 0.35), 5, rng, pal, "packs", 2, true)
	RoomProps2.shelf(b, st, sp, Vector3(-w / 2.0 + 0.3, 0.0, 2.0 if not swap else 0.0), PI / 2.0, Vector3(0.9, 1.4, 0.35), 4, rng, pal, "cans", 4, true)
	# Auf der Theke: Drehzeug-Aufsteller (Warenfach 3), Feuerzeuge, Süßwarengläser
	b.box(Vector3(0.36, 0.05, 0.26), Vector3(0.45, 1.1, cz + 0.2), Color(0.25, 0.3, 0.55))
	for i in 5:
		b.box(Vector3(0.05, 0.1, 0.03), Vector3(0.32 + i * 0.065, 1.17, cz + 0.2), Color(0.95, 0.9, 0.5) if i % 2 == 0 else Color(0.6, 0.85, 0.5))
	st.append({"pos": Vector3(0.45, 1.2, cz + 0.36), "yaw": 0.0, "size": Vector2(0.5, 0.3), "ware": 3})
	for i in 3:
		RoomProps.jar(b, Vector3(-1.1 + i * 0.17, 1.07, cz - 0.1), 0.07, 0.2, [Color(0.9, 0.3, 0.4), Color(0.95, 0.8, 0.25), Color(0.4, 0.75, 0.4)][i])
	# Leuchtreklame hinter der Theke und Preistafel
	b.box(Vector3(1.1, 0.4, 0.04), Vector3(-0.3, 2.55, -d / 2.0 + 0.5), Color(0.9, 0.2, 0.3), 2.0, false)
	RoomKit.text(root, "OFFEN", Vector3(-0.3, 2.55, -d / 2.0 + 0.53), 0.0, 0.006, Color(1.0, 0.95, 0.9), 54)
	RoomProps.title_sign(root, b, title, Vector3(-0.3, 2.2, -d / 2.0 + 0.5), accent, 2.0)
	RoomProps.clock(b, Vector3(-w / 2.0 + 0.03, 2.3, -1.2), PI / 2.0, 0.17)
	var p := Vector3(0.0, h - 0.04, 0.2)
	RoomProps.ceiling_light(b, p, Color(0.9, 0.95, 1.0))
	RoomKit.lamp(root, p - Vector3(0, 0.3, 0), Rooms.COOL, 1.3, 6.0)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(-0.5, 0.0, cz - 0.7), "clerk_yaw": PI, "stations": st, "spots": sp}
