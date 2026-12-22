class_name FeelModels
extends RefCounted
## Modelle zum Anfassen (Auftrag 56): Zigarettenautomat, Rufsäule für Taxis, Büdchen-Radio, Fässchen mit Kranz und die Fronten der
## Fahrkarten- und Snackautomaten. Alles aus Grundformen (`ModelKit`): je Ding höchstens zwei Netze, eins im Licht und eins, das leuchtet
## (Anzeigen, Lampen). Vorderseite ist +Z, Boden y = 0.

static var _lit: StandardMaterial3D
static var _shine: StandardMaterial3D
static var _cache := {}


static func _lit_mat() -> StandardMaterial3D:
	if _lit == null:
		_lit = StandardMaterial3D.new()
		_lit.vertex_color_use_as_albedo = true
		_lit.vertex_color_is_srgb = true
		_lit.roughness = 0.55
		_lit.metallic_specular = 0.45
	return _lit


## Anzeigen und Lampen: die Farbe leuchtet selbst, tags schwach, abends deutlich (`Mats.register_emissive`).
static func _shine_mat() -> StandardMaterial3D:
	if _shine == null:
		_shine = StandardMaterial3D.new()
		_shine.vertex_color_use_as_albedo = true
		_shine.vertex_color_is_srgb = true
		_shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _shine


## Baut das Ding `kind` und hängt es an `parent`. `reach`: ab hier wird es nicht mehr gezeichnet.
static func add(parent: Node3D, kind: String, reach := 90.0) -> void:
	if not _cache.has(kind):
		var lit := ModelKit.new()
		var glow := ModelKit.new()
		glow.bevel_light = 0.0
		match kind:
			"zigaretten":
				_cigarettes(lit, glow)
			"taxi":
				_taxi(lit, glow)
			"radio":
				_radio(lit, glow)
			"zapfhahn":
				_tap(lit)
			"fahrkarten":
				_tickets(lit, glow)
			"snacks":
				_snacks(lit, glow)
		_cache[kind] = [null if lit.is_empty() else lit.to_mesh(), null if glow.is_empty() else glow.to_mesh()]
	for i in 2:
		if _cache[kind][i] == null:
			continue
		var m := MeshInstance3D.new()
		m.mesh = _cache[kind][i]
		m.material_override = _lit_mat() if i == 0 else _shine_mat()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visibility_range_end = reach
		parent.add_child(m)


static func _c(r: int, g: int, b: int) -> Color:
	return Color8(r, g, b)


