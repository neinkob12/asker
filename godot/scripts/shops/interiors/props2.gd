class_name RoomProps2
extends RefCounted
## Möbel und Kleinteile für die neuen Räume (Auftrag 55, Strang shops2): Regale mit Warenfach, Aufsteller, Kleiderstange,
## Friseurstuhl, Fahrrad, Blumeneimer, Geldautomat und mehr. Wie RoomProps alles in ein RoomBatch.
##
## **Warenfächer (`stations`)**: Ein Regal, das man abgreifen kann, meldet sich mit `station()` an. Die Liste kommt im Ergebnis des
## Raums als "stations" zurück; das ShopSystem baut daraus die ansprechbaren Fächer (E nimmt die Ware). Ein Fach ist
## {"pos": Mitte der Vorderseite (lokal), "yaw": Blickrichtung der Vorderseite, "size": Vector2(Breite, Höhe), "ware": Nummer}.
## Die Nummer wählt die Ware der Art (`wares` in shop_kinds.json, modulo Anzahl); -1 = Fach ohne Ware (nur Auslage).
## **Standplätze (`spots`)**: Wo Kunden im Raum stehen oder sitzen können: {"pos", "yaw" (Blickrichtung), "act": "browse"|"sit"|"chair"|"queue"}.

const STEEL := RoomProps.STEEL
const DARK := RoomProps.DARK
const WHITE := RoomProps.WHITE
const WOOD := RoomProps.WOOD


## Vorwärtsrichtung (lokal +Z gedreht um yaw) in Raumkoordinaten.
static func fwd(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))


## Meldet ein Warenfach an. `pos` = Mitte des Bodens des Möbels, `front` = Abstand der Vorderseite von der Mitte, `mid` = Höhe.
static func station(list: Array, pos: Vector3, yaw: float, front: float, width: float, height: float, ware: int, mid := 1.0) -> void:
	var p := pos + fwd(yaw) * front + Vector3(0.0, mid, 0.0)
	list.append({"pos": p, "yaw": yaw, "size": Vector2(width, height), "ware": ware})


## Kunden-Standplatz vor einem Möbel: `dist` m vor der Vorderseite, schaut zum Möbel.
static func spot(list: Array, pos: Vector3, yaw: float, front: float, dist: float, act := "browse") -> void:
	var p := pos + fwd(yaw) * (front + dist)
	list.append({"pos": Vector3(p.x, 0.0, p.z), "yaw": yaw + PI, "act": act})


## Regal mit Waren und Warenfach in einem.
static func shelf(b: RoomBatch, st: Array, sp: Array, pos: Vector3, yaw: float, size: Vector3, rows: int, rng: RandomNumberGenerator,
		palette: Array, kind: String, ware: int, rails := false, frame := Color(0.28, 0.28, 0.3)) -> void:
	RoomProps.shelf_unit(b, pos, yaw, size, rows, rng, palette, kind, rails, true, frame)
	station(st, pos, yaw, size.z / 2.0, size.x, size.y * 0.8, ware, size.y * 0.5)
	spot(sp, pos, yaw, size.z / 2.0, 0.75)


## Kleiderstange mit Bügeln (bunte Stoffbahnen). Schauseite: die Stange liegt quer zur Schauseite.
static func clothes_rack(b: RoomBatch, st: Array, sp: Array, pos: Vector3, yaw: float, width: float, rng: RandomNumberGenerator, palette: Array, ware: int) -> void:
	b.push(pos, yaw)
	for sx in [-width / 2.0, width / 2.0]:
		b.box(Vector3(0.04, 1.55, 0.04), Vector3(sx, 0.775, 0.0), Color(0.78, 0.8, 0.83), 0.0, false)
		b.box(Vector3(0.04, 0.03, 0.5), Vector3(sx, 0.015, 0.0), Color(0.3, 0.3, 0.33), 0.0, false)
	b.box(Vector3(width + 0.04, 0.03, 0.03), Vector3(0, 1.5, 0), Color(0.82, 0.84, 0.87))
	var n := int(width / 0.09)
	for i in n:
		var c: Color = palette[rng.randi() % palette.size()]
		var x := -width / 2.0 + 0.1 + float(i) * (width - 0.2) / float(maxi(n - 1, 1))
		b.box(Vector3(0.04, 0.78 - rng.randf() * 0.12, 0.34), Vector3(x, 1.08, 0.0), c, 0.0, false)
		b.box(Vector3(0.012, 0.04, 0.012), Vector3(x, 1.52, 0.0), Color(0.15, 0.15, 0.17))
	b.solid(Vector3(width, 1.55, 0.5), Vector3(0, 0.775, 0))
	b.pop()
	station(st, pos, yaw, 0.28, width, 1.0, ware, 1.0)
	spot(sp, pos, yaw, 0.28, 0.7)


