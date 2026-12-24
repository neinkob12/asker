class_name RoomBar
extends RefCounted
## Bar (Auftrag 67, docs/laeden-innen.md): lange Theke mit Hockern, dahinter das leuchtende Barregal, Nischen und Sofas, wenig und warmes Licht. Der Name
## entscheidet: Weinstube (Holz, Weinregale, Kerzen), Tapasbar (Fliesen, Fässer, Schinkenbrett), Cocktailbar (Samt und Neon) oder Bar um die Ecke.
## Warenfächer auf der Theke: 0 Kölsch, 1 Nüsschen, 2 Mineralwasser.

@warning_ignore_start("integer_division")

const STYLES := {      # Farbwelten: Boden, Wand, Akzentwand, Sockel, Sockelfarbe, Theke, Verkleidung, Platte, Polster, Regallicht, Decke
	"wein": [["nuss", "#9c7f58", "#5c2430", "holz", "#4a2e20", "#5a3524", "holz", "nuss", "#7a2f3c", "#ffb866", "#6e5c42"], ["klinker", "#c2a67a", "", "holz", "#5e4028", "#6b4a2c", "latten", "holz", "#5f6b3c", "#ffc47a", "#8a7450"]],
	"tapas": [["terrakotta", "#d9a862", "#a8402c", "mosaik", "#2f7480", "#8c3a28", "kachel", "holz", "#a8402c", "#ffb05a", "#b89a68"], ["schach_gruen", "#cdb98c", "#40604a", "metro", "#40604a", "#40604a", "kachel", "marmor", "#5f7a3c", "#ffd08a", "#a89670"],
		["klinker", "#c88a58", "", "mosaik", "#c79a3a", "#6b3a24", "latten", "nuss", "#b05a2a", "#ffa850", "#947850"], ["stein", "#b8a88a", "#2f4f6a", "mosaik", "#35608a", "#2f4f6a", "kachel", "stein", "#35608a", "#ffcf90", "#8a7c60"]],
	"cocktail": [["schwarz", "#3f3a4c", "#6a2a4a", "", "", "#2c2636", "lack", "dunkel", "#8a3560", "#ff7ab8", "#26222c"], ["terrazzo_dunkel", "#24424a", "#1f5a5c", "", "", "#1c3a40", "latten", "marmor", "#2f7f82", "#6fe0e8", "#1f2a2e"],
		["parkett", "#4a3a30", "#7a3a24", "holz", "#35241a", "#3a261a", "holz", "dunkel", "#a0522a", "#ffa040", "#2e2620"], ["schwarz", "#2c3350", "#3c3a78", "", "", "#26284a", "lack", "dunkel", "#4a4a9a", "#8a9cff", "#22243a"],
		["schach_gruen", "#3c5a44", "#2a4a38", "holz", "#22382c", "#263f32", "holz", "marmor", "#3f8a5a", "#c8ff9a", "#24302a"], ["klinker", "#6a4a34", "#8a5a20", "", "", "#4a3018", "latten", "nuss", "#c0852a", "#ffd05a", "#30261c"]],
	"bar": [["zement", "#5d5a55", "#33383a", "", "", "#2f3234", "stahl", "stahl", "#a86a34", "#ffb05a", "#3a3a3a"], ["diele_quer", "#6f4a3c", "", "holz", "#3a251a", "#4a2e1e", "holz", "nuss", "#8a3a2a", "#ffa860", "#3f3028"], ["schach", "#8a3a34", "", "holz", "#2f211c", "#2f211c", "holz", "dunkel", "#a83a34", "#ff9a6a", "#4a2c28"],
		["diele", "#55664f", "#3a4a3c", "holz", "#33402f", "#3f5038", "latten", "holz", "#7f8a4a", "#ffd08a", "#3f463a"], ["schiefer", "#4a5a6c", "#2c3c50", "", "", "#2c3c50", "lack", "stein", "#c08a3a", "#9acbff", "#2f3640"]]}


