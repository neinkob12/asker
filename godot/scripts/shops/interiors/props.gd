class_name RoomProps
extends RefCounted
## Möbel und Kleinteile für die Innenräume, alle in ein RoomBatch gebaut (ein Netz je Raum). Standort `pos` ist der Punkt am
## Boden unter der Mitte, `yaw` dreht um Y; die Schauseite zeigt in der eigenen +Z-Richtung (yaw 0: zur Tür, PI/2: nach +x,
## -PI/2: nach -x, PI: zur Rückwand). Nur größere Möbel kollidieren (`solid`).

const STEEL := Color(0.72, 0.74, 0.77)
const DARK := Color(0.13, 0.13, 0.15)
const WHITE := Color(0.92, 0.93, 0.94)
const GLASS := Color(0.62, 0.8, 0.9)
const WOOD := Color(0.5, 0.33, 0.19)
const LEG := Color(0.18, 0.15, 0.12)

const PRODUCTS := [Color(0.85, 0.22, 0.18), Color(0.95, 0.78, 0.2), Color(0.22, 0.5, 0.85), Color(0.28, 0.66, 0.38), Color(0.92, 0.52, 0.18), Color(0.8, 0.8, 0.82), Color(0.55, 0.3, 0.6), Color(0.35, 0.75, 0.8)]


static func pick(rng: RandomNumberGenerator, list: Array) -> Variant:
	return list[rng.randi() % list.size()]


## Rundstab zwischen zwei Punkten (Beine, Streben, Triebe).
static func _rod(b: RoomBatch, from: Vector3, to: Vector3, r0: float, r1: float, col: Color) -> void:
	b.rod(from, to, r0, r1, col)


# --- Sitzen und Tische ---

static func chair(b: RoomBatch, pos: Vector3, yaw: float, col: Color) -> void:
	b.push(pos, yaw)
	b.box(Vector3(0.42, 0.045, 0.42), Vector3(0, 0.45, 0), col)
	b.box(Vector3(0.36, 0.05, 0.03), Vector3(0, 0.41, 0.17), LEG, 0.0, false)
	for sx: float in [-1.0, 1.0]:
		_rod(b, Vector3(sx * 0.185, 0.0, 0.195), Vector3(sx * 0.17, 0.43, 0.175), 0.014, 0.019, LEG)
		_rod(b, Vector3(sx * 0.185, 0.0, -0.215), Vector3(sx * 0.175, 0.45, -0.185), 0.014, 0.019, LEG)
		_rod(b, Vector3(sx * 0.175, 0.45, -0.185), Vector3(sx * 0.18, 0.95, -0.235), 0.019, 0.013, col.darkened(0.2))
		_rod(b, Vector3(sx * 0.178, 0.2, -0.2), Vector3(sx * 0.178, 0.2, 0.186), 0.009, 0.009, LEG)
	for k in 3:                                # Lehne: drei gebogene Leisten
		var y := 0.62 + k * 0.125
		var z := -0.185 - (y - 0.45) * 0.1
		for q in 3:
			b.push(Vector3((q - 1) * 0.115, y, z - (0.0 if q != 1 else 0.012)), (q - 1) * -0.16)
			b.box(Vector3(0.125, 0.07 if k == 2 else 0.05, 0.016), Vector3.ZERO, col if k < 2 else col.lightened(0.08))
			b.pop()
	b.pop()


static func stool(b: RoomBatch, pos: Vector3, col: Color, height := 0.65) -> void:
	var steel := Color(0.3, 0.3, 0.33)
	b.lathe([Vector2(0.15, height - 0.075), Vector2(0.182, height - 0.06), Vector2(0.186, height - 0.025), Vector2(0.17, height - 0.004), Vector2(0.1, height + 0.004), Vector2(0.0, height + 0.005)], pos, col, 0.0, 18)
	b.lathe([Vector2(0.186, height - 0.066), Vector2(0.189, height - 0.06), Vector2(0.186, height - 0.054)], pos, Color(0.62, 0.62, 0.65), 0.0, 18, false)       # Zierring
	b.cyl(0.026, 0.026, height - 0.09, pos + Vector3(0, 0.02, 0), steel, 0.0, 10, false)
	b.lathe([Vector2(0.165, 0.0), Vector2(0.165, 0.01), Vector2(0.12, 0.024), Vector2(0.04, 0.034), Vector2(0.027, 0.07)], pos, steel, 0.0, 18, false)
	b.lathe([Vector2(0.125, height * 0.35), Vector2(0.135, height * 0.35 + 0.01), Vector2(0.125, height * 0.35 + 0.02), Vector2(0.115, height * 0.35 + 0.01), Vector2(0.125, height * 0.35)], pos, Color(0.6, 0.6, 0.63), 0.0, 16, false)   # Fußring
	for k in 3:
		var a := TAU * k / 3.0
		_rod(b, pos + Vector3(0, height * 0.35 + 0.01, 0), pos + Vector3(cos(a) * 0.12, height * 0.35 + 0.01, sin(a) * 0.12), 0.006, 0.006, steel)