## Tisch mit flacher Auslage (Pullover, Bücher, Kästchen), Warenfach obenauf.
static func display_table(b: RoomBatch, st: Array, sp: Array, pos: Vector3, yaw: float, size: Vector2, top: Color, items: Array, ware: int, rng: RandomNumberGenerator, item_h := 0.06) -> void:
	b.push(pos, yaw)
	b.box(Vector3(size.x, 0.05, size.y), Vector3(0, 0.88, 0), top)
	b.box(Vector3(size.x - 0.12, 0.8, size.y - 0.12), Vector3(0, 0.44, 0), top.darkened(0.35), 0.0, false)
	b.solid(Vector3(size.x, 0.9, size.y), Vector3(0, 0.45, 0))
	var nx := int(size.x / 0.34)
	var nz := int(size.y / 0.3)
	for ix in nx:
		for iz in nz:
			var c: Color = items[rng.randi() % items.size()]
			b.box(Vector3(0.28, item_h + rng.randf() * 0.04, 0.24), Vector3(-size.x / 2.0 + 0.2 + ix * 0.34, 0.905 + item_h / 2.0, -size.y / 2.0 + 0.18 + iz * 0.3), c, 0.0, false)
	b.pop()
	station(st, pos, yaw, size.y / 2.0, size.x, 0.5, ware, 0.95)
	spot(sp, pos, yaw, size.y / 2.0, 0.75)


## Friseurstuhl: Sitz, Rücken, Fußstütze, Säule mit Fuß. Schauseite: dorthin schaut, wer sitzt.
static func barber_chair(b: RoomBatch, pos: Vector3, yaw: float, col: Color) -> void:
	b.push(pos, yaw)
	b.cyl(0.3, 0.26, 0.05, Vector3.ZERO, Color(0.2, 0.2, 0.22), 0.0, 8)
	b.cyl(0.07, 0.07, 0.3, Vector3(0, 0.05, 0), STEEL, 0.0, 6, false)
	b.box(Vector3(0.58, 0.14, 0.56), Vector3(0, 0.42, 0.02), col)
	b.box(Vector3(0.58, 0.72, 0.12), Vector3(0, 0.82, -0.26), col)
	b.box(Vector3(0.14, 0.1, 0.4), Vector3(-0.34, 0.6, 0.0), col.darkened(0.3))
	b.box(Vector3(0.14, 0.1, 0.4), Vector3(0.34, 0.6, 0.0), col.darkened(0.3))
	b.box(Vector3(0.4, 0.04, 0.26), Vector3(0, 0.2, 0.46), STEEL)
	for s: float in [-1.0, 1.0]:              # Fußstütze, Armstützen und Kopfstütze hängen an Stahlrohr
		b.rod(Vector3(s * 0.15, 0.38, 0.24), Vector3(s * 0.15, 0.2, 0.36), 0.013, 0.013, STEEL)
		b.rod(Vector3(s * 0.34, 0.42, 0.14), Vector3(s * 0.34, 0.56, 0.17), 0.014, 0.014, STEEL)
		b.rod(Vector3(s * 0.34, 0.42, -0.14), Vector3(s * 0.34, 0.56, -0.17), 0.014, 0.014, STEEL)
		b.rod(Vector3(s * 0.06, 1.12, -0.26), Vector3(s * 0.06, 1.24, -0.26), 0.009, 0.009, STEEL)
	for k in 3:                               # Steppung der Lehne
		b.box(Vector3(0.52, 0.2, 0.03), Vector3(0, 0.58 + k * 0.22, -0.195), col.lightened(0.06))
	b.box(Vector3(0.3, 0.16, 0.1), Vector3(0, 1.3, -0.26), col.lightened(0.05))
	b.solid(Vector3(0.7, 0.9, 0.9), Vector3(0, 0.45, 0.1))
	b.pop()


