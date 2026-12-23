class_name RoomBaeckereiCafe
extends RefCounted
## Bäckerei mit Café-Bereich (Auftrag 56, neu eingerichtet in Auftrag 64): lange dunkle Theke mit drei Vitrinen, Brotwand unter der leuchtenden
## Ähre, Ladenbackofen, daneben die Kaffeebar mit Siebträger, Bänke an der Wand, Tische am Fenster, Holzlatten an der Decke.
## Warenfächer: Käsebrötchen und Laugenbrezel (Körbe auf der Theke), Butterkuchen (Vitrine), Kaffee (Selbstbedienung).

const DARK_WOOD := Color(0.24, 0.17, 0.12)
const OAK := Color(0.66, 0.48, 0.3)
const AMBER := Color(0.96, 0.64, 0.2)


## Leuchtende Ähre an der Wand (Zeichen des Hauses, erfunden).
static func _ear(b: RoomBatch, pos: Vector3, s: float) -> void:
	b.push(pos, 0.0)
	b.box(Vector3(0.018, s * 1.15, 0.018), Vector3(0, s * 0.42, 0.02), AMBER, 1.6, false)
	for i in 5:
		for k: float in [-1.0, 1.0]:
			b.push(Vector3(k * 0.045 * s * 2.0, s * (0.28 + 0.16 * i), 0.02), 0.0, 0.0)
			b.sphere(0.05 * s * 1.6, Vector3.ZERO, AMBER, Vector3(0.55, 1.15, 0.3), 1.5, 7, 4)
			b.pop()
	b.sphere(0.05 * s * 1.6, Vector3(0, s * 1.1, 0.02), AMBER, Vector3(0.5, 1.3, 0.3), 1.5, 7, 4)
	b.pop()


