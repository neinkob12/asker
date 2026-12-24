class_name RoomReformhaus
extends RefCounted
## Reformhaus (Auftrag 67, nach Grundriss): Tee, Körner im Spender, Naturkosmetik, helle Holzregale, Pflanzen. Warenfächer: 0 Müsliriegel, 1 Kräutertee,
## 2 Pflaster.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.24, 0.34), Vector3(5.0, 5.8, 3.1))
	var v := L.style
	var tea := ["teereihe_0", "teereihe_1"]
	RetailProps.look(L, Color("#dfdcc4"), Color("#a47f56"), "dielen", {"accent": Color("#5d7a3a")})
	var c := L.counter({"len": Vector2(1.5, 2.6), "back": 0.36, "face": "latten", "front": Color("#a8845a"), "top": "holz"})
	L.sign(title, Color("#33491f").lerp(accent, 0.05), Color(0.96, 0.94, 0.8), "holz", 2.4)
	if c != null:
		c.items([{"draw": func(R: RoomLayout, _l: float) -> void:
			R.m.put("riegelauslage", Vector3(0, 0, 0.12))
			R.station(0, 0.55, 0.36, 0.35, 0.14), "w": 0.54}, {"key": "pflanze_klein"}, {"key": "becherturm", "z": -0.1}])
		c.back([L.piece("regal_holz", {"rack": [["hausreihe_koerbe"], tea, tea, tea, ["reihe_gesund_0"]]})])
		c.lamps("lampe_korb", 1, Rooms.WARM, 0.8, 3.6)
	var shelf := func(goods: Array, ware: int, opt := {}) -> Dictionary:
		var q := {"rack": [goods, goods, goods, goods, goods], "look": 0.62, "h": 2.15, "max": 1, "w": 2.0, "name": "regal %d" % ware}
		if ware >= 0:
			q["ware"] = ware
		return L.piece("regal_holz", q.merged(opt, true))
	RetailProps.one_of(L, [shelf.call(tea, 1)])
	RetailProps.one_of(L, [L.mod(1.1, 0.5, func(R: RoomLayout, _l: float) -> void:
		RetailProps.flush(R.m, "kommode_1", Vector3(0, 0, 0.01), {"solid": true})
		RetailProps.flush(R.m, "getreidespender", Vector3(0, 0.835, 0.06))
		R.m.put("kreide_haushalt", Vector3(0, 1.95, 0.004), 0.0, {"scale": 0.8})
		R.spot(0.5, 0.6), {"h": 2.3, "front": 0.7, "max": 1, "name": "koerner"})])
	RetailProps.one_of(L, [shelf.call(["reihe_gesund_0", "reihe_gesund_1", "medreihe_1"], 2)])
	L.walls_with([shelf.call(["cremereihe_0", "cremereihe_1", "cremereihe_2"], -1, {"max": 2}), shelf.call(["hausreihe_dosen", "teereihe_1", "hausreihe_glaeser"], -1, {"max": 2}), shelf.call(["reihe_riegel", "hausreihe_koerbe"], 0, {"max": 2}), L.piece("pflanze_palme", {"max": 1, "front": 0.0, "w": 0.7, "scale": 0.8}), L.piece("pflanze_gummibaum", {"max": 1, "front": 0.0, "w": 0.7}), L.piece("korb", {"max": 1, "front": 0.0, "w": 0.6})], {"gap": 0.1, "share": 0.96})
	L.islands([RetailProps.table(L, "thementisch", [tea, ["reihe_riegel"], tea], {"ware": 1, "max": 2})], {"n": 2, "aisle": 0.75})
	L.window([L.mod(1.24, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
		RetailProps.flush(R.m, "teereihe_0", Vector3(0, 0.46, -0.3)), {"h": 0.75})])
	L.hang([L.piece("pinnwand", {"at": 1.7, "max": 1}), L.piece("gemaelde_3", {"at": 1.7, "max": 1}), L.piece("gemaelde_6", {"at": 1.7, "max": 1}), L.piece("reiseplakat_4", {"at": 1.7, "max": 1}), L.piece("bild_%d" % (v % 8), {"at": 1.7, "max": 1}), RetailProps.boards(L, [tea, ["hausreihe_glaeser"]], 1.3, 0.42, {"max": 2, "w": 2.0}), L.piece("gemaelde_0", {"at": 1.7, "max": 1}), L.piece("uhr_1", {"at": 2.25, "max": 1}), L.piece("zeiten_%d" % (v % 4), {"at": 1.6, "max": 1})], 9, 0.25)
	L.lamps({"key": "lampe_korb", "n": 3, "more": 2, "each": 6.5, "color": Rooms.WARM, "energy": 1.15, "reach": 5.8})
	return L.finish()
