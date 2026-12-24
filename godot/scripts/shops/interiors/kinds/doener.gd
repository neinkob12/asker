class_name RoomDoener
extends RefCounted
## Döner-Imbiss (Auftrag 64, nach Grundriss seit Auftrag 67): hinter der Theke der Drehspieß vor glühendem Grill, Brot, Fritteuse und Spüle, in der Theke die Salate.
## Der Name bestimmt den Spieß mit: Falafel und Tantuni haben Pfanne und Fritteuse vorn. Warenfächer: Döner, Dürüm, Pommes (Theke), Ayran (Kühlschrank).

const LOOKS := [        # Boden, Wand, Akzentwand, Sockel, Sockelfarbe, Theke, Verkleidung, Platte, Stoff
	["schach_rot", "#e2d3b4", "", "metro", "#8c2a20", "#8c2a20", "kachel", "stahl", "#a83a2c"], ["stein", "#d5c7a4", "#1f5a5c", "mosaik", "#2f7a7c", "#1f5a5c", "kachel", "stein", "#2f7a7c"],
	["terrakotta", "#e6cf9f", "#b98a3a", "", "", "#7a4a2c", "latten", "holz", "#b98a3a"], ["zement", "#c3c0b2", "#3c4038", "metro", "#d9d3c4", "#3f5a34", "lack", "stahl", "#5f7a4a"],
	["schach", "#ddd6c4", "#c9702c", "fliese", "#e4ddcc", "#c9702c", "lack", "dunkel", "#c9702c"], ["klinker", "#d0b48a", "#5a2f26", "holz", "#5f3a28", "#5f3a28", "holz", "nuss", "#9a4a32"],
	["sechs", "#d9dccf", "#355f86", "mosaik", "#416f96", "#355f86", "kachel", "marmor", "#4a78a0"], ["schiefer", "#cbbfa6", "", "metro", "#59463a", "#a83a2c", "latten", "stein", "#a83a2c"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.5, 0.65), Vector3(4.6, 5.4, 2.9))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var front := Color(k[5])
	var cloth := Color(k[8])
	var t := title.to_lower()
	var veggie := t.contains("falafel") or t.contains("tantuni")
	var wood: Color = [Color("#7a4a2c"), Color("#9a6b40"), Color("#5a3a28")][v % 3]
	var look := {"floor": k[0], "wall": k[1], "base": k[3], "base_c": k[4] if k[4] != "" else "#7a5236", "base_h": [1.5, 1.2, 1.05, 1.7][v % 4], "ceil": ["#cfc8b6", "#d9ceb4"][v % 2], "fat": 0.6}
	if k[2] != "":
		look["accent"] = k[2]
	RoomRestaurant.shell(L, look)
	var c := L.counter({"len": Vector2(2.2, 3.7), "back": 0.74, "face": k[6], "front": front, "top": k[7], "queue": 0.95, "where": {"hinten": 2.6, "seite": 2.4, "schraeg": 0.8, "quer": 0.8},
		"cases": [{"keys": ["salattheke"], "w": 1.42, "opt": {"tint": front}, "draw": func(R: RoomLayout, cx: float, _key: String) -> void:
			R.m.put("sossen", Vector3(cx + 0.45, 1.307, -0.05), 0.05)
			R.m.put("doener_fertig", Vector3(cx - 0.1, 1.307, -0.02), 0.3)}]})
	RoomImbiss.line(L, c, ["platte", "friteuse", "messer", "spuele"] if veggie else ["doener", "messer", "friteuse", "spuele", "platte"])
	if c != null:
		c.items([RoomRestaurant.goods("doener_fertig", 0, 0.17), RoomRestaurant.goods("fladenbrot", 1, 0.12, {"scale": 0.75}), RoomRestaurant.goods("pommes_schale", 2, 0.18)])
		c.items([{"key": "servietten", "z": 0.2}, {"key": "trinkgeldglas", "z": 0.2}, {"key": "sossen", "z": 0.1}, {"key": "karte_hand", "z": 0.2}], 2)
		c.lamps(["lampe_schirm", "lampe_kugel", "lampe_birne"][v % 3], 2, Color(1.0, 0.8, 0.55), 1.15, 4.4, {"tint": front} if v % 3 == 0 else {})
		if c.length > 2.9:                        # große Leuchttafel über der Theke
			L.m.push(c.xf.origin, c.yaw)
			L.m.put("tafel_doener", Vector3(0, L.h - 0.62, -0.38), 0.0, {"tilt": 0.1, "scale": minf(1.0, (c.length - 0.1) / 2.97)})
			L.m.pop()
	L.sign(title, front.darkened(0.42).lerp(accent, 0.12), Color(0.98, 0.92, 0.76), "blech" if v % 3 != 2 else "holz", 2.0)
	if c != null:
		RoomImbiss.boards(L, c, ["gtafel_tageskarte"] if c.length <= 2.9 else [])
	var chair: String = ["stuhl_holz", "stuhl_schale", "stuhl_bistro", "stuhl_polster"][(v + v / 4) % 4]
	var low := {"table": ["tisch_schmal", "tisch_klein", "tisch_rund"][(v + 1) % 3], "chair": chair, "dish": "doener"}
	if chair in ["stuhl_schale", "stuhl_polster"]:
		low["seat"] = cloth
	if low["table"] == "tisch_schmal":
		low["top"] = wood.lightened(0.15)
	var high := {"table": "stehtisch", "chair": "barhocker_holz" if v % 2 == 0 else "barhocker", "dish": "doener", "high": true}
	var stand := v % 3 == 1
	L.walls_with([RoomRestaurant.fridge(L, 3), RoomRestaurant.at_wall(high if stand else low, {"must": L.area() > 19.0, "max": 3, "w": 2.6}),
		RoomRestaurant.wallbar(wood, high["chair"], cloth if v % 2 == 1 else Color(0, 0, 0, 0), "doener", {"w": 2.6}),
		RoomRestaurant.booth("bank_eckig" if v % 2 == 0 else "nischenbank_kurz", cloth, low, {"w": 2.4 if not stand else 0.3, "max": 3}),
		L.piece("muelleimer", {"max": 1, "w": 0.9}), L.piece("leergut", {"max": 1, "w": 0.4}), L.piece("pflanze_gummibaum", {"max": 1, "w": 0.6, "front": 0.0}), L.piece("spielautomat", {"max": 1, "w": 0.25})], {"gap": 0.1, "share": 0.95})
	RoomRestaurant.fill_floor(L, [RoomRestaurant.island(high if stand else low, 2)], clampi(int(L.area() / 9.0), 1, 3))
	if v % 3 == 2:
		L.window([RoomRestaurant.windowbar(wood, high["chair"], cloth if v % 2 == 1 else Color(0, 0, 0, 0), "doener")])
	else:
		L.window([RoomRestaurant.sill(wood, ["pflanze_klein", "dose_b", "glas_gurken", "teekanne", "zitrone", "pflanze_kaktus", "becher_ayran"])])
	RoomRestaurant.pictures(L, [["wandbild_fluss"], ["wandbild_formen"], ["neon_blitz"], ["wandbild_berge"], ["wandbild_zitronen"]][v % 5], 6)
	L.lamps({"key": ["lampe_roehre", "lampe_laterne", "lampe_schirm", "lampe_birne"][(v + v / 4) % 4], "n": 3, "more": 1, "each": 6.5, "color": Color(1.0, 0.82, 0.58), "energy": 1.25, "reach": 5.0,
		"opt": {"tint": Color("#e0a03a") if (v + v / 4) % 4 == 1 else front} if (v + v / 4) % 4 in [1, 2] else {}})
	return L.finish()


