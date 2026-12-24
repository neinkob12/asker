class_name RoomPfandhaus
extends RefCounted
## Pfandhaus (Auftrag 67, nach Grundriss): Theke aus Vitrinen mit Schmuck und Uhren, Schalterscheibe, Regale mit Kameras, Radios und Silber, Gitarren an der
## Wand, Kamera über der Tür. Keine Warenfächer.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.4, 0.5), Vector3(5.0, 5.4, 3.1))
	var v := L.style
	var lead := Color("#3f5236")
	RetailProps.look(L, Color("#c9bf9f"), Color("#6f6a62"), "linoleum", {"accent": lead, "sockel": "holz", "sockel_c": Color("#54402c")})
	# zuerst die Wand neben der Tür: Später liegt dort der Weg zur Theke
	RetailProps.one_of(L, [L.piece("regal_metall", {"rack": [["troedelreihe_0"], ["funkbox"], ["troedelreihe_2"], ["kameras"]], "look": 0.55, "front": 0.5, "near": L.door, "name": "regal"})])
	RetailProps.one_of(L, [L.piece("schmucksaeule", {"front": 0.45, "h": 2.05, "near": L.door, "name": "saeule"})], {"quiet": true})
	var case := {"keys": ["schmuckvitrine"], "w": 1.0}
	var c := L.counter({"len": Vector2(2.4, 3.4), "back": 0.36, "face": "holz", "front": Color("#4e3826"), "top": "dunkel", "cases": [case, case], "share": 0.6})
	L.sign(title, Color("#26301f").lerp(accent, 0.05), Color(0.98, 0.84, 0.45), "blech", 2.4)
	if c != null:
		c.items([{"key": "postwaage"}, {"key": "armreifstaender"}, {"key": "schmuckkaestchen"}])
		c.back([L.piece("regal_metall", {"rack": [["funkbox"], ["kameras"], ["silberreihe"], ["troedelreihe_1"]], "max": 2}), L.piece("uhrenwand", {"at": 1.65, "max": 1})])
	RetailProps.one_of(L, [L.piece("vitrine_alt", {"look": 0.6, "name": "vitrine"})])
	L.walls_with([L.piece("schmucksaeule", {"max": 1, "front": 0.6, "h": 2.05}), L.piece("regal_metall", {"rack": [["hausreihe_werkzeug"], ["troedelreihe_1"], ["elektroreihe"], ["silberreihe"]], "look": 0.55, "front": 0.5, "max": 2}), L.piece("standbox", {"max": 1, "front": 0.2}), L.piece("standuhr", {"max": 1, "front": 0.4}), L.piece("bilderstapel", {"max": 1, "front": 0.3}),
		L.piece("plattenkiste", {"max": 1, "front": 0.5, "w": 0.8}), L.mod(1.0, 0.45, func(R: RoomLayout, _l: float) -> void:
			for q in 2:
				RetailProps.flush(R.m, "troedelkiste_%d" % q, Vector3(0, q * 0.293, 0.02), {"solid": q == 0})
			R.m.put("trompete", Vector3(0, 0.6, 0.24), 0.4), {"h": 1.1, "front": 0.4, "max": 1})], {"gap": 0.12, "share": 0.95})
	L.islands([L.mod(1.04, 0.66, func(R: RoomLayout, _l: float) -> void:
		RetailProps.flush(R.m, "schmuckvitrine", Vector3(0, 0, 0.01), {"solid": true})
		R.m.put("akkordeon", Vector3(-0.2, 0.94, 0.33), 0.2)
		R.spot(0.66, 0.5), {"h": 1.35, "max": 1, "name": "vitrine"}), L.piece("plattenkiste", {"h": 1.0, "max": 1, "w": 0.4})], {"n": 1, "aisle": 0.7})
	L.window([L.mod(1.24, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
		R.m.put("akkordeon", Vector3(-0.3, 0.46, -0.19), 0.2)
		R.m.put("trompete", Vector3(0.3, 0.46, -0.17), 0.3), {"h": 0.85})])
	L.hang([RetailProps.boards(L, [["silberreihe"], ["troedelreihe_1"]], 1.36, 0.42, {"max": 2, "w": 3.0}), L.mod(1.5, 0.14, func(R: RoomLayout, _l: float) -> void:
		R.m.put("gitarre_akustisch", Vector3(-0.5, 1.6, 0.004))
		R.m.put("gitarre_elektrisch", Vector3(0.0, 1.6, 0.004))
		R.m.put("geige", Vector3(0.42, 1.65, 0.004)), {"y": 1.05, "h": 2.25, "front": 0.0, "max": 1, "w": 8.0}), L.piece("uhrenwand", {"at": 1.7, "max": 1, "w": 3.0}), L.piece("gemaelde_%d" % (v % 8), {"at": 1.7, "max": 1}), L.piece("gemaelde_%d" % ((v + 2) % 8), {"at": 1.7, "max": 1}), L.piece("kamera", {"at": 2.55, "max": 1}), L.piece("zeiten_1", {"at": 1.6, "max": 1})], 7, 0.2)
	L.lamps({"key": "lampe_roehre", "n": 3, "more": 1, "each": 7.0, "color": Color(1.0, 0.93, 0.8), "energy": 1.25, "reach": 5.8})
	return L.finish()
