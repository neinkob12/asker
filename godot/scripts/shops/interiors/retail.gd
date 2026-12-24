class_name RetailProps
extends RefCounted
## Gemeinsames der Läden „Handel und Dienste“ (Auftrag 64, docs/laeden-innen.md): Namensschild, gefüllte Regale, Preisschilder. Alles über ShopModels.


## Schild mit dem Namen des Ladens an der Wand, Mitte `pos`. `style`: holz oder blech.
static func title(root: Node3D, m: ShopModels, text: String, pos: Vector3, face: Color, ink := Color(0.96, 0.9, 0.74), style := "holz", yaw := 0.0, width := 2.2) -> void:
	m.put("ladenschild_" + style, pos, yaw, {"tint": face, "scale": Vector3(width / 2.2, 1, 1)})
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var wide := ThemeDB.fallback_font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x      # gemessen: lange Namen bleiben auf dem Schild
	var size := minf(0.0065, (width - 0.24) / maxf(wide, 1.0))
	RoomKit.text(root, text, m.at() * (pos + fwd * (0.026 if style == "holz" else 0.052)), yaw + m.at().basis.get_euler().y, size, ink, 54)


## Regal samt Ware: `rows` je Fach (von unten) eine Liste von Modellen für `put` in der Mitte des Bodens (reihenweise gebaute Ware) oder leer.
static func rack(m: ShopModels, key: String, pos: Vector3, yaw: float, rows: Array, rng: RandomNumberGenerator, opt := {}) -> void:
	opt["solid"] = true
	m.put(key, pos, yaw, opt)
	m.push(pos, yaw)
	for i in rows.size():
		var list: Array = rows[i]
		if mark(key, "boden%d" % i) == Vector3.ZERO:                # das Regal hat weniger Böden als Reihen: nichts in die Luft stellen
			break
		if not list.is_empty():
			m.put(list[rng.randi() % list.size()], board(key, i), 0.0, {"shadow": false})
			var edge := mark(key, "kante%d" % i)
			if edge != Vector3.ZERO:                          # Ladenregal: Preisleiste an der Bodenkante
				m.put("schiene_%d" % (rng.randi() % 6), edge, 0.0, {"shadow": false})
	m.pop()


## Einzelstücke dicht an dicht auf Fach `i`: je Sorte ein Block von `block` Stück nebeneinander, `deep` hintereinander, vorn das Preisschild.
static func facing(m: ShopModels, key: String, pos: Vector3, yaw: float, i: int, goods: Array, rng: RandomNumberGenerator, block := 3, deep := 1, prices := true, width := 0.94) -> void:
	m.push(pos, yaw)
	var at := board(key, i)
	var edge := mark(key, "kante%d" % i, at + Vector3(0, -0.012, ShopModels.size_of(key).end.z - at.z))
	var front := edge.z - 0.03
	var x := -width * 0.5
	var k := rng.randi() % goods.size()
	while true:
		var good: String = goods[k % goods.size()]
		k += 1
		var s := ShopModels.size_of(good).size
		var step := s.x + 0.006
		if x + step > width * 0.5:
			break
		var x0 := x
		for q in block:
			if x + step > width * 0.5:
				break
			var gone := rng.randf() < 0.07                      # verkauft: eine Lücke oder weiter hinten
			for r in deep:
				if gone and r == 0:
					continue
				m.put(good, Vector3(x + step * 0.5 + rng.randf_range(-0.002, 0.002), at.y, front - s.z * 0.5 - r * (s.z + 0.004) - rng.randf_range(0.0, 0.012)), rng.randf_range(-0.05, 0.05), {"shadow": false})
			x += step
		if prices:
			m.put("preis_%02d" % (rng.randi() % 24), Vector3((x0 + x) * 0.5, edge.y - 0.018, edge.z + 0.002), 0.0, {"shadow": false, "scale": 0.7})
		x += 0.008
	m.pop()


static func board(key: String, i: int) -> Vector3:
	return mark(key, "boden%d" % i, Vector3(0, 0.1 + i * 0.35, 0.16))


