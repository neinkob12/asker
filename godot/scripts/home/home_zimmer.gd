class_name HomeZimmer
extends RefCounted
## Einrichtung des Zimmers in den Maßen der Wohnung (HomeBalance.FLAT): Schrankwand, Bett, Schreibtisch, Dinge am Fenster in der Schräge.
## Modelle: tools/home_zimmer.py -> assets/home/zimmer.glb (docs/wohnung.md). `m` stellt Modelle auf (ShopModels), `b` sammelt nur noch Körper.

const B := preload("res://scripts/home/home_balance.gd")
const Y := HomeBalance.FLOOR_Y
const WHITE := Color(0.91, 0.91, 0.89)
const BLACK := Color(0.07, 0.07, 0.075)
const CHROME := Color(0.72, 0.73, 0.75)
const BEECH := Color(0.66, 0.5, 0.34)


static func fill(m: ShopModels, b: RoomBatch) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 56108
	_wardrobe(b, rng)
	_bed(b)
	_desk(b, rng)
	_clothes(b, rng)
	# Waffenkiste: alte Metallkiste
	b.push(Vector3(20.24, Y, 0.2), PI * 0.5)
	b.box(Vector3(0.78, 0.34, 0.4), Vector3(0, 0.17, 0), Color(0.2, 0.25, 0.18))
	b.box(Vector3(0.8, 0.07, 0.42), Vector3(0, 0.375, 0), Color(0.24, 0.3, 0.21))
	for x: float in [-0.25, 0.25]:
		b.box(Vector3(0.05, 0.09, 0.02), Vector3(x, 0.32, 0.215), Color(0.6, 0.6, 0.62))
	b.box(Vector3(0.18, 0.03, 0.03), Vector3(0, 0.22, 0.215), Color(0.12, 0.12, 0.13))
	b.pop()
	# Fenster in der Schräge: helle Vorhänge zur Seite gezogen, Heizkörper, Krempel auf der Bank
	HomeBuilder.slant_push(b)
	var mid := B.SLANT_LEN * 0.5
	b.rod(Vector3(mid - 0.92, 3.1, -0.08), Vector3(mid + 0.92, 3.1, -0.08), 0.012, 0.012, Color(0.2, 0.2, 0.21), 6)
	for side: float in [-1.0, 1.0]:
		for i in 6:
			b.cyl(0.038, 0.032, 2.86, Vector3(mid + side * (0.87 - i * 0.062), 0.24, -0.08 - 0.022 * (i % 2)), Color(0.86, 0.85, 0.81).darkened(0.07 * (i % 2)), 0.0, 6)
	for i in 11:
		b.box(Vector3(0.055, 0.56, 0.07), Vector3(mid - 0.4 + i * 0.08, Y + 0.42, -0.07), Color(0.9, 0.9, 0.87))
	b.box(Vector3(0.2, 0.07, 0.14), Vector3(mid - 0.25, 1.05, 0.03), Color(0.75, 0.16, 0.14))
	b.box(Vector3(0.24, 0.012, 0.17), Vector3(mid - 0.02, 1.018, 0.02), Color(0.9, 0.89, 0.85))
	b.box(Vector3(0.13, 0.3, 0.13), Vector3(mid + 0.36, 1.16, 0.04), BLACK)
	b.pop()
	# Brett an der Wand hinter dem Schreibtisch: kleine Bilderrahmen und Kram
	b.box(Vector3(0.2, 0.028, 1.75), Vector3(20.1, 1.42, 0.95), WHITE.darkened(0.05))
	for z: float in [0.25, 1.65]:
		b.box(Vector3(0.16, 0.12, 0.02), Vector3(20.08, 1.35, z), CHROME)
	for i in 7:
		var hoch := rng.randf_range(0.12, 0.2)
		b.push(Vector3(20.08, 1.434 + hoch * 0.5, 0.2 + i * 0.17), PI * 0.5 + rng.randf_range(-0.15, 0.15), -0.1)
		b.box(Vector3(0.12, hoch, 0.014), Vector3.ZERO, BLACK if i % 3 else BEECH)
		b.box(Vector3(0.09, hoch - 0.03, 0.004), Vector3(0, 0, 0.008), Color(0.72, 0.7, 0.64))
		b.pop()
	for i in 4:
		b.cyl(0.03, 0.027, 0.1 + 0.03 * (i % 2), Vector3(20.1, 1.434, 1.42 + i * 0.09), [Color(0.7, 0.2, 0.2), WHITE, Color(0.25, 0.4, 0.55), Color(0.8, 0.65, 0.2)][i], 0.0, 10)
	# Rucksack und Tasche an der Wand, Teppichläufer fehlt: rotbraune Dielen bis an die Wand
	b.push(Vector3(24.86, Y, -0.1), -0.5)
	b.box(Vector3(0.17, 0.4, 0.3), Vector3(0, 0.21, 0), Color(0.09, 0.09, 0.1))
	b.sphere(0.15, Vector3(0, 0.41, 0), Color(0.09, 0.09, 0.1), Vector3(0.57, 0.5, 1.0), 0.0, 14, 7)
	b.box(Vector3(0.07, 0.22, 0.24), Vector3(-0.11, 0.15, 0), Color(0.12, 0.12, 0.13))
	b.box(Vector3(0.006, 0.012, 0.22), Vector3(-0.147, 0.23, 0), Color(0.4, 0.4, 0.42))
	b.rod(Vector3(0.0, 0.5, -0.06), Vector3(0.0, 0.5, 0.06), 0.012, 0.012, Color(0.2, 0.2, 0.2), 6)
	b.pop()
	# Korblampe: Geflecht aus Ringen und schrägen Halmen
	var c := Vector3(22.75, B.FLAT_H, -0.2)
	b.rod(c, c + Vector3(0, -0.55, 0), 0.006, 0.006, Color(0.1, 0.09, 0.08), 5)
	b.cyl(0.03, 0.045, 0.06, c + Vector3(0, -0.6, 0), BEECH.darkened(0.3), 0.0, 10)
	_switch(b, Vector3(21.85, 1.3, B.ROOM_Z1 - 0.008), PI)


