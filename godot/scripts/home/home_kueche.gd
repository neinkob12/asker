class_name HomeKueche
extends RefCounted
## Einrichtung der Küche.
## Modelle: tools/home_kueche.py -> assets/home/kueche.glb (docs/wohnung.md). `m` stellt Modelle auf (ShopModels), `b` sammelt nur noch Körper.

const B := preload("res://scripts/home/home_balance.gd")
const Y := HomeBalance.FLOOR_Y
const WHITE := Color(0.91, 0.91, 0.89)
const BLACK := Color(0.07, 0.07, 0.075)
const CHROME := Color(0.72, 0.73, 0.75)
const BEECH := Color(0.66, 0.5, 0.34)
## Küche und Bad sind in eigenen Maßen gezeichnet und stehen um 90° gedreht im Haus (HomeRooms.at_kitchen): x von der Wand mit der Zeile (KX0)
## zur Fensterwand (KX1), z von der Tür zum Zimmer (KZ1) zur Wand mit der Badtür (KZ0), dahinter das Bad (TZ1 bis TZ0).
const KX0 := HomeRooms.KX0
const KX1 := HomeRooms.KX1
const KZ1 := HomeRooms.KZ1
const KZ0 := HomeRooms.KZ0
const TZ1 := HomeRooms.TZ1
const TZ0 := HomeRooms.TZ0


