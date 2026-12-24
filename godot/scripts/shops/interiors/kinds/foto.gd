class_name RoomFoto
extends RefCounted
## Fotoladen und Copyshop (Auftrag 67, nach Grundriss). Foto: Aufnahmeecke mit Hintergrund, Kamera auf Stativ und Studiolampen, Rahmenregale, Sofortdruck.
## Druck und Kopie: Kopierer in Reihe, Plotter, Papierrollen, Ordner und Papier. Warenfächer: 0 Bilderrahmen, 1 Speicherkarte, 2 Abzug vom Dom.

const FRAMES := ["rahmenreihe_0", "rahmenreihe_1"]
const PAPER := ["papierreihe", "ordnerreihe_0", "ordnerreihe_1", "heftreihe"]
const LOOKS := [["#cdd4d8", "#a5472c", "#96999a", "linoleum", "lack", "#2f3a42", "holz", "lampe_roehre"], ["#dcd3b6", "#2f5a6e", "#b7b0a2", "fliesen", "latten", "#2f5a6e", "holz", "lampe_feld"], ["#d3cfc8", "#26272b", "#6f5540", "dielen", "lack", "#26272b", "marmor", "lampe_schiene"],
	["#dbc8bb", "#7b3550", "#a6825c", "parkett", "holz", "#5a2d3e", "nuss", "lampe_kugel"], ["#c4d3cc", "#2f6b5a", "#a29d93", "terrazzo", "kachel", "#7fa899", "holz", "lampe_schiene"], ["#d6d0df", "#5a4a86", "#9a9aa0", "schach", "lack", "#5a4a86", "stein", "lampe_feld"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var copy := title.contains("Copy") or title.contains("Druck") or title.contains("Kopie")
	var L := RoomLayout.new(root, rng, rng.randf_range(0.25, 0.38), Vector3(5.0, 5.8, 3.1))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[1])
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"accent": lead, "ground2": Color(k[2]).lightened(0.3) if k[3] == "schach" else Color(k[2]).darkened(0.12), "decke": "platten" if copy else ""})
	var c := L.counter({"len": Vector2(1.5, 2.6), "back": 0.36, "face": k[4], "front": Color(k[5]), "top": k[6]})
	L.sign(title, lead.darkened(0.25).lerp(accent, 0.08), Color(0.97, 0.95, 0.9), "blech" if v % 2 == 0 else "holz", 2.4)
	if c != null:
		c.items([{"key": "laptop_1", "yaw": PI}, {"key": "papierreihe", "opt": {"scale": 0.5}, "w": 0.5}] if copy else [{"key": "kameras", "opt": {"scale": Vector3(0.6, 1, 1)}, "w": 0.55}, {"key": "tischlampe"}])
		c.back([L.piece("regal_hell", {"rack": [PAPER, PAPER, PAPER, PAPER, PAPER]} if copy else {"rack": [["hausreihe_kartons"], ["kameras"], ["hausreihe_kartons"], ["kameras"], ["elektroreihe"]]})])

	var frames := func(opt := {}) -> Dictionary:
		return L.piece("regal_hell" if v % 2 == 0 else "regal_weiss", {"rack": [FRAMES, FRAMES, FRAMES, FRAMES, FRAMES], "ware": 0, "look": 0.62, "h": 2.25, "max": 1, "w": 2.0, "name": "rahmen"}.merged(opt, true))
	var kiosk := L.mod(1.2, 0.54, func(R: RoomLayout, _l: float) -> void:
		RetailProps.flush(R.m, "fotokiosk", Vector3(-0.3, 0, 0.01), {"solid": true})
		R.m.put("hocker", Vector3(0.32, 0, 0.3), 0.2, {"solid": true})
		R.m.put("fotowand", Vector3(0.0, 2.0, 0.004), 0.0, {"scale": 0.7})
		R.station(2, 0.5, 0.52, 0.6, 1.2, -0.3)
		R.spot(0.54, 0.55, "browse", -0.3), {"h": 2.38, "front": 0.65, "max": 1, "name": "sofortdruck"})
	var kiosk2 := L.piece("fotokiosk", {"ware": 2, "look": 0.55, "front": 0.6, "name": "sofortdruck"})
	var cards := L.mod(1.01, 0.15, func(R: RoomLayout, _l: float) -> void:
		R.m.put("kabelwand", Vector3(0, 0.42, 0.004), 0.0, {"solid": true})
		R.station(1, 1.0, 0.14, 1.6, 1.2)
		R.spot(0.14, 0.62), {"h": 2.05, "front": 0.75, "max": 1, "name": "speicher"})
	var cards2 := RetailProps.boards(L, ["elektroreihe", "kameras", "elektroreihe"], 0.75, 0.42, {"ware": 1, "look": 0.6, "front": 0.65, "max": 1, "name": "speicher"})
	if not copy:
		var studio := func(deep: float, size := 1.0) -> Dictionary:      # Hintergrundrolle an der Wand, davor Kamera und Licht
			return L.mod(2.1 * size, deep, func(R: RoomLayout, _l: float) -> void:
				RetailProps.flush(R.m, "fotohintergrund", Vector3(0, 0, 0.02), {"scale": size})
				R.m.put("hocker", Vector3(0, 0.02, 0.62), 0.0, {"solid": true})
				R.m.put("studiolampe", Vector3(-0.8 * size, 0, 1.25), 2.5, {"solid": true})
				if deep > 1.6:
					R.m.put("stativkamera", Vector3(0.35, 0, deep - 0.3), PI, {"solid": true})
					R.m.put("studiolampe", Vector3(0.82, 0, 1.2), -2.5, {"solid": true})
				R.seat(Vector3(0, 0, 0.7), 0.0), {"h": 2.35, "front": 0.35, "far": L.door, "max": 1, "name": "studio"})
		RetailProps.one_of(L, [studio.call(2.1), studio.call(1.5), studio.call(1.5, 0.78)])
	RetailProps.one_of(L, [frames.call(), RetailProps.boards(L, [FRAMES, FRAMES, FRAMES], 0.7, 0.42, {"ware": 0, "look": 0.6, "front": 0.65, "max": 1, "name": "rahmen"})])
	RetailProps.one_of(L, [kiosk, kiosk2])
	RetailProps.one_of(L, [cards, cards2])
	if copy:
		var machines := func(n: int) -> Dictionary:
			return L.mod(n * 0.82, 0.8, func(R: RoomLayout, _l: float) -> void:
				for i in n:
					var x := (i - (n - 1) * 0.5) * 0.82
					RetailProps.flush(R.m, "kopierer", Vector3(x, 0, 0.03), {"solid": true})
					R.spot(0.78, 0.5, "browse", x)
				R.m.put("preistafel_druck", Vector3(0, 1.85, 0.004)), {"h": 2.3, "front": 0.7, "max": 1, "w": 2.0, "name": "kopierer"})
		RetailProps.one_of(L, [machines.call(3), machines.call(2), machines.call(1)])
		RetailProps.one_of(L, [L.mod(1.95, 0.56, func(R: RoomLayout, _l: float) -> void:
			RetailProps.flush(R.m, "plotter", Vector3(-0.32, 0, 0.03), {"solid": true})
			RetailProps.flush(R.m, "papierrollen", Vector3(0.66, 0, 0.03), {"solid": true})
			R.m.put("plakat_%02d" % ((v * 3 + 2) % 12), Vector3(-0.3, 1.7, 0.004)), {"h": 2.1, "front": 0.6, "name": "plotter"}), L.piece("plotter", {"front": 0.6, "name": "plotter"})])
	var list: Array = [L.piece("prospektstaender", {"max": 1, "front": 0.4, "w": 0.7}), L.piece("pflanze_bogenhanf", {"max": 1, "front": 0.0, "w": 0.6}), L.piece("pflanze_gummibaum", {"max": 1, "front": 0.0, "w": 0.6, "scale": 0.9}), RetailProps.waiting(L, 2, "stuhl_schale", lead.lerp(Color.WHITE, 0.45), false, {"w": 1.2}), frames.call({"max": 2, "w": 1.4 if copy else 2.6})]
	if copy:
		list.append_array([L.piece("regal_metall", {"rack": [["hausreihe_kartons"], PAPER, PAPER, ["hausreihe_kartons"]], "look": 0.6, "max": 3, "w": 2.6}), L.piece("papierrollen", {"max": 1, "front": 0.2}), L.piece("kartonstapel", {"max": 1, "front": 0.2, "w": 0.8}), L.piece("aktenschrank", {"max": 1, "front": 0.4, "w": 0.8})])
	else:
		list.append_array([L.piece("vitrine_alt", {"max": 1, "w": 1.4, "look": 0.6}), L.piece("kommode_0", {"max": 1, "front": 0.4, "w": 1.6, "h": 1.3, "more": func(R: RoomLayout, _l: float) -> void:
			RetailProps.flush(R.m, "kameras", Vector3(0, 0.835, 0.1))}), L.piece("bilderstapel", {"max": 1, "w": 0.9, "front": 0.3}), L.piece("spiegel_gross", {"max": 1, "w": 0.6})])
	L.walls_with(list, {"gap": 0.12, "share": 0.95})
	L.islands([RetailProps.table(L, "falttisch", ["heftreihe", "papierreihe", "ordnerreihe_0"]) if copy else RetailProps.table(L, "vorfuehrtisch", [FRAMES, FRAMES, ["kameras"]], {"ware": 0})], {"n": 1, "aisle": 0.75})
	L.window([L.mod(1.24, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
		RetailProps.flush(R.m, FRAMES[v % 2], Vector3(0, 0.46, -0.3)), {"h": 0.8}), L.mod(0.6, 0.36, func(R: RoomLayout, _l: float) -> void: R.m.put("pflanze_bogenhanf", Vector3(0, 0, -0.18), 0.0, {"solid": true}), {"h": 0.75})])
	L.hang([L.piece("fotowand", {"at": 1.75, "max": 2, "w": 4.0 if not copy else 1.0}), L.piece("gemaelde_%d" % (v % 8), {"at": 1.7, "max": 1}), L.piece("reiseplakat_%d" % (v % 8), {"at": 1.7, "max": 1}), L.piece("filmplakat_%d" % ((v + 2) % 8), {"at": 1.7, "max": 1}), RetailProps.boards(L, [FRAMES, FRAMES], 1.35, 0.42, {"max": 2, "w": 2.0}),
		L.piece("uhr_%d" % (v % 4), {"at": 2.25, "max": 1}), L.piece("zeiten_%d" % (v % 4), {"at": 1.6, "max": 1}), L.piece("pinnwand", {"at": 1.7, "max": 1 if copy else 0})], 7, 0.2)
	L.lamps({"key": k[7], "n": 3, "more": 2, "each": 6.5, "color": Rooms.COOL.lerp(Rooms.WARM, 0.3) if copy else Color(1.0, 0.95, 0.88), "energy": 1.1, "reach": 5.8})
	return L.finish()
