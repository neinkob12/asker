class_name RoomSupermarkt
extends RefCounted
## Supermarkt (Auftrag 64): hinten die offene Kühlwand, zwei Gondelgänge mit gefüllten Fächern, rechts Brot, Eistruhe und Kästen, vorn die Obstinsel,
## das Kassenband mit Naschregal und Zeitungen, Wagenreihe, Körbe, Pfandautomat. Alles aus ShopModels; Warenfächer: Brot 0, Äpfel 1, Milch 2, Fertigsuppe 3.
## `shelf_row`, `stocked` und `cold_wall` nutzen auch Kiosk und Späti.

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


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(8.0)
	var d := RoomKit.depth(9.0)
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = 0.45
	var v := rng.randi() % 3
	var lead: Color = [Color("#8c2a20"), Color("#2c6a48"), Color("#234f7d")][v]
	m.shell(root, w, d, h, {
		"floor": {"art": 1, "farbe1": Color("#a9a8a2"), "farbe2": Color("#9d9c96"), "fuge": Color("#67645c"), "mass": Vector2(0.6, 0.6), "rau": 0.24},
		"wall": {"art": 0, "farbe1": Color("#dfe0dc"), "farbe2": Color("#d2d4d0"), "sockel_art": 0, "sockel_h": 1.05, "sockel1": lead.darkened(0.25), "sockel2": lead.darkened(0.38), "fett": 0.12},
		"ceil": {"art": 4, "farbe1": Color("#d9dbda"), "farbe2": Color("#cfd1d0"), "fuge": Color("#85888a"), "mass": Vector2(0.62, 0.62)},
		"trim": Color("#3a3c3e"), "weg": 1.9}, rng)
	var st: Array = []
	var sp: Array = []
	var left := -w * 0.5
	var right := w * 0.5
	var back := -d * 0.5
	# Kühlwand an der Rückwand
	var cold := mini(6, int(w - 1.0))
	cold_wall(m, Vector3(maxf(-0.55, left + float(cold) * 0.5 + 0.05), 0, back), 0.0, cold, lead, rng)
	for x: float in ([-2.05, 0.95, 1.95] if cold == 6 else [-1.9, 0.1, 1.1]):
		RoomProps2.station(st, Vector3(x, 0.0, back + 0.4), 0.0, 0.32, 1.0, 1.4, 2, 1.0)
		RoomProps2.spot(sp, Vector3(x, 0.0, back + 0.4), 0.0, 0.42, 0.75)
	# Zwei Gänge: je drei Doppelfelder, davor Kartons und Klappkisten vom Einräumen
	var z0 := -2.05
	for g in 2:
		var gx: float = ([-2.0, 1.6] if w > 7.0 else [left + 0.42, 0.9])[g]          # schmal: ein Gang, die linke Reihe steht an der Wand
		for i in 3:
			var z := z0 + (float(i) - 1.0)
			stocked(m, "gondel", Vector3(gx, 0, z), -PI * 0.5, [DRY[(i + g) % 3], DRY[(i + g + 1) % 3]], rng)
			stocked(m, "gondel", Vector3(gx, 0, z), PI * 0.5, [DRY[(i + g + 2) % 3], DRY[(i + g) % 3]], rng)
		var side_a := 3 if g == 0 else 1
		var side_b := 0 if g == 0 else 3
		RoomProps2.station(st, Vector3(gx, 0.0, z0), -PI * 0.5, 0.42, 2.6, 1.3, side_a, 0.85)
		RoomProps2.station(st, Vector3(gx, 0.0, z0), PI * 0.5, 0.42, 2.6, 1.3, side_b, 0.85)
		RoomProps2.spot(sp, Vector3(gx, 0.0, z0 + 0.6), -PI * 0.5, 0.42, 0.55)
		RoomProps2.spot(sp, Vector3(gx, 0.0, z0 - 0.7), PI * 0.5, 0.42, 0.6)
	m.put("karton_zu", Vector3(-2.0, 0, -0.32), 0.12, {"solid": true})
	m.put("klappkiste", Vector3(1.6, 0, -0.33), -0.08, {"solid": true, "tint": lead})
	# Links an der Wand: hohe Vorratsregale
	for i in (3 if w > 7.0 else 0):
		stocked(m, "gondel_hoch", Vector3(left + 0.005, 0, -2.55 + i), PI * 0.5, [DRY[i], DRY[(i + 1) % 3]], rng)
	# Rechts: Brot, Eistruhe, Kästen, Pfand, Wagen, Körbe
	m.put("brotregal_markt", Vector3(right - 0.255, 0, -2.85), -PI * 0.5, {"solid": true})
	RoomProps2.station(st, Vector3(right - 0.25, 0.0, -2.85), -PI * 0.5, 0.26, 0.9, 1.4, 0, 0.9)
	RoomProps2.spot(sp, Vector3(right - 0.25, 0.0, -2.85), -PI * 0.5, 0.26, 0.6)
	m.put("kuehltruhe", Vector3(right - 0.36, 0, -1.45), -PI * 0.5, {"solid": true})
	m.put("getraenkewand", Vector3(right - 0.18, 0, 0.05), -PI * 0.5, {"solid": true})
	m.put("getraenkewand", Vector3(right - 0.18, 0, 1.33), -PI * 0.5, {"solid": true})
	m.put("pfandautomat", Vector3(right - 0.33, 0, 2.42), -PI * 0.5, {"solid": true})
	m.put("wagenreihe", Vector3(right - 0.42, 0, 3.66), 0.0, {"solid": true})
	m.put("korb_stapel", Vector3(right - 1.15, 0, 4.1), 0.15, {"solid": true})
	m.put("korb_stapel", Vector3(right - 1.72, 0, 4.14), -0.1, {"solid": true})
	# Obstinsel
	m.put("obststand_b" if rng.randf() < 0.5 else "obststand_c", Vector3(1.15, 0, 1.25), 0.0, {"solid": true})
	m.put("obststand_a", Vector3(2.17, 0, 1.25), 0.0, {"solid": true})
	RoomProps2.station(st, Vector3(2.17, 0.0, 1.25), 0.0, 0.36, 0.9, 0.5, 1, 0.75)
	RoomProps2.spot(sp, Vector3(2.17, 0.0, 1.25), 0.0, 0.42, 0.6)
	# Kasse
	var till := Vector3(maxf(-2.35 - (0.12 if RoomKit.door_x() < -0.5 else 0.0), left + 1.15), 0, 1.75)
	m.put("kassenband", till, 0.0, {"tint": lead, "solid": true})
	var pad: Array = ShopModels.info("kassenband")["marks"]["kasse"]
	m.put("kasse", till + Vector3(float(pad[0]), float(pad[1]), float(pad[2])))
	m.put("suesswarenstaender", Vector3(left + 0.19, 0, 2.62), PI * 0.5, {"solid": true})
	m.put("zeitungswand", Vector3(left + 0.23, 0, 3.52), PI * 0.5, {"solid": true})
	m.put("tabakregal", Vector3(left, 1.12, 0.95), PI * 0.5)
	m.put("muelleimer", Vector3(-0.98, 0, 1.3), 0.0, {"solid": true})
	m.put("aufsteller_baecker", Vector3(-1.15, -ShopModels.size_of("aufsteller_baecker").position.y, d * 0.5 - 0.42), PI, {"solid": true})
	# Tafeln, Schilder, Wand
	m.put("markt_tafel_obst", Vector3(1.66, h, 1.0))
	m.put("markt_tafel_kasse", Vector3(till.x, h, 1.55))
	m.put("markt_tafel_vorrat", Vector3(-2.0, h, -0.6))
	m.put("markt_tafel_getraenke", Vector3(1.6, h, -0.6))
	m.put("markt_tafel_brot", Vector3(right - 1.0, h, -2.85), -PI * 0.5)
	RetailProps.title(root, m, title, Vector3(-0.55, 2.56, back + 0.02), lead.darkened(0.2), Color(0.96, 0.92, 0.82), "blech", 0.0, 3.4)
	m.put("uhr_%d" % (rng.randi() % 4), Vector3(left + 0.005, 2.45, 2.6), PI * 0.5)
	for i in 3:
		m.put("plakat_%02d" % [6, 11, 9, 8][(i + v) % 4], Vector3(right - 0.005, 2.1, i * 0.95), -PI * 0.5, {"roll": rng.randf_range(-0.03, 0.03)})
	m.put("feuerloescher", Vector3(right - 0.005, 1.0, -3.75), -PI * 0.5)
	b.box(Vector3(w - 0.1, 0.06, 0.012), Vector3(0, 1.075, back + 0.007), lead)              # Zierleiste, je Laden eine andere Farbe
	b.box(Vector3(0.012, 0.06, d - 0.1), Vector3(left + 0.007, 1.075, 0), lead)
	b.box(Vector3(0.012, 0.06, d - 0.1), Vector3(right - 0.007, 1.075, 0), lead)
	# Licht: drei durchgehende Bänder aus Röhren, kaltweiß; nur drei davon leuchten wirklich. Dazu eine warme Lampe über der Obstinsel.
	var cool := Color(0.90, 0.96, 1.0)
	for x: float in [-3.05, -0.2, 2.75]:
		for i in 6:
			m.put("lampe_roehre", Vector3(x, h - 0.01, -3.15 + i * 1.245), PI * 0.5, {"shadow": false})
	for at: Vector3 in [Vector3(-0.2, h - 0.8, -2.3), Vector3(-2.2, h - 0.8, 2.1), Vector3(2.6, h - 0.8, 0.4)]:
		RoomKit.lamp(root, at, cool, 2.3, 9.5)
	m.lamp(root, "lampe_schirm", Vector3(1.66, h, 1.95), Color(1.0, 0.76, 0.46), 1.3, 4.2, {"tint": lead})
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "counter": till + Vector3(0.2, 0.9, 0.0), "clerk": Vector3(till.x + 0.25, 0.0, till.z - 0.72), "clerk_yaw": PI, "stations": st, "spots": sp}