static func table(b: RoomBatch, pos: Vector3, size: Vector2, top: Color, high := false, round_top := false) -> void:
	var hgt := 1.05 if high else 0.75
	var iron := Color(0.2, 0.18, 0.16)
	var s := minf(size.x, size.y)
	if round_top:
		var r := size.x / 2.0
		b.lathe([Vector2(r - 0.03, hgt - 0.045), Vector2(r - 0.006, hgt - 0.036), Vector2(r, hgt - 0.02), Vector2(r - 0.004, hgt - 0.005), Vector2(r - 0.012, hgt), Vector2(0.0, hgt)], pos, top, 0.0, 28)
		b.solid_cyl(r, hgt, pos + Vector3(0, hgt / 2.0, 0))
	else:
		b.box(Vector3(size.x, 0.04, size.y), pos + Vector3(0, hgt - 0.02, 0), top)
		b.box(Vector3(size.x - 0.1, 0.05, size.y - 0.1), pos + Vector3(0, hgt - 0.065, 0), top.darkened(0.35), 0.0, false)
		b.solid(Vector3(size.x, hgt, size.y), pos + Vector3(0, hgt / 2.0, 0))
	b.lathe([Vector2(s * 0.3, 0.0), Vector2(s * 0.3, 0.012), Vector2(s * 0.2, 0.028), Vector2(0.06, 0.045), Vector2(0.034, 0.1), Vector2(0.028, hgt * 0.4), Vector2(0.036, hgt * 0.43), Vector2(0.028, hgt * 0.46),
			Vector2(0.028, hgt - 0.14), Vector2(0.09, hgt - 0.05)], pos, iron, 0.0, 16, false)


## Tisch mit Stühlen links und rechts (Stühle schauen zum Tisch).
static func table_set(b: RoomBatch, pos: Vector3, size: Vector2, top: Color, seat: Color, round_top := false) -> void:
	table(b, pos, size, top, false, round_top)
	chair(b, pos + Vector3(-size.x / 2.0 - 0.25, 0, 0), PI / 2.0, seat)
	chair(b, pos + Vector3(size.x / 2.0 + 0.25, 0, 0), -PI / 2.0, seat)


# --- Theke ---

## Theke aus Körper, Sockelleiste, Füllungen, Platte mit Überstand und Kasse. Gibt die Position der Kasse zurück. `length` in x.
static func counter(b: RoomBatch, pos: Vector3, length: float, body: Color, top: Color) -> Vector3:
	b.box(Vector3(length, 1.0, 0.7), pos + Vector3(0, 0.5, 0), body, 0.0, false)
	b.solid(Vector3(length, 1.0, 0.7), pos + Vector3(0, 0.5, 0))
	b.box(Vector3(length + 0.02, 0.1, 0.72), pos + Vector3(0, 0.05, 0), body.darkened(0.45), 0.0, false)
	var n := int(length / 0.9)
	for i in maxi(n, 1):
		var x := -length / 2.0 + (float(i) + 0.5) * length / float(maxi(n, 1))
		b.box(Vector3(length / float(maxi(n, 1)) - 0.14, 0.7, 0.02), pos + Vector3(x, 0.55, 0.355), body.lightened(0.1))
	b.box(Vector3(length + 0.1, 0.07, 0.85), pos + Vector3(0, 1.035, 0), top)
	var reg := pos + Vector3(length * 0.28, 1.07, 0.0)
	var dark := Color(0.12, 0.13, 0.14)
	b.box(Vector3(0.38, 0.12, 0.34), reg + Vector3(0, 0.06, 0), dark)                               # Schublade
	b.box(Vector3(0.34, 0.075, 0.006), reg + Vector3(0, 0.055, -0.172), dark.lightened(0.16))
	b.cyl(0.011, 0.011, 0.006, reg + Vector3(0, 0.075, -0.178), Color(0.75, 0.75, 0.78), 0.0, 8)
	b.box(Vector3(0.3, 0.05, 0.2), reg + Vector3(0, 0.145, 0.03), dark.lightened(0.08))
	for ky in 3:                                                                                   # Tasten
		for kx in 5:
			b.box(Vector3(0.03, 0.008, 0.026), reg + Vector3(-0.1 + kx * 0.04, 0.174, -0.03 + ky * 0.034), Color(0.82, 0.82, 0.8) if kx < 3 else [Color(0.85, 0.3, 0.25), Color(0.9, 0.75, 0.3), Color(0.35, 0.7, 0.4)][ky], 0.0, false)
	b.box(Vector3(0.04, 0.12, 0.03), reg + Vector3(0, 0.2, -0.1), dark)
	b.box(Vector3(0.32, 0.21, 0.03), reg + Vector3(0, 0.3, -0.1), dark)
	b.box(Vector3(0.29, 0.18, 0.012), reg + Vector3(0, 0.3, -0.12), Color(0.5, 0.95, 0.6), 0.8)
	b.box(Vector3(0.12, 0.05, 0.012), reg + Vector3(0, 0.35, -0.082), Color(0.5, 0.95, 0.6), 0.6)     # Anzeige für die Kundschaft
	return reg + Vector3(0, 0.16, 0.0)


