class_name RoomCafe
extends RefCounted
## Café (Auftrag 64, nach Grundriss seit Auftrag 67): hinter der Theke Siebträger, Mühle und Wandbretter voller Tassen, in der Theke die Kuchenvitrine. Zehn
## Farbwelten und sieben Schwerpunkte (Sesselecke, Sofa, lange Bank, Wiener Kaffeehaus, langer Tisch, viel Grün, Fensterbrett), unabhängig gewählt.
## Warenfächer: Kaffee und Milchkaffee (Selbstbedienung), Kuchenstück (Vitrine), belegtes Brötchen (Blech auf der Theke).

@warning_ignore_start("integer_division")


const LOOKS := [        # Boden, Wand, Akzentwand, Sockel, Sockelfarbe, Theke, Platte, Verkleidung, Stoff, Lampe über den Tischen
	["diele", "#c9b58f", "", "holz", "#7a5236", "#4a6e63", "nuss", "latten", "#6f9c84", "lampe_schirm"], ["schach", "#8f9c86", "#5f7560", "metro", "#d9d3c2", "#8a5438", "marmor", "holz", "#b8643e", "lampe_kugel"],
	["parkett", "#cba97f", "#7c3f35", "", "", "#4a6b7a", "holz", "lack", "#4f7f96", "lampe_korb"], ["terrazzo", "#e0d5c0", "#c98f6a", "", "", "#c9a87e", "marmor", "latten", "#d08a72", "lampe_kugel"],
	["eiche", "#dcd8cc", "#3f5c58", "holz", "#3f5c58", "#3f5c58", "holz", "holz", "#c6a24e", "lampe_schirm"], ["nuss", "#b98f74", "#5a2f2c", "holz", "#4a2e22", "#5a3524", "nuss", "holz", "#9c4038", "lampe_schirm"],
	["sechs", "#c8d0c8", "#d9b64e", "fliese", "#e6e0d0", "#d2a13e", "stein", "kachel", "#d9ae4a", "lampe_birne"], ["zement", "#c4bdb2", "#54606a", "", "", "#4b4f54", "stahl", "stahl", "#7f8b94", "lampe_schiene"],
	["schach_gruen", "#d8d3b8", "", "holz", "#51705c", "#51705c", "marmor", "holz", "#7ba586", "lampe_kugel"], ["diele_quer", "#d6b8a8", "#a85a48", "", "", "#a8604c", "nuss", "latten", "#c87a62", "lampe_korb"]]