## Nächste Stelle zwischen zwei Deckenlatten (dort hängen die Lampen).
static func _between(x: float) -> float:
	return -3.9 + (roundf((x + 3.9) / 0.78 - 0.5) + 0.5) * 0.78


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(9.0)
	var d := RoomKit.depth(7.6)
	var h := ShopBalance.ROOM_HEIGHT
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = 0.5
	var v := rng.randi() % 3
	var wall: Color = [Color("#d9c19a"), Color("#b9ab8c"), Color("#dfcfae")][v]
	var front: Color = [Color("#5c3f2b"), Color("#33483f"), Color("#6a3a2a")][v]
	var wood: Color = [Color("#b07c4a"), Color("#a06e42"), Color("#c1935f")][v]
	var panel := Color("#6b4a33")
	m.shell(root, w, d, h, {
		"floor": {"art": 1, "farbe1": Color("#a89880"), "farbe2": Color("#968871"), "fuge": Color("#3f382f"), "mass": Vector2(0.6, 0.6), "reihe": 0.5, "rau": 0.4},
		"wall": {"art": 0, "farbe1": wall, "farbe2": wall.darkened(0.15), "sockel_art": 2, "sockel_h": 1.05, "sockel1": panel, "sockel2": panel.lightened(0.06),
			"sockel_fuge": panel.darkened(0.55), "sockel_mass": Vector2(1.05, 0.12), "sockel_rau": 0.4},
		"ceil": {"art": 0, "farbe1": Color("#5e4e3f"), "farbe2": Color("#524437")},
		"trim": panel.darkened(0.25)}, rng)
	var st := []
	var sp := []
	var flip := -1.0 if rng.randf() < 0.5 else 1.0        # Brotseite rechts (1) oder links (-1), das Café liegt gegenüber
	var cx := flip * 1.3
	var cz := RoomKit.from_back(-1.35, 7.6)
	var back := -d * 0.5
	var top := ShopModels.TOP
	# Theke: drei Vitrinen, dann die Platte mit Körben und Kasse; von links nach rechts, damit die Kasse immer rechts steht
	var x0 := cx - 2.6
	for i in 3:
		RoomBaeckerei.vitrine(m, Vector3(x0 + 0.5 + i, 0, cz), [0, 1, 2][i], front, rng)
	m.put("vitrine_seite", Vector3(x0 + 3.0, 0, cz), 0.0, {"tint": front})
	RoomProps2.station(st, Vector3(x0 + 1.5, 0, cz), 0.0, 0.40, 0.8, 0.6, 2, 0.82)
	RoomProps2.spot(sp, Vector3(x0 + 0.6, 0, cz), 0.0, 0.40, 0.75)
	x0 += 3.02
	var length := cx + 2.6 - x0
	var reg := m.counter(Vector3(x0 + length * 0.5, 0, cz), length, "holz", front, "nuss")
	m.register(reg, 0.0, 1.0)
	m.put("korb_kaesebroetchen", Vector3(x0 + 0.26, top, cz + 0.16), 0.05)
	m.put("korb_brezeln", Vector3(x0 + 0.76, top, cz + 0.15), -0.06)
	m.put("tuetenstapel", Vector3(x0 + 0.3, top, cz - 0.2), PI + 0.1, {"scale": 0.9})
	m.put("trinkgeldglas", reg + Vector3(-0.26, 0, 0.28), 0.4)
	RoomProps2.station(st, Vector3(x0 + 0.26, 0, cz), 0.0, 0.42, 0.44, 0.35, 0, 1.08)
	RoomProps2.station(st, Vector3(x0 + 0.76, 0, cz), 0.0, 0.42, 0.46, 0.35, 1, 1.08)
	# Rückwand Brotseite: Backofen in der Ecke, vier Regale
	var oven := Vector3(flip * 4.03, 0, back + 0.36)
	m.put("backofen", oven, 0.0, {"solid": true})
	for i in 3:
		m.put("brotregal_" + "abc"[(i + v) % 3], Vector3(flip * (3.08 - 1.005 * i), 0, back + 0.005), 0.0, {"tint": wood, "solid": true})
	RoomProps.title_sign(root, b, title, Vector3(flip * 2.08 + 0.25, 2.58, back + 0.06), DARK_WOOD.lerp(accent, 0.25), 2.8)
	_ear(b, Vector3(flip * 2.08 - 1.45, 2.3, back + 0.03), 0.55)
	m.put("korb_baguettes", Vector3(flip * 0.26, 0, back + 0.27), rng.randf() * TAU, {"solid": true})
	# Kaffeebar daneben
	for i in 3:
		m.put(["cafe_buffet", "cafe_buffet", "spuelbecken_theke"][i], Vector3(flip * (-0.5 - 1.0 * i), 0, back + 0.01), 0.0, {"tint": front, "solid": true})
	m.put("siebtraeger", Vector3(flip * -0.55, 0.91, back + 0.27), 0.0, {"scale": 0.95})
	m.put("kaffeemuehle", Vector3(flip * -1.11, 0.91, back + 0.2), 0.1)
	m.put("milchkaennchen", Vector3(flip * -1.31, 0.91, back + 0.34), 0.7)
	RoomBaeckerei.menu_board(m, b, "tafel_cafe", Vector3(flip * -0.6, 1.95, back + 0.005))
	m.put("rueckwand_cafe", Vector3(flip * -1.85, 1.56, back + 0.002))
	m.put("bohnensack", Vector3(flip * -3.3, 0, back + 0.32), 0.25, {"solid": true})
	m.put("pflanze_gummibaum", Vector3(flip * -4.12, 0, back + 0.95), rng.randf() * TAU, {"solid": true})
	# Café: Bänke an der Seitenwand, davor Tische mit Stühlen
	var bx := -flip * (w * 0.5 - 0.24)
	var yaw := flip * PI * 0.5
	for i in 3:
		var z := -0.95 + i * 1.42
		m.put("bank_holz", Vector3(bx, 0, z), yaw, {"solid": true})
		b.box(Vector3(0.3, 0.05, 1.12), Vector3(bx, 0.478, z), front.lightened(0.18), 0.0, false)
		var t := Vector3(bx + flip * 0.62, 0, z)
		RoomBaeckerei.table_top(m, t, 0.75, "tisch_klein", rng)
		m.put("stuhl_bistro", t + Vector3(flip * rng.randf_range(0.5, 0.62), 0, rng.randf_range(-0.05, 0.05)), -yaw + rng.randf_range(-0.2, 0.2), {"solid": true})
		sp.append({"pos": t + Vector3(flip * 0.58, 0, 0), "yaw": -yaw, "act": "sit"})
		if i != 1:
			m.put("bild_%d" % ((i * 3 + v) % 8), Vector3(-flip * (w * 0.5 - 0.002), 1.75, z), yaw)
	# Tische am Fenster auf der Brotseite
	# und einer frei im Raum, mit Abstand zum Weg von der Tür zur Kasse
	for p: Vector3 in [Vector3(flip * 2.9, 0, 2.35), Vector3(flip * -1.55, 0, 1.05)]:
		RoomBaeckerei.table_top(m, p, 0.748, "tisch_rund", rng)
		var a := rng.randf_range(-0.4, 0.4)
		for s: float in [0.0, PI]:
			var o := Vector3(cos(a + s), 0, sin(a + s)) * rng.randf_range(0.54, 0.62)
			m.put("stuhl_bistro", p + o, atan2(-o.x, -o.z) + rng.randf_range(-0.15, 0.15), {"solid": true})
			if s == 0.0:
				sp.append({"pos": p + o, "yaw": atan2(-o.x, -o.z), "act": "sit"})
	# Tortentisch in der Mitte: Glocke auf Fuß, Stapel Teller, Servietten; daneben ein großer Gummibaum
	var show := Vector3(flip * 1.5, 0, 1.3)
	m.put("tisch_klein", show, rng.randf_range(-0.08, 0.08), {"solid": true})
	m.put("kuchenglocke", show + Vector3(-0.1, 0.75, -0.08), rng.randf() * TAU)
	m.put("untertassen_stapel", show + Vector3(0.2, 0.75, 0.14), rng.randf() * TAU)
	m.put("korb_kaesebroetchen" if v == 1 else "tuetenstapel", show + Vector3(-0.04, 0.75, 0.21), rng.randf_range(-0.1, 0.1), {"scale": 0.7})
	m.put("pflanze_gummibaum", show + Vector3(flip * 0.66, 0, 0.0), rng.randf() * TAU, {"scale": 1.2, "solid": true})
	# Selbstbedienung an der Brotseite, Wandbord darüber
	var sx := flip * (w * 0.5 - 0.01)
	var kz := 0.05
	m.put("cafe_buffet", Vector3(sx, 0, kz), -yaw, {"tint": wood, "solid": true})
	m.put("filterkaffee", Vector3(sx - flip * 0.22, 0.91, kz - 0.14), -yaw)
	m.put("to_go_becher", Vector3(sx - flip * 0.2, 0.91, kz + 0.33), -yaw + 0.2)
	m.put("kreide_baecker", Vector3(sx, 1.85, kz), -yaw)
	RoomProps2.station(st, Vector3(sx, 0, kz), -yaw, 0.5, 0.95, 0.5, 3, 1.12)
	RoomProps2.spot(sp, Vector3(sx, 0, kz), -yaw, 0.48, 0.8)
	m.put("wandbord", Vector3(sx, 1.6, 1.6), -yaw)
	for i in 4:
		m.put(["bohnentuete_a", "wasserglas", "bohnentuete_b", "bohnentuete_c"][i], Vector3(sx - flip * 0.13, 1.6, 1.28 + i * 0.21), -yaw + rng.randf_range(-0.2, 0.2), {"scale": 0.9})
	m.put("uhr_%d" % (rng.randi() % 4), Vector3(sx, 2.35, 2.55), -yaw, {"scale": 1.2})
	m.put("pflanze_gummibaum", Vector3(flip * (w * 0.5 - 0.4), 0, d * 0.5 - 0.45), rng.randf() * TAU, {"solid": true})
	m.put("muelleimer", Vector3(sx - flip * 0.2, 0, kz + 0.72), 0.2, {"solid": true})
	m.put("fussmatte", Vector3(float(RoomKit.plan.get("door_x", 0.0)), 0.0, d * 0.5 - 0.55), 0.0)
	RoomBaeckerei.papers(b, Vector3(bx, 0.503, 0.12), rng)
	# Holzlatten an der Decke, Körbe über der Theke, Schirme über den Tischen
	for i in 11:
		b.box(Vector3(0.07, 0.12, d - 0.4), Vector3(-w / 2.0 + 0.6 + i * 0.78, h - 0.06, 0), OAK.darkened(0.15), 0.0, false)
	for i in 2:
		m.lamp(root, "lampe_korb", Vector3(_between(cx + [-2.1, 2.2][i]), h, cz + 0.1), Rooms.WARM, 1.5 if i == 1 else 0.8, 6.5, {"shadow": false})
	for i in 3:
		m.lamp(root, "lampe_birne", Vector3(_between(bx + flip * 0.62), h, -0.95 + i * 1.42), Color(1.0, 0.78, 0.5), 1.4 if i == 1 else 0.0, 5.5, {"shadow": false})
	m.lamp(root, "lampe_schirm", Vector3(_between(flip * 2.9), h, 2.3), Color(1.0, 0.78, 0.5), 1.2, 5.5, {"tint": front, "shadow": false})
	m.put("aufsteller_baecker", Vector3(flip * -1.35, 0.0, 2.95), PI + flip * 0.35, {"solid": true})
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(reg.x - 0.56, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