# --- Flaschen, Dosen, Packungen ---

static func bottle(b: RoomBatch, pos: Vector3, height: float, col: Color, cap := Color(0.85, 0.85, 0.85), glow := 0.0) -> void:
	var r := 0.024
	var d := col.darkened(0.12)
	b.lathe([Vector2(r, 0.0), Vector2(r, height * 0.58), Vector2(0.011, height * 0.76), Vector2(0.0095, height * 0.93)], pos, col, glow, 8, false)
	b.lathe([Vector2(r + 0.0008, height * 0.17), Vector2(r + 0.0008, height * 0.45)], pos, cap.lerp(d, 0.18) if glow == 0.0 else cap, glow * 0.6, 8, false)       # Etikett
	b.lathe([Vector2(0.0125, height * 0.915), Vector2(0.0125, height * 0.985), Vector2(0.0, height)], pos, cap, 0.0, 7, false)


static func can(b: RoomBatch, pos: Vector3, col: Color) -> void:
	b.lathe([Vector2(0.027, 0.0), Vector2(0.033, 0.008), Vector2(0.033, 0.108), Vector2(0.028, 0.118)], pos, col, 0.0, 9, false)
	b.lathe([Vector2(0.0335, 0.045), Vector2(0.0335, 0.07)], pos, col.lightened(0.5), 0.0, 9, false)
	b.lathe([Vector2(0.0285, 0.117), Vector2(0.0285, 0.121), Vector2(0.026, 0.118), Vector2(0.0, 0.118)], pos, Color(0.75, 0.76, 0.78), 0.0, 9, false)


static func pack(b: RoomBatch, pos: Vector3, size: Vector3, col: Color, band := true) -> void:
	b.box(size, pos + Vector3(0, size.y / 2.0, 0), col, 0.0, false)
	if band:
		var light := col.lightened(0.45).lerp(Color(0.95, 0.93, 0.85), 0.4)
		b.box(Vector3(size.x * 1.02, size.y * 0.22, size.z * 1.02), pos + Vector3(0, size.y * 0.55, 0), light, 0.0, false)
		# Bild auf der Schauseite und Seitenstreifen: jede Packung hat Vorderseite und Kante
		b.box(Vector3(size.x * 0.5, size.y * 0.2, 0.004), pos + Vector3(0, size.y * 0.25, size.z / 2.0 + 0.001), col.darkened(0.35), 0.0, false)
		b.box(Vector3(size.x * 0.6, size.y * 0.05, 0.004), pos + Vector3(0, size.y * 0.57, size.z * 0.51 + 0.001), col.darkened(0.45), 0.0, false)
		b.box(Vector3(size.x * 0.3, size.y * 0.05, 0.004), pos + Vector3(-size.x * 0.25, size.y * 0.86, size.z / 2.0 + 0.001), light, 0.0, false)


static func jar(b: RoomBatch, pos: Vector3, r: float, h: float, content: Color) -> void:
	b.lathe([Vector2(r * 0.9, 0.0), Vector2(r, h * 0.06), Vector2(r, h * 0.7), Vector2(r * 0.8, h * 0.86)], pos, content, 0.0, 10, false)
	b.lathe([Vector2(r * 1.01, h * 0.22), Vector2(r * 1.01, h * 0.58)], pos, Color(0.94, 0.92, 0.85), 0.0, 10, false)
	b.lathe([Vector2(r * 0.88, h * 0.86), Vector2(r * 0.9, h * 0.97), Vector2(r * 0.84, h), Vector2(0.0, h)], pos, Color(0.85, 0.82, 0.78), 0.0, 10, false)


