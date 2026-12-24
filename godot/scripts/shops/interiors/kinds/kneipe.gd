class_name RoomKneipe
extends RefCounted
## Kneipe (Auftrag 64, nach Grundriss seit Auftrag 67): gern eine Winkeltheke mit Hockern, dahinter das Rückbuffet voller Flaschen, Zapfanlage und Kränze,
## Tische mit Kerzen, Dart, Musikbox, in großen Räumen ein Billardtisch unter der Lampe. Der Name entscheidet über den Stil: Brauhaus (lange Tische,
## Ofen, Fässer), Pub (Nischen, Fasstische), Fußballkneipe (Leinwand) oder Eckkneipe. Warenfächer: 0 Kölsch (Kranz) und 1 Halve Hahn auf der Theke.

@warning_ignore_start("integer_division")

const LOOKS := [        # Boden, Wand oben, Akzentwand, Täfelung, Theke, Verkleidung, Platte, Polster
	["nuss", "#a8875a", "", "#4a2e1d", "#6b4228", "holz", "nuss", "#7a3a2a"], ["diele", "#8f7a4e", "#5e3a2a", "#5a3a24", "#5a3a24", "latten", "holz", "#8c5a34"],
	["schach", "#b59a72", "#6e2f28", "#5c2f26", "#7a3b2c", "holz", "nuss", "#8a2f2a"], ["klinker", "#c0a67c", "", "#6a4428", "#7a5230", "holz", "holz", "#5c6b40"],
	["diele_quer", "#6f7d5c", "", "#2f4034", "#33483a", "holz", "nuss", "#4f7a5a"], ["stein", "#a99a80", "#3e4f5e", "#3a4654", "#44566a", "lack", "dunkel", "#44688a"],
	["parkett", "#b98a5a", "#7c4a2a", "#5a3420", "#4a2c1c", "latten", "nuss", "#a0622c"], ["terrazzo_dunkel", "#93876f", "", "#50402e", "#5c4a34", "holz", "dunkel", "#7a5a3a"]]