static func mark(key: String, name: String, fallback := Vector3.ZERO) -> Vector3:
	var marks: Dictionary = ShopModels.info(key).get("marks", {})
	if not marks.has(name):
		return fallback
	var a: Array = marks[name]
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


# ------------------------------------------------------------------------------------------------ Bausteine für Räume nach Grundriss (Handel und Dienste)

## Boden, Wände und Decke aus wenigen Angaben. `art`: dielen, parkett, fliesen, klein (30 cm), schach, terrazzo, linoleum. `opt`: ground2 (zweite Farbe),
## accent (Farbe einer Wand), sockel ("holz" oder "kachel"), sockel_c, sockel_h, decke ("platten"), ceil (Farbe), trim.
static func look(L: RoomLayout, wall: Color, ground: Color, art: String, opt := {}) -> void:
	var g2: Color = opt.get("ground2", ground.darkened(0.12))
	var floors := {
		"dielen": {"art": 2, "mass": Vector2(0.14, 1.4), "rau": 0.42}, "parkett": {"art": 2, "mass": Vector2(0.08, 0.5), "rau": 0.35},
		"fliesen": {"art": 1, "mass": Vector2(0.6, 0.6), "rau": 0.36}, "klein": {"art": 1, "mass": Vector2(0.3, 0.3), "rau": 0.4},
		"schach": {"art": 1, "mass": Vector2(0.3, 0.3), "schach": 1.0, "rau": 0.36}, "terrazzo": {"art": 3, "mass": Vector2(1.2, 1.2), "rau": 0.34},
		"linoleum": {"art": 0, "mass": Vector2(1.0, 1.0), "rau": 0.45}}
	var f: Dictionary = (floors.get(art, floors["fliesen"]) as Dictionary).duplicate()
	f.merge({"farbe1": ground, "farbe2": g2, "fuge": ground.darkened(0.42)})
	var side := {"art": 0, "farbe1": wall, "farbe2": wall.darkened(0.07)}
	var base := String(opt.get("sockel", ""))
	if base != "":
		var c: Color = opt.get("sockel_c", wall.darkened(0.4))
		side.merge({"sockel_art": 2 if base == "holz" else 1, "sockel_h": float(opt.get("sockel_h", 1.0)), "sockel1": c, "sockel2": c.darkened(0.12),
			"sockel_fuge": c.darkened(0.5) if base == "holz" else c.lerp(Color(0.6, 0.6, 0.58), 0.6), "sockel_mass": Vector2(0.12, 1.0) if base == "holz" else Vector2(0.15, 0.15), "sockel_rau": 0.4 if base == "holz" else 0.25})
	var ceil_c: Color = opt.get("ceil", Color(0.88, 0.87, 0.84))
	var out := {"floor": f, "wall": side, "trim": opt.get("trim", wall.darkened(0.5)),
		"ceil": {"art": 4 if String(opt.get("decke", "")) == "platten" else 0, "farbe1": ceil_c, "farbe2": ceil_c.darkened(0.06), "fuge": ceil_c.darkened(0.35), "mass": Vector2(0.6, 0.6)}}
	if opt.has("accent"):
		var a: Color = opt["accent"]
		out["accent"] = {"art": 0, "farbe1": a, "farbe2": a.darkened(0.08)}
	L.shell(out)


## Modell mit der Rückseite bei z = `at.z`, der Unterkante bei `at.y` und der Mitte bei `at.x`, egal wo sein Ursprung liegt.
static func flush(m: ShopModels, key: String, at: Vector3, opt := {}) -> void:
	var box := ShopModels.size_of(key)
	var s: Variant = opt.get("scale", 1.0)
	var k: Vector3 = s if s is Vector3 else Vector3.ONE * float(s)
	m.put(key, at - Vector3((box.position.x + box.size.x * 0.5) * k.x, box.position.y * k.y, box.position.z * k.z), 0.0, opt)


