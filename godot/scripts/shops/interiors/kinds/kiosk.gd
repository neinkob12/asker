class_name RoomKiosk
extends RefCounted
## Kiosk (Büdchen von innen, Auftrag 64): hinter der Theke Tabakwaren zwischen Holzregalen mit Flaschen und Konserven, auf der Theke alles, was man im
## Vorbeigehen kauft, davor Zeitungen, Eistruhe, Naschregal, Lotto. Rechts hinten der Getränkekühlschrank (Warenfach 1).
## Im echten Haus (RoomKit.plan) liegt die Tür links: Dann steht die Truhe rechts und die Ständer am Fenster.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(3.8)
	var d := RoomKit.depth(4.0)
	var h := 2.8
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = 0.7
	var v := rng.randi() % 3
	var lead: Color = [Color("#2f5a48"), Color("#2c4a6a"), Color("#7a3326")][v]
	var wall_c: Color = [Color("#b7a57e"), Color("#a9ab93"), Color("#bd9a76")][v]
	m.shell(root, w, d, h, {
		"floor": {"art": 1, "farbe1": Color("#8a7a60"), "farbe2": Color("#5a4a3a"), "fuge": Color("#3f362c"), "mass": Vector2(0.2, 0.2), "schach": 1.0, "rau": 0.42},
		"wall": {"art": 0, "farbe1": wall_c, "farbe2": wall_c.darkened(0.14), "sockel_art": 2, "sockel_h": 1.05, "sockel1": lead.darkened(0.1), "sockel2": lead.darkened(0.28),
			"sockel_fuge": lead.darkened(0.6), "sockel_mass": Vector2(0.12, 1.0), "sockel_rau": 0.4, "fett": 0.55},
		"ceil": {"art": 0, "farbe1": Color("#b3a88e"), "farbe2": Color("#a0957b")},
		"trim": lead.darkened(0.45), "weg": 0.4}, rng)
	var st: Array = []
	var sp: Array = []
	var plan := not RoomKit.plan.is_empty()
	var left := -w * 0.5
	var right := w * 0.5
	var back := -d * 0.5
	var front := d * 0.5
	var cz := RoomKit.from_back(-0.5, 4.0)
	var top := ShopModels.TOP
	# Theke
	m.counter(Vector3(-0.2, 0.0, cz), 2.4, "holz", lead.lightened(0.22), "nuss")
	var reg := Vector3(0.2, top, cz)                       # links davon steht der Mitarbeiter, vor ihm bleibt die Platte frei
	m.register(reg, 0.0, 1.0)
	m.put("feuerzeug_box", Vector3(0.8, top, cz + 0.2), -0.12)
	m.put("los_spender", Vector3(-0.98, top, cz + 0.19), 0.1)
	m.put("trinkgeldglas", Vector3(0.62, top, cz + 0.21), 0.4)
	m.put("keksglas", Vector3(0.72, top + 0.008, cz - 0.05), 0.3)
	m.put("riegel_reihe", Vector3(-1.16, top, cz - 0.02), 0.04)
	m.put("erdnuesse", Vector3(-1.24, top, cz + 0.2), 0.3)
	m.put("winkekatze", Vector3(0.9, top, cz - 0.04), -0.25)
	# Rückwand: Tabak in der Mitte, links und rechts Holzregale
	var tx := -0.35
	m.put("tabakregal", Vector3(tx, 1.0, back))
	var dreh := 0.0
	for q in 2:
		dreh = rng.randf_range(-0.06, 0.06)
		m.put("kiste_bier" if q == 0 else "kiste_mate", Vector3(tx - 0.24 + q * 0.46, 0.0, back + 0.19), dreh, {"solid": true})
	m.put("kiste_bier", Vector3(tx + 0.22, 0.2262, back + 0.19), dreh)                 # im Rand der unteren Kiste
	var spirits: Array = [["reihe_schnaps", "reihe_schnaps_b", "reihe_wein"], ["reihe_wein_b", "reihe_wein", "reihe_schnaps"], ["reihe_konserven", "reihe_konserven_b", "reihe_glaeser"],
		["reihe_keks", "reihe_packungen", "reihe_suppe"], ["reihe_wasser", "reihe_mate", "reihe_limo"]]
	for s: float in [-1.0, 1.0]:
		var x := tx + s * 1.02
		while absf(x) + 0.5 < w * 0.5 + 0.001:
			RoomSupermarkt.stocked(m, "regal_holz", Vector3(x, 0, back + 0.002), 0.0, spirits, rng)
			x += s * 1.01
	# Getränkekühlschrank
	var fridge := Vector3(right - 0.36, 0.0, -1.2)
	m.put("kuehlschrank_getraenke" if v != 1 else "kuehlschrank_getraenke_b", fridge, -PI * 0.5, {"solid": true})
	RoomProps2.station(st, Vector3(right - 0.4, 0.0, -1.2), -PI * 0.5, 0.32, 0.8, 1.4, 1, 1.0)
	RoomProps2.spot(sp, Vector3(right - 0.4, 0.0, -1.2), -PI * 0.5, 0.32, 0.7)
	if plan:
		m.put("kuehltruhe", Vector3(right - 0.36, 0, 0.98), -PI * 0.5, {"solid": true})
		m.put("suesswarenstaender", Vector3(right - 0.19, 0, -0.42), -PI * 0.5, {"solid": true})
		m.put("zeitungswand", Vector3(-0.35, 0, front - 0.24), PI, {"solid": true})
		m.put("lotto_aufsteller", Vector3(0.5, 0, front - 0.24), PI, {"solid": true})
	else:
		m.put("zeitungswand", Vector3(left + 0.22, 0, 0.17), PI * 0.5, {"solid": true})
		m.put("kuehltruhe", Vector3(left + 0.36, 0, 1.32), PI * 0.5, {"solid": true})
		m.put("suesswarenstaender", Vector3(right - 0.19, 0, -0.42), -PI * 0.5, {"solid": true})
		RoomSupermarkt.stocked(m, "gondel", Vector3(right - 0.002, 0, 0.45), -PI * 0.5, [["reihe_chips", "reihe_chips_b"], ["reihe_keks", "reihe_chips"]], rng)
		m.put("lotto_aufsteller", Vector3(right - 0.23, 0, 1.4), -PI * 0.5, {"solid": true})
	# Wände
	RetailProps.title(root, m, title, Vector3(tx, 2.42, back + 0.02), lead.darkened(0.25), Color(0.96, 0.86, 0.6), "holz", 0.0, 2.2)
	m.put("uhr_%d" % (rng.randi() % 4), Vector3(right - 0.005, 2.3, 0.45), -PI * 0.5)
	if not plan:
		m.put("pinnwand", Vector3(left + 0.004, 1.95, 1.3), PI * 0.5)
		m.put("kalender", Vector3(left + 0.004, 1.9, -0.95), PI * 0.5)
		m.put("zettel_%d" % (rng.randi() % 8), Vector3(left + 0.004, 1.8, 0.62), PI * 0.5, {"roll": 0.05})
	else:
		m.put("pinnwand", Vector3(right - 0.004, 1.9, 1.0), -PI * 0.5)
		m.put("plakat_08", Vector3(left + 0.004, 1.85, 0.1), PI * 0.5, {"roll": 0.02})
		m.put("plakat_%02d" % [9, 10, 7][v], Vector3(left + 0.004, 1.8, 0.72), PI * 0.5, {"roll": -0.03})
		m.put("zettel_%d" % (rng.randi() % 8), Vector3(left + 0.004, 1.6, -0.42), PI * 0.5, {"roll": 0.07})
		m.put("kalender", Vector3(left + 0.004, 1.9, -0.95), PI * 0.5)
	for i in 2:
		m.put("aufkleber_%d" % [2, 5, 0, 3][(i + v) % 4], Vector3(0.45 + i * 0.2, 0.62 + i * 0.05, cz + ShopModels.size_of("theke_holz").end.z + 0.002), 0.0, {"roll": 0.2 - i * 0.35, "shadow": false})
	b.box(Vector3(w - 0.1, 0.035, 0.05), Vector3(0, 1.07, back + 0.025), lead.lightened(0.1))      # Abschluss der Vertäfelung, je Laden andersfarbig
	b.box(Vector3(0.05, 0.035, d - 0.1), Vector3(left + 0.025, 1.07, 0), lead.lightened(0.1))
	b.box(Vector3(0.05, 0.035, d - 0.1), Vector3(right - 0.025, 1.07, 0), lead.lightened(0.1))
	# Licht: warm über der Theke, eine Röhre im Kundenraum
	m.lamp(root, "lampe_schirm", Vector3(tx - 1.3, h, cz + 0.05), Color(1.0, 0.74, 0.42), 1.1, 4.0, {"tint": lead})
	m.lamp(root, "lampe_schirm", Vector3(tx + 1.3, h, cz + 0.05), Color(1.0, 0.74, 0.42), 0.0, 4.0, {"tint": lead})
	m.lamp(root, "lampe_roehre", Vector3(0.0, h - 0.01, 1.0), Color(0.95, 0.93, 0.82), 0.95, 5.0)
	RoomKit.lamp(root, Vector3(right - 1.0, 1.4, -1.1), Color(0.7, 0.88, 1.0), 0.45, 2.2)
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(-0.4, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
