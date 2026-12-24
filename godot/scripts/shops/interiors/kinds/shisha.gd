class_name RoomShisha
extends RefCounted
## Shisha-Bar (Auftrag 67, docs/laeden-innen.md): niedrige Sitzecken aus Diwan, Hockern und Teetablett um die Wasserpfeifen, Raumteiler, Laternen, gedämpftes farbiges Licht,
## hinten eine Bar. Sechs Farbwelten. Warenfächer auf der Theke: 0 Minztee, 1 Cola, 2 Nüsse.

const LOOKS := [        # Boden, Wand, Akzentwand, Sockel, Theke, Verkleidung, Polster, Pfeife, Licht
	["schach_gruen", "#6a4a38", "#2f5a58", "mosaik", "#4a2c1e", "holz", "#8a2f44", "#2f8f8a", "#ff9a5a"], ["terrazzo_dunkel", "#3a3450", "#5a2a54", "mosaik", "#2c2438", "latten", "#5a3a8a", "#c84f8a", "#b06aff"], ["nuss", "#7a5a3c", "#7a2a24", "holz", "#4a2a1c", "holz", "#a8402c", "#d8a03a", "#ffa04a"],
	["schwarz", "#2c4448", "#1c5a5c", "mosaik", "#1e3438", "lack", "#2a7a80", "#e0a03a", "#4ae0e0"], ["terrakotta", "#8a6440", "#3f5a34", "mosaik", "#5a3a22", "holz", "#5f7a34", "#c8503a", "#ffb85a"], ["schiefer", "#4a4a5c", "#2f3f6a", "", "#2a2e40", "latten", "#3a5a9a", "#c8c8e0", "#6a9aff"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, 0.45, Vector3(6.0, 8.0, 3.0))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var front := Color(k[4])
	var cloth := Color(k[6])
	var glow := Color(k[8])
	RoomRestaurant.shell(L, {"floor": k[0], "wall": k[1], "accent": k[2], "base": k[3], "base_c": "#" + Color(k[2]).lightened(0.15).to_html(false), "base_h": 1.1, "ceil": "#332a26", "fat": 0.3})
	var c := L.counter({"len": Vector2(2.0, 3.4), "back": 0.4, "face": k[5], "front": front, "top": "nuss" if v % 2 == 0 else "dunkel", "aisle": 0.88, "where": {"hinten": 0.6, "seite": 5.0}})
	if c != null:
		c.items([RoomRestaurant.goods("tablett_tee", 0, 0.08), RoomRestaurant.goods("flasche_limo_a", 1, 0.2), RoomRestaurant.goods("erdnuesse", 2, 0.2)])
		c.items([{"key": "wasserpfeife", "z": -0.04, "opt": {"tint": Color(k[7]), "scale": 0.8}}, {"key": "windlicht", "z": 0.2, "opt": {"tint": glow}}], 2)
		RoomKneipe.back_bar(L, c, "barregal", glow.lightened(0.25))
		RoomRestaurant.stools(L, c, "barhocker_polster", 4, cloth)
		c.lamps("lampe_laterne", 2, glow.lerp(Color(1, 0.8, 0.55), 0.5), 1.0, 4.2, {"tint": glow})
		RoomKit.lamp(root, c.spot_root(0.0, -0.33 - c.stand * 0.5, 1.6), glow, 0.8, 3.4)
	L.sign(title, front.darkened(0.3).lerp(accent, 0.1), glow.lightened(0.55), "blech", 2.2)
	var nook := func(two: bool) -> Dictionary:
		return L.mod(2.55 if two else 1.3, 1.95, func(R: RoomLayout, l: float) -> void:
			R.m.put("teppich", Vector3(0, RoomRestaurant.FLOOR_Y, 1.15), 0.0, {"shadow": false, "scale": Vector3(l / 1.7, 1, 1.3), "tint": RoomRestaurant.plush(cloth).lerp(Color(1, 1, 1), 0.6)})
			for i in (2 if two else 1):
				var x := (i - 0.5) * 1.24 if two else 0.0
				R.m.put("diwan", Vector3(x, 0, 0.01), 0.0, {"solid": true, "tint": RoomRestaurant.plush(cloth)})
				R.m.put("couchtisch", Vector3(x, 0, 1.2), 0.0, {"solid": true, "scale": Vector3(0.62, 0.95, 0.9)})
				var top := ShopModels.size_of("couchtisch").end.y * 0.95
				R.m.put("wasserpfeife", Vector3(x - 0.14, top, 1.17), 0.3 + i * 2.4, {"tint": Color(k[7])})
				R.m.put("tablett_tee", Vector3(x + 0.12, top, 1.2), 0.8 + i, {"scale": 0.75})
				R.m.put("pouf", Vector3(x + (0.18 if i == 0 else -0.18), 0, 1.75), 0.0, {"solid": true, "tint": RoomRestaurant.plush(Color(k[7]).lerp(cloth, 0.4))})
				R.seat(Vector3(x, 0, 0.5), 0.0), {"h": 1.0, "front": 0.3, "name": "diwan"})
	L.walls_with([(nook.call(true) as Dictionary).merged({"must": true, "max": 3, "w": 2.6}), (nook.call(false) as Dictionary).merged({"max": 3, "w": 1.6}), L.piece("raumteiler", {"max": 1, "w": 0.3, "front": 0.0}), L.piece("pflanze_palme", {"max": 2, "w": 0.9, "front": 0.0, "scale": 0.9}),
		L.piece("garderobe", {"at": 1.72, "max": 1, "w": 0.6}), L.mod(0.2, 0.06, func(R: RoomLayout, _l: float) -> void: R.m.put("leuchtstab", Vector3(0, 0.9, 0.003), 0.0, {"tint": glow}), {"y": 0.9, "h": 2.4, "max": 3, "w": 0.9, "front": 0.0, "name": "leuchtstab"})], {"gap": 0.14, "share": 0.95})
	RoomRestaurant.fill_floor(L, [RoomRestaurant.island({"table": "tisch_marmor", "chair": "stuhl_polster", "seat": cloth, "dish": "tee"}, 2)], clampi(int(L.area() / 14.0), 1, 4))
	L.window([RoomRestaurant.sill(front.lightened(0.1), ["teekanne", "windlicht", "pflanze_klein", "windlicht"])])
	RoomRestaurant.pictures(L, ["gtafel_shisha", "wandbild_nacht"], 5, false)
	L.lamps({"key": "lampe_laterne", "n": 3, "more": 2, "each": 9.0, "color": glow.lerp(Color(1.0, 0.8, 0.58), 0.55), "energy": 1.2, "reach": 5.2, "opt": {"tint": glow}})
	return L.finish()
