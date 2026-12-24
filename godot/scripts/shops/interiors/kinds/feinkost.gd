class_name RoomFeinkost
extends RefCounted
## Feinkost und Käse (Auftrag 67, docs/laeden-innen.md): gekühlte Theke mit Antipasti oder Käse, Regale voller Gläser und Flaschen, Weinregal, Probiertisch. Der Name
## entscheidet, ob Käse oder Antipasti vorn liegt. Sieben Farbwelten. Warenfächer: 0 Oliven, 1 Schafskäse, 2 Fladenbrot.

const LOOKS := [        # Boden, Wand, Akzentwand, Sockel, Sockelfarbe, Theke, Verkleidung, Platte, Regalton
	["terrakotta", "#dfc490", "#7a7a3c", "", "", "#6f7038", "holz", "holz", "#c08a4e"], ["schach_gruen", "#d8cfae", "", "metro", "#40604a", "#40604a", "kachel", "marmor", "#8a5a34"], ["diele", "#d9b98a", "#8a3a2a", "holz", "#5a3524", "#7a3428", "holz", "marmor", "#a06a3e"],
	["stein", "#cfd2be", "#4f6a78", "", "", "#4f6a78", "latten", "stein", "#c8a070"], ["klinker", "#e0cda0", "", "holz", "#6b4a2c", "#8a5a30", "latten", "holz", "#7a4e2e"], ["sechs", "#e4d6b4", "#c2803a", "mosaik", "#2f7480", "#2f7480", "kachel", "marmor", "#b8804a"], ["fliese", "#c9b088", "#5c2c38", "holz", "#5c2c38", "#5c2c38", "holz", "nuss", "#8f6238"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.3, 0.45), Vector3(5.0, 4.6, 3.0))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var front := Color(k[5])
	var cheese := title.to_lower().contains("käse")
	RoomRestaurant.shell(L, {"floor": k[0], "wall": k[1], "accent": k[2] if k[2] != "" else k[1], "base": k[3], "base_c": k[4] if k[4] != "" else "#7a5236", "base_h": 1.1, "ceil": "#ddd0b0", "fat": 0.2})
	var first := "auslage_kaese" if cheese else "auslage_antipasti"
	var second := "auslage_antipasti" if cheese else "auslage_kaese"
	var c := L.counter({"len": Vector2(2.1, 4.0), "back": 0.37, "face": k[6], "front": front, "top": k[7], "aisle": 0.85, "where": {"hinten": 2.6, "seite": 2.2, "schraeg": 1.0, "quer": 0.5}, "till": ["kasse", "kasse_alt"][v % 2],
		"cases": [{"keys": ["vitrine_kuehl"], "w": 1.0, "end": "vitrine_seite", "opt": {"tint": front}, "draw": _fill.bind(first, second)}]})
	if c != null:
		if L.stations.is_empty():                                      # kein Platz für eine Vitrine: Oliven und Käse stehen auf der Platte
			c.items([RoomRestaurant.goods("glas_gurken", 0, 0.12), RoomRestaurant.goods("kaese", 1, 0.12)])
		elif c.cases.size() < 2:
			c.items([RoomRestaurant.goods("glas_gurken" if cheese else "kaese", 0 if cheese else 1, 0.12)])
		c.items([RoomRestaurant.goods("brotkorb", 2, 0.12)])
		c.items([{"key": "aufschnitt", "z": -0.08} if cheese or v % 2 == 0 else {"key": "keksglas", "z": -0.05}, {"key": "servietten", "z": 0.2}], 1)
		c.back([L.piece("feinkostregal", {"max": 2, "w": 2.0, "front": 0.0}), L.piece("weinregal", {"max": 1, "w": 1.6, "front": 0.0}), L.piece("gtafel_feinkost", {"at": 1.45, "max": 1, "w": 1.0}),
			L.mod(1.0, 0.25, func(R: RoomLayout, _l: float) -> void:
				for y: float in [1.25, 1.65]:
					R.m.put("wandbord", Vector3(0, y, 0.003))
					for i in 4:
						R.m.put(["glas_gurken", "flasche_wein_weiss", "keksglas", "flasche_wein_rot"][(i + int(y * 2)) % 4], Vector3(-0.36 + i * 0.24, y, 0.12), i * 0.6), {"y": 1.1, "h": 2.1, "max": 2, "w": 1.0, "name": "bord"})])
		c.lamps(["lampe_schirm", "lampe_korb", "lampe_kugel"][v % 3], 2, Color(1.0, 0.84, 0.62), 1.2, 4.4, {"tint": front} if v % 3 == 0 else {})
	L.sign(title, front.darkened(0.4).lerp(accent, 0.1), Color(1.0, 0.93, 0.78), "holz" if v % 3 != 2 else "blech", 2.0)
	L.walls_with([L.piece("feinkostregal", {"must": true, "max": 3, "w": 2.6, "run": Vector2i(1, 2)}), L.piece(["weinregal", "weinregal_rauten"][v % 2], {"max": 2, "w": 2.0, "must": L.area() > 19.0}), RoomRestaurant.fridge(L, -1, {"max": 1, "w": 0.6}),
		L.mod(1.0, 0.5, func(R: RoomLayout, _l: float) -> void:                                     # Anrichte mit Körben und Kästchen
			R.m.put("cafe_buffet", Vector3(0, 0, 0.005), 0.0, {"tint": Color(k[8]), "solid": true})
			R.m.put("brotkorb", Vector3(-0.3, 0.91, 0.24), 0.3)
			R.m.put("glas_gurken", Vector3(0.02, 0.91, 0.2))
			R.m.put("glas_gurken", Vector3(0.14, 0.91, 0.3), 1.0)
			R.m.put("flasche_wein_weiss", Vector3(0.34, 0.91, 0.22)), {"max": 1, "w": 1.6, "h": 1.4, "name": "anrichte"}),
		RoomRestaurant.wallbar(front, "barhocker_holz", Color(0, 0, 0, 0), "wein", {"w": 0.8}), L.piece("fass", {"max": 1, "w": 0.7, "front": 0.0}), L.piece("pflanze_palme", {"max": 1, "w": 0.5, "front": 0.0, "scale": 0.8})], {"gap": 0.1, "share": 0.95})
	RoomRestaurant.fill_floor(L, [RoomRestaurant.island({"table": "fass_tisch", "chair": "", "dish": "wein", "high": true}, 0)] + ([L.piece("obstkisten", {"max": 1, "w": 0.7})] if ShopModels.size_of("obstkisten").size.x > 0.1 else []), 1 if L.area() < 21.0 else 2)
	L.window([RoomRestaurant.sill(front, ["glas_gurken", "flasche_wein_rot", "zitrone", "tomate", "flasche_wein_weiss"] if not cheese else ["kaese", "flasche_wein_rot", "glas_gurken", "kaese"])])
	RoomRestaurant.pictures(L, [["wandbild_zitronen", "gtafel_feinkost"], ["wandbild_berge", "gtafel_wein"], ["wandbild_fluss", "gtafel_feinkost"]][v % 3], 4)
	L.lamps({"key": ["lampe_korb", "lampe_schirm", "lampe_birne"][v % 3], "n": 2, "more": 1, "each": 8.0, "color": Color(1.0, 0.85, 0.63), "energy": 1.35, "reach": 5.0, "opt": {"tint": front} if v % 3 == 1 else {}})
	return L.finish()


static func _fill(R: RoomLayout, cx: float, _key: String, first: String, second: String) -> void:
	var n := R.till.cases.size() if R.till != null and not R.till.cases.is_empty() else R.stations.size() + 1
	var what := first if n % 2 == 1 else second
	R.m.put(what, Vector3(cx, 0.863, 0.08), 0.0, {"shadow": false})
	var ware := 0 if what == "auslage_antipasti" else 1
	if not R.stations.any(func(s: Dictionary) -> bool: return int(s["ware"]) == ware):
		R.station(ware, 0.9, 0.55, 1.0, 0.3, cx)
