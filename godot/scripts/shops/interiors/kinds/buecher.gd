class_name RoomBuecher
extends RefCounted
## Buchladen (Auftrag 64, nach Grundriss seit Auftrag 67): hohe Regale an den Wänden, Regalgänge in der Mitte, Büchertische mit Neuem, Leseecke mit Sessel und
## Stehlampe, Zeitungen, Karten. Comicladen (bunt, Hefte vorn, Plakate) und Antiquariat (dunkel, Truhen, Globus). Warenfächer: 0 Zeitung, 1 Krimi, 2 Stadtplan.

const LOOKS := [        # Wand, Akzentwand, Boden, Bodenart, Theke, Front, Platte, Lampe, Lampenfarbe, Sessel, Halbregal
	["#ccb899", "#5a3a2a", "#735238", "dielen", "holz", "#6b472e", "holz", "lampe_schirm", "#1f4533", "#d98a5a", "regal_holz_halb"],
	["#d8d4e0", "#d2452f", "#6f7278", "linoleum", "lack", "#2a2d38", "stein", "lampe_schiene", "#ffffff", "#3a78b0", "regal_hell_halb"],
	["#e0d3bd", "#c9803a", "#a07c56", "parkett", "latten", "#b9874f", "holz", "lampe_korb", "#ffffff", "#c9803a", "regal_hell_halb"],
	["#85998a", "#2f4a3c", "#5c432e", "dielen", "holz", "#2f4a3c", "nuss", "lampe_schirm", "#c9a13a", "#7fa58c", "regal_holz_halb"],
	["#c2cad0", "#33506b", "#8a857c", "fliesen", "lack", "#33506b", "holz", "lampe_kugel", "#ffffff", "#4a6f94", "regal_hell_halb"],
	["#a8805f", "#3f2a20", "#4d3524", "parkett", "holz", "#3f2718", "dunkel", "lampe_schirm", "#6b2a22", "#8f4a38", "regal_holz_halb"],
	["#e3dccd", "#7a3a4a", "#94714e", "dielen", "latten", "#7a3a4a", "marmor", "lampe_kugel", "#ffffff", "#a85a6c", "regal_holz_halb"]]