static func glass(b: RoomBatch, pos: Vector3, h: float, col: Color, glow := 0.4) -> void:
	b.lathe([Vector2(0.03, 0.0), Vector2(0.041, h * 0.92)], pos, col, glow, 10, false)
	b.lathe([Vector2(0.041, h * 0.9), Vector2(0.0425, h), Vector2(0.039, h), Vector2(0.036, h * 0.9), Vector2(0.0, h * 0.9)], pos, col.lightened(0.45), glow, 10, false)


static func plant(b: RoomBatch, pos: Vector3, rng: RandomNumberGenerator, big := false) -> void:
	var s := 1.4 if big else 1.0
	b.lathe([Vector2(0.115 * s, 0.0), Vector2(0.12 * s, 0.01 * s), Vector2(0.15 * s, 0.24 * s), Vector2(0.166 * s, 0.25 * s), Vector2(0.168 * s, 0.3 * s), Vector2(0.15 * s, 0.3 * s), Vector2(0.145 * s, 0.275 * s), Vector2(0.0, 0.28 * s)],
			pos, Color(0.55, 0.3, 0.2), 0.0, 18, false)
	b.cyl(0.143 * s, 0.143 * s, 0.006, pos + Vector3(0, 0.276 * s, 0), Color(0.25, 0.17, 0.1), 0.0, 16)
	for i in 5:                               # fünf Triebe mit je sechs gebogenen Blättern
		var a := rng.randf() * TAU
		var c := Color(0.18 + rng.randf() * 0.12, 0.45 + rng.randf() * 0.2, 0.2 + rng.randf() * 0.1)
		var tip := pos + Vector3(cos(a) * 0.1 * s, 0.5 * s + rng.randf() * 0.35 * s, sin(a) * 0.1 * s)
		var foot := pos + Vector3(cos(a) * 0.03 * s, 0.28 * s, sin(a) * 0.03 * s)
		_rod(b, foot, tip, 0.008 * s, 0.005 * s, c.darkened(0.35))
		for k in 7:
			var at := foot.lerp(tip, 0.35 + 0.65 * k / 6.0)
			b.leaf(at, a + k * 2.4, (0.24 - 0.012 * k) * s, 0.045 * s, 0.1 * s + 0.012 * k * s, c.lightened(0.1 * (k % 3) / 2.0))


static func picture(b: RoomBatch, pos: Vector3, yaw: float, size: Vector2, rng: RandomNumberGenerator) -> void:
	b.push(pos, yaw)
	b.box(Vector3(size.x, size.y, 0.04), Vector3.ZERO, Color(0.2, 0.14, 0.09), 0.0, false)
	var bg := Color(0.55 + rng.randf() * 0.3, 0.5 + rng.randf() * 0.3, 0.4 + rng.randf() * 0.3)
	b.box(Vector3(size.x - 0.1, size.y - 0.1, 0.03), Vector3(0, 0, 0.012), bg, 0.0, false)
	var c2 := Color(rng.randf() * 0.6, rng.randf() * 0.6, rng.randf() * 0.6)
	b.box(Vector3(size.x * 0.5, size.y * 0.4, 0.02), Vector3(rng.randf_range(-0.1, 0.1) * size.x, rng.randf_range(-0.1, 0.12) * size.y, 0.03), c2, 0.0, false)
	b.sphere(minf(size.x, size.y) * 0.12, Vector3(size.x * 0.22, size.y * 0.2, 0.04), Color(0.95, 0.85, 0.55), Vector3(1, 1, 0.2), 0.0, 6, 3)
	b.pop()


static func clock(b: RoomBatch, pos: Vector3, yaw: float, r := 0.22) -> void:
	b.push(pos, yaw, PI / 2.0)
	b.cyl(r, r, 0.04, Vector3.ZERO, Color(0.15, 0.15, 0.17), 0.0, 12)
	b.cyl(r * 0.88, r * 0.88, 0.01, Vector3(0, 0.035, 0), Color(0.95, 0.95, 0.9), 0.0, 12)
	b.box(Vector3(0.02, 0.01, r * 0.7), Vector3(0, 0.045, -r * 0.35), Color(0.1, 0.1, 0.1), 0.0, false)
	b.box(Vector3(r * 0.5, 0.01, 0.02), Vector3(r * 0.25, 0.045, 0), Color(0.1, 0.1, 0.1), 0.0, false)
	b.pop()


