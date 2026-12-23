class_name RoomHaushalt
extends RefCounted
## Haushaltswaren (Auftrag 64): vollgestellte Holzregale mit Töpfen, Geschirr, Kerzen, Dosen und Werkzeug, Thementische, Grabbelkorb,
## Besen, Eimer, Wäscheständer und viele bunte Lampen. Auch für Sonderposten. Warenfächer: 0 Becher, 1 Kerzen, 2 Taschen, 3 Süßes.
## Modelle: tools/shopretail_technik.py.

const POP := [Color(0.72, 0.28, 0.22), Color(0.82, 0.6, 0.24), Color(0.32, 0.52, 0.42), Color(0.24, 0.42, 0.56), Color(0.74, 0.48, 0.5), Color(0.84, 0.8, 0.72), Color(0.5, 0.66, 0.66)]
## Regalböden von unten nach oben, je Regalfeld (links und rechts).
const LEFT := [
	["kartons", "becher", "schuesseln", "vasen", "dosen"],
	["kartons", "tuecher", "becher", "teller", "kartons"],
	["kartons", "tuecher", "koerbe", "birnen", "kartons"],
	["putzmittel", "birnen", "tuecher", "werkzeug", "vasen"]]
const RIGHT := [
	["kartons", "birnen", "vasen", "kerzen", "kartons"],
	["birnen", "tuecher", "kerzen", "glaeser", "kartons"],
	["kartons", "birnen", "werkzeug", "birnen", "dosen"],
	["pfannen", "toepfe", "kartons", "dosen", "kartons"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(7.4)
	var d := 7.4
	var h := 3.2
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = 0.4
	var st := []
	var sp := []
	var v := rng.randi() % 3
	var wood: Color = [Color(0.72, 0.54, 0.36), Color(0.5, 0.36, 0.25), Color(0.86, 0.76, 0.6)][v]
	var wall_c: Color = [Color(0.76, 0.7, 0.6), Color(0.6, 0.68, 0.67), Color(0.74, 0.62, 0.55)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [2, Color(0.52, 0.4, 0.28), Color(0.45, 0.34, 0.23), Color(0.22, 0.16, 0.1), 0.18],
		"wall": [11, wall_c, wall_c.darkened(0.15), wall_c.darkened(0.35), 0.14, 0.2],
		"ceil": [0, Color(0.8, 0.77, 0.71), Color.WHITE, Color.WHITE, 1.0]}, rng)
	m.corners(w, d, h)
	var left := -w / 2.0 + 0.005
	var right := w / 2.0 - 0.005
	var back := -d / 2.0 + 0.005

	# Wandregale
	var zs := [1.52, 0.5, -0.98, -2.0]
	for i in 4:
		for s: float in [-1.0, 1.0]:
			var rows := []
			for key: String in (LEFT if s < 0.0 else RIGHT)[i]:
				rows.append(["hausreihe_" + key])
			var x := left if s < 0.0 else right
			RetailProps.rack(m, "regal_holz", Vector3(x, 0.0, zs[i]), -s * PI / 2.0, rows, rng)
			if i == (1 if s < 0.0 else 2):
				m.put("waeschekorb", Vector3(x - s * 0.17, 2.1, zs[i]), -s * PI / 2.0, {"scale": 0.8, "tint": POP[(i * 2 + v) % POP.size()]})
			else:
				m.put("kartonstapel", Vector3(x - s * 0.17, 2.1, zs[i] - s * (0.18 - 0.1 * (i % 3))), -s * PI / 2.0 + 0.04 * (i - 1), {"scale": 0.55 - 0.05 * (i % 2)})
	for e: Array in [[-1.0, 1.0, 0, 2.0], [1.0, 1.0, 1, 2.0], [-1.0, -1.5, 2, 2.0], [1.0, -1.5, 0, 2.0]]:
		var at := Vector3(e[0] * (w / 2.0 - 0.2), 0.0, e[1])
		var yaw: float = -e[0] * PI / 2.0
		RoomProps2.station(st, at, yaw, 0.2, e[3], 2.0, e[2])
		RoomProps2.spot(sp, at, yaw, 0.2, 0.6)

	# Vier Thementische in der Mitte
	var off := rng.randi() % 3
	for i in 4:
		var s := -1.0 if i % 2 == 0 else 1.0
		var at := Vector3(s * 1.62, 0.0, 1.55 - floorf(i / 2.0) * 1.75)
		var ware := (i + off) % 3
		m.push(at, -s * PI / 2.0)
		m.put("thementisch", Vector3.ZERO, 0.0, {"tint": wood.lightened(0.1), "solid": true})
		m.put("auslage_%d" % [0, 2, 1][ware], Vector3(0, 0.78, 0))
		m.put("preis_%02d" % ((i * 7 + v) % 24), Vector3(0.0, 0.78, 0.36))
		m.pop()
		RoomProps2.station(st, at, -s * PI / 2.0, 0.43, 1.3, 0.5, ware, 0.9)
		RoomProps2.spot(sp, at, -s * PI / 2.0, 0.43, 0.6)

	# Theke, dahinter Regale mit Kartons, darüber die Pfannenstange
	var cz := -1.9
	var reg := m.counter(Vector3(0.0, 0.0, cz), 2.4, "latten", [Color(0.42, 0.3, 0.2), Color(0.24, 0.38, 0.38), Color(0.5, 0.28, 0.22)][v], "holz")
	m.register(reg)
	m.put("riegelauslage", Vector3(-0.35, 1.0, cz + 0.12))
	m.put("handtuchstapel", Vector3(-0.92, 1.0, cz), 0.25, {"scale": 0.9})
	m.put("schild_kasse", Vector3(0.0, 0.72, cz + 0.32))
	st.append({"pos": Vector3(-0.35, 1.2, cz + 0.44), "yaw": 0.0, "size": Vector2(0.6, 0.35), "ware": 3})
	for i in 3:
		RetailProps.rack(m, "regal_holz_halb", Vector3(-1.02 + i * 1.02, 0.0, back), 0.0, [["hausreihe_kartons"], ["hausreihe_kartons"], ["hausreihe_kartons"], [["hausreihe_dosen", "hausreihe_kartons", "hausreihe_vasen"][i]]], rng)
	m.put("pfannenwand", Vector3(-0.72, 2.2, back))
	m.put("kreide_haushalt", Vector3(0.75, 1.86, back))
	RetailProps.title(root, m, title, Vector3(0.0, 2.74, back + 0.02), Color(0.3, 0.17, 0.12), Color(0.96, 0.88, 0.68), "holz", 0.0, 2.6)
	var name_label: Label3D = root.get_child(-1)                # lange Namen bleiben auf dem Schild
	name_label.pixel_size = minf(name_label.pixel_size, 2.3 / ThemeDB.fallback_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, name_label.font_size).x)

	# Vorn: Grabbelkorb und die großen Sachen
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	var gk := Vector3(side * 2.6, 0.0, d / 2.0 - 0.75)
	m.put("grabbelkorb", gk, PI, {"solid": true})
	m.put("haenge_sale", Vector3(gk.x, h, gk.z), PI)
	RoomProps2.station(st, gk, PI, 0.32, 0.9, 0.3, 0, 0.75)
	RoomProps2.spot(sp, gk, PI, 0.32, 0.6)
	m.put("waeschestaender", Vector3(-side * 2.75, 0.0, d / 2.0 - 0.62), side * 0.12, {"solid": true})
	m.put("eimerstapel", Vector3(-side * (w / 2.0 - 0.42), 0.0, 2.42), side * PI / 2.0 * 0.6, {"solid": true})
	m.put("besenstaender", Vector3(side * (w / 2.0 - 0.32), 0.0, 2.38), 0.5, {"solid": true})
	m.put("kartonstapel", Vector3(-w / 2.0 + 0.52, 0.0, back + 0.3), 0.06, {"solid": true})
	m.put("kartonstapel", Vector3(w / 2.0 - 0.95, 0.0, back + 0.3), -0.05, {"solid": true})
	m.put("teppich", Vector3(0.0, 0.0, 1.2), PI / 2.0, {"tint": Color(0.6, 0.42, 0.34)})
	m.put("uhr_2", Vector3(left, 2.72, -0.24), PI / 2.0)

	# Bunte Lampen
	for i in 9:
		var p := Vector3((i % 3 - 1) * 1.75 + (0.25 if (i / 3) % 2 == 1 else -0.1), h, -1.15 + floorf(i / 3.0) * 1.55)
		m.put("lampenschirm_bunt", p, i * 0.7, {"tint": POP[(i * 3 + v) % POP.size()], "scale": [1.0, 0.86, 1.12][i % 3], "shadow": false})
	for z in [-1.7, 0.4, 2.2]:
		RoomKit.lamp(root, Vector3(0.0, h - 0.85, z), Rooms.WARM, 1.25, 7.0)
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "h": h, "counter": reg, "clerk": Vector3(0.4, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
