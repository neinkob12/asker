class_name RoomImbiss
extends RefCounted
## Imbiss und Pizzeria (Auftrag 64, nach Grundriss seit Auftrag 67). Der Name des Ladens entscheidet, was es gibt: Pizza (Steinofen, Kartons, karierte Tücher),
## Pommes und Wurst, Hähnchen und Burger, asiatisch, Salat und Saft, belegte Brote. Die Küchenzeile (`gear`) nutzen auch Döner, Nudelladen und Restaurant.
## Warenfächer: 0 Hauptgericht und 1 Beilage auf der Theke, 2 Limo im Kühlschrank.

@warning_ignore_start("integer_division")

const LOOKS := [        # Boden, Wand, Akzentwand, Sockel, Sockelfarbe, Theke, Verkleidung, Platte, Stoff
	["fliese", "#d9c9a4", "#b8452f", "fliese", "#e4dccb", "#b8452f", "kachel", "stahl", "#b8452f"], ["schach_rot", "#e2d6bb", "", "metro", "#dcd6c8", "#7a3a2a", "holz", "stein", "#a33b2c"],
	["zement", "#c9c4b6", "#3f6a5c", "metro", "#3f6a5c", "#8a6440", "latten", "stahl", "#c8923e"], ["terrakotta", "#e3c99c", "#7f8f4e", "", "", "#7a4a2c", "holz", "holz", "#6f8048"],
	["schach", "#cfd6cf", "#d8a23a", "fliese", "#e8e3d4", "#d8a23a", "lack", "stahl", "#d8a23a"], ["klinker", "#d3bfa0", "", "metro", "#5b7f86", "#4f7078", "kachel", "stein", "#4f7f8c"],
	["stein", "#d8b18e", "#5c3a2c", "holz", "#6b4632", "#6b4632", "holz", "nuss", "#a65a38"], ["schiefer", "#bfc4bd", "#44545c", "", "", "#c05a30", "lack", "stahl", "#c96a3c"]]