## Spiegel an der Wand (Rahmen und leuchtende Fläche).
static func mirror(b: RoomBatch, pos: Vector3, yaw: float, w: float, h: float, frame := Color(0.18, 0.15, 0.13)) -> void:
	b.push(pos, yaw)
	b.box(Vector3(w, h, 0.05), Vector3.ZERO, frame, 0.0, false)
	b.box(Vector3(w - 0.08, h - 0.08, 0.02), Vector3(0, 0, 0.02), Color(0.72, 0.84, 0.9), 0.35, false)
	b.box(Vector3(0.05, h - 0.2, 0.01), Vector3(w * 0.22, 0, 0.032), Color(0.95, 0.98, 1.0), 0.7, false)
	b.pop()


## Waschbecken mit Hahn (Friseur, Waschsalon-artig).
static func basin(b: RoomBatch, pos: Vector3, yaw: float) -> void:
	b.push(pos, yaw)
	b.box(Vector3(0.9, 0.9, 0.5), Vector3(0, 0.45, 0), Color(0.88, 0.89, 0.9), 0.0, false)
	b.solid(Vector3(0.9, 0.9, 0.5), Vector3(0, 0.45, 0))
	b.box(Vector3(0.6, 0.04, 0.34), Vector3(0, 0.915, 0.02), Color(0.7, 0.75, 0.78))
	b.cyl(0.015, 0.015, 0.22, Vector3(0, 0.93, -0.18), STEEL, 0.0, 5)
	b.pop()


