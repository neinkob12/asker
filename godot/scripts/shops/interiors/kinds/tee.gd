class_name RoomTee
extends RefCounted
## Teeladen (Auftrag 67, docs/laeden-innen.md): Wände aus Teedosen und Schubladen, Waage und Probiertassen auf der Theke, kleine Teeecke mit Polsterstühlen. Sechs Farbwelten.
## Warenfächer: 0 Schwarztee-Becher, 1 Kandiszucker, 2 Kekse.

const LOOKS := [        # Boden, Wand, Akzentwand, Sockel, Theke, Verkleidung, Platte, Polster
	["diele", "#d9c69a", "#35594a", "holz", "#35594a", "holz", "nuss", "#5f8f74"], ["sechs", "#d6dcc6", "#3f7280", "", "#3f7280", "latten", "holz", "#c98a4a"], ["parkett", "#dcc090", "#7a3a30", "holz", "#7a3a30", "holz", "marmor", "#a8483a"],
	["stein", "#cfc9ac", "#6b6a3a", "", "#6b6a3a", "latten", "stein", "#8f8a4a"], ["schach_gruen", "#e2d4ac", "", "holz", "#4a6a50", "kachel", "marmor", "#5f8a60"], ["eiche", "#ded0c0", "#5a4668", "", "#5a4668", "holz", "holz", "#8a6a9a"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, 0.3, Vector3(4.5, 6.0, 3.0))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var front := Color(k[4])
	RoomRestaurant.shell(L, {"floor": k[0], "wall": k[1], "accent": k[2] if k[2] != "" else k[1], "base": k[3], "base_c": k[4], "base_h": 1.0, "ceil": "#d8caa6", "fat": 0.15})
	var c := L.counter({"len": Vector2(1.7, 2.6), "back": 0.37, "face": k[5], "front": front, "top": k[6], "aisle": 0.82, "till": "kasse_alt", "where": {"hinten": 2.4, "seite": 2.4, "schraeg": 0.6, "quer": 0.4}})
	if c != null:
		c.items([RoomRestaurant.goods("cafe_tasse", 0, 0.18), RoomRestaurant.goods("keksglas", 2, 0.1)])
		c.items([{"key": "teewaage", "z": 0.0}, {"key": "teekanne", "z": 0.1}, {"key": "windlicht", "z": 0.2}], 3)
		c.back([L.piece("teeregal", {"must": true, "max": 3, "w": 3.0, "front": 0.0}), L.piece("gtafel_tee", {"at": 1.45, "max": 1, "w": 1.0})])
		c.lamps(["lampe_schirm", "lampe_laterne"][v % 2], 2, Color(1.0, 0.82, 0.58), 1.1, 4.2, {"tint": front if v % 2 == 0 else Color("#d9a03a")})
	L.sign(title, front.darkened(0.35).lerp(accent, 0.1), Color(1.0, 0.92, 0.74), "holz", 2.0)
	var small := {"table": "tisch_marmor", "chair": "stuhl_polster", "seat": Color(k[7]), "dish": "tee"}
	L.walls_with([L.mod(1.06, 0.38, func(R: RoomLayout, l: float) -> void:
			R.m.put("teeregal", Vector3(0, 0, 0.005 - ShopModels.size_of("teeregal").position.z), 0.0, {"solid": true})
			R.station(1, l, 0.6, 1.3, 0.2), {"must": true, "max": 1, "h": 2.2, "name": "kandis"}), L.piece("teeregal", {"max": 3, "w": 2.4, "run": Vector2i(1, 2)}),
		RoomRestaurant.booth("nischenbank_kurz", Color(k[7]), small, {"max": 1, "w": 1.6}), RoomRestaurant.at_wall(small, {"max": 2, "w": 1.8, "must": true}),
		L.mod(1.0, 0.25, func(R: RoomLayout, _l: float) -> void:
			for y: float in [1.15, 1.5, 1.85]:
				R.m.put("wandbord", Vector3(0, y, 0.003))
				if y == 1.5:
					for i in 3:
						R.m.put("teekanne", Vector3((i - 1) * 0.31, y, 0.13), 0.5 + i)
				else:
					R.m.put("teedosen", Vector3(0, y, 0.12)), {"y": 1.05, "h": 2.15, "max": 2, "w": 1.6, "front": 0.3, "name": "dosenbord"}),
		L.piece("raumteiler", {"max": 1, "w": 0.6, "front": 0.0}), L.piece("pflanze_bogenhanf", {"max": 2, "w": 0.8, "front": 0.0})], {"gap": 0.1, "share": 0.95})
	RoomRestaurant.fill_floor(L, [RoomRestaurant.island(small, 2)], 1)
	L.window([RoomRestaurant.sill(front, ["teekanne", "pflanze_klein", "keksglas", "teekanne"])])
	RoomRestaurant.pictures(L, ["wandbild_bambus", "wandbild_wellen"], 4)
	L.lamps({"key": ["lampe_laterne", "lampe_korb", "lampe_schirm"][v % 3], "n": 2, "more": 1, "each": 8.0, "color": Color(1.0, 0.84, 0.6), "energy": 1.3, "reach": 5.0, "opt": {"tint": [Color("#d9a03a"), Color(1, 1, 1), front][v % 3]} if v % 3 != 1 else {}})
	return L.finish()
