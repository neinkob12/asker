class_name RoomSupermarkt
extends RefCounted
## Supermarkt (Auftrag 64, nach Grundriss seit Auftrag 67): offene Kühlwand am Stück, Gänge aus Doppelgondeln, Obst, Brot, Truhen, Kästen, Pfandautomat.
## Acht Farbwelten, davon drei als Bioladen mit Holzregalen und warmem Licht. Warenfächer: Brot 0, Äpfel 1, Milch 2, Fertigsuppe 3.
## `shelf_row`, `stocked` und `cold_wall` nutzen auch Kiosk und Späti.

@warning_ignore_start("integer_division")

const DRY := [["reihe_packungen", "reihe_muesli", "reihe_suppe", "reihe_konserven", "reihe_konserven_b", "reihe_glaeser"],
	["reihe_chips", "reihe_keks", "reihe_chips_b", "reihe_muesli", "reihe_brot"],
	["reihe_saft", "reihe_wasser", "reihe_wein", "reihe_wein_b", "reihe_limo", "reihe_mate", "reihe_dosen_c"]]
const STACK := ["reihe_joghurt", "reihe_ayran", "reihe_kaese", "reihe_wurst", "reihe_eier", "reihe_dosen", "reihe_dosen_b", "reihe_dosen_c"]   # vorn oben eben
const COLD := [["reihe_milch", "reihe_saft", "reihe_eier"], ["reihe_joghurt", "reihe_milch", "reihe_ayran", "reihe_saft"], ["reihe_limo", "reihe_joghurt", "reihe_saft", "reihe_ayran"],
	["reihe_wurst", "reihe_milch", "reihe_kaese", "reihe_joghurt"], ["reihe_joghurt", "reihe_wurst", "reihe_saft", "reihe_kaese"]]


## Ein Fach füllen: Bündel aus `goods` dicht nebeneinander, vorn bündig. `at` = Mitte der vorderen Kante der Stellfläche in den Koordinaten von
## `push`, `room` = lichte Höhe (zu Hohes bleibt draußen), `depth` = Tiefe des Fachs. Jede Sorte steht zweimal nebeneinander.
static func shelf_row(m: ShopModels, goods: Array, at: Vector3, width: float, depth: float, room: float, rng: RandomNumberGenerator) -> void:
	var fit: Array = goods.filter(func(k: String) -> bool:
		var s := ShopModels.size_of(k).size
		return s.y < room - 0.015 and s.z < depth)
	if fit.is_empty():
		return
	# Aus ein paar Zusammenstellungen die, die das Fach am besten füllt; der Rest verteilt sich als Luft zwischen den Bündeln
	var best: Array = []
	var best_len := 0.0
	var best_points := 0.0
	for t in 6:
		var pick: Array = []
		var used := 0.0
		var k := rng.randi() % fit.size()
		var twice := rng.randi() % 2
		for n in 12:
			var key: String = fit[k % fit.size()]
			var need := ShopModels.size_of(key).size.x + 0.004
			if used + need > width + 0.004:
				k += 1                                          # passt nicht mehr: die nächste Sorte versuchen
				twice = 0
				continue
			pick.append(key)
			used += need
			twice += 1
			if twice % 2 == 0 or need > 0.42:                   # breite Bündel nur einmal, sonst steht ein ganzes Fach voll mit einer Sorte
				k += 1
		var kinds := {}
		for key: String in pick:
			kinds[key] = true
		var points := used + 0.14 * kinds.size()                 # lieber drei Sorten mit etwas Luft als ein Fach voll mit einer
		if points > best_points:
			best = pick
			best_len = used
			best_points = points
	var air := maxf(width - best_len, 0.0) / float(best.size())
	var x := -width * 0.5 + air * 0.5
	for key: String in best:
		var box := ShopModels.size_of(key)
		if rng.randf() > 0.05:                                  # ab und zu ist etwas ausverkauft
			var gap := rng.randf_range(0.0, 0.012) if rng.randf() < 0.85 else 0.05
			gap = clampf(gap, 0.0, maxf(depth - box.size.z, 0.0))
			var spot := at + Vector3(x - box.position.x, 0.0, -box.end.z - gap)
			var turn := rng.randf_range(-0.012, 0.012)
			m.put(key, spot, turn, {"shadow": false})
			if key in STACK and box.size.y * 2.0 < room - 0.015 and rng.randf() < 0.82:      # Flaches steht in zwei Lagen
				m.put(key, spot + Vector3(rng.randf_range(-0.003, 0.003), box.size.y, 0.0), turn, {"shadow": false})
		x += box.size.x + 0.004 + air


