class_name RoomFahrrad
extends RefCounted
## Fahrradladen (Auftrag 64, nach Grundriss seit Auftrag 67): Räder in einer Reihe und an der Wand, hinten die Werkstatt mit Werkbank, Lochwand und Rad im
## Montageständer, Zubehör in Metallregalen, Helme. Warenfächer: 0 Klingel, 1 Fahrradlicht, 2 Fahrradschloss, 3 Flickzeug.

@warning_ignore_start("integer_division")

const PAINT := [Color(0.16, 0.36, 0.5), Color(0.62, 0.16, 0.13), Color(0.2, 0.4, 0.28), Color(0.78, 0.56, 0.2), Color(0.17, 0.18, 0.2), Color(0.78, 0.75, 0.68), Color(0.45, 0.62, 0.66)]
const BIKES := ["rad_holland", "rad_diamant", "rad_kind"]
const LOOKS := [["#a9a79c", "#2b5a3c", "#6b6b6a", "linoleum", "#46362a"], ["#93a698", "#8f4426", "#8a6f50", "dielen", "#2f4a38"], ["#a5aeb8", "#2a4d78", "#7d7c78", "terrazzo", "#5a3f2a"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.45, 0.58), Vector3(5.8, 6.4, 3.1))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var c0 := rng.randi() % PAINT.size()
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"accent": Color(k[1]).lerp(accent, 0.1)})
	var along := L.mod(1.9, 0.66, func(R: RoomLayout, _l: float) -> void:
		var kind: String = BIKES[R.rng.randi() % 2]
		R.m.put(kind, Vector3(0, 0, 0.34), PI / 2.0, {"tint": PAINT[R.rng.randi() % PAINT.size()], "solid": true})
		R.m.put("radhaken", Vector3(0, 2.2, 0.004))
		R.m.put("radschiene", Vector3(0, 1.466, 0.004))
		R.m.put(BIKES[R.rng.randi() % 2], Vector3(0, 1.46, 0.32), PI / 2.0, {"tint": PAINT[R.rng.randi() % PAINT.size()], "shadow": false})
		R.spot(0.66, 0.5), {"h": 2.6, "front": 0.65, "max": 2, "w": 3.0, "name": "wandraeder"})
	RetailProps.one_of(L, [along.merged({"near": L.door, "tags": ["seite"], "front": 0.4}, true)])      # zuerst: Räder an der Wand neben der Tür
	var c := L.counter({"len": Vector2(1.6, 2.4), "back": 0.14, "face": "holz", "front": Color(k[4]), "top": "holz", "where": {"hinten": 0.2, "seite": 0.6, "schraeg": 1.5, "quer": 6.0}})
	L.sign(title, Color(k[1]).darkened(0.3), Color(0.94, 0.9, 0.78), "blech", 2.4)
	if c != null:
		c.items([{"key": "werkbank_kram", "yaw": 0.3, "opt": {"scale": 0.75}}, {"key": "schachteln"}])
		c.back([L.mod(0.74, 0.12, func(R: RoomLayout, _l: float) -> void: R.m.put("wandrad_%d" % (R.rng.randi() % 2), Vector3(0, 1.75, 0.004)), {"y": 1.35, "h": 2.15, "max": 3}), L.piece("schlosswand", {"at": 1.7, "max": 1})])
		c.lamps("lampe_schirm", 1, Rooms.WARM, 0.8, 3.8, {"tint": Color(k[1])})

	var row := func(n: int) -> Dictionary:      # Räder stehen nebeneinander, Vorderrad zur Wand; darüber hängt eins
		return L.mod(n * 0.62, 1.86, func(R: RoomLayout, _l: float) -> void:
			for i in n:
				var kind: String = BIKES[(i + v) % 3]
				R.m.put(kind, Vector3((i - (n - 1) * 0.5) * 0.62, 0, 0.98 if kind != "rad_kind" else 0.72), PI + 0.06 * (i % 2), {"tint": PAINT[(c0 + i * 2) % PAINT.size()], "solid": true})
			R.spot(1.86, 0.45), {"h": 1.25, "front": 0.6, "max": 1, "name": "raeder"})
	RetailProps.one_of(L, [along], {"quiet": true})
	RetailProps.one_of(L, [row.call(4), row.call(3), row.call(2)])

	# Werkstatt weit hinten: Werkbank mit Lochwand, davor ein Rad im Montageständer
	RetailProps.one_of(L, [L.mod(1.86, 0.7, func(R: RoomLayout, _l: float) -> void:
		RetailProps.flush(R.m, "werkbank", Vector3(0, 0, 0.02), {"solid": true})
		R.m.put("lochwand", Vector3(0, 1.58, 0.004))
		R.m.put("schraubstock", Vector3(-0.68, 0.9, 0.52))
		R.m.put("werkbank_kram", Vector3(0.12, 0.9, 0.38))
		R.m.put("schild_reparatur", Vector3(0, 2.2, 0.004)), {"h": 2.32, "front": 0.7, "far": L.door, "name": "werkbank"})])
	RetailProps.one_of(L, [L.mod(1.75, 1.18, func(R: RoomLayout, _l: float) -> void:
		R.m.put("rad_diamant", Vector3(0, 0.45, 0.7), PI / 2.0, {"tint": PAINT[(c0 + 5) % PAINT.size()], "shadow": false})
		R.m.put("montagestaender", Vector3(-0.28, 0.0, 0.48), -PI / 2.0, {"solid": true})
		R.b.solid(Vector3(1.6, 1.2, 0.3), Vector3(0, 0.8, 0.7)), {"h": 1.6, "front": 0.4, "far": L.door, "name": "montage"})])
	var rack := func(rows: Array, ware: int) -> Dictionary:
		return L.piece("regal_metall", {"rack": rows, "ware": ware, "look": 0.6, "front": 0.7, "h": 1.95, "w": 2.0, "max": 1, "name": "zubehoer %d" % ware})
	RetailProps.one_of(L, [rack.call([["oelreihe"], ["klingelreihe"], ["klingelreihe"], ["lichtreihe"]], 0)])
	RetailProps.one_of(L, [rack.call([["schlauchreihe"], ["flickreihe"], ["flickreihe"], ["oelreihe"]], 3), RetailProps.boards(L, ["flickreihe", "schlauchreihe", "flickreihe"], 0.8, 0.4, {"ware": 3, "look": 0.6, "front": 0.6, "max": 1})])
	RetailProps.one_of(L, [L.mod(1.32, 0.3, func(R: RoomLayout, _l: float) -> void:
		R.m.put("schlosswand", Vector3(0, 1.2, 0.004))
		R.m.put("schlosswand", Vector3(0, 1.65, 0.004))
		RetailProps.flush(R.m, "bank_holz", Vector3(0, 0, 0.01), {"solid": true})
		R.m.put("standpumpe", Vector3(0.3, 0.46, 0.15), 0.4)
		R.station(2, 1.2, 0.3, 1.0, 1.35)
		R.spot(0.35, 0.6), {"h": 2.05, "front": 0.7, "name": "schloesser"})])
	var helmets := L.mod(0.62, 0.62, func(R: RoomLayout, _l: float) -> void:
		R.m.put("helmstaender", Vector3(0, 0, 0.31), 0.0, {"solid": true})
		for i in 12:
			var ring := i / 4
			var a := PI / 2.0 * (i % 4) + 0.785 * (ring % 2)
			R.m.put("helm_%d" % (0 if ring != 1 else 1), Vector3(0.2 * sin(a), 0.655 + ring * 0.4, 0.31 + 0.2 * cos(a)), a, {"tint": PAINT[(i * 3 + c0) % PAINT.size()]})
		R.spot(0.62, 0.55), {"h": 1.9, "max": 1, "name": "helme"})
	L.islands([helmets], {"n": 1, "aisle": 0.7})
	L.walls_with([along, rack.call([["lichtreihe"], ["oelreihe"], ["lichtreihe"], ["klingelreihe"]], 1), L.piece("kompressor", {"max": 1, "front": 0.3}), L.piece("muelleimer", {"max": 1, "front": 0.0}), L.piece("pflanze_bogenhanf", {"max": 1, "front": 0.0, "w": 0.4}),
		L.piece("kartonstapel", {"max": 1, "front": 0.2, "w": 0.7})], {"gap": 0.12, "share": 0.95})
	L.window([L.mod(1.8, 0.66, func(R: RoomLayout, _l: float) -> void:
		R.m.put("rad_holland", Vector3(0, 0, -0.34), PI / 2.0, {"tint": PAINT[(c0 + 3) % PAINT.size()], "solid": true}), {"h": 1.15, "max": 1}), L.mod(0.6, 0.36, func(R: RoomLayout, _l: float) -> void: R.m.put("pflanze_bogenhanf", Vector3(0, 0, -0.18), 0.0, {"solid": true}), {"h": 0.75})])
	L.hang([L.piece("kreide_fahrrad", {"at": 1.7, "max": 1}), L.piece("plakat_08", {"at": 1.6, "max": 1}), L.piece("uhr_1", {"at": 2.3, "max": 1}), L.piece("wandrad_0", {"at": 1.9, "max": 2}), L.piece("feuerloescher", {"at": 1.2, "max": 1}), L.piece("zeiten_1", {"at": 1.6, "max": 1})], 7, 0.2)
	L.lamps({"key": "lampe_roehre", "n": 3, "more": 1, "each": 8.0, "color": Color(1.0, 0.95, 0.86), "energy": 1.4, "reach": 6.5})
	return L.finish()
