class_name RoomKiosk
extends RefCounted
## Büdchen von innen (Auftrag 64, nach Grundriss seit Auftrag 67): eng und voll. Hinter der Theke Tabakwaren zwischen Holzregalen mit Flaschen, auf der
## Theke alles, was man im Vorbeigehen kauft, davor Zeitungen, Eistruhe, Naschregal, Lotto, Kühlschrank (Warenfach 1).

const LEAD := ["#2f5a48", "#2c4a6a", "#7a3326", "#5a4a2a", "#46305a", "#1f5560", "#6a5a48"]
const WALL := ["#b7a57e", "#a9ab93", "#bd9a76", "#c2b48c", "#aaa0a0", "#a8b0a4", "#c0a48a"]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, _accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, 0.6, Vector3(3.8, 4.0, 2.8))
	var v := L.style
	var lead := Color(LEAD[v % LEAD.size()])
	var wall := Color(WALL[(v * 3 + 1) % WALL.size()])
	var tiled := v % 3 != 1
	L.shell({
		"floor": {"art": 1, "farbe1": Color("#8a7a60"), "farbe2": Color("#5a4a3a"), "fuge": Color("#3f362c"), "mass": Vector2(0.2, 0.2), "schach": 1.0, "rau": 0.42} if tiled else
			{"art": 1, "farbe1": Color("#8d8a80"), "farbe2": Color("#7c786c"), "fuge": Color("#4c4840"), "mass": Vector2(0.3, 0.3), "rau": 0.45},
		"wall": {"art": 0, "farbe1": wall, "farbe2": wall.darkened(0.14), "sockel_art": 2, "sockel_h": 1.05, "sockel1": lead.darkened(0.1), "sockel2": lead.darkened(0.28),
			"sockel_fuge": lead.darkened(0.6), "sockel_mass": Vector2(0.12, 1.0), "sockel_rau": 0.4, "fett": 0.4},
		"ceil": {"art": 0, "farbe1": Color("#b3a88e"), "farbe2": Color("#a0957b")},
		"trim": lead.darkened(0.45)})
	var c := L.counter({"len": Vector2(1.5, 2.8), "back": 0.38, "face": ["holz", "latten", "holz"][v % 3], "front": lead.lightened(0.22), "top": ["nuss", "holz", "dunkel"][v % 3],
		"where": {"hinten": 2.0, "seite": 2.6, "schraeg": 1.0, "quer": 1.4}, "queue": 0.9})
	var spirits: Array = [["reihe_schnaps", "reihe_schnaps_b", "reihe_wein"], ["reihe_wein_b", "reihe_wein", "reihe_schnaps"], ["reihe_konserven", "reihe_konserven_b", "reihe_glaeser"],
		["reihe_keks", "reihe_packungen", "reihe_suppe"], ["reihe_wasser", "reihe_mate", "reihe_limo"]]
	L.sign(title, lead.darkened(0.25), Color(0.96, 0.86, 0.6))
	if c != null:
		var small := [{"key": "winkekatze"}, {"key": "riegel_reihe"}, {"key": "keksglas"}, {"key": "los_spender", "z": 0.12}, {"key": "feuerzeug_box", "z": 0.16}, {"key": "erdnuesse", "z": 0.18},
			{"key": "trinkgeldglas", "z": 0.2}, {"key": "zeitung"}, {"key": "tabakdose", "z": 0.1}]
		c.items(small)
		c.back([
			L.mod(1.02, 0.36, func(R: RoomLayout, _l: float) -> void:
				R.m.put("tabakregal", Vector3(0, 1.0, 0.004))
				for q in 2:
					R.m.put("kiste_bier" if q == 0 else "kiste_mate", Vector3(-0.24 + q * 0.46, 0.0, 0.19), R.rng.randf_range(-0.05, 0.05), {"solid": true}), {"must": true, "mid": true, "h": 2.1, "name": "tabak"}),
			L.piece("regal_holz", {"rows": spirits}),
			L.piece("leergut", {"turn": 0.0})])
		c.lamps("lampe_schirm", 2, Color(1.0, 0.74, 0.42), 1.1, 4.0, {"tint": lead})
	var fridge := "kuehlschrank_getraenke" if v % 2 == 0 else "kuehlschrank_getraenke_b"
	L.walls_with([
		L.piece(fridge, {"must": true, "ware": 1, "look": 0.7, "sh": 1.4, "front": 0.8, "run": Vector2i(1, 2), "max": 2, "w": 1.6, "name": "kuehlschrank"}),
		L.piece("zeitungswand", {"must": true, "look": 0.66, "max": 1}),
		L.piece("kuehltruhe", {"max": 1, "w": 2.0, "look": 0.62}),
		L.piece("regal_holz", {"rows": spirits, "w": 1.2, "max": 3, "run": Vector2i(1, 2), "look": 0.62}),
		L.piece("gondel", {"rows": [["reihe_chips", "reihe_chips_b"], ["reihe_keks", "reihe_chips"]], "w": 1.6, "max": 3, "run": Vector2i(1, 2), "look": 0.62}),
		L.piece("lotto_aufsteller", {"max": 1, "w": 1.6}),
		L.piece("suesswarenstaender", {"max": 2, "w": 1.6}),
		L.piece("leergut", {"max": 1, "w": 0.8}),
		L.piece("kiste_bier", {"max": 2, "w": 0.4}),
		L.piece("muelleimer", {"max": 1, "w": 0.3})], {"gap": 0.05, "share": 0.97})
	L.islands([L.piece("suesswarenstaender", {"max": 1})], {"n": 1, "aisle": 0.95})
	L.hang([
		L.piece("uhr_%d" % (v % 4), {"at": 2.25, "max": 1}),
		L.piece("pinnwand", {"at": 1.9, "max": 1}),
		L.piece("kalender", {"at": 1.85, "max": 1}),
		L.piece("plakat_%02d" % ((v * 5 + 8) % 12), {"at": 1.8, "max": 1}),
		L.piece("plakat_%02d" % ((v * 5 + 3) % 12), {"at": 1.75, "max": 1}),
		L.piece("zettel_%d" % (v % 8), {"at": 1.62, "max": 1, "roll": 0.05})], 5)
	L.lamps({"key": "lampe_roehre", "n": 2, "each": 7.0, "color": Color(0.95, 0.93, 0.82), "energy": 0.95, "reach": 5.0})
	return L.finish()
