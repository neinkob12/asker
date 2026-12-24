class_name RoomElektro
extends RefCounted
## Handy- und Elektronikladen (Auftrag 64, nach Grundriss seit Auftrag 67). Mobilfunk: helle Wände voller Hüllen, Vorführtische, Bildschirme. Reparatur: Werkbank
## mit Lochwand, Ersatzteilregale, Geräte in Arbeit. Warenfächer: 0 Hülle/Kabel, 1 Kopfhörer, 2 und 3 auf den Vorführtischen.

const LOOKS := [        # Wand, Akzentwand, Boden, Bodenart, Theke, Front, Platte, Lampe
	["#c9cdd0", "#1f5a72", "#70757a", "fliesen", "lack", "#33404a", "holz", "lampe_schiene"], ["#c8bfa8", "#a85a24", "#8a7a62", "klein", "holz", "#5a4632", "dunkel", "lampe_roehre"],
	["#3a3f49", "#d0632a", "#8b8f93", "terrazzo", "lack", "#d9d4ca", "stein", "lampe_schiene"], ["#e2e2de", "#6a3f96", "#a8a49c", "fliesen", "lack", "#6a3f96", "stein", "lampe_feld"],
	["#aebfb2", "#2c5a3e", "#6f6a62", "linoleum", "stahl", "#4c6a58", "stahl", "lampe_roehre"], ["#d8d0c4", "#b8322c", "#5b5f66", "linoleum", "latten", "#3c2c22", "holz", "lampe_kugel"],
	["#b8c4cf", "#27496b", "#9a8468", "dielen", "holz", "#27496b", "nuss", "lampe_roehre"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, _accent: Color) -> Dictionary:
	var repair := title.contains("Reparatur")
	var L := RoomLayout.new(root, rng, rng.randf_range(0.35, 0.5) if repair else 0.22, Vector3(5.0, 5.4, 3.1))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[1])
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"accent": lead, "decke": "platten" if v % 2 == 0 else "", "sockel": "kachel" if v % 4 == 1 else ""})
	var c := L.counter({"len": Vector2(1.7, 2.9), "back": 0.42, "face": k[4], "front": Color(k[5]), "top": k[6], "where": {"hinten": 2.6, "seite": 1.8, "schraeg": 1.4, "quer": 1.0}})
	L.sign(title, lead.darkened(0.25), Color(0.96, 0.95, 0.9), "blech")
	var parts := [["elektroreihe"], ["elektroreihe"], ["elektroreihe"], ["kameras", "funkbox"], ["funkbox", "elektroreihe"]]
	var full := func(opt: Dictionary) -> Dictionary:
		return L.piece("regal_hell" if v % 2 == 0 else "regal_weiss", {"rack": parts, "h": 2.2, "more": func(R: RoomLayout, _l: float) -> void:
			if v % 2 == 0:
				for s: float in [-0.28, 0.28]:
					R.m.put("lautsprecher", Vector3(s, 1.888, 0.16), -s * 0.3)}.merged(opt, true))
	if c != null:
		c.items([{"key": "reparaturplatz", "w": 0.72}, {"key": "laptop_1", "yaw": PI}, {"key": "handy_halter_%d" % (v % 6), "z": 0.12}, {"key": "tablet_halter", "z": 0.1}])
		c.back([full.call({"max": 3})])
		if k[7] != "lampe_schiene":
			c.lamps("lampe_kugel", 1, Rooms.COOL, 0.8, 3.8)
	var skins := func(key: String, ware: int, opt := {}) -> Dictionary:
		return L.mod(1.01, 0.15, func(R: RoomLayout, _l: float) -> void:
			R.m.put(key, Vector3(0, 0.42, 0.004), 0.0, {"solid": true})
			R.m.put("leuchtband", Vector3(0, 1.99, 0.004))
			R.station(ware, 1.0, 0.14, 1.7, 1.2)
			R.spot(0.14, 0.66), {"h": 2.05, "front": 0.85, "name": key, "max": 1, "w": 2.2}.merged(opt, true))
	var demo := func(i: int) -> Dictionary:
		return L.mod(1.44, 0.7, func(R: RoomLayout, _l: float) -> void:
			R.m.push(Vector3(0, 0, 0.35))
			_demo(R, i, v)
			R.m.pop()
			R.station(3 - i % 2, 1.2, 0.68, 1.0, 1.0)
			R.spot(0.7, 0.55), {"h": 1.25, "max": 1, "w": 2.0, "name": "vorfuehrtisch %d" % (i % 2)})
	var bench := L.mod(1.82, 0.74, func(R: RoomLayout, _l: float) -> void:
		R.m.put("lochwand", Vector3(0, 1.05, 0.004))
		RetailProps.flush(R.m, "werkbank", Vector3(0, 0, 0.02), {"solid": true})
		RetailProps.flush(R.m, "reparaturplatz", Vector3(-0.45, 0.9, 0.2))
		RetailProps.flush(R.m, "funkbox", Vector3(0.4, 0.9, 0.12), {"scale": 0.9})
		RetailProps.flush(R.m, "laptop_0", Vector3(0.45, 0.9, 0.34)), {"h": 2.0, "front": 0.7, "max": 1, "far": L.door, "name": "werkbank"})
	RetailProps.one_of(L, [skins.call("huellenwand", 0)])
	RetailProps.one_of(L, [skins.call("kabelwand", 1)])
	if repair:
		RetailProps.one_of(L, [bench])
	RetailProps.one_of(L, [demo.call(0)], {"quiet": true})
	var list: Array = [skins.call("huellenwand", 0, {"max": 3, "run": Vector2i(1, 2)}), skins.call("kabelwand", 1, {"max": 2}), full.call({"max": 2 if not repair else 4, "look": 0.6, "run": Vector2i(1, 2)}), demo.call(1),
		L.piece("standbox", {"max": 2, "front": 0.0, "w": 0.8}), L.piece("pflanze_bogenhanf", {"max": 1, "front": 0.0, "w": 0.6}), L.piece("kartonstapel", {"max": 1, "front": 0.3, "w": 1.6 if repair else 0.6}),
		RetailProps.waiting(L, 2, "stuhl_schale", lead.lerp(Color.WHITE, 0.3), false, {"w": 0.9})]
	if repair:
		list.append(L.piece("regal_metall", {"rack": [["hausreihe_kartons"], ["elektroreihe"], ["hausreihe_werkzeug"], ["funkbox"]], "max": 2, "w": 2.4, "look": 0.6}))
	L.walls_with(list, {"gap": 0.08, "share": 0.96})
	L.islands([demo.call(2), demo.call(3), RetailProps.table(L, "thementisch", ["elektroreihe", "kameras", "funkbox"], {"tint": Color.WHITE})], {"n": clampi(int(L.area() / 11.0), 1, 3), "aisle": 0.85})
	L.window([L.mod(Vector2(0.7, 1.6), 0.36, func(R: RoomLayout, l: float) -> void:
		if l > 1.25:
			R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
			for q in 5:
				R.m.put("handy_halter_%d" % ((q + v) % 6), Vector3(-0.44 + q * 0.22, 0.46, -0.19))
		else:
			R.m.put("standbox", Vector3(0, 0, -0.18), 0.0, {"solid": true}), {"h": 0.9})])
	var pics: Array = [L.mod(1.22, 0.1, func(R: RoomLayout, _l: float) -> void:
		R.m.put("tvwand", Vector3(0, 1.6, 0.004), 0.0, {"scale": Vector3(1, 0.7, 1)})
		R.m.put("bildschirm_%d" % (v % 4), Vector3(0, 1.75, 0.027), 0.0, {"scale": 1.06}), {"y": 0.98, "h": 2.25, "max": 2, "w": 3.0, "name": "bildschirm"}),
		L.piece("plakat_07", {"at": 1.7, "max": 1}), L.piece("plakat_%02d" % ((v * 3 + 2) % 12), {"at": 1.7, "max": 1}), L.piece("uhr_0", {"at": 2.2, "max": 1}), L.piece("feuerloescher", {"at": 1.1, "max": 1, "w": 0.6}),
		L.piece("zeiten_%d" % (v % 4), {"at": 1.6, "max": 1, "w": 0.6})]
	L.hang(pics, 6, 0.2)
	L.lamps({"key": k[7], "n": 4, "more": 2, "each": 6.0, "color": Color(1.0, 0.96, 0.9), "energy": 1.05, "reach": 5.5, "yaw": PI * 0.5 * (v % 2)})
	return L.finish()