## Gondel oder Regal der Handels-Modelle mit Ware auf allen Böden (`rows` = von oben nach unten im Wechsel) und Preisschienen.
static func stocked(m: ShopModels, key: String, pos: Vector3, yaw: float, rows: Array, rng: RandomNumberGenerator, opt := {}) -> void:
	var o: Dictionary = opt.duplicate()
	o["solid"] = true
	m.put(key, pos, yaw, o)
	m.push(pos, yaw)
	var marks: Dictionary = ShopModels.info(key).get("marks", {})
	var size := ShopModels.size_of(key)
	var n := 0
	while marks.has("boden%d" % n):
		n += 1
	for i in n:
		var y := float(marks["boden%d" % i][1])
		var top := float(marks["boden%d" % (i + 1)][1]) - 0.03 if i + 1 < n else y + 0.34
		var front := size.end.z - 0.03
		if marks.has("kante%d" % i):
			var e: Array = marks["kante%d" % i]
			front = float(e[2]) - 0.014
			m.put("schiene_%d" % (rng.randi() % 6), Vector3(float(e[0]), float(e[1]), float(e[2]) - 0.004), 0.0, {"shadow": false})
		shelf_row(m, rows[(n - 1 - i) % rows.size()], Vector3(0, y, front), size.size.x - 0.07, front - 0.03, top - y, rng)
	m.pop()


## Offene Kühlwand aus `n` Feldern von 1 m, Mitte `pos` auf der Wand, beide Enden geschlossen.
static func cold_wall(m: ShopModels, pos: Vector3, yaw: float, n: int, tint: Color, rng: RandomNumberGenerator) -> void:
	m.push(pos, yaw)
	for i in n:
		var x := float(i) - float(n - 1) * 0.5
		m.put("kuehlregal", Vector3(x, 0, 0.385), 0.0, {"tint": tint, "solid": true})
		for s in 5:
			var a: Array = ShopModels.info("kuehlregal")["marks"]["boden%d" % (s + 1)]
			var front := 0.385 + float(a[2]) + 0.10
			shelf_row(m, COLD[s], Vector3(x, float(a[1]), front + (0.17 if s == 0 else 0.0)), 0.95, 0.26, 0.29, rng)
	m.put("kuehlregal_ende", Vector3(float(n) * 0.5, 0, 0.385), 0.0, {"tint": tint, "solid": true})
	m.put("kuehlregal_ende", Vector3(-float(n) * 0.5 - 0.034, 0, 0.385), 0.0, {"tint": tint, "solid": true})
	m.pop()


