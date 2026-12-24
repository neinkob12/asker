class_name RoomDrogerie
extends RefCounted
## Drogerie und Parfümerie (Auftrag 64, nach Grundriss seit Auftrag 67): Abteilungen in hohen Regalen mit Kopfschild, doppelseitige Regale in der Mitte,
## Düfte und Schminktisch, Laufband an der Kasse. Die Parfümerie zeigt vor allem Düfte und Schminktische, der dritte Laden setzt auf Haushalt und Putzmittel.
## Warenfächer: 0 Shampoo, 1 Pflasterrolle, 2 Deo, 3 Vitamintabletten, 4 Riegel.

const HAIR := ["reihe_haar_0", "reihe_haar_1", "reihe_haar_2"]
const BODY := ["reihe_koerper_0", "reihe_koerper_1", "reihe_koerper_2"]
const HEALTH := ["reihe_gesund_0", "reihe_gesund_1", "medreihe_1", "medreihe_4"]
const HOME := ["reihe_putz_0", "reihe_putz_1", "reihe_putz_2"]
const MED := ["medreihe_0", "medreihe_2", "medreihe_3", "medreihe_5"]
const SCENT := ["flakonreihe_0", "flakonreihe_1"]
const CREAM := ["cremereihe_0", "cremereihe_1", "cremereihe_2"]
const LOOKS := [["#d3d9dc", "#2c5b86", "#c3c4c1", "fliesen", "lack", "#5f87a8", "stein", "lampe_feld"], ["#d9c6c4", "#6e2f48", "#7a5c44", "parkett", "latten", "#3a2430", "marmor", "lampe_kugel"], ["#cdd6bd", "#4c7a3a", "#a5a296", "terrazzo", "kachel", "#8fae7a", "holz", "lampe_roehre"],
	["#dfd2b8", "#b8662a", "#b6ada0", "linoleum", "holz", "#7a4a2a", "holz", "lampe_feld"], ["#c9c6d8", "#54498a", "#a9a9ae", "schach", "lack", "#54498a", "stein", "lampe_schiene"], ["#c3d8d5", "#1f6f6a", "#927a58", "dielen", "latten", "#d8d5c8", "nuss", "lampe_korb"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.2, 0.34), Vector3(6.8, 7.6, 3.2))
	var v := L.style
	var perfume := title.contains("Parf")
	var k: Array = LOOKS[1 if perfume else v % LOOKS.size()]
	var head := Color(k[1])
	var pale := Color(0.95, 0.95, 0.94)
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"accent": head, "ground2": Color(k[2]).darkened(0.12), "decke": "" if perfume else "platten"})
	var c := L.counter({"len": Vector2(1.9, 3.0), "back": 0.36, "face": k[4], "front": Color(k[5]), "top": k[6]})
	L.sign(title, head.lerp(accent, 0.1).darkened(0.15), Color(0.97, 0.97, 0.95), "blech", 2.8)
	if c != null:
		if perfume:
			c.items([{"key": "lippenstifte"}, {"key": "nagellack"}, {"key": "tischlampe"}])
		else:
			c.items([{"draw": func(R: RoomLayout, _l: float) -> void:
				R.m.put("reihe_riegel", Vector3(0, 0, 0.14), 0.0, {"scale": Vector3(0.62, 1, 1)}), "w": 0.6}, {"key": "schachteln"}, {"key": "pflanze_klein"}])
		var scents := L.piece("regal_weiss", {"rack": [SCENT, SCENT, SCENT, SCENT, SCENT]})
		c.back([scents, L.piece("regal_hell", {"rack": [MED, HEALTH, CREAM, MED, HEALTH]})] if not perfume else [scents])
		if perfume:
			c.lamps("lampe_kugel", 2, Rooms.WARM, 0.8, 3.6)

	var tops := ["regalkopf_pflege", "regalkopf_gesund", "regalkopf_koerper", "regalkopf_haushalt"]
	var dept := func(i: int, ware: int, opt := {}) -> Dictionary:      # Abteilung: 0 Haare, 1 Gesundheit, 2 Körper, 3 Putzmittel
		var goods: Array = [HAIR, MED, BODY, HOME][i]
		var rows: Array = [HOME if i == 3 else goods, goods, [HAIR, HEALTH, CREAM, HOME][i], goods, goods, [HAIR, MED, BODY, HOME][i]]
		var q := {"rack": rows, "look": 0.62, "tint": pale, "h": 2.36, "max": 1, "w": 2.6, "run": Vector2i(1, 2), "name": "abteilung %d" % i, "more": func(R: RoomLayout, _l: float) -> void:
			R.m.put(tops[i], Vector3(0, 2.1, 0), 0.0, {"tint": head.lerp(Color.WHITE, 0.15)})}
		if ware >= 0:
			q["ware"] = ware
		return L.piece("gondel_hoch", q.merged(opt, true))
	RetailProps.one_of(L, [dept.call(0, 0)])
	RetailProps.one_of(L, [dept.call(1, 1)])
	RetailProps.one_of(L, [dept.call(2, 2)])
	RetailProps.one_of(L, [L.piece("gondel", {"rack": [MED, HEALTH, HEALTH, MED], "ware": 3, "look": 0.6, "tint": pale, "h": 1.6, "sh": 1.3, "mid": 0.8, "name": "vitamine"})])
	RetailProps.one_of(L, [L.piece("gondel", {"rack": [["reihe_riegel"], ["reihe_riegel"], ["reihe_riegel"], ["reihe_riegel"]], "ware": 4, "look": 0.6, "tint": pale, "h": 1.6, "sh": 1.3, "mid": 0.8, "near": L.door, "name": "riegel"})])
	var makeup := L.piece("schminktisch", {"tint": head.lerp(Color.WHITE, 0.5), "front": 0.7, "max": 2 if perfume else 1, "w": 1.6, "name": "schminktisch", "more": func(R: RoomLayout, _l: float) -> void:
		var y := RetailProps.mark("schminktisch", "oben").y
		R.m.put("lippenstifte", Vector3(-0.32, y, 0.26), 0.1)
		R.m.put("nagellack", Vector3(0.3, y, 0.27), -0.12)
		R.m.put("hocker", Vector3(0.05, 0.0, 0.72), 0.3, {"solid": true})})
	RetailProps.one_of(L, [makeup], {"quiet": not perfume})
	var scent := L.piece("regal_weiss", {"rack": [SCENT, CREAM, SCENT, SCENT, SCENT], "look": 0.62, "max": 6 if perfume else 2, "w": 3.0 if perfume else 1.0, "run": Vector2i(1, 2), "h": 2.25})
	var list: Array = [scent, makeup, L.piece("regal_hell", {"rack": [BODY, CREAM, SCENT, CREAM, BODY], "look": 0.62, "max": 3, "w": 1.4}), L.piece("prospektstaender", {"max": 1, "front": 0.5, "w": 0.8}), L.piece("pflanze_palme", {"max": 1, "front": 0.0, "w": 0.5, "scale": 0.85}),
		L.piece("pflanze_bogenhanf", {"max": 1, "front": 0.0, "w": 0.4})]
	if not perfume:
		list.append_array([dept.call(3, -1, {"max": 2, "w": 3.0 if v % 3 == 2 else 1.8}), dept.call(0, -1, {"max": 2}), dept.call(1, -1), dept.call(2, -1, {"max": 2}), L.piece("besenstaender", {"max": 1, "front": 0.2, "w": 0.7}), L.piece("eimerstapel", {"max": 1, "front": 0.2, "w": 0.7}), L.piece("korb", {"max": 1, "front": 0.1, "w": 0.7})])
	L.walls_with(list, {"gap": 0.08, "share": 0.97})
	var both := func(n: int) -> Dictionary:
		return L.mod(n * 1.02, 0.88, func(R: RoomLayout, _l: float) -> void:
			for i in n:
				for s in 2:
					var goods: Array = [HAIR, BODY, HOME, HEALTH][(i + s * 2 + v) % 4]
					RetailProps.rack(R.m, "gondel", Vector3((i - (n - 1) * 0.5) * 1.0, 0, 0.44), PI * s, [goods, goods, goods, goods], R.rng, {"tint": pale})
			R.spot(0.88, 0.55, "browse", 0.3), {"h": 1.6, "max": 1, "w": n * 2.0, "name": "doppelregal"})
	var show := RetailProps.table(L, "vorfuehrtisch", [SCENT, CREAM, SCENT], {"max": 2, "w": 2.0})
	L.islands([both.call(2), both.call(1), show, L.piece("aktionskorb", {"max": 1, "w": 1.0})] if not perfume else [show, L.piece("aktionskorb", {"max": 1, "w": 0.6}), L.piece("sessel", {"max": 1, "tint": Color(1.5, 0.95, 1.05)})], {"n": clampi(int(L.area() / 11.0), 2, 4), "aisle": 0.74})
	L.window([L.mod(1.24, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
		RetailProps.flush(R.m, SCENT[0] if perfume else BODY[v % 3], Vector3(0, 0.46, -0.3)), {"h": 0.8}), L.mod(0.6, 0.36, func(R: RoomLayout, _l: float) -> void: R.m.put("pflanze_bogenhanf", Vector3(0, 0, -0.18), 0.0, {"solid": true}), {"h": 0.75})])
	L.hang([L.piece("plakat_06", {"at": 1.7, "max": 1}), L.piece("plakat_04", {"at": 1.7, "max": 1}), L.piece("wandspiegel", {"at": 1.6, "max": 2}), L.piece("uhr_0", {"at": 2.3, "max": 1}), L.piece("bild_%d" % (v % 8), {"at": 1.7, "max": 1}), L.piece("zeiten_2", {"at": 1.6, "max": 1}), L.piece("kamera", {"at": 2.55, "max": 1})], 7, 0.2)
	L.lamps({"key": k[7], "n": 4, "more": 3, "each": 7.0, "color": Color(1.0, 0.92, 0.82) if perfume else Color(0.98, 0.99, 1.0), "energy": 1.05, "reach": 6.0})
	return L.finish()
