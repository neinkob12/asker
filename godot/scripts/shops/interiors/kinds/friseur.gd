class_name RoomFriseur
extends RefCounted
## Friseur (Auftrag 64, nach Grundriss seit Auftrag 67): Frisierstühle vor Spiegelplätzen mit Platz dahinter, Rückwärtswaschbecken, Trockenhaube, Pflegeregale,
## Frisurenbilder, Warteecke. Drei Arten von Spiegelplatz, zehn Farbwelten; Barbierläden sind dunkel mit Kommoden und Barbierstange.
## Warenfächer: 2 Haarwachs, 3 Shampoo (Schnitt und Rasur gibt es an der Kasse).

@warning_ignore_start("integer_division")

const LOOKS := [        # Wand, Akzentwand, Boden, Bodenart, zweite Bodenfarbe, Stuhl, Theke, Front, Platte
	["#a99c8c", "#4d5b58", "#b4aea2", "schach", "#33332f", "#212123", "#4d3323", "latten", "marmor"], ["#c4cfc8", "#3d6a62", "#a48663", "dielen", "#8c7050", "#6b2126", "#e2ddd2", "lack", "holz"],
	["#d9cbb8", "#9a5a42", "#8b6a4a", "parkett", "#745638", "#4d3321", "#6b4a30", "holz", "marmor"], ["#d8d6d2", "#2b2d33", "#8f8d88", "fliesen", "#84827c", "#c0b6a4", "#2b2d33", "lack", "stein"],
	["#dfc9c4", "#a35c68", "#cfc8bd", "terrazzo", "#b9aea0", "#f0e8e0", "#a35c68", "lack", "marmor"], ["#b9c4cf", "#2f4a68", "#c9c6be", "schach", "#6f8398", "#2f4a68", "#d5cdbb", "latten", "stein"],
	["#cdbf98", "#66683a", "#6f543b", "dielen", "#5d452f", "#2e3a28", "#8c6a44", "latten", "dunkel"], ["#c9bfd0", "#58406b", "#a9a4a6", "klein", "#97929a", "#3a2f45", "#e6e0e6", "lack", "marmor"],
	["#e2dccb", "#d09a3c", "#7f7a70", "terrazzo", "#6f6a60", "#c98a2e", "#30363a", "holz", "holz"], ["#c7d3d4", "#1f5a66", "#b89b74", "parkett", "#a3865f", "#17404a", "#1f5a66", "kachel", "nuss"]]