## Automat an der Hauswand: Blechkasten mit Regendach, zwei Reihen Schachteln hinter Glas, Knöpfe, Münzen, Karte, Ausgabe.
static func _cigarettes(k: ModelKit, g: ModelKit) -> void:
	var red := _c(142, 38, 32)
	var steel := _c(150, 152, 150)
	var dark := _c(28, 28, 30)
	for x: float in [-0.27, 0.27]:
		k.box(Vector3(x, 1.22, 0.02), Vector3(0.05, 1.12, 0.04), _c(70, 70, 70))            # Schienen an der Wand
	k.box(Vector3(0, 1.24, 0.15), Vector3(0.74, 0.98, 0.24), red, 0.018)
	k.box(Vector3(0, 1.765, 0.17), Vector3(0.80, 0.05, 0.31), dark, 0.012)
	k.box(Vector3(0, 0.735, 0.15), Vector3(0.70, 0.03, 0.22), dark)
	k.box(Vector3(0, 1.45, 0.273), Vector3(0.66, 0.46, 0.012), steel, 0.004)
	k.box(Vector3(0, 1.45, 0.28), Vector3(0.62, 0.42, 0.006), dark)
	g.box(Vector3(0, 1.645, 0.287), Vector3(0.60, 0.022, 0.006), _c(255, 226, 170))
	var packs := [_c(196, 190, 176), _c(170, 136, 58), _c(48, 78, 124), _c(56, 98, 66), _c(150, 52, 46), _c(60, 58, 62)]
	for row in 2:
		var y := 1.545 - row * 0.20
		for i in 6:
			var x := -0.25 + 0.1 * i
			var c: Color = packs[(i + row * 2) % 6]
			k.box(Vector3(x, y, 0.286), Vector3(0.068, 0.118, 0.016), c, 0.003)
			k.box(Vector3(x, y - 0.034, 0.2955), Vector3(0.066, 0.042, 0.003), _c(226, 222, 210))
			k.box(Vector3(x, y - 0.034, 0.2975), Vector3(0.05, 0.007, 0.002), dark)
			k.box(Vector3(x, y - 0.083, 0.287), Vector3(0.05, 0.02, 0.012), steel, 0.004)
	k.box(Vector3(-0.17, 1.115, 0.275), Vector3(0.24, 0.13, 0.014), dark, 0.004)               # Anzeige
	g.box(Vector3(-0.17, 1.128, 0.2835), Vector3(0.19, 0.05, 0.004), _c(120, 190, 120))
	for i in 3:
		k.box(Vector3(-0.23 + 0.06 * i, 1.077, 0.2845), Vector3(0.036, 0.022, 0.008), steel, 0.003)
	k.box(Vector3(0.09, 1.115, 0.275), Vector3(0.14, 0.13, 0.014), steel, 0.005)               # Münzen und Karte
	k.box(Vector3(0.06, 1.14, 0.284), Vector3(0.008, 0.04, 0.004), dark)
	k.box(Vector3(0.115, 1.105, 0.284), Vector3(0.062, 0.008, 0.004), dark)
	k.cyl(Vector3(0.27, 1.115, 0.277), 2, 0.024, 0.02, steel, 10)                               # Schloss
	k.cyl(Vector3(0.27, 1.115, 0.289), 2, 0.008, 0.004, dark, 6)
	k.box(Vector3(0, 0.90, 0.272), Vector3(0.52, 0.17, 0.012), steel, 0.005)                   # Ausgabe mit Klappe
	k.box(Vector3(0, 0.90, 0.279), Vector3(0.46, 0.12, 0.006), dark)
	k.box(Vector3(0, 0.925, 0.287), Vector3(0.45, 0.07, 0.008), _c(96, 98, 98), 0.003, Basis(Vector3.RIGHT, 0.22))
	k.box(Vector3(-0.30, 0.99, 0.2715), Vector3(0.09, 0.07, 0.003), _c(214, 190, 70), 0.0, Basis(Vector3.BACK, 0.12))    # Aufkleber
	k.box(Vector3(0.29, 0.83, 0.2715), Vector3(0.10, 0.05, 0.003), _c(70, 120, 140), 0.0, Basis(Vector3.BACK, -0.2))


## Rufsäule: Sockel, schlanke Stele mit hellem Rücken, Sprechfeld (Gitter, Knopf, Anzeige), Straßenplan, Leuchtwürfel.
static func _taxi(k: ModelKit, g: ModelKit) -> void:
	var body := _c(52, 56, 60)
	var pale := _c(206, 196, 166)
	var steel := _c(160, 162, 160)
	var dark := _c(24, 25, 27)
	k.box(Vector3(0, 0.03, 0), Vector3(0.50, 0.06, 0.36), _c(120, 118, 112), 0.012)
	for x: float in [-0.2, 0.2]:
		for z: float in [-0.13, 0.13]:
			k.cyl(Vector3(x, 0.066, z), 1, 0.012, 0.014, steel, 6)
	k.box(Vector3(0, 1.03, 0), Vector3(0.34, 1.94, 0.17), body, 0.022)
	k.box(Vector3(0, 1.03, -0.02), Vector3(0.37, 1.90, 0.08), pale, 0.012)                      # umlaufendes helles Band
	k.box(Vector3(0, 1.40, 0.088), Vector3(0.27, 0.46, 0.012), steel, 0.005)
	k.box(Vector3(0, 1.545, 0.096), Vector3(0.21, 0.09, 0.006), dark)
	g.box(Vector3(0, 1.56, 0.1005), Vector3(0.17, 0.014, 0.003), _c(255, 190, 80))
	g.box(Vector3(-0.03, 1.532, 0.1005), Vector3(0.11, 0.012, 0.003), _c(255, 190, 80))
	for row in 4:
		for i in 6:
			k.box(Vector3(-0.07 + 0.028 * i, 1.455 - 0.022 * row, 0.0955), Vector3(0.011, 0.011, 0.004), dark)
	k.cyl(Vector3(0, 1.275, 0.097), 2, 0.044, 0.014, _c(40, 42, 44), 16)
	k.cyl(Vector3(0, 1.275, 0.108), 2, 0.033, 0.018, _c(214, 176, 60), 16, 0.030)
	k.box(Vector3(0, 0.86, 0.087), Vector3(0.27, 0.42, 0.008), _c(224, 218, 202), 0.003)         # Plan
	for l: Array in [[0.0, 0.93, 0.2, 0.012, 0.5], [0.02, 0.86, 0.24, 0.010, -0.3], [-0.03, 0.80, 0.2, 0.010, 0.1], [0.05, 0.85, 0.26, 0.012, 1.45], [-0.06, 0.88, 0.24, 0.008, 1.2]]:
		k.box(Vector3(l[0], l[1], 0.0925), Vector3(l[2], l[3], 0.002), _c(170, 160, 140), 0.0, Basis(Vector3.BACK, l[4]))
	k.box(Vector3(-0.01, 0.85, 0.0935), Vector3(0.022, 0.022, 0.003), _c(190, 50, 40), 0.0, Basis(Vector3.BACK, 0.78))
	k.box(Vector3(0, 1.035, 0.0925), Vector3(0.24, 0.03, 0.002), body)
	k.box(Vector3(0, 2.02, 0), Vector3(0.24, 0.05, 0.12), dark)
	g.box(Vector3(0, 2.19, 0), Vector3(0.56, 0.26, 0.20), _c(236, 190, 84))
	k.box(Vector3(0, 2.335, 0), Vector3(0.60, 0.03, 0.24), dark, 0.008)
	k.box(Vector3(0, 2.05, 0), Vector3(0.60, 0.025, 0.24), dark, 0.008)
	for s: float in [-1.0, 1.0]:                                                                 # Karoband
		for i in 14:
			k.box(Vector3(-0.26 + 0.04 * i, 2.082 + 0.014 * (i % 2), 0.1015 * s), Vector3(0.04, 0.014, 0.003), dark)


