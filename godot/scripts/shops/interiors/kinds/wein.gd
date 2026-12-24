class_name RoomWein
extends RefCounted
## Weinhandlung (Auftrag 67, docs/laeden-innen.md): Regale voller Flaschen bis fast unter die Decke, Probierfass in der Mitte, dunkle Theke mit offenen Flaschen, warmes Licht.
## Sechs Farbwelten. Warenfächer: 0 Rotwein, 1 Weißwein (im Regal), 2 Salzgebäck (auf der Theke).

const LOOKS := [        # Boden, Wand, Akzentwand, Sockel, Theke, Verkleidung, Platte
	["diele", "#d2ba8c", "#5c2430", "", "#5a2c30", "holz", "nuss"], ["stein", "#cfc6a8", "#56603a", "holz", "#56603a", "latten", "holz"], ["klinker", "#d9c49a", "#6b4630", "", "#6b4630", "holz", "holz"],
	["parkett", "#b9a27a", "#34485a", "holz", "#34485a", "holz", "marmor"], ["terrakotta", "#e0cb9c", "#8a4530", "", "#7a3e2c", "latten", "stein"], ["nuss", "#c8b088", "#3f4a3c", "holz", "#3f4a3c", "latten", "nuss"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, 0.4, Vector3(5.0, 5.0, 3.0))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var front := Color(k[4])
	RoomRestaurant.shell(L, {"floor": k[0], "wall": k[1], "accent": k[2], "base": k[3], "base_c": k[4], "base_h": 1.1, "ceil": "#b8a47e", "fat": 0.2})
	var c := L.counter({"len": Vector2(1.7, 2.6), "back": 0.37, "face": k[5], "front": front, "top": k[6], "aisle": 0.85, "till": "kasse_alt", "where": {"hinten": 2.0, "seite": 2.2, "schraeg": 1.0, "quer": 0.4}})
	if c != null:
		c.items([RoomRestaurant.goods("brotkorb", 2, 0.12)])
		c.items([{"key": "weinglas_rot", "z": 0.18}, {"key": "flasche_wein_weiss", "z": 0.0}, {"key": "weinglas_leer", "z": 0.15}, {"key": "windlicht", "z": 0.2}], 3)
		c.back([L.piece("weinregal", {"max": 3, "w": 2.0, "front": 0.0}), L.piece("gtafel_wein", {"at": 1.45, "max": 1, "w": 2.0})])
		c.lamps("lampe_schirm", 2, Color(1.0, 0.8, 0.55), 1.1, 4.2, {"tint": front})
	L.sign(title, front.darkened(0.35).lerp(accent, 0.1), Color(1.0, 0.9, 0.72), "holz", 2.0)
	var shelf := func(key: String, ware: int, o: Dictionary) -> Dictionary:
		var box := ShopModels.size_of(key)
		return L.mod(box.size.x + 0.02, box.size.z + 0.01, func(R: RoomLayout, l: float) -> void:
			R.m.put(key, Vector3(0, 0, 0.005 - box.position.z), 0.0, {"solid": true})
			if ware >= 0 and not R.stations.any(func(s: Dictionary) -> bool: return int(s["ware"]) == ware):
				R.station(ware, l, 0.6, 1.4, 0.2), {"h": box.end.y, "name": key + str(ware)}.merged(o))
	L.walls_with([shelf.call("weinregal", 0, {"must": true, "max": 2, "w": 2.0}), shelf.call("weinregal_rauten", 1, {"must": true, "max": 2, "w": 2.0}), shelf.call("weinregal", -1, {"max": 5, "w": 2.4, "run": Vector2i(1, 3), "must": true}), L.piece("feinkostregal", {"max": 1, "w": 1.0}),
		L.piece("fass", {"max": 2, "w": 0.7, "front": 0.0}), RoomRestaurant.wallbar(front, "barhocker_holz", Color(0, 0, 0, 0), "wein", {"w": 0.8})], {"gap": 0.08, "share": 1.0})
	RoomRestaurant.fill_floor(L, [RoomRestaurant.island({"table": "fass_tisch", "chair": "barhocker_holz", "dish": "wein", "high": true}, 2), L.piece("weinkisten", {"max": 1, "w": 0.6}) if ShopModels.size_of("weinkisten").size.x > 0.1 else RoomRestaurant.island({"table": "fass_tisch", "chair": "", "dish": "wein", "high": true}, 0)], 3)
	L.window([RoomRestaurant.sill(front, ["flasche_wein_rot", "flasche_wein_weiss", "weinglas_leer", "flasche_wein_rot", "pflanze_klein"])])
	RoomRestaurant.pictures(L, ["wandbild_berge", "gtafel_wein"], 4)
	L.lamps({"key": ["lampe_schirm", "lampe_korb", "lampe_birne"][v % 3], "n": 2, "more": 1, "each": 8.0, "color": Color(1.0, 0.82, 0.58), "energy": 1.3, "reach": 5.0, "opt": {"tint": front} if v % 3 == 0 else {}})
	return L.finish()
