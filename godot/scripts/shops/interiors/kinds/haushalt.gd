class_name RoomHaushalt
extends RefCounted
## Haushaltswaren und Sonderposten (Auftrag 64, nach Grundriss seit Auftrag 67): Töpfe, Geschirr, Deko, Putzmittel in Regalen nach Abteilungen, Thementische
## in der Mitte, Pfannenwand hinter der Theke. Vier Arten: Küche, gedeckter Tisch, schöne Dinge (Vasen, Kerzen, Lampen) und Sonderposten (Körbe, Kartons, Metallregale).
## Warenfächer: 0 Becher, 1 Kerze, 2 Stofftasche, 3 Schokolade (Sonderposten: Wundertüte, Socken, Kekse, Tasche in derselben Reihenfolge).

const POP := [Color(0.72, 0.28, 0.22), Color(0.82, 0.6, 0.24), Color(0.32, 0.52, 0.42), Color(0.24, 0.42, 0.56), Color(0.74, 0.48, 0.5), Color(0.84, 0.8, 0.72), Color(0.5, 0.66, 0.66)]
const COOK := ["hausreihe_toepfe", "hausreihe_pfannen", "hausreihe_schuesseln", "hausreihe_dosen"]
const TABLE := ["hausreihe_teller", "hausreihe_glaeser", "hausreihe_becher", "hausreihe_tuecher"]
const DECO := ["hausreihe_vasen", "hausreihe_kerzen", "hausreihe_koerbe", "hausreihe_tuecher"]
const CLEAN := ["hausreihe_putzmittel", "hausreihe_kartons", "hausreihe_birnen", "hausreihe_werkzeug"]
const LOOKS := [        # Wand, Akzentwand, Boden, Bodenart, Theke, Front, Platte, Regal, halbes Regal, Lampe
	["#d9cdb6", "#8a3f2c", "#93714c", "dielen", "latten", "#6b472d", "holz", "regal_holz", "regal_holz_halb", "lampe_schirm"], ["#cdd6d6", "#2c5b62", "#a9a69e", "terrazzo", "lack", "#2c5b62", "stein", "regal_hell", "regal_hell_halb", "lampe_kugel"],
	["#dcd3a8", "#a87a1c", "#b5afa2", "fliesen", "holz", "#b88a3a", "holz", "regal_metall", "regal_hell_halb", "lampe_feld"], ["#d6c8c8", "#74404c", "#6f543c", "parkett", "kachel", "#a86f78", "nuss", "regal_holz", "regal_holz_halb", "lampe_korb"],
	["#c6d3bf", "#3e6a45", "#b9b4a6", "schach", "holz", "#3e6a45", "marmor", "regal_hell", "regal_hell_halb", "lampe_schiene"], ["#ccd1dc", "#39507d", "#8f8a80", "linoleum", "lack", "#d8d6cc", "holz", "regal_weiss", "regal_hell_halb", "lampe_schirm"],
	["#e0d6c8", "#5a4a40", "#a88358", "parkett", "stahl", "#4a5054", "dunkel", "regal_holz", "regal_hell_halb", "lampe_schiene"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.28, 0.42), Vector3(6.6, 7.2, 3.2))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[1])
	var focus := v % 3                      # 0 Küche, 1 gedeckter Tisch, 2 schöne Dinge, 3 Sonderposten
	if title.contains("Sonder") or title.contains("Pfennig"):
		focus = 3
	elif title.contains("Tisch") or title.contains("Tafel"):
		focus = 1
	elif title.contains("Dinge"):
		focus = 2
	var main: Array = [COOK, TABLE, DECO, CLEAN][focus]
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"accent": lead, "ground2": Color(k[2]).darkened(0.16), "sockel": "holz" if v % 4 == 3 else "", "sockel_c": lead.lerp(Color("#5a402c"), 0.5)})
	var c := L.counter({"len": Vector2(1.7, 2.6), "back": 0.36, "face": k[4], "front": Color(k[5]), "top": k[6]})
	L.sign(title, lead.darkened(0.3).lerp(accent, 0.08), Color(0.96, 0.9, 0.72), "holz" if v % 2 == 0 else "blech", 2.6)
	if c != null:
		c.items([{"draw": func(R: RoomLayout, _l: float) -> void:
			R.m.put("riegelauslage", Vector3(0, 0, 0.12))
			R.station(3, 0.55, 0.36, 0.35, 0.14), "w": 0.54}, {"key": "handtuchstapel", "yaw": 0.25, "opt": {"scale": 0.85}}, {"key": "pflanze_klein"}])
		if focus < 2:
			c.back([L.piece(k[8], {"rack": [["hausreihe_kartons"], ["hausreihe_kartons"], main, main], "h": 1.5})])
		else:
			c.back([L.piece(k[7], {"rack": [["hausreihe_kartons"], main, DECO, main, DECO]})])

	# Regale nach Abteilungen
	var rack := func(goods: Array, opt := {}) -> Dictionary:
		return L.piece(k[7], {"rack": [["hausreihe_kartons", "hausreihe_tuecher"], goods, goods, goods, ["hausreihe_kartons", "hausreihe_vasen", "hausreihe_birnen"]], "look": 0.62, "h": 2.15, "max": 2, "w": 2.0, "run": Vector2i(1, 2)}.merged(opt, true))
	var low := func(goods: Array, opt := {}) -> Dictionary:
		return L.piece(k[8], {"rack": [["hausreihe_kartons", "hausreihe_tuecher"], goods, goods, goods], "look": 0.6, "h": 1.5, "sh": 1.1, "mid": 0.8, "max": 1, "w": 1.6}.merged(opt, true))
	RetailProps.one_of(L, [rack.call(TABLE, {"ware": 0, "name": "becher"}), low.call(TABLE, {"ware": 0, "name": "becher"})])
	RetailProps.one_of(L, [low.call(DECO, {"ware": 1, "name": "kerzen"}), rack.call(DECO, {"ware": 1, "name": "kerzen"})])
	RetailProps.one_of(L, [L.mod(1.02, 0.36, func(R: RoomLayout, _l: float) -> void:
		RetailProps.flush(R.m, "bank_holz", Vector3(0, 0, 0.0), {"solid": true, "scale": Vector3(0.82, 1, 1)})
		RetailProps.flush(R.m, "hausreihe_tuecher", Vector3(0, 0.46, 0.1), {"shadow": false})
		R.m.put("wandbord", Vector3(0, 1.22, 0.004))
		RetailProps.flush(R.m, "hausreihe_koerbe", Vector3(0, 1.22, 0.03), {"shadow": false})
		R.m.put("wandbord", Vector3(0, 1.66, 0.004))
		RetailProps.flush(R.m, "tragetaschen", Vector3(-0.24, 1.66, 0.02), {"scale": 0.95})
		RetailProps.flush(R.m, "tragetaschen", Vector3(0.24, 1.66, 0.02), {"scale": 0.95})
		R.station(2, 0.95, 0.36, 1.3, 1.0)
		R.spot(0.36, 0.6), {"h": 2.1, "front": 0.7, "name": "taschen"})])
	var bed := L.mod(1.36, 0.84, func(R: RoomLayout, _l: float) -> void:
		var i := R.rng.randi() % 3
		R.m.put("thementisch", Vector3(0, 0, 0.42), 0.0, {"solid": true})
		R.m.put("auslage_%d" % i, Vector3(0, 0.78, 0.42))
		R.station([0, 2, 1][i], 1.1, 0.84, 0.5, 0.95)
		R.spot(0.84, 0.55), {"h": 1.45, "max": 3, "w": 2.6, "name": "thementisch"})
	var bin := L.piece("grabbelkorb", {"max": 3 if focus == 3 else 1, "w": 3.0 if focus == 3 else 0.6, "ware": 0, "look": 0.6, "sh": 0.4, "mid": 0.75, "h": 0.8, "name": "grabbelkorb", "more": func(R: RoomLayout, _l: float) -> void:
		R.m.put("haenge_sale", Vector3(0, R.h, 0.33))})
	var both := func(a: Array, b: Array) -> Dictionary:
		return L.mod(2.06, 0.74, func(R: RoomLayout, _l: float) -> void:
			for x: float in [-0.51, 0.51]:
				RetailProps.rack(R.m, k[8], Vector3(x, 0, 0.37), 0.0, [["hausreihe_kartons", "hausreihe_tuecher"], a, a, a], R.rng)
				RetailProps.rack(R.m, k[8], Vector3(x, 0, 0.37), PI, [b, b, b, b], R.rng)
			R.spot(0.74, 0.55, "browse", -0.5)
			R.spot(0.74, 0.55, "browse", 0.5), {"h": 1.5, "max": 2, "w": 1.8, "name": "doppelregal"})
	L.islands([bed, bin, both.call(main, DECO), both.call(COOK, TABLE).merged({"max": 1}, true), RetailProps.table(L, "tisch_lang", [TABLE, TABLE, DECO], {"w": 1.6 if focus == 1 else 0.6})], {"n": clampi(int(L.area() / 11.0), 2, 4), "aisle": 0.85})
	var list: Array = [rack.call(main, {"max": 3, "w": 3.0}), rack.call([TABLE, DECO, COOK, COOK][focus], {"max": 3}), rack.call([DECO, COOK, TABLE, DECO][focus], {"max": 2}), rack.call(CLEAN, {"max": 2, "w": 1.0 if focus < 3 else 2.4}),
		L.piece("eimerstapel", {"max": 1, "front": 0.2, "w": 0.7}), L.piece("besenstaender", {"max": 1, "front": 0.2, "w": 0.7}), L.piece("waeschestaender", {"max": 1, "front": 0.3, "w": 0.8}), L.piece("kartonstapel", {"max": 1, "front": 0.2, "w": 0.6}), L.piece("korb", {"max": 1, "front": 0.0, "w": 0.4})]
	if focus == 2:
		list.append_array([L.piece("kommode_0", {"w": 2.0, "front": 0.5, "max": 1, "h": 1.3, "more": func(R: RoomLayout, _l: float) -> void:
			RetailProps.flush(R.m, "hausreihe_vasen", Vector3(0, 0.835, 0.12))}), L.piece("spiegel_gross", {"max": 1}), L.piece("stehlampe", {"max": 1, "front": 0.0})])
	L.walls_with(list, {"gap": 0.08, "share": 0.96})
	L.window([L.mod(1.24, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
		RetailProps.flush(R.m, main[R.rng.randi() % main.size()], Vector3(0, 0.46, -0.3)), {"h": 0.85}), L.mod(0.6, 0.36, func(R: RoomLayout, _l: float) -> void: R.m.put("pflanze_bogenhanf", Vector3(0, 0, -0.18), 0.0, {"solid": true}), {"h": 0.75})])
	L.hang([L.piece("pfannenwand", {"at": 1.9, "max": 1 if focus < 3 else 0, "w": 3.0}), L.piece("kreide_haushalt", {"at": 1.75, "max": 1, "w": 2.0}), RetailProps.boards(L, [main, DECO], 1.35, 0.42, {"max": 3, "w": 3.0}), L.piece("uhr_2", {"at": 2.3, "max": 1}), L.piece("bild_%d" % (v % 8), {"at": 1.7, "max": 1}), L.piece("bild_%d" % ((v + 3) % 8), {"at": 1.7, "max": 1}),
		L.piece("zeiten_%d" % (v % 4), {"at": 1.6, "max": 1}), L.piece("wandspiegel", {"at": 1.6, "max": 1 if focus == 2 else 0})], 8, 0.18)
	# Lampen zum Kaufen über der Theke oder in der Mitte
	if focus != 3 and c != null and L.h > 2.75:
		var n := 4 if focus == 2 else 3
		for i in n:
			var p := c.xf * Vector3((i - (n - 1) * 0.5) * 0.42, 0, 0.1)
			L.m.put("lampenschirm_bunt", Vector3(p.x, L.h, p.z), i * 0.7, {"tint": POP[(i * 3 + v) % POP.size()], "scale": [0.8, 0.7, 0.9][i % 3], "shadow": false})
	L.lamps({"key": k[9], "n": 4, "more": 3, "each": 8.0, "color": Rooms.WARM if v % 2 == 0 else Color(1.0, 0.95, 0.88), "energy": 1.15, "reach": 6.5, "opt": {"tint": POP[v % POP.size()]} if k[9] == "lampe_schirm" else {}})
	return L.finish()
