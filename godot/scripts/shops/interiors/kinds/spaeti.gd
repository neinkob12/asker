class_name RoomSpaeti
extends RefCounted
## Späti (Auftrag 64): eng, bunt, lange offen. Getränkekühlschränke, hohe Regale mit Chips und Dosen, hinter der Theke Flaschen und Tabak, Leuchtschrift und Lichterketten
## (nach Grundriss seit Auftrag 67). Warenfächer: Kühlschränke 0 und 1, Chips 2, Drehzeug 3 und Feuerzeuge 4 auf der Theke.


## Lichterkette zwischen zwei Haken: durchhängendes Kabel, bunte Birnen daran.
static func _lights(b: RoomBatch, from: Vector3, to: Vector3, sag: float, n: int, shift: int) -> void:
	var cols := [Color("#ff5a3c"), Color("#ffc23c"), Color("#46c46a"), Color("#4a9cff"), Color("#e05ad0")]
	var last := from
	for i in range(1, n + 1):
		var t := float(i) / float(n)
		var p := from.lerp(to, t) - Vector3(0, sin(t * PI) * sag, 0)
		b.rod(last, p, 0.004, 0.004, Color(0.06, 0.07, 0.06), 4)
		if i < n:
			b.cyl(0.011, 0.011, 0.03, p - Vector3(0, 0.03, 0), Color(0.08, 0.08, 0.08), 0.0, 6)
			b.sphere(0.022, p - Vector3(0, 0.045, 0), cols[(i + shift) % 5], Vector3(1, 1.25, 1), 1.5, 7, 5)
		last = p
	for e: Vector3 in [from, to]:
		b.cyl(0.012, 0.012, 0.03, e - Vector3(0, 0.012, 0), Color(0.5, 0.5, 0.48), 0.0, 6)