const BARBER := ["#5b4a3e", "#2a2624", "#8d877c", "schach", "#2a2826", "#5a1f1c", "#3c2417", "holz", "nuss"]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, _accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.28, 0.45), Vector3(5.0, 5.8, 3.1))
	var v := L.style
	var barber := title.contains("Barbier")
	var k: Array = BARBER if barber else LOOKS[(v * 3 + v / 10) % LOOKS.size()]
	var lead := Color(k[1])
	var seat_c := Color(k[5])
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"ground2": Color(k[4]), "accent": lead, "sockel": "holz" if barber else ["", "", "kachel", ""][v % 4], "sockel_c": Color("#3c2417") if barber else lead.lerp(Color(0.8, 0.8, 0.76), 0.35),
		"ceil": Color(0.86, 0.84, 0.8)})
	var c := L.counter({"len": Vector2(1.35, 1.9), "back": 0.3, "face": k[7], "front": Color(k[6]), "top": k[8], "queue": 0.95,
		"where": {"hinten": 1.2, "seite": 2.6, "schraeg": 1.6, "quer": 2.4}})
	L.sign(title, lead.darkened(0.45), Color(0.95, 0.86, 0.66), "holz" if v % 3 != 1 else "blech", 2.0)
	if c != null:
		c.items([{"key": "handtuchstapel"}, {"key": ["pflanze_klein", "strauss_vase", "pflanze_kaktus"][v % 3]}, {"key": "schachteln"}], 2)
		c.back([RetailProps.boards(L, ["haarpflege_%d" % ((v + 1) % 4), "handtuchrollen"] if v % 2 == 0 else ["handtuchrollen", "haarpflege_%d" % (v % 4)], 1.25, 0.4, {"max": 1, "must": true, "board": "wandbord_dunkel" if v % 3 == 0 or barber else "wandbord"})])
		c.lamps("lampe_kugel" if v % 2 == 0 else "lampe_schirm", 1, Rooms.WARM, 0.8, 3.6, {} if v % 2 == 0 else {"tint": lead})

	# Bedienplätze: Spiegel an der Wand, Stuhl davor, der Friseur steht dahinter
	var kind := 1 if barber else v % 3
	var place := func(i: int) -> Dictionary:
		return L.mod(1.26, 1.42, func(R: RoomLayout, _l: float) -> void:
			_mirror(R, kind, i, lead)
			var p := Vector3(0, 0, 1.03)
			R.m.put("frisierstuhl", p, PI, {"tint": seat_c, "solid": true})
			R.seat(p, PI)
			if R.rng.randf() < 0.6:
				R.m.put("haarreste_%d" % ((i + v) % 3), Vector3(R.rng.randf_range(-0.12, 0.12), 0, 1.36), R.rng.randf_range(-3.0, 3.0), {"shadow": false, "scale": 0.8}),
			{"front": 0.55, "max": 1, "w": 3.0, "h": 2.0, "name": "bedienplatz %d" % i, "far": L.door})
	for i in clampi(int(L.area() / 7.0), 2, 5):
		RetailProps.one_of(L, [place.call(i)], {"quiet": i > 0})

	var care := func(ware: int, i: int) -> Dictionary:
		var rows: Array = []
		for q in 5:
			rows.append(["haarpflege_%d" % ((q + ware + i) % 4)])
		if (v + i) % 3 == 0:
			return L.piece("regal_weiss" if v % 2 == 0 else "regal_holz", {"rack": rows, "ware": ware, "look": 0.6, "must": true, "max": 1, "front": 0.65, "name": "pflege %d" % ware})
		if (v + i) % 3 == 1:
			return L.piece("regal_hell_halb", {"rack": rows.slice(0, 3) + [["haarpflege_%d" % ((v + ware) % 4)]], "ware": ware, "look": 0.6, "must": true, "max": 1, "front": 0.65, "sh": 1.2, "mid": 0.8, "h": 1.35, "name": "pflege %d" % ware})
		return RetailProps.boards(L, rows.slice(0, 4).map(func(e: Array) -> String: return e[0]), 0.45, 0.4, {"board": "wandbord_dunkel" if v % 2 == 0 else "wandbord", "ware": ware, "look": 0.6, "must": true, "max": 1, "front": 0.65, "name": "pflege %d" % ware})
	var sit := RetailProps.waiting(L, 2 if L.area() < 26.0 else 3, ["stuhl_schale", "stuhl_holz", "stuhl_bistro"][v % 3], Color(k[5]).lerp(Color(0.8, 0.74, 0.64), 0.55), true, {"near": L.door})
	if v % 4 == 3 and L.area() > 25.0:
		sit = RetailProps.lounge(L, "sofa_%d" % (v % 2), {"near": L.door})
	elif v % 5 == 2:
		sit = L.piece("wartebank", {"near": L.door, "max": 1, "front": 0.55, "more": func(R: RoomLayout, _l: float) -> void:
			for s: float in [-0.45, 0.45]:
				R.seat(Vector3(s, 0, 0.3), 0.0)})
	var chair: String = ["stuhl_schale", "stuhl_holz", "stuhl_bistro"][v % 3]
	var soft := Color(k[5]).lerp(Color(0.8, 0.74, 0.64), 0.55)
	RetailProps.one_of(L, [care.call(3, 0)])
	RetailProps.one_of(L, [sit, RetailProps.waiting(L, 2, chair, soft, true, {"near": L.door}), RetailProps.waiting(L, 2, chair, soft, false, {"near": L.door}), RetailProps.waiting(L, 1, chair, soft, false, {"near": L.door, "front": 0.4})])
	RetailProps.one_of(L, [care.call(2, 1)])
	RetailProps.one_of(L, [L.piece("waschsessel", {"tint": seat_c, "front": 0.3, "far": L.door, "h": 1.1})], {"quiet": L.area() < 24.0})
	if L.area() > 21.0:
		L.islands([RetailProps.table(L, "thementisch", [["haarpflege_0", "haarpflege_2"], "handtuchrollen", ["haarpflege_1", "haarpflege_3"]], {"ware": 3}),
			L.piece("gondel", {"rack": [["haarpflege_0"], ["haarpflege_1"], ["haarpflege_2"], ["haarpflege_3"]], "ware": 2, "sh": 1.3, "look": 0.55, "max": 1})], {"n": 1, "aisle": 0.85})
	var small: Array = [
		L.piece("friseurwagen", {"max": 2, "w": 1.6, "front": 0.0}),
		L.piece("pflanze_gummibaum", {"max": 1, "front": 0.0}),
		L.piece("pflanze_bogenhanf", {"max": 1, "front": 0.0, "w": 0.6}),
		L.piece("waeschekorb_voll", {"max": 1, "front": 0.0, "w": 0.7}),
		L.mod(0.5, 0.36, func(R: RoomLayout, _l: float) -> void:
			RetailProps.flush(R.m, "besen", Vector3(-0.08, 0, 0.01))
			R.m.put("kehrblech", Vector3(0.14, 0, 0.26)), {"max": 1, "front": 0.0, "h": 1.4, "name": "besen"}),
		L.mod(0.66, 0.14, func(R: RoomLayout, _l: float) -> void: R.m.put("umhaenge", Vector3(0, 1.75, 0.004)), {"y": 0.76, "h": 1.8, "max": 1, "front": 0.0, "w": 1.5, "name": "umhaenge"})]
	if not barber:
		small.append(L.piece("trockenhaube", {"tint": Color(0.86, 0.82, 0.74), "max": 1 if L.area() < 30.0 else 2, "run": Vector2i(1, 2), "w": 1.8, "front": 0.45}))
	if L.area() > 28.0:
		small.append(care.call(3, 2).merged({"must": false}, true))
		small.append(L.piece("kommode_%d" % (v % 2), {"max": 1, "front": 0.4, "more": func(R: RoomLayout, _l: float) -> void:
			R.m.put("tischlampe", Vector3(-0.3, 0.835, 0.23))
			RetailProps.flush(R.m, "handtuchstapel", Vector3(0.2, 0.835, 0.1))}))
	L.walls_with(small, {"gap": 0.12, "share": 0.95})
	L.window([L.mod(Vector2(0.62, 1.7), 0.36, func(R: RoomLayout, l: float) -> void:
		if l > 1.3:
			R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
			RetailProps.flush(R.m, "haarpflege_%d" % (v % 4), Vector3(0, 0.46, -0.26))
		else:
			R.m.put("pflanze_bogenhanf", Vector3(0, 0, -0.18), 0.0, {"solid": true}), {"h": 0.75})])
	var pics: Array = [L.piece("barbierstange", {"at": 1.85, "max": 1, "w": 3.0}), L.piece("uhr_%d" % (v % 4), {"at": 2.25, "max": 1}), L.piece("kreide_friseur", {"at": 1.55, "max": 1, "w": 1.6})]
	for i in 5:
		pics.append(L.piece("frisurbild_%d" % ((v + i) % 6), {"at": 1.72, "max": 1, "w": 1.4, "scale": 1.0 + 0.25 * (i % 2)}))
	if not barber and v % 2 == 1:
		pics.append(L.piece("wandspiegel", {"at": 1.6, "max": 1}))
	L.hang(pics, 8, 0.2)
	L.lamps({"key": ["lampe_kugel", "lampe_schiene", "lampe_schirm", "lampe_feld"][v % 4] if not barber else "lampe_schirm", "n": 3, "more": 2, "each": 6.5, "energy": 0.95, "reach": 5.0,
		"color": Rooms.WARM if v % 4 != 3 else Color(1.0, 0.95, 0.88), "opt": {"tint": lead} if v % 4 == 2 or barber else {}, "yaw": PI * 0.5 * (v % 2)})
	return L.finish()