## Weiße Schrankwand: links Spiegel über einer Kommode, drei Türen, die letzte offen; obenauf Fernseher, Säge und Koffer.
static func _wardrobe(b: RoomBatch, rng: RandomNumberGenerator) -> void:
	# Kommode mit drei Schubladen, darauf Kleinkram, dahinter der hohe Spiegel
	b.push(Vector3(21.76, Y, -2.39))
	b.box(Vector3(0.52, 0.66, 0.38), Vector3(0, 0.33, 0), WHITE)
	for i in 4:
		b.box(Vector3(0.49, 0.145, 0.012), Vector3(0, 0.1 + i * 0.158, 0.194), WHITE.lightened(0.25))
	for i in 7:
		var h := rng.randf_range(0.05, 0.16)
		b.cyl(0.022, 0.018, h, Vector3(-0.2 + i * 0.065, 0.66, rng.randf_range(-0.02, 0.12)), [BLACK, Color(0.7, 0.2, 0.25), Color(0.85, 0.8, 0.6), Color(0.3, 0.45, 0.6)][i % 4], 0.0, 8)
	b.push(Vector3(0, 1.32, -0.13), 0.0, -0.06)
	b.box(Vector3(0.46, 1.24, 0.022), Vector3.ZERO, BLACK)
	b.box(Vector3(0.4, 1.18, 0.004), Vector3(0, 0, 0.0125), Color(0.5, 0.53, 0.55), 0.18)
	b.box(Vector3(0.1, 1.1, 0.002), Vector3(0.06, 0, 0.016), Color(0.66, 0.68, 0.69), 0.2)
	b.pop()
	b.solid(Vector3(0.52, 0.7, 0.38), Vector3(0, 0.35, 0))
	b.pop()
	# Schrank: Korpus, zwei breite Türen zu, die schmale rechts offen
	b.push(Vector3(23.27, Y, -2.32))
	var h := 2.08
	b.box(Vector3(1.9, h, 0.53), Vector3(-0.23, h * 0.5, -0.01), WHITE)
	b.box(Vector3(0.44, h, 0.02), Vector3(0.95, h * 0.5, -0.265), WHITE.darkened(0.25))
	b.box(Vector3(0.02, h, 0.53), Vector3(1.17, h * 0.5, -0.01), WHITE)
	for y: float in [0.05, 0.42, 1.0, h - 0.01]:
		b.box(Vector3(0.44, 0.022, 0.5), Vector3(0.95, y, -0.01), WHITE.darkened(0.05))
	for i in 2:
		b.box(Vector3(0.93, h - 0.03, 0.018), Vector3(-0.7 + i * 0.945, h * 0.5, 0.266), WHITE.lightened(0.2))
		b.box(Vector3(0.012, 0.14, 0.02), Vector3(-0.29 + i * 0.13 if i == 0 else -0.16, 1.05, 0.285), CHROME)
	b.push(Vector3(1.17, 0, 0.26), -1.75)          # offene Tür
	b.box(Vector3(0.42, h - 0.03, 0.018), Vector3(-0.21, h * 0.5, 0), WHITE.lightened(0.2))
	b.pop()
	b.rod(Vector3(0.74, 1.93, 0), Vector3(1.16, 1.93, 0), 0.012, 0.012, CHROME, 6)
	var cl := [BLACK, Color(0.86, 0.86, 0.84), Color(0.12, 0.12, 0.13), Color(0.22, 0.25, 0.3), BLACK, Color(0.5, 0.1, 0.12)]
	for i in 6:
		b.box(Vector3(0.05, 0.72 + 0.05 * (i % 2), 0.4), Vector3(0.79 + i * 0.066, 1.5, 0.02), cl[i])
	for i in 5:
		b.box(Vector3(0.34, 0.05, 0.34), Vector3(0.95, 0.46 + i * 0.055, 0.02), [Color(0.2, 0.2, 0.22), Color(0.75, 0.6, 0.15), BLACK, Color(0.6, 0.6, 0.62), Color(0.15, 0.2, 0.35)][i])
	b.box(Vector3(0.36, 0.26, 0.36), Vector3(0.95, 0.2, 0.02), Color(0.1, 0.1, 0.11))       # Tasche, dahinter das Versteck
	# obenauf: Fernseher, Kappsäge, Werkzeugkoffer
	b.push(Vector3(-0.42, h, 0.02), 0.12)
	b.box(Vector3(0.24, 0.02, 0.18), Vector3(0, 0.01, 0), BLACK)
	b.box(Vector3(0.05, 0.08, 0.04), Vector3(0, 0.05, 0), BLACK)
	b.box(Vector3(0.82, 0.49, 0.045), Vector3(0, 0.33, 0), BLACK)
	b.box(Vector3(0.78, 0.45, 0.004), Vector3(0, 0.33, 0.024), Color(0.03, 0.035, 0.045))
	b.pop()
	b.push(Vector3(0.62, h, 0.0), -0.3)
	var gelb := Color(0.88, 0.66, 0.08)
	b.box(Vector3(0.4, 0.05, 0.26), Vector3(0, 0.03, 0), Color(0.55, 0.56, 0.58))
	b.push(Vector3(0.02, 0.24, 0.0), 0.0, 0.0)
	b.sphere(0.13, Vector3(0, 0.0, 0.06), gelb, Vector3(1.05, 1.0, 0.45), 0.0, 14, 8)
	b.sphere(0.105, Vector3(0.0, -0.06, 0.1), Color(0.7, 0.71, 0.72), Vector3(1.0, 1.0, 0.08), 0.0, 16, 6)
	b.box(Vector3(0.12, 0.1, 0.2), Vector3(0.02, 0.05, -0.06), BLACK)
	b.rod(Vector3(-0.02, 0.13, -0.02), Vector3(-0.2, 0.16, 0.0), 0.02, 0.02, BLACK, 8)
	b.rod(Vector3(-0.2, 0.16, 0.0), Vector3(-0.16, 0.03, 0.0), 0.018, 0.018, gelb.darkened(0.2), 8)
	b.pop()
	b.pop()
	b.box(Vector3(0.34, 0.2, 0.3), Vector3(1.0, h + 0.1, -0.05), Color(0.13, 0.14, 0.15))
	b.box(Vector3(0.3, 0.03, 0.05), Vector3(1.0, h + 0.215, -0.05), gelb)
	b.pop()
	# Klappstühle, zusammengelegt am Schrank: weiß und schwarz, Beine aus Rohr
	for e: Array in [[23.0, WHITE.lightened(0.2)], [23.33, BLACK]]:
		b.push(Vector3(e[0], Y, -1.93), 0.04, -0.12)
		b.box(Vector3(0.42, 0.46, 0.022), Vector3(0, 0.62, 0.02), e[1])
		b.box(Vector3(0.42, 0.24, 0.02), Vector3(0, 0.88, -0.02), e[1])
		for x: float in [-0.2, 0.2]:
			b.rod(Vector3(x, 0.02, 0.03), Vector3(x, 0.98, -0.02), 0.011, 0.011, CHROME, 6)
			b.rod(Vector3(x * 0.88, 0.02, -0.04), Vector3(x * 0.88, 0.62, 0.0), 0.011, 0.011, CHROME, 6)
		b.rod(Vector3(-0.2, 0.02, 0.03), Vector3(0.2, 0.02, 0.03), 0.011, 0.011, CHROME, 6)
		b.rod(Vector3(-0.176, 0.02, -0.04), Vector3(0.176, 0.02, -0.04), 0.011, 0.011, CHROME, 6)
		b.pop()
	# Tritthocker aus weißem Holz in der Ecke neben der Küchentür
	b.push(Vector3(24.8, Y, -2.34), 0.0)
	for s: float in [-0.18, 0.18]:
		b.rod(Vector3(s, 0.0, 0.2), Vector3(s * 0.85, 0.48, -0.08), 0.018, 0.018, WHITE, 6)
		b.rod(Vector3(s, 0.0, -0.18), Vector3(s * 0.85, 0.48, -0.1), 0.018, 0.018, WHITE, 6)
	b.box(Vector3(0.4, 0.028, 0.23), Vector3(0, 0.49, -0.09), WHITE)
	b.box(Vector3(0.14, 0.004, 0.035), Vector3(0, 0.505, -0.09), WHITE.darkened(0.6))
	b.box(Vector3(0.4, 0.026, 0.2), Vector3(0, 0.25, 0.1), WHITE)
	b.solid(Vector3(0.38, 0.5, 0.36), Vector3(0, 0.25, -0.02))
	b.pop()