## Fahrrad (Seitenansicht in x, Schauseite = Seite +Z). Räder als dünne Zylinder um die Querachse.
static func bike(b: RoomBatch, pos: Vector3, yaw: float, frame: Color, solid := true) -> void:
	b.push(pos, yaw)
	for x in [-0.45, 0.45]:
		b.push(Vector3(x, 0.34, 0.0), 0.0, PI / 2.0)
		var black := Color(0.09, 0.09, 0.1)
		b.lathe([Vector2(0.318, -0.016), Vector2(0.336, -0.012), Vector2(0.342, 0.0), Vector2(0.336, 0.012), Vector2(0.318, 0.016)], Vector3.ZERO, black, 0.0, 28, false)
		b.lathe([Vector2(0.318, 0.012), Vector2(0.306, 0.009), Vector2(0.306, -0.009), Vector2(0.318, -0.012)], Vector3.ZERO, STEEL, 0.0, 28, false)
		b.lathe([Vector2(0.306, -0.009), Vector2(0.318, -0.012), Vector2(0.318, 0.012), Vector2(0.306, 0.009)], Vector3.ZERO, STEEL, 0.0, 28, false)
		b.cyl(0.02, 0.02, 0.07, Vector3(0, -0.035, 0), STEEL, 0.0, 10)
		for k in 14:
			var a := TAU * k / 14.0
			b.rod(Vector3(0, 0.022 if k % 2 else -0.022, 0), Vector3(cos(a) * 0.31, 0, sin(a) * 0.31), 0.0018, 0.0018, STEEL, 4)
		b.pop()
	var head := Vector3(0.36, 0.74, 0)
	var neck := Vector3(0.385, 0.6, 0)
	var seat := Vector3(-0.17, 0.78, 0)
	var crank := Vector3(-0.06, 0.29, 0)
	b.rod(seat, head, 0.015, 0.015, frame, 8)
	b.rod(crank, neck, 0.018, 0.018, frame, 8)
	b.rod(crank, seat + Vector3(-0.012, 0.05, 0), 0.016, 0.014, frame, 8)
	b.rod(neck + Vector3(0.006, -0.03, 0), head + Vector3(-0.012, 0.05, 0), 0.02, 0.02, frame, 10)
	for s: float in [-1.0, 1.0]:
		var hub := Vector3(-0.45, 0.34, s * 0.04)
		b.rod(crank + Vector3(0, 0, s * 0.025), hub, 0.009, 0.008, frame)
		b.rod(seat + Vector3(0.01, -0.05, s * 0.012), hub, 0.008, 0.007, frame)
		b.rod(neck + Vector3(0.006, -0.03, s * 0.03), Vector3(0.45, 0.34, s * 0.04), 0.012, 0.008, frame)
		b.rod(head + Vector3(0.0, 0.1, 0), head + Vector3(0.03, 0.12, s * 0.2), 0.011, 0.011, STEEL)
		b.rod(head + Vector3(0.03, 0.12, s * 0.2), head + Vector3(-0.07, 0.11, s * 0.28), 0.011, 0.016, Color(0.12, 0.1, 0.09))
		b.rod(crank + Vector3(0, 0, s * 0.03), crank + Vector3(s * 0.1, -s * 0.13, s * 0.06), 0.008, 0.007, STEEL)
		b.box(Vector3(0.09, 0.018, 0.07), crank + Vector3(s * 0.1, -s * 0.13, s * 0.1), Color(0.1, 0.1, 0.11))
	b.rod(head, head + Vector3(-0.012, 0.11, 0), 0.012, 0.012, STEEL, 8)
	b.rod(seat, seat + Vector3(-0.025, 0.11, 0), 0.012, 0.012, STEEL, 8)
	b.sphere(0.07, seat + Vector3(-0.06, 0.12, 0), Color(0.1, 0.09, 0.09), Vector3(1.1, 0.42, 1.0))
	b.sphere(0.05, seat + Vector3(0.05, 0.125, 0), Color(0.1, 0.09, 0.09), Vector3(1.7, 0.4, 0.5))
	b.push(crank, 0.0, PI / 2.0)
	b.cyl(0.085, 0.085, 0.005, Vector3(0, 0.026, 0), STEEL.darkened(0.2), 0.0, 20)
	b.pop()
	b.rod(crank + Vector3(0, 0.083, 0.03), Vector3(-0.45, 0.375, 0.03), 0.004, 0.004, Color(0.2, 0.18, 0.16), 4)
	b.rod(crank + Vector3(0, -0.083, 0.03), Vector3(-0.45, 0.305, 0.03), 0.004, 0.004, Color(0.2, 0.18, 0.16), 4)
	if solid:
		b.solid(Vector3(1.8, 0.95, 0.4), Vector3(0, 0.475, 0))
	b.pop()


## Eimer mit Schnittblumen: ein dichter Strauß mit Laub am Rand, jede Blüte etwas anders.
static func flower_bucket(b: RoomBatch, pos: Vector3, col: Color, rng: RandomNumberGenerator) -> void:
	b.lathe([Vector2(0.11, 0.0), Vector2(0.138, 0.285), Vector2(0.145, 0.29), Vector2(0.145, 0.302), Vector2(0.133, 0.302), Vector2(0.125, 0.25), Vector2(0.0, 0.25)], pos, Color(0.55, 0.57, 0.6), 0.0, 16, false)
	for i in 4:                           # Laub
		var g := TAU * (float(i) + rng.randf() * 0.5) / 4.0
		var green := Color(0.2, 0.42 + rng.randf() * 0.14, 0.22)
		b.sphere(0.085, pos + Vector3(cos(g) * 0.06, 0.36, sin(g) * 0.06), green.darkened(0.35), Vector3(1.0, 1.1, 1.0), 0.0, 7, 4)
		for k in 4:
			b.leaf(pos + Vector3(cos(g) * 0.05, 0.3 + k * 0.03, sin(g) * 0.05), -g + (k - 1.5) * 0.4 + PI / 2.0, 0.2 - k * 0.012, 0.032, 0.07 + k * 0.035, green.lightened(0.05 * k), true)
	for i in 11:
		var a := TAU * float(i) * 0.382 + rng.randf() * 0.4
		var r := 0.16 * sqrt(float(i) / 11.0)
		var hgt := 0.62 - r * 0.7 + rng.randf() * 0.08
		var big := 0.055 + rng.randf() * 0.014
		var at := pos + Vector3(cos(a) * r, hgt, sin(a) * r)
		var tint := col.lerp(Color(1, 1, 1), rng.randf() * 0.35)
		b.rod(pos + Vector3(cos(a) * r * 0.4, 0.3, sin(a) * r * 0.4), at, 0.004, 0.004, Color(0.25, 0.45, 0.2), 5)
		for k in 7:                       # sieben Blütenblätter um eine gelbe Mitte
			b.leaf(at, a + TAU * k / 7.0, big, big * 0.42, big * 0.3, tint.darkened(0.06 * (k % 2)), true)
		b.sphere(big * 0.28, at + Vector3(0, big * 0.16, 0), Color(0.88, 0.7, 0.25), Vector3(1, 0.6, 1), 0.0, 6, 3)