## Kofferradio auf der Theke: Lautsprecher, Skala, Knöpfe, Griff, Antenne.
static func _radio(k: ModelKit, g: ModelKit) -> void:
	var shell := _c(52, 86, 92)
	var dark := _c(26, 26, 28)
	var steel := _c(180, 178, 170)
	k.box(Vector3(0, 0.105, 0), Vector3(0.34, 0.20, 0.11), shell, 0.016)
	k.box(Vector3(0, 0.105, -0.056), Vector3(0.31, 0.17, 0.006), _c(196, 188, 168), 0.004)
	k.cyl(Vector3(-0.085, 0.098, -0.062), 2, 0.062, 0.012, dark, 16)
	k.cyl(Vector3(-0.085, 0.098, -0.069), 2, 0.022, 0.008, steel, 12)
	for r in 5:
		k.box(Vector3(-0.085, 0.058 + 0.02 * r, -0.0695), Vector3(0.112 if r in [1, 2, 3] else 0.08, 0.004, 0.004), steel)
	k.box(Vector3(0.075, 0.143, -0.061), Vector3(0.13, 0.044, 0.006), dark)
	g.box(Vector3(0.075, 0.143, -0.0648), Vector3(0.12, 0.034, 0.002), _c(240, 178, 96))
	for i in 7:
		k.box(Vector3(0.022 + 0.0175 * i, 0.145, -0.0664), Vector3(0.002, 0.016 if i % 2 == 0 else 0.010, 0.001), dark)
	k.box(Vector3(0.06, 0.143, -0.0668), Vector3(0.003, 0.034, 0.001), _c(190, 40, 34))
	for x: float in [0.035, 0.115]:
		k.cyl(Vector3(x, 0.077, -0.066), 2, 0.021, 0.018, steel, 14, 0.018)
	for x: float in [-0.13, 0.13]:
		k.box(Vector3(x, 0.225, 0), Vector3(0.016, 0.05, 0.02), steel)
	k.box(Vector3(0, 0.25, 0), Vector3(0.28, 0.018, 0.024), dark, 0.006)
	k.cyl(Vector3(0.18, 0.34, 0.03), 1, 0.003, 0.30, steel, 6, 0.0015, true, Basis(Vector3.BACK, -0.35))


