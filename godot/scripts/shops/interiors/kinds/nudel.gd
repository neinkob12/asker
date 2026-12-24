class_name RoomNudel
extends RefCounted
## Nudelbar, Suppenküche, Sushi (Auftrag 64, nach Grundriss seit Auftrag 67): Wokflammen oder Sushi-Theke hinter einem Tresen mit Hockern, Laternen, Schalen,
## Winkekatze. Der Name bestimmt Küche und Einrichtung: Sushi hell und ruhig, Ramen dunkel mit rotem Papier, Korea mit Grilltischen.
## Warenfächer: Nudelsuppe, gebratene Nudeln, Frühlingsrollen (Tresen), Grüner Tee (Kanne auf dem Tresen).

const LOOKS := [        # Boden, Wand, Akzentwand, Täfelung, Theke, Verkleidung, Platte, Stoff, Papier der Laternen
	["nuss", "#c9a672", "#8c2f24", "#4c3022", "#6b4228", "latten", "holz", "#a03a2a", "#d92c1a"], ["eiche", "#dfd8c6", "", "", "#b08a5c", "latten", "holz", "#5c7a86", "#eadbb0"],
	["schiefer", "#3f6a5c", "", "#2c3a34", "#3a2c24", "latten", "nuss", "#4f8a74", "#e6a23a"], ["terrazzo_dunkel", "#b98a68", "#2c3338", "#2c3338", "#33383c", "lack", "dunkel", "#c05a3a", "#d92c1a"],
	["diele", "#d8c49a", "#355a6b", "#7a5232", "#355a6b", "holz", "nuss", "#4a7a90", "#d92c1a"], ["stein", "#c7c0a8", "#6b7f4a", "", "#7a5a3c", "latten", "stein", "#7f9356", "#e9dfc2"],
	["schwarz", "#8a3428", "", "#2a1c18", "#2a1c18", "holz", "dunkel", "#b0402e", "#e0b04a"], ["parkett", "#cfb7a0", "#5f3f4e", "#5a3a2c", "#5a3a2c", "latten", "holz", "#8a5468", "#e07a5a"]]