const FOCUS := ["sessel", "bank", "wien", "lang", "sofa", "gruen", "bank", "fenster"]      # was das Café ausmacht


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.35, 0.55), Vector3(5.6, 6.6, 3.1))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var focus: String = FOCUS[(v * 3 + v / 8) % FOCUS.size()]
	var front := Color(k[5])
	var cloth := Color(k[8])
	var wood: Color = [Color("#8a5d3a"), Color("#6b4a33"), Color("#b08a5e")][v % 3]
	var look := {"floor": k[0], "wall": k[1], "base": k[3], "base_c": k[4] if k[4] != "" else "#7a5236", "base_h": [1.1, 1.0, 1.25][v % 3], "ceil": ["#d9ccb2", "#e2dac8", "#cfc6b4"][v % 3]}
	if k[2] != "":
		look["accent"] = k[2]
	RoomRestaurant.shell(L, look)
	var c := L.counter({"len": Vector2(2.3, 3.7), "back": 0.5, "face": k[7], "front": front, "top": k[6], "where": {"hinten": 2.4, "seite": 2.6, "schraeg": 1.0, "quer": 1.0}, "leg": v % 3 == 1,
		"cases": [{"keys": [["kuchenvitrine_torten", "kuchenvitrine_snacks"], ["kuchenvitrine_snacks", "kuchenvitrine_torten"]][v % 2], "end": "vitrine_seite", "opt": {"tint": front}, "draw": func(R: RoomLayout, cx: float, _key: String) -> void:
			var at := R.m.at()
			RoomProps2.station(R.stations, at * Vector3(cx, 0, 0), at.basis.get_euler().y, 0.40, 0.8, 0.6, 2, 0.82)}]})
	L.sign(title, front.darkened(0.45).lerp(accent, 0.12), Color(0.97, 0.92, 0.8), "holz" if v % 3 != 2 else "blech", 1.8)
	if c != null:
		if c.cases.is_empty():
			c.items([RoomRestaurant.goods("kuchenglocke", 2, 0.1)])
		c.items([RoomRestaurant.goods("blech_belegte", 3, 0.17)])
		var extra: Array = [{"key": "trinkgeldglas", "z": 0.22}, {"key": "keksglas", "z": 0.18}, {"key": "servietten", "z": 0.2}, {"key": "siruppflaschen", "z": -0.18, "yaw": PI}, {"key": "to_go_becher", "z": -0.16}, {"key": "strauss_vase", "z": 0.1}]
		_back(L, c, front)
		c.items([extra[v % 6], extra[(v + 2) % 6], extra[(v + 5) % 6]], 2)
		c.lamps(["lampe_kugel", "lampe_schirm", "lampe_birne", "lampe_korb"][(v + 1) % 4], 2, Rooms.WARM, 1.1, 4.8, {"tint": front} if (v + 1) % 4 == 1 else {})
	# Kaffee zum Selberzapfen
	var self_bar := L.mod(1.02, 0.5, func(R: RoomLayout, _l: float) -> void:
		R.m.put("cafe_buffet_offen", Vector3(0, 0, 0.005), 0.0, {"tint": wood, "solid": true})
		R.m.put("filterkaffee", Vector3(-0.12, 0.91, 0.22))
		R.m.put("to_go_becher", Vector3(0.36, 0.91, 0.2), 0.2)
		R.m.put("zuckerstreuer", Vector3(0.26, 0.91, 0.36), 0.5)
		R.m.put("kreide_cafe", Vector3(0, 1.86, 0.004))
		for i in 2:
			R.station(i, 0.46, 0.5, 0.5, 1.12, -0.24 + 0.48 * i)
		R.spot(0.48, 0.75), {"must": true, "max": 1, "h": 2.28, "front": 0.7, "name": "selbstbedienung"})
	# Möbel: Stühle und Tische wechseln unabhängig von den Farben
	var chair: String = ["stuhl_kaffeehaus", "stuhl_holz", "stuhl_bistro", "stuhl_polster", "stuhl_schale"][(v * 2 + v / 5) % 5]
	var small := {"table": ["tisch_rund", "tisch_marmor", "tisch_klein", "tisch_schmal"][(v + v / 4) % 4], "chair": chair, "dish": "cafe"}
	if focus == "wien":
		chair = "stuhl_kaffeehaus"
		small = {"table": "tisch_marmor", "chair": chair, "dish": "cafe"}
	if chair == "stuhl_polster" or chair == "stuhl_schale":
		small["seat"] = cloth
	if small["table"] == "tisch_schmal":
		small["top"] = wood.lightened(0.2)
	var must: Array = [self_bar, RoomRestaurant.at_wall(small, {"must": true, "max": 3, "w": 3.0, "name": "wandtisch"})]
	if c != null and c.cases.is_empty():                                  # kurze Theke: Die Vitrine steht daneben an der Wand
		must.push_front(L.mod(1.02, 0.85, func(R: RoomLayout, _l: float) -> void:
			var box := ShopModels.size_of("kuchenvitrine_torten")
			R.m.put("kuchenvitrine_torten", Vector3(-(box.position.x + box.end.x) * 0.5, 0, 0.02 - box.position.z), 0.0, {"tint": front, "solid": true})
			R.spot(1.3, 0.3), {"must": true, "max": 1, "h": 1.5, "front": 0.7, "name": "vitrine"}))
	var fill: Array = []
	var leather: Color = [Color(2.2, 1.25, 0.6), Color(0.72, 1.3, 0.86), Color(2.05, 0.82, 0.55), Color(0.85, 1.05, 1.5)][v % 4]
	var lounge := func(must_: bool) -> Dictionary: return L.mod(2.6, 0.95, func(R: RoomLayout, _l: float) -> void:
		R.m.put("teppich", Vector3(0, RoomRestaurant.FLOOR_Y, 0.62), 0.0, {"shadow": false, "scale": 1.1})
		_low_table(R.m, R.b, Vector3(0, 0.009, 0.5), R.rng)
		for s: float in [-1.0, 1.0]:
			var at := Vector3(s * 0.84, 0.009, 0.5)
			R.m.put("sessel", at, -s * PI * 0.5 + s * 0.25, {"solid": true, "tint": leather})
			R.seat(at, -s * PI * 0.5)
		_books(R.m, R.b, Vector3(0, 1.5, 0.003), 0.0, R.rng), {"must": must_, "max": 1, "w": 1.6, "h": 1.8, "front": 0.35, "name": "sesselecke", "far": L.door})
	match focus:
		"sessel":
			must.append(lounge.call(true))
			fill.append(L.piece("stehlampe", {"max": 1, "w": 1.0, "front": 0.0}))
		"sofa":
			must.append(L.mod(1.62, 1.35, func(R: RoomLayout, _l: float) -> void:
				R.m.put("sofa", Vector3(0, 0, 0.42), 0.0, {"solid": true, "tint": RoomRestaurant.plush(cloth)})
				R.m.put("teppich", Vector3(0, RoomRestaurant.FLOOR_Y, 0.85), 0.0, {"shadow": false})
				R.m.put("couchtisch", Vector3(0, 0.009, 1.08), 0.0, {"solid": true})
				RoomRestaurant.lay(R, Vector3(0, ShopModels.size_of("couchtisch").end.y + 0.009, 1.08), Vector2(0.7, 0.42), [Vector2(-0.2, -0.3), Vector2(0.2, -0.3)], "cafe"), {"must": true, "max": 1, "h": 1.0, "front": 0.45, "name": "sofa", "far": L.door}))
			fill.append(lounge.call(false))
		"bank":
			must.append(RoomRestaurant.booth("nischenbank", cloth, small, {"must": true, "w": 3.0, "max": 5}))
			fill.append(RoomRestaurant.booth("nischenbank", cloth, small, {"w": 2.4, "max": 4}))
		"wien":
			must.append(RoomRestaurant.booth("nischenbank_kurz", Color("#8c2f2a") if v % 2 == 0 else Color("#3d5c48"), small, {"must": true}))
			fill.append(L.piece("zeitungsstaender", {"max": 1, "w": 1.5, "look": 0.6}))
			fill.append(L.piece("spiegel_gross", {"max": 1, "w": 1.0}))
		"gruen":
			fill.append(L.piece("pflanze_palme", {"max": 1, "w": 2.0, "front": 0.0, "scale": 0.9}))
			fill.append(L.piece("pflanze_bogenhanf", {"max": 3, "w": 1.4, "front": 0.0}))
	fill.append_array([L.piece("pflanze_gummibaum", {"max": 2, "w": 0.7, "front": 0.0}), L.piece("pflanze_gross", {"max": 1, "w": 0.6, "front": 0.0, "scale": 0.8}),
		L.piece("garderobe", {"at": 1.72, "max": 1, "w": 0.6}), L.piece("zeitungsstaender", {"max": 1, "w": 0.5}),
		L.mod(1.02, 0.36, func(R: RoomLayout, _l: float) -> void:
			R.m.put("bank_holz", Vector3(0, 0, 0.18), 0.0, {"solid": true})
			_books(R.m, R.b, Vector3(0, 1.45, 0.003), 0.0, R.rng), {"max": 1, "w": 1.0, "h": 1.75, "name": "bank mit bord", "len": 1.22}),
		L.mod(1.2, 0.34, func(R: RoomLayout, _l: float) -> void:
			for y: float in [1.35, 1.75]:
				R.m.put("wandbord_dunkel" if v % 2 == 0 else "wandbord", Vector3(0, y, 0.003))
				for i in 5:
					R.m.put(["bohnentuete_a", "bohnentuete_b", "bohnentuete_c"][(i + int(y * 10)) % 3], Vector3(-0.4 + i * 0.12, y, 0.12), R.rng.randf_range(-0.1, 0.1))
				R.m.put("tasse", Vector3(0.24, y, 0.12), 0.6)
				R.m.put("pflanze_klein", Vector3(0.4, y, 0.12), 1.0, {"scale": 0.85})
			R.m.put("bohnensack", Vector3(-0.25, 0, 0.23), 0.2, {"solid": true}), {"max": 1, "w": 1.1, "h": 2.1, "d": 0.46, "front": 0.3, "name": "bohnenregal"}),
		L.piece("muelleimer", {"max": 1, "w": 0.25})])
	L.walls_with(must + fill, {"gap": 0.14, "share": 0.95})
	# Tische im Raum
	var free: Array = [RoomRestaurant.island(small, 2, {"w": 2.0}), RoomRestaurant.island(small, 3 if v % 2 == 0 else 2)]
	if focus == "lang":
		var long := {"table": "tisch_lang" if v % 2 == 0 else "tisch_holz", "chair": chair, "dish": "cafe"}
		if small.has("seat"):
			long["seat"] = cloth
		L.islands([RoomRestaurant.island(long, 4)], {"n": 1, "aisle": 0.7})
	RoomRestaurant.fill_floor(L, free, clampi(int(L.area() / 7.0), 2, 6))
	if focus == "fenster":
		L.window([RoomRestaurant.windowbar(wood, "barhocker_holz", Color(0, 0, 0, 0), "cafe")])
	else:
		L.window([RoomRestaurant.sill(wood, ["pflanze_klein", "keksglas", "strauss_vase", "bohnentuete_b", "tassen_stapel", "pflanze_kaktus", "bohnentuete_c"])])
	RoomRestaurant.pictures(L, ([] if RoomRestaurant.has(L, "tafel") else ["tafel_cafe"]) + ([["wandbild_formen"], ["wandbild_wellen"], ["wandbild_zitronen"], []][v % 4] as Array) + (["wandspiegel"] if focus == "wien" else []), 7)
	L.hang([L.piece("aufkleber_%d" % (v % 6), {"at": 1.5, "max": 1})], 1)
	var lamp_opt := {"shadow": false}
	if k[9] == "lampe_schirm":
		lamp_opt["tint"] = front
	L.lamps({"key": k[9], "n": 3, "more": 2, "each": 7.0, "color": Color(1.0, 0.79, 0.53), "energy": 1.35, "reach": 5.4, "opt": lamp_opt})
	return L.finish()