## Preisschild-Schiene mit kleinen Schildchen an der Vorderkante eines Regalbretts (x-Breite).
static func price_rail(b: RoomBatch, pos: Vector3, width: float, rng: RandomNumberGenerator) -> void:
	b.box(Vector3(width, 0.035, 0.012), pos, Color(0.9, 0.9, 0.86), 0.0, false)
	var n := int(width / 0.22)
	for i in n:
		var c := Color(0.98, 0.85, 0.2) if rng.randf() < 0.3 else Color(0.97, 0.97, 0.94)
		b.box(Vector3(0.1, 0.028, 0.014), pos + Vector3(-width / 2.0 + (float(i) + 0.5) * width / float(n), 0, 0.002), c)


# --- Regale ---

## Regal mit Waren. `kind`: "mixed" (Flaschen, Dosen, Packungen), "bottles", "packs", "cans", "jars", "bread".
static func shelf_unit(b: RoomBatch, pos: Vector3, yaw: float, size: Vector3, rows: int, rng: RandomNumberGenerator, palette: Array, kind := "mixed", rails := false, collide := true, frame := Color(0.28, 0.28, 0.3)) -> void:
	b.push(pos, yaw)
	var side := frame
	var panel := frame.lightened(0.15)
	b.box(Vector3(0.04, size.y, size.z), Vector3(-size.x / 2.0 + 0.02, size.y / 2.0, 0), side, 0.0, false)
	b.box(Vector3(0.04, size.y, size.z), Vector3(size.x / 2.0 - 0.02, size.y / 2.0, 0), side, 0.0, false)
	b.box(Vector3(size.x, size.y, 0.02), Vector3(0, size.y / 2.0, -size.z / 2.0 + 0.01), frame.darkened(0.45), 0.0, false)
	if collide:
		b.solid(size, Vector3(0, size.y / 2.0, 0))
	var gap := (size.y - 0.15) / float(rows)
	for r in rows:
		var y := 0.12 + gap * float(r)
		b.box(Vector3(size.x - 0.08, 0.025, size.z), Vector3(0, y, 0), panel)
		if rails:
			price_rail(b, Vector3(0, y + 0.0, size.z / 2.0 + 0.004), size.x - 0.1, rng)
		var x := -size.x / 2.0 + 0.1
		var avail_h := gap - 0.04
		while x < size.x / 2.0 - 0.1:
			var c: Color = pick(rng, palette)
			var t := kind
			if kind == "mixed":
				t = pick(rng, ["bottles", "packs", "cans", "packs", "jars"])
			var run := rng.randi_range(2, 4)
			for i in run:
				if x > size.x / 2.0 - 0.1:
					break
				var z := size.z * 0.15
				match t:
					"bottles":
						bottle(b, Vector3(x, y + 0.0125, z), minf(avail_h, rng.randf_range(0.2, 0.3)), c)
						x += 0.075
					"cans":
						can(b, Vector3(x, y + 0.0125, z), c)
						x += 0.075
					"jars":
						jar(b, Vector3(x, y + 0.0125, z), 0.04, minf(avail_h, 0.13), c)
						x += 0.1
					"bread":
						b.sphere(0.09, Vector3(x, y + 0.0125 + 0.06, z), Color(0.62, 0.42, 0.2).lerp(c, 0.3), Vector3(1.4, 0.8, 0.9), 0.0, 6, 3)
						x += 0.2
					_:
						var h := minf(avail_h, rng.randf_range(0.14, 0.26))
						pack(b, Vector3(x, y + 0.0125, z), Vector3(0.11, h, 0.07), c)
						x += 0.13
			x += 0.04
	# Oberkante
	b.box(Vector3(size.x, 0.03, size.z), Vector3(0, size.y - 0.015, 0), panel)
	b.pop()