static func _fridge(m: ShopModels, b: RoomBatch, st: Array, sp: Array, at: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	if ShopModels.has("kuehlschrank_getraenke"):
		m.put("kuehlschrank_getraenke", at, yaw, {"solid": true})
	else:
		RoomProps.fridge(b, at, yaw, 0.7, 1.9, rng, RoomProps.PRODUCTS, Color(0.85, 0.87, 0.9), 4)
	RoomProps2.station(st, at, yaw, 0.36, 0.7, 1.4, 3, 1.0)
	RoomProps2.spot(sp, at, yaw, 0.36, 0.8)


static func _high_table(m: ShopModels, b: RoomBatch, at: Vector3, rng: RandomNumberGenerator) -> void:
	if ShopModels.has("stehtisch"):
		m.put("stehtisch", at, 0.0, {"solid": true})
	else:
		RoomProps.table(b, at, Vector2(0.6, 0.6), Color(0.45, 0.33, 0.22), true, true)
	m.put("pommes_schale" if rng.randf() < 0.6 else "servietten", at + Vector3(0.05, 1.08, 0.08), rng.randf() * TAU, {"shadow": false})


## Schmales Metallregal mit Knabberzeug und Dosen, Fach für `ware`.
static func _snacks(m: ShopModels, st: Array, sp: Array, at: Vector3, yaw: float, ware: int) -> void:
	m.push(at, yaw)
	m.put("regal_metall", Vector3.ZERO, 0.0, {"solid": true})
	var rows := [["reihe_dosen", "reihe_dosen_b"], ["reihe_chips", "reihe_chips_b"], ["reihe_chips_b", "reihe_chips"], ["reihe_limo", "reihe_wasser"]]
	for r in 3:
		for k in 2:
			m.put(rows[r][k], Vector3(-0.24 + k * 0.47, [0.104, 0.664, 1.224][r], 0.22))
	m.pop()
	RoomProps2.station(st, at, yaw, 0.41, 1.0, 1.3, ware, 0.9)
	RoomProps2.spot(sp, at, yaw, 0.41, 0.75)