## Geldautomat an der Wand (Schauseite +Z): Kasten, Bildschirm, Tastatur, Schlitz.
static func atm(b: RoomBatch, pos: Vector3, yaw: float, body := Color(0.3, 0.34, 0.4)) -> void:
	b.push(pos, yaw)
	b.box(Vector3(0.8, 1.9, 0.5), Vector3(0, 0.95, 0), body, 0.0, false)
	b.solid(Vector3(0.8, 1.9, 0.5), Vector3(0, 0.95, 0))
	b.box(Vector3(0.5, 0.36, 0.03), Vector3(0, 1.45, 0.26), Color(0.4, 0.8, 0.9), 1.3)
	b.box(Vector3(0.5, 0.14, 0.1), Vector3(0, 1.05, 0.28), DARK)
	b.box(Vector3(0.3, 0.03, 0.04), Vector3(0, 0.85, 0.27), Color(0.05, 0.05, 0.06))
	b.box(Vector3(0.6, 0.03, 0.03), Vector3(0, 1.8, 0.26), Color(0.95, 0.75, 0.2), 0.8, false)
	for i in 3:
		for j in 3:
			b.box(Vector3(0.05, 0.02, 0.04), Vector3(-0.1 + i * 0.1, 1.09 + j * 0.035, 0.31), Color(0.7, 0.72, 0.75), 0.0, false)
	b.pop()


## Apothekenkreuz (leuchtend, grün) an der Wand.
static func cross_sign(b: RoomBatch, pos: Vector3, yaw: float, size := 0.5) -> void:
	b.push(pos, yaw)
	b.box(Vector3(size, size * 0.3, 0.06), Vector3.ZERO, Color(0.2, 0.85, 0.45), 1.8, false)
	b.box(Vector3(size * 0.3, size, 0.06), Vector3.ZERO, Color(0.2, 0.85, 0.45), 1.8, false)
	b.pop()


## Warteschlangen-Pfosten mit Band zwischen zwei Punkten (nur Optik).
static func rope(b: RoomBatch, a: Vector3, c: Vector3, col := Color(0.7, 0.15, 0.15)) -> void:
	for p in [a, c]:
		b.cyl(0.03, 0.03, 0.95, p, STEEL, 0.0, 6)
		b.cyl(0.14, 0.14, 0.02, p, DARK, 0.0, 8)
	var m := (a + c) * 0.5
	var length := a.distance_to(c)
	b.push(Vector3(m.x, 0.88, m.z), atan2(c.x - a.x, c.z - a.z))
	b.box(Vector3(0.04, 0.05, length), Vector3.ZERO, col, 0.0, false)
	b.pop()