## Wandborde übereinander mit fertigen Reihen: `goods` von unten nach oben, `y0` Höhe des untersten Bords, `step` Abstand. `opt` wie bei `RoomLayout.mod`,
## dazu ware, board (Modell), look, under (Callable(L), was darunter steht).
static func boards(L: RoomLayout, goods: Array, y0: float, step: float, opt := {}) -> Dictionary:
	var board := String(opt.get("board", "wandbord"))
	var top := y0 + step * (goods.size() - 1)
	var q := {"h": top + 0.36, "name": "borde"}
	if y0 > 1.1 and not opt.has("under"):
		q["y"] = y0 - 0.22
		q["front"] = 0.0
	q.merge(opt, true)
	return L.mod(1.02, float(opt.get("d", 0.3)), func(R: RoomLayout, _l: float) -> void:
		for i in goods.size():
			var y := y0 + step * i
			R.m.put(board, Vector3(0, y, 0.004))
			var key: String = goods[i] if goods[i] is String else (goods[i] as Array)[R.rng.randi() % (goods[i] as Array).size()]
			if key != "":
				flush(R.m, key, Vector3(0, y, 0.03), {"shadow": false})
		if opt.has("under"):
			(opt["under"] as Callable).call(R)
		if opt.has("ware"):
			R.station(int(opt["ware"]), 0.95, 0.26, minf(top + 0.3, 1.8), float(opt.get("mid", clampf((y0 + top) * 0.5, 0.8, 1.4))))
		if opt.has("look"):
			R.spot(0.26, float(opt["look"])), q)


## Wartestühle an der Wand: `n` Stühle, an einem Ende auf Wunsch ein Tisch mit Heften.
static func waiting(L: RoomLayout, n: int, chair: String, tint: Color, table := true, opt := {}) -> Dictionary:
	var wide := n * 0.6 + (0.62 if table else 0.0)
	var q := {"h": 0.95, "front": 0.55, "max": 1, "name": "wartestuehle"}
	q.merge(opt, true)
	return L.mod(wide, 0.58, func(R: RoomLayout, _l: float) -> void:
		var left := R.rng.randf() < 0.5
		var x := -wide * 0.5 + 0.3 + (0.62 if table and left else 0.0)
		for i in n:
			var p := Vector3(x + i * 0.6, 0, 0.32)
			R.m.put(chair, p, R.rng.randf_range(-0.06, 0.06), {"solid": true, "tint": tint})
			R.seat(p, 0.0)
		if table:
			var tx := (-1.0 if left else 1.0) * (wide * 0.5 - 0.27)
			R.m.put("couchtisch", Vector3(tx, 0, 0.36), PI * 0.5, {"solid": true, "scale": Vector3(0.62, 1, 1)})
			R.m.put("zeitschriften", Vector3(tx, 0.427, 0.34), PI * 0.5 + 0.15, {"scale": 0.8}), q)


## Sofa, daneben ein Tischchen mit Heften (vor dem Sofa bleibt frei, sonst kommt niemand hin).
static func lounge(L: RoomLayout, sofa: String, opt := {}) -> Dictionary:
	var q := {"h": 0.95, "front": 0.5, "max": 1, "name": "sofa"}
	q.merge(opt, true)
	return L.mod(2.14, 0.84, func(R: RoomLayout, _l: float) -> void:
		var s := 1.0 if R.rng.randf() < 0.5 else -1.0
		flush(R.m, sofa, Vector3(-0.25 * s, 0, 0.01), {"solid": true})
		for x: float in [-0.38, 0.38]:
			R.seat(Vector3(x - 0.25 * s, 0, 0.42), 0.0)
		R.m.put("couchtisch", Vector3(0.82 * s, 0, 0.42), PI * 0.5, {"solid": true, "scale": Vector3(0.9, 1, 0.85)})
		R.m.put("zeitschriften", Vector3(0.82 * s, 0.427, 0.38), PI * 0.5 + 0.2, {"scale": 0.8})
		R.m.put("tasse", Vector3(0.8 * s, 0.427, 0.64)), q)


## Das erste Möbel der Liste, das irgendwo passt (vom großen zum kleinen). Passt keins, steht das erste in der Liste der fehlenden, außer mit `quiet`.
static func one_of(L: RoomLayout, list: Array, opt := {}) -> bool:
	for q: Dictionary in list:
		if L._best(q, opt):
			return true
	if not opt.get("quiet", false):
		L.missing.append(String((list[0] as Dictionary).get("name", "?")))
	return false


