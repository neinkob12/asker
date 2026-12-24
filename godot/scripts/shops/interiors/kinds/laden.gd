class_name RoomLaden
extends RefCounted
## Der allgemeine kleine Laden (Auftrag 67, nach Grundriss) in sieben Schwerpunkten: Geschenke, Trödel, Musik und Platten, Einrichtung, Schreibwaren,
## Handarbeit und Künstlerbedarf. Der Name entscheidet, sonst der Laden selbst; Farben, Böden, Theken, Regale und Lampen wechseln dazu. Keine Warenfächer.

@warning_ignore_start("integer_division")

const GIFTS := ["geschenkreihe_0", "geschenkreihe_1", "hausreihe_kerzen", "rahmenreihe_0", "hausreihe_becher"]
const JUNK := ["troedelreihe_0", "troedelreihe_1", "troedelreihe_2", "hausreihe_vasen", "silberreihe"]
const HOME := ["hausreihe_vasen", "hausreihe_kerzen", "kissenreihe", "hausreihe_koerbe", "rahmenreihe_1"]
const PAPER := ["papierreihe", "heftreihe", "ordnerreihe_0", "ordnerreihe_1", "pinselreihe"]
const WOOL := ["garnreihe_0", "garnreihe_1", "stoffballen", "knopfglaeser", "kissenreihe"]
const PAINT := ["farbtuben", "pinselreihe", "papierreihe", "farbtuben"]
const LOOKS := [        # Wand, Akzentwand, Theke, Front, Platte, Lampe, Regal
	["#dccfb6", "#8a4a2f", "holz", "#5e4028", "holz", "lampe_schirm", "regal_holz"], ["#ccd8d6", "#2f6470", "latten", "#d8d0c0", "nuss", "lampe_kugel", "regal_hell"], ["#e2cfc6", "#a5485a", "lack", "#a5485a", "marmor", "lampe_korb", "regal_weiss"],
	["#cfd6bd", "#5c7338", "kachel", "#93a56a", "holz", "lampe_kugel", "regal_holz"], ["#d6d0df", "#54457d", "holz", "#54457d", "nuss", "lampe_schirm", "regal_weiss"], ["#e3d9a8", "#b27f1f", "latten", "#6b4a2a", "holz", "lampe_feld", "regal_hell"],
	["#d3d5d8", "#2e3440", "lack", "#2e3440", "stein", "lampe_schiene", "regal_metall"], ["#e6d2ba", "#c0602c", "stahl", "#8a7a6a", "dunkel", "lampe_korb", "regal_holz"], ["#bfd6c9", "#1f6b52", "holz", "#1f6b52", "marmor", "lampe_schirm", "regal_hell"]]
const FLOORS := [["parkett", "#a07a54"], ["dielen", "#7a5a3e"], ["fliesen", "#b9b0a0"], ["schach", "#8c8f8a"], ["terrazzo", "#aaa396"], ["linoleum", "#8f8a80"], ["dielen", "#b08f68"]]


