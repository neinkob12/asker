class_name RoomMetzger
extends RefCounted
## Metzgerei und Wildhandlung (Auftrag 67, docs/laeden-innen.md): lange Kühltheke mit Fleisch und Wurst, Würste am Haken, Hackblock und Aufschnittmaschine dahinter, heiße
## Theke mit Kochwurst, Stehtisch zum Essen. Sechs Farbwelten. Warenfächer: 0 Mettbrötchen, 1 Frikadelle, 2 Kochwurst.

const LOOKS := [        # Boden, Wand, Akzentwand, Sockel, Sockelfarbe, Theke, Verkleidung, Platte
	["fliese", "#e4dcc8", "#8a2f2a", "metro", "#e2dcca", "#8a2f2a", "kachel", "marmor"], ["stein", "#d9d3b8", "#47603f", "holz", "#5a4028", "#47603f", "holz", "holz"], ["sechs", "#e6dcc4", "#3f6470", "metro", "#7fa0a4", "#3f6470", "kachel", "stahl"],
	["schach_rot", "#e2d3b2", "", "metro", "#e6dfcc", "#7a3a2c", "holz", "marmor"], ["terrazzo", "#d8c6a0", "#6a4a2c", "holz", "#6a4a2c", "#6a4a2c", "latten", "stein"], ["klinker", "#dcd6c4", "#4a4642", "metro", "#cfc8b6", "#4a4642", "stahl", "stahl"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.25, 0.4), Vector3(5.0, 4.4, 3.0))
	var v := L.style
	var low := title.to_lower()
	var game := low.contains("wild")
	var k: Array = LOOKS[1 if low.contains("natur") else (4 if game else v % LOOKS.size())]
	var front := Color(k[5])
	RoomRestaurant.shell(L, {"floor": k[0], "wall": k[1], "accent": k[2] if k[2] != "" else k[1], "base": k[3], "base_c": k[4], "base_h": 1.5, "ceil": "#e2dac6", "fat": 0.25})
	var c := L.counter({"len": Vector2(2.35, 4.4), "back": 0.5, "face": k[6], "front": front, "top": k[7], "aisle": 0.85, "where": {"hinten": 3.0, "seite": 1.6, "schraeg": 0.8, "quer": 0.4}, "till": ["kasse", "kasse_alt"][v % 2],
		"cases": [{"keys": ["vitrine_kuehl"], "w": 1.0, "end": "vitrine_seite", "opt": {"tint": front}, "draw": func(R: RoomLayout, cx: float, _key: String) -> void:
			var n := R.stations.size()
			R.m.put(["auslage_wurst", "auslage_fleisch"][n % 2], Vector3(cx, 0.863, 0.08), 0.0, {"shadow": false})
			if n == 0:
				R.station(2, 0.9, 0.55, 1.0, 0.3, cx)
			else:
				R.spot(0.75, 0.3, "browse", cx)}]})
	if c != null:
		c.items([RoomRestaurant.goods("teller_schnitzel", 1, 0.12), RoomRestaurant.goods("blech_belegte", 0, 0.1)])
		c.items([{"key": "aufschnitt", "z": -0.06}, {"key": "servietten", "z": 0.2}], 1)
		c.back([L.mod(1.0, 0.5, func(R: RoomLayout, _l: float) -> void:
				R.m.put("wursthaken", Vector3(0, 2.05, 0.005))
				R.m.put("hackblock", Vector3(0, 0, 0.25), 0.0, {"solid": true}), {"must": true, "max": 1, "h": 2.15, "front": 0.0, "name": "hackblock"}),
			L.mod(1.0, 0.24, func(R: RoomLayout, _l: float) -> void: R.m.put("wursthaken", Vector3(0, 2.05, 0.005)), {"y": 1.35, "h": 2.15, "max": 2, "w": 2.0, "name": "wursthaken"}),
			L.piece("gtafel_metzger", {"at": 1.4, "max": 1, "w": 2.4}), L.mod(0.9, 0.5, func(R: RoomLayout, _l: float) -> void:
				R.b.box(Vector3(0.88, 0.86, 0.48), Vector3(0, 0.43, 0.25), Color("#b9bcb8"))
				R.b.box(Vector3(0.9, 0.04, 0.5), Vector3(0, 0.88, 0.25), Color("#d4d6d2"))
				R.b.solid(Vector3(0.9, 0.9, 0.5), Vector3(0, 0.45, 0.25))
				R.m.put("aufschnitt", Vector3(-0.18, 0.9, 0.24))
				R.m.put("teller_stapel", Vector3(0.28, 0.9, 0.24)), {"max": 1, "w": 1.6, "h": 1.35, "front": 0.0, "name": "arbeitstisch"})])
		c.lamps(["lampe_schirm", "lampe_kugel", "lampe_birne"][v % 3], 3, Color(1.0, 0.87, 0.7), 1.1, 4.2, {"tint": front} if v % 3 == 0 else {})
	L.sign(title, front.darkened(0.4).lerp(accent, 0.08), Color(1.0, 0.94, 0.82), "holz" if game or v % 2 == 0 else "blech", 2.2)
	var stand := {"table": "stehtisch" if not game else "fass_tisch", "chair": "", "dish": "imbiss", "high": true}
	L.walls_with([L.piece("feinkostregal", {"must": true, "max": 3, "w": 2.0}), RoomRestaurant.at_wall({"table": "stehtisch", "chair": "barhocker_holz", "dish": "imbiss", "high": true}, {"max": 1, "w": 1.0}), RoomRestaurant.fridge(L, -1, {"max": 1, "w": 1.4}), RoomRestaurant.wallbar(front, "barhocker_holz", Color(0, 0, 0, 0), "imbiss", {"w": 1.4}), L.piece("kuehltruhe", {"max": 1, "w": 1.0}),
		L.piece("weinregal", {"max": 1, "w": 1.4 if game else 0.5}), L.piece("fass", {"max": 1, "w": 0.6, "front": 0.0}), L.piece("pflanze_gummibaum", {"max": 1, "w": 0.5, "front": 0.0})], {"gap": 0.1, "share": 0.92})
	RoomRestaurant.fill_floor(L, [RoomRestaurant.island(stand, 0)], 1)
	L.window([RoomRestaurant.sill(front, ["glas_gurken", "pflanze_klein", "keksglas", "pokal"])])
	RoomRestaurant.pictures(L, ["wandbild_berge", "gtafel_metzger"] if game else [["wandbild_fluss", "wandbild_berge"], ["gtafel_metzger", "wandbild_formen"]][v % 2], 4)
	L.lamps({"key": "leuchte_lang" if ShopModels.size_of("leuchte_lang").size.x > 0.2 and not game else ["lampe_kugel", "lampe_schirm"][v % 2], "n": 2, "more": 1, "each": 9.0, "color": Color(1.0, 0.9, 0.76), "energy": 1.35, "reach": 5.0, "opt": {}})
	return L.finish()