const FRONTS := ["buchfront_0", "buchfront_1", "buchfront_2"]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.4, 0.6), Vector3(5.0, 5.8, 3.1))
	var v := L.style
	var comic := title.contains("Comic")
	var old := title.contains("Antiquariat")
	var k: Array = LOOKS[1] if comic else (LOOKS[5] if old else LOOKS[[0, 2, 3, 4, 6][v % 5]])
	var lead := Color(k[1])
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"accent": lead, "sockel": "holz" if old or v % 3 == 0 else "", "sockel_c": lead.lerp(Color("#4a3322"), 0.5)})
	var c := L.counter({"len": Vector2(1.5, 2.4), "back": 0.36, "face": k[4], "front": Color(k[5]), "top": k[6], "till": "kasse_alt" if old else "kasse", "where": {"hinten": 1.8, "seite": 2.4, "schraeg": 1.2, "quer": 1.6}})
	L.sign(title, accent.darkened(0.35).lerp(lead.darkened(0.45), 0.6), Color(0.96, 0.9, 0.74), "blech" if comic else "holz")
	if c != null:
		c.items([{"key": "lesezeichen", "z": 0.12}, {"key": "buchstapel_%d" % (v % 6)}, {"key": "buchtuete", "opt": {"scale": 0.9}}, {"key": "globus" if old else "pflanze_klein"}])
		c.back([RetailProps.boards(L, ["buchreihe_%d" % (v % 10), "buchfront_%d" % (v % 3), "buchreihe_%d" % ((v + 4) % 10)], 1.15, 0.4, {"max": 1, "must": true, "board": "wandbord_dunkel" if old or v % 2 == 0 else "wandbord"}),
			L.piece("plakat_10", {"at": 1.7, "max": 1})])
		c.lamps(k[7] if k[7] != "lampe_schiene" else "lampe_kugel", 1, Rooms.WARM, 0.9, 4.0, {"tint": Color(k[8])} if k[7] == "lampe_schirm" else {})
	var rows := func(front: Array) -> Array:
		var out: Array = []
		for i in 6:
			out.append(FRONTS if front.has(i) else ["buchreihe_%d" % L.rng.randi_range(0, 9)])
		return out
	var tall := func(front: Array, ware: int, opt := {}) -> Dictionary:
		var q := {"rack": rows.call(front), "front": 0.75, "run": Vector2i(2, 4), "w": 3.0, "name": "buchregal"}
		if ware >= 0:
			q.merge({"ware": ware, "look": 0.62, "max": 1, "mid": 1.25, "name": "buchregal %d" % ware}, true)
		else:
			q["look"] = 0.62
		q.merge(opt, true)
		if v % 2 == 0 and not comic:
			q["more"] = func(R: RoomLayout, _l: float) -> void: R.m.put("leiterstange", Vector3(0, 2.505, 0.372))
		return L.piece("buchregal", q)
	var half := func(i: int, ware: int) -> Dictionary:
		return L.piece(k[10], {"rack": rows.call([2] if comic else [0] if i == 1 else []).slice(0, 3), "h": 1.36, "front": 0.7, "w": 1.5, "max": 1 if ware >= 0 else 3, "name": "halbregal", "more": func(R: RoomLayout, _l: float) -> void:
			for q in 3:
				var at := Vector3(-0.31 + q * 0.31, 1.088 if String(k[10]) == "regal_holz_halb" else 1.038, 0.17)
				if q == 1 and i == 1 and not comic:
					R.m.put("globus", at, 0.4)
				else:
					R.m.put("buch_staender_%d" % ((i * 3 + q + v) % 8), at, R.rng.randf_range(-0.12, 0.12))
			R.m.put("bild_%d" % ((i * 3 + v) % 8) if not comic else "filmplakat_%d" % ((i * 3 + v) % 8), Vector3(0, 1.85, 0.006), 0.0, {"scale": 0.75} if comic else {})
			if ware >= 0:
				R.station(ware, 0.95, 0.34, 1.2, 0.9)
			R.spot(0.34, 0.65)}).merged({"h": 2.25}, true)
	RetailProps.one_of(L, [tall.call([3], 1)])
	RetailProps.one_of(L, [L.piece("zeitungsstaender", {"ware": 0, "look": 0.66, "sh": 1.1, "mid": 0.8, "near": L.door, "front": 0.7})])
	RetailProps.one_of(L, [half.call(0, 2)])
	var nook := L.mod(1.35, 1.02, func(R: RoomLayout, _l: float) -> void:
		R.m.put("teppich", Vector3(0, 0.031, 0.51), 0.0, {"tint": [Color(1.5, 0.75, 0.6), Color(0.8, 1.1, 1.2), Color(1.1, 1.3, 0.8)][v % 3], "scale": Vector3(0.78, 1, 1.0)})
		R.m.put("sessel", Vector3(-0.2, 0, 0.5), 0.2, {"tint": Color(k[9]).lightened(0.2), "solid": true})
		R.seat(Vector3(-0.2, 0, 0.6), 0.2)
		R.m.lamp(R.root, "stehlampe", Vector3(0.44, 0, 0.26), Color(1.0, 0.78, 0.5), 0.6, 2.6)
		R.m.put("buchstapel_3", Vector3(0.46, 0, 0.72), 0.7)
		R.m.put("buchstapel_5", Vector3(0.44, RetailProps.mark("buchstapel_3", "oben").y, 0.72), 0.2), {"h": 1.6, "front": 0.4, "max": 1, "far": L.door, "name": "leseecke"})
	RetailProps.one_of(L, [nook], {"quiet": L.area() < 24.0})
	var list: Array = [tall.call([], -1), tall.call([3], -1), tall.call([2, 4], -1), half.call(1, -1), half.call(2, -1),
		L.piece("buchregal_schmal", {"rack": rows.call([]).map(func(_e: Array) -> Array: return []), "max": 0}),
		L.piece("buchleiter", {"max": 1, "w": 0.6, "front": 0.2, "h": 2.45}), L.piece("pflanze_gummibaum", {"max": 1, "front": 0.0, "w": 0.7}), L.piece("schirmstaender", {"max": 1, "front": 0.0, "w": 0.5}), L.piece("tritthocker", {"max": 1, "front": 0.0, "w": 0.5})]
	if old:
		list.append_array([L.piece("vitrine_alt", {"max": 1, "w": 2.0}), L.piece("bilderstapel", {"max": 1, "front": 0.4}), L.piece("troedelkiste_0", {"max": 1, "front": 0.4})])
	L.walls_with(list, {"gap": 0.05, "share": 0.98})
	var isle: Array = [_table(L, v, 0), _double(L, rows, k[10]), _double(L, rows, k[10]), L.piece("kartenstaender", {"max": 1, "w": 0.7, "aisle": 0.8})]
	if comic:
		isle.append(L.piece("plattenkiste", {"max": 2, "w": 1.4}))
	if L.area() > 30.0:
		isle.append(_table(L, v, 5))
	L.islands(isle, {"n": clampi(int(L.area() / 8.0), 1, 5), "aisle": 0.85})
	L.window([L.mod(Vector2(0.7, 2.0), 0.36, func(R: RoomLayout, l: float) -> void:
		var n := maxi(int(l / 1.25), 1)
		if l < 1.25:
			R.m.put("tritthocker", Vector3(0, 0, -0.21), 0.0, {"solid": true})
			R.m.put("buch_staender_%d" % (v % 8), Vector3(0, 0.44, -0.18))
			return
		for q in n:
			var x := (q - (n - 1) * 0.5) * 1.24
			R.m.put("bank_holz", Vector3(x, 0, -0.19), 0.0, {"solid": true})
			for i in 5:
				R.m.put("buch_staender_%d" % ((i * 3 + q + v) % 8), Vector3(x - 0.44 + i * 0.22, 0.46, -0.18), R.rng.randf_range(-0.1, 0.1)), {"h": 0.75})])
	var pics: Array = [L.piece("kreide_buch", {"at": 1.6, "max": 1}), L.piece("uhr_%d" % (v % 4), {"at": 2.2, "max": 1}), L.piece("weltkarte", {"at": 1.8, "max": 0 if comic else 1})]
	for i in 3:
		pics.append(L.piece(("filmplakat_%d" % ((v + i * 2) % 8)) if comic else ("bild_%d" % ((v + i * 3) % 8)) if not old else ("gemaelde_%d" % (i * 2)), {"at": 1.75, "max": 1}))
	L.hang(pics, 6, 0.2)
	L.lamps({"key": k[7], "n": 3, "more": 2, "each": 7.5, "energy": 1.0, "reach": 5.5, "opt": {"tint": Color(k[8])} if k[7] == "lampe_schirm" else {}, "yaw": PI * 0.5 * (v % 2)})
	return L.finish()


