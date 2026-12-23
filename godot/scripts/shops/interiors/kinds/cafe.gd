class_name RoomCafe
extends RefCounted
## Café (Auftrag 64): hinter der Theke das Rückbuffet mit Siebträger, Mühle und Wandbrettern voller Bohnen und Tassen, links die Kuchenvitrine,
## auf der Platte Kuchenglocke und Sirup. Dielen, dunkle Vertäfelung, eine Sesselecke mit Teppich und Bücherregal, runde Tische am Fenster.
## Warenfächer: Kaffee und Milchkaffee (Selbstbedienung), Kuchenstück (Vitrine), belegtes Brötchen (Blech auf der Theke).


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(5.6)
	var d := RoomKit.depth(6.6)
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = 0.55
	var v := rng.randi() % 3
	var wall: Color = [Color("#c9b58f"), Color("#8f9c86"), Color("#cba97f")][v]
	var panel: Color = [Color("#7a5236"), Color("#6a4c37"), Color("#74503a")][v]
	var front: Color = [Color("#4a6e63"), Color("#8a5438"), Color("#4a6b7a")][v]
	var wood := Color("#8a5d3a")
	m.shell(root, w, d, h, {
		"floor": {"art": 2, "farbe1": Color("#a8774c"), "farbe2": Color("#8a5e3a"), "fuge": Color("#2c1b11"), "mass": Vector2(1.8, 0.13), "rau": 0.46},
		"wall": {"art": 0, "farbe1": wall, "farbe2": wall.darkened(0.16), "sockel_art": 2, "sockel_h": 1.1, "sockel1": panel, "sockel2": panel.lightened(0.07),
			"sockel_fuge": panel.darkened(0.55), "sockel_mass": Vector2(1.1, 0.11), "sockel_rau": 0.4},
		"ceil": {"art": 0, "farbe1": Color("#d9ccb2"), "farbe2": Color("#c9ba9c")},
		"trim": panel.darkened(0.2)}, rng)
	var st := []
	var sp := []
	var cz := RoomKit.from_back(-1.65, 6.6)
	var back := -d * 0.5
	var side := -1.0 if rng.randf() < 0.5 else 1.0               # Sesselecke links (-1) oder rechts (+1), Selbstbedienung gegenüber
	if absf(RoomKit.door_x()) > 0.4:
		side = -signf(RoomKit.door_x())                            # Tür am Rand: die Sessel gegenüber
	var left := -w * 0.5
	var right := w * 0.5
	var top := ShopModels.TOP
	# Theke: Vitrine links, Platte mit Glocke, Sirup und Kasse
	var end := minf(right - 0.8, 2.3)
	var x0 := left + 0.03
	var glass := 2 if end - x0 > 4.7 else 1
	for i in glass:
		RoomBaeckerei.vitrine(m, Vector3(x0 + 0.5 + i, 0, cz), i * 2, front, rng)
	RoomProps2.station(st, Vector3(x0 + 0.5, 0, cz), 0.0, 0.40, 0.8, 0.6, 2, 0.82)
	x0 += glass
	m.put("vitrine_seite", Vector3(x0, 0, cz), 0.0, {"tint": front})
	var length := end - x0 - 0.02
	var reg := m.counter(Vector3(x0 + 0.02 + length * 0.5, 0, cz), length, "latten", front, "nuss")
	m.register(reg, 0.0, 1.0)
	m.put("blech_belegte", Vector3(x0 + 0.32, top, cz + 0.17), 0.04)
	RoomProps2.station(st, Vector3(x0 + 0.32, 0, cz), 0.0, 0.42, 0.46, 0.35, 3, 1.06)
	m.put("kuchenglocke", Vector3(x0 + 0.82, top, cz + 0.12), rng.randf() * TAU)
	m.put("siruppflaschen", Vector3(x0 + 0.34, top, cz - 0.24), PI + 0.05)
	if reg.x - x0 > 2.0:                                       # vor dem Mitarbeiter bleiben 40 cm frei
		m.put("keksglas", Vector3(x0 + 1.17, top, cz + 0.2), 0.2)
	m.put("trinkgeldglas", reg + Vector3(-0.26, 0, 0.28), 0.4)
	m.put("serviettenhalter", Vector3(x0 + 0.84, top, cz - 0.22), 0.3)
	RoomProps2.spot(sp, Vector3(x0 - 0.45, 0, cz), 0.0, 0.42, 0.75)
	# Rückbuffet: Spüle, Siebträger mit der Arbeitsseite zur Kundschaft, offene Fächer
	var units := maxi(int((end - left - 0.1) / 1.0), 3)
	var bx := left + 0.06
	for i in units:
		var key := "spuelbecken_theke" if i == 0 else ("cafe_buffet_offen" if i == units - 1 else "cafe_buffet")
		m.put(key, Vector3(bx + 0.5 + i, 0, back + 0.01), 0.0, {"tint": front.lightened(0.06), "solid": true})
	var mx := bx + 1.52
	m.put("siebtraeger", Vector3(mx, 0.91, back + 0.27), 0.0, {"scale": 0.95})
	m.put("kaffeemuehle", Vector3(mx + 0.55, 0.91, back + 0.2), 0.12)
	m.put("milchkaennchen", Vector3(mx + 0.74, 0.91, back + 0.36), 0.9)
	m.put("tassen_stapel", Vector3(bx + units - 0.72, 0.91, back + 0.18), 0.5)
	m.put("untertassen_stapel", Vector3(bx + units - 0.3, 0.91, back + 0.2), 0.0)
	m.put("milchkaennchen", Vector3(bx + units - 0.45, 0.91, back + 0.36), 2.4, {"scale": 0.85})
	m.put("bohnensack", Vector3(minf(bx + units + 0.36, right - 0.3), 0, back + 0.32), -0.2, {"solid": true})
	# Wand dahinter: Bretter und beleuchtete Tafel
	m.put("rueckwand_cafe", Vector3(bx + 0.68, 1.52, back + 0.002))
	RoomBaeckerei.menu_board(m, b, "tafel_cafe", Vector3(bx + 1.92, 1.95, back + 0.005))
	m.put("rueckwand_cafe", Vector3(bx + 3.1, 1.52, back + 0.002))
	RoomProps.title_sign(root, b, title, Vector3(bx + 1.92, 2.83, back + 0.05), accent, 2.6)
	# Kaffee zum Selberzapfen an der Wand gegenüber der Sesselecke
	var sx := -side * (w * 0.5 - 0.01)
	var yaw := side * PI * 0.5
	var kz := 0.6
	m.put("cafe_buffet_offen", Vector3(sx, 0, kz), yaw, {"tint": wood, "solid": true})
	m.put("filterkaffee", Vector3(sx + side * 0.22, 0.91, kz + 0.12 * side), yaw)
	m.put("to_go_becher", Vector3(sx + side * 0.2, 0.91, kz + 0.38), yaw + 0.2)
	m.put("zuckerstreuer", Vector3(sx + side * 0.3, 0.91, kz - 0.4), 0.5)
	m.put("kreide_cafe", Vector3(sx, 1.85, kz), yaw)
	for i in 2:
		RoomProps2.station(st, Vector3(sx, 0, kz + (-0.24 if i == 0 else 0.24)), yaw, 0.5, 0.46, 0.5, i, 1.12)
	RoomProps2.spot(sp, Vector3(sx, 0, kz), yaw, 0.48, 0.8)
	# Runder Tisch am Fenster
	var table := Vector3(-side * (w * 0.5 - 0.78), 0, 2.35)
	RoomBaeckerei.table_top(m, table, 0.748, "tisch_rund", rng)
	for s: float in [-1.0, 1.0]:
		m.put("stuhl_holz", table + Vector3(0, 0, s * rng.randf_range(0.5, 0.58)), (0.0 if s < 0.0 else PI) + rng.randf_range(-0.2, 0.2), {"solid": true})
	sp.append({"pos": table + Vector3(0, 0, -0.55), "yaw": 0.0, "act": "sit"})
	# Leder je Laden: Cognac, Flaschengrün oder Rostrot (über 1 angegeben, das Modell dunkelt die Farbe mit seinem eigenen Ton ab)
	var leather: Color = [Color(2.2, 1.25, 0.6), Color(0.72, 1.3, 0.86), Color(2.05, 0.82, 0.55)][rng.randi() % 3]
	# Sesselecke mit Teppich, Wandbord voller Bücher und Pflanzen
	var corner := Vector3(side * (w * 0.5 - 0.72), 0, 1.5)
	m.put("teppich", corner + Vector3(0, 0.001, 0), PI * 0.5, {"shadow": false, "scale": 1.1})
	_low_table(m, b, corner + Vector3(side * 0.1, 0.009, 0), rng)
	m.put("sessel", corner + Vector3(side * 0.1, 0.009, -0.84), side * -0.2, {"solid": true, "tint": leather})
	m.put("sessel", corner + Vector3(side * 0.1, 0.009, 0.84), PI + side * 0.2, {"solid": true, "tint": leather})
	sp.append({"pos": corner + Vector3(side * 0.1, 0, 0.82), "yaw": PI, "act": "sit"})
	_books(m, b, Vector3(side * (w * 0.5 - 0.01), 1.5, 1.5), -side * PI * 0.5, rng)
	for i in 2:
		m.put("bild_%d" % ((v * 2 + i * 3 + rng.randi() % 3) % 8), Vector3(side * (w * 0.5 - 0.002), 1.75, 0.35 + i * 2.25), -side * PI * 0.5, {"scale": 0.9})
	m.put("bild_%d" % (rng.randi() % 8), Vector3(sx, 1.8, 2.35), yaw)
	m.put("uhr_%d" % (rng.randi() % 4), Vector3(sx, 2.35, 1.35), yaw)
	m.put("pflanze_gross", Vector3(-side * (w * 0.5 - 0.42), 0, d * 0.5 - 0.4), rng.randf() * TAU, {"scale": 0.8, "solid": true})
	m.put("pflanze_gummibaum", Vector3(side * (w * 0.5 - 0.32), 0, d * 0.5 - 0.38), rng.randf() * TAU, {"solid": true})
	m.put("pflanze_haenge", Vector3(side * (w * 0.5 - 0.35), h, -0.75), rng.randf() * TAU, {"shadow": false, "scale": 0.8})
	m.put("fussmatte", Vector3(float(RoomKit.plan.get("door_x", 0.0)), 0.0, d * 0.5 - 0.55), 0.0, {"scale": 0.9})
	# Licht: Kugeln über der Theke, Schirme über den Tischen
	var ends := end - 0.3 - x0
	for i in 3:
		m.lamp(root, "lampe_kugel", Vector3(x0 + 0.2 + ends * 0.5 * i, h, cz + 0.12), Rooms.WARM, 1.2 if i == 1 else 0.0, 5.5, {"shadow": false})
	m.lamp(root, "lampe_schirm", Vector3(corner.x + side * 0.1, h, corner.z), Color(1.0, 0.80, 0.56), 1.9, 5.2, {"tint": front, "shadow": false})
	m.lamp(root, "lampe_schirm", Vector3(table.x, h, table.z), Color(1.0, 0.78, 0.5), 1.1, 4.8, {"tint": front, "shadow": false})
	RoomKit.lamp(root, Vector3(mx, 1.95, back + 0.85), Color(1.0, 0.82, 0.58), 0.6, 2.8)
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(reg.x - 0.56, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}