static func style_of(title: String) -> String:
	var t := title.to_lower()
	for q: Array in [["pizza", ["pizz", "tratt", "ristor", "steinofen"]], ["asia", ["asia", "banh", "wok"]], ["frisch", ["saft", "salat"]], ["brot", ["sandwich", "baguette"]],
			["grill", ["hähn", "grill", "burger", "gyros"]]]:
		for w: String in q[1]:
			if t.contains(w):
				return q[0]
	return "pommes"


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.45, 0.65), Vector3(6.0, 7.0, 3.0))
	var v := L.style
	var kind := style_of(title)
	var k: Array = LOOKS[(v * 3 + v / 8) % LOOKS.size()]
	var front := Color(k[5])
	var cloth := Color(k[8])
	var wood: Color = [Color("#8a5a34"), Color("#6b4632"), Color("#a97c4e")][v % 3]
	var look := {"floor": k[0], "wall": k[1], "base": k[3], "base_c": k[4] if k[4] != "" else "#7a5236", "base_h": [1.35, 1.1, 1.6][v % 3], "ceil": ["#d3c7a8", "#ddd3bd", "#c9bfa9"][v % 3], "fat": 0.6}
	if k[2] != "":
		look["accent"] = k[2]
	RoomRestaurant.shell(L, look)
	var c := L.counter({"len": Vector2(1.9 if L.area() > 16.0 else 1.22, 3.6), "back": 0.7, "face": k[6], "front": front, "top": k[7], "where": {"hinten": 2.8, "seite": 2.2, "schraeg": 0.8, "quer": 1.0}, "queue": 1.0,
		"cases": ([{"keys": ["salattheke"], "w": 1.42, "opt": {"tint": front}}] if v % 2 == 0 or kind == "frisch" else [])})
	var gears: Array = {"pizza": ["steinofen" if v % 3 != 1 else "pizzaofen", "kartons", "spuele"], "asia": ["wok", "friteuse", "spuele"], "frisch": ["obst", "spuele", "brett"],
		"brot": ["platte", "brett", "spuele"], "grill": ["rost", "platte", "spuele"], "pommes": ["rost", "brett", "spuele"]}[kind]
	line(L, c, gears)
	if c != null:
		if kind == "pizza":
			c.items([RoomRestaurant.goods("pizza_margherita" if v % 2 == 0 else "pizza_salami", 0, 0.12), RoomRestaurant.goods("korb_broetchen_halb", 1, 0.12, {"scale": 0.8})])
			c.items([{"key": "pizzakartons", "z": -0.05}, {"key": "servietten", "z": 0.2}, {"key": "trinkgeldglas", "z": 0.2}], 2)
		else:
			c.items([RoomRestaurant.goods("currywurst", 0, 0.18), RoomRestaurant.goods("pommes_schale", 1, 0.18)])
			c.items([{"key": "sossen", "z": 0.12}, {"key": "servietten", "z": 0.2}, {"key": "trinkgeldglas", "z": 0.2}, {"key": "karte_hand", "z": 0.2}], 3)
		if c.length > 3.05 and kind in ["pommes", "grill"]:
			c.screen("tafel_imbiss", -0.35, {"tilt": 0.1})
		L.sign(title, front.darkened(0.4).lerp(accent, 0.15), Color(0.98, 0.92, 0.76), "blech" if v % 2 == 0 else "holz", 2.0)
		boards(L, c, {"pizza": ["gtafel_pizza", "gtafel_pizza_b"], "asia": ["tafel_nudel"], "frisch": ["gtafel_tageskarte"]}.get(kind, ["gtafel_tageskarte"]))
		c.lamps(["lampe_schirm", "lampe_birne", "lampe_kugel"][v % 3], 2, Color(1.0, 0.8, 0.55), 1.1, 4.6, {"tint": front} if v % 3 == 0 else {})
	else:
		L.sign(title, front.darkened(0.4).lerp(accent, 0.15), Color(0.98, 0.92, 0.76), "blech" if v % 2 == 0 else "holz", 2.0)
	# Gäste
	var chair: String = ["stuhl_holz", "stuhl_schale", "stuhl_bistro"][(v + v / 3) % 3] if kind != "pizza" else ["stuhl_holz", "stuhl_kaffeehaus", "stuhl_polster"][(v + v / 3) % 3]
	var dish: String = {"pizza": "pizza", "asia": "asia"}.get(kind, "imbiss")
	var low := {"table": ["tisch_schmal", "tisch_klein", "tisch_rund"][v % 3], "chair": chair, "dish": dish}
	if chair in ["stuhl_schale", "stuhl_polster"]:
		low["seat"] = cloth
	if low["table"] == "tisch_schmal":
		low["top"] = wood.lightened(0.15)
	if kind == "pizza" and v % 2 == 1:
		low["table"] = "tisch_schmal"
		low["top"] = wood
		low["cloth"] = "decke_karo"
	var high := {"table": "stehtisch", "chair": "barhocker" if v % 2 == 0 else "barhocker_holz", "dish": dish, "high": true}
	if v % 2 == 0:
		high["seat"] = cloth
	var stand := v % 3 != 0 and kind != "pizza"                       # Stehtische oder richtige Tische
	var stool_c := cloth if v % 2 == 0 else Color(0, 0, 0, 0)
	var seats := RoomRestaurant.at_wall(high if stand else low, {"must": L.area() > 20.0, "max": 3, "w": 3.0})
	L.walls_with([RoomRestaurant.fridge(L, 2), seats,
		RoomRestaurant.wallbar(wood, high["chair"], stool_c, dish, {"w": 2.4}),
		RoomRestaurant.booth("bank_eckig" if v % 2 == 0 else "nischenbank_kurz", cloth, low, {"w": 2.0 if not stand else 0.2, "max": 2}),
		L.piece("muelleimer", {"max": 1, "w": 0.7}), L.piece("pflanze_gummibaum", {"max": 1, "w": 0.6, "front": 0.0}), L.piece("kiste_mate", {"max": 1, "w": 0.4}), L.piece("spielautomat", {"max": 1, "w": 0.2 if kind != "frisch" else 0.0}),
		L.piece("leergut", {"max": 1, "w": 0.5}), L.piece("garderobe", {"at": 1.72, "max": 1, "w": 0.4 if kind == "pizza" else 0.0})], {"gap": 0.12, "share": 0.95})
	RoomRestaurant.fill_floor(L, [RoomRestaurant.island(high if stand else low, 2, {"w": 2.0}), RoomRestaurant.island(low if v % 4 != 1 else high, 2)], clampi(int(L.area() / 9.0), 1, 4))
	if v % 3 == 1:
		L.window([RoomRestaurant.windowbar(wood, high["chair"], stool_c, dish)])
	else:
		L.window([RoomRestaurant.sill(wood, {"pizza": ["glas_gurken", "flasche_wein_rot", "pflanze_klein", "packung_nudeln", "tomate", "flasche_wein_rot"], "frisch": ["orange", "wasserkaraffe", "pflanze_klein", "zitrone", "apfel"],
			"asia": ["winkekatze", "teekanne", "pflanze_klein", "sojaflasche"]}.get(kind, ["flasche_limo_a", "pflanze_klein", "dose_b", "sossen", "flasche_limo_b", "pflanze_kaktus"]))])
	L.hang([L.piece("feuerloescher", {"at": 0.95, "max": 1})], 1)
	RoomRestaurant.pictures(L, {"pizza": ["neon_pizza", "wandbild_zitronen", "wandbild_fluss"], "asia": ["wandbild_bambus", "wandbild_wellen"], "frisch": ["wandbild_zitronen", "wandbild_formen"]}.get(kind, [["wandbild_fluss"], ["neon_blitz"], ["wandbild_formen"], ["kreide_kneipe"]][v % 4]), 6)
	L.lamps({"key": ["lampe_roehre", "lampe_schirm", "lampe_birne", "lampe_kugel"][(v + v / 4) % 4], "n": 3, "more": 1, "each": 7.0, "color": Color(1.0, 0.8, 0.55), "energy": 1.25, "reach": 5.2,
		"opt": {"tint": front} if (v + v / 4) % 4 == 1 else {}})
	return L.finish()