## Vorführtisch mit angeschlossenen Geräten: gerade = Handys und Tablets, ungerade = Laptop, Konsole, Kopfhörer.
static func _demo(R: RoomLayout, i: int, v: int) -> void:
	R.m.put("vorfuehrtisch", Vector3.ZERO, 0.0, {"solid": true})
	if i % 2 == 0:
		for q in 5:
			R.m.put("handy_halter_%d" % ((q + v + i) % 6), Vector3(-0.52 + q * 0.26, 0.88, 0.14))
		R.m.put("tablet_halter", Vector3(-0.4, 0.88, -0.14))
		R.m.put("tablet_halter", Vector3(0.4, 0.88, -0.14))
		R.m.put("kopfhoerer", Vector3(0.0, 0.88, -0.14), 0.3, {"tint": Color(0.8, 0.76, 0.68)})
	else:
		R.m.put("laptop_%d" % (v % 2), Vector3(-0.44, 0.88, 0.02))
		R.m.put("konsole", Vector3(0.02, 0.88, -0.05))
		for q in 3:
			R.m.put("kopfhoerer", Vector3(0.36 + (q % 2) * 0.2, 0.88, 0.17 - q * 0.17), -0.3 + q * 0.25, {"tint": [Color(0.66, 0.26, 0.2), Color(0.24, 0.26, 0.29), Color(0.3, 0.48, 0.55)][q]})
