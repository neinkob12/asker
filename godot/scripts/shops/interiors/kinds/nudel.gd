class_name RoomNudel
extends RefCounted
## Nudelbar (Auftrag 64): offene Küche mit Wokflammen und dampfendem Topf hinter einem Holztresen mit Hockern, rote Papierlaternen, Schalen, Stäbchen,
## Winkekatze. Dunkle Dielen, Holzvertäfelung und kräftig gestrichene Wände.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(6.5)
	var d := RoomKit.depth(7.5)
	var h := 3.0
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = 0.6
	var v := rng.randi() % 4
	var wall: Color = [Color("#c9a672"), Color("#3f7a6a"), Color("#97604a"), Color("#c9c0ab")][v]
	var wood: Color = [Color("#7a4a2c"), Color("#4c3022"), Color("#a27444")][rng.randi() % 3]
	var deco := rng.randi() % 8
	var paper: Color = [Color("#d92c1a"), Color("#d92c1a"), Color("#e6d3a4")][rng.randi() % 3]
	m.shell(root, w, d, h, {
		"floor": {"art": 2, "farbe1": Color("#8a6040"), "farbe2": Color("#a0714c"), "mass": Vector2(1.6, 0.14), "rau": 0.42},
		"wall": {"art": 0, "farbe1": wall, "farbe2": wall.darkened(0.3), "sockel_art": 2, "sockel_h": 1.1, "sockel1": wood, "sockel2": wood.lightened(0.06),
			"sockel_mass": Vector2(1.4, 0.12), "sockel_rau": 0.4, "fett": 0.4},
		"ceil": {"art": 0, "farbe1": Color("#5a4638"), "farbe2": Color("#46362b")},
		"trim": Color("#2a1810"), "weg": -0.6}, rng)
	var st := []
	var sp := []
	var cz := RoomKit.from_back(-1.95, 7.5)
	var back := -d * 0.5
	var long := w - 0.85
	var cx := -w * 0.5 + long * 0.5
	m.counter(Vector3(cx, 0, cz), long, "latten", Color("#6b4228"), "holz")
	var reg := Vector3(cx + long * 0.5 - 0.65, ShopModels.TOP, cz)
	m.register(reg, 0.0, 1.0)
	m.put("winkekatze", reg + Vector3(-1.05, 0, 0.12), 0.2)
	# Küche
	var kz := back + 0.36
	var x := -w * 0.5 + 0.8
	m.put("wokherd", Vector3(x, 0, kz + 0.02), 0.0, {"solid": true})
	RoomKit.lamp(root, Vector3(x, 1.25, kz + 0.75), Color(1.0, 0.62, 0.32), 0.7, 2.8)
	m.put("dunsthaube", Vector3(x + 0.05, 1.95, back + 0.01), 0.0, {"scale": Vector3(1.08, (h - 1.95) / 1.2, 1)})
	x += 1.22
	m.put("arbeitstisch", Vector3(x, 0, kz), 0.0, {"solid": true})
	m.put("dampfkoerbe", Vector3(x - 0.25, 0.903, kz), 0.0)
	m.put("dampfkoerbe", Vector3(x + 0.1, 0.903, kz - 0.04), 0.8, {"scale": 0.9})
	m.put("gewuerze", Vector3(x + 0.38, 0.903, kz + 0.05), 0.3)
	m.put("schalen_stapel", Vector3(x - 0.3, 0.252, kz), 0.0)
	m.put("schalen_stapel", Vector3(x - 0.08, 0.252, kz + 0.02), 0.6)
	m.put("kanister", Vector3(x + 0.25, 0.252, kz), 0.2)
	x += 1.0
	m.put("unterschrank", Vector3(x, 0, kz), 0.0, {"solid": true})
	m.put("teekanne", Vector3(x + 0.2, 0.903, kz), 0.3)
	m.put("schalen_stapel", Vector3(x - 0.3, 0.903, kz - 0.05), 0.2)
	m.put("schalen_stapel", Vector3(x - 0.09, 0.903, kz - 0.08), 0.9)
	x += 1.0
	if x + 0.5 < w * 0.5:
		m.put("spuelbecken", Vector3(x, 0, kz), 0.0, {"solid": true})
		m.put("papierhandtuch", Vector3(x + 0.1, 1.55, back + 0.005))
	for k in 2:
		var bx := -w * 0.5 + 2.05 + k * 1.02
		m.put("wandbord_dunkel", Vector3(bx, 1.62, back + 0.01))
		m.put("schalen_stapel", Vector3(bx - 0.3, 1.62, back + 0.13), 0.3)
		m.put("sojaflasche", Vector3(bx - 0.05, 1.62, back + 0.12), 0.1)
		m.put("sojaflasche", Vector3(bx + 0.05, 1.62, back + 0.14), -0.2)
		m.put("teekanne", Vector3(bx + 0.33, 1.62, back + 0.12), -0.3)
		m.put("nudelsieb", Vector3(bx + 0.62 - k * 0.1, 1.55, back + 0.01))
	m.put("tafel_nudel", Vector3(0.75, h - 0.62, cz - 0.5), 0.0, {"tilt": 0.08})
	# Gäste am Tresen
	var n := int((w * 0.5 - 0.55 - 0.8) / 0.72) + 1           # vor der Kasse bleibt es frei
	for i in n:
		var hx := -w * 0.5 + 0.55 + i * 0.72
		m.put("barhocker_holz", Vector3(hx, 0, cz + 0.78), rng.randf() * 0.6, {"solid": true})
		if i % 3 != 2:
			m.put("nudelschale", Vector3(hx, ShopModels.TOP, cz + 0.22), rng.randf_range(-0.4, 0.4))
		if i % 2 == 0:
			m.put("sojaflasche", Vector3(hx + 0.33, ShopModels.TOP, cz + 0.06), rng.randf_range(-0.5, 0.5))
			m.put("staebchen", Vector3(hx + 0.43, ShopModels.TOP, cz + 0.04))
	# Tische
	for i in 3:
		var at: Vector3 = [Vector3(-w * 0.5 + 0.85, 0, 0.75), Vector3(-w * 0.5 + 0.85, 0, 2.6), Vector3(w * 0.5 - 0.85, 0, 1.6)][i]
		m.put("tisch_holz", at, 0.0, {"solid": true})
		for s: float in [-1.0, 1.0]:
			m.put("hocker", at + Vector3(-0.28 if s < 0.0 else 0.25, 0, s * 0.62), rng.randf() * TAU, {"solid": true})
		m.put("nudelschale", at + Vector3(-0.28, 0.75, 0.16), 0.2)
		m.put("staebchen", at + Vector3(0.0, 0.75, -0.02))
		m.put("sojaflasche", at + Vector3(0.09, 0.75, 0.02), 0.4)
		if i != 1:
			m.put("teekanne", at + Vector3(0.3, 0.75, -0.12), -0.4)
		var side := 1.0 if i < 2 else -1.0
		sp.append({"pos": at + Vector3(side * 0.95, 0, 0), "yaw": -PI / 2.0 * side, "act": "browse"})
	m.put("pflanze_palme", Vector3(w * 0.5 - 0.42, 0, d * 0.5 - 0.45), 0.4, {"solid": true})
	m.put("pflanze_bogenhanf", Vector3(-w * 0.5 + 0.32, 0, d * 0.5 - 0.32), 0.4, {"solid": true})
	for i in 2:
		m.put("bild_%d" % ((i * 2 + deco + 1) % 8), Vector3(-w * 0.5 + 0.01, 1.8, 0.75 + i * 1.85), PI * 0.5)
	m.put("bild_%d" % ((deco + 5) % 8), Vector3(w * 0.5 - 0.01, 1.8, 1.6), -PI * 0.5)
	RetailProps.title(root, m, title, Vector3(w * 0.5 - 0.01, 2.35, -0.3), accent.darkened(0.35), Color(0.98, 0.92, 0.76), "holz", -PI * 0.5, 2.0)
	# Laternen: zwei Reihen, nur drei davon mit echtem Licht
	for i in 6:
		var lx := lerpf(-w * 0.5 + 0.85, w * 0.5 - 1.5, (i % 3) / 2.0)
		var lz := 2.4 if i < 3 else 0.3
		var on := i in [0, 2, 4]
		m.lamp(root, "lampe_laterne", Vector3(lx, h, lz), Color(1.0, 0.72, 0.48), 1.9 if on else 0.0, 6.0, {"tint": paper if i % 4 != 3 else Color("#e08a2a")})
	m.lamp(root, "lampe_schiene", Vector3(-0.6, h - 0.01, -2.0), Color(1.0, 0.86, 0.66), 1.5, 6.0)
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(reg.x - 0.6, 0.0, cz - 0.75), "clerk_yaw": PI, "stations": st, "spots": sp}