## Speisetafeln an die Wand hinter der Theke.
static func boards(L: RoomLayout, c: RoomLayout.Counter, keys: Array) -> void:
	c.back(keys.map(func(key: String) -> Dictionary:
		var box := ShopModels.size_of(key)
		return L.piece(key, {"at": 1.34 - box.position.y, "max": 1, "w": 3.0, "name": "tafel"})) + [
		L.mod(1.0, 0.31, func(R: RoomLayout, _l: float) -> void:
			R.m.put("bord_stahl", Vector3(0, 1.62, 0.005))
			R.m.put("gewuerze", Vector3(-0.25, 1.62, 0.15), 0.1)
			R.m.put("folie_spender", Vector3(0.18, 1.62, 0.15), -0.1), {"y": 1.5, "h": 1.9, "max": 1, "name": "bord"})])


## Küchenzeile hinter der Theke. Ist es dort zu eng, stehen die Geräte an der Wand daneben.
static func line(L: RoomLayout, c: RoomLayout.Counter, names: Array) -> void:
	if c == null:
		return
	var list: Array = []
	for i in names.size():
		var q := gear(L, names[i])
		q["max"] = 1
		q["must"] = i == 0
		q["w"] = 4.0 - i
		list.append(q)
	if c.back_depth > 0.6:
		c.back(list)
	if not RoomRestaurant.has(L, list[0]["name"]):
		L.missing.erase(list[0]["name"])
		L.problems.append("Küche nicht hinter der Theke")            # der Planer nimmt lieber eine andere Aufstellung
		var at := c.spot_root(c.clerk_x, -1.2)
		list[0]["near"] = Vector2(at.x, at.z)
		list[0]["front"] = 0.6
		L.walls_with([list[0]], {"share": 0.0})
		c.back([L.mod(1.0, 0.31, func(R: RoomLayout, _l: float) -> void:
			for y: float in [1.15, 1.6]:
				R.m.put("bord_stahl", Vector3(0, y, 0.005))
				R.m.put(["schalen_stapel", "tassen_stapel"][int(y > 1.5)], Vector3(-0.28, y, 0.16))
				R.m.put("gewuerze", Vector3(0.1, y, 0.15), 0.1)
				R.m.put("folie_spender", Vector3(0.36, y, 0.15), 1.4), {"y": 1.0, "h": 1.9, "max": 1, "name": "bord"})])


