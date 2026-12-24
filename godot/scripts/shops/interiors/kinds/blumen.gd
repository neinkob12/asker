class_name RoomBlumen
extends RefCounted
## Blumenladen (Auftrag 64, nach Grundriss seit Auftrag 67): Stufenregale voller Eimer, Tisch mit Topfpflanzen, Bindeplatz an der Theke, Borde mit Töpfen,
## Kränze, Hängepflanzen. Schwerpunkte je Laden: Schnittblumen, Topfpflanzen oder Binderei mit großem Arbeitstisch. Warenfächer: 0 Rose, 1 Strauß, 2 Topfpflanze.

@warning_ignore_start("integer_division")

const LOOKS := [        # Wand, Akzentwand, Boden, Bodenart, zweite Bodenfarbe, Theke, Front, Platte, Lampe
	["#c3cdb0", "#5c7350", "#80735f", "fliesen", "#8c7f6b", "holz", "#9eae8f", "holz", "lampe_korb"], ["#dfc3b6", "#9c5a5a", "#5f5a55", "schach", "#d5ccbc", "lack", "#e8dccd", "marmor", "lampe_kugel"],
	["#b9cbca", "#2f5552", "#8f6f4c", "dielen", "#7a5d3e", "latten", "#6c4c30", "nuss", "lampe_schirm"], ["#ddd6c4", "#3d4a3a", "#a59f94", "terrazzo", "#948e83", "holz", "#4c5a44", "stein", "lampe_korb"],
	["#cfc0d2", "#6b4a72", "#8d8379", "klein", "#7d7369", "kachel", "#b8a3bd", "holz", "lampe_kugel"], ["#e4d9b8", "#c08a2e", "#6e4f34", "dielen", "#5c4129", "holz", "#c9b27a", "dunkel", "lampe_schirm"],
	["#a9b8a4", "#263a33", "#b7ab98", "schach", "#4f6a58", "kachel", "#2f4a40", "marmor", "lampe_schirm"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.4, 0.55), Vector3(5.0, 5.4, 2.9))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[1])
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"ground2": Color(k[4]), "accent": lead, "sockel": ["holz", "", "", "kachel"][v % 4], "sockel_c": lead.lerp(Color(0.8, 0.8, 0.72), 0.3)})
	var c := L.counter({"len": Vector2(1.7, 2.7), "back": 0.36, "face": k[5], "front": Color(k[6]), "top": k[7], "where": {"hinten": 2.6, "seite": 2.0, "schraeg": 1.4, "quer": 1.0}})
	L.sign(title, lead.darkened(0.4).lerp(accent, 0.1), Color(0.97, 0.94, 0.84), "holz" if v % 3 != 1 else "blech")
	if c != null:
		c.items([{"draw": func(R: RoomLayout, _l: float) -> void:
			R.m.put("bindeplatz", Vector3(0, 0, 0.08), 0.1)
			R.m.put("bandrollen", Vector3(0, 0, -0.2), PI + 0.06), "w": 0.54}, {"key": "strauss_vase", "yaw": 0.5}, {"key": "papierabroller", "yaw": PI, "opt": {"scale": 0.8}}, {"key": "pflanze_klein"}])
		c.back([RetailProps.boards(L, ["topfreihe_%d" % (v % 3), "hausreihe_vasen"], 1.2, 0.46, {"max": 1, "must": true}), RetailProps.boards(L, ["hausreihe_vasen", "topfreihe_%d" % ((v + 1) % 3)], 1.2, 0.46, {"max": 1})])
		c.lamps(k[8], 2, Rooms.WARM, 1.0, 4.5, {"tint": lead} if k[8] == "lampe_schirm" else {})

	var stairs := func(ware: int, i: int) -> Dictionary:
		return L.mod(1.12, 0.78, func(R: RoomLayout, _l: float) -> void:
			_stairs(R, ware, i + v)
			R.station(ware, 1.1, 0.76, 0.9, 0.5)
			R.spot(0.76, 0.58)
			if i % 2 == 0 or ware == 2:
				R.m.put("wandbord", Vector3(0, 1.62, 0.004))
				R.m.put("topfreihe_%d" % ((i + v) % 3), Vector3(0, 1.62, 0.02), 0.0, {"shadow": false})
			else:
				for s: float in [-0.28, 0.28]:
					R.m.put("kranz_%d" % ((i + v + int(s > 0.0)) % 2), Vector3(s, 1.68, 0.004)), {"h": 2.0, "front": 0.7, "w": 3.0, "max": 1, "name": "stufen %d" % ware})
	var pots := func(i: int) -> Dictionary:
		return L.mod(1.64, 0.74, func(R: RoomLayout, _l: float) -> void:
			R.m.put("tisch_werk", Vector3(0, 0, 0.37), 0.0, {"solid": true})
			_pots(R, Vector3(0, 0.88, 0.37), 10)
			for q in 3:
				R.m.put(["tontoepfe", "erdsaecke", "tontoepfe"][(q + i) % 3], Vector3(-0.5 + q * 0.5, 0, 0.36), 0.2 * q, {"scale": 0.75})
			R.station(2, 1.5, 0.74, 1.2, 0.95)
			R.spot(0.74, 0.58), {"h": 1.4, "max": 1, "w": 2.4, "front": 0.8, "name": "topfpflanzen"})
	var shelf := L.piece("regal_holz" if v % 2 == 0 else "regal_metall", {"rack": [["hausreihe_koerbe"], ["topfreihe_0", "topfreihe_1"], ["topfreihe_2", "topfreihe_1"], ["hausreihe_vasen"], ["topfreihe_0", "hausreihe_vasen"]], "ware": 2, "look": 0.6, "max": 2, "w": 1.6})
	var buckets := L.mod(Vector2(0.7, 1.5), 0.62, func(R: RoomLayout, l: float) -> void:
		var n := int(l / 0.34)
		for q in n:
			R.m.put("blumeneimer_%d" % ((q * 3 + v + 1) % 10), Vector3((q - (n - 1) * 0.5) * 0.34, 0, 0.2 + 0.24 * (q % 2)), R.rng.randf_range(-0.6, 0.6) + PI, {"solid": true}), {"h": 0.7, "front": 0.5, "max": 3, "w": 2.0, "name": "eimer"})
	var buckets_of := func(ware: int) -> Dictionary:      # kleiner Laden: statt der Treppe eine Reihe Eimer
		return L.mod(0.72, 0.4, func(R: RoomLayout, _l: float) -> void:
			for s: float in [-0.18, 0.18]:
				R.m.put(("blumeneimer_%d" % int(1.0 + s * 5.0)) if ware == 0 else "blumeneimer_%d" % int(5.0 + s * 10.0), Vector3(s, 0, 0.2), PI, {"solid": true})
			R.station(ware, 0.7, 0.4, 0.7, 0.5)
			R.spot(0.4, 0.58), {"h": 0.7, "front": 0.7, "name": "eimer %d" % ware})
	RetailProps.one_of(L, [stairs.call(0, 0), buckets_of.call(0)])
	RetailProps.one_of(L, [stairs.call(1, 1), buckets_of.call(1)])
	RetailProps.one_of(L, [pots.call(0), shelf])
	var list: Array = [stairs.call(0, 2), stairs.call(1, 3), shelf, buckets,
		L.piece("pflanze_palme", {"max": 1, "front": 0.0}), L.piece("pflanze_gross", {"max": 1, "front": 0.0}), L.piece("pflanze_gummibaum", {"max": 2, "front": 0.0}),
		L.piece("tontoepfe", {"max": 1, "front": 0.3}), L.piece("erdsaecke", {"max": 1, "front": 0.3})]
	if v % 3 == 1:
		list.append(pots.call(1))
	L.walls_with(list, {"gap": 0.06, "share": 0.98})
	# Mitte: runder Tisch mit Sträußen, Eimerinsel oder Arbeitstisch
	var round_table := L.mod(0.74, 0.74, func(R: RoomLayout, _l: float) -> void:
		R.m.put(["tisch_rund", "tisch_klein", "tisch_rund"][v % 3], Vector3(0, 0, 0.37), 0.0, {"solid": true})
		for q in 5:
			var a := q * TAU / 5.0
			R.m.put("strauss_%d" % ((q + v) % 4) if q % 2 == 0 else "pflanze_klein", Vector3(cos(a) * 0.2, 0.75, 0.37 + sin(a) * 0.2), a, {"scale": 0.9})
		R.station(1, 0.7, 0.72, 1.1, 0.95)
		R.spot(0.74, 0.55), {"h": 1.2, "max": 1, "name": "strausstisch"})
	var isle := L.mod(1.1, 0.72, func(R: RoomLayout, _l: float) -> void:
		for q in 6:
			R.m.put("blumeneimer_%d" % ((q + v * 2) % 10), Vector3(-0.36 + (q % 3) * 0.36, 0, 0.19 + (q / 3) * 0.34), R.rng.randf() * TAU, {"solid": true})
		R.station(0, 1.0, 0.7, 0.7, 0.45)
		R.spot(0.72, 0.55), {"h": 0.7, "max": 1, "name": "eimerinsel"})
	L.islands([pots.call(2), isle, round_table] if v % 2 == 0 else [isle, round_table], {"n": clampi(int(L.area() / 8.0), 1, 3), "aisle": 0.8})
	L.window([L.mod(Vector2(0.7, 2.2), 0.5, func(R: RoomLayout, l: float) -> void:
		var n := int(l / 0.35)
		for q in n:
			R.m.put("blumeneimer_%d" % ((q * 2 + v) % 10) if q % 3 != 2 else "pflanze_klein", Vector3((q - (n - 1) * 0.5) * 0.35, 0, -0.2 - 0.09 * (q % 2)), R.rng.randf() * TAU, {"solid": q % 3 != 2}), {"h": 0.75})])
	L.hang([L.piece("kranz_0", {"at": 1.8, "max": 2, "scale": 1.15}), L.piece("kranz_1", {"at": 1.8, "max": 2, "scale": 1.15}), L.piece("kreide_blumen", {"at": 1.6, "max": 1}), L.piece("uhr_%d" % (v % 4), {"at": 2.2, "max": 1}),
		L.piece("bild_%d" % (v % 8), {"at": 1.75, "max": 1}), L.piece("bild_%d" % ((v + 4) % 8), {"at": 1.75, "max": 1})], 7, 0.2)
	for i in 3:
		var p := L.door + Vector2([-0.9, 0.9, 0.0][i], [-0.9, -1.0, -2.4][i])
		if Geometry2D.is_point_in_polygon(p, L.poly) and L._wall_gap(p) > 0.3:
			L.m.put("pflanze_haenge", Vector3(p.x, L.h, p.y), i * 2.0, {"scale": 0.7})
	L.lamps({"key": k[8], "n": 3, "more": 1, "each": 7.0, "energy": 1.0, "reach": 5.5, "opt": {"tint": lead} if k[8] == "lampe_schirm" else {}})
	return L.finish()