## Fässchen auf dem Bock mit Hahn, Tropfblech und Kranz voller Stangen (Theke, Vorderseite −Z wie beim Büdchen).
static func _tap(k: ModelKit) -> void:
	var wood := _c(134, 92, 54)
	var hoop := _c(120, 122, 124)
	var brass := _c(190, 148, 66)
	var beer := _c(226, 168, 52)
	for z: float in [-0.06, 0.09]:
		k.box(Vector3(0.17, 0.03, z), Vector3(0.24, 0.06, 0.03), _c(92, 64, 40), 0.004)
	var rings := [[-0.15, 0.092], [-0.10, 0.108], [-0.03, 0.118], [0.03, 0.118], [0.10, 0.108], [0.15, 0.092]]
	for i in rings.size() - 1:
		var a: Array = rings[i]
		var b: Array = rings[i + 1]
		k.cyl(Vector3(0.17, 0.165, 0.015 + (float(a[0]) + float(b[0])) * 0.5), 2, float(a[1]), float(b[0]) - float(a[0]), wood, 14, float(b[1]), i in [0, 4])
	for z: float in [-0.125, -0.06, 0.06, 0.125]:
		k.cyl(Vector3(0.17, 0.165, 0.015 + z), 2, 0.122 - absf(z) * 0.12, 0.016, hoop, 14)
	k.cyl(Vector3(0.17, 0.10, -0.17), 2, 0.012, 0.08, brass, 8)
	k.cyl(Vector3(0.17, 0.086, -0.20), 1, 0.010, 0.045, brass, 8, 0.013)
	k.box(Vector3(0.17, 0.128, -0.195), Vector3(0.012, 0.04, 0.012), brass, 0.003)
	k.box(Vector3(0.17, 0.152, -0.195), Vector3(0.05, 0.012, 0.014), brass, 0.004)
	k.box(Vector3(0.17, 0.006, -0.19), Vector3(0.14, 0.012, 0.09), hoop, 0.003)
	# Kranz: Tablett mit Griff, sieben Stangen im Kreis
	k.cyl(Vector3(-0.13, 0.012, 0), 1, 0.125, 0.018, _c(86, 88, 92), 18)
	k.cyl(Vector3(-0.13, 0.06, 0), 1, 0.12, 0.010, hoop, 18)
	k.cyl(Vector3(-0.13, 0.13, 0), 1, 0.008, 0.24, hoop, 8)
	k.cyl(Vector3(-0.13, 0.255, 0), 1, 0.024, 0.016, hoop, 10)
	for i in 7:
		var a := TAU * i / 7.0
		var p := Vector3(-0.13 + cos(a) * 0.083, 0, sin(a) * 0.083)
		k.cyl(p + Vector3(0, 0.088, 0), 1, 0.0225, 0.135, beer, 10, 0.024)
		k.cyl(p + Vector3(0, 0.166, 0), 1, 0.0245, 0.022, _c(246, 240, 224), 10)


## Aufsatz auf die Front des schmalen Automaten an der Haltestelle (0,62 × 1,75): Bildschirm, Tastenfeld, Karte, Münzen, Ausgabe.
static func _tickets(k: ModelKit, g: ModelKit) -> void:
	var steel := _c(150, 153, 154)
	var dark := _c(24, 26, 28)
	k.box(Vector3(0, 1.13, 0.012), Vector3(0.50, 0.80, 0.024), steel, 0.008)
	k.box(Vector3(0, 1.36, 0.027), Vector3(0.40, 0.29, 0.010), dark, 0.004)
	g.box(Vector3(0, 1.36, 0.0335), Vector3(0.36, 0.25, 0.003), _c(96, 128, 150))
	g.box(Vector3(0, 1.455, 0.0355), Vector3(0.36, 0.045, 0.002), _c(206, 212, 210))
	for i in 6:
		g.box(Vector3(-0.115 + 0.115 * (i % 3), 1.385 - 0.075 * floorf(i / 3.0), 0.0355), Vector3(0.098, 0.058, 0.002), _c(196, 204, 204) if i != 1 else _c(226, 186, 88))
	for i in 12:
		k.box(Vector3(-0.17 + 0.034 * (i % 3), 1.12 - 0.034 * floorf(i / 3.0), 0.027), Vector3(0.026, 0.026, 0.010), dark, 0.003)
	k.box(Vector3(0.10, 1.12, 0.027), Vector3(0.16, 0.045, 0.010), dark, 0.003)
	g.box(Vector3(0.10, 1.135, 0.0325), Vector3(0.12, 0.006, 0.002), _c(90, 200, 110))
	k.box(Vector3(0.10, 1.045, 0.028), Vector3(0.05, 0.05, 0.012), _c(196, 170, 90), 0.004)
	k.box(Vector3(0.10, 1.048, 0.0348), Vector3(0.006, 0.030, 0.002), dark)
	k.box(Vector3(0, 0.86, 0.022), Vector3(0.36, 0.15, 0.012), dark, 0.005)
	k.box(Vector3(0, 0.895, 0.032), Vector3(0.34, 0.07, 0.006), _c(120, 124, 126), 0.002, Basis(Vector3.RIGHT, 0.2))
	k.box(Vector3(0, 1.62, 0.006), Vector3(0.50, 0.10, 0.012), _c(222, 218, 208), 0.004)
	k.box(Vector3(-0.17, 1.62, 0.0135), Vector3(0.06, 0.045, 0.002), dark)
	for i in 3:
		k.box(Vector3(0.05, 1.645 - 0.025 * i, 0.0135), Vector3(0.30 - 0.06 * i, 0.010, 0.002), dark)
	k.box(Vector3(0, 0.30, 0.006), Vector3(0.50, 0.40, 0.012), _c(112, 26, 22), 0.006)
	for i in 5:
		k.box(Vector3(0, 0.18 + 0.03 * i, 0.0135), Vector3(0.24, 0.009, 0.003), dark)


