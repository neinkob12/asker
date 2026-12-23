class_name RoomApotheke
extends RefCounted
## Apotheke: Schubladenwand hinter der Theke, Leuchtkreuz, Freiwahl in Regalen, Spuckschutz, Waage, Wartestühle, Wasserspender.
## Hell und gepflegt, kaum Gebrauchsspuren. Warenfächer: 0 Pflaster, 1 Schmerztabletten, 2 Verband, 3 Hustensaft, 4 Traubenzucker.

const MED := ["medreihe_0", "medreihe_1", "medreihe_2", "medreihe_3", "medreihe_4", "medreihe_5"]
const BODY := ["reihe_gesund_0", "reihe_gesund_1", "reihe_koerper_1", "reihe_koerper_2"]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(4.8)
	var d := RoomKit.depth(5.4)
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = rng.randf_range(0.22, 0.38)
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.86, 0.9, 0.86), Color(0.84, 0.88, 0.91), Color(0.91, 0.88, 0.82)][v]
	var tile: Color = [Color(0.66, 0.8, 0.71), Color(0.66, 0.77, 0.86), Color(0.84, 0.77, 0.66)][v]
	var wood: Color = [Color(0.66, 0.85, 0.74), Color(0.9, 0.72, 0.52), Color(0.95, 0.94, 0.9)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, Color(0.84, 0.84, 0.81), Color(0.7, 0.75, 0.73), Color(0.5, 0.53, 0.51), 0.4],
		"wall": [10, wall_c, tile, Color(0.6, 0.65, 0.62), 0.15, 1.0],
		"ceil": [7, Color(0.93, 0.94, 0.94), Color.WHITE, Color(0.66, 0.68, 0.7), 0.6]}, rng)
	m.corners(w, d, h)
	var st := []
	var sp := []
	var cz := RoomKit.from_back(-1.0, 5.4)
	var back := -d / 2.0 + 0.005
	var side := -1.0 if rng.randf() < 0.5 else 1.0        # Freiwahl links (-1) oder rechts (+1), Warteecke gegenüber
	var wx := w / 2.0 - 0.005
	var yaw := -side * PI / 2.0

	# Theke: Kasse, Spuckschutz, Traubenzucker, Blutdruckmesser
	var reg := m.counter(Vector3(0.0, 0.0, cz), 3.0, "latten", Color(0.92, 0.9, 0.86), "stein")
	m.register(reg)
	m.put("spuckschutz", Vector3(0.1, 1.0, cz + 0.2), 0.0, {"shadow": false})
	m.put("reihe_riegel", Vector3(-0.9, 1.0, cz + 0.16), 0.0, {"scale": Vector3(0.62, 1, 1)})
	st.append({"pos": Vector3(-0.9, 1.1, cz + 0.36), "yaw": 0.0, "size": Vector2(0.6, 0.3), "ware": 4})
	m.put("blutdruck", Vector3(-0.45, 1.0, cz - 0.12), 0.3)
	m.put("schachteln", Vector3(0.5, 1.0, cz + 0.02), 0.6)

	# Rückwand: Schubladen, darauf Standgefäße und Mörser, darüber das Kreuz und der Name
	var cols := 4
	for i in cols:
		m.put("schubladenwand", Vector3(-1.5 + i, 0.0, back), 0.0, {"tint": wood, "solid": true})
	for i in 7:
		var x := -1.75 + i * 0.3
		if i == 3:
			m.put("moerser", Vector3(x, 2.15, back + 0.2), 0.7, {"scale": 1.2})
		else:
			m.put("apothekerglas_%d" % ((i + v) % 3), Vector3(x, 2.15, back + 0.2 + rng.randf_range(-0.02, 0.02)), rng.randf_range(-0.25, 0.25), {"scale": rng.randf_range(0.9, 1.15)})
	RetailProps.title(root, m, title, Vector3(-0.15, 2.68, back), [Color(0.1, 0.36, 0.24), Color(0.12, 0.3, 0.42), Color(0.14, 0.36, 0.26)][v].lerp(accent, 0.1), Color(0.96, 0.96, 0.92), "blech", 0.0, 2.4)
	m.put("apothekenkreuz", Vector3(1.55, 2.6, back))

	# Freiwahl: zwei hohe Regale, gegenüber ein halbhohes
	for i in 2:
		var at := Vector3(side * wx, 0.0, -0.25 + i * 1.02)
		var rows := []
		for r in 6:
			rows.append(BODY if (r == 0 or (r == 2 and i == 1)) else MED)
		RetailProps.rack(m, "gondel_hoch", at, yaw, rows, rng, {"tint": Color(0.93, 0.95, 0.94)})
		m.put(["regalkopf_gesund", "regalkopf_pflege"][i], at + Vector3(0, ShopModels.size_of("gondel_hoch").end.y, 0), yaw, {"tint": tile.darkened(0.45)})
		RoomProps2.station(st, at, yaw, 0.44, 1.0, 1.7, i, 1.0)
		RoomProps2.spot(sp, at + Vector3(0, 0, -0.42 if i == 0 else 0.42), yaw, 0.44, 0.62)      # neben der Mitte: das Fach bleibt erreichbar
	var low := Vector3(-side * wx, 0.0, 0.15)
	RetailProps.rack(m, "gondel", low, -yaw, [BODY, MED, MED, BODY], rng, {"tint": Color(0.93, 0.95, 0.94)})
	RoomProps2.station(st, low, -yaw, 0.44, 1.0, 1.3, 3, 0.8)
	RoomProps2.spot(sp, low, -yaw, 0.44, 0.65)

	# Warteecke gegenüber der Freiwahl
	m.push(Vector3(-side * wx, 0.0, 0.0), -yaw)
	var q := side
	for i in 2:
		m.put("stuhl_schale", Vector3(q * (-1.15 - i * 0.55), 0.0, 0.32), rng.randf_range(-0.06, 0.06), {"tint": tile.lerp(Color.WHITE, 0.35), "solid": true})
	m.put("plakat_%02d" % (3 + v % 2), Vector3(q * -1.4, 1.65, 0.0))
	m.put("uhr_0", Vector3(q * -0.15, 2.35, 0.0))
	m.put("schild_diskret", Vector3(q * 0.75, 1.75, 0.0))
	m.pop()
	m.put("prospektstaender", Vector3(side * (wx - 0.25), 0.0, 1.62), yaw, {"solid": true})
	m.put("waage", Vector3(side * (wx - 0.3), 0.0, 2.2), yaw, {"solid": true})
	m.put("wasserspender", Vector3(-side * (wx - 0.2), 0.0, -0.62), -yaw, {"solid": true})
	m.put("pflanze_bogenhanf", Vector3(-side * (wx - 0.3), 0.0, 2.35), 0.4)
	m.put("haenge_rezept", Vector3(0.0, h, cz + 0.35))
	for i in 2:
		m.lamp(root, "lampe_feld", Vector3(0.0, h, -1.1 + i * 2.3), Color(0.97, 0.99, 1.0), 1.0, 5.5)
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "h": h, "counter": reg, "clerk": Vector3(0.0, 0.0, cz - 0.7), "clerk_yaw": PI, "stations": st, "spots": sp}
