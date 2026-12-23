class_name RoomDoener
extends RefCounted
## Döner-Imbiss (Auftrag 64): links der Drehspieß vor glühendem Grill, rechts die Salattheke mit gebogener Scheibe, dahinter die Edelstahlküche mit
## Fritteuse, Brot und Kontaktgrill unter der Dunsthaube. Vorn Stehtische und der Getränkekühlschrank. Warenfächer: Kühlschrank (Ayran), Chips.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := RoomKit.width(4.6)
	var d := RoomKit.depth(5.4)
	var h := 2.9
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.worn = 0.85
	var v := rng.randi() % 4
	var tile: Color = [Color("#8c2a20"), Color("#1f5a5c"), Color("#b98a3a"), Color("#3f5a34")][v]
	var cream: Color = [Color("#e6dcc6"), Color("#e2c79a"), Color("#cfd3c4")][rng.randi() % 3]
	var fl: Array = [["#6e4a38", "#7f5a45", "#2c211b", 0.0], ["#8f8a80", "#9c968b", "#4d4942", 0.0], ["#cfc6b2", "#4a3f38", "#5b544a", 1.0]][rng.randi() % 3]
	var subway := rng.randf() < 0.6                              # Fliesen im Verband oder quadratisch
	m.shell(root, w, d, h, {
		"floor": {"art": 1, "farbe1": Color(fl[0]), "farbe2": Color(fl[1]), "fuge": Color(fl[2]), "schach": fl[3], "mass": Vector2(0.3, 0.3), "rau": 0.38},
		"wall": {"art": 0, "farbe1": cream, "farbe2": cream.darkened(0.14), "sockel_art": 1, "sockel_h": 1.5, "sockel1": Color("#e9e4d6"), "sockel2": Color("#dcd5c2"),
			"sockel_fuge": Color("#b3a992"), "sockel_mass": Vector2(0.15, 0.075) if subway else Vector2(0.15, 0.15), "sockel_reihe": 0.5 if subway else 0.0, "sockel_rau": 0.16, "fett": 0.8},
		"ceil": {"art": 4, "farbe1": Color("#cfc8b6"), "farbe2": Color("#c4bca8"), "fuge": Color("#8b8474"), "mass": Vector2(0.62, 0.62)},
		"trim": Color("#4a3428"), "weg": 0.0}, rng)
	var st := []
	var sp := []
	var cz := RoomKit.from_back(-0.95, 5.4)
	var back := -d * 0.5
	var left := -w * 0.5
	# Theke: Kasse links neben dem Spieß, rechts die Salattheke bis an die Wand
	var salad_x := w * 0.5 - 0.72
	var long := w - 1.44 - 0.62
	var cx := salad_x - 0.7 - long * 0.5
	m.counter(Vector3(cx, 0, cz), long, "kachel", tile, "stein")
	m.put("salattheke", Vector3(salad_x, 0, cz), 0.0, {"tint": tile, "solid": true})
	var reg := Vector3(cx + long * 0.5 - 0.42, ShopModels.TOP, cz)
	m.register(reg, 0.0, 1.0)
	m.put("sossen", Vector3(salad_x + 0.45, 1.307, cz - 0.05), 0.05)
	m.put("doener_fertig", Vector3(salad_x - 0.1, 1.307, cz - 0.02), 0.3)
	m.put("servietten", Vector3(cx - long * 0.5 + 0.18, ShopModels.TOP, cz + 0.2), 0.2)
	m.put("trinkgeldglas", reg + Vector3(-0.42, 0, 0.18), 0.4)
	m.put("karte_hand", reg + Vector3(-0.62, 0, 0.24), 0.15)
	# Küchenzeile an der Rückwand: Spieß, Brot, Fritteuse, Spüle
	var kz := back + 0.33
	var x := left + 0.62
	m.put("unterschrank", Vector3(x, 0, kz), 0.0, {"solid": true})
	var grill := Vector3(x + 0.02, 0.9, kz - 0.02)
	m.put("doener_grill", grill)
	m.put("doener_fleisch", grill + Vector3(0, 0.105, 0.03), 0.0, {"spin": 0.045})
	m.put("fleischschale", grill + Vector3(0.0, 0.055, 0.02), 0.1, {"scale": 0.9, "shadow": false})
	m.put("doener_messer", Vector3(x + 0.44, 0.9, kz + 0.2), 1.2)
	RoomKit.lamp(root, grill + Vector3(0.0, 0.55, 0.42), Color(1.0, 0.45, 0.16), 0.5, 2.6)
	x += 1.0
	m.put("arbeitstisch", Vector3(x, 0, kz), 0.0, {"solid": true})
	m.put("kontaktgrill", Vector3(x - 0.22, 0.903, kz - 0.02), 0.0)
	m.put("fladen_stapel", Vector3(x + 0.26, 0.903, kz - 0.06), 0.4)
	m.put("fladenbrot", Vector3(x + 0.1, 0.903, kz + 0.2), 1.1, {"scale": 0.95})
	m.put("kanister", Vector3(x - 0.3, 0.252, kz), 0.2)
	m.put("kanister", Vector3(x - 0.05, 0.252, kz + 0.05), -0.4)
	m.put("fladen_stapel", Vector3(x + 0.28, 0.252, kz), 1.4, {"scale": 0.95})
	x += 0.82
	m.put("fritteuse", Vector3(x, 0, kz), 0.0, {"solid": true})
	x += 0.82
	if x + 0.5 < w * 0.5:
		m.put("spuelbecken", Vector3(x, 0, kz), 0.0, {"solid": true})
		m.put("papierhandtuch", Vector3(x + 0.1, 1.62, back + 0.005))
	m.put("dunsthaube", Vector3(left + 1.75, 1.93, back + 0.01), 0.0, {"scale": Vector3(1.6, (h - 1.93) / 1.2, 1)})
	m.put("bord_stahl", Vector3(w * 0.5 - 0.55, 1.75, back + 0.01))
	m.put("gewuerze", Vector3(w * 0.5 - 0.75, 1.75, back + 0.16), 0.1)
	m.put("folie_spender", Vector3(w * 0.5 - 0.35, 1.75, back + 0.16), -0.1)
	# Gastraum: Kühlschrank links, Stehtische rechts an der Wand entlang
	var fz := 0.95
	_fridge(m, b, st, sp, Vector3(left + 0.4, 0, fz), PI * 0.5, rng)
	_snacks(m, st, sp, Vector3(w * 0.5 - 0.01, 0.0, 1.95), -PI * 0.5, 2)
	for i in 2:
		var tp := Vector3(left + 0.5, 0.0, 2.05) if i == 0 else Vector3(w * 0.5 - 0.5, 0.0, 0.75)
		_high_table(m, b, tp, rng)
		sp.append({"pos": tp + Vector3(0.62 if i == 0 else -0.62, 0, 0), "yaw": -PI / 2.0 if i == 0 else PI / 2.0, "act": "browse"})
	m.put("muelleimer", Vector3(w * 0.5 - 0.25, 0, d * 0.5 - 0.3), 0.0, {"solid": true})
	# Wandschmuck wechselt von Laden zu Laden
	var deco := rng.randi() % 8
	m.put("bild_%d" % deco, Vector3(w * 0.5 - 0.01, 2.05, 0.35), -PI * 0.5)
	m.put("uhr_%d" % (deco % 4), Vector3(w * 0.5 - 0.01, 2.2, 1.35), -PI * 0.5)
	if rng.randf() < 0.5:
		m.put("plakat_%02d" % (rng.randi() % 12), Vector3(left + 0.01, 1.85, 2.05), PI * 0.5)
	# Tafel und Licht
	m.put("tafel_doener", Vector3(minf(0.55, w * 0.5 - 1.55), h - 0.57, cz - 0.42), 0.0, {"tilt": 0.1, "scale": minf(1.0, w / 4.6) * 0.92})
	RetailProps.title(root, m, title, Vector3(-w * 0.5 + 0.01, 2.38, 0.95), accent.darkened(0.35), Color(0.98, 0.92, 0.76), "blech", PI * 0.5, 1.9)
	m.lamp(root, "lampe_roehre", Vector3(0, h - 0.01, -1.35), Color(1.0, 0.93, 0.8), 1.0, 5.0)
	m.lamp(root, "lampe_schirm", Vector3(left + 0.75, h, 1.6), Color(1.0, 0.72, 0.42), 0.9, 4.2, {"tint": tile})
	m.lamp(root, "lampe_schirm", Vector3(w * 0.5 - 0.6, h, 0.75), Color(1.0, 0.72, 0.42), 0.9, 4.2, {"tint": tile})
	m.commit(root)
	b.commit(root)
	return {"w": w, "d": d, "counter": reg, "clerk": Vector3(cx + 0.1, 0.0, cz - 0.7), "clerk_yaw": PI, "stations": st, "spots": sp}