static func style_of(title: String) -> String:
	var t := title.to_lower()
	for q: Array in [["brauhaus", ["brau", "schank", "köbes"]], ["pub", ["pub", "irish"]], ["fussball", ["fußball", "abseits"]]]:
		for w: String in q[1]:
			if t.contains(w):
				return q[0]
	return "kneipe"


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.55, 0.7), Vector3(6.5, 9.0, 3.0))
	var v := L.style
	var kind := style_of(title)
	var k: Array = LOOKS[4 if kind == "pub" else (v * 3 + v / 8) % LOOKS.size()]
	var panel := Color(k[3])
	var front := Color(k[4])
	var cloth := Color(k[7])
	var look := {"floor": k[0], "wall": k[1], "base": "holz", "base_c": k[3], "base_h": [1.3, 1.05, 1.55, 1.2][v % 4], "ceil": ["#8a7450", "#a08c68", "#6e5c42"][v % 3], "fat": 0.7}
	if k[2] != "":
		look["accent"] = k[2]
	RoomRestaurant.shell(L, look)
	var c := L.counter({"len": Vector2(2.3, 5.2), "back": 0.55, "till": "kasse_alt", "face": k[5], "front": front, "top": k[6], "leg": true, "aisle": 0.92,
		"where": {"hinten": 2.2, "seite": 3.0, "schraeg": 1.0, "quer": 1.0}})
	if c != null:
		c.items([RoomRestaurant.goods("kranz", 0, 0.1), {"key": "zapfanlage" if kind != "pub" or v % 2 == 0 else "zapfsaeule", "z": 0.05}, RoomRestaurant.goods("blech_belegte", 1, 0.16)])
		c.items([RoomRestaurant.goods("teller_braten", 2, 0.12), RoomRestaurant.goods("flasche_wasser", 3, 0.2)])
		c.items([{"key": "glaeserspuele", "z": -0.13}, {"key": "erdnuesse", "z": 0.2}, {"key": "kranz", "z": -0.05}, {"key": "deckel_stapel", "z": 0.24}, {"key": "servietten", "z": 0.2}], 4)
		back_bar(L, c, "rueckbuffet" if v % 3 != 1 else "barregal_holz", Color(1.0, 0.72, 0.4))
		rail(L, c)
		RoomRestaurant.stools(L, c, ["barhocker_holz", "barhocker_polster", "barhocker"][v % 3], 6, cloth if v % 3 != 0 else Color(0, 0, 0, 0))
		c.lamps("lampe_billard" if c.length > 2.6 and minf(c.gap.x, c.gap.y) > 0.4 and v % 2 == 0 else "lampe_schirm", 2, Color(1.0, 0.78, 0.48), 1.25, 5.0, {} if v % 2 == 0 else {"tint": front})
		var glow := c.spot_root(0.0, -0.33 - c.stand * 0.5, 1.6)
		RoomKit.lamp(root, glow, Color(1.0, 0.66, 0.32), 0.7, 3.2)
	L.sign(title, panel.darkened(0.3).lerp(accent, 0.2), Color(0.98, 0.9, 0.7), "holz" if v % 4 != 3 else "blech", 2.2)
	# Möbel
	var chair: String = "stuhl_holz" if v % 3 != 2 else "stuhl_kaffeehaus"
	var dish := "brauhaus" if kind == "brauhaus" else "kneipe"
	var big := {"table": "tisch_holz", "chair": chair, "dish": dish}
	var small := {"table": "tisch_wirt", "chair": chair, "dish": dish}
	var barrel := {"table": "fass_tisch", "chair": "barhocker_holz", "dish": "kneipe", "high": true}
	var list: Array = []
	match kind:
		"brauhaus":
			big = {"table": "tisch_lang", "chair": chair, "dish": dish}
			list.append_array([RoomRestaurant.booth("bank_eckig", cloth, small, {"must": true, "max": 4, "w": 2.0}), L.piece("kachelofen", {"must": L.area() > 32.0, "max": 1, "tint": RoomRestaurant.plush([Color("#4f7a5a"), Color("#8a4a34"), Color("#5a7486")][v % 3]), "front": 0.5}),
				L.piece("fass", {"max": 2, "w": 1.2, "front": 0.3})])
		"pub":
			list.append_array([RoomRestaurant.booth("nischenbank", cloth, small, {"must": true, "max": 4, "w": 3.0}), RoomRestaurant.at_wall(barrel, {"max": 2, "w": 1.5})])
		"fussball":
			list.append(L.piece("tvwand", {"at": 1.55, "must": true, "max": 1, "far": L.door}))
			list.append(RoomRestaurant.at_wall(barrel, {"max": 2, "w": 2.0, "must": true}))
		_:
			list.append(RoomRestaurant.booth(["bank_eckig", "nischenbank", "nischenbank_kurz"][v % 3], cloth, small, {"must": v % 2 == 0, "max": 3, "w": 1.8}))
	var pool := L.area() > 40.0 and kind != "brauhaus" and v % 3 != 1
	list.append(L.mod(0.96, 0.3, func(R: RoomLayout, _l: float) -> void:
		var box := ShopModels.size_of("dartscheibe")
		R.m.put("dartscheibe", Vector3(-(box.position.x + box.end.x) * 0.5, 1.73, 0.004 - box.position.z)), {"y": 1.3, "h": 2.2, "front": 1.5, "must": kind != "brauhaus" and L.area() > 34.0 and v % 2 == 1, "max": 1, "w": 0.9, "far": L.door, "name": "dart"}))
	L.walls_with(list + [
		RoomRestaurant.at_wall(big, {"must": minf(L.w, L.d) > 5.0 and L.area() > 34.0, "max": 2, "w": 2.6, "name": "wandtisch"}), RoomRestaurant.at_wall(small, {"max": 3, "w": 2.6}),
		L.piece("musikbox", {"max": 1, "w": 1.6 if kind != "brauhaus" else 0.4, "front": 0.6, "more": func(R: RoomLayout, _l: float) -> void: RoomKit.lamp(R.root, R.m.at() * Vector3(0, 1.1, 0.9), Color(1.0, 0.5, 0.35), 0.4, 2.0)}),
		L.piece("spielautomat", {"max": 2, "w": 1.0 if kind in ["kneipe", "fussball"] else 0.0, "run": Vector2i(1, 2), "front": 0.6}), L.piece("garderobe", {"at": 1.72, "max": 1, "w": 1.0}),
		L.piece("fass", {"max": 1, "w": 0.7, "front": 0.3}), L.piece("schirmstaender", {"max": 1, "w": 0.4, "front": 0.0}), L.piece("leergut", {"max": 1, "w": 0.4}), L.piece("kiste_bier", {"max": 1, "w": 0.3, "front": 0.2}),
		L.piece("pflanze_gummibaum", {"max": 1, "w": 0.4, "front": 0.0})] + ([L.piece("queues", {"at": 0.35, "must": true, "max": 1, "far": L.door, "solid": false})] if pool else []), {"gap": 0.12, "share": 0.95})
	if pool:
		L.islands([L.mod(2.02, 1.14, func(R: RoomLayout, _l: float) -> void:
			R.m.put("billardtisch", Vector3(0, 0, 0.57), 0.0, {"solid": true, "tint": RoomRestaurant.plush([Color("#2f7a45"), Color("#2f5f8f"), Color("#8f2f30")][v % 3])})
			R.m.lamp(R.root, "lampe_billard", Vector3(0, R.h, 0.57), Color(1.0, 0.86, 0.6), 1.3, 3.8)
			R.spot(1.14, 0.5), {"h": 1.1, "max": 1, "name": "billard"})], {"n": 1, "aisle": 0.8})
	var free: Array = [RoomRestaurant.island(big, 4, {"w": 2.0 if kind != "pub" else 0.6}), RoomRestaurant.island(small, 2), RoomRestaurant.island(barrel, 2, {"w": 2.0 if kind in ["pub", "fussball"] else 0.8, "max": 2})]
	RoomRestaurant.fill_floor(L, free, clampi(int(L.area() / 9.0), 2, 7))
	L.window([RoomRestaurant.sill(panel.lightened(0.12), ["pokal", "pflanze_klein", "kerze", "flasche_bier_a", "pflanze_kaktus", "kranz"])])
	RoomRestaurant.pictures(L, {"brauhaus": ["gtafel_brauhaus", "wandbild_hopfen", "wandbild_fluss"], "pub": ["neon_glas", "wandbild_berge", "gtafel_bar"], "fussball": ["neon_bier", "gtafel_brauhaus"]}.get(kind,
		[["kreide_kneipe", "neon_bier"], ["wandbild_fluss", "kreide_kneipe"], ["gtafel_brauhaus"], ["wandbild_hopfen", "neon_bier"]][v % 4]), 8)
	L.lamps({"key": ["lampe_schirm", "lampe_billard", "lampe_kugel", "lampe_birne"][(v + v / 4) % 4], "n": 3, "more": 2, "each": 8.0, "color": Color(1.0, 0.74, 0.44), "energy": 1.35, "reach": 5.6,
		"opt": {"tint": front} if (v + v / 4) % 4 == 0 else {}})
	return L.finish()


