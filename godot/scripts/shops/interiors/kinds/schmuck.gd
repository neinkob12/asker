class_name RoomSchmuck
extends RefCounted
## Schmuck, Uhren und Goldschmieden (Auftrag 67, nach Grundriss): Theke aus Glasvitrinen, Schmuckwände über Kommoden, Schausäulen, Sessel zum Anprobieren.
## Goldschmieden haben den Werktisch im Raum und Gravuren, der Uhrenladen Wände voller Uhren und Standuhren. Keine Warenfächer.

const LOOKS := [        # Wand, Akzentwand, Boden, Bodenart, Front, Platte, Kommode, Lampe
	["#d9cfc0", "#23314a", "#6e523a", "parkett", "#23314a", "nuss", 0, "lampe_kugel"], ["#d6dbd6", "#1f4d45", "#b7b3a9", "terrazzo", "#1f4d45", "marmor", 1, "lampe_schiene"], ["#dfc9c2", "#7a3141", "#5b4433", "dielen", "#4a2430", "holz", 0, "lampe_kugel"],
	["#cfcfd4", "#2a2a2f", "#8d8d90", "fliesen", "#2a2a2f", "marmor", 1, "lampe_schiene"], ["#ddd0a9", "#8f6a1f", "#7d6146", "parkett", "#5b4320", "nuss", 0, "lampe_schirm"], ["#c9c2d6", "#4b3a6e", "#a39c94", "linoleum", "#4b3a6e", "stein", 1, "lampe_kugel"],
	["#e2ddd2", "#a5674a", "#9d805f", "dielen", "#a5674a", "holz", 0, "lampe_korb"], ["#bfd0d4", "#2d6472", "#77838a", "schach", "#e0ded6", "marmor", 1, "lampe_feld"], ["#d2d6c2", "#59693a", "#8a6b4a", "parkett", "#3f4a2a", "nuss", 0, "lampe_schirm"], ["#e6d9d9", "#b0566a", "#c0b9b2", "terrazzo", "#d6c0c2", "marmor", 1, "lampe_kugel"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.14, 0.26), Vector3(4.6, 5.2, 3.1))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[1])
	var smith := title.contains("Gold")
	var clocks := title.contains("Uhr")
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"accent": lead, "ground2": Color(k[2]).lightened(0.3) if k[3] == "schach" else Color(k[2]).darkened(0.14), "sockel": "holz" if v % 3 == 0 else "", "sockel_c": Color("#5a4030") if v % 2 == 0 else lead.lerp(Color("#5a4030"), 0.4)})
	var case := {"keys": ["schmuckvitrine"], "w": 1.0}
	var c := L.counter({"len": Vector2(1.7, 3.2), "back": 0.24, "face": ["holz", "lack", "latten"][v % 3], "front": Color(k[4]), "top": k[5], "cases": [case, case], "share": 0.7, "where": {"hinten": 2.0, "seite": 2.0, "schraeg": 1.6, "quer": 1.2}})
	L.sign(title, lead.darkened(0.3).lerp(accent, 0.06), Color(0.95, 0.85, 0.6), "blech" if v % 2 == 0 else "holz", 2.4)
	var wall_rack := func(opt: Dictionary) -> Dictionary:
		return L.mod(1.02, 0.18, func(R: RoomLayout, _l: float) -> void: R.m.put("uhrenwand" if clocks else "schmuckwand", Vector3(0, 1.15, 0.004), 0.0, {"scale": Vector3(0.9, 1, 1)} if clocks else {}), {"y": 1.1, "h": 2.15, "front": 0.0, "name": "schmuckwand"}.merged(opt, true))
	if c != null:
		c.items([{"key": "armreifstaender"}, {"key": "schmuckbueste_%d" % (v % 3)}, {"key": "schmuckkaestchen"}, {"key": "standspiegel"}])
		c.back([wall_rack.call({"max": 2}), RetailProps.boards(L, ["silberreihe", "gravuren" if smith else "schmuckreihe_0", "silberreihe"], 1.05, 0.38, {"d": 0.24, "max": 1})])
		c.lamps("lampe_kugel", 2, Rooms.WARM, 0.75, 3.4)

	var chest := func(i: int, opt := {}) -> Dictionary:      # Kommode, darauf Büsten, darüber die Schmuckwand
		return L.mod(1.1, 0.5, func(R: RoomLayout, _l: float) -> void:
			RetailProps.flush(R.m, "kommode_%d" % int(k[6]), Vector3(0, 0, 0.005), {"solid": true})
			for q in 3:
				R.m.put("schmuckbueste_%d" % ((q + i) % 3), Vector3(-0.32 + q * 0.32, 0.835, 0.3), 0.1 * (q - 1), {"scale": 0.95})
			R.m.put("uhrenwand" if (clocks and i % 2 == 0) else "schmuckwand", Vector3(0, 1.22, 0.004), 0.0, {"scale": 0.9})
			R.spot(0.5, 0.6), {"h": 2.15, "front": 0.7, "max": 1, "w": 2.2, "name": "kommode"}.merged(opt, true))
	var glass := func(opt := {}) -> Dictionary:
		return L.piece("schmuckvitrine", {"look": 0.55, "front": 0.7, "h": 1.3, "max": 2, "w": 1.8, "run": Vector2i(1, 2), "more": func(R: RoomLayout, _l: float) -> void:
			R.m.put("schmuckkaestchen" if R.rng.randf() < 0.5 else "schmuckbueste_%d" % (R.rng.randi() % 3), Vector3(-0.2, 0.94, 0.3), 0.2)}.merged(opt, true))
	if smith:
		RetailProps.one_of(L, [L.mod(1.3, 0.72, func(R: RoomLayout, _l: float) -> void:
			RetailProps.flush(R.m, "goldschmiedetisch", Vector3(0, 0, 0.02), {"solid": true})
			R.m.put("hocker", Vector3(0.1, 0, 0.86), 0.2, {"solid": true})
			R.m.put("lochwand", Vector3(0, 1.85, 0.004), 0.0, {"scale": Vector3(0.65, 0.8, 1)}), {"h": 2.25, "front": 0.65, "name": "werktisch"})])
	if clocks:
		RetailProps.one_of(L, [L.piece("standuhr", {"front": 0.5, "look": 0.6})])
	RetailProps.one_of(L, [chest.call(0), wall_rack.call({"y": 1.05})])
	RetailProps.one_of(L, [L.piece("schmucksaeule", {"front": 0.6, "look": 0.6, "h": 2.05, "name": "saeule"})], {"quiet": true})
	var chair := L.mod(1.35, 0.86, func(R: RoomLayout, _l: float) -> void:      # Sessel und kleiner Tisch mit Spiegel
		RetailProps.flush(R.m, "sessel", Vector3(-0.25, 0, 0.05), {"solid": true, "tint": [Color(1.5, 0.9, 0.95), Color(0.9, 1.3, 1.2), Color(1.7, 1.3, 0.8)][v % 3]})
		R.m.put("tisch_rund", Vector3(0.45, 0, 0.32), 0.0, {"solid": true, "scale": Vector3(0.6, 0.9, 0.6)})
		R.m.put("standspiegel", Vector3(0.45, 0.675, 0.3), -0.4)
		R.seat(Vector3(-0.25, 0, 0.5), 0.0), {"h": 1.2, "front": 0.5, "max": 1, "w": 1.4, "name": "sessel"})
	if L.area() > 17.0:
		RetailProps.one_of(L, [chair], {"quiet": true})
	L.walls_with([chest.call(1, {"max": 2}), glass.call(), L.piece("schmucksaeule", {"max": 1, "w": 1.0, "front": 0.6, "h": 2.05}), L.piece("vitrine_alt", {"max": 1, "w": 1.6, "front": 0.65, "look": 0.6}),
		L.piece("standuhr", {"max": 3 if clocks else (1 if v % 3 == 0 else 0), "w": 2.0 if clocks else 0.8, "front": 0.5}), L.piece("spiegel_gross", {"max": 1, "w": 0.9}), L.piece("pflanze_gummibaum", {"max": 1, "front": 0.0, "w": 0.5, "scale": 0.85}), L.piece("pflanze_bogenhanf", {"max": 1, "front": 0.0, "w": 0.5})], {"gap": 0.16, "share": 0.95})
	L.islands([L.mod(1.04, 0.66, func(R: RoomLayout, _l: float) -> void:
		RetailProps.flush(R.m, "schmuckvitrine", Vector3(0, 0, 0.01), {"solid": true})
		R.m.put("schmuckbueste_%d" % (v % 3), Vector3(-0.25, 0.94, 0.33))
		R.m.put("armreifstaender", Vector3(0.2, 0.94, 0.33), 0.2)
		R.spot(0.66, 0.55), {"h": 1.3, "max": 2, "name": "vitrine"}), L.piece("schmucksaeule", {"max": 1, "w": 0.7})], {"n": clampi(int(L.area() / 11.0), 1, 2), "aisle": 0.75})
	L.window([L.mod(1.24, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
		for q in 4:
			R.m.put("schmuckbueste_%d" % ((q + v) % 3), Vector3(-0.42 + q * 0.28, 0.46, -0.19), 0.1 * q - 0.15, {"scale": 0.85}), {"h": 0.85}), L.mod(0.6, 0.36, func(R: RoomLayout, _l: float) -> void: R.m.put("pflanze_bogenhanf", Vector3(0, 0, -0.18), 0.0, {"solid": true}), {"h": 0.75})])
	L.hang([wall_rack.call({"max": 2, "w": 2.6}), L.piece("uhrenwand", {"at": 1.7, "max": 3 if clocks else 0, "w": 4.0}), L.piece("gemaelde_%d" % (v % 8), {"at": 1.7, "max": 1}), L.piece("gemaelde_%d" % ((v + 3) % 8), {"at": 1.7, "max": 1}), L.piece("wandspiegel", {"at": 1.6, "max": 1}),
		L.piece("uhr_%d" % (v % 4), {"at": 2.2, "max": 1}), L.piece("zeiten_%d" % (v % 4), {"at": 1.6, "max": 1}), L.piece("kamera", {"at": 2.55, "max": 1})], 7, 0.2)
	if v % 2 == 0 and L.w > 3.9:
		L.m.put("teppich", Vector3(L.door.x * 0.5, 0.031, L.d * 0.12), PI * 0.5 * (v / 2 % 2), {"tint": Color(0.7 + lead.r * 3.0, 0.7 + lead.g * 3.0, 0.7 + lead.b * 3.0)})
	L.lamps({"key": k[7], "n": 3, "more": 2, "each": 5.5, "color": Rooms.WARM, "energy": 1.05, "reach": 5.5, "opt": {"tint": lead.lerp(Color.WHITE, 0.2)} if k[7] == "lampe_schirm" else {}})
	return L.finish()
