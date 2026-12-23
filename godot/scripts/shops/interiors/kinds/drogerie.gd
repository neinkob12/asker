class_name RoomDrogerie
extends RefCounted
## Drogerie: Regalwände mit leuchtenden Blenden je Abteilung, zwei Gondeln, Kasse mit Laufband, Duftregal, Schminktisch, Aktionskorb.
## Kühles, gleichmäßiges Licht, gepflegt. Warenfächer: 0 Shampoo, 1 Pflaster, 2 Deo, 3 Vitamine, 4 Riegel.

const HAIR := ["reihe_haar_0", "reihe_haar_1", "reihe_haar_2"]
const BODY := ["reihe_koerper_0", "reihe_koerper_1", "reihe_koerper_2"]
const HEALTH := ["reihe_gesund_0", "reihe_gesund_1", "medreihe_1", "medreihe_4"]
const HOME := ["reihe_putz_0", "reihe_putz_1", "reihe_putz_2"]
const MED := ["medreihe_0", "medreihe_2", "medreihe_3", "medreihe_5"]
const SCENT := ["flakonreihe_0", "flakonreihe_1"]
const PALE := Color(0.95, 0.95, 0.94)


static func _rows(goods: Array, n: int) -> Array:
	var out := []
	for i in n:
		out.append(goods)
	return out


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(7.0)
	var d := RoomKit.depth(7.2)
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = rng.randf_range(0.28, 0.42)
	var v := rng.randi() % 3
	var head: Color = [Color(0.16, 0.32, 0.6), Color(0.1, 0.46, 0.43), Color(0.56, 0.18, 0.36)][v]
	var floor_c: Color = [Color(0.78, 0.78, 0.76), Color(0.76, 0.73, 0.68), Color(0.71, 0.73, 0.75)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, floor_c, floor_c.darkened(0.05), floor_c.darkened(0.22), 0.6],
		"wall": [10, Color(0.9, 0.9, 0.87), Color(0.84, 0.86, 0.87), Color(0.7, 0.73, 0.75), 0.3, 0.3],
		"ceil": [7, Color(0.93, 0.94, 0.94), Color.WHITE, Color(0.66, 0.68, 0.7), 0.6]}, rng)
	m.corners(w, d, h)
	var st := []
	var sp := []
	var side := -1.0 if rng.randf() < 0.5 else 1.0        # Pflege links oder rechts
	var wx := w / 2.0 - 0.005
	var back := -d / 2.0 + 0.005
	var top := ShopModels.size_of("gondel_hoch").end.y

	# Regalwände: vier Abteilungen zu je zwei Metern
	var bays := [["pflege", HAIR, 0], ["koerper", BODY, 2], ["gesund", HEALTH, 3], ["haushalt", HOME, -1]]
	for i in bays.size():
		var s := side if i < 2 else -side
		var yaw := -s * PI / 2.0
		var e: Array = bays[i]
		var z := 1.35 - (i % 2) * 2.1
		for q in 2:
			var at := Vector3(s * wx, 0.0, z - 0.5 + q)
			RetailProps.rack(m, "gondel_hoch", at, yaw, _rows(e[1], 6), rng, {"tint": PALE})
			m.put("regalkopf" + ("_" + str(e[0]) if q == (0 if s > 0.0 else 1) else ""), at + Vector3(0, top, 0), yaw, {"tint": head})
		if int(e[2]) >= 0:
			RoomProps2.station(st, Vector3(s * wx, 0.0, z), yaw, 0.44, 2.0, 1.8, int(e[2]), 1.0)
		RoomProps2.spot(sp, Vector3(s * wx, 0.0, z), yaw, 0.44, 0.62)

	# Gondeln: von beiden Seiten bestückt, Kopfenden mit Angebot
	for c in 2:
		var gx := (-1.0 if c == 0 else 1.0) * (w / 2.0 - 1.75)
		var goods: Array = [[HAIR, BODY], [MED, HEALTH]][c]
		var wares: Array = [[0, 2], [1, 3]][c]
		for f in 2:
			var s := -1.0 if f == 0 else 1.0
			var yaw := s * PI / 2.0
			for q in 2:
				RetailProps.rack(m, "gondel", Vector3(gx, 0.0, 0.25 + q), yaw, _rows(goods[f], 4), rng, {"tint": PALE})
			RoomProps2.station(st, Vector3(gx, 0.0, 0.75), yaw, 0.44, 2.0, 1.25, int(wares[f]), 0.8)
			RoomProps2.spot(sp, Vector3(gx, 0.0, 0.75), yaw, 0.44, 0.5)
		m.put("schild_sale", Vector3(gx, 1.15, 1.752), 0.0, {"shadow": false, "scale": 0.8})
		m.put(["haenge_pflege", "haenge_gesund"][c], Vector3(gx, h, 0.75))

	# Kasse mit Laufband, davor Riegel
	var cz := RoomKit.from_back(-1.75, 7.2)
	var reg := m.counter(Vector3(0.2, 0.0, cz), 2.6, "lack", PALE.lerp(head, 0.75), "stein")
	m.register(reg)
	m.put("laufband", Vector3(-0.35, 1.0, cz), 0.0)
	for i in 4:
		m.put("pflege_%02d" % [1, 13, 8, 7][i], Vector3(-0.82 + i * 0.13, 1.04, cz + rng.randf_range(-0.12, 0.12)), rng.randf_range(-0.5, 0.5))
	var snack := Vector3(1.95, 0.0, cz - 0.1)
	RetailProps.rack(m, "gondel", snack, 0.0, _rows(["reihe_riegel"], 4), rng, {"tint": PALE})
	RoomProps2.station(st, snack, 0.0, 0.44, 0.9, 1.1, 4, 0.7)
	RoomProps2.spot(sp, snack, 0.0, 0.44, 0.7)

	# Rückwand: Düfte hinter der Kasse, daneben der Schminktisch
	for i in 3:
		var at := Vector3(-0.8 + i, 0.0, back)
		RetailProps.rack(m, "regal_weiss", at, 0.0, _rows(SCENT, 5), rng)
	RetailProps.title(root, m, title, Vector3(0.2, 2.75, back), head.lerp(accent, 0.1), Color(0.97, 0.97, 0.95), "blech", 0.0, 2.8)
	var mx := -side * (w / 2.0 - 0.75)
	m.lamp(root, "schminktisch", Vector3(mx, 0.0, back), Color(1.0, 0.86, 0.68), 0.6, 2.2, {"tint": head.lerp(Color.WHITE, 0.55)})
	var desk := RetailProps.mark("schminktisch", "oben").y
	m.put("lippenstifte", Vector3(mx - 0.32, desk, back + 0.26), 0.1)
	m.put("nagellack", Vector3(mx + 0.3, desk, back + 0.27), -0.12)
	m.put("hocker", Vector3(mx + 0.05, 0.0, back + 0.85), 0.3, {"solid": true})
	m.put("plakat_%02d" % [6, 4, 11][v], Vector3(side * (w / 2.0 - 0.75), 1.6, back))
	m.put("schild_personal", Vector3(side * (w / 2.0 - 0.75), 2.25, back))
	m.put("uhr_0", Vector3(side * wx, 2.45, -2.9), -side * PI / 2.0)

	# Eingang: Aktionskorb, Einkaufskörbe, Prospekte
	var ax := -side * (w / 2.0 - 1.0)
	m.put("aktionskorb", Vector3(ax, 0.0, 2.85), -side * 0.08, {"solid": true})
	RoomProps2.station(st, Vector3(ax, 0.0, 2.85), PI, 0.32, 0.9, 0.9, 0, 0.75)
	RoomProps2.spot(sp, Vector3(ax, 0.0, 2.85), PI, 0.32, 0.6)
	m.put("prospektstaender", Vector3(side * (wx - 0.25), 0.0, 3.05), -side * PI / 2.0, {"solid": true})
	m.put("korb", Vector3(side * (w / 2.0 - 1.15), 0.0, 3.05), 0.1, {"solid": true})
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.9, 1.3]:
			var at := Vector3(x * (w / 2.0 - 1.75), h, z)
			if x * z < 0.0:
				m.lamp(root, "lampe_feld", at, Color(0.97, 0.99, 1.0), 1.05, 6.5)
			else:
				m.put("lampe_feld", at)
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "h": h, "counter": reg, "clerk": Vector3(0.75, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
