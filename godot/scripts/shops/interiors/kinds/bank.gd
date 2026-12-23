class_name RoomBank
extends RefCounted
## Bank (Foyer): Schalterfront mit zwei Glasscheiben, Geldautomat, Stehpult mit Formularen, Wartebank, Nummernsäule, Absperrgurt,
## dahinter Tresortür und Schließfächer (nur Optik). **Nie ausraubbar** (`CrimeBalance.NOT_ROBBABLE`). Kein Warenfach; am
## Geldautomaten gibt es einen Hinweis (`atm` im Ergebnis).


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(5.6)
	var d := 6.4
	var h := ShopBalance.ROOM_HEIGHT + 0.3
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = rng.randf_range(0.25, 0.4)
	var v := rng.randi() % 3
	var wall_c: Color = [Color(0.79, 0.81, 0.83), Color(0.83, 0.8, 0.74), Color(0.75, 0.81, 0.79)][v]
	var tone: Color = [Color(0.16, 0.3, 0.46), Color(0.42, 0.2, 0.18), Color(0.12, 0.36, 0.32)][v]
	RoomKit.shell(root, b, w, d, h, {
		"floor": [1, Color(0.74, 0.73, 0.7), Color(0.5, 0.52, 0.55), Color(0.33, 0.34, 0.36), 0.6],
		"wall": [11, wall_c, tone.lerp(Color(0.3, 0.22, 0.16), 0.55), tone.darkened(0.4), 0.3, 1.05],
		"ceil": [7, Color(0.93, 0.93, 0.93), Color.WHITE, Color(0.65, 0.65, 0.68), 0.7]}, rng)
	m.corners(w, d, h)
	var sp := []
	var cz := -1.6
	var back := -d / 2.0 + 0.005
	var left := -w / 2.0 + 0.005
	var right := w / 2.0 - 0.005

	# Schalterfront: Theke mit zwei Scheiben; Berater steht hinter dem rechten Schalter
	var reg := m.counter(Vector3(0.0, 0.0, cz), 4.0, "holz", Color(0.42, 0.29, 0.2), "marmor")
	m.put("schalterscheibe", Vector3(-1.05, 1.0, cz + 0.18))
	m.put("schalterscheibe", Vector3(1.05, 1.0, cz + 0.18))
	m.put("geldzaehler", Vector3(0.42, 1.0, cz - 0.12), PI)
	m.put("geldzaehler", Vector3(-1.5, 1.0, cz - 0.12), PI - 0.3)
	m.put("prospektstaender", Vector3(0.0, 0.0, cz + 0.62), 0.0, {"scale": Vector3(1, 0.86, 0.9), "solid": true})

	# Hinten: Tresortür, daneben Schließfächer
	m.put("tresortuer", Vector3(0.0, 1.25, back))
	for s: float in [-1.0, 1.0]:
		m.put("schliessfaecher", Vector3(s * 1.62, 0.12, back))
	RetailProps.title(root, m, title, Vector3(0.0, 2.86, back), tone.lerp(accent, 0.08), Color(0.96, 0.94, 0.88), "blech", 0.0, 3.0)
	m.put("kamera", Vector3(left, 2.95, cz), PI / 2.0)
	m.put("uhr_3", Vector3(right, 2.5, cz + 0.4), -PI / 2.0)

	# Rechts der Geldautomat, links das Stehpult
	m.put("geldautomat", Vector3(right, 0.0, 1.0), -PI / 2.0, {"tint": tone.lerp(Color.WHITE, 0.3), "solid": true})
	m.put("schild_diskret", Vector3(right, 2.2, 1.0), -PI / 2.0)
	m.put("muelleimer", Vector3(right - 0.24, 0.0, 1.68), 0.0)
	m.put("stehpult", Vector3(left + 0.25, 0.0, 0.55), PI / 2.0, {"solid": true})
	m.put("plakat_%02d" % [1, 2, 1][v], Vector3(left, 1.85, 0.55), PI / 2.0)

	# Wartebereich
	m.put("wartebank", Vector3(left + 0.32, 0.0, 2.05), PI / 2.0, {"tint": tone.lerp(Color.WHITE, 0.4), "solid": true})
	m.put("bild_%d" % (v * 2), Vector3(left, 1.8, 2.05), PI / 2.0)
	m.put("ticketsaeule", Vector3(right - 0.9, 0.0, 2.45), -0.5, {"solid": true})
	m.put("absperrung", Vector3(1.0, 0.0, 0.1), PI / 2.0, {"tint": tone.lerp(Color.WHITE, 0.35), "scale": Vector3(0.9, 1, 1), "solid": true})
	m.put("pflanze_palme", Vector3(right - 0.42, 0.0, -0.62), 0.4, {"scale": 0.85})
	m.put("pflanze_gummibaum", Vector3(left + 0.38, 0.0, -0.55), 1.2)
	m.put("haenge_beratung", Vector3(-1.05, h, cz + 0.45))
	m.put("haenge_kasse", Vector3(1.05, h, cz + 0.45))
	for i in 2:
		m.lamp(root, "lampe_feld", Vector3(-1.3 + i * 2.6, h, 0.6), Color(1.0, 0.97, 0.92), 1.0, 6.5)
	m.put("lampe_feld", Vector3(-1.3, h, -2.4))
	m.put("lampe_feld", Vector3(1.3, h, -2.4))
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(1.0, 0.0, cz - 0.72), "clerk_yaw": PI, "stations": [], "spots": sp,
		"atm": {"pos": Vector3(right - 0.4, 1.4, 1.0), "yaw": -PI / 2.0}}
