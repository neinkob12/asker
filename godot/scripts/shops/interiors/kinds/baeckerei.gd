class_name RoomBaeckerei
extends RefCounted
## Bäckerei (Auftrag 64): hinter der Theke die beleuchtete Brotwand, Brotschneidemaschine und der glühende Ladenbackofen, links die volle
## Kuchenvitrine, rechts Kasse und Körbe. An der Wand Kaffee zum Selberzapfen, am Fenster ein Stehtisch.
## Warenfächer: Käsebrötchen (Korb), Laugenbrezel (Korb), Butterkuchen (Vitrine), Kaffee (Selbstbedienung).

const OAK := Color("#c48e58")


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(5.6)
	var d := RoomKit.depth(5.8)
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = 0.5
	var v := rng.randi() % 3
	var wood: Color = [OAK, Color("#a87446"), Color("#cfa673")][v]
	var front: Color = [Color("#5f7568"), Color("#8a4a34"), Color("#3f5a66")][v]
	var wall: Color = [Color("#e8d5b0"), Color("#e6cfae"), Color("#e0d3b4")][v]
	m.shell(root, w, d, h, {
		"floor": {"art": 1, "farbe1": Color("#9a5f3e"), "farbe2": Color("#b07650"), "fuge": Color("#4d3324"), "mass": Vector2(0.3, 0.3), "rau": 0.42},
		"wall": {"art": 0, "farbe1": wall, "farbe2": wall.darkened(0.14), "sockel_art": 1, "sockel_h": 1.35, "sockel1": Color("#efe6d2"), "sockel2": Color("#e2d5ba"),
			"sockel_fuge": Color("#b8a587"), "sockel_mass": Vector2(0.15, 0.15), "sockel_reihe": 0.0, "sockel_rau": 0.2, "fett": 0.3},
		"ceil": {"art": 0, "farbe1": Color("#eadfca"), "farbe2": Color("#ddceb2")},
		"trim": wood.darkened(0.45)}, rng)
	var st := []
	var sp := []
	var cz := RoomKit.from_back(-0.85, 5.8)
	var back := -d * 0.5
	var left := -w * 0.5
	var right := w * 0.5
	# Theke: links Vitrinen, rechts die Platte mit Körben und Kasse, ganz rechts der Durchgang fürs Personal
	var end := minf(right - 0.8, 2.05)
	var x0 := left + 0.03
	var glass := 3 if end - x0 > 4.9 else 2
	for i in glass:
		vitrine(m, Vector3(x0 + 0.5 + i, 0, cz), (i + v) % 2 if i < 2 else 2, front, rng)
	var snack := x0 + 0.5 + (1 if v % 2 == 0 else 0)             # hier liegt der Butterkuchen
	x0 += glass
	m.put("vitrine_seite", Vector3(x0, 0, cz), 0.0, {"tint": front})
	var length := end - x0 - 0.02
	var reg := m.counter(Vector3(x0 + 0.02 + length * 0.5, 0, cz), length, "holz", front, "holz")
	m.register(reg, 0.0, 1.0 if end - reg.x > 0.44 else -1.0)
	var top := ShopModels.TOP
	m.put("korb_kaesebroetchen", Vector3(x0 + 0.27, top, cz + 0.16), 0.06)
	m.put("korb_brezeln", Vector3(x0 + 0.77, top, cz + 0.15), -0.05)
	m.put(["preis_00", "preis_03", "preis_10"][rng.randi() % 3], Vector3(x0 + 0.27, top, cz + 0.37), 0.0)
	m.put(["preis_11", "preis_18", "preis_10"][rng.randi() % 3], Vector3(x0 + 0.77, top, cz + 0.375), 0.05)
	m.put("tuetenstapel", Vector3(x0 + 0.35, top, cz - 0.2), PI - 0.1, {"scale": 0.9})
	m.put("trinkgeldglas", reg + Vector3(-0.26, 0, 0.28), 0.4)
	RoomProps2.station(st, Vector3(x0 + 0.27, 0, cz), 0.0, 0.42, 0.44, 0.35, 0, 1.08)
	RoomProps2.station(st, Vector3(x0 + 0.77, 0, cz), 0.0, 0.42, 0.46, 0.35, 1, 1.08)
	RoomProps2.station(st, Vector3(snack, 0, cz), 0.0, 0.40, 0.8, 0.6, 2, 0.82)
	RoomProps2.spot(sp, Vector3(x0 - 1.4, 0, cz), 0.0, 0.40, 0.75)
	# Rückwand von links: Brotregale, Arbeitsplatz mit Schneidemaschine, Backofen
	var oven := right - 0.46
	m.put("backofen", Vector3(oven, 0, back + 0.36), 0.0, {"solid": true})
	RoomKit.lamp(root, Vector3(oven, 1.25, back + 1.0), Color(1.0, 0.5, 0.2), 0.45, 2.2)
	var desk := oven - 0.96
	m.put("cafe_buffet", Vector3(desk, 0, back + 0.01), 0.0, {"tint": wood, "solid": true})
	m.put("brotschneidemaschine", Vector3(desk - 0.12, 0.91, back + 0.31), 0.0, {"scale": 0.86})
	m.put("brotpapier", Vector3(desk + 0.32, 0.91, back + 0.22), -0.5, {"scale": 0.72})
	menu_board(m, b, "tafel_baecker", Vector3(desk, 1.86, back + 0.005))
	var racks := int((desk - 0.5 - left) / 1.0)
	var gap := desk - 0.5 - left - racks
	for i in racks:
		m.put("brotregal_" + "abc"[(i + v) % 3], Vector3(desk - 1.02 - i, 0, back + 0.005), 0.0, {"tint": wood, "solid": true})
	if gap > 0.42:
		m.put("korb_baguettes", Vector3(left + gap * 0.5 - 0.01, 0, back + 0.26), rng.randf() * TAU, {"solid": true})
	else:
		m.put("korb_baguettes", Vector3(right - 0.3, 0, cz - 0.1), rng.randf() * TAU, {"solid": true})
	RoomProps.title_sign(root, b, title, Vector3(desk - 0.52 - racks * 0.5, 2.5, back + 0.05), accent, minf(racks + 0.2, 3.2))
	# Kaffee zum Selberzapfen an der linken Wand
	var kz := 1.42
	m.put("cafe_buffet_offen", Vector3(left + 0.01, 0, kz), PI * 0.5, {"tint": wood, "solid": true})
	m.put("filterkaffee", Vector3(left + 0.22, 0.91, kz + 0.16), PI * 0.5)
	m.put("to_go_becher", Vector3(left + 0.2, 0.91, kz - 0.32), PI * 0.5 + 0.2)
	m.put("kreide_baecker", Vector3(left + 0.002, 1.85, kz), PI * 0.5)
	RoomProps2.station(st, Vector3(left, 0, kz), PI * 0.5, 0.5, 0.95, 0.5, 3, 1.12)
	RoomProps2.spot(sp, Vector3(left, 0, kz), PI * 0.5, 0.48, 0.8)
	m.put("muelleimer", Vector3(left + 0.2, 0, kz - 0.68), 0.3, {"solid": true})
	# Gäste: Stehtisch rechts mit Resten vom Frühstück, Wandbord, Pflanze am Fenster
	var tp := Vector3(right - 0.62, 0, 1.55)
	var free := table_top(m, tp, 1.09, "stehtisch", rng)
	sp.append({"pos": tp + Vector3(-0.68, 0, 0.1), "yaw": PI * 0.5, "act": "browse"})
	var tl := Vector3(left + 0.55, 0, 2.38)
	table_top(m, tl, 1.09, "stehtisch", rng)
	sp.append({"pos": tl + Vector3(0.68, 0, 0.0), "yaw": -PI * 0.5, "act": "browse"})
	papers(b, free, rng)
	m.put("pflanze_gummibaum", Vector3(right - 0.34, 0, d * 0.5 - 0.42), rng.randf() * TAU, {"solid": true})
	m.put("bild_%d" % (rng.randi() % 8), Vector3(right - 0.002, 1.85, 1.2), -PI * 0.5)
	m.put("uhr_%d" % (rng.randi() % 4), Vector3(right - 0.002, 2.25, 0.1), -PI * 0.5)
	m.put("wandbord", Vector3(right - 0.002, 1.62, 0.1), -PI * 0.5)
	m.put("keksglas", Vector3(right - 0.13, 1.62, -0.2), 0.3)
	m.put("tuete_gefuellt", Vector3(right - 0.13, 1.62, 0.08), -PI * 0.5 + 0.2)
	m.put("pflanze_klein", Vector3(right - 0.13, 1.62, 0.38), 0.4, {"scale": 0.85})
	m.put("fussmatte", Vector3(float(RoomKit.plan.get("door_x", 0.0)), 0.0, d * 0.5 - 0.55), 0.0)
	# Licht: warm über Theke und Raum, die Regale und Vitrinen leuchten selbst
	for x: float in [left + 0.75, end - 0.35]:
		m.lamp(root, "lampe_korb", Vector3(x, h, cz + 0.1), Rooms.WARM, 1.2, 5.0)
	m.lamp(root, "lampe_korb", Vector3(right - 0.75, h, 1.5), Rooms.WARM, 1.1, 5.5)
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(reg.x - 0.56, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}