## Bett in der Ecke hinter dem Schreibtisch, neben dem Schrank: weißer Rahmen, rosa Decke mit bunten Streifen.
static func _bed(b: RoomBatch) -> void:
	b.push(Vector3(20.75, Y, -1.53), PI * 0.5)
	for x: float in [-1.02, 1.02]:
		var hh := 0.95 if x > 0.0 else 0.5
		b.box(Vector3(0.045, 0.1, 1.46), Vector3(x, hh, 0), WHITE)
		b.box(Vector3(0.03, hh - 0.35, 1.36), Vector3(x, 0.2 + (hh - 0.3) * 0.5, 0), WHITE.darkened(0.04))
		for z: float in [-0.7, 0.7]:
			b.box(Vector3(0.05, hh, 0.05), Vector3(x, hh * 0.5, z), WHITE)
	for z: float in [-0.715, 0.715]:
		b.box(Vector3(2.0, 0.17, 0.03), Vector3(0, 0.27, z), WHITE)
	b.box(Vector3(1.98, 0.2, 1.38), Vector3(0, 0.38, 0), Color(0.9, 0.89, 0.86))
	for e: Array in [[0.34, Color(0.92, 0.9, 0.88)], [-0.34, Color(0.8, 0.45, 0.55)]]:
		b.sphere(0.34, Vector3(0.7, 0.55, e[0]), e[1], Vector3(0.68, 0.3, 0.95), 0.0, 14, 8)
	# Decke: weich gewölbt, Wulst am Umschlag, hängt vorn über
	var pink := Color(0.82, 0.42, 0.53)
	b.box(Vector3(1.32, 0.09, 1.5), Vector3(-0.32, 0.52, 0), pink)
	b.box(Vector3(1.3, 0.3, 0.05), Vector3(-0.32, 0.4, 0.75), pink.darkened(0.06))
	for i in 6:
		b.box(Vector3(0.07, 0.006, 1.51), Vector3(-0.85 + i * 0.2, 0.568, 0), [Color(0.94, 0.78, 0.3), Color(0.35, 0.6, 0.62), Color(0.95, 0.9, 0.88)][i % 3])
		b.box(Vector3(0.07, 0.29, 0.006), Vector3(-0.85 + i * 0.2, 0.4, 0.778), [Color(0.94, 0.78, 0.3), Color(0.35, 0.6, 0.62), Color(0.95, 0.9, 0.88)][i % 3])
	b.push(Vector3(0.3, 0.57, 0), 0.08)
	b.sphere(0.5, Vector3.ZERO, pink.lightened(0.25), Vector3(0.28, 0.16, 1.45), 0.0, 14, 8)
	b.pop()
	b.push(Vector3(-0.35, 0.57, 0.1), 0.6)
	b.sphere(0.4, Vector3.ZERO, pink.darkened(0.04), Vector3(1.1, 0.12, 0.35), 0.0, 14, 6)
	b.pop()
	b.pop()


