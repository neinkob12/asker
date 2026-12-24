class_name RoomSpielwaren
extends RefCounted
## Spielwarenladen (Auftrag 67, nach Grundriss): bunte Regale mit Spielen, Plüsch, Autos und Bausteinen, Eisenbahntisch, Puppenhaus, Schaukelpferd, Ballkorb,
## Drachen an der Wand, Flugzeuge unter der Decke. Keine Warenfächer.

const GAMES := ["spielreihe_0", "spielreihe_1", "spielreihe_2"]
const SOFT := ["pluschreihe_0", "pluschreihe_1"]
const WHEELS := ["autoreihe", "kloetzereihe"]
const BRIGHT := [Color(0.85, 0.35, 0.25), Color(0.25, 0.5, 0.7), Color(0.9, 0.7, 0.25), Color(0.35, 0.6, 0.4), Color(0.6, 0.4, 0.65)]
const LOOKS := [["#dfd6bd", "#2f6f9a", "#b18a5e", "parkett", "latten", "#c8492f", "holz", "lampe_schirm", "regal_holz"], ["#cfe0dc", "#c4522f", "#a7a298", "linoleum", "lack", "#2f7a7a", "holz", "lampe_kugel", "regal_hell"], ["#e3d2d8", "#3f7a4c", "#c4bdb0", "schach", "kachel", "#d9a93c", "holz", "lampe_schirm", "regal_weiss"],
	["#d4dcea", "#7a4a8f", "#8f6e4c", "dielen", "holz", "#3f6fa0", "holz", "lampe_korb", "regal_holz"], ["#e6dcc6", "#c98a1f", "#9fa39f", "terrazzo", "lack", "#a83a3a", "stein", "lampe_schirm", "regal_hell"], ["#c9dfc8", "#a83f5a", "#b7a98f", "fliesen", "latten", "#4c7a5a", "holz", "lampe_feld", "regal_weiss"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.26, 0.4), Vector3(5.6, 6.6, 3.1))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[1])
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"accent": lead, "ground2": lead.lerp(Color.WHITE, 0.55) if k[3] == "schach" else Color(k[2]).darkened(0.14)})
	var c := L.counter({"len": Vector2(1.6, 2.5), "back": 0.36, "face": k[4], "front": Color(k[5]), "top": k[6]})
	L.sign(title, Color(k[5]).darkened(0.15).lerp(accent, 0.08), Color(1.0, 0.94, 0.78), "holz", 2.5)
	if c != null:
		c.items([{"key": "teddy_gross", "opt": {"scale": 0.7}, "w": 0.36}, {"key": "autoreihe", "opt": {"scale": Vector3(0.55, 1, 1)}, "w": 0.55}, {"key": "flugzeugmodell", "yaw": 0.5}])
		c.back([L.piece(k[8], {"rack": [GAMES, GAMES, GAMES, SOFT, GAMES]})])
	var wall := func(goods: Array, opt := {}) -> Dictionary:
		return L.piece(k[8], {"rack": [GAMES, goods, goods, goods if goods != WHEELS else ["kloetzereihe"], GAMES if goods != GAMES else goods], "look": 0.62, "h": 2.25, "max": 2, "w": 2.4, "run": Vector2i(1, 2), "name": "regal"}.merged(opt, true))
	var train := L.mod(1.3, 0.86, func(R: RoomLayout, _l: float) -> void:
		RetailProps.flush(R.m, "eisenbahntisch", Vector3(0, 0, 0.03), {"solid": true})
		R.spot(0.86, 0.5), {"h": 0.9, "max": 1, "w": 5.0, "name": "eisenbahn"})
	if L.islands([train], {"n": 1, "aisle": 0.8}) == 0:
		RetailProps.one_of(L, [train])
	RetailProps.one_of(L, [wall.call(SOFT)])
	RetailProps.one_of(L, [L.mod(0.95, 0.42, func(R: RoomLayout, _l: float) -> void:
		R.m.put("bank_holz", Vector3(0, 0, 0.2), 0.0, {"solid": true, "scale": Vector3(0.76, 1, 1.1)})
		RetailProps.flush(R.m, "puppenhaus", Vector3(0, 0.46, 0.03))
		R.spot(0.42, 0.55), {"h": 1.5, "front": 0.65, "name": "puppenhaus"})])
	RetailProps.one_of(L, [wall.call(WHEELS)])
	L.walls_with([wall.call(GAMES, {"max": 3}), wall.call(SOFT, {"max": 2}), wall.call(WHEELS, {"max": 2}), wall.call(["heftreihe", "farbtuben", "pinselreihe"], {"max": 1}), L.piece("ballkorb", {"max": 1, "front": 0.4, "w": 1.6}), L.piece("schaukelpferd", {"max": 1, "front": 0.4, "w": 1.6}),
		L.mod(0.7, 0.5, func(R: RoomLayout, _l: float) -> void:
			R.m.put("hocker", Vector3(0, 0, 0.24), 0.0, {"solid": true, "tint": BRIGHT[v % 5]})
			R.m.put("teddy_gross", Vector3(0, 0.445, 0.13), 0.1, {"scale": 0.75}), {"h": 1.1, "front": 0.4, "max": 1, "w": 1.2, "name": "teddy"}),
		L.piece("grabbelkorb", {"max": 1, "front": 0.4, "w": 0.8})], {"gap": 0.1, "share": 0.96})
	L.islands([RetailProps.table(L, "thementisch", [WHEELS, SOFT, ["autoreihe"]], {"max": 2, "w": 2.0}), L.piece("ballkorb", {"max": 1, "w": 0.6}), L.mod(1.36, 0.84, func(R: RoomLayout, _l: float) -> void:
		R.m.put("thementisch", Vector3(0, 0, 0.42), 0.0, {"solid": true})
		R.m.put("puppenhaus", Vector3(-0.2, 0.78, 0.42), 0.0, {"scale": 0.8})
		R.m.put("teddy_gross", Vector3(0.42, 0.78, 0.42), 0.0, {"scale": 0.8})
		R.spot(0.84, 0.55), {"h": 1.7, "max": 1, "w": 1.4, "name": "schautisch"})], {"n": clampi(int(L.area() / 11.0), 1, 4), "aisle": 0.8})
	L.window([L.mod(1.24, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
		RetailProps.flush(R.m, "teddy_gross", Vector3(-0.35, 0.46, -0.34), {"scale": 0.8})
		RetailProps.flush(R.m, "autoreihe", Vector3(0.22, 0.46, -0.3), {"scale": Vector3(0.65, 1, 1)}), {"h": 0.95})])
	L.hang([L.piece("drachen", {"at": 1.95, "max": 1, "w": 5.0}), RetailProps.boards(L, [SOFT, GAMES], 1.35, 0.42, {"max": 3, "w": 3.0}), L.piece("bild_%d" % (v % 8), {"at": 1.7, "max": 1}), L.piece("uhr_%d" % (v % 4), {"at": 2.25, "max": 1}), L.piece("gemaelde_%d" % ((v * 3) % 8), {"at": 1.7, "max": 1}), L.piece("zeiten_%d" % (v % 4), {"at": 1.6, "max": 1})], 7, 0.2)
	if L.h > 2.75:
		for i in 3:
			var p := Vector2(L.door.x * 0.3 + (i - 1) * 1.1, (i - 1) * 1.2)
			if Geometry2D.is_point_in_polygon(p, L.poly) and L._wall_gap(p) > 0.6:
				L.b.box(Vector3(0.006, 0.34, 0.006), Vector3(p.x, L.h - 0.17, p.y), Color(0.75, 0.74, 0.7))      # Faden
				L.m.put("flugzeugmodell", Vector3(p.x, L.h - 0.5, p.y), i * 1.7, {"scale": 1.3, "tint": BRIGHT[(v + i) % 5].lerp(Color.WHITE, 0.3)})
	L.lamps({"key": k[7], "n": 4, "more": 2, "each": 6.5, "color": Color(1.0, 0.94, 0.85), "energy": 1.1, "reach": 6.0, "opt": {"tint": BRIGHT[v % 5]} if k[7] == "lampe_schirm" else {}})
	return L.finish()
