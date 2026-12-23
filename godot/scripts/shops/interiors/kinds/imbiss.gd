class_name RoomImbiss
extends RefCounted
## Imbiss und Pizzeria (Auftrag 64): großer Pizzaofen mit offener Glut, Bratplatte mit Würsten, Doppelfritteuse unter der Haube, Salattheke, Pizzakartons,
## Fliesen im Schachbrett, Stehtische und Hocker mit roten Polstern. Warenfach: Kühlschrank (Limo).


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(6.0)
	var d := RoomKit.depth(7.0)
	var h := 3.0
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = 0.75
	var v := rng.randi() % 4
	var tile: Color = [Color("#a3271c"), Color("#2c6a4a"), Color("#27566f"), Color("#c08a2c")][v]
	var wall: Color = [Color("#ead9b4"), Color("#d9d5c6"), Color("#dfb98a")][rng.randi() % 3]
	var fl: Array = [["#cfc6b2", "#3a3431", 1.0], ["#8a5a44", "#7a4d3a", 0.0], ["#d3cbb8", "#8c3a2c", 1.0]][rng.randi() % 3]
	var seat: Color = [Color("#9c1f1a"), Color("#26262a"), Color("#2c5a66")][rng.randi() % 3]
	var deco := rng.randi() % 8
	m.shell(root, w, d, h, {
		"floor": {"art": 1, "farbe1": Color(fl[0]), "farbe2": Color(fl[1]), "fuge": Color("#5b544a"), "mass": Vector2(0.33, 0.33), "schach": fl[2], "rau": 0.34},
		"wall": {"art": 0, "farbe1": wall, "farbe2": wall.darkened(0.14), "sockel_art": 1, "sockel_h": 1.35, "sockel1": tile, "sockel2": tile.darkened(0.18),
			"sockel_fuge": Color("#c9bfa9"), "sockel_mass": Vector2(0.15, 0.15), "sockel_reihe": 0.0, "sockel_rau": 0.16, "fett": 0.6},
		"ceil": {"art": 4, "farbe1": Color("#d6cfbd"), "farbe2": Color("#cbc3ae"), "fuge": Color("#8d8676"), "mass": Vector2(0.62, 0.62)},
		"trim": Color("#54382a"), "weg": -0.5}, rng)
	var st := []
	var sp := []
	var cz := RoomKit.from_back(-1.55, 7.0)
	var back := -d * 0.5
	var salad_x := -w * 0.5 + 0.72
	var long := w - 1.44 - 0.75                                   # rechts bleibt der Durchgang hinter die Theke
	var cx := salad_x + 0.7 + long * 0.5
	m.put("salattheke", Vector3(salad_x, 0, cz), 0.0, {"tint": tile, "solid": true})
	m.counter(Vector3(cx, 0, cz), long, "holz", Color("#8a5a34"), "stahl")
	var reg := Vector3(cx + 0.35, ShopModels.TOP, cz)
	m.register(reg, 0.0, 1.0)
	m.put("sossen", Vector3(salad_x - 0.35, 1.307, cz - 0.05), 0.05)
	m.put("doener_fertig", Vector3(salad_x + 0.1, 1.307, cz - 0.02), -0.3)
	var px := cx - long * 0.5 + 0.35
	m.put("pizza_salami", Vector3(px, ShopModels.TOP, cz + 0.12), 0.4)
	m.put("pizza_margherita", Vector3(px + 0.4, ShopModels.TOP, cz - 0.05), 1.4)
	m.put("trinkgeldglas", reg + Vector3(0.62, 0, 0.2), 0.4)
	m.put("servietten", reg + Vector3(0.85, 0, 0.12), -0.2)
	m.put("currywurst", reg + Vector3(-0.42, 0, 0.18), 0.5)
	m.put("karte_hand", reg + Vector3(-0.72, 0, 0.26), 0.1)
	# Küchenzeile
	var kz := back + 0.36
	var x := -w * 0.5 + 0.62
	m.put("pizzaofen", Vector3(x, 0, back + 0.44), 0.0, {"solid": true})
	RoomKit.lamp(root, Vector3(x, 1.36, back + 1.1), Color(1.0, 0.5, 0.2), 0.7, 2.4)
	m.put("pizzakartons", Vector3(x + 0.25, 1.66, back + 0.35), 0.1)
	m.put("pizzakartons", Vector3(x - 0.2, 1.66, back + 0.38), -0.15)
	m.put("kanister", Vector3(x - 0.25, 0.23, back + 0.4), 0.3)
	m.put("pizzaschaufel", Vector3(x + 0.74, 0, back), 0.0)
	x += 1.45
	m.put("arbeitstisch", Vector3(x, 0, kz), 0.0, {"solid": true})
	m.put("wurstrost", Vector3(x, 0.903, kz))
	m.put("kanister", Vector3(x + 0.2, 0.252, kz), 0.2)
	x += 0.82
	m.put("fritteuse", Vector3(x, 0, kz), 0.0, {"solid": true})
	m.put("dunsthaube", Vector3(x - 0.5, 1.95, back + 0.01), 0.0, {"scale": Vector3(1.25, (h - 1.95) / 1.2, 1)})
	x += 0.82
	m.put("unterschrank", Vector3(x, 0, kz), 0.0, {"solid": true})
	m.put("kontaktgrill", Vector3(x - 0.2, 0.903, kz))
	m.put("fladen_stapel", Vector3(x + 0.28, 0.903, kz), 0.4)
	m.put("bord_stahl", Vector3(x, 1.65, back + 0.01))
	m.put("gewuerze", Vector3(x - 0.25, 1.65, back + 0.16), 0.1)
	m.put("folie_spender", Vector3(x + 0.18, 1.65, back + 0.16), -0.1)
	x += 1.0
	if x + 0.5 < w * 0.5:
		m.put("spuelbecken", Vector3(x, 0, kz), 0.0, {"solid": true})
		m.put("papierhandtuch", Vector3(x, 1.62, back + 0.005))
	m.put("tafel_imbiss", Vector3(-0.1, h - 0.62, cz - 0.42), 0.0, {"tilt": 0.1})
	# Gastraum
	RoomDoener._fridge(m, b, st, sp, Vector3(w * 0.5 - 0.42, 0, 0.35), -PI * 0.5, rng)
	st[0]["ware"] = 2
	for i in 3:
		var at: Vector3 = [Vector3(-w * 0.5 + 0.75, 0, 0.7), Vector3(-w * 0.5 + 0.75, 0, 2.45), Vector3(w * 0.5 - 0.8, 0, 2.2)][i]
		m.put("stehtisch", at, 0.0, {"solid": true})
		var side := 1.0 if i < 2 else -1.0
		m.put("barhocker", at + Vector3(0, 0, 0.55), 0.3, {"solid": true, "tint": seat})
		m.put("barhocker", at + Vector3(0, 0, -0.55), 1.7, {"solid": true, "tint": seat})
		m.put(["pommes_schale", "currywurst", "servietten"][i], at + Vector3(0.05, 1.09, 0.08), rng.randf() * TAU)
		if i < 2:
			m.put("servietten", at + Vector3(-0.15, 1.09, -0.1), 0.6)
		sp.append({"pos": at + Vector3(side * 0.62, 0, 0), "yaw": -PI / 2.0 * side, "act": "browse"})
	m.put("muelleimer", Vector3(w * 0.5 - 0.3, 0, d * 0.5 - 0.35), 0.0, {"solid": true})
	m.put("pflanze_gummibaum", Vector3(-w * 0.5 + 0.35, 0, d * 0.5 - 0.35), 0.4, {"solid": true})
	for i in 3:
		m.put("bild_%d" % ((i * 3 + deco) % 8), Vector3(-w * 0.5 + 0.01, 1.9, -0.2 + i * 1.15), PI * 0.5)
	m.put("plakat_%02d" % ((deco * 5 + 2) % 12), Vector3(w * 0.5 - 0.01, 1.85, 2.2), -PI * 0.5)
	m.put("uhr_%d" % (deco % 4), Vector3(w * 0.5 - 0.01, 2.35, 1.3), -PI * 0.5)
	m.put("feuerloescher", Vector3(w * 0.5 - 0.02, 0.9, 1.25), -PI * 0.5)
	RetailProps.title(root, m, title, Vector3(w * 0.5 - 0.01, 2.45, 0.35), accent.darkened(0.35), Color(0.98, 0.92, 0.76), "blech", -PI * 0.5, 1.7)
	# Licht
	m.lamp(root, "lampe_roehre", Vector3(-1.2, h - 0.01, -2.3), Color(1.0, 0.92, 0.78), 1.0, 5.5)
	m.lamp(root, "lampe_roehre", Vector3(1.4, h - 0.01, -2.3), Color(1.0, 0.92, 0.78), 0.0)
	for i in 3:
		var at: Vector3 = [Vector3(-w * 0.5 + 0.75, h, 0.7), Vector3(-w * 0.5 + 0.75, h, 2.45), Vector3(w * 0.5 - 0.8, h, 2.2)][i]
		m.lamp(root, "lampe_schirm", at, Color(1.0, 0.74, 0.45), 1.0, 4.6, {"tint": tile})
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(reg.x - 0.55, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
