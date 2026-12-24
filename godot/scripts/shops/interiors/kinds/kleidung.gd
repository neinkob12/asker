class_name RoomKleidung
extends RefCounted
## Modegeschäft (Auftrag 64, nach Grundriss seit Auftrag 67): Kleiderstangen, Tische mit gefalteten Pullovern, Regale mit Schuhen und Taschen, Sockenwand,
## Puppen im Fenster, Umkleide, Spiegel, warmes Licht. Warenfächer: 0 Stange (Kapuzenpulli), 1 Tisch (Mütze), 2 Tasche, 3 Socken.

const LOOKS := [        # Wand, Akzentwand, Boden, Stoff, Theke, Bodenart
	["#d6ccba", "#8d4a3c", "#94734f", "#b84d42", "latten", 3], ["#5c6b75", "#38444c", "#80694f", "#dba85c", "holz", 3], ["#c29e8f", "#7a5548", "#9e8566", "#5c8085", "lack", 3],
	["#dcdad2", "#3e5a4c", "#8f8d86", "#3e6a58", "latten", 1], ["#cfc4d0", "#5f4766", "#a08a70", "#7a4f86", "lack", 3], ["#e0d6c4", "#c28a3a", "#6b503a", "#c98f3e", "holz", 3],
	["#c8ced0", "#33475c", "#a7a39a", "#2f5276", "lack", 1], ["#d8c8b6", "#262a2e", "#7d6a55", "#c44536", "latten", 3]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.25, 0.42), Vector3(5.6, 6.2, 3.1))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var wall := Color(k[0])
	var ground := Color(k[2])
	var planks := int(k[5]) == 3
	var cloth := Color(k[3])
	L.shell({
		"floor": {"art": 2 if planks else 1, "farbe1": ground, "farbe2": ground.darkened(0.14), "fuge": ground.darkened(0.4), "mass": Vector2(0.14, 1.4) if planks else Vector2(0.6, 0.6), "rau": 0.4},
		"wall": {"art": 0, "farbe1": wall, "farbe2": wall.darkened(0.08)},
		"accent": {"art": 0, "farbe1": Color(k[1]), "farbe2": Color(k[1]).darkened(0.1)},
		"ceil": {"art": 0, "farbe1": Color(0.9, 0.88, 0.85), "farbe2": Color(0.84, 0.82, 0.78)},
		"trim": wall.darkened(0.45)})
	var bags := func(R: RoomLayout, _l: float) -> void:
		R.m.put("wandbord_dunkel", Vector3(0, 1.62, 0.004))
		R.m.put("taschenreihe_%d" % (R.rng.randi() % 2), Vector3(0, 1.62, -0.03), 0.0, {"shadow": false})
	var c := L.counter({"len": Vector2(1.4, 2.4), "back": 0.34, "face": k[4], "front": Color(k[1]).lerp(Color(0.5, 0.38, 0.28), 0.6), "top": ["dunkel", "holz", "marmor"][v % 3],
		"where": {"hinten": 2.4, "seite": 2.4, "schraeg": 1.2, "quer": 1.0}})
	L.sign(title, cloth.darkened(0.5).lerp(accent, 0.1), Color(0.97, 0.93, 0.85), "holz" if v % 2 == 0 else "blech")
	if c != null:
		c.items([{"key": "tragetaschen"}, {"key": "pullistapel_%d" % (v % 5), "opt": {"scale": 0.92}}])
		c.back([
			L.mod(1.0, 0.26, bags, {"y": 1.5, "h": 2.15})])
		c.lamps("lampe_kugel", 2, Rooms.WARM, 0.9, 4.0)
	var racks: Array = []
	for i in 4:
		racks.append(L.piece("kleiderstange_%d" % ((i + v) % 4), {"d": 0.68, "ware": 0, "sh": 1.3, "mid": 0.95, "look": 0.6, "max": 2, "w": 1.6, "must": i == 0, "name": "stange"}))
	var shelf := func(ware: int, i: int) -> Dictionary:
		return L.piece(["regal_hell", "regal_weiss", "regal_holz"][v % 3], {"ware": ware, "look": 0.62, "run": Vector2i(1, 2), "max": 3, "w": 1.3, "must": i == 0, "name": "regal",
			"rack": [["schuhreihe_0", "schuhreihe_2"], ["schuhreihe_1"], ["schuhreihe_0", "schuhreihe_2"], ["jeansreihe", "pullireihe"], ["taschenreihe_%d" % i], ["taschenreihe_%d" % (1 - i)]]})
	var cabin := L.piece("umkleide", {"tint": cloth.lerp(Color.WHITE, 0.15), "front": 0.8, "must": true, "max": 2, "w": 0.7, "h": 2.6, "far": L.door,
		"more": func(R: RoomLayout, _l: float) -> void: R.m.put("schild_umkleide", Vector3(0, 2.3, 0.004)), "name": "umkleide"})
	L.walls_with([cabin] + racks + [
		shelf.call(2, 0), shelf.call(2, 1),
		L.mod(1.02, 0.12, func(R: RoomLayout, _l: float) -> void:
			R.m.put("sockenwand", Vector3(0, 0.45, 0.004), 0.0, {"solid": true})
			R.station(3, 1.0, 0.12, 1.5, 1.2)
			R.spot(0.12, 0.8), {"must": true, "max": 1, "front": 0.8, "name": "socken"}),
		L.mod(1.3, 0.62, func(R: RoomLayout, _l: float) -> void:
			R.m.put("wandstange", Vector3(0, 1.95, 0.004))
			for s: float in [-0.35, 0.3]:
				R.m.put("schuhkartons", Vector3(s, 0, 0.16), R.rng.randf_range(-0.08, 0.08), {"solid": true}), {"max": 1, "w": 1.2, "name": "wandstange"}),
		L.piece("spiegel_gross", {"max": 1, "w": 1.4}),
		L.piece("pflanze_gummibaum", {"max": 1, "w": 0.7, "front": 0.0}),
		L.piece("hocker", {"max": 1, "w": 0.5})], {"gap": 0.16, "share": 0.94})
	var table := func(key: String, turned: int) -> Dictionary:
		return L.mod(1.42, 0.92, func(R: RoomLayout, _l: float) -> void:
			R.m.push(Vector3(0, 0, 0.46), 0.0)
			R.m.put(key, Vector3.ZERO, 0.0, {"solid": true})
			var top := ShopModels.size_of(key).end.y
			for i in 4:
				R.m.put("pullistapel_%d" % ((i + v + turned) % 5), Vector3(-0.46 + i * 0.31, top, -0.18), R.rng.randf_range(-0.05, 0.05), {"scale": Vector3(1, 0.75 + 0.1 * (i % 3), 1)})
			R.m.put("muetzenreihe", Vector3(0.0, top, 0.14), 0.0, {"shadow": false})
			R.m.pop()
			R.station(1, 1.2, 0.9, 0.9, 0.8)
			R.spot(0.9, 0.55), {"h": 1.0, "max": 1, "w": 2.0, "name": "tisch"})
	var free := func(i: int) -> Dictionary:
		return L.mod(1.36, 0.64, func(R: RoomLayout, _l: float) -> void:
			R.m.put("kleiderstange_%d" % ((i + v) % 4), Vector3(0, 0, 0.32), 0.0, {"solid": true})
			R.station(0, 1.3, 0.62, 1.3, 0.95)
			R.spot(0.62, 0.5), {"h": 1.4, "max": 1, "name": "stange frei"})
	L.islands([table.call("buechertisch", 0), free.call(1), free.call(2), table.call("thementisch", 2)], {"n": clampi(int(L.area() / 11.0), 1, 5)})
	L.window([L.mod(Vector2(0.7, 2.6), 0.5, func(R: RoomLayout, l: float) -> void:
		var n := clampi(int(l / 0.75), 1, 3)
		for i in n:
			R.m.put("puppe_%d" % ((i + v) % 4), Vector3((i - (n - 1) * 0.5) * 0.75, 0, -0.27), R.rng.randf_range(-0.3, 0.3), {"solid": true}), {"h": 1.8})])
	L.hang([L.piece("bild_%d" % (v % 8), {"at": 1.7, "max": 1}), L.piece("guertelstange", {"at": 1.7, "max": 1}), L.piece("uhr_1", {"at": 2.3, "max": 1}), L.piece("bild_%d" % ((v + 3) % 8), {"at": 1.7, "max": 1})], 4)
	L.lamps({"key": "lampe_schiene", "n": 3, "more": 2, "each": 7.0, "energy": 0.85, "reach": 5.5, "yaw": PI * 0.5 * (v % 2)})
	return L.finish()