## Kühlregal mit Glastür: Körper, leuchtende Scheibe mit Waren dahinter, Lichtleiste oben. Schauseite +Z.
static func fridge(b: RoomBatch, pos: Vector3, yaw: float, w: float, h: float, rng: RandomNumberGenerator, palette: Array, body := Color(0.86, 0.88, 0.9), rows := 4, tint := Color(0.7, 0.9, 1.0)) -> void:
	b.push(pos, yaw)
	var dp := 0.6
	b.box(Vector3(w, h, dp), Vector3(0, h / 2.0, 0), body, 0.0, false)
	b.solid(Vector3(w, h, dp), Vector3(0, h / 2.0, 0))
	# Innenraum hell, davor Glas
	b.box(Vector3(w - 0.1, h - 0.3, 0.02), Vector3(0, h / 2.0 - 0.02, dp / 2.0 + 0.005), tint, 0.55, false)
	var gap := (h - 0.45) / float(rows)
	for r in rows:
		var y := 0.18 + gap * float(r)
		b.box(Vector3(w - 0.12, 0.02, 0.05), Vector3(0, y, dp / 2.0 + 0.03), Color(0.7, 0.72, 0.75))
		var x := -w / 2.0 + 0.1
		while x < w / 2.0 - 0.08:
			var c: Color = pick(rng, palette)
			bottle(b, Vector3(x, y + 0.012, dp / 2.0 + 0.04), minf(gap - 0.03, 0.26), c)
			x += 0.085
	# Rahmen und Griff
	b.box(Vector3(w, 0.06, 0.04), Vector3(0, h - 0.17, dp / 2.0 + 0.02), body.darkened(0.15))
	b.box(Vector3(w, 0.06, 0.04), Vector3(0, 0.13, dp / 2.0 + 0.02), body.darkened(0.15))
	b.box(Vector3(0.04, h - 0.3, 0.04), Vector3(-w / 2.0 + 0.03, h / 2.0 - 0.02, dp / 2.0 + 0.02), body.darkened(0.15))
	b.box(Vector3(0.04, h - 0.3, 0.04), Vector3(w / 2.0 - 0.03, h / 2.0 - 0.02, dp / 2.0 + 0.02), body.darkened(0.15))
	b.box(Vector3(0.03, 0.5, 0.05), Vector3(w / 2.0 - 0.11, h / 2.0, dp / 2.0 + 0.06), Color(0.3, 0.3, 0.33))
	b.box(Vector3(w - 0.12, 0.1, 0.05), Vector3(0, h - 0.07, dp / 2.0 + 0.01), Color(0.95, 0.97, 1.0), 1.1)   # Leuchtleiste
	b.pop()


## Kühltruhe mit Glasdeckel (liegend), Waren sichtbar.
static func chest_freezer(b: RoomBatch, pos: Vector3, yaw: float, w: float, rng: RandomNumberGenerator, palette: Array) -> void:
	b.push(pos, yaw)
	b.box(Vector3(w, 0.8, 0.75), Vector3(0, 0.4, 0), Color(0.9, 0.91, 0.93), 0.0, false)
	b.solid(Vector3(w, 0.9, 0.75), Vector3(0, 0.45, 0))
	b.box(Vector3(w - 0.1, 0.03, 0.65), Vector3(0, 0.82, 0), Color(0.68, 0.88, 0.98), 0.5)
	for i in int(w / 0.18):
		var c: Color = pick(rng, palette)
		b.box(Vector3(0.15, 0.06, 0.2), Vector3(-w / 2.0 + 0.15 + float(i) * 0.18, 0.78, rng.randf_range(-0.12, 0.12)), c, 0.0, false)
	b.box(Vector3(w, 0.05, 0.06), Vector3(0, 0.84, 0.36), Color(0.75, 0.77, 0.8))
	b.box(Vector3(w, 0.05, 0.06), Vector3(0, 0.84, -0.36), Color(0.75, 0.77, 0.8))
	b.box(Vector3(0.05, 0.05, 0.7), Vector3(-w / 2.0 + 0.025, 0.84, 0), Color(0.75, 0.77, 0.8))
	b.box(Vector3(0.05, 0.05, 0.7), Vector3(w / 2.0 - 0.025, 0.84, 0), Color(0.75, 0.77, 0.8))
	b.pop()


## Kiste aus Brettern (Ursprung am Boden): zwei Bretter je Seite mit Fuge, vier Eckpfosten, innen dunkel.
static func crate_box(b: RoomBatch, size: Vector3, col: Color) -> void:
	b.box(size - Vector3(0.02, 0.012, 0.02), Vector3(0, size.y / 2.0 - 0.006, 0), col.darkened(0.55), 0.0, false)
	for k in 2:
		var y := size.y * (0.24 + k * 0.51)
		var tone := col if k == 1 else col.darkened(0.08)
		for s: float in [-1.0, 1.0]:
			b.box(Vector3(size.x, size.y * 0.43, 0.01), Vector3(0, y, s * (size.z / 2.0 - 0.005)), tone, 0.0, false)
			b.box(Vector3(0.01, size.y * 0.43, size.z - 0.02), Vector3(s * (size.x / 2.0 - 0.005), y, 0), tone.darkened(0.06), 0.0, false)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.box(Vector3(0.024, size.y + 0.006, 0.024), Vector3(sx * (size.x / 2.0 - 0.022), size.y / 2.0, sz * (size.z / 2.0 - 0.022)), col.darkened(0.18), 0.0, false)