## Rückbuffet hinter der Theke, voller Flaschen und Gläser. `key`: rueckbuffet | barregal_holz | barregal (mit Licht).
static func back_bar(L: RoomLayout, c: RoomLayout.Counter, key: String, light := Color(1, 1, 1)) -> void:
	var deep := ShopModels.size_of(key).size.z + 0.012
	if deep > c.back_depth + 0.02:
		key = "barregal_holz" if key == "rueckbuffet" else key
		deep = ShopModels.size_of(key).size.z + 0.012
	var one := L.mod(1.2, deep, func(R: RoomLayout, _l: float) -> void:
		var box := ShopModels.size_of(key)
		var o := {"solid": true}
		if key != "rueckbuffet":
			o["tint"] = light
		R.m.put(key, Vector3(0, 0, 0.005 - (box.position.z if key != "rueckbuffet" else 0.0)), 0.0, o)
		if key == "rueckbuffet":
			var i := R.rng.randi() % 3
			R.m.put(["flaschenreihe", "flaschenreihe_b", "flaschenreihe"][i], Vector3(0, 1.70, 0.135))
			R.m.put(["flaschenreihe_b", "glaeserreihe", "flaschenreihe_b"][i], Vector3(0, 1.29, 0.135))
			R.m.put(["glaeserreihe", "flaschenreihe", "flaschenreihe_b"][i], Vector3(0, 0.898, [0.28, 0.2, 0.2][i]))
			if R.h > 2.6:
				R.m.put("pokal", Vector3(R.rng.randf_range(-0.35, 0.35), 2.245, 0.18), R.rng.randf() * 0.6), {"h": 2.3, "w": 3.0, "name": "rueckbuffet"})
	c.back([one, L.piece("fass", {"max": 0 if key == "barregal" else 1, "w": 0.6, "front": 0.0}),
		L.mod(1.0, 0.25, func(R: RoomLayout, _l: float) -> void:
			for y: float in [1.25, 1.65]:
				R.m.put("wandbord_dunkel", Vector3(0, y, 0.003))
				R.m.put("flaschenreihe" if y < 1.5 else "glaeserreihe", Vector3(0, y, 0.125)), {"y": 1.1, "h": 2.0, "max": 2, "w": 1.0, "name": "bord"})])
	if not RoomRestaurant.has(L, "rueckbuffet"):                       # zu eng dahinter: hohes Bord über der Theke, das Regal steht daneben an der Wand
		c.back([L.mod(1.0, 0.25, func(R: RoomLayout, _l: float) -> void:
			R.m.put("wandbord_dunkel", Vector3(0, 1.86, 0.003))
			R.m.put("flaschenreihe", Vector3(0, 1.86, 0.125)), {"y": 1.82, "h": 2.25, "max": 3, "w": 1.0, "name": "bord"})])
		var other := one.duplicate()
		other.merge({"must": true, "max": 1, "front": 0.4, "w": 0.0}, true)
		L.walls_with([other], {"share": 0.0})
		L.missing.erase("rueckbuffet")
		L.problems.append("kein Flaschenregal hinter der Theke")


## Fußstange vor der Theke.
static func rail(L: RoomLayout, c: RoomLayout.Counter) -> void:
	var n := maxi(int(round(c.length)), 1)
	L.m.push(c.xf.origin, c.yaw)
	for i in n:
		L.m.put("fussstange", Vector3((i + 0.5) * c.length / n - c.length * 0.5, 0, 0.42), 0.0, {"scale": Vector3(c.length / n, 1, 1)})
	L.m.pop()


static func _beer(m: ShopModels, at: Vector3, rng: RandomNumberGenerator, full := true) -> void:
	m.put("bierdeckel", at, rng.randf() * TAU, {"shadow": false})
	m.put("koelsch" if full else "koelsch_leer", at + Vector3(0, 0.002, 0), 0.0, {"shadow": false})
