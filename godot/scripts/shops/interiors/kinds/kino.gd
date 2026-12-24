class_name RoomKino
extends RefCounted
## Kinofoyer (Auftrag 67, nach Grundriss): Theke mit Popcornmaschine und Limospender, darüber Programm und Preise, Saaltüren mit Absperrung, Filmplakate,
## Sitzreihe zum Warten. Warenfächer auf der Theke: 0 Popcorn, 1 Limo, 2 Nachos.

const LOOKS := [["#5a2228", "#2a1a1e", "#5b2a2c", "linoleum", "latten", "#7a2a2a", "dunkel", Color(1.8, 0.7, 0.7)], ["#2f4a58", "#1c2830", "#4a4f58", "schach", "lack", "#c9a24a", "stein", Color(0.7, 1.2, 1.6)], ["#d8c49a", "#6b2f45", "#6b4a36", "parkett", "holz", "#6b2f45", "marmor", Color(1.7, 0.8, 1.1)]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.3, 0.42), Vector3(6.4, 7.4, 3.3))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"accent": Color(k[1]), "ground2": Color("#b9b2a4") if k[3] == "schach" else Color(k[2]).darkened(0.2), "ceil": Color("#6d6a6a")})
	var c := L.counter({"len": Vector2(2.4, 3.6), "back": 0.4, "face": k[4], "front": Color(k[5]), "top": k[6], "where": {"hinten": 1.0, "seite": 3.0, "schraeg": 1.0, "quer": 1.2}})
	L.sign(title, Color(k[1]).darkened(0.1).lerp(accent, 0.1), Color(1.0, 0.86, 0.5), "blech", 2.6)
	if c != null:
		c.items([{"draw": func(R: RoomLayout, _l: float) -> void:
			R.m.put("popcornmaschine", Vector3(0, 0, -0.02))
			R.station(0, 0.6, 0.36, 0.6, 0.35), "w": 0.64}, {"draw": func(R: RoomLayout, _l: float) -> void:
			R.m.put("limospender", Vector3(0, 0, -0.02))
			R.station(1, 0.6, 0.36, 0.6, 0.35), "w": 0.64}, {"draw": func(R: RoomLayout, _l: float) -> void:
			R.m.put("popcorntueten", Vector3(0, 0, 0.12), 0.0, {"scale": 0.7})
			R.station(2, 0.5, 0.36, 0.4, 0.2), "w": 0.5}])
		c.back([L.piece("kinopreistafel", {"at": 1.85, "max": 1, "w": 5.0}), L.piece("regal_metall", {"rack": [["hausreihe_becher"], ["popcorntueten"], ["hausreihe_becher"], ["hausreihe_kartons"]], "max": 2}), L.piece("filmplakat_%d" % ((v + 7) % 8), {"at": 1.7, "max": 1})])
		c.lamps("lampe_kugel", 2, Rooms.WARM, 0.85, 3.8)
	var hall := L.mod(1.8, 0.16, func(R: RoomLayout, _l: float) -> void:
		RetailProps.flush(R.m, "saaltuer", Vector3(0, 0, 0.005), {"solid": true})
		R.spot(0.16, 0.8), {"h": 2.36, "front": 1.2, "max": 2, "w": 3.0, "name": "saaltuer"})
	RetailProps.one_of(L, [hall.merged({"far": L.door}, true)])
	RetailProps.one_of(L, [L.piece("kinosessel", {"tint": k[7], "front": 0.55, "name": "sitzreihe", "more": func(R: RoomLayout, _l: float) -> void:
		for s: float in [-0.58, 0.0, 0.58]:
			R.seat(Vector3(s, 0, 0.36), 0.0)}), RetailProps.waiting(L, 2, "stuhl_polster", k[7], false)])
	var seats := L.piece("kinosessel", {"tint": k[7], "front": 0.55, "max": 2, "w": 1.6, "h": 1.05, "name": "sitzreihe"})
	L.walls_with([hall, seats, L.piece("ticketsaeule", {"max": 1, "front": 0.7, "w": 1.6}), L.piece("spielautomat", {"max": 2, "front": 0.6, "w": 1.6}), L.piece("snackautomat", {"max": 1, "front": 0.7, "w": 1.2}), L.piece("muelleimer", {"max": 1, "front": 0.0, "w": 0.8}), L.piece("pflanze_palme", {"max": 2, "front": 0.0, "w": 0.8, "scale": 0.9}), L.piece("prospektstaender", {"max": 1, "front": 0.4, "w": 0.8})], {"gap": 0.35, "share": 0.88})
	L.islands([L.mod(1.9, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("absperrung", Vector3(0, 0, 0.18), 0.0, {"solid": true, "tint": Color(1.5, 0.6, 0.6)}), {"h": 1.0, "max": 2, "name": "absperrung"}), L.mod(0.8, 0.8, func(R: RoomLayout, _l: float) -> void:
		R.m.put("tisch_rund", Vector3(0, 0, 0.4), 0.0, {"solid": true, "scale": Vector3(0.9, 1.4, 0.9)})
		R.m.put("popcorntueten", Vector3(0, 1.05, 0.4), 0.3, {"scale": 0.5})
		R.spot(0.8, 0.5), {"h": 1.3, "max": 2, "w": 2.0, "name": "stehtisch"})], {"n": 3, "aisle": 0.75})
	L.window([L.mod(Vector2(0.6, 1.4), 0.36, func(R: RoomLayout, _l: float) -> void: R.m.put("pflanze_bogenhanf", Vector3(0, 0, -0.18), 0.0, {"solid": true}), {"h": 0.75})])
	var posters: Array = [L.piece("programmtafel", {"at": 1.95, "max": 1, "w": 8.0}), L.piece("uhr_0", {"at": 2.3, "max": 1, "w": 0.6}), L.piece("feuerloescher", {"at": 1.2, "max": 1, "w": 0.6})]
	for i in 7:
		posters.append(L.piece("filmplakat_%d" % ((v + i) % 8), {"at": 1.7, "max": 1, "w": 3.0}))
	L.hang(posters, 9, 0.22)
	if L.w > 3.9:
		L.m.put("teppich", Vector3(L.door.x * 0.6, 0.031, L.d * 0.2), PI * 0.5, {"tint": Color(2.6, 0.7, 0.6)})
	L.lamps({"key": "lampe_kugel" if v % 2 == 0 else "lampe_schiene", "n": 5, "more": 3, "each": 8.0, "color": Color(1.0, 0.86, 0.66), "energy": 1.35, "reach": 6.4})
	return L.finish()
