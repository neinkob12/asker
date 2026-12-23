class_name RoomFriseur
extends RefCounted
## Friseur (Auftrag 64): Frisierstühle vor beleuchteten Spiegelplätzen, Rückwärtswaschbecken, Trockenhaube, Rollwagen, Pflegeregale,
## Frisurenbilder, Barbierstange, Wartestühle und Haare am Boden. Modelle: tools/shopretail_dienst.py.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(5.0)
	var d := 5.8
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = 0.4
	var st := []
	var sp := []
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.66, 0.6, 0.55), Color(0.5, 0.6, 0.58), Color(0.7, 0.58, 0.52)][v]
	var chair_c: Color = [Color(0.13, 0.13, 0.14), Color(0.42, 0.13, 0.15), Color(0.3, 0.2, 0.13)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, Color(0.2, 0.2, 0.21), Color(0.7, 0.68, 0.64), Color(0.13, 0.13, 0.14), 0.4],
		"wall": [13, wall_c, wall_c.darkened(0.45), wall_c.darkened(0.6), 0.3, 1.0],
		"ceil": [0, Color(0.82, 0.8, 0.76), Color.WHITE, Color.WHITE, 1.0]}, rng)
	m.corners(w, d, h)
	var left := -w / 2.0 + 0.005
	var right := w / 2.0 - 0.005
	var back := -d / 2.0 + 0.005

	# Bedienplätze an der linken Wand
	var chairs := 2 if rng.randf() < 0.5 else 3
	for i in chairs:
		var z := -1.6 + i * 1.3
		m.put("spiegelplatz", Vector3(left, 0.0, z), PI / 2.0, {"solid": true})
		m.put("ablage_friseur_%d" % (i % 2), Vector3(left + 0.17, 0.86, z), PI / 2.0)
		var p := Vector3(-w / 2.0 + 1.0, 0.0, z)
		m.put("frisierstuhl", p, -PI / 2.0, {"tint": chair_c, "solid": true})
		m.put("haarreste_%d" % ((i + v) % 3), p + Vector3(0.28, 0.0, 0.2), rng.randf_range(-3.0, 3.0), {"shadow": false})
		sp.append({"pos": p, "yaw": -PI / 2.0, "act": "chair"})
	m.put("friseurwagen", Vector3(-w / 2.0 + 0.34, 0.0, -0.95), PI / 2.0, {"solid": true})
	if chairs == 3:
		m.put("friseurwagen", Vector3(-w / 2.0 + 0.34, 0.0, 0.35), PI / 2.0 + 0.1, {"solid": true})
	else:
		m.put("pflanze_gummibaum", Vector3(-w / 2.0 + 0.4, 0.0, 1.1))

	# Waschplatz und Trockenhaube hinten links
	m.put("waschsessel", Vector3(-w / 2.0 + 0.78, 0.0, back + 0.56), 0.0, {"tint": chair_c, "solid": true})

	# Theke
	var cz := -2.0
	var reg := m.counter(Vector3(1.0, 0.0, cz), 2.2, "latten", [Color(0.3, 0.2, 0.14), Color(0.16, 0.26, 0.26), Color(0.34, 0.2, 0.15)][v], "marmor")
	m.register(reg)
	m.put("handtuchstapel", Vector3(0.15, 1.0, cz - 0.06), 0.2)
	m.put("pflanze_klein", Vector3(0.52, 1.0, cz - 0.1))
	m.put("wandbord_dunkel", Vector3(0.45, 1.3, back), 0.0)
	m.put("haarpflege_2", Vector3(0.45, 1.325, back))
	m.put("wandbord_dunkel", Vector3(0.45, 1.68, back), 0.0)
	m.put("handtuchrollen", Vector3(0.45, 1.705, back))
	m.put("kreide_friseur", Vector3(1.5, 1.72, back), 0.0)

	# Pflegeregale rechts
	for e: Array in [[2, 0.2, 1.3], [3, 1.9, 1.0]]:
		_care(m, Vector3(right, 0.0, e[1]), -PI / 2.0, e[2], int(e[0]))
		RoomProps2.station(st, Vector3(w / 2.0 - 0.2, 0.0, e[1]), -PI / 2.0, 0.22, e[2], 1.75, e[0])
		RoomProps2.spot(sp, Vector3(w / 2.0 - 0.2, 0.0, e[1]), -PI / 2.0, 0.22, 0.6)
	m.put("umhaenge", Vector3(right, 1.7, -0.95), -PI / 2.0)

	# Warteecke vorn
	for x in [0.62, 1.24]:
		m.put("stuhl_schale", Vector3(x, 0.0, 2.45), PI + rng.randf_range(-0.12, 0.12), {"tint": Color(0.74, 0.68, 0.58), "solid": true})
	m.put("couchtisch", Vector3(-w / 2.0 + 0.55, 0.0, 2.35), PI / 2.0, {"solid": true})
	m.put("zeitschriften", Vector3(-w / 2.0 + 0.55, 0.427, 2.32), PI / 2.0 + 0.2)
	m.put("tasse", Vector3(-w / 2.0 + 0.6, 0.427, 2.6))
	if chairs == 2:
		m.put("trockenhaube", Vector3(-w / 2.0 + 0.36, 0.0, 1.62), PI / 2.0, {"tint": Color(0.86, 0.82, 0.74), "solid": true})
	else:
		m.put("trockenhaube", Vector3(-w / 2.0 + 1.62, 0.0, back + 0.36), 0.15, {"tint": Color(0.86, 0.82, 0.74), "solid": true})
	m.put("besen", Vector3(right, 0.0, 2.62), -PI / 2.0)
	m.put("kehrblech", Vector3(right - 0.2, 0.0, 2.62), -PI / 2.0)

	# Wände
	for i in 3:
		m.put("frisurbild_%d" % ((i * 2 + v) % 6), Vector3(right, 2.36, -0.75 + i * 0.62), -PI / 2.0, {"scale": 0.9})
	m.put("frisurbild_%d" % ((5 + v) % 6), Vector3(left, 1.65, 2.3), PI / 2.0, {"scale": 1.1})
	m.put("barbierstange", Vector3(-0.32, 1.72, back))
	m.put("uhr_3", Vector3(right, 2.2, 2.35), -PI / 2.0)
	RetailProps.title(root, m, title, Vector3(0.9, 2.55, back + 0.02), Color(0.16, 0.12, 0.1), Color(0.95, 0.85, 0.62), "holz", 0.0, 2.2)
	var name_label: Label3D = root.get_child(-1)                # lange Namen bleiben auf dem Schild
	name_label.pixel_size = minf(name_label.pixel_size, 1.95 / ThemeDB.fallback_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, name_label.font_size).x)

	for e: Array in [[Vector3(-w / 2.0 + 1.0, h, -1.0), 1.3], [Vector3(-w / 2.0 + 1.0, h, 1.1), 1.2], [Vector3(w / 2.0 - 0.45, h, cz + 0.05), 0.9], [Vector3(1.0, h, 1.4), 1.0]]:
		m.lamp(root, "lampe_kugel", e[0], Rooms.WARM, e[1], 5.0)
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "h": h, "counter": reg, "clerk": Vector3(0.8, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}


## Pflegeregal an der Wand: vier Borde aus dunklem Holz mit fertigen Reihen.
static func _care(m: ShopModels, pos: Vector3, yaw: float, width: float, off: int) -> void:
	m.push(pos, yaw)
	var s := width / 0.95
	for i in 4:
		var y := 0.42 + i * 0.4
		m.put("wandbord_dunkel", Vector3(0, y, 0), 0.0, {"scale": Vector3(s, 1, 1)})
		m.put("haarpflege_%d" % ((i + off) % 4), Vector3(0, y + 0.026, 0.0), 0.0, {"scale": Vector3(minf(s, 1.12), 1, 1)})
	m.pop()