## Ein Meter Kuchenvitrine: `kind` 0 Torten, 1 Blechkuchen und Belegtes, 2 selbst bestückt (gewürfelt).
static func vitrine(m: ShopModels, at: Vector3, kind: int, front: Color, rng: RandomNumberGenerator) -> void:
	if kind < 2:
		m.put("kuchenvitrine_torten" if kind == 0 else "kuchenvitrine_snacks", at, 0.0, {"tint": front, "solid": true})
		return
	m.put("kuchenvitrine", at, 0.0, {"tint": front, "solid": true})
	var trays := ["blech_schnecken", "butterkuchen_blech", "blech_donuts", "streuselkuchen_blech"]
	var first := rng.randi() % 4
	for i in 4:
		var y: float = [0.507, 0.507, 0.779, 0.779][i]
		m.put(trays[(first + i) % 4], at + Vector3(-0.24 + 0.48 * (i % 2), y, 0.07 if i < 2 else 0.02), 0.0, {"shadow": false})
	for i in 5:
		if rng.randf() < 0.75:
			m.put(["kuchenstueck", "kuchenstueck_c", "muffin", "berliner"][rng.randi() % 4], at + Vector3(-0.38 + 0.19 * i, 1.029, -0.01), rng.randf_range(-0.3, 0.3), {"shadow": false})


