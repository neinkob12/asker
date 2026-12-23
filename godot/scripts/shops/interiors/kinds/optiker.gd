class_name RoomOptiker
extends RefCounted
## Optiker: beleuchtete Brillenwände, Drehständer, Spiegel zum Anprobieren, Beratungstisch, Messgerät mit Sehtafel.
## Gepflegt und ruhig, kaum Gebrauchsspuren. Warenfächer: 0 Sonnenbrillen (Wand), 1 Putztücher, 2 Lesebrillen (Drehständer).


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(4.6)
	var d := RoomKit.depth(5.2)
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = rng.randf_range(0.2, 0.34)
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.82, 0.84, 0.86), Color(0.77, 0.81, 0.76), Color(0.88, 0.82, 0.77)][v]
	var panel: Color = [Color(0.3, 0.42, 0.55), Color(0.3, 0.47, 0.42), Color(0.62, 0.42, 0.34)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [2, Color(0.62, 0.5, 0.37), Color(0.56, 0.45, 0.33), Color(0.3, 0.23, 0.17), 0.18],
		"wall": [10, wall_c, wall_c.darkened(0.08), panel.darkened(0.3), 0.3, 0.12],
		"ceil": [7, Color(0.93, 0.93, 0.93), Color.WHITE, Color(0.65, 0.65, 0.68), 0.6]}, rng)
	m.corners(w, d, h)
	var st := []
	var sp := []
	var cz := RoomKit.from_back(-1.2, 5.2)
	var back := -d / 2.0 + 0.005
	var left := -w / 2.0 + 0.005
	var right := w / 2.0 - 0.005

	# Theke mit Etuis und Spiegel, dahinter die Brillenwand
	var reg := m.counter(Vector3(0.0, 0.0, cz), 2.4, "holz", panel.lerp(Color.WHITE, 0.25), "nuss")
	m.register(reg)
	for i in 3:
		m.put("brillenetui_%d" % ((i + v) % 4), Vector3(-0.95 + 0.02 * i, 1.0 + i * 0.043, cz + 0.12), 0.3 - 0.2 * i)
	m.put("brille_%d" % (rng.randi() % 5), Vector3(-0.42, 1.0, cz + 0.05), 0.4)
	m.put("standspiegel", Vector3(-0.66, 1.0, cz - 0.12), 0.35)
	for i in 3:
		m.put("brillenwand_%d" % (i % 2), Vector3(-1.05 + i * 1.05, 0.3, back), 0.0, {"tint": panel.lerp(Color.WHITE, 0.55), "solid": true})

	# Linke Wand: Sonnenbrillen, dazwischen ein Spiegel
	for i in 2:
		m.put("brillenwand_%d" % (2 + i), Vector3(left, 0.3, -0.42 + i * 1.62), PI / 2.0, {"tint": panel.lerp(Color.WHITE, 0.55), "solid": true})
	m.put("wandspiegel", Vector3(left, 1.55, 0.39), PI / 2.0)
	m.put("wandbord_kurz", Vector3(left, 1.05, 0.39), PI / 2.0)
	m.put("brille_6", Vector3(left + 0.12, 1.05, 0.39), PI / 2.0 + 0.3)
	RoomProps2.station(st, Vector3(left, 0.0, 0.39), PI / 2.0, 0.24, 2.4, 1.8, 0, 1.2)
	RoomProps2.spot(sp, Vector3(left, 0.0, 0.0), PI / 2.0, 0.24, 0.65)

	# Rechte Wand: Pflege im Regal, Anprobe-Tisch mit Stühlen
	var care := Vector3(right, 0.0, -0.1)
	RetailProps.rack(m, "regal_hell_halb", care, -PI / 2.0, [["putztuecher"], ["etuireihe"], ["putztuecher", "etuireihe"]], rng)
	m.push(care, -PI / 2.0)
	var top := RetailProps.mark("regal_hell_halb", "boden3").y
	m.put("brille_1", Vector3(-0.3, top, 0.16), 0.3)
	m.put("brillenetui_1", Vector3(-0.05, top, 0.15), -0.2)
	m.put("pflanze_klein", Vector3(0.33, top, 0.16), 0.0)
	m.put("plakat_00", Vector3(0.0, 1.9, 0.0))
	m.pop()
	RoomProps2.station(st, care, -PI / 2.0, 0.34, 1.0, 1.0, 1, 0.7)
	RoomProps2.spot(sp, care, -PI / 2.0, 0.34, 0.62)
	m.put("tisch_klein", Vector3(right - 0.42, 0.0, 1.12), 0.0, {"solid": true})
	var ty := ShopModels.size_of("tisch_klein").end.y
	m.put("standspiegel", Vector3(right - 0.3, ty, 1.12), -PI / 2.0 - 0.2)
	m.put("brille_3", Vector3(right - 0.5, ty, 1.0), -1.2)
	m.put("brillenetui_2", Vector3(right - 0.48, ty, 1.26), 0.6)
	m.put("stuhl_schale", Vector3(right - 0.4, 0.0, 1.78), PI + 0.15, {"tint": panel.lerp(Color.WHITE, 0.5), "solid": true})

	# Vorn: Drehständer mit Lesebrillen; hinten in der Ecke das Messgerät mit Sehtafel
	var rack := Vector3(right - 0.42, 0.0, 2.22) if RoomKit.plan.is_empty() else Vector3(right - 0.42, 0.0, 2.2)
	m.put("brillenstaender", rack, rng.randf_range(-0.3, 0.3), {"solid": true})
	RoomProps2.station(st, rack, -PI / 2.0, 0.2, 0.6, 1.3, 2, 0.95)
	RoomProps2.spot(sp, rack, -PI / 2.0, 0.24, 0.65)
	m.put("messgeraet", Vector3(right - 0.42, 0.0, cz - 0.2), -PI / 2.0, {"solid": true})
	m.put("sehtafel", Vector3(right, 1.9, cz - 0.2), -PI / 2.0)
	m.put("uhr_2", Vector3(left, 2.55, -1.55), PI / 2.0)
	m.put("pflanze_gummibaum", Vector3(left + 0.32, 0.0, 2.2), 0.9, {"scale": 0.85})
	RetailProps.title(root, m, title, Vector3(0.0, 2.72, back), panel.lerp(accent, 0.1).darkened(0.35), Color(0.97, 0.96, 0.93), "blech")
	for i in 2:
		m.lamp(root, "lampe_feld", Vector3(0.0, h, -1.0 + i * 2.0), Color(1.0, 0.95, 0.88), 0.95, 5.5)
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "h": h, "counter": reg, "clerk": Vector3(0.0, 0.0, cz - 0.72), "clerk_yaw": PI, "stations": st, "spots": sp}
