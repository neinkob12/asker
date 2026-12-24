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
