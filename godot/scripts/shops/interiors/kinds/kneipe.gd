class_name RoomKneipe
extends RefCounted
## Kneipe (Auftrag 64): dunkler Holztresen mit Messingstange, Zapfanlage und Kölschkränzen, Rückbuffet mit beleuchteten Flaschen, grüne Tresenlampen,
## Barhocker, blanke Holztische mit Kerzen und Deckeln, Musikbox, Spielautomat, Dartscheibe, Garderobe. Stark abgenutzt.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(7.0)
	var d := RoomKit.depth(9.0)
	var h := 3.0
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = 1.0
	var v := rng.randi() % 4
	var upper: Color = [Color("#a3854c"), Color("#4c5a3a"), Color("#7a3a2a"), Color("#3c5262")][v]
	var panel: Color = [Color("#5a3520"), Color("#6e4a2a"), Color("#3e281b")][rng.randi() % 3]
	var shade: Color = [Color("#2f5a3a"), Color("#7a2a1e"), Color("#a97a2c")][rng.randi() % 3]
	var deco := rng.randi() % 8
	m.shell(root, w, d, h, {
		"floor": {"art": 2, "farbe1": Color("#6a4a30"), "farbe2": Color("#80593a"), "mass": Vector2(2.2, 0.16), "rau": 0.45},
		"wall": {"art": 0, "farbe1": upper, "farbe2": upper.darkened(0.35), "sockel_art": 2, "sockel_h": 1.3, "sockel1": panel, "sockel2": panel.lightened(0.05),
			"sockel_mass": Vector2(1.6, 0.13), "sockel_rau": 0.35, "fett": 0.7},
		"ceil": {"art": 0, "farbe1": Color("#8a7450"), "farbe2": Color("#5d4c33")},
		"trim": Color("#2f1c11"), "weg": -1.1}, rng)
	var st := []
	var sp := []
	var cz := RoomKit.from_back(-2.55, 9.0)
	var back := -d * 0.5
	var long := w - 0.95
	var cx := -w * 0.5 + long * 0.5
	m.counter(Vector3(cx, 0, cz), long, "holz", Color("#6b4228"), "nuss")
	for i in int(ceil(long)):
		m.put("fussstange", Vector3(-w * 0.5 + (i + 0.5) * long / ceilf(long), 0, cz + 0.44), 0.0, {"scale": Vector3(long / ceilf(long), 1, 1)})
	var reg := Vector3(cx + long * 0.5 - 0.5, ShopModels.TOP, cz - 0.05)
	m.put("kasse_alt", reg)
	m.put("zapfanlage", Vector3(cx - 0.35, ShopModels.TOP, cz + 0.05))
	m.put("glaeserspuele", Vector3(cx + 0.55, ShopModels.TOP, cz - 0.14))
	m.put("kranz", Vector3(cx - 1.1, ShopModels.TOP, cz - 0.05), 0.3)
	m.put("kranz", Vector3(cx - 1.5, ShopModels.TOP, cz - 0.1), 1.1)
	m.put("erdnuesse", Vector3(cx + 0.95, ShopModels.TOP, cz + 0.2))
	m.put("deckel_stapel", Vector3(cx + 0.35, ShopModels.TOP, cz + 0.28))
	m.put("deckel_stapel", Vector3(cx - 0.95, ShopModels.TOP, cz + 0.26), 0.7)
	for i in 5:
		_beer(m, Vector3(-w * 0.5 + 0.55 + i * 0.62, ShopModels.TOP, cz + 0.29), rng, i != 1)
	# Rückbuffet
	var n := int((long - 0.1) / 1.2)
	for i in n:
		var bx := -w * 0.5 + 0.65 + i * 1.2
		var at := Vector3(bx, 0, back + 0.01)
		m.put("rueckbuffet", at, 0.0, {"solid": true})
		m.put("flaschenreihe" if i % 2 == 0 else "flaschenreihe_b", at + Vector3(0, 1.70, 0.13))
		m.put("flaschenreihe_b" if i % 3 == 0 else ("glaeserreihe" if i % 3 == 1 else "flaschenreihe"), at + Vector3(0, 1.29, 0.13))
		if i % 2 == 0:
			m.put("glaeserreihe", at + Vector3(0, 0.898, 0.28))
		else:
			m.put("flaschenreihe", at + Vector3(0, 0.898, 0.2))
		m.put("pokal", at + Vector3(rng.randf_range(-0.35, 0.35), 2.245, 0.18), rng.randf() * 0.6)
	RoomKit.lamp(root, Vector3(cx, 1.55, back + 1.0), Color(1.0, 0.66, 0.32), 0.9, 4.2)
	m.put("fass", Vector3(w * 0.5 - 0.42, 0, back + 0.45), 0.3, {"solid": true})
	m.put("kreide_kneipe", Vector3(w * 0.5 - 0.5, 1.75, back + 0.01))
	for i in int((w * 0.5 - 0.55 - 0.8) / 0.72) + 1:             # vor der Kasse bleibt es frei
		m.put("barhocker_holz", Vector3(-w * 0.5 + 0.55 + i * 0.72, 0, cz + 0.9), rng.randf(), {"solid": true})
	m.lamp(root, "lampe_billard", Vector3(cx - 1.1, h, cz + 0.15), Color(1.0, 0.8, 0.5), 0.0)
	RoomKit.lamp(root, Vector3(cx + 0.4, 2.1, cz + 0.35), Color(1.0, 0.8, 0.5), 1.3, 5.6)
	m.lamp(root, "lampe_billard", Vector3(cx + 1.0, h, cz + 0.15), Color(1.0, 0.8, 0.5), 0.0)
	# Tische links und rechts, die Mitte bleibt frei
	var aside := w * 0.5 - 1.0
	if RoomKit.door_x() + 0.95 > aside:
		aside = minf(aside, RoomKit.door_x() - 0.95)                # Tür am Rand: die Tische daneben, zur Mitte hin
	for i in 4:
		var at := Vector3((-w * 0.5 + 1.0) if i < 2 else aside, 0, 1.0 + (i % 2) * 2.3)
		m.put("tisch_holz", at, PI * 0.5, {"solid": true})
		for s: float in [-1.0, 1.0]:
			m.put("stuhl_holz", at + Vector3(rng.randf_range(-0.05, 0.05), 0, s * 0.74), (PI if s > 0.0 else 0.0) + rng.randf_range(-0.2, 0.2), {"solid": true})
		m.put("kerze", at + Vector3(0.02, 0.75, 0.0))
		_beer(m, at + Vector3(0.16, 0.75, 0.3), rng, i != 2)
		_beer(m, at + Vector3(-0.14, 0.75, -0.32), rng, i == 1)
		m.put("deckel_stapel", at + Vector3(-0.2, 0.75, 0.05), 0.5)
		m.lamp(root, "lampe_schirm", at + Vector3(0, h, 0), Color(1.0, 0.68, 0.38), 1.05, 4.4, {"tint": shade})
	m.lamp(root, "lampe_schirm", Vector3(0, h, -0.1), Color(1.0, 0.7, 0.4), 0.95, 5.0, {"tint": shade})
	# Wände
	m.put("musikbox", Vector3(-w * 0.5 + 0.3, 0, -0.55), PI * 0.5, {"solid": true})
	RoomKit.lamp(root, Vector3(-w * 0.5 + 1.1, 1.1, -0.55), Color(1.0, 0.5, 0.35), 0.45, 2.2)
	m.put("spielautomat", Vector3(w * 0.5 - 0.24, 0, -1.15), -PI * 0.5, {"solid": true})
	m.put("spielautomat", Vector3(w * 0.5 - 0.24, 0, -0.45), -PI * 0.5, {"solid": true})
	m.put("dartscheibe", Vector3(-w * 0.5 + 0.01, 1.73, 0.55), PI * 0.5)
	m.put("garderobe", Vector3(w * 0.5 - 0.01, 1.75, 0.35 + 1.9), -PI * 0.5)
	for i in 3:
		m.put("bild_%d" % ((i * 2 + deco) % 8), Vector3(-w * 0.5 + 0.01, 1.85, 1.55 + i * 0.95), PI * 0.5)
	m.put("plakat_%02d" % ((deco * 5 + 1) % 12), Vector3(w * 0.5 - 0.01, 1.9, 3.5), -PI * 0.5)
	m.put("uhr_2", Vector3(w * 0.5 - 0.01, 2.35, -0.8), -PI * 0.5)
	m.put("schirmstaender", Vector3(w * 0.5 - 0.25, 0, d * 0.5 - 0.3), 0.0, {"solid": true})
	RetailProps.title(root, m, title, Vector3(-w * 0.5 + 0.01, 2.5, 2.4), accent.darkened(0.35), Color(0.98, 0.92, 0.76), "holz", PI * 0.5, 2.4)
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(reg.x - 0.7, 0.0, cz - 0.8), "clerk_yaw": PI, "stations": st, "spots": sp}


static func _beer(m: ShopModels, at: Vector3, rng: RandomNumberGenerator, full := true) -> void:
	m.put("bierdeckel", at, rng.randf() * TAU, {"shadow": false})
	m.put("koelsch" if full else "koelsch_leer", at + Vector3(0, 0.002, 0), 0.0, {"shadow": false})