## Hinter der Theke: Siebträger auf dem Buffet, Spüle, Wandbretter mit Tassen; ist es zu eng dafür, steht die Maschine auf der Theke.
static func _back(L: RoomLayout, c: RoomLayout.Counter, front: Color) -> void:
	var tone := front.lightened(0.06)
	if c.back_depth > 0.46:
		c.back([
			L.mod(1.0, 0.5, func(R: RoomLayout, _l: float) -> void:
				R.m.put("cafe_buffet", Vector3(0, 0, 0.005), 0.0, {"tint": tone, "solid": true})
				R.m.put("siebtraeger", Vector3(-0.1, 0.91, 0.27), 0.0, {"scale": 0.93})
				R.m.put("kaffeemuehle", Vector3(0.39, 0.91, 0.2), 0.12), {"must": true, "max": 1, "h": 1.45, "name": "siebtraeger"}),
			L.mod(1.0, 0.49, func(R: RoomLayout, _l: float) -> void:
				R.m.put("cafe_buffet_offen", Vector3(0, 0, 0.005), 0.0, {"tint": tone, "solid": true})
				R.m.put("tassen_stapel", Vector3(-0.3, 0.91, 0.18), 0.5)
				R.m.put("untertassen_stapel", Vector3(0.02, 0.91, 0.2))
				R.m.put("milchkaennchen", Vector3(-0.1, 0.91, 0.36), 0.9)
				R.m.put("siruppflaschen", Vector3(0.28, 0.91, 0.14)), {"h": 1.3, "w": 2.0, "max": 1, "name": "buffet"}),
			L.mod(1.0, 0.49, func(R: RoomLayout, _l: float) -> void:
				R.m.put("spuelbecken_theke", Vector3(0, 0, 0.005), 0.0, {"tint": tone, "solid": true}), {"h": 1.3, "max": 1, "name": "spuele"}),
			L.mod(0.5, 0.45, func(R: RoomLayout, _l: float) -> void:
				R.m.put("bohnensack", Vector3(0, 0, 0.23), 0.2, {"solid": true}), {"h": 0.6, "max": 1, "w": 0.6, "name": "bohnen"})])
	if not RoomRestaurant.has(L, "siebtraeger"):
		L.missing.erase("siebtraeger")
		c.items([{"key": "siebtraeger", "z": 0.0, "yaw": PI, "opt": {"scale": 0.8}, "w": 0.62}, {"key": "tassen_stapel", "z": -0.1}])
	if c.back_depth < 0.24:                                               # nur ein hohes Bord hat Platz
		c.back([L.mod(1.0, 0.25, func(R: RoomLayout, _l: float) -> void:
			R.m.put("wandbord_dunkel", Vector3(0, 1.86, 0.003))
			for i in 5:
				R.m.put(["tassen_stapel", "keksglas", "bohnentuete_a", "tassen_stapel", "bohnentuete_c"][i], Vector3(-0.4 + i * 0.2, 1.86, 0.12), 0.3 * i), {"y": 1.82, "h": 2.2, "max": 2, "name": "bord"})])
	c.back([L.piece("tafel_cafe", {"at": 1.88, "max": 1, "w": 2.0, "name": "tafel"}), L.piece("rueckwand_cafe", {"at": 1.5, "max": 2, "w": 1.5, "solid": false}),
		L.mod(1.0, 0.25, func(R: RoomLayout, _l: float) -> void:
			R.m.put("wandbord_dunkel", Vector3(0, 1.62, 0.003))
			for i in 4:
				R.m.put(["tassen_stapel", "keksglas", "bohnentuete_a", "bohnentuete_c"][i], Vector3(-0.36 + i * 0.22, 1.62, 0.12), 0.3 * i), {"y": 1.45, "h": 1.95, "max": 1, "name": "bord"})])


