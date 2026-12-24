class_name RoomHotel
extends RefCounted
## Hotelempfang (Auftrag 67, nach Grundriss): Rezeption mit Schlüsselfächern und Glocke, Sitzgruppe, Gepäckwagen, Standuhr. Das Hotel ist dunkel und
## gediegen, die Herberge hell mit Brett für Ausflüge, Automat und langem Tisch. Keine Warenfächer.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, _accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.22, 0.34), Vector3(6.4, 7.0, 3.2))
	var v := L.style
	var hostel := title.contains("Herberge")
	var lead := Color("#c4622c") if hostel else Color("#4a2230")
	RetailProps.look(L, Color("#d9dccb") if hostel else Color("#d3c3a8"), Color("#a98660") if hostel else Color("#5d4030"), "dielen" if hostel else "parkett", {"accent": lead, "sockel": "" if hostel else "holz", "sockel_c": Color("#4a3122")})
	var c := L.counter({"len": Vector2(1.9, 3.2), "back": 0.24, "face": "latten" if hostel else "holz", "front": Color("#b98a58") if hostel else Color("#4a2e20"), "top": "holz" if hostel else "marmor", "where": {"hinten": 3.0, "seite": 2.0, "schraeg": 1.0, "quer": 0.8}})
	L.sign(title, Color("#7a3418") if hostel else Color("#2e161e"), Color(0.95, 0.85, 0.6), "holz" if hostel else "blech", 2.8)
	if c != null:
		c.items([{"key": "rezeptionsglocke", "z": 0.16}, {"key": "tischlampe"}, {"key": "heftreihe", "opt": {"scale": 0.5}, "w": 0.5}, {"key": "pflanze_klein"}])
		c.back([L.piece("schluesselfaecher", {"at": 1.55, "max": 2, "w": 4.0}), L.piece("uhr_1", {"at": 2.0, "max": 1}), L.piece("uhr_3", {"at": 2.0, "max": 1})])
		c.lamps("lampe_kugel", 2, Rooms.WARM, 0.8, 3.6)
	var tint := Color(0.9, 1.5, 1.4) if hostel else Color(1.8, 0.9, 0.9)
	RetailProps.one_of(L, [RetailProps.lounge(L, "sofa_0" if hostel else "sofa_1"), RetailProps.waiting(L, 2, "stuhl_polster", tint, true)])
	RetailProps.one_of(L, [L.piece("gepaeckwagen", {"front": 0.4, "name": "gepaeck"})])
	var chairs := func(opt := {}) -> Dictionary:      # zwei Sessel am Tischchen mit Stehlampe
		return L.mod(2.3, 0.9, func(R: RoomLayout, _l: float) -> void:
			for s: float in [-1.0, 1.0]:
				RetailProps.flush(R.m, "sessel", Vector3(s * 0.72, 0, 0.05), {"solid": true, "tint": tint})
				R.seat(Vector3(s * 0.72, 0, 0.5), 0.0)
			R.m.put("tisch_rund", Vector3(0, 0, 0.42), 0.0, {"solid": true, "scale": Vector3(0.6, 0.8, 0.6)})
			R.m.put("tischlampe", Vector3(0, 0.6, 0.42), 0.0, {"scale": 0.8})
			R.m.put("gemaelde_%d" % ((v + 3) % 8), Vector3(0, 1.75, 0.004)), {"h": 2.2, "front": 0.5, "max": 1, "w": 3.0, "name": "sessel"}.merged(opt, true))
	if hostel:
		RetailProps.one_of(L, [L.piece("snackautomat", {"front": 0.7, "look": 0.6, "name": "automat"})])
		RetailProps.one_of(L, [L.mod(1.8, 0.78, func(R: RoomLayout, _l: float) -> void:
			R.m.put("bank_eckig", Vector3(0, 0, 0.3), 0.0, {"solid": true}), {"h": 1.0, "max": 1, "name": "bank"})], {"quiet": true})
	else:
		RetailProps.one_of(L, [chairs.call()], {"quiet": true})
		RetailProps.one_of(L, [L.piece("standuhr", {"front": 0.4, "name": "standuhr"})])
	L.walls_with([L.piece("prospektstaender", {"max": 2, "front": 0.5, "w": 1.6}), chairs.call(), L.piece("koffer_0", {"max": 1, "front": 0.2, "w": 1.0}), L.piece("koffer_1", {"max": 1, "front": 0.2, "w": 1.0}), L.piece("pflanze_palme", {"max": 2, "front": 0.0, "w": 1.2, "scale": 0.9}), L.piece("pflanze_gummibaum", {"max": 2, "front": 0.0}),
		L.piece("kommode_%d" % (1 if hostel else 0), {"max": 2, "front": 0.4, "w": 1.6, "h": 1.4, "more": func(R: RoomLayout, _l: float) -> void:
			R.m.put("tischlampe", Vector3(-0.3, 0.835, 0.24))
			R.m.put("pflanze_klein", Vector3(0.25, 0.835, 0.24))}), L.piece("stehlampe", {"max": 2, "front": 0.0, "w": 0.9}), L.piece("wasserspender", {"max": 1, "front": 0.4, "w": 0.8}), L.piece("spiegel_gross", {"max": 1, "w": 0.9})], {"gap": 0.3, "share": 0.9})
	if hostel:
		L.islands([L.mod(1.7, 1.9, func(R: RoomLayout, _l: float) -> void:      # langer Tisch für alle
			R.m.put("tisch_lang", Vector3(0, 0, 0.95), 0.0, {"solid": true})
			for s: float in [-0.45, 0.45]:
				R.m.put("stuhl_holz", Vector3(s, 0, 0.36), 0.05, {"solid": true})
				R.m.put("stuhl_holz", Vector3(s, 0, 1.54), PI + 0.05, {"solid": true})
				R.seat(Vector3(s, 0, 0.36), 0.0)
			R.m.put("becherturm", Vector3(0.1, 0.75, 0.95), 0.3), {"h": 1.2, "max": 1, "name": "tisch"})], {"n": 1, "aisle": 0.7})
	else:
		L.islands([L.mod(1.5, 1.5, func(R: RoomLayout, _l: float) -> void:
			R.m.put("teppich", Vector3(0, 0.031, 0.75), 0.0, {"tint": Color(2.4, 0.9, 0.8)})
			R.m.put("tisch_rund", Vector3(0, 0, 0.75), 0.0, {"solid": true})
			R.m.put("pflanze_klein", Vector3(0, 0.75, 0.75), 0.0, {"scale": 1.4}), {"h": 1.4, "max": 1, "name": "mitte"})], {"n": 1, "aisle": 0.6})
	L.window([L.mod(Vector2(0.6, 1.4), 0.36, func(R: RoomLayout, _l: float) -> void: R.m.put("pflanze_gummibaum", Vector3(0, 0, -0.18), 0.0, {"solid": true, "scale": 0.7}), {"h": 0.95})])
	L.hang([L.piece("gemaelde_%d" % (v % 8), {"at": 1.75, "max": 1, "w": 2.0}), L.piece("gemaelde_%d" % ((v + 5) % 8), {"at": 1.75, "max": 1, "w": 2.0}), L.piece("reiseplakat_1", {"at": 1.7, "max": 1 if hostel else 0}), L.piece("reiseplakat_6", {"at": 1.7, "max": 1 if hostel else 0}), L.piece("weltkarte", {"at": 1.75, "max": 1 if hostel else 0, "w": 5.0}),
		L.piece("pinnwand", {"at": 1.7, "max": 1 if hostel else 0, "w": 3.0}), L.piece("wandspiegel", {"at": 1.65, "max": 1}), L.piece("bild_%d" % (v % 8), {"at": 1.7, "max": 1}), L.piece("feuerloescher", {"at": 1.2, "max": 1})], 8, 0.25)
	L.lamps({"key": "lampe_korb" if hostel else "lampe_schirm", "n": 4, "more": 2, "each": 8.0, "color": Rooms.WARM, "energy": 1.15, "reach": 6.2, "opt": {} if hostel else {"tint": Color(0.75, 0.62, 0.35)}})
	return L.finish()
