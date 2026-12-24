class_name RoomOptiker
extends RefCounted
## Optiker (Auftrag 64, nach Grundriss seit Auftrag 67): Brillenwände, Anpasstische mit Spiegel, Messplatz mit Sehtafel, Drehständer, Pflege im Regal.
## Warenfächer: 0 Sonnenbrille, 1 Putztuch, 2 Lesebrille.

const LOOKS := [        # Wand, Akzentwand, Boden, Bodenart, Theke, Front, Platte, Lampe
	["#d2d7dc", "#3f5c7c", "#a58560", "parkett", "holz", "#7f93aa", "nuss", "lampe_feld"], ["#c6d0c0", "#2f5548", "#8a8880", "terrazzo", "latten", "#2f5548", "marmor", "lampe_kugel"],
	["#e2d3c4", "#a3573f", "#7a5a40", "dielen", "lack", "#a3573f", "holz", "lampe_schirm"], ["#e0dfda", "#26282d", "#b8b5ad", "fliesen", "lack", "#26282d", "stein", "lampe_schiene"],
	["#d6cadb", "#6c4a7d", "#9b948c", "linoleum", "kachel", "#a58fb3", "marmor", "lampe_kugel"], ["#dcd9c2", "#b08b2c", "#6b6f72", "schach", "holz", "#4a4d50", "holz", "lampe_schiene"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.18, 0.3), Vector3(4.6, 5.2, 3.1))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[1])
	var pale := lead.lerp(Color.WHITE, 0.6 if v % 2 == 0 else 0.85)
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"accent": lead, "ground2": Color(k[2]).lightened(0.35) if k[3] == "schach" else Color(k[2]).darkened(0.12)})
	var c := L.counter({"len": Vector2(1.4, 2.4), "back": 0.24, "face": k[4], "front": Color(k[5]), "top": k[6], "where": {"hinten": 2.4, "seite": 2.2, "schraeg": 1.4, "quer": 1.2}})
	L.sign(title, lead.lerp(accent, 0.1).darkened(0.35), Color(0.97, 0.96, 0.93), "blech" if v % 2 == 0 else "holz")
	if c != null:
		c.items([{"draw": func(R: RoomLayout, _l: float) -> void:
			for i in 3:
				R.m.put("brillenetui_%d" % ((i + v) % 4), Vector3(0.01 * i, i * 0.043, 0.12), 0.3 - 0.2 * i), "w": 0.2}, {"key": "standspiegel", "z": -0.05, "yaw": 0.3}, {"key": "brille_%d" % (v % 5), "z": 0.08}])
		c.back([L.piece("brillenwand_%d" % (v % 4), {"at": 0.25, "tint": pale, "h": 2.32, "solid": true}), RetailProps.boards(L, ["etuireihe", "putztuecher", "etuireihe"], 1.1, 0.38, {"w": 0.6, "max": 1})])
		c.lamps(k[7] if k[7] != "lampe_feld" and k[7] != "lampe_schiene" else "lampe_kugel", 1, Rooms.WARM, 0.8, 3.8, {"tint": lead} if k[7] == "lampe_schirm" else {})
	var wall := func(i: int, opt := {}) -> Dictionary:
		return L.mod(1.02, 0.22, func(R: RoomLayout, _l: float) -> void:
			R.m.put("brillenwand_%d" % ((i + v) % 4), Vector3(0, 0.25, 0.004), 0.0, {"tint": pale, "solid": true})
			R.b.box(Vector3(1.0, 0.25, 0.18), Vector3(0, 0.125, 0.094), lead.darkened(0.4))
			R.station(0, 1.0, 0.22, 1.8, 1.25)
			R.spot(0.22, 0.65), {"h": 2.32, "front": 0.8, "max": 1, "w": 3.0, "name": "brillenwand"}.merged(opt, true))
	var fit := func(i: int, free := false) -> Dictionary:      # Anpasstisch an der Wand: Kunde und Optiker sitzen sich gegenüber
		return L.mod(1.75, 0.76, func(R: RoomLayout, _l: float) -> void:
			R.m.put("tisch_klein" if (v + i) % 2 == 0 else "tisch_rund", Vector3(0, 0, 0.38), 0.0, {"solid": true})
			R.m.put("standspiegel", Vector3(-0.12, 0.75, 0.24), 0.5)
			R.m.put("brille_%d" % ((v + i * 3) % 8), Vector3(0.14, 0.75, 0.36), -0.6)
			R.m.put("brillenetui_%d" % ((v + i) % 4), Vector3(0.1, 0.75, 0.56), 0.4)
			R.m.put("stuhl_schale", Vector3(-0.62, 0, 0.38), PI * 0.5, {"tint": lead.lerp(Color.WHITE, 0.5), "solid": true})
			R.m.put("stuhl_schale", Vector3(0.62, 0, 0.38), -PI * 0.5, {"tint": lead.lerp(Color.WHITE, 0.5), "solid": true})
			R.seat(Vector3(-0.6, 0, 0.4), PI * 0.5)
			if not free:
				R.m.put("bild_%d" % ((v * 3 + i) % 8), Vector3(0, 1.75, 0.004)), {"h": 2.02, "front": 0.5, "max": 1, "w": 1.6, "name": "anpassen"}.merged({"h": 1.2, "front": 0.75} if free else {}, true))
	RetailProps.one_of(L, [wall.call(1)])
	RetailProps.one_of(L, [L.piece("regal_hell_halb" if v % 2 == 0 else "regal_weiss", {"rack": [["putztuecher"], ["etuireihe"], ["putztuecher", "etuireihe"], ["etuireihe"], ["putztuecher"]], "ware": 1, "look": 0.62, "front": 0.7, "sh": 1.2, "mid": 0.8, "name": "pflege"})])
	RetailProps.one_of(L, [L.piece("brillenstaender", {"ware": 2, "look": 0.6, "sh": 1.5, "front": 0.6, "name": "drehstaender"})])
	RetailProps.one_of(L, [fit.call(0)])
	RetailProps.one_of(L, [L.mod(0.76, 0.6, func(R: RoomLayout, _l: float) -> void:
		RetailProps.flush(R.m, "messgeraet", Vector3(0, 0, 0.06), {"solid": true})
		R.m.put("sehtafel", Vector3(0, 1.85, 0.004)), {"h": 2.3, "front": 0.6, "far": L.door, "name": "messplatz"})])
	L.walls_with([wall.call(2, {"max": 3, "run": Vector2i(1, 2)}), wall.call(3, {"max": 2}), fit.call(1), L.piece("spiegel_gross", {"max": 1, "w": 1.2}),
		L.piece("pflanze_gummibaum", {"max": 1, "front": 0.0, "w": 0.7}), L.piece("pflanze_bogenhanf", {"max": 1, "front": 0.0, "w": 0.6}), RetailProps.waiting(L, 2, "stuhl_schale", lead.lerp(Color.WHITE, 0.5), true, {"w": 1.0})], {"gap": 0.12, "share": 0.95})
	L.islands([RetailProps.table(L, "vorfuehrtisch", ["etuireihe", "etuireihe", "putztuecher"], {"ware": 1}), L.piece("brillenstaender", {"max": 1, "w": 1.0}), fit.call(5, true)], {"n": clampi(int(L.area() / 9.0), 1, 3), "aisle": 0.72})
	L.window([L.mod(Vector2(0.7, 1.7), 0.36, func(R: RoomLayout, l: float) -> void:
		if l < 1.25:
			R.m.put("pflanze_bogenhanf", Vector3(0, 0, -0.18), 0.0, {"solid": true})
			return
		R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
		for i in 5:
			R.m.put("brille_%d" % ((i + v) % 8), Vector3(-0.44 + i * 0.22, 0.46, -0.17), R.rng.randf_range(-0.3, 0.3)), {"h": 0.75})])
	L.hang([RetailProps.boards(L, ["etuireihe", "putztuecher"], 1.3, 0.4, {"max": 2, "w": 3.0, "tags": []}), L.piece("plakat_00", {"at": 1.75, "max": 1, "w": 2.0}), L.piece("uhr_2", {"at": 2.25, "max": 1}), L.piece("wandspiegel", {"at": 1.6, "max": 2}), L.piece("zeiten_%d" % (v % 4), {"at": 1.6, "max": 1}), L.piece("bild_%d" % ((v + 5) % 8), {"at": 1.75, "max": 1})], 6, 0.2)
	L.lamps({"key": k[7], "n": 3, "more": 2, "each": 6.5, "color": Color(1.0, 0.95, 0.88), "energy": 0.95, "reach": 5.5, "opt": {"tint": lead} if k[7] == "lampe_schirm" else {}, "yaw": PI * 0.5 * (v % 2)})
	return L.finish()