static func style_of(title: String, v: int) -> String:
	var t := title.to_lower()
	for q: Array in [["wein", "wein"], ["tapas", "tapas"], ["cocktail", "cocktail"], ["blaue", "cocktail"], ["eisw", "cocktail"]]:
		if t.contains(q[0]):
			return q[1]
	return ["bar", "cocktail", "bar"][v % 3]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.4, 0.55), Vector3(6.0, 8.0, 3.0))
	var v := L.style
	var kind := style_of(title, v)
	var looks: Array = STYLES[kind]
	var k: Array = looks[3 if title.to_lower().contains("blaue") else (v / 3 if kind == "cocktail" else v / 2 + v / 5) % looks.size()]
	var front := Color(k[5])
	var cloth := Color(k[8])
	var glow := Color(k[9])
	var look := {"floor": k[0], "wall": k[1], "base": k[3], "base_c": k[4] if k[4] != "" else "#3a2a20", "base_h": [1.1, 1.4, 1.0][v % 3], "ceil": k[10], "fat": 0.35}
	if k[2] != "":
		look["accent"] = k[2]
	RoomRestaurant.shell(L, look)
	var c := L.counter({"len": Vector2(2.4, 5.0), "back": 0.4, "till": "kasse" if kind == "cocktail" else ["kasse", "kasse_alt"][v % 2], "face": k[6], "front": front, "top": k[7], "leg": v % 2 == 0 and minf(L.w, L.d) > 5.0, "aisle": 0.9,
		"where": {"hinten": 2.0, "seite": 3.0, "schraeg": 1.0, "quer": 1.2},
		"cases": [{"keys": ["vitrine_kuehl"], "w": 1.0, "end": "vitrine_seite", "opt": {"tint": front}, "draw": func(R: RoomLayout, cx: float, _key: String) -> void:
			R.m.put("auslage_antipasti", Vector3(cx, 0.863, 0.08), 0.0, {"shadow": false})}] if kind == "tapas" and v % 2 == 1 else []})
	if c != null:
		c.items([RoomRestaurant.goods("kranz", 0, 0.1), RoomRestaurant.goods("erdnuesse", 1, 0.2), RoomRestaurant.goods("flasche_wasser", 2, 0.2)])
		c.items([{"key": "zapfsaeule", "z": 0.05}, {"key": "barwerkzeug", "z": -0.1}, {"key": "windlicht", "z": 0.2, "opt": {"tint": glow}}, {"key": {"wein": "weinglas_rot", "tapas": "brotkorb", "cocktail": "drink_a"}.get(kind, "drink_b"), "z": 0.18}, {"key": "glaeserspuele", "z": -0.13},
			{"key": "drink_c", "z": 0.2}, {"key": "servietten", "z": 0.2}], 6)
		if kind == "wein":
			c.back([L.piece("weinregal" if v % 2 == 0 else "weinregal_rauten", {"max": 2, "w": 2.4, "front": 0.0})])
		RoomKneipe.back_bar(L, c, "barregal" if kind == "cocktail" or v % 3 == 0 else "barregal_holz", glow.lightened(0.2))
		if v % 2 == 1:
			RoomKneipe.rail(L, c)
		RoomRestaurant.stools(L, c, ["barhocker_polster", "barhocker_polster", "barhocker_holz"][v % 3] if kind != "tapas" else "barhocker_holz", 7, cloth if kind != "tapas" and v % 3 != 2 else Color(0, 0, 0, 0))
		c.lamps({"wein": "lampe_birne", "tapas": "lampe_schirm", "cocktail": "lampe_kugel"}.get(kind, ["lampe_birne", "lampe_schirm"][v % 2]), 2, Color(1.0, 0.72, 0.42), 1.1, 4.6, {"tint": front.lightened(0.1)} if kind == "tapas" or (kind == "bar" and v % 2 == 1) else {})
		RoomKit.lamp(root, c.spot_root(0.0, -0.33 - c.stand * 0.5, 1.6), glow, 0.8, 3.4)
	L.sign(title, front.darkened(0.3).lerp(accent, 0.15), glow.lightened(0.6), "holz" if kind != "cocktail" else "blech", 2.2)
	# Sitzen: Nischen, Sofaecke, Fässer, Hochtische
	var dish: String = "wein" if kind == "wein" else ("wein" if kind == "tapas" and v % 2 == 0 else "bar")
	var chair: String = {"wein": "stuhl_holz", "tapas": ["stuhl_holz", "stuhl_bistro"][v % 2], "cocktail": "stuhl_polster"}.get(kind, ["stuhl_kaffeehaus", "stuhl_polster"][v % 2])
	var low := {"table": {"wein": "tisch_wirt", "cocktail": "tisch_rund"}.get(kind, ["tisch_schmal", "tisch_marmor"][v % 2]), "chair": chair, "dish": dish}
	if chair == "stuhl_polster":
		low["seat"] = cloth
	if low["table"] == "tisch_schmal":
		low["top"] = front.lightened(0.15)
	var barrel := {"table": "fass_tisch", "chair": "barhocker_holz", "dish": dish, "high": true}
	var high := {"table": "stehtisch", "chair": "barhocker_polster", "seat": cloth, "dish": dish, "high": true}
	var stand: Dictionary = barrel if kind in ["wein", "tapas"] else high
	var sofa := L.mod(1.62, 1.35, func(R: RoomLayout, _l: float) -> void:
		R.m.put("teppich", Vector3(0, RoomRestaurant.FLOOR_Y, 0.95), 0.0, {"shadow": false})
		R.m.put("sofa", Vector3(0, 0, 0.42), 0.0, {"solid": true, "tint": RoomRestaurant.plush(cloth)})
		R.m.put("couchtisch", Vector3(0, 0, 1.08), 0.0, {"solid": true})
		RoomRestaurant.lay(R, Vector3(0, ShopModels.size_of("couchtisch").end.y, 1.08), Vector2(0.7, 0.42), [Vector2(-0.2, -0.3), Vector2(0.2, -0.3)], dish), {"max": 1, "w": 2.0 if kind in ["cocktail", "bar"] else 0.0, "must": kind == "cocktail" and L.area() > 32.0, "h": 1.0, "front": 0.45, "name": "sofa", "far": L.door})
	L.walls_with(RoomRestaurant.only([RoomRestaurant.booth(["nischenbank", "nischenbank_kurz", "bank_eckig"][v % 3], cloth, low, {"must": true, "max": 4, "w": 2.6}), sofa, RoomRestaurant.at_wall(stand, {"max": 2, "w": 2.0}), RoomRestaurant.at_wall(low, {"max": 2, "w": 1.6}),
		RoomRestaurant.wallbar(front.lightened(0.1), String(stand["chair"]), cloth if stand == high else Color(0, 0, 0, 0), dish, {"w": 1.4}),
		L.piece("weinregal" if v % 2 == 0 else "weinregal_rauten", {"max": 2, "w": {"wein": 2.6, "tapas": 1.4}.get(kind, 0.0), "must": kind == "wein", "front": 0.3}), L.piece("fass", {"max": 1, "w": 0.8 if kind in ["wein", "tapas"] else 0.0, "front": 0.0}),
		L.piece("musikbox", {"max": 1, "w": 0.9 if kind == "bar" else 0.0, "front": 0.5}), L.piece("garderobe", {"at": 1.72, "max": 1, "w": 0.7}), L.piece("pflanze_bogenhanf", {"max": 2, "w": 0.7, "front": 0.0}), L.piece("pflanze_palme", {"max": 1, "w": 0.6 if kind == "cocktail" else 0.2, "front": 0.0, "scale": 0.9}),
		L.mod(0.3, 0.06, func(R: RoomLayout, _l: float) -> void: R.m.put("leuchtstab", Vector3(0, 0.9, 0.003), 0.0, {"tint": glow}), {"y": 0.9, "h": 2.4, "max": 3, "w": 0.9 if kind == "cocktail" else 0.0, "front": 0.0, "name": "leuchtstab"})]), {"gap": 0.12, "share": 0.95})
	RoomRestaurant.fill_floor(L, [RoomRestaurant.island(stand, 2 if v % 2 == 0 else 3, {"w": 1.8}), RoomRestaurant.island(low, 2, {"w": 1.4}), RoomRestaurant.island(low, 4, {"w": 0.8})], clampi(int(L.area() / 7.0), 2, 6))
	L.window([RoomRestaurant.sill(front.lightened(0.1), {"wein": ["flasche_wein_rot", "weinglas_leer", "kerze", "flasche_wein_weiss"], "tapas": ["glas_gurken", "flasche_wein_rot", "zitrone", "pflanze_kaktus"]}.get(kind, ["flasche_schnaps_a", "windlicht", "pflanze_klein", "flasche_schnaps_c"]))])
	RoomRestaurant.pictures(L, {"wein": ["gtafel_wein", "wandbild_berge"], "tapas": ["wandbild_zitronen", "gtafel_tageskarte"], "cocktail": [["neon_glas", "wandbild_nacht"], ["neon_herz", "wandbild_formen"]][v % 2]}.get(kind, [["gtafel_bar", "neon_blitz"], ["neon_bier", "wandbild_nacht"], ["gtafel_bar", "wandbild_fluss"]][v % 3]), 6, kind != "cocktail")
	var lamp: String = {"wein": "lampe_schirm", "tapas": ["lampe_korb", "lampe_laterne"][v % 2], "cocktail": ["lampe_kugel", "lampe_birne"][v % 2]}.get(kind, ["lampe_schirm", "lampe_birne", "lampe_kugel"][v % 3])
	L.lamps({"key": lamp, "n": 3, "more": 2, "each": 8.0, "color": Color(1.0, 0.72, 0.42) if kind != "cocktail" else glow.lerp(Color(1.0, 0.75, 0.5), 0.55), "energy": 1.25, "reach": 5.2, "opt": {"tint": front.lightened(0.1)} if lamp == "lampe_schirm" else ({"tint": Color("#e0a03a")} if lamp == "lampe_laterne" else {})})
	return L.finish()