## Leuchttafel an der Wand: Das Kabel endet in einer Dose statt frei an der Wand.
static func menu_board(m: ShopModels, b: RoomBatch, model: String, at: Vector3) -> void:
	m.put(model, at)
	var top := ShopModels.size_of(model).end.y
	b.box(Vector3(0.085, 0.085, 0.034), at + Vector3(0.392, top + 0.03, 0.012), Color(0.86, 0.84, 0.78), 0.0, false)


## Tisch mit dem, was Gäste stehen lassen: Tasse (voll oder leer), Teller, Zucker, Servietten. Gibt eine freie Stelle der Platte zurück.
static func table_top(m: ShopModels, at: Vector3, top: float, model: String, rng: RandomNumberGenerator) -> Vector3:
	m.put(model, at, rng.randf_range(-0.1, 0.1), {"solid": true})
	var y := Vector3(0, top, 0)
	var a := rng.randf() * TAU
	m.put(["cafe_tasse", "tasse_latte", "tasse_leer"][rng.randi() % 3], at + y + Vector3(cos(a), 0, sin(a)) * 0.17, rng.randf() * TAU)
	if rng.randf() < 0.65:
		a += PI * rng.randf_range(0.8, 1.2)
		m.put(["kuchenstueck", "kuchenstueck_b", "cafe_tasse", "tasse_leer"][rng.randi() % 4], at + y + Vector3(cos(a), 0, sin(a)) * 0.18, rng.randf() * TAU)
	a += PI * 0.5
	m.put("zuckerstreuer" if rng.randf() < 0.6 else "serviettenhalter", at + y + Vector3(cos(a), 0, sin(a)) * 0.13, rng.randf() * TAU)
	return at + y - Vector3(cos(a), 0, sin(a)) * 0.15


## Loser Stapel Zeitungen und Zettel (gehört zu den Kleinteilen, sieht in jedem Laden anders aus).
static func papers(b: RoomBatch, at: Vector3, rng: RandomNumberGenerator) -> void:
	var y := 0.0
	for i in 2 + rng.randi() % 3:
		var t := rng.randf_range(0.004, 0.009)
		var c: Color = [Color("#d8d2c4"), Color("#cfc6b2"), Color("#e3dfd4"), Color("#b9c2c0")][rng.randi() % 4]
		b.push(at + Vector3(rng.randf_range(-0.01, 0.01), y + t * 0.5, rng.randf_range(-0.01, 0.01)), rng.randf_range(-0.25, 0.25))
		b.box(Vector3(0.21, t, 0.15), Vector3.ZERO, c, 0.0, false)
		b.box(Vector3(0.17, 0.0006, 0.022), Vector3(0, t * 0.5, -0.05), Color("#3a3630"), 0.0, false)
		b.box(Vector3(0.075, 0.0006, 0.06), Vector3(-0.047, t * 0.5, 0.005), Color("#8f8a80"), 0.0, false)
		b.pop()
		y += t