static func _fridge(m: ShopModels, b: RoomBatch, st: Array, sp: Array, at: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	if ShopModels.has("kuehlschrank_getraenke"):
		m.put("kuehlschrank_getraenke", at, yaw, {"solid": true})
	else:
		RoomProps.fridge(b, at, yaw, 0.7, 1.9, rng, RoomProps.PRODUCTS, Color(0.85, 0.87, 0.9), 4)
	RoomProps2.station(st, at, yaw, 0.36, 0.7, 1.4, 3, 1.0)
	RoomProps2.spot(sp, at, yaw, 0.36, 0.8)


static func _high_table(m: ShopModels, b: RoomBatch, at: Vector3, rng: RandomNumberGenerator) -> void:
	if ShopModels.has("stehtisch"):
		m.put("stehtisch", at, 0.0, {"solid": true})
	else:
		RoomProps.table(b, at, Vector2(0.6, 0.6), Color(0.45, 0.33, 0.22), true, true)
	m.put("pommes_schale" if rng.randf() < 0.6 else "servietten", at + Vector3(0.05, 1.08, 0.08), rng.randf() * TAU, {"shadow": false})


## Schmales Metallregal mit Knabberzeug und Dosen, Fach für `ware`.
static func _snacks(m: ShopModels, st: Array, sp: Array, at: Vector3, yaw: float, ware: int) -> void:
	m.push(at, yaw)
	m.put("regal_metall", Vector3.ZERO, 0.0, {"solid": true})
	var rows := [["reihe_dosen", "reihe_dosen_b"], ["reihe_chips", "reihe_chips_b"], ["reihe_chips_b", "reihe_chips"], ["reihe_limo", "reihe_wasser"]]
	for r in 3:
		for k in 2:
			m.put(rows[r][k], Vector3(-0.24 + k * 0.47, [0.104, 0.664, 1.224][r], 0.22))
	m.pop()
	RoomProps2.station(st, at, yaw, 0.41, 1.0, 1.3, ware, 0.9)
	RoomProps2.spot(sp, at, yaw, 0.41, 0.75)