## Schwerpunkt aus dem Namen: 0 Geschenke, 1 Trödel, 2 Musik, 3 Einrichtung, 4 Schreibwaren, 5 Handarbeit, 6 Künstlerbedarf.
static func focus_of(title: String, v: int) -> int:
	if title.contains("Geschenk"):
		return 0
	if title.contains("Künstler"):
		return 6
	if title.contains("Wunder"):
		return 1 if v % 9 != 3 else 2
	if title.contains("Krims"):
		return [1, 2][v % 2]
	if title.contains("Herz"):
		return 0
	return [3, 4, 5][v % 3]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.26, 0.42), Vector3(5.2, 5.8, 3.1))
	var v := L.style
	var f := focus_of(title, v)
	var k: Array = LOOKS[(v * 2 + v / 9) % LOOKS.size()]
	var ground: Array = FLOORS[v % FLOORS.size()]
	var lead := Color(k[1])
	var goods: Array = [GIFTS, JUNK, JUNK, HOME, PAPER, WOOL, PAINT][f]
	RetailProps.look(L, Color(k[0]), Color(ground[1]), ground[0], {"accent": lead, "ground2": Color(ground[1]).lightened(0.3) if ground[0] == "schach" else Color(ground[1]).darkened(0.15), "sockel": "holz" if v % 4 == 1 else ("kachel" if v % 7 == 5 else ""), "sockel_c": lead.lerp(Color("#6a4c34"), 0.6) if v % 4 == 1 else Color("#d9d8cf")})
	var c := L.counter({"len": Vector2(1.4, 2.4), "back": 0.37, "face": k[2], "front": Color(k[3]), "top": k[4], "where": {"hinten": 2.0, "seite": 2.0, "schraeg": 1.6, "quer": 1.2}})
	L.sign(title, lead.darkened(0.3).lerp(accent, 0.1), Color(0.97, 0.92, 0.78), "holz" if v % 3 != 1 else "blech", 2.4)
	if c != null:
		c.items([[{"key": "schmuckkaestchen"}, {"key": "tischlampe"}], [{"key": "plattenspieler"}, {"key": "tischlampe"}], [{"key": "plattenspieler"}, {"key": "trompete", "yaw": 0.3}], [{"key": "tischlampe"}, {"key": "pflanze_klein"}], [{"key": "heftreihe", "opt": {"scale": 0.5}, "w": 0.5}, {"key": "schachteln"}],
			[{"key": "naehmaschine"}, {"key": "knopfglaeser", "opt": {"scale": 0.55}, "w": 0.5}], [{"key": "farbtuben", "opt": {"scale": 0.55}, "w": 0.52}, {"key": "pinselreihe", "opt": {"scale": 0.5}, "w": 0.45}]][f])
		if v % 2 == 0:
			c.back([L.piece(k[6], {"rack": [goods, goods, goods, goods, goods], "h": 2.2}), RetailProps.boards(L, [goods, goods, goods], 1.05, 0.42, {"max": 1, "w": 0.4})])
		else:
			c.back([RetailProps.boards(L, [goods, goods, goods], 1.05, 0.42, {"board": "wandbord" if v % 4 == 1 else "wandbord_dunkel", "max": 2})])
		if c.back_depth < 0.2:                  # schmaler Gang: nur Flaches an die Wand
			c.back([L.piece("gemaelde_%d" % ((v + 1) % 8), {"at": 1.65, "max": 1, "must": true}), L.piece("gemaelde_%d" % ((v + 6) % 8), {"at": 1.65, "max": 1}), L.piece("uhr_%d" % (v % 4), {"at": 1.7, "max": 1})])
		c.lamps("lampe_kugel", 1, Rooms.WARM, 0.8, 3.6)

	var rack := func(what: Array, opt := {}) -> Dictionary:
		return L.piece(k[6], {"rack": [what, what, what, what, what], "look": 0.62, "h": 2.2, "max": 2, "w": 2.2, "run": Vector2i(1, 2), "name": "regal"}.merged(opt, true))
	var low := func(what: Array, opt := {}) -> Dictionary:
		return L.piece("regal_holz_halb" if k[6] == "regal_holz" else "regal_hell_halb", {"rack": [what, what, what, what], "look": 0.6, "h": 1.5, "max": 1, "w": 1.6, "name": "halbregal"}.merged(opt, true))
	var chest := func(i: int, what: Array, art := "") -> Dictionary:      # Kommode mit Ware darauf und einem Bild darüber
		return L.piece("kommode_%d" % (i % 2), {"look": 0.6, "front": 0.65, "h": 2.15, "max": 1, "w": 1.8, "name": "kommode %d" % i, "more": func(R: RoomLayout, _l: float) -> void:
			RetailProps.flush(R.m, what[R.rng.randi() % what.size()], Vector3(0, 0.835, 0.14))
			R.m.put(art if art != "" else "gemaelde_%d" % ((v + i * 3) % 8), Vector3(0, 1.72, 0.004))})
	var crates := L.mod(1.35, 0.5, func(R: RoomLayout, _l: float) -> void:
		RetailProps.flush(R.m, "troedelkiste_0", Vector3(-0.33, 0, 0.03), {"solid": true})
		RetailProps.flush(R.m, "troedelkiste_1", Vector3(0.33, 0, 0.03), {"solid": true})
		RetailProps.flush(R.m, "troedelkiste_%d" % (v % 2), Vector3(-0.33, 0.293, 0.03))
		R.spot(0.5, 0.5), {"h": 1.0, "front": 0.5, "max": 1, "w": 1.6, "name": "kisten"})
	var records := L.piece("plattenkiste", {"look": 0.55, "front": 0.6, "max": 3 if f == 2 else 1, "w": 3.0 if f == 2 else 1.0, "run": Vector2i(1, 2), "h": 1.0, "name": "platten"})
	var living := L.mod(1.5, 0.95, func(R: RoomLayout, _l: float) -> void:      # Wohnecke zum Verkaufen: Sessel, Lampe, Tischchen
		RetailProps.flush(R.m, "sessel", Vector3(-0.25, 0, 0.05), {"solid": true, "tint": [Color(1.7, 0.92, 0.6), Color(0.8, 1.3, 1.25), Color(1.5, 0.85, 0.95), Color(1.2, 1.2, 0.7)][v % 4]})
		R.m.put("stehlampe", Vector3(0.52, 0, 0.26), 0.0, {"solid": true})
		R.seat(Vector3(-0.25, 0, 0.5), 0.0)
		R.m.put("gemaelde_%d" % ((v + 2) % 8), Vector3(-0.2, 1.75, 0.004)), {"h": 2.15, "front": 0.5, "max": 1, "w": 1.6, "name": "wohnecke"})
	var strings := L.mod(1.5, 0.14, func(R: RoomLayout, _l: float) -> void:
		R.m.put("gitarre_akustisch", Vector3(-0.5, 1.55, 0.004))
		R.m.put("gitarre_elektrisch", Vector3(0.0, 1.55, 0.004))
		R.m.put("geige", Vector3(0.42, 1.6, 0.004)), {"y": 1.0, "h": 2.2, "front": 0.0, "max": 1, "w": 5.0, "name": "saiten"})
	var easel := L.piece("staffelei", {"look": 0.6, "front": 0.5, "max": 2, "w": 1.6, "name": "staffelei"})
	var bust := L.piece("schneiderpuppe", {"front": 0.4, "max": 1, "w": 1.4, "name": "schneiderpuppe"})
	var sewing := L.mod(1.25, 0.74, func(R: RoomLayout, _l: float) -> void:
		R.m.put("tisch_lang", Vector3(0, 0, 0.4), 0.0, {"solid": true, "scale": Vector3(0.75, 1, 0.9)})
		R.m.put("naehmaschine", Vector3(-0.2, 0.75, 0.36), 0.1)
		R.m.put("knopfglaeser", Vector3(0.05, 0.75, 0.14), 0.0, {"scale": 0.8})
		R.m.put("hocker", Vector3(0.0, 0, 0.92), 0.2, {"solid": true}), {"h": 1.3, "front": 0.65, "max": 1, "w": 1.6, "name": "naehtisch"})
	var pots := [L.piece("pflanze_gummibaum", {"max": 1, "front": 0.0, "w": 0.6, "scale": 0.9}), L.piece("pflanze_bogenhanf", {"max": 1, "front": 0.0, "w": 0.5})]

	# Was der Schwerpunkt unbedingt braucht, dann die Wände, dann die Mitte
	var must: Array = [[[rack.call(GIFTS), low.call(GIFTS)], [chest.call(0, GIFTS)]], [[L.piece("vitrine_alt", {"look": 0.6, "name": "vitrine"}), rack.call(JUNK)], [crates], [L.piece("standuhr", {"front": 0.4, "name": "standuhr"})]],
		[[records], [rack.call(JUNK), low.call(JUNK)]], [[living], [chest.call(0, HOME)], [rack.call(HOME), low.call(HOME)]], [[rack.call(PAPER), low.call(PAPER)], [L.piece("papierrollen", {"front": 0.2, "name": "rollen"})]],
		[[rack.call(WOOL), low.call(WOOL)], [sewing], [bust]], [[easel], [rack.call(PAINT), low.call(PAINT)], [L.piece("leinwandstapel", {"front": 0.4, "name": "leinwaende"})]]][f]
	for group: Array in must:
		RetailProps.one_of(L, group, {"quiet": group != must[0]})
	var list: Array = [
		[rack.call(GIFTS, {"max": 3}), chest.call(1, GIFTS), low.call(["hausreihe_kerzen", "hausreihe_vasen"]), L.piece("vitrine_alt", {"max": 1, "w": 1.0}), rack.call(["kissenreihe", "geschenkreihe_0", "hausreihe_tuecher"], {"max": 1})],
		[rack.call(JUNK, {"max": 3}), L.piece("vitrine_alt", {"max": 2, "w": 1.8, "look": 0.6}), chest.call(1, JUNK), chest.call(0, JUNK), records, L.piece("bilderstapel", {"max": 1, "w": 1.4, "front": 0.4}), L.piece("spiegel_gross", {"max": 1}), living],
		[records, rack.call(JUNK, {"max": 2, "w": 1.4}), L.piece("standbox", {"max": 2, "front": 0.2, "w": 1.0}), chest.call(0, ["plattenspieler"], "filmplakat_%d" % (v % 8)), living, crates, low.call(["heftreihe"])],
		[chest.call(1, HOME), rack.call(HOME, {"max": 3}), L.piece("spiegel_gross", {"max": 1, "w": 1.6}), low.call(HOME), L.piece("stehlampe", {"max": 1, "front": 0.0, "w": 0.8}), L.piece("bilderstapel", {"max": 1, "front": 0.4}), L.piece("vitrine_alt", {"max": 1, "w": 0.8})],
		[rack.call(PAPER, {"max": 4, "w": 3.0}), low.call(["heftreihe", "pinselreihe"]), L.piece("prospektstaender", {"max": 1, "front": 0.4, "w": 1.0}), L.piece("katalogwand", {"max": 1, "w": 1.4, "look": 0.6}), L.piece("papierrollen", {"max": 1, "front": 0.2, "w": 0.8}), rack.call(["farbtuben", "pinselreihe"], {"max": 1, "w": 1.2})],
		[rack.call(WOOL, {"max": 4, "w": 3.0}), rack.call(["garnreihe_0", "garnreihe_1"], {"max": 2}), low.call(["knopfglaeser", "stoffballen"]), chest.call(0, WOOL), RetailProps.waiting(L, 1, "stuhl_holz", Color.WHITE, true), bust],
		[rack.call(PAINT, {"max": 4, "w": 3.0}), easel, L.piece("bilderstapel", {"max": 1, "front": 0.4, "w": 1.2}), L.piece("leinwandstapel", {"max": 2, "front": 0.4, "w": 1.2}), chest.call(1, PAINT), low.call(["papierreihe", "farbtuben"])]][f]
	list.append_array(pots)
	L.walls_with(list, {"gap": 0.12, "share": 0.95})
	var round_table := RetailProps.table(L, "tisch_rund", [["schmuckkaestchen", "tischlampe"][v % 2]], {"w": 0.7})
	var show := RetailProps.table(L, "thementisch", [goods, goods, goods], {"max": 2, "w": 2.0})
	var bench := RetailProps.table(L, "vorfuehrtisch", [goods, goods], {"max": 1, "w": 1.6})
	var both := L.mod(1.02, 0.74, func(R: RoomLayout, _l: float) -> void:
		for s in 2:
			RetailProps.rack(R.m, "regal_holz_halb" if k[6] == "regal_holz" else "regal_hell_halb", Vector3(0, 0, 0.37), PI * s, [goods, goods, goods, goods], R.rng)
		R.spot(0.74, 0.55), {"h": 1.5, "max": 1, "w": 1.2, "name": "doppelregal"})
	L.islands([[show, bench, round_table], [show, round_table, records.merged({"h": 1.0}, true)], [records.merged({"max": 2}, true), show], [show, L.piece("sessel", {"max": 1, "tint": Color(1.5, 1.0, 0.8)}), RetailProps.table(L, "couchtisch", [["hausreihe_vasen"]], {"w": 1.0})], [show, both], [both, show], [easel.merged({"front": 0.0}, true), bench, show]][f],
		{"n": clampi(int(L.area() / 11.0), 1, 3), "aisle": 0.75})
	L.window([L.mod(1.24, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
		RetailProps.flush(R.m, goods[(v + 1) % goods.size()], Vector3(0, 0.46, -0.3)), {"h": 0.85}), L.mod(0.6, 0.36, func(R: RoomLayout, _l: float) -> void: R.m.put("pflanze_bogenhanf", Vector3(0, 0, -0.18), 0.0, {"solid": true}), {"h": 0.75})])
	var hang: Array = [RetailProps.boards(L, [goods, goods], 1.3, 0.42, {"max": 2, "w": 2.4, "board": "wandbord_dunkel" if v % 2 == 0 else "wandbord"}), L.piece("gemaelde_%d" % ((v + 1) % 8), {"at": 1.7, "max": 1}), L.piece("gemaelde_%d" % ((v + 4) % 8), {"at": 1.7, "max": 1}), L.piece("bild_%d" % ((v + 6) % 8), {"at": 1.7, "max": 1}), L.piece("uhr_%d" % (v % 4), {"at": 2.25, "max": 1}), L.piece("zeiten_%d" % (v % 4), {"at": 1.6, "max": 1})]
	hang.append_array([[L.piece("wandspiegel", {"at": 1.6, "max": 1})], [L.piece("uhrenwand", {"at": 1.7, "max": 1, "w": 2.0}), strings.merged({"w": 1.0}, true)], [strings, L.piece("filmplakat_%d" % ((v + 3) % 8), {"at": 1.7, "max": 1, "w": 2.0}), L.piece("filmplakat_%d" % ((v + 5) % 8), {"at": 1.7, "max": 1, "w": 2.0})], [L.piece("wandspiegel", {"at": 1.6, "max": 2, "w": 1.6})],
		[L.piece("pinnwand", {"at": 1.7, "max": 1}), L.piece("kalender", {"at": 1.6, "max": 1})], [L.piece("farbkarte", {"at": 1.6, "max": 1})], [L.piece("farbkarte", {"at": 1.6, "max": 1, "w": 3.0}), L.piece("gemaelde_%d" % ((v + 7) % 8), {"at": 1.7, "max": 1, "w": 2.0})]][f])
	L.hang(hang, 7, 0.2)
	if f in [0, 1, 3] and L.w > 3.9 and v % 2 == 1:
		L.m.put("teppich", Vector3(L.door.x * 0.4, 0.031, L.d * 0.14), PI * 0.5 * (v / 2 % 2), {"tint": Color(0.7 + lead.r * 3.0, 0.7 + lead.g * 3.0, 0.7 + lead.b * 3.0)})
	L.lamps({"key": k[5], "n": 3, "more": 2, "each": 6.5, "color": Rooms.WARM if f != 4 else Color(1.0, 0.96, 0.9), "energy": 1.1, "reach": 5.8, "opt": {"tint": lead.lerp(Color.WHITE, 0.2)} if k[5] == "lampe_schirm" else {}, "yaw": PI * 0.5 * (v % 2)})
	return L.finish()