## Schreibtisch rechts neben der Wohnungstür (von innen gesehen): großer Bildschirm ins Zimmer, bunte Tastatur und Maus, Rechner mit grünen Lichtern.
static func _desk(b: RoomBatch, rng: RandomNumberGenerator) -> void:
	b.push(Vector3(20.87, Y, 1.66), -PI * 0.5)
	b.box(Vector3(0.66, 0.03, 1.6), Vector3(0, 0.74, 0), Color(0.13, 0.12, 0.12))
	for z: float in [-0.74, 0.74]:
		for x: float in [-0.28, 0.28]:
			b.box(Vector3(0.045, 0.72, 0.045), Vector3(x, 0.36, z), BLACK)
		b.box(Vector3(0.56, 0.045, 0.03), Vector3(0, 0.7, z), BLACK)
	b.box(Vector3(0.5, 0.004, 0.95), Vector3(-0.06, 0.757, 0.0), Color(0.05, 0.05, 0.06))
	b.box(Vector3(0.2, 0.014, 0.26), Vector3(0.18, 0.762, 0), Color(0.3, 0.3, 0.31))
	b.rod(Vector3(0.24, 0.76, 0), Vector3(0.22, 1.12, 0), 0.02, 0.02, Color(0.3, 0.3, 0.31), 8)
	b.box(Vector3(0.035, 0.47, 0.82), Vector3(0.18, 1.18, 0), BLACK)
	b.box(Vector3(0.004, 0.43, 0.78), Vector3(0.1605, 1.185, 0), Color(0.82, 0.84, 0.88), 1.25)
	b.box(Vector3(0.004, 0.43, 0.14), Vector3(0.159, 1.185, 0.32), Color(0.2, 0.23, 0.3), 1.0)
	b.box(Vector3(0.004, 0.035, 0.78), Vector3(0.158, 1.38, 0), Color(0.3, 0.34, 0.45), 1.1)
	for i in 12:
		b.box(Vector3(0.004, 0.012, rng.randf_range(0.15, 0.42)), Vector3(0.158, 1.33 - i * 0.027, -0.08), Color(0.45, 0.47, 0.52), 0.8)
	# Tastatur: jede Reihe in Regenbogenfarben
	b.box(Vector3(0.14, 0.022, 0.43), Vector3(-0.17, 0.77, 0.05), BLACK)
	for r in 4:
		for k in 14:
			b.box(Vector3(0.022, 0.01, 0.023), Vector3(-0.217 + r * 0.031, 0.785, -0.143 + k * 0.0297), Color.from_hsv(fposmod(k / 14.0 + r * 0.05, 1.0), 0.7, 0.9), 1.3)
	b.sphere(0.036, Vector3(-0.17, 0.775, -0.27), BLACK, Vector3(1.6, 0.75, 1.0), 0.0, 10, 6)
	b.box(Vector3(0.05, 0.006, 0.008), Vector3(-0.17, 0.8, -0.27), Color(0.95, 0.2, 0.85), 1.8)
	# Rechner auf dem Boden, grüne Lichter hinter Glas
	b.box(Vector3(0.44, 0.46, 0.21), Vector3(0.05, 0.25, 0.56), BLACK)
	for i in 3:
		b.cyl(0.055, 0.055, 0.004, Vector3(0, 0, 0), BLACK, 0.0, 4)
		b.push(Vector3(-0.173, 0.12 + i * 0.13, 0.56), 0.0)
		for k in 10:
			var a := TAU * k / 10.0
			b.box(Vector3(0.004, 0.018, 0.018), Vector3(0, sin(a) * 0.05, cos(a) * 0.05), Color(0.2, 0.95, 0.35), 2.0)
		b.pop()
	for z: float in [-0.62, 0.62]:
		b.box(Vector3(0.12, 0.2, 0.11), Vector3(0.18, 0.86, z), Color(0.1, 0.1, 0.11))
		b.push(Vector3(0.118, 0.84, z), PI * 0.5)
		b.box(Vector3(0.06, 0.06, 0.004), Vector3.ZERO, Color(0.28, 0.28, 0.3))
		b.pop()
	b.box(Vector3(0.21, 0.01, 0.3), Vector3(-0.15, 0.76, 0.56), Color(0.9, 0.89, 0.85))
	b.rod(Vector3(0.3, 0.5, -0.5), Vector3(0.3, 0.02, -0.3), 0.006, 0.006, BLACK, 5)
	b.pop()
	_office_chair(b, Vector3(20.97, Y, 0.9), 0.3)