## Büchertisch: Stapel mit den Titeln nach oben, dazwischen Ständer, unten Nachschub.
static func _table(L: RoomLayout, v: int, off: int) -> Dictionary:
	return L.mod(1.44, 0.94, func(R: RoomLayout, _l: float) -> void:
		R.m.push(Vector3(0, 0, 0.47))
		R.m.put("buechertisch", Vector3.ZERO, 0.0, {"solid": true})
		for r in 3:
			for q in 6:
				var at := Vector3(-0.55 + q * 0.22, 0.74, -0.29 + r * 0.285)
				if r == 0 and q % 2 == 0:
					R.m.put("buch_staender_%d" % ((q + v + off) % 8), at + Vector3(0, 0, 0.03), R.rng.randf_range(-0.1, 0.1))
				else:
					R.m.put("novitaet_%d" % ((v + off + r * 5 + q) % 12), at, R.rng.randf_range(-0.06, 0.06))
		R.m.put("schild_neu", Vector3(0, 0.76, 0.452), 0.0, {"scale": 0.8})
		for q in 4:
			R.m.put("buchstapel_%d" % ((q + v) % 6), Vector3(-0.45 + q * 0.3, 0.164, 0.05), R.rng.randf_range(-0.3, 0.3))
		R.m.pop()
		R.spot(0.94, 0.55), {"h": 1.0, "max": 1, "w": 2.4, "name": "buechertisch"})


## Regalgang: zwei halbhohe Regale Rücken an Rücken.
static func _double(L: RoomLayout, rows: Callable, key: String) -> Dictionary:
	return L.mod(Vector2(1.02, 2.06), 0.66, func(R: RoomLayout, l: float) -> void:
		var n := maxi(int(l / 1.0), 1)
		for i in n:
			var x := (i - (n - 1) * 0.5) * 1.0
			for side in 2:
				RetailProps.rack(R.m, key, Vector3(x, 0, 0.33 + (0.005 if side == 0 else -0.005)), PI * side, (rows.call([1]) as Array).slice(0, 3), R.rng)
				for q in 3:
					R.m.put("buch_staender_%d" % ((i * 3 + q + side) % 8), Vector3(x - 0.3 + q * 0.3, 1.09 if key == "regal_holz_halb" else 1.04, 0.33 + (0.16 if side == 0 else -0.16)), PI * side)
		R.spot(0.66, 0.6), {"h": 1.36, "max": 2, "w": 2.0, "name": "regalgang"})
