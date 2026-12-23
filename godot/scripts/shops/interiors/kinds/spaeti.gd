class_name RoomSpaeti
extends RefCounted
## Späti (Auftrag 64): eng, bunt, lange offen. Rechts eine Wand aus drei Getränkekühlschränken, links hohe Regale mit Chips und Dosen, hinter der Theke
## Flaschen und Tabak, darüber Leuchtschrift und eine Lichterkette. Warenfächer: Kühlschränke 0 und 1, Regale 2 und 4, Theken-Aufsteller 3.


## Lichterkette zwischen zwei Haken: durchhängendes Kabel, bunte Birnen daran.
static func _lights(b: RoomBatch, from: Vector3, to: Vector3, sag: float, n: int, shift: int) -> void:
	var cols := [Color("#ff5a3c"), Color("#ffc23c"), Color("#46c46a"), Color("#4a9cff"), Color("#e05ad0")]
	var last := from
	for i in range(1, n + 1):
		var t := float(i) / float(n)
		var p := from.lerp(to, t) - Vector3(0, sin(t * PI) * sag, 0)
		b.rod(last, p, 0.004, 0.004, Color(0.06, 0.07, 0.06), 4)
		if i < n:
			b.cyl(0.011, 0.011, 0.03, p - Vector3(0, 0.03, 0), Color(0.08, 0.08, 0.08), 0.0, 6)
			b.sphere(0.022, p - Vector3(0, 0.045, 0), cols[(i + shift) % 5], Vector3(1, 1.25, 1), 1.5, 7, 5)
		last = p
	for e: Vector3 in [from, to]:
		b.cyl(0.012, 0.012, 0.03, e - Vector3(0, 0.012, 0), Color(0.5, 0.5, 0.48), 0.0, 6)


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(3.8)
	var d := RoomKit.depth(4.6)
	var h := 2.8
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = 0.85
	var v := rng.randi() % 3
	var lead: Color = [Color("#5a2a4a"), Color("#234c5c"), Color("#6b3a1c")][v]
	var wall_c: Color = [Color("#8d7a86"), Color("#7d948f"), Color("#a98a66")][v]
	m.shell(root, w, d, h, {
		"floor": {"art": 1, "farbe1": Color("#6f675b"), "farbe2": Color("#5d564c"), "fuge": Color("#322e29"), "mass": Vector2(0.3, 0.3), "rau": 0.36},
		"wall": {"art": 0, "farbe1": wall_c, "farbe2": wall_c.darkened(0.18), "sockel_art": 1, "sockel_h": 1.2, "sockel1": lead, "sockel2": lead.darkened(0.22),
			"sockel_fuge": Color("#6f675b"), "sockel_mass": Vector2(0.15, 0.15), "sockel_reihe": 0.0, "sockel_rau": 0.2, "fett": 0.8},
		"ceil": {"art": 4, "farbe1": Color("#6f6a60"), "farbe2": Color("#625d54"), "fuge": Color("#37342f"), "mass": Vector2(0.62, 0.62)},
		"trim": Color("#241e1c"), "weg": 0.3}, rng)
	var st: Array = []
	var sp: Array = []
	var left := -w * 0.5
	var right := w * 0.5
	var back := -d * 0.5
	var cz := RoomKit.from_back(-1.1, 4.6)
	var top := ShopModels.TOP
	# Theke mit allem, was klein und teuer ist
	m.counter(Vector3(-0.3, 0.0, cz), 2.4, "lack", lead.lightened(0.12), "nuss")
	var reg := Vector3(0.05, top, cz)                       # links davon steht der Mitarbeiter, vor ihm bleibt die Platte frei
	m.register(reg, 0.0, 1.0)
	m.put("riegel_reihe", Vector3(0.66, top, cz + 0.17), 0.03)
	st.append({"pos": Vector3(0.66, 1.2, cz + 0.36), "yaw": 0.0, "size": Vector2(0.5, 0.3), "ware": 3})
	m.put("winkekatze", Vector3(0.72, top, cz - 0.1), -0.3)
	m.put("feuerzeug_box", Vector3(0.56, top, cz - 0.1), 0.15)
	m.put("trinkgeldglas", Vector3(-0.94, top, cz + 0.2), 0.7)
	m.put("erdnuesse", Vector3(-1.02, top, cz - 0.02), 0.2)
	m.put("los_spender", Vector3(-1.28, top, cz + 0.2), 0.08)
	m.put("kaffeeautomat", Vector3(-1.28, top, cz - 0.07), 0.12)
	# Rückwand
	m.put("tabakregal", Vector3(-0.3, 1.0, back))
	m.put("kiste_mate", Vector3(-0.54, 0, back + 0.17), 0.05, {"solid": true})
	m.put("kiste_bier", Vector3(-0.08, 0, back + 0.17), -0.04, {"solid": true})
	m.put("kiste_bier", Vector3(-0.09, 0.2262, back + 0.17), 0.06)
	var bar: Array = [["reihe_schnaps", "reihe_schnaps_b"], ["reihe_schnaps_b", "reihe_wein"], ["reihe_wein", "reihe_wein_b"], ["reihe_mate", "reihe_limo"], ["reihe_wasser", "reihe_saft"]]
	for x: float in [-1.34, 0.72]:
		RoomSupermarkt.stocked(m, "regal_holz", Vector3(x, 0, back + 0.002), 0.0, bar, rng)
	# Rechts die Kühlschränke
	var fx := right - 0.36
	for i in 3:
		m.put("kuehlschrank_getraenke" if (i + v) % 2 == 0 else "kuehlschrank_getraenke_b", Vector3(fx, 0, -0.2 + i * 0.715), -PI * 0.5, {"solid": true})
	RoomProps2.station(st, Vector3(right - 0.4, 0.0, 0.16), -PI * 0.5, 0.32, 1.3, 1.5, 0, 1.0)
	RoomProps2.spot(sp, Vector3(right - 0.4, 0.0, 0.2), -PI * 0.5, 0.32, 0.8)
	RoomProps2.station(st, Vector3(right - 0.4, 0.0, 1.23), -PI * 0.5, 0.32, 0.65, 1.5, 1, 1.0)
	m.put("lotto_aufsteller", Vector3(right - 0.23, 0, 1.92), -PI * 0.5, {"solid": true})
	# Links Chips und Süßes, Dosen und Konserven
	var swap := rng.randf() < 0.5
	for i in 2:
		var z: float = 0.05 + i * 1.02
		var chips := (i == 0) != swap
		var rows: Array = [["reihe_chips", "reihe_chips_b", "reihe_brot"], ["reihe_keks", "reihe_packungen", "riegel_reihe"], ["reihe_brot", "reihe_keks", "reihe_muesli"]] if chips \
			else [["reihe_dosen_b", "reihe_dosen", "reihe_dosen_c"], ["reihe_packungen", "reihe_suppe"], ["reihe_konserven", "reihe_konserven_b", "reihe_glaeser"]]
		RoomSupermarkt.stocked(m, "gondel_hoch", Vector3(left + 0.002, 0, z), PI * 0.5, rows, rng)
		RoomProps2.station(st, Vector3(left + 0.1, 0.0, z), PI * 0.5, 0.35, 0.95, 1.6, 2 if chips else 4, 1.05)
		RoomProps2.spot(sp, Vector3(left + 0.1, 0.0, z), PI * 0.5, 0.35, 0.6)
	m.put("leergut", Vector3(left + 0.26, 0, 1.98), PI * 0.5, {"solid": true})
	# Wände
	RetailProps.title(root, m, title, Vector3(-0.62, 2.44, back + 0.02), lead.darkened(0.3), Color(1.0, 0.84, 0.5), "blech", 0.0, 2.0)
	var neon := Color(1.0, 0.16, 0.36)
	var at := Vector3(1.1, 2.44, back + 0.03)
	b.box(Vector3(0.98, 0.38, 0.04), at - Vector3(0, 0, 0.01), Color(0.05, 0.04, 0.05))
	for s: float in [-1.0, 1.0]:                            # Leuchtröhren als Rahmen
		b.box(Vector3(0.88, 0.014, 0.014), at + Vector3(0, s * 0.145, 0.018), neon, 2.2, false)
		b.box(Vector3(0.014, 0.304, 0.014), at + Vector3(s * 0.44, 0, 0.018), neon, 2.2, false)
	RoomKit.text(root, "OFFEN", at + Vector3(0, 0, 0.016), 0.0, 0.0046, Color(1.0, 0.72, 0.78), 54)
	_lights(b, Vector3(left + 0.01, 2.62, -0.7), Vector3(right - 0.01, 2.62, -0.55), 0.17, 15, rng.randi() % 5)
	_lights(b, Vector3(left + 0.01, 2.62, 1.25), Vector3(right - 0.01, 2.62, 1.05), 0.14, 15, rng.randi() % 5)
	m.put("uhr_%d" % (rng.randi() % 4), Vector3(left + 0.005, 2.3, -1.15), PI * 0.5)
	m.put("zettel_%d" % (rng.randi() % 8), Vector3(left + 0.004, 1.65, -0.85), PI * 0.5, {"roll": -0.06})
	m.put("zettel_%d" % (rng.randi() % 8), Vector3(left + 0.004, 1.95, 1.95), PI * 0.5, {"roll": 0.04})
	m.put("plakat_08", Vector3(right - 0.004, 1.95, 1.94), -PI * 0.5, {"roll": 0.03})
	for i in 5:                                             # Aufkleber wild auf der Thekenfront
		m.put("aufkleber_%d" % [0, 2, 3, 4, 5][(i + v) % 5], Vector3(-1.2 + i * 0.42 + rng.randf_range(-0.08, 0.08), rng.randf_range(0.42, 0.78), cz + ShopModels.size_of("theke_lack").end.z + 0.002), 0.0,
			{"roll": rng.randf_range(-0.5, 0.5), "shadow": false, "scale": 1.5})
	# Licht: warme Birne an der Theke, rosa Schein der Leuchtschrift, kühles Licht der Kühlschränke, eine müde Röhre
	m.lamp(root, "lampe_birne", Vector3(-0.8, h, cz + 0.1), Color(1.0, 0.68, 0.36), 1.0, 3.6)
	RoomKit.lamp(root, at + Vector3(-0.3, -0.1, 0.6), neon, 0.75, 2.8)
	RoomKit.lamp(root, Vector3(right - 1.05, 1.35, 0.5), Color(0.62, 0.84, 1.0), 0.8, 2.9)
	m.lamp(root, "lampe_roehre", Vector3(-0.35, h - 0.01, 0.75), Color(0.95, 0.9, 0.74), 0.8, 4.6, {}, PI * 0.5)
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(-0.5, 0.0, cz - 0.7), "clerk_yaw": PI, "stations": st, "spots": sp}