static func fill(m: ShopModels, b: RoomBatch) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	# --- Zeile an der linken Wand, wenn man reinkommt: weiße Fronten, schwarze Platte, Herdfeld, Heißluftfritteuse, Haube mit Licht, Regal darüber
	b.push(Vector3(25.56, Y, -1.88), PI * 0.5)       # Front nach +x; längs: +x' = −z (links die Wand mit der Zimmertür, rechts die mit der Badtür)
	b.box(Vector3(3.24, 0.78, 0.54), Vector3(0.33, 0.47, -0.03), WHITE.darkened(0.04))
	b.box(Vector3(3.24, 0.09, 0.48), Vector3(0.33, 0.045, -0.05), Color(0.2, 0.2, 0.2))
	for i in 5:          # Unterschrank, Herd, drei Unterschränke
		var x: float = [-1.13, -0.59, 0.05, 0.7, 1.5][i]
		var w: float = [0.32, 0.58, 0.62, 0.62, 0.88][i]
		b.box(Vector3(w, 0.74, 0.018), Vector3(x, 0.48, 0.25), WHITE.lightened(0.15))
		if i != 1:
			b.box(Vector3(0.16, 0.012, 0.02), Vector3(x, 0.8, 0.268), CHROME)
	var herd := -0.59
	b.box(Vector3(0.5, 0.42, 0.02), Vector3(herd, 0.4, 0.255), Color(0.07, 0.07, 0.08))        # Backofen
	b.box(Vector3(0.44, 0.02, 0.03), Vector3(herd, 0.65, 0.285), CHROME)
	b.box(Vector3(0.58, 0.11, 0.012), Vector3(herd, 0.78, 0.26), Color(0.88, 0.86, 0.8))
	for i in 6:
		b.box(Vector3(0.03, 0.03, 0.024), Vector3(herd - 0.22 + i * 0.088, 0.78, 0.272), Color(0.8, 0.78, 0.72))
	b.box(Vector3(3.26, 0.038, 0.62), Vector3(0.33, 0.881, 0), Color(0.09, 0.09, 0.095))
	# Kochfeld mit hellem Rand
	b.box(Vector3(0.6, 0.006, 0.52), Vector3(herd, 0.902, 0.01), Color(0.85, 0.84, 0.8))
	b.box(Vector3(0.55, 0.007, 0.47), Vector3(herd, 0.903, 0.01), Color(0.04, 0.04, 0.045))
	for p: Vector2 in [Vector2(-0.15, 0.12), Vector2(0.15, 0.12), Vector2(0.15, -0.1)]:
		b.cyl(0.085, 0.085, 0.001, Vector3(herd + p.x, 0.907, p.y), Color(0.12, 0.12, 0.125), 0.0, 18)
	# Heißluftfritteuse steht auf dem Feld, daneben eine Packung, vorn ein kleiner Kocher
	b.push(Vector3(herd - 0.1, 0.907, -0.08), 0.1)
	b.box(Vector3(0.27, 0.3, 0.29), Vector3(0, 0.15, 0), BLACK)
	b.box(Vector3(0.28, 0.025, 0.3), Vector3(0, 0.31, 0), Color(0.42, 0.43, 0.45))
	b.box(Vector3(0.23, 0.17, 0.02), Vector3(0, 0.12, 0.15), Color(0.13, 0.13, 0.14))
	b.box(Vector3(0.03, 0.13, 0.05), Vector3(0, 0.12, 0.18), Color(0.45, 0.36, 0.24))
	b.pop()
	b.box(Vector3(0.12, 0.26, 0.06), Vector3(herd + 0.17, 1.04, -0.14), Color(0.32, 0.42, 0.62))
	b.box(Vector3(0.09, 0.09, 0.004), Vector3(herd + 0.17, 1.04, -0.108), Color(0.85, 0.8, 0.7))
	b.cyl(0.05, 0.042, 0.1, Vector3(herd + 0.17, 0.91, 0.12), Color(0.6, 0.61, 0.62), 0.0, 14)
	b.rod(Vector3(herd + 0.21, 0.98, 0.14), Vector3(herd + 0.3, 0.99, 0.19), 0.009, 0.009, BLACK, 6)
	b.cyl(0.033, 0.033, 0.12, Vector3(herd - 0.36, 0.9, 0.16), Color(0.45, 0.72, 0.25), 0.0, 14)                # Dose
	# links am Türende: Wasserkocher, Eierkarton, Krempel; darüber die Mikrowelle auf einem Brett
	b.cyl(0.075, 0.085, 0.2, Vector3(-1.13, 0.9, -0.05), Color(0.1, 0.1, 0.11), 0.0, 16)
	b.rod(Vector3(-1.21, 0.94, -0.05), Vector3(-1.23, 1.08, -0.05), 0.012, 0.012, Color(0.1, 0.1, 0.11), 6)
	b.box(Vector3(0.28, 0.06, 0.1), Vector3(-1.1, 0.93, 0.16), Color(0.72, 0.68, 0.55))
	b.box(Vector3(0.12, 0.1, 0.12), Vector3(-0.96, 0.95, -0.12), Color(0.72, 0.48, 0.32))
	for i in 5:
		b.cyl(0.028, 0.026, rng.randf_range(0.08, 0.17), Vector3(-1.2 + i * 0.065, 0.9, -0.22), [Color(0.85, 0.88, 0.92), Color(0.3, 0.45, 0.75), WHITE, Color(0.6, 0.35, 0.2), Color(0.3, 0.5, 0.3)][i], 0.0, 10)
	b.box(Vector3(0.52, 0.025, 0.36), Vector3(-1.04, 1.66, -0.12), BLACK)
	b.box(Vector3(0.48, 0.29, 0.34), Vector3(-1.04, 1.82, -0.12), WHITE.darkened(0.05))
	b.box(Vector3(0.32, 0.21, 0.006), Vector3(-1.1, 1.82, 0.052), Color(0.08, 0.08, 0.09))
	b.box(Vector3(0.09, 0.035, 0.006), Vector3(-0.86, 1.91, 0.052), Color(0.15, 0.25, 0.2), 0.2)
	for i in 9:
		b.leaf(Vector3(-1.12, 1.98, -0.1), i * 2.4, rng.randf_range(0.12, 0.26), 0.02, rng.randf_range(0.08, 0.3), Color(0.24, 0.42, 0.2).lightened(rng.randf() * 0.1))
	# Fliesenbilder an der Wand
	for e: Array in [[-1.17, 1.4], [-0.95, 1.28]]:
		b.box(Vector3(0.13, 0.13, 0.004), Vector3(e[0], e[1], -0.285), Color(0.92, 0.92, 0.9))
		for q in 9:
			if q % 2 == 0:
				b.box(Vector3(0.032, 0.032, 0.002), Vector3(float(e[0]) - 0.04 + (q % 3) * 0.04, float(e[1]) - 0.04 + int(q / 3.0) * 0.04, -0.282), Color(0.12, 0.13, 0.16))
	# Küchenrollen, bunte Tüten, Teller
	b.cyl(0.05, 0.05, 0.11, Vector3(-0.2, 0.9, 0.06), Color(0.94, 0.93, 0.9), 0.0, 14)
	b.cyl(0.05, 0.05, 0.1, Vector3(-0.1, 0.9, 0.14), Color(0.94, 0.93, 0.9), 0.0, 14)
	for i in 5:
		b.push(Vector3(0.06 + (i % 3) * 0.08, 0.95 + int(i / 3.0) * 0.07, -0.02 + (i % 2) * 0.1), i * 1.3, 0.3)
		b.box(Vector3(0.12, 0.1, 0.05), Vector3.ZERO, [Color(0.9, 0.5, 0.1), Color(0.25, 0.15, 0.4), Color(0.85, 0.3, 0.12), Color(0.9, 0.62, 0.15), Color(0.2, 0.12, 0.1)][i])
		b.pop()
	b.cyl(0.07, 0.12, 0.018, Vector3(0.44, 0.9, 0.17), WHITE, 0.0, 20)
	b.sphere(0.045, Vector3(0.44, 0.922, 0.17), Color(0.75, 0.45, 0.25), Vector3(1.3, 0.35, 1.0), 0.0, 10, 5)
	# Gewürzleisten an den Fliesen
	for r in 2:
		b.box(Vector3(0.44, 0.012, 0.06), Vector3(0.2, 1.17 + r * 0.17, -0.25), BLACK)
		for i in 9:
			b.cyl(0.019, 0.019, 0.075, Vector3(0.01 + i * 0.047, 1.176 + r * 0.17, -0.25), [Color(0.55, 0.25, 0.12), Color(0.3, 0.35, 0.16), Color(0.75, 0.6, 0.25), Color(0.16, 0.13, 0.12), Color(0.6, 0.14, 0.1)][rng.randi() % 5], 0.0, 8)
	# Spüle rechts an der Wand, Hahn, Geschirr
	b.box(Vector3(0.56, 0.008, 0.44), Vector3(1.52, 0.903, 0.02), Color(0.68, 0.69, 0.71))
	b.box(Vector3(0.36, 0.009, 0.32), Vector3(1.56, 0.904, 0.03), Color(0.3, 0.31, 0.33))
	b.rod(Vector3(1.56, 0.9, -0.21), Vector3(1.56, 1.14, -0.21), 0.014, 0.014, CHROME, 8)
	b.rod(Vector3(1.56, 1.14, -0.21), Vector3(1.56, 1.12, -0.03), 0.012, 0.012, CHROME, 8)
	b.cyl(0.11, 0.1, 0.07, Vector3(1.56, 0.905, 0.04), Color(0.12, 0.12, 0.13), 0.0, 18)                      # Pfanne
	b.rod(Vector3(1.48, 0.97, 0.1), Vector3(1.32, 0.99, 0.2), 0.013, 0.013, BLACK, 6)
	for i in 4:
		b.push(Vector3(1.24 + i * 0.03, 1.0, -0.17), PI * 0.5, 0.18)
		b.box(Vector3(0.19, 0.19, 0.008), Vector3.ZERO, [WHITE, Color(0.4, 0.6, 0.62)][i % 2])
		b.pop()
	b.cyl(0.03, 0.03, 0.19, Vector3(1.80, 0.9, -0.2), Color(0.3, 0.7, 0.3), 0.0, 10)
	# Haube mit Licht, darüber das Brett mit Flaschen und Dosen, rechts der weiße Hängeschrank
	b.box(Vector3(0.6, 0.05, 0.48), Vector3(herd, 1.63, -0.06), WHITE)
	b.wedge(Vector3(0.6, 0.12, 0.42), Vector3(herd, 1.71, -0.09), WHITE)
	b.box(Vector3(0.64, 0.03, 0.27), Vector3(herd + 0.12, 1.85, -0.17), WHITE)
	for i in 8:
		var h := rng.randf_range(0.12, 0.3)
		var col: Color = [Color(0.16, 0.2, 0.18), Color(0.85, 0.7, 0.3), Color(0.8, 0.2, 0.5), Color(0.15, 0.28, 0.6), Color(0.3, 0.26, 0.2), Color(0.45, 0.2, 0.1)][i % 6]
		if i % 4 == 3:
			b.box(Vector3(0.13, h + 0.08, 0.1), Vector3(herd - 0.13 + i * 0.075, 1.905 + h * 0.5, -0.17), col)
		else:
			b.cyl(0.032, 0.03, h * 0.8, Vector3(herd - 0.13 + i * 0.075, 1.865, -0.16), col, 0.0, 10)
			b.cyl(0.013, 0.012, h * 0.25, Vector3(herd - 0.13 + i * 0.075, 1.865 + h * 0.8, -0.16), col.darkened(0.2), 0.0, 8)
	b.box(Vector3(2.0, 0.74, 0.32), Vector3(0.94, 1.96, -0.14), WHITE)
	for i in 4:
		b.box(Vector3(0.494, 0.72, 0.016), Vector3(0.19 + i * 0.5, 1.96, 0.028), WHITE.lightened(0.25))
	b.push(Vector3(0.75, 2.37, -0.12), 0.3)
	b.box(Vector3(0.24, 0.08, 0.16), Vector3.ZERO, Color(0.55, 0.5, 0.22))
	b.pop()
	b.pop()
	# an der Wand zwischen Zeile und Badtür: Haken, Topflappen, gestreiftes Geschirrtuch
	var hz := KZ0 + 0.02
	b.push(Vector3(26.1, Y + 1.36, hz), PI * 0.5, PI * 0.25)       # auf der Ecke hängend
	b.box(Vector3(0.02, 0.16, 0.16), Vector3.ZERO, Color(0.13, 0.13, 0.14))
	b.pop()
	for i in 6:
		b.rod(Vector3(26.3, Y + 1.5, hz + 0.02), Vector3(26.22 + i * 0.032, Y + 0.95 + 0.04 * (i % 2), hz + 0.02 + 0.012 * (i % 2)), 0.01, 0.022, [Color(0.86, 0.8, 0.7), Color(0.8, 0.42, 0.36), Color(0.45, 0.6, 0.55)][i % 3], 7)
	for x: float in [26.1, 26.3]:
		b.rod(Vector3(x, Y + 1.5, hz - 0.02), Vector3(x, Y + 1.5, hz + 0.035), 0.008, 0.008, BLACK, 6)
	# --- Tisch am Fenster, voll; Bürostuhl, Bugholzstuhl
	b.push(Vector3(27.46, Y, -2.42))
	b.box(Vector3(1.14, 0.035, 0.75), Vector3(0, 0.74, 0), Color(0.085, 0.08, 0.08))
	for x: float in [-0.53, 0.53]:
		for z: float in [-0.32, 0.32]:
			b.box(Vector3(0.05, 0.72, 0.05), Vector3(x, 0.36, z), BLACK)
	b.box(Vector3(1.1, 0.07, 0.03), Vector3(0, 0.69, 0.32), BLACK)
	b.box(Vector3(1.1, 0.07, 0.03), Vector3(0, 0.69, -0.32), BLACK)
	for e: Array in [[Vector3(-0.05, 0.768, 0.1), 0.095], [Vector3(0.22, 0.768, 0.2), 0.08]]:
		b.cyl(e[1] * 0.6, e[1], 0.018, e[0], WHITE, 0.0, 18)
	b.sphere(0.05, Vector3(-0.05, 0.795, 0.1), Color(0.65, 0.45, 0.25), Vector3(1.0, 0.5, 0.8), 0.0, 10, 6)
	b.sphere(0.07, Vector3(-0.32, 0.775, 0.02), Color(0.9, 0.3, 0.6), Vector3(1.2, 0.35, 0.7), 0.0, 10, 5)
	b.box(Vector3(0.06, 0.012, 0.16), Vector3(-0.18, 0.764, 0.24), Color(0.8, 0.3, 0.12))
	b.push(Vector3(0.42, 0.757, 0.12), 0.2)
	b.box(Vector3(0.26, 0.1, 0.36), Vector3(0, 0.05, 0), Color(0.72, 0.56, 0.38))
	for i in 5:
		b.box(Vector3(0.06, 0.09, 0.06), Vector3(-0.07 + 0.07 * (i % 3), 0.13, -0.1 + 0.05 * i), [WHITE, Color(0.2, 0.4, 0.7), Color(0.9, 0.7, 0.2)][i % 3])
	b.pop()
	b.pop()
	_office_chair(b, Vector3(27.6, Y, -3.24), -0.3, true)
	_bent_chair(b, Vector3(27.42, Y, -1.72), PI - 0.12)
	# Krempel auf der Fensterbank
	for i in 7:
		b.cyl(0.03, 0.028, rng.randf_range(0.08, 0.2), Vector3(27.98, 1.045, -3.15 + i * 0.17), [Color(0.2, 0.4, 0.2), BLACK, Color(0.85, 0.75, 0.2), Color(0.5, 0.25, 0.12)][i % 4], 0.0, 10)
	# --- Bild vom Sonnenuntergang am Meer (zwischen Fenster und Kühlschrank)
	b.push(Vector3(KX1 - 0.02, 1.75, -1.55), -PI * 0.5)
	b.box(Vector3(0.62, 0.62, 0.025), Vector3.ZERO, Color(0.2, 0.12, 0.08))
	var sky := [Color(0.3, 0.22, 0.32), Color(0.55, 0.3, 0.3), Color(0.8, 0.42, 0.22), Color(0.95, 0.62, 0.25), Color(0.98, 0.78, 0.38), Color(0.5, 0.32, 0.25), Color(0.35, 0.24, 0.24), Color(0.25, 0.17, 0.18)]
	for i in 8:
		b.box(Vector3(0.6, 0.0752, 0.004), Vector3(0, 0.264 - i * 0.075, 0.0135), sky[i])
	b.box(Vector3(0.06, 0.03, 0.004), Vector3(0.08, -0.05, 0.016), Color(1.0, 0.93, 0.7), 0.4)
	b.box(Vector3(0.05, 0.16, 0.003), Vector3(0.08, -0.18, 0.016), Color(0.85, 0.55, 0.3))
	b.pop()
	# --- schwarzer Kühlschrank mit Fotos, obenauf Pflanzen und Kartons
	b.push(Vector3(27.74, Y, -0.92), -PI * 0.5)
	b.box(Vector3(0.6, 1.82, 0.58), Vector3(0, 0.93, 0), Color(0.055, 0.055, 0.06))
	b.box(Vector3(0.6, 0.012, 0.01), Vector3(0, 0.72, 0.291), Color(0.2, 0.2, 0.2))
	for y: float in [0.5, 1.15]:
		b.box(Vector3(0.025, 0.36, 0.035), Vector3(-0.25, y, 0.305), Color(0.25, 0.25, 0.26))
	for i in 24:
		b.push(Vector3(rng.randf_range(-0.17, 0.25), rng.randf_range(0.84, 1.75), 0.293), 0.0)
		var tone := rng.randf_range(0.45, 0.95)
		var w := rng.randf_range(0.05, 0.1)
		b.box(Vector3(w, w * rng.randf_range(0.8, 1.45), 0.003), Vector3(0, 0, i * 0.0001), Color(tone, tone * 0.95, tone * 0.88))
		b.box(Vector3(w * 0.8, w * 0.6, 0.003), Vector3(0, 0.005, 0.002), Color.from_hsv(rng.randf(), 0.3, tone * 0.6))
		b.pop()
	for i in 3:
		b.cyl(0.06, 0.05, 0.09, Vector3(0.2 - i * 0.14, 1.84, 0.12), Color(0.86, 0.84, 0.8), 0.0, 12)
		for k in 11:
			b.leaf(Vector3(0.2 - i * 0.14, 1.93, 0.12), k * 2.4, rng.randf_range(0.09, 0.18), 0.022, rng.randf_range(0.05, 0.16), Color(0.22, 0.42, 0.18).lightened(rng.randf() * 0.12))
	b.box(Vector3(0.24, 0.14, 0.2), Vector3(-0.16, 1.91, -0.1), Color(0.85, 0.7, 0.15))
	b.box(Vector3(0.3, 0.08, 0.22), Vector3(-0.14, 2.02, -0.1), Color(0.3, 0.5, 0.25))
	b.pop()
	# grüne Kiste und Tasche am Boden
	b.push(Vector3(27.76, Y, -1.5), 0.12)
	b.box(Vector3(0.4, 0.26, 0.3), Vector3(0, 0.13, 0), Color(0.16, 0.42, 0.18))
	for i in 5:
		b.box(Vector3(0.03, 0.18, 0.31), Vector3(-0.15 + i * 0.075, 0.13, 0), Color(0.12, 0.33, 0.14))
	b.sphere(0.15, Vector3(0, 0.27, 0), Color(0.3, 0.45, 0.2), Vector3(1.1, 0.5, 0.8), 0.0, 10, 6)
	b.solid(Vector3(0.4, 0.3, 0.3), Vector3(0, 0.15, 0))
	b.pop()
	# Wandleuchte hinten, wirft den gelben Kegel an die Decke
	b.box(Vector3(0.03, 0.05, 0.05), Vector3(27.6, Y + 2.35, KZ1 - 0.02), CHROME)
	b.rod(Vector3(27.6, Y + 2.35, KZ1 - 0.02), Vector3(27.6, Y + 2.35, KZ1 - 0.3), 0.008, 0.008, CHROME, 6)
	b.lathe([Vector2(0.03, 0.0), Vector2(0.08, 0.05), Vector2(0.12, 0.14)] as Array[Vector2], Vector3(27.6, Y + 2.33, KZ1 - 0.3), Color(0.85, 0.6, 0.12), 0.25, 18, false)
	_switch(b, Vector3(27.2, 1.3, KZ1 - 0.008), PI)
	_switch(b, Vector3(27.45, 1.3, KZ0 + 0.008), 0.0)
	b.pop()