const LOOKS := [        # Boden, Wand, Akzentwand, Farbe des Ladens, Theke, Platte
	["fliese", "#d9d6ca", "", "#8c2a20", "lack", "stahl"], ["stein", "#d2cdb8", "#5f7f58", "#2c6a48", "latten", "holz"], ["zement", "#ccd0cc", "#33536b", "#234f7d", "lack", "dunkel"],
	["terrazzo", "#dccfb0", "#b9772f", "#a8651f", "holz", "stein"], ["diele", "#cfc7b0", "#46594a", "#3f5a44", "latten", "nuss"], ["schach", "#d8d3c4", "#7a2f3c", "#7a2f3c", "kachel", "stahl"],
	["sechs", "#cdd6d2", "#2f6f70", "#2a6c6e", "kachel", "marmor"], ["schiefer", "#d4c8b2", "#54504a", "#c0752a", "holz", "holz"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, _accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, 0.45, Vector3(8.0, 9.0, 3.2))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[3])
	var bio: bool = k[0] in ["stein", "diele", "schiefer"]                 # Holzregale, warmes Licht
	var look := {"floor": k[0], "wall": k[1], "base": ["fliese", "holz", "metro"][v % 3], "base_c": "#" + (lead.darkened(0.12) if v % 2 == 0 else Color("#cfc9b8")).to_html(false), "base_h": [0.95, 1.05, 0.5][v % 3],
		"ceil": "#d9dbda" if not bio else "#5d5a54", "fat": 0.12}
	if k[2] != "":
		look["accent"] = k[2]
	RoomRestaurant.shell(L, look)
	var c := L.counter({"len": Vector2(1.8, 2.7), "back": 0.4, "face": k[4], "front": lead, "top": k[5], "queue": 1.1, "where": {"hinten": 0.5, "seite": 3.0, "schraeg": 1.0, "quer": 2.4}})
	if c != null:
		c.items([{"key": "riegel_reihe", "z": 0.12}, {"key": "los_spender", "z": 0.12}, {"key": "erdnuesse", "z": 0.15}, {"key": "feuerzeug_box", "z": 0.15}, {"key": "korb_broetchen_halb", "z": 0.08, "opt": {"scale": 0.8}}, {"key": "trinkgeldglas", "z": 0.2}], 4)
		c.back([L.piece("tabakregal", {"at": 1.0, "max": 2, "w": 5.0}), L.piece("regal_holz", {"rows": [["reihe_schnaps", "reihe_schnaps_b", "reihe_wein"], ["reihe_wein_b", "reihe_wein"]], "w": 2.0}),
			L.piece("karton_zu", {"max": 1, "w": 0.6})])
	L.sign(title, lead.darkened(0.2), Color(0.96, 0.92, 0.82), "blech" if not bio else "holz", 3.0)
	# Wände: Kühlwand am Stück, Brot, hohe Regale, Tiefkühltruhe, Kästen, Pfand
	var dry := "regal_holz" if bio else "gondel_hoch"
	var tall := func(i: int) -> Array: return [DRY[i % 3], DRY[(i + 1) % 3]]
	var cold := func(n: int, must: bool) -> Dictionary: return L.mod(n + 0.08, 0.85, func(R: RoomLayout, _l: float) -> void:
		cold_wall(R.m, Vector3.ZERO, 0.0, n, lead, R.rng)
		R.station(2, n - 0.1, 0.72, 1.5, 1.0)
		R.spot(0.86, 0.7, "browse", -n * 0.25)
		if n > 2:
			R.spot(0.86, 0.7, "browse", n * 0.28)
		RoomKit.lamp(R.root, R.m.at() * Vector3(0, 1.75, 1.25), Color(0.85, 0.95, 1.0), 0.7, 3.4), {"must": must, "max": 1, "h": 2.05, "name": "kuehlwand", "front": 0.85, "far": L.door})
	var done := false
	for n: int in [5, 4, 3, 2]:
		if not done and n <= int(L.area() / 11.0):
			L.walls_with([cold.call(n, true)], {"share": 0.0})
			done = RoomRestaurant.has(L, "kuehlwand")
			if not done and n > 2:
				L.missing.erase("kuehlwand")
	var fruit := L.mod(2.04 if L.area() > 55.0 else 1.02, 0.80, func(R: RoomLayout, l: float) -> void:
		var two := l > 1.5
		R.m.put("obststand_a", Vector3(0.51 if two else 0.0, 0, 0.37), 0.0, {"solid": true})
		if two:
			R.m.put(["obststand_c", "obststand_b"][v % 2], Vector3(-0.51, 0, 0.37), 0.0, {"solid": true})
		R.station(1, 0.9, 0.78, 0.5, 0.75, 0.51 if two else 0.0)
		R.spot(0.80, 0.6, "browse", 0.51 if two else 0.0), {"h": 1.1, "must": true, "max": 1, "name": "obst", "near": L.door, "front": 0.7})
	L.walls_with([fruit, L.piece("brotregal_markt", {"must": true, "max": 1, "ware": 0, "look": 0.6, "sh": 1.5, "name": "brot"}),
		L.piece(["obststand_b", "obststand_c"][v % 2], {"max": 1, "w": 1.4, "front": 0.7}),
		L.piece(dry, {"rows": tall.call(v), "w": 2.4, "max": 4, "run": Vector2i(1, 3), "look": 0.62}), L.piece(dry, {"rows": tall.call(v + 1), "w": 2.4, "max": 4, "run": Vector2i(1, 3), "look": 0.62}),
		L.piece("kuehltruhe", {"max": 2, "w": 2.0, "run": Vector2i(1, 2), "look": 0.65}), L.piece("getraenkewand", {"max": 3, "w": 1.6, "run": Vector2i(1, 2), "look": 0.62}),
		L.piece("pfandautomat", {"max": 1, "w": 2.6 if not bio else 0.6, "look": 0.6}), L.piece("zeitungswand", {"max": 1, "w": 1.4, "look": 0.6}), L.piece("wagenreihe", {"max": 1, "w": 1.4}),
		L.piece("korb_stapel", {"must": true, "max": 2, "w": 1.0, "near": L.door, "front": 0.4}), L.piece("lotto_aufsteller", {"max": 1, "w": 0.6}), L.piece("suesswarenstaender", {"max": 1, "w": 1.0}),
		L.piece("leergut", {"max": 1, "w": 0.4}), L.piece("feuerloescher", {"at": 1.0, "max": 1, "w": 0.3})], {"gap": 0.04, "share": 0.97})
	# Gänge aus Doppelgondeln: erst die langen Reihen, dann die kurzen
	var rows := 0
	var most := clampi(int(L.area() / 11.0), 3, 7)
	var turn: float = 0.0 if L.w > L.d * 1.15 or v % 3 == 1 else PI * 0.5          # alle Gänge in einer Richtung
	for yaw: float in [turn, PI * 0.5 - turn]:
		for n: int in [4, 3, 2]:
			for gap: float in [0.86, 0.72]:
				while rows < most and L.islands([_aisle(L, n, (rows + v) % 3)], {"n": 1, "aisle": gap, "yaws": [yaw], "wall": 0.9}) > 0:
					rows += 1
	if rows < 2:
		rows += L.islands([_aisle(L, 1, v % 3)], {"n": 2, "aisle": 0.74})
	if rows == 0:
		L.walls_with([L.piece("gondel", {"rows": DRY, "ware": 3, "must": true, "max": 1, "look": 0.6})], {"share": 0.0})
	L.islands([L.piece("suesswarenstaender", {"max": 1}), L.piece("korb_stapel", {"max": 1})], {"n": 1, "aisle": 0.8})
	L.window([RoomRestaurant.sill(lead, ["glas_gurken", "orange", "packung_nudeln", "pflanze_klein", "apfel", "flasche_wein_rot"])])
	L.hang([L.piece("uhr_%d" % (v % 4), {"at": 2.3, "max": 1})] + [6, 11, 9, 8].map(func(i: int) -> Dictionary: return L.piece("plakat_%02d" % ((i + v) % 12), {"at": 1.8, "max": 1})), 5)
	# Licht: durchgehende Bänder aus Röhren, drei davon leuchten wirklich
	if bio:
		L.lamps({"key": "lampe_schirm", "n": 4, "more": 4, "each": 6.0, "color": Color(1.0, 0.84, 0.62), "energy": 1.9, "reach": 6.5, "opt": {"tint": lead}})
	else:
		tubes(L, Color(0.93, 0.96, 1.0), 2.0)
	return L.finish()


