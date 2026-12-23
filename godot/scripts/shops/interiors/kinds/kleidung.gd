class_name RoomKleidung
extends RefCounted
## Modegeschäft: Kleiderstangen, Tisch mit gefalteten Pullovern, Schuhe und Taschen im Regal, Sockenwand, Puppen, Umkleide mit Vorhang,
## Standspiegel, warmes Licht. Warenfächer: 0 Stange (Kapuzenpulli), 1 Tisch (Mütze), 2 Tasche, 3 Socken.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(5.6)
	var d := RoomKit.depth(6.2)
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = rng.randf_range(0.28, 0.45)
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.84, 0.8, 0.73), Color(0.36, 0.42, 0.46), Color(0.76, 0.62, 0.56)][v]
	var floor_c: Color = [Color(0.58, 0.45, 0.32), Color(0.5, 0.42, 0.34), Color(0.62, 0.52, 0.42)][v]
	var cloth: Color = [Color(0.72, 0.3, 0.26), Color(0.86, 0.66, 0.36), Color(0.36, 0.5, 0.52)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [2, floor_c, floor_c.darkened(0.12), Color(0.12, 0.1, 0.08), 0.18],
		"wall": [10, wall_c, wall_c.darkened(0.08), wall_c.darkened(0.45), 0.3, 0.12],
		"ceil": [7, Color(0.9, 0.88, 0.85), Color.WHITE, Color(0.6, 0.58, 0.55), 0.6]}, rng)
	m.corners(w, d, h)
	var st := []
	var sp := []
	var cz := RoomKit.from_back(-2.0, 6.2)
	var back := -d / 2.0 + 0.005
	var left := -w / 2.0 + 0.005
	var right := w / 2.0 - 0.005

	# Theke links hinten mit Tragetaschen; dahinter Bord mit Taschen
	var reg := m.counter(Vector3(maxf(-1.2, left + 1.15), 0.0, cz), 2.2, "latten", Color(0.5, 0.38, 0.28), "dunkel")
	m.register(reg)
	m.put("tragetaschen", Vector3(-1.82, 1.0, cz - 0.02), 0.15)
	m.put("pullistapel_%d" % (rng.randi() % 5), Vector3(-1.25, 1.0, cz + 0.02), 0.1, {"scale": 0.92})
	for i in 2:
		m.put("wandbord_dunkel", Vector3(-1.75 + i * 1.1, 1.72, back))
		m.put("taschenreihe_%d" % i, Vector3(-1.75 + i * 1.1, 1.72, back - 0.03), 0.0, {"shadow": false})
	RetailProps.title(root, m, title, Vector3(-1.2, 2.62, back), cloth.darkened(0.5).lerp(accent, 0.1), Color(0.97, 0.93, 0.85), "holz", 0.0, 2.4)

	# Stangen: links vorn, rechts zwei
	var key := func(i: int) -> String: return "kleiderstange_%d" % ((i + v) % 4)
	for q: Array in [[Vector3(left + 0.42, 0.0, 1.45), PI / 2.0, 0], [Vector3(right - 0.42, 0.0, 0.0), -PI / 2.0, 1]]:
		m.put(key.call(int(q[2])), q[0], q[1], {"solid": true})
		RoomProps2.station(st, q[0], q[1], 0.3, 1.3, 1.3, 0, 0.95)
		RoomProps2.spot(sp, q[0], q[1], 0.3, 0.66)
	m.put("wandstange", Vector3(left, 1.95, 0.1), PI / 2.0)
	m.put("schuhkartons", Vector3(left + 0.22, 0.0, -0.2), PI / 2.0 + 0.1, {"solid": true})
	m.put("schuhkartons", Vector3(left + 0.22, 0.0, 0.32), PI / 2.0 - 0.06, {"solid": true})

	# Sockenwand rechts vorn
	var socks := Vector3(right, 0.0, 1.55)
	m.put("sockenwand", socks + Vector3(0, 0.45, 0), -PI / 2.0, {"solid": true})
	RoomProps2.station(st, socks, -PI / 2.0, 0.12, 1.0, 1.5, 3, 1.2)
	RoomProps2.spot(sp, socks, -PI / 2.0, 0.12, 0.8)
	m.put("guertelstange", Vector3(right, 1.75, 2.42), -PI / 2.0)

	# Tisch mit Pullovern und Mützen
	var aside := RoomKit.door_x() < -0.4                     # Tür links: der Tisch rückt in die Mitte
	var t := Vector3(0.3 if aside else -1.32, 0.0, 0.25)
	m.put("buechertisch", t, 0.0, {"solid": true})
	m.push(t, 0.0)
	var top := RetailProps.mark("buechertisch", "oben").y
	var under := RetailProps.mark("buechertisch", "unten").y
	for i in 4:
		m.put("pullistapel_%d" % ((i + v) % 5), Vector3(-0.46 + i * 0.31, top, -0.2), rng.randf_range(-0.05, 0.05), {"scale": Vector3(1, 0.75 + 0.1 * (i % 3), 1)})
		m.put("pullistapel_%d" % ((i + v + 2) % 5), Vector3(-0.46 + i * 0.31, under, 0.0), rng.randf_range(-0.05, 0.05))
	m.put("muetzenreihe", Vector3(0.0, top, 0.1), 0.0, {"shadow": false})
	m.pop()
	RoomProps2.station(st, t, 0.0, 0.42, 1.2, 0.9, 1, 0.8)
	RoomProps2.spot(sp, t, 0.0, 0.42, 0.62)

	# Rückwand Mitte: Regal mit Taschen und Schuhen; rechts hinten die Umkleide
	for i in 2:
		RetailProps.rack(m, "regal_hell", Vector3(0.62 + i * 1.0, 0.0, back), 0.0, [["schuhreihe_0", "schuhreihe_2"], ["schuhreihe_1"], ["schuhreihe_0", "schuhreihe_2"], ["jeansreihe", "pullireihe"], ["taschenreihe_%d" % i], ["taschenreihe_%d" % (1 - i)]], rng)
	RoomProps2.station(st, Vector3(1.12, 0.0, back), 0.0, 0.34, 1.9, 1.8, 2, 1.1)
	RoomProps2.spot(sp, Vector3(1.0, 0.0, back), 0.0, 0.34, 0.7)
	m.put("umkleide", Vector3(right, 0.0, -1.42), -PI / 2.0, {"tint": cloth.lerp(Color.WHITE, 0.15), "solid": true})
	m.put("schild_umkleide", Vector3(right, 2.42, -1.42), -PI / 2.0)
	m.put("hocker", Vector3(right - 1.42, 0.0, -0.72), 0.5, {"scale": 0.95, "solid": true})

	# Vorn: Puppen und Spiegel
	m.put("puppe_%d" % (rng.randi() % 2), Vector3(RoomKit.door_x() + 0.95 if aside else -1.05, 0.0, 2.45), 0.35, {"solid": true})
	m.put("puppe_%d" % (2 + rng.randi() % 2), Vector3(1.12, 0.0, 2.5), -0.35, {"solid": true})
	m.put("spiegel_gross", Vector3(left, 0.0, 2.56), PI / 2.0, {"solid": true})
	m.put("pflanze_palme", Vector3(right - 0.35, 0.0, 2.72), 0.6, {"scale": 0.7})
	m.put("haenge_sale", Vector3(t.x, h, 0.3))
	m.put("uhr_1", Vector3(left, 2.45, -1.6), PI / 2.0)
	m.put("teppich", Vector3(right - 1.2, 0.0, -1.42), 0.0, {"tint": cloth.lerp(Color.WHITE, 0.6), "scale": Vector3(0.3, 1, 0.5)})
	for i in 3:
		m.lamp(root, "lampe_schiene", Vector3([-1.2, 0.9, 0.0][i], h, [-0.9, -0.6, 1.7][i]), Rooms.WARM, 0.85, 5.5, {}, [0.0, 0.0, 0.0][i])
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "h": h, "counter": reg, "clerk": Vector3(reg.x - 0.85, 0.0, cz - 0.7), "clerk_yaw": PI, "stations": st, "spots": sp}