## Aufsatz auf den breiten Automaten daneben (0,86 × 1,9): Scheibe mit Fächern voller Tüten und Flaschen, Bedienfeld, Klappe.
static func _snacks(k: ModelKit, g: ModelKit) -> void:
	var steel := _c(150, 153, 154)
	var dark := _c(20, 21, 24)
	k.box(Vector3(-0.09, 1.17, 0.012), Vector3(0.62, 1.16, 0.024), steel, 0.008)
	k.box(Vector3(-0.09, 1.17, 0.022), Vector3(0.56, 1.10, 0.010), dark)
	g.box(Vector3(-0.09, 1.70, 0.030), Vector3(0.54, 0.018, 0.004), _c(232, 236, 230))
	var cols := [_c(196, 60, 44), _c(222, 176, 60), _c(64, 116, 168), _c(84, 142, 78), _c(216, 208, 190), _c(170, 84, 140), _c(230, 120, 50)]
	for row in 5:
		var y := 0.69 + row * 0.205
		k.box(Vector3(-0.09, y - 0.008, 0.034), Vector3(0.55, 0.012, 0.016), steel)
		for i in 6:
			var x := -0.315 + 0.09 * i
			var c: Color = cols[(i * 3 + row * 2) % 7]
			if row < 2:
				k.cyl(Vector3(x, y + 0.052, 0.036), 1, 0.026, 0.10, c, 8)
				k.cyl(Vector3(x, y + 0.122, 0.036), 1, 0.026, 0.04, c, 8, 0.010)
				k.cyl(Vector3(x, y + 0.148, 0.036), 1, 0.012, 0.014, _c(230, 230, 224), 8)
			else:
				k.box(Vector3(x, y + 0.062, 0.036), Vector3(0.068, 0.118, 0.020), c, 0.006)
				k.box(Vector3(x, y + 0.070, 0.0475), Vector3(0.050, 0.030, 0.002), _c(236, 230, 214))
			k.box(Vector3(x, y - 0.008, 0.0435), Vector3(0.026, 0.010, 0.002), _c(236, 230, 214))
	k.box(Vector3(0.325, 1.30, 0.014), Vector3(0.15, 0.62, 0.020), steel, 0.006)
	k.box(Vector3(0.325, 1.52, 0.026), Vector3(0.12, 0.07, 0.006), dark)
	g.box(Vector3(0.325, 1.52, 0.030), Vector3(0.10, 0.045, 0.003), _c(110, 180, 200))
	for i in 12:
		k.box(Vector3(0.289 + 0.036 * (i % 3), 1.43 - 0.036 * floorf(i / 3.0), 0.027), Vector3(0.027, 0.027, 0.008), dark, 0.003)
	k.box(Vector3(0.325, 1.22, 0.026), Vector3(0.10, 0.10, 0.006), dark, 0.002)
	k.box(Vector3(0.325, 1.08, 0.027), Vector3(0.05, 0.05, 0.008), _c(196, 170, 90), 0.003)
	k.box(Vector3(-0.09, 0.42, 0.014), Vector3(0.52, 0.22, 0.020), dark, 0.006)
	k.box(Vector3(-0.09, 0.45, 0.028), Vector3(0.48, 0.13, 0.008), _c(70, 74, 78), 0.003, Basis(Vector3.RIGHT, 0.15))
