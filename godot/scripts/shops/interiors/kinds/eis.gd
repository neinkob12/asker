class_name RoomEis
extends RefCounted
## Eisdiele (Auftrag 67, docs/laeden-innen.md): Eistheken mit Wannen als vorderer Teil der Theke, Waffeltürme, Softeis und Espressomaschine dahinter, kleine Marmortische
## und Bänke. Acht Farbwelten: Pistazie, Erdbeere, Zitrone, Himmelblau, Schokolade, Minze, Vanille, Lavendel. Warenfächer: 0 Waffel, 1 Eisbecher, 2 Espresso.

@warning_ignore_start("integer_division")

const LOOKS := [        # Boden, Wand, Akzentwand, Sockel, Sockelfarbe, Theke, Verkleidung, Platte, Polster, Stuhl, Lampe
	["schach_gruen", "#e0dcc0", "#9dbd8a", "metro", "#a9c49a", "#8fb07c", "kachel", "marmor", "#8fb07c", "stuhl_kaffeehaus", "lampe_kugel"], ["terrazzo", "#efd3c8", "#d98a8c", "", "", "#d07f84", "lack", "marmor", "#c9666e", "stuhl_polster", "lampe_schirm"],
	["fliese", "#f0dfa6", "#e0b24a", "", "", "#d9a83e", "latten", "holz", "#4f8f9a", "stuhl_bistro", "lampe_korb"], ["schach", "#cfdfe2", "#6fa6b8", "holz", "#7fb2c0", "#6fa6b8", "holz", "marmor", "#c9584e", "stuhl_schale", "lampe_kugel"],
	["parkett", "#e2ccaa", "#6b4030", "holz", "#6b4030", "#6b4030", "holz", "nuss", "#b5654a", "stuhl_kaffeehaus", "lampe_birne"], ["sechs", "#cfe3d6", "#3f8a78", "mosaik", "#5fa892", "#4f9a86", "latten", "stein", "#e08a6a", "stuhl_polster", "lampe_korb"],
	["terrakotta", "#f0e2c0", "#c8683f", "", "", "#d8b878", "holz", "marmor", "#c8683f", "stuhl_holz", "lampe_schirm"], ["terrazzo", "#ddd2e0", "#8f7aa8", "metro", "#cfc0d8", "#8f7aa8", "kachel", "marmor", "#8f7aa8", "stuhl_bistro", "lampe_kugel"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.25, 0.4), Vector3(5.0, 6.0, 3.0))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var front := Color(k[5])
	var cloth := Color(k[8])
	RoomRestaurant.shell(L, {"floor": k[0], "wall": k[1], "accent": k[2], "base": k[3], "base_c": k[4] if k[4] != "" else "#c8b89a", "base_h": [1.1, 1.3][v % 2], "ceil": Color(k[1]).lerp(Color("#efe6d2"), 0.5), "trim": "#" + front.darkened(0.35).to_html(false), "fat": 0.2})
	var c := L.counter({"len": Vector2(2.6, 4.4), "back": 0.7 if minf(L.w, L.d) > 3.9 else 0.36, "face": k[6], "front": front, "top": k[7], "aisle": 0.85, "where": {"hinten": 2.0, "seite": 2.6, "schraeg": 1.0, "quer": 0.6},
		"cases": [{"keys": ["eistheke"], "w": 1.2, "opt": {"tint": front}, "draw": func(R: RoomLayout, cx: float, _key: String) -> void:
			R.m.put("streusel", Vector3(cx, 1.283, -0.2), 0.0, {"shadow": false})}]})
	if c != null and c.cases.is_empty():
		L.problems.append("keine Eistheke")
	if c != null:
		c.items([RoomRestaurant.goods("waffelturm", 0, 0.1), RoomRestaurant.goods("eisbecher", 1, 0.15), RoomRestaurant.goods("cafe_tasse", 2, 0.18)])
		c.items([{"key": "eisbecher_b", "z": 0.12}, {"key": "servietten", "z": 0.2}, {"key": "keksglas", "z": -0.05}], 2)
		var deep := c.back_depth > 0.6
		c.back([L.mod(1.4, 0.7 if deep else 0.36, func(R: RoomLayout, _l: float) -> void:
				var z := 0.35 if deep else 0.18
				R.b.box(Vector3(1.38, 0.86, z * 2.0 - 0.02), Vector3(0, 0.43, z), front.darkened(0.1))
				R.b.box(Vector3(1.4, 0.04, z * 2.0), Vector3(0, 0.88, z), Color("#e6dfd0"))
				R.b.solid(Vector3(1.4, 0.9, z * 2.0), Vector3(0, 0.45, z))
				if deep:
					R.m.put("softeis", Vector3(-0.38, 0.9, 0.35))
					R.m.put("siebtraeger", Vector3(0.3, 0.9, 0.33), 0.0, {"scale": 0.92})
				else:
					R.m.put("waffelturm", Vector3(-0.4, 0.9, 0.18))
					R.m.put("glaeserreihe", Vector3(0.2, 0.9, 0.16)), {"must": true, "max": 1, "h": 1.7, "front": 0.0, "name": "geraete"}),
			L.piece("gtafel_eis", {"at": 1.45, "max": 1, "w": 3.0, "must": true}), L.piece("gtafel_eis_b", {"at": 1.45, "max": 1, "w": 2.0}),
			L.mod(1.0, 0.25, func(R: RoomLayout, _l: float) -> void:
				for y: float in [1.3, 1.7]:
					R.m.put("wandbord", Vector3(0, y, 0.003))
					for i in 3:
						R.m.put(["eisbecher", "waffelturm", "eisbecher_b"][(i + int(y > 1.5)) % 3], Vector3((i - 1) * 0.3, y, 0.13), i * 0.8, {"scale": 0.8}), {"y": 1.2, "h": 2.1, "max": 2, "w": 1.0, "name": "bord"})])
		c.lamps(k[10], 2, Color(1.0, 0.86, 0.68), 1.1, 4.4, {"tint": front} if k[10] == "lampe_schirm" else {})
	L.sign(title, front.darkened(0.45).lerp(accent, 0.1), Color(1.0, 0.95, 0.85), "blech" if v % 2 == 0 else "holz", 2.0)
	var small := {"table": ["tisch_marmor", "tisch_rund", "tisch_schmal"][v % 3], "chair": k[9], "dish": "eis"}
	if k[9] in ["stuhl_polster", "stuhl_schale"]:
		small["seat"] = cloth
	if small["table"] == "tisch_schmal":
		small["top"] = front.lightened(0.35)
	L.walls_with([RoomRestaurant.booth(["nischenbank", "nischenbank_kurz", "bank_eckig"][(v / 3) % 3], cloth, small, {"max": 3, "w": 2.4, "must": L.area() > 24.0}), RoomRestaurant.at_wall(small, {"max": 3, "w": 2.0}),
		L.mod(0.6, 0.55, func(R: RoomLayout, _l: float) -> void: R.m.put("eistuete_gross", Vector3(0, 0, 0.28), 0.0, {"solid": true}), {"must": true, "max": 1, "h": 1.6, "front": 0.2, "near": L.door, "name": "eistuete"}),
		RoomRestaurant.wallbar(front, "barhocker_holz", Color(0, 0, 0, 0), "eis", {"w": 1.4}), L.piece("kuehltruhe", {"max": 1, "w": 0.7}),
		L.mod(1.62, 0.33, func(R: RoomLayout, _l: float) -> void: R.m.put("bank_lang", Vector3(0, 0, 0.17), 0.0, {"solid": true}), {"max": 2, "w": 2.2 if L.area() < 22.0 else 0.2, "h": 0.6, "front": 0.45, "name": "wartebank"}), L.piece("pflanze_palme", {"max": 1, "w": 0.7, "front": 0.0, "scale": 0.8}), L.piece("pflanze_gummibaum", {"max": 1, "w": 0.6, "front": 0.0})], {"gap": 0.12, "share": 0.9})
	RoomRestaurant.fill_floor(L, [RoomRestaurant.island(small, 2), RoomRestaurant.island(small, 3, {"w": 0.7})], clampi(int(L.area() / 9.0), 1, 4))
	L.window([RoomRestaurant.sill(front, ["eisbecher", "waffelturm", "pflanze_klein", "eisbecher_b"])])
	RoomRestaurant.pictures(L, [["wandbild_zitronen", "neon_eis"], ["wandbild_wellen", "neon_eis"], ["neon_herz", "wandbild_fluss"], ["gtafel_eis_b", "wandbild_formen"]][v % 4], 5)
	L.lamps({"key": k[10], "n": 2, "more": 2, "each": 7.0, "color": Color(1.0, 0.88, 0.7), "energy": 1.35, "reach": 5.2, "opt": {"tint": front} if k[10] == "lampe_schirm" else {}})
	return L.finish()
