class_name RoomBuecher
extends RefCounted
## Buchladen: hohe Holzregale mit Rollleiter, Büchertisch mit Neuerscheinungen, Zeitungen und Postkarten am Fenster, Leseecke hinten.
## Alle Bücher sind vorgebaute Reihen und Stapel (tools/shopretail_buch.py). Warenfächer: Zeitung, Krimi, Stadtplan.

const ROWS := ["buchreihe_0", "buchreihe_1", "buchreihe_2", "buchreihe_3", "buchreihe_4", "buchreihe_5", "buchreihe_6", "buchreihe_7", "buchreihe_8", "buchreihe_9"]
const FRONTS := ["buchfront_0", "buchfront_1", "buchfront_2"]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(5.0)
	var d := 5.8
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = rng.randf_range(0.45, 0.65)
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.8, 0.72, 0.6), Color(0.52, 0.6, 0.54), Color(0.66, 0.5, 0.44)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [2, Color(0.45, 0.32, 0.22), Color(0.38, 0.27, 0.19), Color(0.12, 0.09, 0.07), 0.14],
		"wall": [11, wall_c, Color(0.35, 0.24, 0.16), wall_c.darkened(0.35), 0.14, 0.9],
		"ceil": [7, Color(0.9, 0.86, 0.8), Color.WHITE, Color(0.55, 0.5, 0.45), 0.6]}, rng)
	m.corners(w, d, h)
	var st := []
	var sp := []
	var left := -w / 2.0 + 0.005
	var right := w / 2.0 - 0.005
	var back := -d / 2.0 + 0.005
	var cz := -2.0

	# Theke mit Kasse, Lesezeichen, Bestellungen
	var reg := m.counter(Vector3(0.2, 0.0, cz), 2.0, "holz", Color(0.42, 0.28, 0.18), "holz")
	m.register(reg)
	m.put("lesezeichen", Vector3(-0.55, 1.0, cz + 0.16), 0.12)
	m.put("buchstapel_%d" % (rng.randi() % 6), Vector3(-0.42, 1.0, cz - 0.14), 0.3)
	m.put("buch_offen", Vector3(0.12, 1.0, cz - 0.12), PI + 0.15)
	m.put("buchtuete", Vector3(1.05, 1.0, cz - 0.18), 0.5, {"scale": 0.9})

	# Regale: linke Wand durchgehend, Rückwand links
	var gen := func(fronts: int) -> Array:
		var rows := []
		for i in 6:
			rows.append(FRONTS if i == fronts else ROWS)
		return rows
	for i in 4:
		RetailProps.rack(m, "buchregal", Vector3(left, 0.0, -2.05 + i), PI / 2.0, gen.call([-1, 3, -1, 3][i]), rng)
	RetailProps.rack(m, "buchregal", Vector3(left + 0.86, 0.0, back), 0.0, gen.call(-1), rng)
	for i in 4:
		m.put("leiterstange", Vector3(left + 0.355, 2.36, -2.05 + i), PI / 2.0)
	m.put("buchleiter", Vector3(left + 0.34, 0.0, -1.15), PI / 2.0, {"solid": true})
	m.put("tritthocker", Vector3(left + 0.62, 0.0, 1.72), 1.9, {"solid": true})
	for q: Array in [["schild_romane", -1.05], ["schild_krimi", 0.95]]:
		m.put(String(q[0]).replace("schild_", "haenge_"), Vector3(left + 0.75, h, float(q[1])), PI / 2.0)
	RoomProps2.station(st, Vector3(left, 0.0, 0.45), PI / 2.0, 0.34, 1.5, 1.6, 1, 1.25)
	RoomProps2.spot(sp, Vector3(left, 0.0, -0.45), PI / 2.0, 0.34, 0.62)

	# Rechte Wand: halbhohe Regale mit Auslage obendrauf, darüber Bilder
	for i in 2:
		var at := Vector3(right, 0.0, 0.95 - i)
		RetailProps.rack(m, "regal_holz_halb", at, -PI / 2.0, [ROWS, ROWS, ROWS], rng)
		m.push(at, -PI / 2.0)
		for q in 3:
			var x := -0.31 + q * 0.31
			if q == 1 and i == 1:
				m.put("globus", Vector3(x, 1.10, 0.16), 0.4)
			else:
				m.put("buch_staender_%d" % ((i * 3 + q + v) % 8), Vector3(x, 1.10, 0.17), rng.randf_range(-0.12, 0.12))
		m.put("bild_%d" % ((i * 3 + v) % 8), Vector3(0, 1.85, 0.0))
		m.pop()
	RoomProps2.station(st, Vector3(right, 0.0, 0.45), -PI / 2.0, 0.34, 1.6, 1.2, 2, 0.9)
	RoomProps2.spot(sp, Vector3(right, 0.0, 0.45), -PI / 2.0, 0.34, 0.75)

	# Büchertisch: Stapel mit den Titeln nach oben, dazwischen Ständer, unten Nachschub
	var t := Vector3(-1.12, 0.0, 0.75)
	m.put("buechertisch", t, PI / 2.0, {"solid": true})
	m.push(t, PI / 2.0)
	var top := RetailProps.mark("buechertisch", "oben").y
	var under := RetailProps.mark("buechertisch", "unten").y
	var k := rng.randi() % 12
	for r in 3:
		for q in 6:
			var at := Vector3(-0.55 + q * 0.22, top, -0.29 + r * 0.285)
			if r == 0 and q % 2 == 0:
				m.put("buch_staender_%d" % ((q + v) % 8), at + Vector3(0, 0, 0.03), rng.randf_range(-0.1, 0.1))
			else:
				m.put("novitaet_%d" % ((k + r * 5 + q) % 12), at, rng.randf_range(-0.06, 0.06))
	m.put("schild_neu", Vector3(0, top + 0.02, 0.452), 0.0, {"scale": 0.8})
	for q in 4:
		m.put("buchstapel_%d" % ((q + v) % 6), Vector3(-0.45 + q * 0.3, under, 0.05), rng.randf_range(-0.3, 0.3))
	m.pop()
	RoomProps2.spot(sp, t, PI / 2.0, 0.45, 0.6)

	# Vorn: Zeitungen, Postkarten, Tafel
	m.put("zeitungsstaender", Vector3(right, 0.0, 2.1), -PI / 2.0, {"solid": true})
	RoomProps2.station(st, Vector3(right, 0.0, 2.1), -PI / 2.0, 0.4, 0.9, 1.1, 0, 0.8)
	RoomProps2.spot(sp, Vector3(right, 0.0, 2.1), -PI / 2.0, 0.4, 0.7)
	m.put("kartenstaender", Vector3(-1.75, 0.0, 2.35), rng.randf() * TAU, {"solid": true})
	m.put("schirmstaender", Vector3(1.05, 0.0, d / 2.0 - 0.3))

	# Leseecke hinten rechts
	m.put("teppich", Vector3(right - 0.95, 0.0, -1.95), 0.0, {"tint": Color(1.5, 0.75, 0.6), "scale": Vector3(0.85, 1, 0.9)})
	m.put("sessel", Vector3(right - 0.62, 0.0, -2.0), -0.75, {"tint": [Color(1.7, 0.92, 0.6), Color(0.95, 1.3, 1.05), Color(1.6, 0.7, 0.62)][v], "solid": true})
	m.lamp(root, "stehlampe", Vector3(right - 0.24, 0.0, -2.62), Color(1.0, 0.78, 0.5), 0.7, 2.6)
	m.put("buchstapel_3", Vector3(right - 0.24, 0.0, -1.32), 0.7)
	m.put("buchstapel_5", Vector3(right - 0.27, RetailProps.mark("buchstapel_3", "oben").y, -1.32), 0.2)
	m.put("tasse", Vector3(right - 0.24, RetailProps.mark("buchstapel_3", "oben").y + RetailProps.mark("buchstapel_5", "oben").y, -1.32), 0.7)

	# Hinter der Theke: Bord mit Büchern, Name, Tafel, Uhr
	m.put("wandbord_dunkel", Vector3(0.35, 1.95, back), 0.0)
	m.put("buchreihe_3", Vector3(0.35, 1.95, back + 0.12), 0.0, {"shadow": false})
	m.put("kreide_buch", Vector3(-0.55, 1.75, back), 0.0, {"scale": 0.8})
	m.put("uhr_1", Vector3(1.35, 2.05, back))
	m.put("plakat_%02d" % (4 + v), Vector3(1.85, 1.75, back), 0.0)
	m.put("pflanze_haenge", Vector3(right - 0.4, h, -0.9))
	m.put("pflanze_gummibaum", Vector3(right - 0.3, 0.0, 2.72) if RoomKit.plan.is_empty() else Vector3(right - 0.3, 0.0, 1.55), 0.8, {"scale": 0.8})
	RetailProps.title(root, m, title, Vector3(0.35, 2.68, back), accent.darkened(0.35).lerp(Color(0.24, 0.12, 0.08), 0.4))
	for i in 2:
		m.lamp(root, "lampe_schirm", Vector3(-0.6 + i * 1.4, h, -0.6 + i * 1.7), Rooms.WARM, 1.0, 5.5, {"tint": Color(0.12, 0.27, 0.2)})
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(0.0, 0.0, cz - 0.62), "clerk_yaw": PI, "stations": st, "spots": sp}
