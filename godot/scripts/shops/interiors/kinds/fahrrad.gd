class_name RoomFahrrad
extends RefCounted
## Fahrradladen (Auftrag 64): Räder in einer Reihe, an der Wand und im Montageständer, Werkbank mit Schraubstock unter der Werkzeugwand,
## Laufräder und Reifen, Helme, Klingeln, Lichter, Schlösser, Kompressor und Ölflecken. Modelle: tools/shopretail_technik.py.

const PAINT := [Color(0.16, 0.36, 0.5), Color(0.62, 0.16, 0.13), Color(0.2, 0.4, 0.28), Color(0.78, 0.56, 0.2), Color(0.17, 0.18, 0.2), Color(0.78, 0.75, 0.68), Color(0.45, 0.62, 0.66)]
const ROWS := {0: ["klingelreihe", "lichtreihe", "klingelreihe", "oelreihe"], 2: ["schlauchreihe", "flickreihe", "schlauchreihe", "oelreihe"]}


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(5.8)
	var d := 6.4
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = 0.65
	var st := []
	var sp := []
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.66, 0.65, 0.6), Color(0.5, 0.58, 0.52), Color(0.56, 0.6, 0.66)][v]
	var acc: Color = [Color(0.16, 0.36, 0.24), Color(0.56, 0.26, 0.14), Color(0.16, 0.3, 0.48)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [6, Color(0.34, 0.34, 0.35), Color(0.46, 0.46, 0.47), Color(0.2, 0.2, 0.21), 0.5],
		"wall": [13, wall_c, wall_c.darkened(0.3), acc, 0.3, 1.0],
		"ceil": [0, Color(0.72, 0.71, 0.68), Color.WHITE, Color.WHITE, 1.0]}, rng)
	m.corners(w, d, h)
	var left := -w / 2.0 + 0.005
	var right := w / 2.0 - 0.005
	var back := -d / 2.0 + 0.005
	var c0 := rng.randi() % PAINT.size()
	var kinds := ["rad_holland", "rad_diamant", "rad_kind"]

	# Reihe links: drei Räder, dahinter hängen zwei an der Wand
	for i in 3:
		var z := -1.0 + i
		var kind: String = kinds[(i + v) % 3]
		m.put(kind, Vector3(-w / 2.0 + (1.02 if kind != "rad_kind" else 0.86), 0.0, z), PI / 2.0, {"tint": PAINT[(c0 + i * 2) % PAINT.size()], "solid": true})
		sp.append({"pos": Vector3(-0.8, 0.0, z), "yaw": -PI / 2.0, "act": "browse"})
	for i in 2:
		var z := -0.75 + i * 1.95
		m.put("radhaken", Vector3(left, 2.24 if i == 0 else 2.18, z - 0.02), PI / 2.0)
		m.put("radschiene", Vector3(left, 1.466, z), PI / 2.0)
		m.put("rad_diamant" if i == 0 else "rad_holland", Vector3(left + 0.32, 1.46, z), 0.0 if i == 0 else PI, {"tint": PAINT[(c0 + 1 + i * 2) % PAINT.size()], "shadow": false})

	# Theke
	var cz := -2.2
	var reg := m.counter(Vector3(-0.4, 0.0, cz), 2.2, "holz", Color(0.44, 0.33, 0.22), "holz")
	m.register(reg)
	m.put("werkbank_kram", Vector3(-0.72, 1.0, cz - 0.08), 0.3, {"scale": 0.8})
	m.put("schild_reparatur", Vector3(-0.4, 0.72, cz + 0.326))

	# Rückwand: Laufräder und Reifen über der Theke
	for i in 4:
		m.put("wandrad_%d" % (i % 2), Vector3(-2.3 + i * 0.74, 1.95, back))

	# Werkstatt hinten rechts
	var wb := Vector3(w / 2.0 - 1.0, 0.0, back + 0.36)
	m.put("werkbank", wb, 0.0, {"solid": true})
	m.put("lochwand", Vector3(wb.x, 1.58, back))
	m.put("schraubstock", wb + Vector3(-0.68, 0.9, 0.17), 0.0)
	m.put("werkbank_kram", wb + Vector3(0.12, 0.9, 0.04), 0.0)
	m.put("lampe_schirm", Vector3(wb.x, h, back + 0.75))
	var bx := w / 2.0 - 1.12
	m.put("rad_diamant", Vector3(bx, 0.45, -1.22), PI / 2.0, {"tint": PAINT[(c0 + 5) % PAINT.size()], "shadow": false})
	m.put("montagestaender", Vector3(bx - 0.28, 0.0, -1.44), -PI / 2.0, {"solid": true})
	m.put("oelfleck_0", Vector3(bx - 0.1, 0.0, -1.0), 0.6, {"shadow": false})
	m.put("oelfleck_1", Vector3(-0.35, 0.0, 0.95), 2.0, {"shadow": false})
	m.put("kompressor", Vector3(w / 2.0 - 0.36, 0.0, -0.78), PI / 2.0, {"solid": true})
	m.put("standpumpe", Vector3(-1.62, 0.0, 2.35), 0.5)
	m.put("standpumpe", Vector3(-1.98, 0.0, 2.5), -0.2)

	# Regale rechts
	for e: Array in [[0, 0.5, 1.5], [2, 2.2, 1.4]]:
		var z := float(e[1])
		_shelf(m, Vector3(right, 0.0, z), ROWS[e[0]], rng)
		RoomProps2.station(st, Vector3(w / 2.0 - 0.2, 0.0, z), -PI / 2.0, 0.22, e[2], 1.75, e[0])
		RoomProps2.spot(sp, Vector3(w / 2.0 - 0.2, 0.0, z), -PI / 2.0, 0.22, 0.6)
	m.put("schlosswand", Vector3(right, 2.0, 1.35), -PI / 2.0)

	# Helmständer
	var hp := Vector3(1.2, 0.0, 1.8)
	m.put("helmstaender", hp, 0.0, {"solid": true})
	for i in 12:
		var ring := i / 4
		var a := PI / 2.0 * (i % 4) + 0.785 * (ring % 2)
		var at := hp + Vector3(0.2 * sin(a), 0.655 + ring * 0.4, 0.2 * cos(a))
		m.put("helm_%d" % (0 if ring != 1 else 1), at, a, {"tint": PAINT[(i * 3 + c0) % PAINT.size()]})
	RoomProps2.station(st, hp, 0.0, 0.25, 0.6, 1.6, 1)
	RoomProps2.spot(sp, hp, 0.0, 0.25, 0.6)

	# Vorn: Reifenstapel, Aufsteller, Plakate, Uhr, Name
	m.put("kreide_fahrrad", Vector3(left, 1.7, 2.45), PI / 2.0)
	m.put("plakat_08", Vector3(right, 1.55, -0.62), -PI / 2.0)
	m.put("uhr_1", Vector3(right, 2.5, -0.62), -PI / 2.0)
	m.put("feuerloescher", Vector3(right, 1.2, -1.95), -PI / 2.0)
	m.put("muelleimer", Vector3(0.62, 0.0, back + 0.28), 0.0, {"solid": true})
	RetailProps.title(root, m, title, Vector3(-1.2, 2.62, back + 0.02), acc.darkened(0.25), Color(0.94, 0.9, 0.78), "blech", 0.0, 2.2)
	var name_label: Label3D = root.get_child(-1)                # lange Namen bleiben auf dem Schild
	name_label.pixel_size = minf(name_label.pixel_size, 1.95 / ThemeDB.fallback_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, name_label.font_size).x)

	for i in 3:
		m.lamp(root, "lampe_roehre", Vector3(0.0, h, -d / 3.0 + i * d / 3.0), Color(1.0, 0.95, 0.86), 1.5, 6.5, {}, 0.0)
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "h": h, "counter": reg, "clerk": Vector3(-0.6, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}


## Metallregal mit fertigen Reihen, unten Schläuche und Flickzeug.
static func _shelf(m: ShopModels, pos: Vector3, rows: Array, rng: RandomNumberGenerator) -> void:
	RetailProps.rack(m, "regal_metall", pos, -PI / 2.0, [[rows[0]], [rows[1]], [rows[2]], [rows[3]]], rng)