## Drehbarer Brillen- oder Mützenständer: Säule mit Armen.
static func spinner(b: RoomBatch, st: Array, sp: Array, pos: Vector3, rng: RandomNumberGenerator, palette: Array, ware: int) -> void:
	b.cyl(0.02, 0.02, 1.55, pos, STEEL, 0.0, 6)
	b.cyl(0.18, 0.18, 0.03, pos, DARK, 0.0, 8)
	for r in 4:
		for i in 6:
			var a := TAU * float(i) / 6.0 + r * 0.5
			var p := pos + Vector3(cos(a) * 0.14, 0.75 + r * 0.22, sin(a) * 0.14)
			b.box(Vector3(0.1, 0.05, 0.01), p, palette[rng.randi() % palette.size()], 0.0, false)
	b.solid_cyl(0.2, 1.6, pos + Vector3(0, 0.8, 0))
	st.append({"pos": pos + Vector3(0.0, 1.0, 0.0), "yaw": 0.0, "size": Vector2(0.4, 0.8), "ware": ware})
	sp.append({"pos": pos + Vector3(0.0, 0.0, 0.7), "yaw": PI, "act": "browse"})


## Auslage mit Handyhüllen o. ä.: Wandbrett mit kleinen leuchtenden Kästchen.
static func wall_board(b: RoomBatch, st: Array, sp: Array, pos: Vector3, yaw: float, size: Vector2, rng: RandomNumberGenerator, palette: Array, ware: int, cols := 8, rows := 4) -> void:
	b.push(pos, yaw)
	b.box(Vector3(size.x, size.y, 0.05), Vector3(0, size.y / 2.0, 0), Color(0.16, 0.17, 0.2), 0.0, false)
	b.solid(Vector3(size.x, size.y, 0.12), Vector3(0, size.y / 2.0, 0.0))
	for ix in cols:
		for iy in rows:
			var c: Color = palette[rng.randi() % palette.size()]
			b.box(Vector3(size.x / float(cols) - 0.05, size.y / float(rows) - 0.06, 0.02), Vector3(-size.x / 2.0 + (ix + 0.5) * size.x / float(cols), 0.1 + (iy + 0.5) * (size.y - 0.15) / float(rows), 0.04), c, 0.3, false)
	b.pop()
	station(st, pos, yaw, 0.07, size.x, size.y * 0.8, ware, size.y * 0.5)
	spot(sp, pos, yaw, 0.07, 0.8)


## Bank: Schalter mit Glasscheibe, Schlitz und Ticketautomat (Optik), Stehpult mit Stiften.
static func bank_window(b: RoomBatch, pos: Vector3, w: float) -> void:
	b.box(Vector3(w, 0.04, 0.05), Vector3(pos.x, 1.22, pos.z), Color(0.7, 0.8, 0.85), 0.2)
	b.box(Vector3(w, 0.9, 0.025), Vector3(pos.x, 1.72, pos.z), Color(0.7, 0.86, 0.95), 0.3, false)
	b.box(Vector3(0.3, 0.025, 0.18), Vector3(pos.x, 1.09, pos.z + 0.1), Color(0.5, 0.52, 0.55))


## Döner-Spieß: Fleischkegel, Drehstab, heiße Strahler dahinter.
static func doner_spit(b: RoomBatch, pos: Vector3) -> void:
	b.cyl(0.025, 0.025, 1.0, pos, STEEL, 0.0, 6)
	b.cyl(0.21, 0.21, 0.5, pos + Vector3(0, 0.12, 0), Color(0.56, 0.34, 0.2), 0.0, 10, false)
	b.cyl(0.27, 0.21, 0.35, pos + Vector3(0, 0.45, 0), Color(0.62, 0.38, 0.22), 0.0, 10, false)
	b.cyl(0.21, 0.15, 0.2, pos + Vector3(0, 0.78, 0), Color(0.5, 0.3, 0.18), 0.0, 10)
	b.box(Vector3(0.04, 0.9, 0.5), pos + Vector3(0.0, 0.5, -0.38), Color(1.0, 0.45, 0.15), 2.0, false)
	b.box(Vector3(0.6, 0.04, 0.2), pos + Vector3(0.0, 0.0, -0.3), DARK)
