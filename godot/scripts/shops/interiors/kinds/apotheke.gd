class_name RoomApotheke
extends RefCounted
## Apotheke und Sanitätshaus (Auftrag 64, nach Grundriss seit Auftrag 67): Theke mit Spuckschutz vor einer Wand aus Schubladen, Freiwahl in hohen Regalen,
## Warteecke, Waage, Wasserspender. Sanitätshäuser haben statt der Schubladen Regale mit Bandagen, eine Liege hinter dem Paravent und einen Spiegel.
## Warenfächer Apotheke: 0 bis 3 Regale, 4 Traubenzucker auf der Theke; Sanitätshaus: 0 bis 2.

const MED := ["medreihe_0", "medreihe_1", "medreihe_2", "medreihe_3", "medreihe_4", "medreihe_5"]
const BODY := ["reihe_gesund_0", "reihe_gesund_1", "reihe_koerper_1", "reihe_koerper_2"]
const LOOKS := [        # Wand, Akzentwand, Boden, Bodenart, zweite Bodenfarbe, Holz der Schubladen, Theke, Front, Platte, Schild
	["#d5dcd6", "#2f6a55", "#c9c6bd", "fliesen", "#bdb9ae", "#e0ded6", "lack", "#2f6a55", "stein", "#1d5a40"], ["#d9c9ae", "#5a4632", "#8c6a48", "parkett", "#775839", "#8a5f3c", "holz", "#6b472d", "marmor", "#2b4634"],
	["#c4d2da", "#2c5570", "#b9bcbd", "schach", "#7d95a3", "#d2d8da", "latten", "#e8e6df", "stein", "#1f4a66"], ["#dfd3c8", "#a3564a", "#a99f92", "terrazzo", "#978d80", "#c9b7a0", "latten", "#e8dfd2", "holz", "#7a2f2a"],
	["#ccd6bf", "#5f7a3c", "#9b8362", "dielen", "#866f50", "#b79566", "kachel", "#93a873", "nuss", "#3f5a26"], ["#d6d4dc", "#4c4a72", "#a5a5aa", "linoleum", "#95959a", "#c6c4d2", "lack", "#d8d6e0", "stein", "#3a386a"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.2, 0.34), Vector3(5.0, 5.6, 3.1))
	var v := L.style
	var care := title.contains("Sanit")
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[1])
	var pale := Color(0.93, 0.95, 0.94)
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"ground2": Color(k[4]), "accent": lead, "sockel": "kachel" if v % 3 == 2 else "", "sockel_c": Color("#dfe6e6"), "decke": "platten" if v % 2 == 0 else ""})
	var c := L.counter({"len": Vector2(1.9, 3.2), "back": 0.5 if not care else 0.36, "face": k[6], "front": Color(k[7]), "top": k[8], "where": {"hinten": 4.0, "seite": 1.4, "schraeg": 0.8, "quer": 0.8}})
	L.sign(title, Color(k[9]).lerp(accent, 0.08), Color(0.96, 0.96, 0.92), "holz" if v % 3 == 1 else "blech", 2.4)
	if c != null:
		c.items([{"draw": func(R: RoomLayout, _l: float) -> void:
			R.m.put("reihe_riegel", Vector3(0, 0, 0.16), 0.0, {"scale": Vector3(0.62, 1, 1)})
			if not care:
				R.station(4, 0.6, 0.36, 0.35, 0.12), "w": 0.6}, {"key": "blutdruck"}, {"key": "schachteln"}, {"key": "moerser" if v % 2 == 0 else "pflanze_klein"}])
		L.draw_at(c.xf * Transform3D(Basis.IDENTITY, Vector3(c.clerk_x, L.TOP, 0.22)), func(R: RoomLayout, _l: float) -> void: R.m.put("spuckschutz", Vector3.ZERO, 0.0, {"shadow": false, "scale": Vector3(0.53, 0.95, 1)}), 1.0)
		var drawers := L.piece("schubladenwand", {"tint": Color(k[5]), "h": 2.16, "more": func(R: RoomLayout, _l: float) -> void:
			for i in 3:
				var x := -0.3 + i * 0.3
				if (i + v) % 4 == 1:
					R.m.put("moerser", Vector3(x, 2.15, 0.2), 0.7, {"scale": 1.1})
				else:
					R.m.put("apothekerglas_%d" % ((i + v) % 3), Vector3(x, 2.15, 0.2), R.rng.randf_range(-0.25, 0.25), {"scale": R.rng.randf_range(0.8, 0.95)})})
		if care:
			c.back([L.piece("regal_weiss", {"rack": [BODY, ["hausreihe_kartons"], ["hausreihe_tuecher"], BODY, MED]})])
		elif L.h > 2.75:
			c.back([drawers])
		else:
			c.back([L.piece("regal_weiss", {"rack": [MED, MED, MED, MED, MED]})])
		c.lamps("lampe_kugel", 1, Color(1.0, 0.95, 0.88), 0.7, 3.6)

	var shelf := func(ware: int, i: int, opt := {}) -> Dictionary:
		var rows: Array = []
		for r in 6:
			rows.append(BODY if (r + i) % 3 == 0 or care and r % 2 == 0 else MED)
		return L.piece("gondel_hoch", {"rack": rows, "ware": ware, "look": 0.62, "tint": pale, "h": 2.36, "max": 1, "w": 2.4, "name": "freiwahl %d" % ware, "more": func(R: RoomLayout, _l: float) -> void:
			R.m.put(["regalkopf_gesund", "regalkopf_pflege", "regalkopf_koerper"][i % 3], Vector3(0, 2.1, 0.0), 0.0, {"tint": lead.lightened(0.1)})}.merged(opt, true))
	var low := func(ware: int, i: int, opt := {}) -> Dictionary:
		return L.piece("gondel" if i % 2 == 0 else "regal_hell_halb", {"rack": [BODY, MED, MED, BODY if i % 2 == 0 else ["pflanze_klein"]], "ware": ware, "look": 0.62, "tint": pale, "sh": 1.3, "mid": 0.8, "h": 1.5, "max": 1, "w": 2.0, "name": "freiwahl %d" % ware}.merged(opt, true))
	var wares := 3 if care else 4
	for i in wares:
		RetailProps.one_of(L, [low.call(i, i)] if (i + v) % 3 == 2 else [shelf.call(i, i), low.call(i, 0)])
	var tint := lead.lerp(Color.WHITE, 0.55)
	RetailProps.one_of(L, [RetailProps.waiting(L, 2, "stuhl_schale", tint, v % 2 == 0), RetailProps.waiting(L, 1, "stuhl_schale", tint, false)], {"quiet": true})
	var list: Array = [shelf.call(0, 1, {"max": 2}), low.call(1, 2, {"max": 2}), low.call(2, 1, {"max": 2, "w": 1.6}), shelf.call(3, 2, {"max": 2, "w": 1.6}),
		L.piece("waage", {"max": 1, "front": 0.5, "w": 1.4}), L.piece("prospektstaender", {"max": 1, "front": 0.5, "w": 1.6}), L.piece("wasserspender", {"max": 1, "front": 0.4, "w": 1.2}),
		L.piece("pflanze_bogenhanf", {"max": 1, "front": 0.0, "w": 0.7}), L.piece("pflanze_gummibaum", {"max": 1, "front": 0.0, "w": 0.7})]
	if care:
		var fit := L.mod(1.95, 0.98, func(R: RoomLayout, _l: float) -> void:
			R.m.put("liege_1", Vector3(0, 0, 0.42), 0.0, {"solid": true}), {"h": 0.9, "front": 0.6, "max": 1, "far": L.door, "name": "liege"})
		RetailProps.one_of(L, [fit], {"quiet": true})
		list.append_array([L.piece("spiegel_gross", {"max": 1, "w": 2.0}), L.piece("puppe_%d" % (v % 4), {"max": 1, "front": 0.3, "w": 1.6}), L.piece("umkleide", {"tint": tint, "max": 1, "w": 2.0, "h": 2.6, "front": 0.8})])
	L.walls_with(list, {"gap": 0.1, "share": 0.96})
	var both := L.mod(1.02, 0.86, func(R: RoomLayout, _l: float) -> void:
		for s in 2:
			RetailProps.rack(R.m, "gondel_tief", Vector3(0, 0, 0.43), PI * s, [BODY, MED, BODY], R.rng, {"tint": pale})
		R.station(v % wares, 1.0, 0.86, 1.1, 0.7)
		R.spot(0.86, 0.55), {"h": 1.25, "max": 2, "name": "doppelregal"})
	L.islands([both, RetailProps.table(L, "aktionskorb", [], {"w": 0.8, "tint": lead.lerp(Color.WHITE, 0.4)})], {"n": clampi(int(L.area() / 11.0), 1, 3), "aisle": 0.85})
	L.window([L.mod(Vector2(0.7, 1.6), 0.36, func(R: RoomLayout, l: float) -> void:
		if l > 1.25:
			R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
			RetailProps.flush(R.m, MED[v % 6], Vector3(0, 0.46, -0.3))
		else:
			R.m.put("pflanze_bogenhanf", Vector3(0, 0, -0.18), 0.0, {"solid": true}), {"h": 0.8})])
	L.hang([RetailProps.boards(L, [MED, BODY], 1.3, 0.4, {"max": 2, "w": 3.0}), L.piece("apothekenkreuz", {"at": 2.1, "max": 1, "w": 4.0}), L.piece("plakat_03", {"at": 1.7, "max": 1}), L.piece("plakat_04", {"at": 1.7, "max": 1}), L.piece("bild_%d" % ((v + 3) % 8), {"at": 1.7, "max": 1}), L.piece("schild_diskret", {"at": 1.75, "max": 1}), L.piece("uhr_0", {"at": 2.25, "max": 1}),
		L.piece("bild_%d" % (v % 8), {"at": 1.7, "max": 1}), L.piece("zeiten_%d" % (v % 4), {"at": 1.6, "max": 1})], 8, 0.2)
	if c != null:
		var p := c.xf * Vector3(c.clerk_x, 0, 0.45)
		L.m.put("haenge_rezept", Vector3(p.x, L.h, p.z), c.yaw)
	L.lamps({"key": ["lampe_feld", "lampe_kugel", "lampe_feld", "lampe_schiene", "lampe_korb", "lampe_roehre"][v % 6], "n": 3, "more": 2, "each": 7.0, "color": Color(0.99, 0.98, 0.95), "energy": 1.0, "reach": 5.5})
	return L.finish()