## Spiegelplatz: 0 fertiger Platz mit Lichtrahmen, 1 Kommode mit Spiegel darüber, 2 schwebende Platte mit Spiegel und Lichtleiste.
static func _mirror(R: RoomLayout, kind: int, i: int, lead: Color) -> void:
	if kind == 0:
		R.m.put("spiegelplatz", Vector3(0, 0, 0.004), 0.0, {"solid": true})
		R.m.put("ablage_friseur_%d" % (i % 2), Vector3(0, 0.86, 0.17))
	elif kind == 1:
		R.m.put("kommode_1", Vector3(0, 0, 0.014), 0.0, {"solid": true})
		R.m.put("ablage_friseur_%d" % (i % 2), Vector3(0, 0.835, 0.2))
		R.m.put("wandspiegel", Vector3(0, 1.62, 0.004), 0.0, {"scale": Vector3(1.55, 1.3, 1)})
		R.m.put("leuchtband", Vector3(0, 2.2, 0.014))
	else:
		R.b.box(Vector3(1.2, 0.05, 0.36), Vector3(0, 0.825, 0.185), lead.lerp(Color(0.86, 0.84, 0.8), 0.55))
		R.m.put("wandbord", Vector3(0, 0.855, 0.004), 0.0, {"scale": Vector3(1.2, 1, 1.5)})
		R.b.box(Vector3(0.05, 0.12, 0.3), Vector3(-0.45, 0.745, 0.16), lead.darkened(0.3))
		R.b.box(Vector3(0.05, 0.12, 0.3), Vector3(0.45, 0.745, 0.16), lead.darkened(0.3))
		R.b.solid(Vector3(1.2, 0.17, 0.36), Vector3(0, 0.77, 0.185))
		R.m.put("ablage_friseur_%d" % (i % 2), Vector3(0, 0.86, 0.17))
		for s: float in [-0.29, 0.29]:
			R.m.put("wandspiegel", Vector3(s, 1.55, 0.004), 0.0, {"scale": Vector3(0.98, 1.45, 1)})
		R.m.put("leuchtband", Vector3(0, 2.19, 0.014))