## Frei stehender Tisch mit fertigen Reihen darauf: `rows` hinten und vorn je eine Liste, `ware` −1 = nichts zu greifen.
static func table(L: RoomLayout, key: String, rows: Array, opt := {}) -> Dictionary:
	var size := ShopModels.size_of(key).size
	var q := {"h": size.y + 0.4, "max": 1, "name": "tisch"}
	q.merge(opt, true)
	return L.mod(size.x + 0.06, size.z + 0.04, func(R: RoomLayout, _l: float) -> void:
		flush(R.m, key, Vector3(0, 0, 0.02), {"solid": true, "tint": opt.get("tint", Color.WHITE)} if opt.has("tint") else {"solid": true})
		var z := 0.06
		for e: Variant in rows:
			var good: String = e if e is String else (e as Array)[R.rng.randi() % (e as Array).size()]
			var g := ShopModels.size_of(good).size
			if z + g.z > size.z - 0.01:
				break
			flush(R.m, good, Vector3(0, size.y, z), {"shadow": false})
			z += g.z + 0.04
		if int(opt.get("ware", -1)) >= 0:
			R.station(int(opt["ware"]), size.x * 0.9, size.z, size.y + 0.15, size.y)
		R.spot(size.z, 0.55), q)


## Beratungstisch: Berater mit dem Rücken zur Wand (`side` = false) oder Tisch quer an der Wand (`side` = true), Kundenstühle gegenüber.
## `chair` und `tint` für die Kundenstühle, `extra` Callable(L, Höhe der Platte) für Dinge auf dem Tisch (Tischkoordinaten: +z zum Kunden).
static func desk(L: RoomLayout, i: int, side: bool, chair: String, tint: Color, opt := {}) -> Dictionary:
	var q := {"h": 1.25, "front": 0.55, "max": 1, "name": "beratung"}
	q.merge(opt, true)
	var two := bool(opt.get("two", true))
	var draw := func(R: RoomLayout) -> void:
		R.m.put("beratungstisch_%d" % (i % 3), Vector3.ZERO, 0.0, {"solid": true})
		R.m.put("buerostuhl", Vector3(-0.1, 0, -0.68), 0.15, {"solid": true, "tint": opt.get("cloth", Color(0.16, 0.18, 0.22))})
		for s: float in ([-0.34, 0.34] if two else [0.0]):
			var p := Vector3(s, 0, 0.68)
			R.m.put(chair, p, PI + R.rng.randf_range(-0.14, 0.14), {"solid": true, "tint": tint})
			R.seat(p, PI)
		if opt.has("extra"):
			(opt["extra"] as Callable).call(R, 0.752)
	if side:
		return L.mod(2.1, 1.44, func(R: RoomLayout, _l: float) -> void:
			var turn := PI * 0.5 if R.rng.randf() < 0.5 else -PI * 0.5
			R.m.push(Vector3(0, 0, 0.72), turn)
			draw.call(R)
			R.m.pop(), q)
	return L.mod(1.44, 2.02, func(R: RoomLayout, _l: float) -> void:
		R.m.push(Vector3(0, 0, 1.06), 0.0)
		draw.call(R)
		R.m.pop(), q)


## Eine Reihe Bilder an der Wand (Ursprung in der Bildmitte), `y` = Höhe der Mitte.
static func pictures(L: RoomLayout, keys: Array, y: float, gap := 0.1, opt := {}) -> Dictionary:
	var size := ShopModels.size_of(keys[0]).size
	var wide := keys.size() * (size.x + gap)
	var q := {"y": y - size.y * 0.5, "h": y + size.y * 0.5, "front": 0.0, "max": 1, "name": "bilder"}
	q.merge(opt, true)
	return L.mod(wide, 0.06, func(R: RoomLayout, _l: float) -> void:
		for i in keys.size():
			R.m.put(keys[i], Vector3((i - (keys.size() - 1) * 0.5) * (size.x + gap), y, 0.006)), q)
