class_name RoomPost
extends RefCounted
## Post und Lotto (Auftrag 67, nach Grundriss): Schalter mit Waage und Postfächern, Regale voller Pakete, Lottoständer, Zeitungen, Stehpult, Kartons und
## Papier zum Verschicken. Keine Warenfächer.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.35, 0.45), Vector3(5.4, 6.4, 3.1))
	var v := L.style
	var lead := Color("#b8761c")
	RetailProps.look(L, Color("#dbd6c4"), Color("#8f938f"), "linoleum", {"accent": lead, "decke": "platten"})
	var c := L.counter({"len": Vector2(1.9, 3.2), "back": 0.52, "face": "lack", "front": Color("#2f3f52"), "top": "holz", "where": {"hinten": 3.0, "seite": 2.0, "schraeg": 1.0, "quer": 1.0}})
	L.sign(title, Color("#2f3f52").lerp(accent, 0.05), Color(0.98, 0.88, 0.6), "blech", 2.6)
	if c != null:
		c.items([{"key": "postwaage"}, {"key": "paketstapel_1", "opt": {"scale": 0.6}, "w": 0.4}, {"key": "riegelauslage", "z": 0.12}])
		c.back([L.piece("paketregal", {"max": 2, "w": 3.0}), L.piece("postfaecher", {"at": 1.5, "max": 1})])
	RetailProps.one_of(L, [L.piece("lotto_aufsteller", {"front": 0.5, "look": 0.55, "near": L.door, "name": "lotto"})])
	RetailProps.one_of(L, [L.piece("stehpult", {"front": 0.65, "look": 0.55, "name": "stehpult"})])
	RetailProps.one_of(L, [L.mod(1.02, 0.4, func(R: RoomLayout, _l: float) -> void:
		R.m.put("postfaecher", Vector3(0, 0.95, 0.004))
		RetailProps.flush(R.m, "bank_holz", Vector3(0, 0, 0), {"solid": true, "scale": Vector3(0.82, 1, 1)})
		RetailProps.flush(R.m, "karton", Vector3(0, 0.46, 0.0), {"scale": 0.6})
		R.spot(0.4, 0.55), {"h": 1.95, "front": 0.65, "name": "postfaecher"})])
	L.walls_with([L.piece("regal_hell", {"rack": [["hausreihe_kartons"], ["papierreihe"], ["heftreihe"], ["papierreihe"], ["ordnerreihe_0"]], "look": 0.6, "max": 2, "w": 2.6}), L.piece("zeitungswand", {"max": 2, "w": 2.6, "look": 0.6}), L.piece("regal_metall", {"rack": [["hausreihe_kartons"], ["hausreihe_kartons"], ["hausreihe_kartons"], ["hausreihe_kartons"]], "max": 1, "w": 1.4}),
		L.piece("paketstapel_0", {"max": 1, "front": 0.2}), L.piece("paketstapel_1", {"max": 1, "front": 0.2}), L.piece("papierrollen", {"max": 1, "front": 0.2}), L.piece("prospektstaender", {"max": 1, "front": 0.5}), L.piece("pflanze_bogenhanf", {"max": 1, "front": 0.0, "w": 0.6}), L.piece("muelleimer", {"max": 1, "front": 0.0, "w": 0.6}), L.piece("wartebank", {"max": 1, "tint": Color(1.2, 1.0, 0.7), "w": 0.9})], {"gap": 0.12, "share": 0.94})
	L.islands([RetailProps.table(L, "thementisch", ["heftreihe", "papierreihe", "heftreihe"], {"w": 1.5}), L.mod(1.7, 0.36, func(R: RoomLayout, _l: float) -> void: R.m.put("absperrung", Vector3(0, 0, 0.18), 0.0, {"solid": true, "scale": Vector3(0.9, 1, 1)}), {"h": 1.0, "max": 1})], {"n": 2, "aisle": 0.75})
	L.window([L.mod(1.24, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
		RetailProps.flush(R.m, "heftreihe", Vector3(0, 0.46, -0.32)), {"h": 0.75})])
	L.hang([L.piece("pinnwand", {"at": 1.7, "max": 1}), L.piece("plakat_01", {"at": 1.7, "max": 1}), L.piece("reiseplakat_2", {"at": 1.7, "max": 1}), L.piece("uhr_3", {"at": 2.25, "max": 1}), L.piece("kamera", {"at": 2.55, "max": 1}), L.piece("zeiten_%d" % (v % 4), {"at": 1.6, "max": 1}), L.piece("kalender", {"at": 1.6, "max": 1})], 7, 0.2)
	L.lamps({"key": "lampe_roehre", "n": 4, "more": 1, "each": 8.0, "color": Color(1.0, 0.97, 0.92), "energy": 1.25, "reach": 6.2})
	return L.finish()
