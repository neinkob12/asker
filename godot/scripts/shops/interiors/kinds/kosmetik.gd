class_name RoomKosmetik
extends RefCounted
## Kosmetik und Nagelstudio (Auftrag 67, nach Grundriss): Kosmetik mit Behandlungsliegen hinter Paravents, Pflege im Regal, Schminktisch, Sofa.
## Nagelstudio mit Nageltischen für Kundin und Mitarbeiterin, Wand voller Lacke, Fußpflegestuhl. Warenfach Kosmetik: 0 Handcreme (1 Massage an der Liege).

const CREAM := ["cremereihe_0", "cremereihe_1", "cremereihe_2"]
const LOOKS := [        # Wand, Akzentwand, Boden, Bodenart, Theke, Front, Platte, Lampe, Bezug
	["#e3d3cc", "#b0705f", "#a88663", "parkett", "latten", "#e0cfc0", "marmor", "lampe_kugel", "#c98a78"], ["#d8c6d6", "#7a3f75", "#c2beb8", "fliesen", "lack", "#7a3f75", "marmor", "lampe_schiene", "#b687b0"],
	["#cddccf", "#4c7a62", "#b8a58a", "dielen", "holz", "#a98a62", "holz", "lampe_korb", "#87ad97"], ["#dcd6cc", "#3a4a52", "#8f8c86", "terrazzo", "lack", "#3a4a52", "stein", "lampe_kugel", "#8a9aa2"],
	["#e6d8b8", "#b58430", "#9a7c5a", "parkett", "kachel", "#d6b06a", "nuss", "lampe_schirm", "#d2a95c"], ["#c6d8df", "#2f6d85", "#b9bdbd", "linoleum", "lack", "#e4e6e4", "marmor", "lampe_feld", "#7fb0c2"],
	["#e4c9ce", "#a83f58", "#6f5643", "dielen", "latten", "#a83f58", "holz", "lampe_kugel", "#cf7f90"], ["#d3cde0", "#5b4a94", "#a7a2a0", "schach", "kachel", "#a89ad0", "stein", "lampe_schiene", "#9a8cc8"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.15, 0.28), Vector3(5.0, 5.4, 3.0))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[1])
	var soft := Color(k[8])
	var chairs := Color(soft.r * 2.2, soft.g * 2.2, soft.b * 2.2)
	var nails := title.contains("Nagel") or title.contains("Nägel")
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"accent": lead, "ground2": Color(k[2]).lightened(0.3) if k[3] == "schach" else Color(k[2]).darkened(0.12), "sockel": "kachel" if v % 4 == 3 else ""})
	var c := L.counter({"len": Vector2(1.3, 2.1), "back": 0.3, "face": k[4], "front": Color(k[5]), "top": k[6], "where": {"hinten": 1.0, "seite": 2.2, "schraeg": 1.8, "quer": 1.4}})
	L.sign(title, lead.darkened(0.2).lerp(accent, 0.1), Color(0.97, 0.95, 0.92), "blech" if v % 2 == 0 else "holz", 2.3)
	if c != null:
		c.items([{"key": "nagellack" if nails else "lippenstifte"}, {"key": "tischlampe"}, {"key": "pflanze_klein"}])
		c.back([RetailProps.boards(L, CREAM, 1.05, 0.38, {"max": 2}) if not nails else L.piece("nagellackwand", {"at": 1.6, "max": 1}), L.piece("preistafel_nagel" if nails else "preistafel_kosmetik", {"at": 1.7, "max": 1})])
		c.lamps("lampe_kugel", 1, Rooms.WARM, 0.8, 3.6)

	var couch := func(i: int) -> Dictionary:      # Liege mit Paravent am Fußende und Gerätewagen
		return L.mod(2.45, 1.5, func(R: RoomLayout, _l: float) -> void:
			R.m.put("liege_%d" % ((v + i) % 2), Vector3(-0.2, 0, 0.42), 0.0, {"solid": true})
			R.m.put("geraetewagen", Vector3(-0.85, 0, 1.12), 0.3, {"solid": true})
			R.m.put("hocker", Vector3(-0.3, 0, 1.08), 0.2, {"solid": true})
			R.m.put("paravent_%d" % ((v + i) % 2), Vector3(1.08, 0, 0.75), PI / 2.0, {"solid": true, "scale": Vector3(0.94, 1, 1)})
			R.m.put("gemaelde_%d" % ((v + i * 3) % 8), Vector3(-0.2, 1.75, 0.004))
			R.station(1, 0.7, 0.82, 0.5, 0.95, 0.45)
			R.spot(0.8, 0.55, "browse", 0.45), {"h": 2.1, "front": 0.4, "max": 1, "far": L.door, "name": "liege"})
	var plain := func(i: int) -> Dictionary:
		return L.mod(1.95, 0.8, func(R: RoomLayout, _l: float) -> void:
			R.m.put("liege_%d" % ((v + i) % 2), Vector3(0, 0, 0.42), 0.0, {"solid": true})
			R.m.put("wandbord", Vector3(0, 1.5, 0.004))
			RetailProps.flush(R.m, CREAM[i % 3], Vector3(0, 1.5, 0.03))
			R.station(1, 1.2, 0.8, 0.5, 0.95), {"h": 2.0, "front": 0.5, "max": 1, "far": L.door, "name": "liege"})
	var table := func(i: int, opt := {}) -> Dictionary:      # Nageltisch: Mitarbeiterin an der Wand, Kundin davor
		return L.mod(1.12, 1.5, func(R: RoomLayout, _l: float) -> void:
			R.m.put("buerostuhl", Vector3(0, 0, 0.36), 0.1 * (i % 3 - 1), {"solid": true, "tint": lead.darkened(0.2)})
			R.m.put("nageltisch", Vector3(0, 0, 0.84), 0.0, {"solid": true})
			R.m.put("stuhl_polster", Vector3(0, 0, 1.28), PI, {"solid": true, "tint": chairs})
			R.seat(Vector3(0, 0, 1.3), PI), {"h": 1.25, "front": 0.45, "max": 3, "w": 3.0, "name": "nageltisch"}.merged(opt, true))
	var foot := L.mod(0.95, 1.3, func(R: RoomLayout, _l: float) -> void:
		RetailProps.flush(R.m, "fusspflegestuhl", Vector3(0, 0, 0.02), {"solid": true})
		R.seat(Vector3(0, 0, 0.75), 0.0), {"h": 1.3, "front": 0.55, "max": 1, "w": 2.0, "name": "fusspflege"})
	var shelf := L.piece("regal_weiss" if v % 2 == 0 else "regal_hell", {"rack": [CREAM, ["hausreihe_tuecher"], CREAM, CREAM, ["flakonreihe_0", "flakonreihe_1"]], "ware": 0, "look": 0.62, "h": 2.25, "max": 1, "w": 1.8, "name": "pflege"})
	var makeup := L.piece("schminktisch", {"tint": soft.lerp(Color.WHITE, 0.45), "front": 0.7, "max": 1, "w": 1.4, "name": "schminktisch", "more": func(R: RoomLayout, _l: float) -> void:
		var y := RetailProps.mark("schminktisch", "oben").y
		R.m.put("lippenstifte", Vector3(-0.32, y, 0.26), 0.1)
		R.m.put("nagellack", Vector3(0.3, y, 0.27), -0.12)
		R.m.put("hocker", Vector3(0.05, 0.0, 0.72), 0.3, {"solid": true})})
	if nails:
		RetailProps.one_of(L, [table.call(0)])
		RetailProps.one_of(L, [table.call(1)], {"quiet": true})
		RetailProps.one_of(L, [L.mod(1.02, 0.36, func(R: RoomLayout, _l: float) -> void:
			RetailProps.flush(R.m, "bank_holz", Vector3(0, 0, 0), {"solid": true, "scale": Vector3(0.82, 1, 1)})
			RetailProps.flush(R.m, "hausreihe_tuecher", Vector3(0, 0.46, 0.05))
			R.m.put("nagellackwand", Vector3(0, 0.95, 0.004))
			R.spot(0.36, 0.55), {"h": 1.95, "front": 0.6, "name": "lackwand"})])
		RetailProps.one_of(L, [foot], {"quiet": true})
	else:
		RetailProps.one_of(L, [couch.call(0), plain.call(0)])
		RetailProps.one_of(L, [shelf, RetailProps.boards(L, CREAM, 0.7, 0.42, {"ware": 0, "look": 0.6, "front": 0.5, "max": 1, "name": "pflege"})])
		if L.area() > 24.0:
			RetailProps.one_of(L, [couch.call(1), plain.call(1)], {"quiet": true})
		RetailProps.one_of(L, [makeup], {"quiet": true})
	RetailProps.one_of(L, [RetailProps.lounge(L, "sofa_%d" % (v % 2)) if v % 2 == 0 else RetailProps.waiting(L, 2, "stuhl_polster", chairs, true), RetailProps.waiting(L, 2, "stuhl_polster", chairs, false), RetailProps.waiting(L, 1, "stuhl_polster", chairs, false)])
	var list: Array = [shelf.merged({"max": 2}, true), makeup, L.piece("kommode_1", {"max": 1, "front": 0.4, "w": 1.2, "h": 1.4, "more": func(R: RoomLayout, _l: float) -> void:
			R.m.put("tischlampe", Vector3(-0.3, 0.835, 0.24), 0.0, {"tint": soft.lightened(0.3)})
			RetailProps.flush(R.m, CREAM[v % 3], Vector3(0.1, 0.835, 0.1), {"scale": Vector3(0.6, 1, 1)})}),
		L.piece("spiegel_gross", {"max": 1, "w": 1.0}), L.piece("geraetewagen", {"max": 1, "w": 0.9, "front": 0.3}), L.piece("pflanze_palme", {"max": 1, "front": 0.0, "w": 0.7, "scale": 0.8}), L.piece("pflanze_gummibaum", {"max": 1, "front": 0.0, "w": 0.7, "scale": 0.9}), L.piece("stehlampe", {"max": 1, "front": 0.0, "w": 0.6})]
	if nails:
		list.append_array([table.call(2), foot])
	L.walls_with(list, {"gap": 0.15, "share": 0.92})
	L.islands([table.call(3, {"max": 2, "h": 1.25}), RetailProps.table(L, "tisch_rund", ["nagellack", "nagellack"], {"w": 1.0})] if nails else [RetailProps.table(L, "tisch_rund", ["schmuckkaestchen", "lippenstifte"], {"w": 0.4}), RetailProps.table(L, "vorfuehrtisch", [CREAM, ["flakonreihe_0"], CREAM], {"ware": 0})], {"n": clampi(int(L.area() / 14.0), 1, 2), "aisle": 0.75})
	L.window([L.mod(1.24, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
		R.m.put("pflanze_klein", Vector3(-0.4, 0.46, -0.19))
		RetailProps.flush(R.m, CREAM[v % 3], Vector3(0.15, 0.46, -0.3), {"scale": Vector3(0.8, 1, 1)}), {"h": 0.8}), L.mod(0.6, 0.36, func(R: RoomLayout, _l: float) -> void: R.m.put("pflanze_bogenhanf", Vector3(0, 0, -0.18), 0.0, {"solid": true}), {"h": 0.75})])
	L.hang([L.piece("nagellackwand", {"at": 1.6, "max": 2 if nails else 0, "w": 3.0}), L.piece("wandspiegel", {"at": 1.6, "max": 2}), L.piece("gemaelde_%d" % ((v + 1) % 8), {"at": 1.7, "max": 1}), L.piece("gemaelde_%d" % ((v + 5) % 8), {"at": 1.7, "max": 1}), L.piece("preistafel_nagel" if nails else "preistafel_kosmetik", {"at": 1.7, "max": 0 if c != null else 1}),
		RetailProps.boards(L, ["hausreihe_kerzen", CREAM], 1.35, 0.4, {"max": 1, "w": 1.6}), L.piece("uhr_%d" % (v % 4), {"at": 2.2, "max": 1}), L.piece("zeiten_%d" % (v % 4), {"at": 1.6, "max": 1})], 7, 0.2)
	L.lamps({"key": k[7], "n": 3, "more": 2, "each": 6.0, "color": Color(1.0, 0.93, 0.86), "energy": 1.0, "reach": 5.5, "opt": {"tint": soft} if k[7] == "lampe_schirm" else {}})
	return L.finish()