## Ein Gerät der Küche als Möbel (Rücken an der Wand).
static func gear(L: RoomLayout, name: String) -> Dictionary:
	var hood := func(R: RoomLayout, x: float, wide: float) -> void:
		R.m.put("dunsthaube", Vector3(x, 1.95, 0.01), 0.0, {"scale": Vector3(wide / 1.41, (R.h - 1.95) / 1.2, 0.86)})
	var top := 0.903
	match name:
		"steinofen":
			return L.piece("steinofen", {"h": L.h, "name": name, "scale": Vector3(1.0, (L.h + 0.02) / ShopModels.size_of("steinofen").size.y, 1.0)})
		"pizzaofen":
			return L.mod(1.42, 1.0, func(R: RoomLayout, _l: float) -> void:
				R.m.put("pizzaofen", Vector3(-0.15, 0, 0.50), 0.0, {"solid": true})
				RoomKit.lamp(R.root, R.m.at() * Vector3(-0.15, 1.36, 1.1), Color(1.0, 0.5, 0.2), 0.7, 2.4)
				R.m.put("pizzakartons", Vector3(0.1, 1.66, 0.4), 0.1)
				R.m.put("pizzakartons", Vector3(-0.35, 1.66, 0.42), -0.15)
				R.m.put("pizzaschaufel", Vector3(0.55, 0, 0.0)), {"h": 2.05, "name": name})
		"kartons":
			return L.mod(1.0, 0.66, func(R: RoomLayout, _l: float) -> void:
				R.m.put("arbeitstisch", Vector3(0, 0, 0.33), 0.0, {"solid": true})
				R.m.put("pizzakartons", Vector3(-0.27, top, 0.3), 0.06)
				R.m.put("pizza_salami", Vector3(0.24, top, 0.36), 0.4)
				R.m.put("tomate", Vector3(0.02, top, 0.5))
				R.m.put("kanister", Vector3(0.2, 0.252, 0.33), 0.2), {"h": 1.3, "name": name})
		"rost":
			return L.mod(1.64, 0.72, func(R: RoomLayout, _l: float) -> void:
				R.m.put("arbeitstisch", Vector3(-0.31, 0, 0.36), 0.0, {"solid": true})
				R.m.put("wurstrost", Vector3(-0.31, top, 0.36))
				R.m.put("kanister", Vector3(-0.1, 0.252, 0.36), 0.2)
				R.m.put("fritteuse", Vector3(0.51, 0, 0.36), 0.0, {"solid": true})
				hood.call(R, 0.0, 1.6), {"h": L.h, "name": name})
		"friteuse":
			return L.mod(0.62, 0.72, func(R: RoomLayout, _l: float) -> void:
				R.m.put("fritteuse", Vector3(0, 0, 0.36), 0.0, {"solid": true}), {"h": 1.1, "name": name})
		"platte":
			return L.mod(1.0, 0.66, func(R: RoomLayout, _l: float) -> void:
				R.m.put("unterschrank", Vector3(0, 0, 0.33), 0.0, {"solid": true})
				R.m.put("kontaktgrill", Vector3(-0.22, top, 0.33))
				R.m.put("fladen_stapel", Vector3(0.27, top, 0.33), 0.4), {"h": 1.3, "name": name})
		"brett":
			return L.mod(1.0, 0.66, func(R: RoomLayout, _l: float) -> void:
				R.m.put("unterschrank", Vector3(0, 0, 0.33), 0.0, {"solid": true})
				R.m.put("salatkopf", Vector3(-0.3, top, 0.3), 0.4)
				R.m.put("tomate", Vector3(-0.08, top, 0.42))
				R.m.put("gurke", Vector3(-0.02, top, 0.24), 0.3)
				R.m.put("paprika", Vector3(0.12, top, 0.42))
				R.m.put("fleischschale", Vector3(0.28, top, 0.24), 0.05, {"scale": 0.8}), {"h": 1.2, "name": name})
		"spuele":
			return L.mod(1.0, 0.66, func(R: RoomLayout, _l: float) -> void:
				R.m.put("spuelbecken", Vector3(0, 0, 0.33), 0.0, {"solid": true})
				R.m.put("papierhandtuch", Vector3(0, 1.5, 0.005)), {"h": 1.95, "name": name})
		"obst":
			return L.mod(1.0, 0.66, func(R: RoomLayout, _l: float) -> void:
				R.m.put("arbeitstisch", Vector3(0, 0, 0.33), 0.0, {"solid": true})
				R.m.put("kiste_obst", Vector3(-0.22, top, 0.3), 0.04)
				R.m.put("wasserkaraffe", Vector3(0.14, top, 0.26))
				for i in 6:
					R.m.put(["orange", "zitrone", "apfel"][i % 3], Vector3(0.28 + 0.08 * (i % 2), top, 0.2 + 0.09 * (i / 2)), i * 1.0)
				R.m.put("kiste_obst", Vector3(0, 0.252, 0.33), 0.1), {"h": 1.3, "name": name})
		"wok":
			return L.mod(1.44, 0.83, func(R: RoomLayout, _l: float) -> void:
				var box := ShopModels.size_of("wokherd")
				R.m.put("wokherd", Vector3(0, 0, 0.01 - box.position.z), 0.0, {"solid": true})
				hood.call(R, 0.0, 1.42), {"h": L.h, "name": name})
		"doener":
			return L.mod(1.0, 0.74, func(R: RoomLayout, _l: float) -> void:
				R.m.put("unterschrank", Vector3(0, 0, 0.36), 0.0, {"solid": true})
				R.m.put("doener_grill", Vector3(0, 0.9, 0.37))
				R.m.put("doener_fleisch", Vector3(0, 1.005, 0.37), 0.0, {"spin": 0.045})
				RoomKit.lamp(R.root, R.m.at() * Vector3(0, 1.5, 0.95), Color(1.0, 0.45, 0.18), 0.7, 2.6), {"h": 2.0, "name": name})
		"messer":
			return L.mod(1.0, 0.66, func(R: RoomLayout, _l: float) -> void:
				R.m.put("arbeitstisch", Vector3(0, 0, 0.33), 0.0, {"solid": true})
				R.m.put("fleischschale", Vector3(-0.22, top, 0.33), 0.1)
				R.m.put("doener_messer", Vector3(0.22, top, 0.48), 0.1)
				R.m.put("fladen_stapel", Vector3(0.28, top, 0.26), 0.8), {"h": 1.2, "name": name})
		"dampf":
			return L.mod(1.0, 0.66, func(R: RoomLayout, _l: float) -> void:
				R.m.put("arbeitstisch", Vector3(0, 0, 0.33), 0.0, {"solid": true})
				R.m.put("dampfkoerbe", Vector3(-0.28, top, 0.33))
				R.m.put("schalen_stapel", Vector3(0.05, top, 0.25))
				R.m.put("schalen_stapel", Vector3(0.05, top, 0.46), 0.3, {"scale": 0.9})
				R.m.put("teekanne", Vector3(0.33, top, 0.33), 0.6), {"h": 1.2, "name": name})
	return L.mod(0.92, 0.7, func(R: RoomLayout, _l: float) -> void:                      # herd
		R.m.put("herd", Vector3(0, 0, 0.01), 0.0, {"solid": true})
		hood.call(R, 0.0, 0.94), {"h": L.h, "name": "herd"})