static func style_of(title: String) -> String:
	var t := title.to_lower()
	return "sushi" if t.contains("sushi") else ("korea" if t.contains("korea") else "wok")


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.4, 0.55), Vector3(6.5, 7.5, 3.0))
	var v := L.style
	var kind := style_of(title)
	var k: Array = LOOKS[v % LOOKS.size()]
	var front := Color(k[4])
	var cloth := Color(k[7])
	var paper := Color(k[8])
	var look := {"floor": k[0], "wall": k[1], "base": "holz" if k[3] != "" else "", "base_c": k[3] if k[3] != "" else "#7a5236", "base_h": [1.1, 1.0, 1.35][v % 3], "ceil": ["#5a4638", "#d8ccb0", "#3c342e", "#8a7658"][v % 4], "fat": 0.35}
	if k[2] != "":
		look["accent"] = k[2]
	RoomRestaurant.shell(L, look)
	var c := L.counter({"len": Vector2(2.4, 4.6), "back": 0.83, "face": k[5], "front": front, "top": k[6], "leg": v % 3 == 0, "where": {"hinten": 2.4, "seite": 2.6, "schraeg": 0.8, "quer": 1.2},
		"cases": [{"keys": ["vitrine_kuehl"], "w": 1.0, "end": "vitrine_seite", "opt": {"tint": front}, "draw": func(R: RoomLayout, cx: float, _key: String) -> void:
			for i in 3:
				R.m.put("teller_sushi", Vector3(cx - 0.3 + 0.3 * i, 0.863, 0.1), 0.0, {"scale": 0.9, "shadow": false})}] if kind == "sushi" else []})
	RoomImbiss.line(L, c, {"sushi": ["dampf", "brett", "spuele"], "korea": ["wok", "platte", "dampf", "spuele"]}.get(kind, ["wok", "dampf", "spuele", "friteuse"]))
	if c != null:
		c.items([{"key": "winkekatze", "z": -0.05}, RoomRestaurant.goods("nudelschale", 0, 0.15), RoomRestaurant.goods("teller_nudeln" if kind != "sushi" else "teller_sushi", 1, 0.12), RoomRestaurant.goods("dampfkoerbe", 2, 0.1, {"scale": 0.8}),
			RoomRestaurant.goods("teekanne", 3, 0.12)])
		c.items([{"key": "sojaflasche", "z": 0.15}, {"key": "staebchen", "z": 0.15}, {"key": "nudelschale", "z": 0.18}, {"key": "sojaflasche", "z": 0.12}], 3)
		if c.length > 2.7:
			L.m.push(c.xf.origin, c.yaw)
			L.m.put("tafel_nudel", Vector3(0, L.h - 0.62, -0.4), 0.0, {"tilt": 0.08})
			L.m.pop()
	L.sign(title, front.darkened(0.45).lerp(accent, 0.15), Color(0.98, 0.92, 0.76), "holz", 2.0)
	if c != null:
		c.back([L.mod(1.2, 0.25, func(R: RoomLayout, _l: float) -> void:
			R.m.put("wandbord_dunkel", Vector3(0, 1.62, 0.003))
			R.m.put("schalen_stapel", Vector3(-0.3, 1.62, 0.12), 0.3)
			R.m.put("sojaflasche", Vector3(-0.05, 1.62, 0.12))
			R.m.put("sojaflasche", Vector3(0.05, 1.62, 0.13), 0.3)
			R.m.put("teekanne", Vector3(0.33, 1.62, 0.12), -0.3)
			R.m.put("nudelsieb", Vector3(-0.1, 1.5, 0.005)), {"y": 1.0, "h": 1.95, "max": 2, "name": "bord"})] + ([] if c.length > 2.7 else [L.piece("tafel_nudel", {"at": 1.7, "max": 1, "w": 2.0})]))
		RoomRestaurant.stools(L, c, "barhocker_holz" if v % 3 != 1 else "barhocker_polster", 6, cloth if v % 3 == 1 else Color(0, 0, 0, 0))
		c.lamps(["lampe_laterne", "lampe_schiene", "lampe_kugel"][v % 3] if kind != "sushi" else "lampe_kugel", 2, Color(1.0, 0.8, 0.55), 1.2, 4.6, {"tint": paper} if v % 3 == 0 and kind != "sushi" else {})
	var chair: String = ["hocker", "stuhl_holz", "stuhl_polster", "hocker"][(v + v / 4) % 4]
	var small := {"table": ["tisch_schmal", "tisch_klein", "tisch_wirt"][v % 3], "chair": chair, "dish": "asia"}
	var big := {"table": "tisch_holz" if v % 2 == 0 else "tisch_lang", "chair": chair, "dish": "asia"}
	if chair == "stuhl_polster":
		small["seat"] = cloth
		big["seat"] = cloth
	if small["table"] == "tisch_schmal":
		small["top"] = [Color("#8a5a34"), Color("#4a3226"), Color("#c39a68")][v / 3 % 3]
	L.walls_with([RoomRestaurant.at_wall(big if L.area() > 38.0 else small, {"must": true, "max": 3, "w": 2.6}), RoomRestaurant.at_wall(small, {"max": 3, "w": 1.6}),
		RoomRestaurant.booth(["nischenbank", "bank_eckig", "nischenbank_kurz"][v % 3], cloth, small, {"must": v % 2 == 1 and minf(L.w, L.d) > 4.4, "max": 4, "w": 2.6}),
		L.piece("aquarium", {"max": 1, "w": 1.6 if v % 2 == 0 else 0.0, "front": 0.5, "more": func(R: RoomLayout, _l: float) -> void: RoomKit.lamp(R.root, R.m.at() * Vector3(0, 1.1, 0.75), Color(0.45, 0.85, 1.0), 0.5, 2.0)}),
		L.piece("raumteiler", {"max": 1, "w": 0.7, "front": 0.0}), L.piece("pflanze_palme", {"max": 1, "w": 0.7, "front": 0.0, "scale": 0.9}), L.piece("pflanze_bogenhanf", {"max": 2, "w": 0.9, "front": 0.0}),
		RoomRestaurant.wallbar(front, "barhocker_holz", Color(0, 0, 0, 0), "asia", {"w": 1.0}), L.piece("garderobe", {"at": 1.72, "max": 1, "w": 0.4})], {"gap": 0.12, "share": 0.95})
	RoomRestaurant.fill_floor(L, [RoomRestaurant.island(small, 2, {"w": 1.6}), RoomRestaurant.island(big, 4, {"w": 1.2 if L.area() > 36.0 else 0.2})], clampi(int(L.area() / 9.0), 1, 5))
	L.window([RoomRestaurant.windowbar(front, "barhocker_holz", Color(0, 0, 0, 0), "asia") if v % 4 == 2 else RoomRestaurant.sill(front, ["pflanze_klein", "teekanne", "winkekatze", "sojaflasche", "pflanze_kaktus", "schalen_stapel"])])
	RoomRestaurant.pictures(L, [["wandbild_bambus", "wandbild_wellen"], ["wandbild_wellen", "wandbild_berge"], ["wandbild_bambus"], ["wandbild_berge", "wandbild_bambus"]][v % 4], 6)
	# Laternen hängen in Gruppen, nur drei davon leuchten wirklich
	var hell := kind == "sushi" or v % 4 == 1
	L.lamps({"key": "lampe_kugel" if hell and v % 2 == 1 else "lampe_laterne", "n": 3, "more": 4, "each": 5.0, "color": Color(1.0, 0.86, 0.68) if hell else Color(1.0, 0.74, 0.5), "energy": 1.6, "reach": 5.6,
		"opt": {} if hell and v % 2 == 1 else {"tint": paper}})
	return L.finish()