## Niedriger Tisch der Sesselecke: gestauchter runder Tisch mit Büchern und Tasse.
static func _low_table(m: ShopModels, b: RoomBatch, at: Vector3, rng: RandomNumberGenerator) -> void:
	m.put("tisch_rund", at, 0.0, {"scale": Vector3(0.95, 0.66, 0.95), "solid": true})
	var y := Vector3(0, 0.748 * 0.66, 0)
	m.put(["tasse_latte", "tasse_leer"][rng.randi() % 2], at + y + Vector3(0.1, 0, 0.14), rng.randf() * TAU)
	m.put("wasserglas", at + y + Vector3(0.19, 0, -0.06), 0.0)
	RoomBaeckerei.papers(b, at + y + Vector3(-0.12, 0, -0.08), rng)


## Wandbord mit Büchern, Kaktus und Kerze; die Bücher sind gewürfelt.
static func _books(m: ShopModels, b: RoomBatch, at: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	m.put("wandbord_dunkel", at, yaw)
	m.push(at, yaw)
	m.put("pflanze_klein", Vector3(0.36, 0, 0.12), rng.randf() * TAU, {"scale": 0.9})
	m.put("bohnentuete_a", Vector3(-0.42, 0, 0.12), 0.15)
	m.pop()
	b.push(at, yaw)
	var x := -0.33
	while x < 0.2:
		var t := rng.randf_range(0.02, 0.042)
		var s := Vector3(t, rng.randf_range(0.17, 0.25), rng.randf_range(0.13, 0.17))
		var c: Color = [Color("#7a2f24"), Color("#2f4a5a"), Color("#c0a060"), Color("#3f5a4c"), Color("#8a6a4a"), Color("#d8cdb4"), Color("#4a3f5a")][rng.randi() % 7]
		b.box(s, Vector3(x + t * 0.5, s.y * 0.5, 0.115), c, 0.0, false)
		b.box(Vector3(t * 0.7, 0.012, 0.001), Vector3(x + t * 0.5, s.y * 0.78, 0.1155 + s.z * 0.5), c.lightened(0.45), 0.0, false)
		x += t + 0.0015
		if rng.randf() < 0.08:
			x += 0.07
	b.pop()