const LOOKS := [["#5a2a4a", "#8d7a86", "schiefer"], ["#234c5c", "#7d948f", "stein"], ["#6b3a1c", "#a98a66", "klinker"], ["#3a5a34", "#98a07e", "schach"], ["#2c3a5e", "#8a8fa3", "zement"], ["#7a2f2a", "#b0927a", "fliese"]]      # Leitfarbe, Wand, Boden


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, _accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, 0.62, Vector3(3.8, 4.6, 2.8))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[0])
	RoomRestaurant.shell(L, {"floor": k[2], "wall": k[1], "base": ["fliese", "metro", "holz"][v % 3], "base_c": k[0], "base_h": 1.2, "ceil": "#6f6a60", "fat": 0.6})
	var bar: Array = [["reihe_schnaps", "reihe_schnaps_b"], ["reihe_schnaps_b", "reihe_wein"], ["reihe_wein", "reihe_wein_b"], ["reihe_mate", "reihe_limo"], ["reihe_wasser", "reihe_saft"]]
	var c := L.counter({"len": Vector2(1.4, 2.0), "back": 0.38, "face": ["lack", "latten", "holz"][v % 3], "front": lead.lightened(0.12), "top": ["nuss", "dunkel", "holz"][v % 3], "queue": 0.9, "where": {"hinten": 2.0, "seite": 2.6, "schraeg": 1.0, "quer": 1.0}})
	if c != null:
		c.items([RoomRestaurant.goods("riegel_reihe", 3, 0.12), RoomRestaurant.goods("feuerzeug_box", 4, 0.15), {"key": "winkekatze", "z": -0.05}, {"key": "los_spender", "z": 0.12}, {"key": "kaffeeautomat", "z": -0.05}, {"key": "erdnuesse", "z": 0.15}, {"key": "trinkgeldglas", "z": 0.2}], 6)
		c.back([L.mod(1.02, 0.36, func(R: RoomLayout, _l: float) -> void:
			R.m.put("tabakregal", Vector3(0, 1.0, 0.004))
			for q in 2:
				R.m.put("kiste_bier" if q == 0 else "kiste_mate", Vector3(-0.24 + q * 0.46, 0, 0.19), R.rng.randf_range(-0.05, 0.05), {"solid": true})
			R.m.put("kiste_bier", Vector3(-0.23, 0.2262, 0.19), 0.06), {"must": true, "max": 1, "mid": true, "h": 2.1, "name": "tabak"}), L.piece("regal_holz", {"rows": bar, "max": 2})])
		c.lamps("lampe_birne", 1, Color(1.0, 0.68, 0.36), 1.0, 3.6)
		L.m.push(c.xf.origin, c.yaw)                               # Aufkleber wild auf der Thekenfront
		var n := int(c.length / 0.4)
		for i in n:
			var at := Vector3(-c.length * 0.5 + (i + 0.5) * c.length / n + rng.randf_range(-0.08, 0.08), rng.randf_range(0.42, 0.78), ShopModels.size_of("theke_" + String(["lack", "latten", "holz"][v % 3])).end.z + 0.003)
			var roll := rng.randf_range(-0.5, 0.5)
			if v % 3 != 2:                                          # die Holztheke hat vertiefte Felder, darauf hinge ein Aufkleber in der Luft
				L.m.put("aufkleber_%d" % [0, 2, 3, 4, 5][(i + v) % 5], at, 0.0, {"roll": roll, "shadow": false, "scale": 1.5})
		L.m.pop()
	L.sign(title, lead.darkened(0.3), Color(1.0, 0.84, 0.5), "blech", 2.0)
	var fridge := func(i: int) -> Dictionary: return L.piece("kuehlschrank_getraenke" if (i + v) % 2 == 0 else "kuehlschrank_getraenke_b", {"must": true, "ware": i, "look": 0.6, "sh": 1.5, "run": Vector2i(1, 2), "max": 2, "w": 2.0, "front": 0.45, "name": "kuehlschrank"})
	var chips: Array = [["reihe_chips", "reihe_chips_b", "reihe_brot"], ["reihe_keks", "reihe_packungen", "riegel_reihe"], ["reihe_brot", "reihe_keks", "reihe_muesli"]]
	var tins: Array = [["reihe_dosen_b", "reihe_dosen", "reihe_dosen_c"], ["reihe_packungen", "reihe_suppe"], ["reihe_konserven", "reihe_konserven_b", "reihe_glaeser"]]
	var one := L.area() < 17.0                                    # winziger Laden: ein Kühlschrank, oben Bier, unten Mate
	if one:
		fridge = func(_i: int) -> Dictionary: return L.piece("kuehlschrank_getraenke", {"must": true, "max": 2, "w": 2.0, "front": 0.45, "look": 0.6, "name": "kuehlschrank", "more": func(R: RoomLayout, l: float) -> void:
			R.station(0, l * 0.94, 0.7, 0.75, 1.4)
			R.station(1, l * 0.94, 0.7, 0.75, 0.6)})
	L.walls_with([fridge.call(0)] + ([] if one else [fridge.call(1)]) + [L.piece("gondel_hoch", {"rows": chips, "must": true, "max": 2, "ware": 2, "look": 0.6, "front": 0.6, "w": 2.0, "name": "chips"}), L.piece("gondel_hoch", {"rows": tins, "max": 2, "look": 0.6, "w": 2.2, "front": 0.6, "name": "dosen"}),
		L.piece("lotto_aufsteller", {"max": 1, "w": 1.0}), L.piece("leergut", {"max": 1, "w": 1.2}), L.piece("kuehltruhe", {"max": 1, "w": 1.4}), L.piece("suesswarenstaender", {"max": 1, "w": 1.0}), L.piece("kiste_bier", {"max": 2, "w": 0.6}), L.piece("spielautomat", {"max": 1, "w": 0.6}),
		L.piece("regal_holz", {"rows": bar, "max": 1, "w": 1.0})], {"gap": 0.05, "share": 0.97})
	# Leuchtschrift, Lichterketten, Zettel
	var neon: Color = [Color(1.0, 0.16, 0.36), Color(0.2, 0.9, 1.0), Color(1.0, 0.62, 0.1)][v % 3]
	L.hang([L.mod(1.0, 0.06, func(R: RoomLayout, _l: float) -> void:
		var at := Vector3(0, 2.4, 0.03)
		R.b.box(Vector3(0.98, 0.38, 0.04), at - Vector3(0, 0, 0.005), Color(0.05, 0.04, 0.05))
		for s: float in [-1.0, 1.0]:
			R.b.box(Vector3(0.88, 0.014, 0.014), at + Vector3(0, s * 0.145, 0.023), neon, 2.2, false)
			R.b.box(Vector3(0.014, 0.304, 0.014), at + Vector3(s * 0.44, 0, 0.023), neon, 2.2, false)
		R.text("OFFEN", at + Vector3(0, 0, 0.021), 0.0046, neon.lightened(0.6), 54)
		RoomKit.lamp(R.root, R.m.at() * Vector3(0, 2.2, 0.7), neon, 0.75, 2.8), {"y": 2.2, "h": 2.6, "max": 1, "name": "leuchtschrift"})], 1, 0.0)
	L.hang([L.piece("uhr_%d" % (v % 4), {"at": 2.25, "max": 1}), L.piece("zettel_%d" % (v % 8), {"at": 1.7, "max": 1, "roll": 0.05}), L.piece("zettel_%d" % ((v + 3) % 8), {"at": 1.6, "max": 1, "roll": -0.04}), L.piece("plakat_08", {"at": 1.8, "max": 1}), L.piece("plakat_%02d" % ((v * 5 + 1) % 12), {"at": 1.8, "max": 1})], 4)
	for z: float in [-L.d * 0.18, L.d * 0.22]:
		for q in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([Vector2(-L.w, z), Vector2(L.w, z)]), L.poly):
			var a: Vector2 = q[0]
			var e: Vector2 = q[q.size() - 1]
			if a.x > e.x:
				a = q[q.size() - 1]
				e = q[0]
			if e.x - a.x > 1.5:
				_lights(L.b, Vector3(a.x + 0.01, L.h - 0.16, z), Vector3(e.x - 0.01, L.h - 0.16, z + 0.02), 0.16, 15, rng.randi() % 5)
	RoomSupermarkt.tubes(L, Color(0.95, 0.9, 0.76), 0.85, 3.4)
	return L.finish()
