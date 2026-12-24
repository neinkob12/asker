class_name HomeBad
extends RefCounted
## Einrichtung des Bads.
## Modelle: tools/home_bad.py -> assets/home/kueche.glb (docs/wohnung.md). `m` stellt Modelle auf (ShopModels), `b` sammelt nur noch Körper.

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
	var cer := Color(0.95, 0.955, 0.95)
	# Waschbecken der Tür gegenüber, Ablage, Spiegel
	b.push(Vector3(27.0, Y, TZ0 + 0.012))
	b.lathe([Vector2(0.1, 0.0), Vector2(0.2, 0.06), Vector2(0.255, 0.14), Vector2(0.262, 0.16), Vector2(0.225, 0.16), Vector2(0.18, 0.1), Vector2(0.03, 0.06)] as Array[Vector2], Vector3(0, 0.7, 0.24), cer, 0.0, 28, false)
	b.box(Vector3(0.5, 0.15, 0.13), Vector3(0, 0.78, 0.066), cer)
	b.cyl(0.02, 0.02, 0.004, Vector3(0, 0.762, 0.24), CHROME, 0.0, 12)
	b.cyl(0.05, 0.06, 0.26, Vector3(0, 0.46, 0.14), cer.darkened(0.04), 0.0, 14)
	b.cyl(0.022, 0.02, 0.09, Vector3(0, 0.855, 0.075), CHROME, 0.0, 12)
	b.rod(Vector3(0, 0.92, 0.08), Vector3(0, 0.905, 0.19), 0.013, 0.011, CHROME, 8)
	b.rod(Vector3(0, 0.945, 0.07), Vector3(0, 0.985, 0.0), 0.008, 0.012, CHROME, 8)
	b.cyl(0.028, 0.028, 0.13, Vector3(-0.17, 0.855, 0.08), Color(0.07, 0.06, 0.06), 0.0, 12)
	b.cyl(0.008, 0.008, 0.05, Vector3(-0.17, 0.985, 0.08), BLACK, 0.0, 8)
	b.cyl(0.02, 0.02, 0.09, Vector3(0.17, 0.855, 0.09), Color(0.2, 0.55, 0.35), 0.0, 10)
	b.box(Vector3(0.52, 0.02, 0.14), Vector3(0, 1.14, 0.08), cer)
	b.box(Vector3(0.52, 0.035, 0.02), Vector3(0, 1.15, 0.15), cer)
	b.box(Vector3(0.13, 0.025, 0.035), Vector3(-0.09, 1.165, 0.08), Color(0.2, 0.15, 0.4))
	b.box(Vector3(0.17, 0.01, 0.012), Vector3(0.06, 1.156, 0.11), Color(0.92, 0.35, 0.15))
	b.cyl(0.022, 0.022, 0.15, Vector3(0.14, 1.15, 0.07), Color(0.9, 0.62, 0.5), 0.0, 12)
	b.box(Vector3(0.52, 0.68, 0.012), Vector3(0, 1.6, 0.008), Color(0.52, 0.56, 0.58), 0.22)
	b.box(Vector3(0.12, 0.62, 0.002), Vector3(0.1, 1.6, 0.0155), Color(0.7, 0.73, 0.74), 0.25)
	b.pop()
	# Rohrkasten in der Ecke, daran das petrolfarbene Handtuch am Haken
	b.box(Vector3(0.2, B.BATH_H - Y, 0.16), Vector3(27.5, (B.BATH_H + Y) * 0.5, TZ0 + 0.08), WHITE.darkened(0.03))
	b.sphere(0.025, Vector3(27.37, Y + 1.5, TZ0 + 0.03), CHROME, Vector3.ONE, 0.0, 10, 6)
	for i in 5:
		var d := 0.03 + 0.014 * (i % 2)
		var mid := Vector3(27.32 + i * 0.027, Y + 1.31, TZ0 + d)
		var petrol := Color(0.06, 0.36, 0.38).lightened(0.05 * (i % 2))
		b.rod(Vector3(27.37, Y + 1.5, TZ0 + 0.035), mid, 0.012, 0.026, petrol, 8)
		b.rod(mid, Vector3(27.3 + i * 0.034, Y + 0.76 + 0.04 * ((i * 2) % 3), TZ0 + d + 0.006), 0.026, 0.028, petrol, 8)
	# rechts an der Außenwand: Hängeschrank, darunter Wasseranschluss, Eimer, grüner Besen
	b.push(Vector3(KX1, Y, -4.92), -PI * 0.5)       # Front nach −x; längs: +x' = −z … gespiegelt, −x' = Waschbecken
	b.box(Vector3(1.12, 0.74, 0.33), Vector3(0, 1.86, 0.175), WHITE)
	for x: float in [-0.28, 0.28]:
		b.box(Vector3(0.548, 0.72, 0.016), Vector3(x, 1.86, 0.345), WHITE.lightened(0.3))
	b.box(Vector3(0.46, 0.3, 0.3), Vector3(-0.2, 2.39, 0.17), WHITE.lightened(0.1))
	b.cyl(0.03, 0.03, 0.02, Vector3(-0.2, 1.28, 0.02), CHROME, 0.0, 12)
	b.rod(Vector3(-0.12, 0.98, 0), Vector3(-0.12, 0.98, 0.08), 0.014, 0.014, CHROME, 8)
	b.rod(Vector3(-0.12, 0.98, 0.08), Vector3(-0.09, 0.9, 0.1), 0.012, 0.012, CHROME, 8)
	b.lathe([Vector2(0.1, 0.0), Vector2(0.13, 0.24), Vector2(0.12, 0.24), Vector2(0.09, 0.02)] as Array[Vector2], Vector3(-0.42, 0, 0.26), Color(0.62, 0.65, 0.66), 0.0, 18, true)
	b.rod(Vector3(0.28, 0.02, 0.42), Vector3(0.58, 1.34, 0.05), 0.011, 0.011, Color(0.2, 0.62, 0.3), 8)
	b.push(Vector3(0.585, 1.36, 0.06))       # steht auf dem Stiel, die Bürste oben
	b.box(Vector3(0.24, 0.05, 0.05), Vector3(0, 0.02, 0), Color(0.16, 0.6, 0.24))
	b.box(Vector3(0.24, 0.07, 0.06), Vector3(0, 0.07, 0), Color(0.2, 0.68, 0.3))
	b.pop()
	b.pop()
	# Heizkörper mit pink-weißem Handtuch
	b.push(Vector3(27.74, Y, TZ1 - 0.1), PI)
	b.box(Vector3(0.56, 0.62, 0.1), Vector3(0, 0.5, 0), Color(0.88, 0.87, 0.82))
	for i in 9:
		b.box(Vector3(0.045, 0.6, 0.012), Vector3(-0.24 + i * 0.06, 0.5, 0.054), Color(0.93, 0.92, 0.87))
	b.box(Vector3(0.56, 0.012, 0.11), Vector3(0, 0.815, 0), Color(0.75, 0.74, 0.7))
	for i in 5:
		var hell: Color = [Color(0.8, 0.1, 0.35), Color(0.95, 0.93, 0.93)][i % 2]
		b.box(Vector3(0.09, 0.03, 0.17), Vector3(0.05 + i * 0.045, 0.84, 0), hell)
		b.box(Vector3(0.05, 0.34 - 0.03 * (i % 2), 0.02), Vector3(0.04 + i * 0.045, 0.67, 0.075), hell)
		b.box(Vector3(0.05, 0.28, 0.02), Vector3(0.04 + i * 0.045, 0.7, -0.075), hell)
	b.solid(Vector3(0.56, 0.8, 0.14), Vector3(0, 0.42, 0))
	b.pop()
	# Dusche über die ganze linke Schmalseite: Wanne auf einem Sockel, Schiebetüren in Alu, rechts übereinander geschoben
	var x0 := KX0
	var x1 := 26.08
	var z0 := TZ0
	var z1 := TZ1
	var mx := (x0 + x1) * 0.5
	var mz := (z0 + z1) * 0.5
	b.box(Vector3(x1 - x0, 0.22, z1 - z0), Vector3(mx, Y + 0.11, mz), cer)
	b.box(Vector3(x1 - x0 - 0.14, 0.004, z1 - z0 - 0.14), Vector3(mx, Y + 0.222, mz), cer.darkened(0.12))
	b.cyl(0.04, 0.04, 0.006, Vector3(mx, Y + 0.223, -4.8), CHROME, 0.0, 12)
	var alu := Color(0.74, 0.75, 0.76)
	for y: float in [0.24, 2.0]:
		b.box(Vector3(0.06, 0.05, z1 - z0), Vector3(x1 - 0.02, Y + y, mz), alu)
	for z: float in [z0 + 0.02, z1 - 0.02]:
		b.box(Vector3(0.05, 1.8, 0.035), Vector3(x1 - 0.02, Y + 1.12, z), alu)
	for e: Array in [[-5.27, 0.0], [-5.23, -0.03], [-5.19, -0.055]]:
		b.box(Vector3(0.008, 1.72, 0.66), Vector3(x1 - 0.005 + e[1], Y + 1.12, e[0]), Color(0.8, 0.81, 0.81))
		for s: float in [-0.33, 0.33]:
			b.box(Vector3(0.018, 1.72, 0.03), Vector3(x1 - 0.005 + e[1], Y + 1.12, float(e[0]) + s), alu)
	# Brause an der Stange, Armatur, Schlauch (an der Stirnwand)
	b.rod(Vector3(x0 + 0.05, Y + 1.38, -4.5), Vector3(x0 + 0.05, Y + 1.98, -4.5), 0.011, 0.011, CHROME, 8)
	b.rod(Vector3(x0 + 0.05, Y + 1.9, -4.5), Vector3(x0 + 0.15, Y + 2.0, -4.5), 0.013, 0.013, Color(0.2, 0.2, 0.21), 8)
	b.sphere(0.055, Vector3(x0 + 0.17, Y + 2.0, -4.5), Color(0.18, 0.18, 0.19), Vector3(1.0, 0.45, 1.0), 0.0, 14, 7)
	b.rod(Vector3(x0 + 0.03, Y + 1.15, -4.86), Vector3(x0 + 0.03, Y + 1.15, -4.7), 0.024, 0.024, CHROME, 10)
	b.rod(Vector3(x0 + 0.03, Y + 1.15, -4.78), Vector3(x0 + 0.1, Y + 1.19, -4.78), 0.014, 0.01, CHROME, 8)
	var hose := [Vector3(x0 + 0.08, Y + 1.92, -4.5), Vector3(x0 + 0.08, Y + 1.5, -4.62), Vector3(x0 + 0.07, Y + 1.12, -4.84), Vector3(x0 + 0.06, Y + 0.95, -4.86), Vector3(x0 + 0.04, Y + 1.13, -4.78)]
	for i in 4:
		b.rod(hose[i], hose[i + 1], 0.007, 0.007, CHROME, 6)
	for i in 3:
		b.cyl(0.03, 0.026, 0.2 - i * 0.025, Vector3(x0 + 0.08, Y + 0.22, -4.12 - i * 0.08), [Color(0.2, 0.5, 0.3), Color(0.85, 0.5, 0.15), Color(0.9, 0.9, 0.92)][i], 0.0, 10)
	# WC mit Spülkasten, Deckel hochgeklappt, Papierhalter
	b.push(Vector3(26.4, Y, TZ0 + 0.01))
	b.box(Vector3(0.38, 0.36, 0.17), Vector3(0, 0.62, 0.09), cer)
	b.box(Vector3(0.4, 0.03, 0.19), Vector3(0, 0.81, 0.095), cer.lightened(0.2))
	b.box(Vector3(0.08, 0.008, 0.045), Vector3(0, 0.829, 0.1), CHROME)
	b.sphere(0.2, Vector3(0, 0.3, 0.4), cer, Vector3(0.88, 0.72, 1.25), 0.0, 18, 10)
	b.cyl(0.12, 0.15, 0.22, Vector3(0, 0.0, 0.33), cer, 0.0, 16)
	for k in 20:
		var a0 := TAU * k / 20.0
		var a1 := TAU * (k + 1) / 20.0
		b.rod(Vector3(cos(a0) * 0.155, 0.42, 0.42 + sin(a0) * 0.205), Vector3(cos(a1) * 0.155, 0.42, 0.42 + sin(a1) * 0.205), 0.026, 0.026, cer.lightened(0.2), 6)
	b.push(Vector3(0, 0.41, 0.42))
	b.sphere(0.14, Vector3.ZERO, Color(0.55, 0.58, 0.58), Vector3(0.95, 0.06, 1.3), 0.0, 16, 5)
	b.pop()
	b.push(Vector3(0, 0.63, 0.2), 0.0, -0.1)
	b.sphere(0.2, Vector3.ZERO, cer.lightened(0.2), Vector3(0.95, 1.08, 0.07), 0.0, 18, 8)
	b.pop()
	b.solid(Vector3(0.38, 0.85, 0.64), Vector3(0, 0.425, 0.32))
	b.pop()
	b.rod(Vector3(26.16, Y + 0.72, z1 - 0.09), Vector3(26.28, Y + 0.72, z1 - 0.09), 0.05, 0.05, Color(0.95, 0.95, 0.94), 14)
	b.box(Vector3(0.14, 0.012, 0.1), Vector3(26.22, Y + 0.78, z1 - 0.08), CHROME)
	# kleiner Durchlauferhitzer an der Wand über dem WC
	b.box(Vector3(0.2, 0.42, 0.12), Vector3(26.3, Y + 1.75, z0 + 0.07), WHITE.lightened(0.2))
	b.box(Vector3(0.035, 0.1, 0.004), Vector3(26.25, Y + 1.63, z0 + 0.132), Color(0.08, 0.08, 0.09))
	b.box(Vector3(0.55, 0.018, 0.42), Vector3(27.0, Y + 0.009, -4.95), Color(0.4, 0.42, 0.43))
	b.solid(Vector3(0.05, 2.0, 0.72), Vector3(x1 - 0.02, Y + 1.0, -5.23))
	b.pop()


## Leuchte des Raums; `on`: leuchtet selbst.
static func lamp(m: ShopModels, b: RoomBatch, on: bool) -> void:
	b.cyl(0.2, 0.2, 0.07, (Vector3(27.0, B.BATH_H - 0.07, -5.2)), Color(1.0, 0.98, 0.94), 1.8 if on else 0.0, 24)