static func crate(b: RoomBatch, pos: Vector3, yaw: float, col: Color, size := Vector3(0.5, 0.25, 0.36)) -> void:
	b.push(pos, yaw)
	crate_box(b, size, col)
	b.box(Vector3(size.x * 0.9, 0.03, size.z * 0.9), Vector3(0, size.y - 0.03, 0), col.darkened(0.45))   # dunkle Öffnung
	b.pop()


## Kiste mit Gemüse oder Obst: Holzkiste, Früchte als kleine Kugeln.
static func produce(b: RoomBatch, pos: Vector3, yaw: float, fruit: Color, rng: RandomNumberGenerator, size := Vector3(0.55, 0.24, 0.4), tall := false) -> void:
	b.push(pos, yaw)
	crate_box(b, size, Color(0.55, 0.4, 0.22))
	b.box(Vector3(size.x - 0.06, 0.02, size.z - 0.06), Vector3(0, size.y + 0.003, 0), fruit.darkened(0.3))
	var nx := int(size.x / 0.1)
	var nz := int(size.z / 0.1)
	for ix in nx:
		for iz in nz:
			var p := Vector3(-size.x / 2.0 + 0.07 + float(ix) * 0.1, size.y + 0.04 + rng.randf() * 0.02, -size.z / 2.0 + 0.07 + float(iz) * 0.1)
			b.sphere(0.05, p, fruit.lerp(Color(1, 1, 1), rng.randf() * 0.12), Vector3(1, 0.9 if not tall else 1.4, 1), 0.0, 9, 5)
	b.pop()


static func barrel(b: RoomBatch, pos: Vector3, r: float, h: float, col: Color) -> void:
	var bulge: Array[Vector2] = []
	for k in 9:
		var t := k / 8.0
		bulge.append(Vector2(r * (0.88 + 0.12 * sin(PI * t)), h * t))
	b.lathe(bulge, pos, col, 0.0, 20)
	for t: float in [0.1, 0.3, 0.7, 0.9]:
		var q := r * (0.885 + 0.12 * sin(PI * t))
		b.lathe([Vector2(q, h * t - 0.018), Vector2(q, h * t + 0.018)], pos, Color(0.42, 0.42, 0.44), 0.0, 20, false)
	b.solid_cyl(r, h, pos + Vector3(0, h / 2.0, 0))


static func trash_bin(b: RoomBatch, pos: Vector3) -> void:
	b.lathe([Vector2(0.165, 0.0), Vector2(0.17, 0.02), Vector2(0.2, 0.66), Vector2(0.208, 0.67), Vector2(0.208, 0.7)], pos, Color(0.2, 0.22, 0.24), 0.0, 18, false)
	b.lathe([Vector2(0.212, 0.695), Vector2(0.212, 0.725), Vector2(0.17, 0.765), Vector2(0.0, 0.775)], pos, Color(0.3, 0.32, 0.35), 0.0, 18, false)
	b.box(Vector3(0.18, 0.05, 0.012), pos + Vector3(0, 0.6, 0.195), Color(0.08, 0.08, 0.09))
	b.solid_cyl(0.2, 0.75, pos + Vector3(0, 0.375, 0))


## Pendelleuchte: Kabel, Schirm, leuchtende Unterseite. Das Licht kommt von RoomKit.lamp (der Aufrufer).
static func pendant(b: RoomBatch, pos: Vector3, ceiling_y: float, shade: Color, r := 0.2, glow := 1.3, bulb := Color(1.0, 0.85, 0.6)) -> void:
	b.box(Vector3(0.012, ceiling_y - pos.y, 0.012), Vector3(pos.x, (ceiling_y + pos.y) / 2.0, pos.z), Color(0.1, 0.1, 0.1), 0.0, false)
	b.lathe([Vector2(r, 0.0), Vector2(r * 0.97, 0.03), Vector2(r * 0.8, 0.09), Vector2(r * 0.5, 0.14), Vector2(r * 0.22, 0.165), Vector2(r * 0.2, 0.2), Vector2(0.0, 0.205)], pos, shade, 0.0, 20, false)
	b.cyl(r * 0.94, r * 0.94, 0.012, pos + Vector3(0, 0.004, 0), bulb, glow, 16)


## Leuchtstoffleuchte an der Decke.
static func ceiling_light(b: RoomBatch, pos: Vector3, color: Color, length := 0.9) -> void:
	b.box(Vector3(length, 0.05, 0.3), pos, Color(0.85, 0.85, 0.85))
	b.box(Vector3(length - 0.1, 0.02, 0.22), pos + Vector3(0, -0.03, 0), color, 1.6, false)