## Stufenregal mit vier Eimern je Stufe: vorn Rosen (Ware 0), fertige Sträuße (1) oder Topfpflanzen (2).
static func _stairs(R: RoomLayout, ware: int, off: int) -> void:
	R.m.put("blumentreppe", Vector3.ZERO, 0.0, {"solid": true})
	for s in 3:
		var p := RetailProps.mark("blumentreppe", "stufe%d" % s)
		for i in 4:
			var pick := (i / 2 + s * 3 + off * 5) % 11
			if ware == 0 and s == 2:
				pick = [0, 0, 1, 2][i]
			var name := "blumeneimer_%d" % pick if pick < 10 else "blumeneimer_gruen"
			if ware == 1 and s == 2:
				name = "strauss_%d" % ((i + off) % 4)
			R.m.put(name, p + Vector3(-0.41 + i * 0.273, 0, 0.055 if s == 0 else 0.0), R.rng.randf_range(-0.7, 0.7) + PI, {"scale": R.rng.randf_range(0.84, 0.94)})


## Topfpflanzen in zwei Reihen auf einer Platte (`at` = Mitte der Oberseite).
static func _pots(R: RoomLayout, at: Vector3, n: int) -> void:
	for i in n:
		var back := i % 2
		R.m.put("topf_%d" % (R.rng.randi() % 6), at + Vector3(-0.66 + (i / 2) * 0.32 + back * 0.08, 0, 0.15 - back * 0.3), R.rng.randf_range(-0.5, 0.5), {"scale": 0.95 if back == 0 else 1.15})