## Drehstuhl; bei `yaw` 0 schaut man nach +z.
static func _office_chair(b: RoomBatch, at: Vector3, yaw: float, head := false) -> void:
	b.push(at, yaw)
	for i in 5:
		b.push(Vector3.ZERO, TAU * i / 5.0)
		b.rod(Vector3(0, 0.1, 0.03), Vector3(0, 0.065, 0.29), 0.022, 0.015, Color(0.12, 0.12, 0.13), 6)
		b.sphere(0.03, Vector3(0, 0.03, 0.29), Color(0.05, 0.05, 0.05), Vector3(0.8, 1, 1), 0.0, 8, 5)
		b.pop()
	b.cyl(0.028, 0.028, 0.36, Vector3(0, 0.08, 0), Color(0.3, 0.3, 0.32), 0.0, 10)
	b.sphere(0.27, Vector3(0, 0.47, 0), Color(0.1, 0.1, 0.11), Vector3(0.92, 0.2, 0.92), 0.0, 14, 8)
	b.box(Vector3(0.42, 0.06, 0.42), Vector3(0, 0.46, 0), Color(0.1, 0.1, 0.11))
	b.rod(Vector3(0, 0.42, -0.18), Vector3(0, 0.62, -0.27), 0.022, 0.022, BLACK, 6)
	b.push(Vector3(0, 0.84, -0.27), 0.0, 0.12)
	b.box(Vector3(0.44, 0.56, 0.055), Vector3.ZERO, Color(0.11, 0.11, 0.12))
	b.box(Vector3(0.34, 0.46, 0.065), Vector3.ZERO, Color(0.14, 0.14, 0.15))
	if head:
		b.rod(Vector3(0, 0.26, -0.01), Vector3(0, 0.38, 0.0), 0.012, 0.012, CHROME.darkened(0.4), 6)
		b.box(Vector3(0.28, 0.13, 0.06), Vector3(0, 0.38, 0.02), Color(0.11, 0.11, 0.12))
	b.pop()
	for s: float in [-1.0, 1.0]:
		b.rod(Vector3(s * 0.22, 0.46, -0.02), Vector3(s * 0.27, 0.68, -0.02), 0.014, 0.014, BLACK, 6)
		b.box(Vector3(0.06, 0.03, 0.26), Vector3(s * 0.27, 0.69, 0.02), Color(0.09, 0.09, 0.1))
	b.solid(Vector3(0.46, 0.95, 0.46), Vector3(0, 0.475, 0))
	b.pop()


