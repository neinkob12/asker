class_name RoomBaeckerei
extends RefCounted
## Bäckerei (Auftrag 64, nach Grundriss seit Auftrag 67): hinter der Theke die beleuchtete Brotwand, Schneidemaschine und der glühende Ladenbackofen, in der
## Theke die Kuchenvitrinen, Körbe neben der Kasse. `arrange` richtet auch die Bäckerei mit Café ein (mehr Sitzplätze, Kaffeebar, Holzlatten an der Decke).
## Warenfächer: Käsebrötchen (Korb), Laugenbrezel (Korb), Butterkuchen (Vitrine), Kaffee (Selbstbedienung).

const OAK := Color("#c48e58")
const LOOKS := [        # Boden, Wand, Akzentwand, Sockel, Sockelfarbe, Theke, Verkleidung, Platte, Holz der Regale, Lampe
	["terrakotta", "#e8d5b0", "", "fliese", "#efe6d2", "#5f7568", "holz", "holz", "#c48e58", "lampe_korb"], ["diele", "#e6cfae", "#8a4a34", "", "", "#8a4a34", "latten", "nuss", "#a87446", "lampe_schirm"],
	["schach_gruen", "#e0d3b4", "", "metro", "#dfe0d0", "#3f5a66", "holz", "marmor", "#cfa673", "lampe_kugel"], ["stein", "#dcc39a", "#5a6b4a", "holz", "#6b4a33", "#5a6b4a", "latten", "holz", "#b07c4a", "lampe_korb"],
	["schach", "#e6dcc4", "#c98a3a", "fliese", "#f0e8d6", "#c98a3a", "kachel", "stein", "#a06e42", "lampe_birne"], ["parkett", "#d9c19a", "#5c3f2b", "", "", "#5c3f2b", "holz", "nuss", "#c1935f", "lampe_schirm"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	return arrange(RoomLayout.new(root, rng, 0.5, Vector3(5.6, 5.8, ShopBalance.ROOM_HEIGHT)), title, accent, false)


static func arrange(L: RoomLayout, title: String, accent: Color, cafe: bool) -> Dictionary:
	var v := L.style + (3 if cafe else 0)
	var k: Array = LOOKS[v % LOOKS.size()]
	var front := Color(k[5])
	var wood := Color(k[8])
	var look := {"floor": k[0], "wall": k[1], "base": k[3], "base_c": k[4] if k[4] != "" else "#7a5236", "base_h": [1.35, 1.1, 1.5][v % 3], "ceil": "#eadfca" if not cafe else "#5e4e3f"}
	if k[2] != "":
		look["accent"] = k[2]
	RoomRestaurant.shell(L, look)
	var snack := [0]
	var c := L.counter({"len": Vector2(2.3 if L.area() > 17.0 else 1.9, 4.6), "back": 0.5, "face": k[6], "front": front, "top": k[7], "queue": 0.95, "share": 0.62, "where": {"hinten": 3.0, "seite": 2.0, "schraeg": 0.8, "quer": 0.6},
		"cases": [{"keys": [["kuchenvitrine_snacks", "kuchenvitrine_torten"], ["kuchenvitrine_torten", "kuchenvitrine_snacks"]][v % 2], "end": "vitrine_seite", "opt": {"tint": front}, "draw": func(R: RoomLayout, cx: float, _key: String) -> void:
			if snack[0] == 0:
				var at := R.m.at()
				RoomProps2.station(R.stations, at * Vector3(cx, 0, 0), at.basis.get_euler().y, 0.40, 0.8, 0.6, 2, 0.82)
			snack[0] += 1}]})
	if c != null:
		c.items([RoomRestaurant.goods("korb_kaesebroetchen", 0, 0.15), RoomRestaurant.goods("korb_brezeln", 1, 0.15)] + ([RoomRestaurant.goods("butterkuchen_blech", 2, 0.1)] if snack[0] == 0 else []))
		c.items([{"key": "tuetenstapel", "z": -0.15, "opt": {"scale": 0.85}}, {"key": "trinkgeldglas", "z": 0.22}, {"key": "keksglas", "z": 0.18}, {"key": "servietten", "z": 0.2}], 2)
		c.back([L.piece("backofen", {"must": true, "max": 1, "more": func(R: RoomLayout, _l: float) -> void: RoomKit.lamp(R.root, R.m.at() * Vector3(0, 1.25, 1.05), Color(1.0, 0.5, 0.2), 0.45, 2.2)}),
			L.piece("brotregal_" + "abc"[v % 3], {"tint": wood, "max": 3, "w": 5.0, "must": true}), L.piece("brotregal_" + "abc"[(v + 1) % 3], {"tint": wood, "max": 2, "w": 3.0}),
			L.mod(1.0, 0.49, func(R: RoomLayout, _l: float) -> void:
				R.m.put("cafe_buffet", Vector3(0, 0, 0.005), 0.0, {"tint": wood, "solid": true})
				R.m.put("brotschneidemaschine", Vector3(-0.12, 0.91, 0.31), 0.0, {"scale": 0.86})
				R.m.put("brotpapier", Vector3(0.32, 0.91, 0.22), -0.5, {"scale": 0.72}), {"max": 1, "w": 1.6, "h": 1.4, "name": "schneidetisch"}),
			L.piece("korb_baguettes", {"max": 1, "w": 1.2, "front": 0.0}),
			L.mod(1.0, 0.25, func(R: RoomLayout, _l: float) -> void:
				for y: float in [1.2, 1.6]:
					R.m.put("wandbord", Vector3(0, y, 0.003))
					R.m.put("tuete_gefuellt" if y < 1.5 else "keksglas", Vector3(-0.3, y, 0.12), 0.2)
					R.m.put("korb_broetchen_halb" if y < 1.5 else "tassen_stapel", Vector3(0.12, y, 0.12), 0.1, {"scale": 0.7}), {"y": 1.0, "h": 1.9, "max": 1, "w": 0.4, "name": "bord"})], 1.0)
		if not RoomRestaurant.has(L, "backofen"):                       # zu eng hinter der Theke: der Ofen steht daneben an der Wand
			var at := c.spot_root(c.clerk_x, -1.0)
			L.missing.erase("backofen")
			L.walls_with([L.piece("backofen", {"must": true, "near": Vector2(at.x, at.z), "front": 0.6})], {"share": 0.0})
		c.lamps(k[9], 2, Rooms.WARM, 1.15, 4.8, {"tint": front, "shadow": false} if k[9] == "lampe_schirm" else {"shadow": false})
	L.sign(title, front.darkened(0.4).lerp(accent, 0.2), Color(0.98, 0.93, 0.8), "holz", 2.4)
	if c != null:
		c.back([L.piece("tafel_baecker", {"at": 1.85, "max": 1})])
	# Gäste
	var chair: String = ["stuhl_bistro", "stuhl_holz", "stuhl_kaffeehaus"][v % 3]
	var small := {"table": ["tisch_rund", "tisch_klein", "tisch_marmor"][(v + 1) % 3], "chair": chair, "dish": "cafe"}
	var stand := {"table": "stehtisch", "chair": "", "dish": "cafe", "high": true}
	var self_bar := L.mod(1.02, 0.5, func(R: RoomLayout, _l: float) -> void:
		R.m.put("cafe_buffet_offen", Vector3(0, 0, 0.005), 0.0, {"tint": wood, "solid": true})
		R.m.put("filterkaffee", Vector3(-0.14, 0.91, 0.22))
		R.m.put("to_go_becher", Vector3(0.33, 0.91, 0.2), 0.2)
		R.m.put("kreide_baecker", Vector3(0, 1.85, 0.002))
		R.station(3, 0.95, 0.5, 0.5, 1.12)
		R.spot(0.48, 0.75), {"must": true, "max": 1, "h": 2.28, "front": 0.7, "name": "selbstbedienung"})
	var list: Array = [self_bar]
	if cafe:
		list.append_array([RoomRestaurant.booth("nischenbank", front, small, {"must": true, "max": 4, "w": 3.0}), L.mod(2.02, 0.5, func(R: RoomLayout, _l: float) -> void:
			for i in 2:
				R.m.put(["cafe_buffet", "spuelbecken_theke"][i], Vector3(-0.505 + i * 1.01, 0, 0.005), 0.0, {"tint": front, "solid": true})
			R.m.put("siebtraeger", Vector3(-0.55, 0.91, 0.27), 0.0, {"scale": 0.95})
			R.m.put("kaffeemuehle", Vector3(-0.12, 0.91, 0.2), 0.1)
			R.m.put("rueckwand_cafe", Vector3(0.45, 1.56, 0.002)), {"max": 1, "must": true, "h": 2.2, "name": "kaffeebar"}),
			L.mod(0.5, 0.06, func(R: RoomLayout, _l: float) -> void: RoomBaeckereiCafe._ear(R.b, Vector3(0, 1.75, 0.01), 0.55), {"y": 1.6, "h": 2.5, "must": true, "max": 1, "front": 0.0, "name": "aehre"})])
	list.append_array([L.mod(0.72, 0.68, func(R: RoomLayout, _l: float) -> void:
		var free := table_top(R.m, Vector3(0, 0, 0.36), 1.09, "stehtisch", R.rng)
		papers(R.b, free, R.rng)
		R.spot(0.62, 0.35), {"h": 1.3, "front": 0.5, "max": 2, "w": 1.6 if not cafe else 0.4, "name": "stehtisch"}),
		RoomRestaurant.at_wall(small, {"max": 3, "w": 2.2}), RoomRestaurant.booth("bank_eckig", front, small, {"max": 2, "w": 1.4 if v % 2 == 0 else 0.4}),
		L.piece("korb_baguettes", {"max": 1, "w": 0.0 if RoomRestaurant.has(L, "korb_baguettes") else 0.8, "front": 0.0}), L.piece("pflanze_gummibaum", {"max": 1, "w": 0.7, "front": 0.0}), L.piece("muelleimer", {"max": 1, "w": 0.5}), L.piece("mehlsack" if ShopModels.has("mehlsack") else "bohnensack", {"max": 1, "w": 0.4, "front": 0.0}),
		L.mod(1.0, 0.3, func(R: RoomLayout, _l: float) -> void:
			R.m.put("wandbord", Vector3(0, 1.55, 0.003))
			for i in 4:
				R.m.put(["keksglas", "tuete_gefuellt", "pflanze_klein", "bohnentuete_a"][i], Vector3(-0.32 + i * 0.21, 1.55, 0.13), 0.2 * i, {"scale": 0.85})
			R.m.put("bank_holz", Vector3(0, 0, 0.18), 0.0, {"solid": true}), {"max": 1, "w": 0.9, "h": 1.95, "len": 1.22, "d": 0.37, "name": "bank mit bord"})])
	L.walls_with(list, {"gap": 0.12, "share": 0.95})
	RoomRestaurant.fill_floor(L, [RoomRestaurant.island(small, 2, {"w": 2.0}), RoomRestaurant.island(stand, 0, {"w": 1.0 if not cafe else 0.1, "max": 1})], clampi(int(L.area() / 9.0), 1, 4))
	L.window([RoomRestaurant.windowbar(wood, "barhocker_holz", Color(0, 0, 0, 0), "cafe") if v % 3 == 1 else RoomRestaurant.sill(wood, ["pflanze_klein", "keksglas", "bohnentuete_b", "tuete_gefuellt", "strauss_vase", "bohnentuete_a"])])
	RoomRestaurant.pictures(L, [["wandbild_formen"], ["wandbild_berge"], []][v % 3], 5)
	if cafe:
		var i := 0
		while -L.w * 0.5 + 0.6 + i * 0.78 < L.w * 0.5 - 0.3:           # Holzlatten an der Decke, so lang der Raum an der Stelle ist
			var x := -L.w * 0.5 + 0.6 + i * 0.78
			for q in Geometry2D.intersect_polygons(PackedVector2Array([Vector2(x - 0.03, -L.d), Vector2(x + 0.03, -L.d), Vector2(x + 0.03, L.d), Vector2(x - 0.03, L.d)]), L.poly):
				var lo := INF
				var hi := -INF
				for p in q:
					lo = minf(lo, p.y)
					hi = maxf(hi, p.y)
				if hi - lo > 0.5:
					L.b.box(Vector3(0.06, 0.07, hi - lo - 0.12), Vector3(x, L.h - 0.036, (lo + hi) * 0.5), OAK.darkened(0.35), 0.0, false)
			i += 1
	L.lamps({"key": k[9], "n": 3, "more": 1, "each": 7.0, "color": Rooms.WARM, "energy": 1.25, "reach": 5.4, "opt": {"tint": front, "shadow": false} if k[9] == "lampe_schirm" else {"shadow": false}})
	return L.finish()


## Ein Meter Kuchenvitrine: `kind` 0 Torten, 1 Blechkuchen und Belegtes, 2 selbst bestückt (gewürfelt).
static func vitrine(m: ShopModels, at: Vector3, kind: int, front: Color, rng: RandomNumberGenerator) -> void:
	if kind < 2:
		m.put("kuchenvitrine_torten" if kind == 0 else "kuchenvitrine_snacks", at, 0.0, {"tint": front, "solid": true})
		return
	m.put("kuchenvitrine", at, 0.0, {"tint": front, "solid": true})
	var trays := ["blech_schnecken", "butterkuchen_blech", "blech_donuts", "streuselkuchen_blech"]
	var first := rng.randi() % 4
	for i in 4:
		var y: float = [0.507, 0.507, 0.779, 0.779][i]
		m.put(trays[(first + i) % 4], at + Vector3(-0.24 + 0.48 * (i % 2), y, 0.07 if i < 2 else 0.02), 0.0, {"shadow": false})
	for i in 5:
		if rng.randf() < 0.75:
			m.put(["kuchenstueck", "kuchenstueck_c", "muffin", "berliner"][rng.randi() % 4], at + Vector3(-0.38 + 0.19 * i, 1.029, -0.01), rng.randf_range(-0.3, 0.3), {"shadow": false})


## Leuchttafel an der Wand: Das Kabel endet in einer Dose statt frei an der Wand.
static func menu_board(m: ShopModels, b: RoomBatch, model: String, at: Vector3) -> void:
	m.put(model, at)
	var top := ShopModels.size_of(model).end.y
	b.box(Vector3(0.085, 0.085, 0.034), at + Vector3(0.392, top + 0.03, 0.012), Color(0.86, 0.84, 0.78), 0.0, false)


## Tisch mit dem, was Gäste stehen lassen: Tasse (voll oder leer), Teller, Zucker, Servietten. Gibt eine freie Stelle der Platte zurück.
static func table_top(m: ShopModels, at: Vector3, top: float, model: String, rng: RandomNumberGenerator) -> Vector3:
	m.put(model, at, rng.randf_range(-0.1, 0.1), {"solid": true})
	var y := Vector3(0, top, 0)
	var a := rng.randf() * TAU
	m.put(["cafe_tasse", "tasse_latte", "tasse_leer"][rng.randi() % 3], at + y + Vector3(cos(a), 0, sin(a)) * 0.17, rng.randf() * TAU)
	if rng.randf() < 0.65:
		a += PI * rng.randf_range(0.8, 1.2)
		m.put(["kuchenstueck", "kuchenstueck_b", "cafe_tasse", "tasse_leer"][rng.randi() % 4], at + y + Vector3(cos(a), 0, sin(a)) * 0.18, rng.randf() * TAU)
	a += PI * 0.5
	m.put("zuckerstreuer" if rng.randf() < 0.6 else "serviettenhalter", at + y + Vector3(cos(a), 0, sin(a)) * 0.13, rng.randf() * TAU)
	return at + y - Vector3(cos(a), 0, sin(a)) * 0.15


## Loser Stapel Zeitungen und Zettel (gehört zu den Kleinteilen, sieht in jedem Laden anders aus).
static func papers(b: RoomBatch, at: Vector3, rng: RandomNumberGenerator) -> void:
	var y := 0.0
	for i in 2 + rng.randi() % 3:
		var t := rng.randf_range(0.004, 0.009)
		var c: Color = [Color("#d8d2c4"), Color("#cfc6b2"), Color("#e3dfd4"), Color("#b9c2c0")][rng.randi() % 4]
		b.push(at + Vector3(rng.randf_range(-0.01, 0.01), y + t * 0.5, rng.randf_range(-0.01, 0.01)), rng.randf_range(-0.25, 0.25))
		b.box(Vector3(0.21, t, 0.15), Vector3.ZERO, c, 0.0, false)
		b.box(Vector3(0.17, 0.0006, 0.022), Vector3(0, t * 0.5, -0.05), Color("#3a3630"), 0.0, false)
		b.box(Vector3(0.075, 0.0006, 0.06), Vector3(-0.047, t * 0.5, 0.005), Color("#8f8a80"), 0.0, false)
		b.pop()
		y += t