## Tafel an der Wand (Schultafel oder Preistafel), Schrift kommt als Label3D vom Aufrufer.
static func board(b: RoomBatch, pos: Vector3, yaw: float, size: Vector2, face: Color, frame: Color) -> void:
	b.push(pos, yaw)
	b.box(Vector3(size.x, size.y, 0.05), Vector3.ZERO, frame, 0.0, false)
	b.box(Vector3(size.x - 0.1, size.y - 0.1, 0.02), Vector3(0, 0, 0.02), face, 0.0, false)
	b.pop()


## Spielautomat o. ä.: hoher Kasten mit leuchtendem Bildschirm, Tasten und Farbstreifen.
static func arcade(b: RoomBatch, pos: Vector3, yaw: float, body: Color, screen: Color) -> void:
	b.push(pos, yaw)
	b.box(Vector3(0.75, 1.75, 0.6), Vector3(0, 0.875, 0), body, 0.0, false)
	b.solid(Vector3(0.75, 1.75, 0.6), Vector3(0, 0.875, 0))
	b.box(Vector3(0.6, 0.5, 0.04), Vector3(0, 1.35, 0.31), screen, 1.5)
	b.box(Vector3(0.6, 0.04, 0.04), Vector3(0, 1.62, 0.31), body.lightened(0.2))
	b.box(Vector3(0.6, 0.04, 0.04), Vector3(0, 1.08, 0.31), body.lightened(0.2))
	b.box(Vector3(0.7, 0.12, 0.3), Vector3(0, 0.95, 0.3), body.darkened(0.3))              # Pult
	for i in 4:
		b.box(Vector3(0.07, 0.03, 0.07), Vector3(-0.2 + i * 0.13, 1.02, 0.33), [Color(0.9, 0.2, 0.2), Color(0.95, 0.8, 0.2), Color(0.2, 0.75, 0.35), Color(0.25, 0.5, 0.9)][i], 0.6)
	b.box(Vector3(0.6, 0.25, 0.03), Vector3(0, 1.69, 0.29), Color(0.95, 0.7, 0.2), 1.0)     # Leuchtschild oben
	for i in 3:
		b.box(Vector3(0.6, 0.05, 0.02), Vector3(0, 0.5 + i * 0.12, 0.31), [Color(0.9, 0.3, 0.3), Color(0.95, 0.8, 0.25), Color(0.3, 0.6, 0.9)][i], 0.3)
	b.pop()


# --- Schilder ---

## Namensschild über der Theke: Tafel in der Farbe der Art, Schrift als Label3D.
static func title_sign(root: Node3D, b: RoomBatch, title: String, pos: Vector3, accent: Color, width := 3.0, yaw := 0.0) -> void:
	b.push(pos, yaw)
	b.box(Vector3(width, 0.5, 0.06), Vector3.ZERO, accent.darkened(0.45), 0.0, false)
	b.box(Vector3(width - 0.1, 0.04, 0.02), Vector3(0, 0.2, 0.035), accent.lightened(0.2), 0.3, false)
	b.box(Vector3(width - 0.1, 0.04, 0.02), Vector3(0, -0.2, 0.035), accent.lightened(0.2), 0.3, false)
	b.pop()
	var long := ThemeDB.fallback_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x      # lange Namen kleiner, sonst ragen sie über das Schild
	RoomKit.text(root, title, pos + Vector3(sin(yaw) * 0.04, 0, cos(yaw) * 0.04), yaw, minf(0.0065, (width - 0.2) / maxf(long, 1.0)), Color(0.97, 0.93, 0.82), 54)


## Tafel mit Preisen (Schrift als Label3D).
static func menu_board(root: Node3D, b: RoomBatch, pos: Vector3, lines: Array, yaw := 0.0, size := Vector2(1.6, 1.0), face := Color(0.1, 0.12, 0.1), frame := Color(0.5, 0.35, 0.2), ink := Color(0.92, 0.92, 0.85)) -> void:
	board(b, pos, yaw, size, face, frame)
	var all := "\n".join(lines)
	var need := ThemeDB.fallback_font.get_multiline_string_size(all, HORIZONTAL_ALIGNMENT_LEFT, -1, 40)      # zu viel Text: kleiner, nicht über den Rand
	var pixel := minf(0.0042, minf((size.x - 0.2) / maxf(need.x, 1.0), (size.y - 0.14) / maxf(need.y, 1.0)))
	RoomKit.text(root, all, pos + Vector3(sin(yaw) * 0.04, 0, cos(yaw) * 0.04), yaw, pixel, ink, 40)