## Gang aus `n` Doppelfeldern, an der Stirn ein Aufsteller. Fach 3 auf beiden Seiten.
static func _aisle(L: RoomLayout, n: int, shift: int) -> Dictionary:
	return L.mod(float(n) + 0.02, 0.86, func(R: RoomLayout, _l: float) -> void:
		for i in n:
			var x := i - (n - 1) * 0.5
			stocked(R.m, "gondel", Vector3(x, 0, 0.43), 0.0, [DRY[(i + shift) % 3], DRY[(i + shift + 1) % 3]], R.rng)
			stocked(R.m, "gondel", Vector3(x, 0, 0.43), PI, [DRY[(i + shift + 2) % 3], DRY[(i + shift) % 3]], R.rng)
		R.station(3, n - 0.1, 0.86, 1.3, 0.85)
		R.spot(0.86, 0.55, "browse", -n * 0.2)
		R.m.push(Vector3(0, 0, 0.43), PI)
		R.station(3, n - 0.1, 0.43, 1.3, 0.85)
		R.spot(0.43, 0.55, "browse", -n * 0.2)
		R.m.pop()
		if n > 1:
			R.m.put(["markt_tafel_vorrat", "markt_tafel_getraenke", "markt_tafel_vorrat"][shift], Vector3(0, R.h, 0.43)), {"h": 1.55, "name": "gang", "ends": 0.75})


## Lichtbänder aus Röhren im Raster; `energy` gilt für drei Lichter an den freiesten Stellen.
static func tubes(L: RoomLayout, color: Color, energy: float, step := 2.5, key := "lampe_roehre") -> void:
	var at: Array[Vector2] = []
	var nx := maxi(1, int(round(L.w / step)))
	var nz := maxi(1, int(L.d / 1.5))
	for ix in nx:
		for iz in nz:
			var p := Vector2(-L.w * 0.5 + (ix + 0.5) * L.w / nx, -L.d * 0.5 + (iz + 0.5) * L.d / nz)
			if Geometry2D.is_point_in_polygon(p, L.poly) and L._wall_gap(p) > 0.68:
				at.append(p)
	for i in at.size():
		var lit := i % maxi(1, int(ceil(at.size() / 4.0))) == int(ceil(at.size() / 4.0)) / 2
		L.m.lamp(L.root, key, Vector3(at[i].x, L.h - 0.01, at[i].y), color, energy if lit else 0.0, 7.0, {"shadow": false}, PI * 0.5)