## Bugholzstuhl mit gekreuzter Lehne; bei `yaw` 0 schaut man nach +z.
static func _bent_chair(b: RoomBatch, at: Vector3, yaw: float) -> void:
	b.push(at, yaw)
	b.cyl(0.2, 0.205, 0.03, Vector3(0, 0.44, 0), Color(0.78, 0.6, 0.42), 0.0, 20)
	b.cyl(0.21, 0.21, 0.022, Vector3(0, 0.42, 0), BLACK, 0.0, 20)
	for s: float in [-1.0, 1.0]:
		b.rod(Vector3(s * 0.15, 0.43, 0.14), Vector3(s * 0.2, 0.0, 0.2), 0.016, 0.013, BLACK, 7)
		b.rod(Vector3(s * 0.15, 0.43, -0.14), Vector3(s * 0.19, 0.0, -0.23), 0.016, 0.013, BLACK, 7)
		b.rod(Vector3(s * 0.17, 0.42, -0.13), Vector3(s * 0.2, 0.72, -0.22), 0.015, 0.015, BLACK, 7)
		b.rod(Vector3(s * 0.2, 0.72, -0.22), Vector3(s * 0.14, 0.88, -0.27), 0.015, 0.015, BLACK, 7)
		b.rod(Vector3(s * 0.14, 0.88, -0.27), Vector3(0, 0.91, -0.28), 0.015, 0.015, BLACK, 7)
		b.rod(Vector3(s * 0.12, 0.45, -0.17), Vector3(-s * 0.17, 0.8, -0.25), 0.009, 0.009, BLACK, 6)
	for a in 4:
		var p0 := Vector3(0.175 * (1 if a in [0, 3] else -1), 0.2, 0.18 if a < 2 else -0.19)
		var p1 := Vector3(0.175 * (1 if a in [2, 3] else -1) if a % 2 == 0 else p0.x, 0.2, p0.z if a % 2 == 0 else -p0.z)
		b.rod(p0, p1, 0.009, 0.009, BLACK, 6)
	b.solid(Vector3(0.4, 0.88, 0.42), Vector3(0, 0.44, -0.02))
	b.pop()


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


static func _switch(b: RoomBatch, pos: Vector3, yaw: float) -> void:
	b.push(pos, yaw)
	b.box(Vector3(0.085, 0.085, 0.012), Vector3.ZERO, Color(0.93, 0.92, 0.88))
	b.push(Vector3(0, 0, 0.008), 0.0, 0.12)
	b.box(Vector3(0.05, 0.055, 0.01), Vector3.ZERO, Color(0.98, 0.97, 0.94))
	b.pop()
	b.pop()


## Leuchte des Raums; `on`: leuchtet selbst.
static func lamp(m: ShopModels, b: RoomBatch, on: bool) -> void:
	b.box(Vector3(0.3, 0.02, 0.1), (Vector3(25.62, Y + 1.595, -1.29)), Color(1.0, 0.95, 0.82), 2.6 if on else 0.0)
	b.sphere(0.09, (Vector3(27.6, Y + 2.43, KZ1 - 0.3)), Color(1.0, 0.82, 0.45), Vector3(1, 0.8, 1), 1.6 if on else 0.0, 12, 8)
