class_name RoomBlumen
extends RefCounted
## Blumenladen: Stufenregale voller Eimer mit Schnittblumen, Wandborde mit Topfpflanzen, Bindeplatz mit Papier, Bändern und Schere,
## Kränze, Ampeln, Gießkanne, Erde. Alles vorgebaut (tools/shopretail_garten.py). Warenfächer: 0 Rosen, 1 Sträuße, 2 Topfpflanzen.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(5.0)
	var d := RoomKit.depth(5.4)
	var h := 2.9
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = rng.randf_range(0.45, 0.6)
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.74, 0.79, 0.68), Color(0.84, 0.74, 0.69), Color(0.7, 0.77, 0.77)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, Color(0.5, 0.45, 0.39), Color(0.56, 0.5, 0.44), Color(0.3, 0.27, 0.24), 0.35],
		"wall": [11, wall_c, Color(0.58, 0.55, 0.46), wall_c.darkened(0.35), 0.14, 0.9],
		"ceil": [7, Color(0.9, 0.9, 0.85), Color.WHITE, Color(0.6, 0.6, 0.56), 0.6]}, rng)
	m.corners(w, d, h)
	var st := []
	var sp := []
	var cz := RoomKit.from_back(-1.7, 5.4)
	var back := -d / 2.0 + 0.005
	var wx := w / 2.0 - 0.005

	# Theke mit Bindeplatz, Bändern und fertigen Sträußen
	var reg := m.counter(Vector3(0.3, 0.0, cz), 2.0, "holz", Color(0.62, 0.68, 0.56), "holz")
	m.register(reg)
	m.put("bindeplatz", Vector3(0.18, 1.0, cz + 0.06), 0.1)
	m.put("bandrollen", Vector3(-0.32, 1.0, cz - 0.16), PI + 0.06)
	m.put("strauss_vase", Vector3(-0.56, 1.0, cz + 0.1), 0.5)
	m.put("papierabroller", Vector3(0.25, 1.0, cz - 0.2), PI, {"scale": 0.8})

	# Stufenregale an beiden Wänden, davor Eimer am Boden, darüber Borde mit Töpfen
	for side: float in [-1.0, 1.0]:
		var yaw := -side * PI / 2.0
		for q in 2:
			var at := Vector3(side * wx, 0.0, -0.28 + q * 1.12)
			m.put("blumentreppe", at, yaw, {"solid": true})
			m.push(at, yaw)
			for s in 3:
				var p := RetailProps.mark("blumentreppe", "stufe%d" % s)
				for i in 4:
					var pick := (i / 2 + s * 3 + q * 5 + (0 if side < 0.0 else 4) + v) % 11
					if side < 0.0 and s == 2:
						pick = [0, 0, 1, 2][i]                # vorn links die Rosen
					var name := "blumeneimer_%d" % pick if pick < 10 else "blumeneimer_gruen"
					if side > 0.0 and s == 2:                 # vorn rechts fertige Sträuße
						name = "strauss_%d" % ((i + q + v) % 4)
					m.put(name, p + Vector3(-0.41 + i * 0.273 + rng.randf_range(-0.012, 0.012), 0, rng.randf_range(-0.01, 0.015)), rng.randf() * TAU, {"scale": rng.randf_range(0.88, 1.0)})
			m.pop()
			m.put("wandbord", Vector3(side * wx, 1.62 + 0.06 * q, at.z), yaw)
			m.put("topfreihe_%d" % ((q + v + (0 if side < 0.0 else 1)) % 3), Vector3(side * wx, 1.62 + 0.06 * q, at.z), yaw, {"shadow": false})
		RoomProps2.station(st, Vector3(side * wx, 0.0, 0.28), yaw, 0.76, 2.2, 0.9, 0 if side < 0.0 else 1, 0.5)
		RoomProps2.spot(sp, Vector3(side * wx, 0.0, 0.28), yaw, 0.76, 0.6)
		for i in 3:
			m.put("blumeneimer_%d" % ((i * 2 + (5 if side < 0.0 else 3) + v) % 10), Vector3(side * (wx - 0.18 - 0.22 * (i % 2)), 0.0, 1.62 + i * 0.27), rng.randf() * TAU, {"solid": i == 1})
		m.put("kranz_%d" % (0 if side < 0.0 else 1), Vector3(side * wx, 1.75, 1.95), yaw, {"scale": 1.15})
		m.put("pflanze_haenge", Vector3(side * (wx - 0.55), h, 2.05), rng.randf() * TAU, {"scale": 0.8})

	# Rückwand: Tisch mit Topfpflanzen, Kreidetafel, Name; Vorräte in der Ecke
	var t := Vector3(-1.45, 0.0, back + 0.34)
	m.put("tisch_werk", t, 0.0, {"solid": true, "scale": Vector3(0.8, 1, 0.85)})
	var ty := ShopModels.size_of("tisch_werk").end.y
	for i in 6:
		m.put("topf_%d" % i, t + Vector3(-0.44 + (i % 3) * 0.42 + (i / 3) * 0.14, ty, 0.13 - (i / 3) * 0.26), rng.randf_range(-0.6, 0.6), {"scale": 1.15})
	RoomProps2.station(st, t, 0.0, 0.32, 1.2, 1.1, 2, 0.9)
	RoomProps2.spot(sp, t, 0.0, 0.32, 0.62)
	m.put("kreide_blumen", Vector3(0.05, 1.72, back))
	m.put("wandbord_kurz", Vector3(0.95, 1.55, back))
	m.put("giesskanne", Vector3(0.95, 1.55, back + 0.12), 0.0, {"scale": 0.8})
	m.put("pflanze_palme", Vector3(wx - 0.4, 0.0, back + 0.42), 0.4, {"scale": 0.95})
	m.put("erdsaecke", Vector3(1.35, 0.0, back + 0.22), 0.0, {"solid": true})
	m.put("tontoepfe", Vector3(-wx + 0.25, 0.0, -1.15), 0.7, {"solid": true})
	RetailProps.title(root, m, title, Vector3(0.3, 2.45, back), Color(0.24, 0.36, 0.24).lerp(accent, 0.1), Color(0.97, 0.94, 0.84))
	for i in 2:
		m.lamp(root, "lampe_korb", Vector3(-1.05 + i * 2.0, h, -0.25 + i * 1.3), Rooms.WARM, 1.0, 5.5)
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "h": h, "counter": reg, "clerk": Vector3(0.1, 0.0, cz - 0.62), "clerk_yaw": PI, "stations": st, "spots": sp}