## Niedriger Tisch der Sesselecke: gestauchter runder Tisch mit Büchern und Tasse.
static func _low_table(m: ShopModels, b: RoomBatch, at: Vector3, rng: RandomNumberGenerator) -> void:
	m.put("tisch_rund", at, 0.0, {"scale": Vector3(0.95, 0.66, 0.95), "solid": true})
	var y := Vector3(0, 0.748 * 0.66, 0)
	m.put(["tasse_latte", "tasse_leer"][rng.randi() % 2], at + y + Vector3(0.1, 0, 0.14), rng.randf() * TAU)
	m.put("wasserglas", at + y + Vector3(0.19, 0, -0.06), 0.0)
	RoomBaeckerei.papers(b, at + y + Vector3(-0.12, 0, -0.08), rng)


## Wandbord mit Büchern, Kaktus und Kerze; die Bücher sind gewürfelt.
static func _books(m: ShopModels, b: RoomBatch, at: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	m.put("wandbord_dunkel", at, yaw)
	m.push(at, yaw)
	m.put("pflanze_klein", Vector3(0.36, 0, 0.12), rng.randf() * TAU, {"scale": 0.9})
	m.put("bohnentuete_a", Vector3(-0.42, 0, 0.12), 0.15)
	m.pop()
	b.push(at, yaw)
	var x := -0.33
	while x < 0.2:
		var t := rng.randf_range(0.02, 0.042)
		var s := Vector3(t, rng.randf_range(0.17, 0.25), rng.randf_range(0.13, 0.17))
		var c: Color = [Color("#7a2f24"), Color("#2f4a5a"), Color("#c0a060"), Color("#3f5a4c"), Color("#8a6a4a"), Color("#d8cdb4"), Color("#4a3f5a")][rng.randi() % 7]
		b.box(s, Vector3(x + t * 0.5, s.y * 0.5, 0.115), c, 0.0, false)
		b.box(Vector3(t * 0.7, 0.012, 0.001), Vector3(x + t * 0.5, s.y * 0.78, 0.1155 + s.z * 0.5), c.lightened(0.45), 0.0, false)
		x += t + 0.0015
		if rng.randf() < 0.08:
			x += 0.07
	b.pop()
