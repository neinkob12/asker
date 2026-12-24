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


# --- Sitzen und Tische ---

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


# --- Theke ---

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


# --- Schilder ---