static func _clothes(b: RoomBatch, rng: RandomNumberGenerator) -> void:
	var cl := [BLACK, Color(0.86, 0.85, 0.83), Color(0.65, 0.12, 0.13), Color(0.13, 0.2, 0.42), Color(0.3, 0.31, 0.33), Color(0.85, 0.84, 0.82)]
	for i in 15:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.3) * (1.0 - i * 0.03)
		b.push(Vector3(21.95 + cos(a) * r, Y + 0.04 + i * 0.015, -1.3 + sin(a) * r), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))
		b.sphere(0.2, Vector3.ZERO, cl[i % 6].lightened(rng.randf_range(0.0, 0.08)), Vector3(rng.randf_range(0.7, 1.1), 0.22, rng.randf_range(0.5, 0.8)), 0.0, 10, 5)
		b.pop()
	for e: Array in [[Vector3(21.7, Y + 0.03, 0.35), 0.4, 1], [Vector3(21.62, Y + 0.05, 0.42), 1.3, 2], [Vector3(24.2, Y + 0.025, 0.5), 2.0, 0]]:
		b.push(e[0], e[1])
		b.sphere(0.2, Vector3.ZERO, cl[e[2]], Vector3(0.95, 0.14, 0.7), 0.0, 10, 5)
		b.sphere(0.13, Vector3(0.17, 0, 0.06), cl[e[2]], Vector3(1.0, 0.2, 0.7), 0.0, 8, 5)
		b.pop()
	for i in 2:            # Turnschuhe an der Wohnungstür
		b.push(Vector3(23.38 + i * 0.13, Y, 1.8), 0.0)
		b.box(Vector3(0.09, 0.03, 0.28), Vector3(0, 0.015, 0), Color(0.93, 0.93, 0.92))
		b.sphere(0.07, Vector3(0, 0.05, 0.05), Color(0.88, 0.88, 0.87), Vector3(0.62, 0.55, 1.4), 0.0, 10, 6)
		b.sphere(0.06, Vector3(0, 0.07, -0.07), Color(0.2, 0.2, 0.22), Vector3(0.66, 0.75, 1.0), 0.0, 10, 6)
		b.pop()


static func _switch(b: RoomBatch, pos: Vector3, yaw: float) -> void:
	b.push(pos, yaw)
	b.box(Vector3(0.085, 0.085, 0.012), Vector3.ZERO, Color(0.93, 0.92, 0.88))
	b.push(Vector3(0, 0, 0.008), 0.0, 0.12)
	b.box(Vector3(0.05, 0.055, 0.01), Vector3.ZERO, Color(0.98, 0.97, 0.94))
	b.pop()
	b.pop()


## Leuchte des Raums; `on`: leuchtet selbst.
static func lamp(m: ShopModels, b: RoomBatch, on: bool) -> void:
	# Geflecht: Ringe entlang einer Glocke, dazwischen Halme; innen die Birne
	var c := Vector3(22.75, B.FLAT_H - 0.6, -0.2)
	var straw := Color(0.85, 0.62, 0.36)
	var prof := [[0.0, 0.06], [-0.05, 0.1], [-0.12, 0.13], [-0.2, 0.155], [-0.28, 0.175], [-0.36, 0.19], [-0.43, 0.19]]
	for i in prof.size():
		for k in 18:
			var a0 := TAU * k / 18.0
			var a1 := TAU * (k + 1) / 18.0
			var r: float = prof[i][1]
			var p0 := c + Vector3(cos(a0) * r, prof[i][0], sin(a0) * r)
			b.rod(p0, c + Vector3(cos(a1) * r, prof[i][0], sin(a1) * r), 0.007, 0.007, straw, 4)
			if i > 0:
				var r2: float = prof[i - 1][1]
				for da: float in [-0.5, 0.5]:
					var a2 := a0 + TAU / 18.0 * da
					b.rod(p0, c + Vector3(cos(a2) * r2, prof[i - 1][0], sin(a2) * r2), 0.0045, 0.0045, straw.darkened(0.08), 3)
	b.sphere(0.055, c + Vector3(0, -0.24, 0), Color(1.0, 0.86, 0.6), Vector3(1, 1.15, 1), 3.0 if on else 0.0, 12, 8)
