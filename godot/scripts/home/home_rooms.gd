class_name HomeRooms
extends RefCounted
## Einrichtung der Wohnung (Auftrag 56, Strang `wohnung`): Zimmer, Küche, Bad, Eingang. Kleinteile je Raum in einem Netz (RoomBatch),
## Pfand und Müll aus den Modellen des Systems `finds`. Benutzbares meldet `spots` dem System: Name -> [Größe, Mitte].

const B := preload("res://scripts/home/home_balance.gd")
const Y := HomeBalance.FLOOR_Y
const BROWN := Color(0.36, 0.24, 0.15)
const PALLET := Color(0.62, 0.47, 0.3)

## Feste, benutzbare Dinge: Name -> [Größe, Mitte] (die Form steht auch als Kollision)
const SPOTS := {
	"bed": [Vector3(2.0, 0.55, 1.42), Vector3(7.88, 0.16 + 0.275, -4.12)],
	"pc": [Vector3(0.6, 1.2, 1.4), Vector3(8.58, 0.16 + 0.6, -2.1)],
	"stash": [Vector3(1.2, 2.0, 0.55), Vector3(5.3, 0.16 + 1.0, -4.56)],
	"weapons": [Vector3(0.62, 0.42, 0.4), Vector3(6.5, 0.16 + 0.21, -4.6)],
	"clothes": [Vector3(0.8, 0.3, 0.8), Vector3(5.0, 0.16 + 0.15, -2.1)],
	"fridge": [Vector3(0.6, 1.45, 0.56), Vector3(4.09, 0.16 + 0.725, -2.74)],
	"kitchen": [Vector3(0.58, 0.9, 0.98), Vector3(4.1, 0.16 + 0.45, -1.96)],
	"shower": [Vector3(0.06, 1.0, 0.36), Vector3(4.36, 0.16 + 1.3, -0.8)],
	"sink": [Vector3(0.34, 0.3, 0.42), Vector3(2.58, 0.16 + 0.75, -0.62)],
	"light_room": [Vector3(0.03, 0.22, 0.22), Vector3(4.515, 1.3, -3.12)],
	"light_kitchen": [Vector3(0.22, 0.22, 0.03), Vector3(3.76, 1.3, -3.165)],
	"light_bath": [Vector3(0.22, 0.22, 0.03), Vector3(3.68, 1.3, -1.465)],
}
## Leere Flaschen: Lage der einzelnen Stücke im Zimmer (Reihenfolge wie HomeBalance.PFAND_CENT), am Fenster und neben dem Schreibtisch
const BOTTLES := [Vector3(5.35, 0.16, -0.42), Vector3(5.5, 0.16, -0.5), Vector3(5.66, 0.16, -0.4), Vector3(5.8, 0.16, -0.52), Vector3(5.93, 0.16, -0.4),
		Vector3(8.68, 0.16, -1.12), Vector3(8.55, 0.16, -0.98), Vector3(8.74, 0.16, -0.9)]
const BOTTLE_MODELS := ["bottle_brown_stand", "bottle_pet", "bottle_pet", "bottle_green_stand", "bottle_brown_stand", "bottle_pet", "bottle_brown_stand", "bottle_green_stand"]

const ROOM_LITTER := [
		["pizza_open", Vector3(6.45, Y + 0.31, -1.36), 0.4, 1.0], ["can0_stand", Vector3(6.88, Y + 0.31, -1.2), 0.0, 1.0], ["can2_stand", Vector3(6.95, Y + 0.31, -1.42), 1.0, 1.0],
		["can1_lie", Vector3(7.4, Y, -1.6), 0.8, 1.0], ["can3_flat", Vector3(6.0, Y + 0.02, -2.9), 0.3, 1.0], ["cup_lie", Vector3(7.7, Y, -3.1), 2.0, 1.0],
		["pizza_shut", Vector3(6.1, Y, -0.72), 0.2, 1.0], ["pizza_shut", Vector3(6.12, Y + 0.045, -0.7), 0.5, 1.0], ["news_ball", Vector3(8.1, Y, -1.05), 0.4, 1.0],
		["news_open", Vector3(5.75, Y + 0.02, -3.3), 0.5, 1.0], ["cigpack", Vector3(6.72, Y + 0.31, -1.5), 0.6, 1.0], ["foil", Vector3(6.2, Y + 0.31, -1.2), 0.0, 1.0],
		["receipt", Vector3(5.6, Y + 0.012, -2.7), 0.8, 1.0], ["sack_small", Vector3(4.85, Y, -0.6), 0.5, 1.0], ["glass_stand", Vector3(8.4, Y + 0.76, -2.72), 0.0, 1.0],
		["bag_white", Vector3(7.3, Y, -0.75), 1.4, 1.0], ["lighter", Vector3(6.62, Y + 0.315, -1.12), 1.2, 1.0]]
const KITCHEN_LITTER := [["pizza_shut", Vector3(4.05, Y + 1.44, -2.74), 0.1, 0.9], ["bottle_brown_stand", Vector3(2.5, Y, -1.62), 0.0, 1.0],
			["bottle_brown_stand", Vector3(2.52, Y, -1.75), 0.0, 1.0], ["can3_stand", Vector3(3.92, Y + 0.89, -1.5), 0.0, 1.0], ["napkin_flat", Vector3(3.5, Y + 0.012, -2.8), 0.5, 1.0]]


static func room(b: RoomBatch) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 56108
	_bed(b)
	_desk(b, rng)
	_wardrobe(b)
	# Metallkiste für die Waffen am Fußende
	b.push(Vector3(6.5, Y, -4.6))
	b.box(Vector3(0.6, 0.34, 0.38), Vector3(0, 0.17, 0), Color(0.2, 0.25, 0.18))
	b.box(Vector3(0.62, 0.07, 0.4), Vector3(0, 0.375, 0), Color(0.24, 0.3, 0.21))
	for x: float in [-0.2, 0.2]:
		b.box(Vector3(0.05, 0.09, 0.02), Vector3(x, 0.32, 0.205), Color(0.6, 0.6, 0.62))
	b.box(Vector3(0.16, 0.03, 0.03), Vector3(0, 0.22, 0.205), Color(0.12, 0.12, 0.13))
	b.pop()
	# Heizung unter dem rechten Fenster
	for i in 11:
		b.box(Vector3(0.08, 0.55, 0.09), Vector3(7.25 + i * 0.095, Y + 0.4, -0.33), Color(0.88, 0.87, 0.82))
	b.cyl(0.018, 0.018, 0.16, Vector3(8.28, Y, -0.33), Color(0.8, 0.8, 0.78), 0.0, 6)
	# Vorhänge: am linken Fenster halb zugezogen, am rechten offen
	b.box(Vector3(1.5, 0.03, 0.03), Vector3(5.78, 2.6, -0.33), Color(0.2, 0.2, 0.21))
	b.box(Vector3(1.5, 0.03, 0.03), Vector3(7.73, 2.6, -0.33), Color(0.2, 0.2, 0.21))
	var cur := Color(0.34, 0.16, 0.17)
	for i in 5:
		b.box(Vector3(0.085, 1.72, 0.05 + 0.03 * (i % 2)), Vector3(5.12 + i * 0.08, 1.72, -0.33), cur.lightened(0.05 * (i % 2)))
	for i in 3:
		b.box(Vector3(0.085, 1.72, 0.05 + 0.03 * (i % 2)), Vector3(6.32 + i * 0.075, 1.72, -0.33), cur.lightened(0.05 * (i % 2)))
		b.box(Vector3(0.085, 1.72, 0.05 + 0.03 * (i % 2)), Vector3(8.28 + i * 0.075, 1.72, -0.33), cur.lightened(0.05 * (i % 2)))
	# Teppich und Tisch aus Getränkekisten
	b.push(Vector3(6.55, Y, -2.35), 0.09)
	b.box(Vector3(2.0, 0.012, 1.4), Vector3(0, 0.006, 0), Color(0.32, 0.12, 0.12))
	b.box(Vector3(1.8, 0.006, 1.2), Vector3(0, 0.014, 0), Color(0.45, 0.33, 0.2))
	b.box(Vector3(1.55, 0.006, 0.95), Vector3(0, 0.018, 0), Color(0.3, 0.11, 0.12))
	b.pop()
	b.push(Vector3(6.6, Y, -1.35), 0.12)
	for x: float in [-0.26, 0.26]:
		b.box(Vector3(0.4, 0.28, 0.3), Vector3(x, 0.14, 0), Color(0.5, 0.1, 0.09))
		b.box(Vector3(0.36, 0.06, 0.31), Vector3(x, 0.2, 0), Color(0.12, 0.05, 0.05))
	b.box(Vector3(1.05, 0.03, 0.55), Vector3(0, 0.295, 0), PALLET)
	b.box(Vector3(0.16, 0.025, 0.05), Vector3(0.36, 0.32, 0.16), Color(0.08, 0.08, 0.09))          # Fernbedienung
	b.cyl(0.055, 0.05, 0.03, Vector3(0.1, 0.31, 0.15), Color(0.3, 0.32, 0.34), 0.0, 8)             # Aschenbecher
	b.solid(Vector3(1.0, 0.31, 0.5), Vector3(0, 0.155, 0))
	b.pop()
	# Sitzsack
	b.sphere(0.42, Vector3(5.45, Y + 0.24, -1.35), Color(0.16, 0.2, 0.28), Vector3(1.0, 0.62, 1.0), 0.0, 10, 6)
	b.sphere(0.3, Vector3(5.25, Y + 0.42, -1.4), Color(0.18, 0.22, 0.31), Vector3(0.8, 0.75, 1.0), 0.0, 8, 5)
	b.solid(Vector3(0.7, 0.45, 0.7), Vector3(5.42, Y + 0.22, -1.36))
	_clothes_scatter(b, rng)
	# Deckenlampe: nackte Birne mit Papierschirm
	b.box(Vector3(0.012, 0.35, 0.012), Vector3(6.6, B.FLAT_H - 0.17, -2.6), Color(0.1, 0.1, 0.1))
	_switch(b, Vector3(4.508, 1.3, -3.12), PI * 0.5)
	# Bild und Setzkasten über dem Bett
	RoomProps.picture(b, Vector3(7.6, 1.75, B.BACK_Z + 0.02), 0.0, Vector2(0.7, 0.5), rng)
	b.box(Vector3(0.9, 0.03, 0.18), Vector3(6.6, 1.7, B.BACK_Z + 0.1), BROWN)
	for i in 7:
		var h := rng.randf_range(0.16, 0.24)
		b.box(Vector3(rng.randf_range(0.025, 0.05), h, 0.14), Vector3(6.24 + i * 0.062, 1.715 + h * 0.5, B.BACK_Z + 0.1), RoomProps.pick(rng, RoomProps.PRODUCTS))
	b.cyl(0.055, 0.045, 0.09, Vector3(6.92, 1.715, B.BACK_Z + 0.1), Color(0.62, 0.32, 0.2), 0.0, 8)          # Kaktus
	b.sphere(0.055, Vector3(6.92, 1.86, B.BACK_Z + 0.1), Color(0.24, 0.45, 0.24), Vector3(0.8, 1.5, 0.8), 0.0, 8, 5)


static func _poster(root: Node3D, key: String, pos: Vector3, yaw: float, size: float) -> void:
	var mi := HomeBuilder.litter(root, "home_" + key, [[key, Vector3.ZERO, 0.0, size]], 26.0)
	if mi != null:
		mi.position = pos
		mi.rotation.y = yaw


## Matratze auf Paletten, zerwühlte Decke, Kissen, Kiste mit Lampe daneben.
static func _bed(b: RoomBatch) -> void:
	b.push(Vector3(7.88, Y, -4.12))
	for x: float in [-0.66, 0.0, 0.66]:
		b.box(Vector3(0.09, 0.09, 1.36), Vector3(x, 0.045, 0), PALLET.darkened(0.25))
	for i in 7:
		b.box(Vector3(2.0, 0.025, 0.15), Vector3(0, 0.103, -0.6 + i * 0.2), PALLET.darkened(0.08 * (i % 3)))
	b.box(Vector3(1.96, 0.1, 1.34), Vector3(0, 0.165, 0), PALLET.darkened(0.3))
	b.box(Vector3(1.98, 0.2, 1.38), Vector3(0, 0.31, 0), Color(0.82, 0.8, 0.74))
	b.box(Vector3(2.0, 0.03, 1.4), Vector3(0, 0.4, 0), Color(0.62, 0.66, 0.7))
	# Kissen am Kopfende (rechts)
	b.push(Vector3(0.72, 0.49, -0.26), 0.12)
	b.sphere(0.34, Vector3.ZERO, Color(0.88, 0.87, 0.83), Vector3(0.62, 0.26, 1.0), 0.0, 10, 5)
	b.pop()
	b.push(Vector3(0.7, 0.49, 0.36), -0.2)
	b.sphere(0.32, Vector3.ZERO, Color(0.45, 0.5, 0.58), Vector3(0.62, 0.26, 1.0), 0.0, 10, 5)
	b.pop()
	# Decke, zurückgeschlagen: mehrere Falten
	var bl := Color(0.21, 0.27, 0.36)
	b.box(Vector3(1.05, 0.07, 1.46), Vector3(-0.42, 0.45, 0.02), bl)
	b.push(Vector3(0.12, 0.5, 0.0), 0.12)
	b.box(Vector3(0.24, 0.1, 1.42), Vector3.ZERO, bl.lightened(0.12))
	b.pop()
	b.push(Vector3(-0.5, 0.5, 0.2), 0.5)
	b.box(Vector3(0.7, 0.06, 0.2), Vector3.ZERO, bl.darkened(0.08))
	b.pop()
	b.push(Vector3(-0.55, 0.49, -0.35), -0.3)
	b.box(Vector3(0.8, 0.05, 0.16), Vector3.ZERO, bl.lightened(0.05))
	b.pop()
	b.box(Vector3(0.9, 0.3, 0.04), Vector3(-0.4, 0.3, 0.73), bl)
	b.pop()
	# Kiste als Nachttisch mit Lampe und Wecker
	b.box(Vector3(0.38, 0.36, 0.36), Vector3(8.66, Y + 0.18, -3.16), PALLET.darkened(0.1))
	b.solid(Vector3(0.38, 0.5, 0.36), Vector3(8.66, Y + 0.25, -3.16))
	b.cyl(0.05, 0.04, 0.2, Vector3(8.72, Y + 0.36, -3.2), Color(0.25, 0.25, 0.27), 0.0, 8)
	b.box(Vector3(0.05, 0.06, 0.13), Vector3(8.55, Y + 0.39, -3.08), Color(0.1, 0.1, 0.11))
	b.box(Vector3(0.004, 0.035, 0.09), Vector3(8.523, Y + 0.39, -3.08), Color(0.9, 0.15, 0.1), 1.2)


## Schreibtisch mit PC: Bildschirm schaut nach −x, der Stuhl steht davor.
static func _desk(b: RoomBatch, rng: RandomNumberGenerator) -> void:
	b.push(Vector3(8.58, Y, -2.1))
	b.box(Vector3(0.62, 0.035, 1.4), Vector3(0, 0.74, 0), Color(0.55, 0.42, 0.28))
	for z: float in [-0.66, 0.66]:
		b.box(Vector3(0.56, 0.72, 0.03), Vector3(0, 0.36, z), Color(0.5, 0.38, 0.25))
	# Bildschirm
	b.box(Vector3(0.2, 0.012, 0.24), Vector3(0.1, 0.765, 0), Color(0.09, 0.09, 0.1))
	b.box(Vector3(0.03, 0.16, 0.05), Vector3(0.13, 0.84, 0), Color(0.09, 0.09, 0.1))
	b.box(Vector3(0.03, 0.36, 0.62), Vector3(0.1, 1.05, 0), Color(0.08, 0.08, 0.09))
	b.box(Vector3(0.004, 0.32, 0.58), Vector3(0.083, 1.05, 0), Color(0.07, 0.14, 0.22), 1.6)
	for i in 5:
		b.box(Vector3(0.004, 0.02, rng.randf_range(0.12, 0.3)), Vector3(0.0805, 1.15 - i * 0.045, -0.1), Color(0.5, 0.75, 0.9), 1.3)
	b.box(Vector3(0.004, 0.12, 0.14), Vector3(0.0805, 1.09, 0.17), Color(0.85, 0.45, 0.15), 1.3)
	# Tastatur, Maus, Boxen, Rechner, Papierkram
	b.box(Vector3(0.15, 0.022, 0.42), Vector3(-0.14, 0.768, 0.02), Color(0.12, 0.12, 0.13))
	for r in 4:
		b.box(Vector3(0.024, 0.008, 0.39), Vector3(-0.19 + r * 0.033, 0.782, 0.02), Color(0.22, 0.22, 0.24))
	b.box(Vector3(0.1, 0.03, 0.06), Vector3(-0.13, 0.772, 0.34), Color(0.14, 0.14, 0.15))
	for z: float in [-0.48, 0.5]:
		b.box(Vector3(0.12, 0.22, 0.11), Vector3(0.12, 0.87, z), Color(0.1, 0.1, 0.11))
		b.cyl(0.036, 0.036, 0.004, Vector3(0.056, 0.84, z), Color(0.3, 0.3, 0.32), 0.0, 8)
	b.box(Vector3(0.42, 0.42, 0.19), Vector3(0.02, 0.23, -0.5), Color(0.1, 0.1, 0.12))
	b.box(Vector3(0.004, 0.36, 0.02), Vector3(-0.192, 0.23, -0.5), Color(0.55, 0.2, 0.9), 2.0)
	b.box(Vector3(0.21, 0.004, 0.3), Vector3(-0.1, 0.76, -0.32), Color(0.92, 0.91, 0.86))
	b.box(Vector3(0.21, 0.012, 0.3), Vector3(-0.02, 0.765, -0.42), Color(0.85, 0.75, 0.35))
	b.cyl(0.04, 0.035, 0.09, Vector3(-0.2, 0.758, 0.52), Color(0.75, 0.24, 0.18), 0.0, 8)
	b.pop()
	# LED-Streifen hinter dem Tisch
	b.box(Vector3(0.012, 0.012, 1.3), Vector3(B.END_X - 0.01, Y + 0.72, -2.1), Color(0.6, 0.25, 0.95), 2.4)
	# Drehstuhl, etwas verdreht
	b.push(Vector3(7.86, Y, -2.0), PI * 0.5 + 0.35)
	for i in 5:
		b.push(Vector3.ZERO, TAU * i / 5.0)
		b.box(Vector3(0.05, 0.035, 0.28), Vector3(0, 0.06, 0.15), Color(0.12, 0.12, 0.13))
		b.box(Vector3(0.05, 0.05, 0.05), Vector3(0, 0.025, 0.28), Color(0.05, 0.05, 0.05))
		b.pop()
	b.cyl(0.03, 0.03, 0.36, Vector3(0, 0.07, 0), Color(0.5, 0.5, 0.52), 0.0, 8)
	b.box(Vector3(0.48, 0.09, 0.48), Vector3(0, 0.47, 0), Color(0.13, 0.13, 0.15))
	b.push(Vector3(0, 0.82, -0.25), 0.0, -0.12)
	b.box(Vector3(0.46, 0.62, 0.08), Vector3.ZERO, Color(0.13, 0.13, 0.15))
	b.box(Vector3(0.12, 0.58, 0.085), Vector3.ZERO, Color(0.55, 0.1, 0.1))
	b.pop()
	b.pop()
	b.solid(Vector3(0.46, 0.9, 0.46), Vector3(7.86, Y + 0.45, -2.0))
	# Kabel und Mehrfachstecker
	b.box(Vector3(0.05, 0.03, 0.28), Vector3(8.84, Y + 0.016, -1.55), Color(0.85, 0.85, 0.82))
	b.box(Vector3(0.012, 0.6, 0.012), Vector3(8.87, Y + 0.35, -1.8), Color(0.08, 0.08, 0.08))
	b.box(Vector3(0.006, 0.12, 0.17), Vector3(B.END_X - 0.004, 1.52, -1.52), Color(0.95, 0.86, 0.35))


## Kleiderschrank, eine Tür steht offen: drinnen Fächer, hinten das Versteck.
static func _wardrobe(b: RoomBatch) -> void:
	var c := Color(0.5, 0.36, 0.23)
	b.push(Vector3(5.3, Y, -4.56))
	b.box(Vector3(1.2, 2.0, 0.03), Vector3(0, 1.0, -0.26), c.darkened(0.4))
	for x: float in [-0.585, 0.0, 0.585]:
		b.box(Vector3(0.03, 2.0, 0.54), Vector3(x, 1.0, 0), c)
	b.box(Vector3(1.2, 0.03, 0.55), Vector3(0, 1.985, 0), c)
	b.box(Vector3(1.2, 0.08, 0.53), Vector3(0, 0.04, 0), c.darkened(0.15))
	b.box(Vector3(0.58, 1.86, 0.025), Vector3(-0.3, 1.04, 0.272), c.lightened(0.05))
	b.box(Vector3(0.02, 0.14, 0.03), Vector3(-0.06, 1.05, 0.295), Color(0.7, 0.7, 0.72))
	# offene Hälfte: Stange mit Jacken, unten eine Tasche vor der losen Rückwand
	b.box(Vector3(0.56, 0.025, 0.025), Vector3(0.29, 1.78, 0.0), Color(0.7, 0.7, 0.72))
	var cl := [Color(0.1, 0.1, 0.12), Color(0.24, 0.28, 0.18), Color(0.13, 0.2, 0.42), Color(0.55, 0.53, 0.5), Color(0.4, 0.12, 0.12)]
	for i in 5:
		b.box(Vector3(0.06, 0.75 + 0.06 * (i % 2), 0.4), Vector3(0.08 + i * 0.1, 1.36, 0.0), cl[i])
	b.box(Vector3(0.44, 0.24, 0.32), Vector3(0.28, 0.2, 0.05), Color(0.12, 0.12, 0.13))
	b.box(Vector3(0.38, 0.02, 0.03), Vector3(0.28, 0.33, 0.05), Color(0.5, 0.5, 0.2))
	b.push(Vector3(0.585, 1.04, 0.28), 1.25)
	b.pop()
	b.pop()
	b.box(Vector3(0.4, 0.22, 0.4), Vector3(5.0, Y + 2.11, -4.58), Color(0.6, 0.46, 0.3))


## Klamottenhaufen und verstreute Teile, Schuhe.
static func _clothes_scatter(b: RoomBatch, rng: RandomNumberGenerator) -> void:
	var cl := [Color(0.1, 0.1, 0.12), Color(0.12, 0.22, 0.5), Color(0.27, 0.3, 0.17), Color(0.75, 0.75, 0.78), Color(0.45, 0.13, 0.12), Color(0.3, 0.32, 0.36), Color(0.78, 0.64, 0.16)]
	for i in 14:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.32) * (1.0 - i * 0.03)
		b.push(Vector3(5.0 + cos(a) * r, Y + 0.035 + i * 0.0165, -2.1 + sin(a) * r), rng.randf() * TAU, rng.randf_range(-0.25, 0.25))
		b.box(Vector3(rng.randf_range(0.26, 0.42), 0.05, rng.randf_range(0.16, 0.3)), Vector3.ZERO, cl[i % cl.size()].lightened(rng.randf_range(0.0, 0.08)))
		b.pop()
	b.push(Vector3(5.12, Y + 0.24, -2.0), 0.7, 0.3)
	b.box(Vector3(0.07, 0.05, 0.42), Vector3.ZERO, cl[1])
	b.pop()
	for e: Array in [[Vector3(7.1, Y + 0.02, -3.2), 0.6, cl[3]], [Vector3(5.8, Y + 0.02, -3.75), 1.9, cl[0]], [Vector3(7.25, Y + 0.02, -2.7), 2.4, cl[4]]]:
		b.push(e[0], e[1])
		b.box(Vector3(0.36, 0.035, 0.26), Vector3.ZERO, e[2])
		b.box(Vector3(0.12, 0.03, 0.34), Vector3(0.2, 0.0, 0.05), e[2])
		b.pop()
	for z: float in [-3.05, -2.93]:        # Turnschuhe
		b.box(Vector3(0.27, 0.05, 0.09), Vector3(6.25, Y + 0.025, z), Color(0.88, 0.88, 0.86))
		b.box(Vector3(0.17, 0.07, 0.085), Vector3(6.2, Y + 0.075, z), Color(0.65, 0.12, 0.1))


static func _switch(b: RoomBatch, pos: Vector3, yaw: float) -> void:
	b.push(pos, yaw)
	b.box(Vector3(0.085, 0.085, 0.012), Vector3.ZERO, Color(0.93, 0.92, 0.88))
	b.push(Vector3(0, 0, 0.008), 0.0, 0.12)
	b.box(Vector3(0.05, 0.055, 0.01), Vector3.ZERO, Color(0.98, 0.97, 0.94))
	b.pop()
	b.pop()


## Leuchten der drei Räume; `on`: leuchtet selbst.
static func shade(b: RoomBatch, key: String, on: bool) -> void:
	match key:
		"room":
			b.sphere(0.21, Vector3(6.6, B.FLAT_H - 0.46, -2.6), Color(0.98, 0.9, 0.74), Vector3(1, 0.85, 1), 0.55 if on else 0.0, 10, 6)
			b.cyl(0.11, 0.075, 0.14, Vector3(8.72, Y + 0.53, -3.2), Color(1.0, 0.82, 0.52), 1.1 if on else 0.0, 10)
		"kitchen":
			b.box(Vector3(0.05, 0.035, 0.84), Vector3(3.3, B.FLAT_H - 0.07, -2.25), Color(1.0, 0.95, 0.84), 1.6 if on else 0.0)
		"bath":
			b.box(Vector3(0.2, 0.06, 0.2), Vector3(3.1, B.FLAT_H - 0.03, -0.8), Color(1.0, 0.95, 0.85), 1.2 if on else 0.0)


static func kitchen(b: RoomBatch) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var white := Color(0.84, 0.83, 0.79)
	# Kühlschrank, Magnete, Zettel (Front nach −x)
	b.push(Vector3(4.09, Y, -2.74), -PI * 0.5)
	b.box(Vector3(0.55, 1.42, 0.55), Vector3(0, 0.73, 0), Color(0.86, 0.87, 0.86))
	b.box(Vector3(0.55, 0.012, 0.012), Vector3(0, 1.05, 0.278), Color(0.4, 0.4, 0.4))
	b.box(Vector3(0.025, 0.2, 0.03), Vector3(-0.22, 1.2, 0.29), Color(0.6, 0.6, 0.62))
	b.box(Vector3(0.025, 0.3, 0.03), Vector3(-0.22, 0.85, 0.29), Color(0.6, 0.6, 0.62))
	b.box(Vector3(0.12, 0.16, 0.004), Vector3(0.05, 0.85, 0.279), Color(0.95, 0.94, 0.88))
	for i in 5:
		b.box(Vector3(0.03, 0.03, 0.01), Vector3(-0.05 + rng.randf() * 0.25, 0.9 + rng.randf() * 0.4, 0.281), RoomProps.pick(rng, RoomProps.PRODUCTS))
	b.pop()
	b.box(Vector3(0.3, 0.16, 0.36), Vector3(4.12, Y + 1.52, -2.72), Color(0.72, 0.35, 0.2))      # Müslikarton oben
	# Herd mit zwei Platten und Topf, Spüle voller Geschirr
	b.push(Vector3(4.1, Y, -2.2), -PI * 0.5)
	b.box(Vector3(0.49, 0.86, 0.56), Vector3(0, 0.43, 0), white)
	b.box(Vector3(0.4, 0.42, 0.01), Vector3(0, 0.36, 0.283), Color(0.1, 0.1, 0.11))
	b.box(Vector3(0.4, 0.025, 0.03), Vector3(0, 0.62, 0.3), Color(0.65, 0.65, 0.67))
	for i in 4:
		b.box(Vector3(0.035, 0.035, 0.025), Vector3(-0.17 + i * 0.11, 0.77, 0.29), Color(0.12, 0.12, 0.12))
	b.box(Vector3(0.49, 0.02, 0.56), Vector3(0, 0.87, 0), Color(0.16, 0.16, 0.17))
	for p: Vector3 in [Vector3(-0.11, 0.882, 0.12), Vector3(0.11, 0.882, -0.1)]:
		b.cyl(0.09, 0.09, 0.008, p, Color(0.07, 0.07, 0.07), 0.0, 10)
	b.cyl(0.1, 0.1, 0.13, Vector3(0.11, 0.89, -0.1), Color(0.55, 0.56, 0.58), 0.0, 10)
	b.box(Vector3(0.24, 0.02, 0.03), Vector3(-0.09, 0.99, -0.1), Color(0.12, 0.12, 0.12))
	b.pop()
	b.push(Vector3(4.1, Y, -1.71), -PI * 0.5)
	b.box(Vector3(0.49, 0.84, 0.54), Vector3(0, 0.42, 0), Color(0.45, 0.55, 0.52))
	b.box(Vector3(0.012, 0.6, 0.01), Vector3(0, 0.45, 0.273), Color(0.3, 0.38, 0.36))
	b.box(Vector3(0.5, 0.035, 0.58), Vector3(0, 0.86, 0), Color(0.62, 0.64, 0.66))
	b.box(Vector3(0.36, 0.01, 0.36), Vector3(0, 0.879, 0.04), Color(0.3, 0.31, 0.33))
	b.cyl(0.015, 0.015, 0.22, Vector3(0, 0.87, -0.22), Color(0.75, 0.76, 0.78), 0.0, 6)
	b.box(Vector3(0.02, 0.02, 0.16), Vector3(0, 1.09, -0.15), Color(0.75, 0.76, 0.78))
	for i in 5:
		b.cyl(0.11 - i * 0.004, 0.115 - i * 0.004, 0.014, Vector3(0.05 + 0.01 * (i % 2), 0.885 + i * 0.016, 0.07), Color(0.88, 0.87, 0.83) if i % 2 == 0 else Color(0.5, 0.62, 0.66), 0.0, 10)
	b.cyl(0.035, 0.03, 0.09, Vector3(-0.12, 0.885, 0.13), Color(0.3, 0.45, 0.75), 0.0, 8)
	b.cyl(0.03, 0.03, 0.1, Vector3(-0.13, 0.885, 0.0), Color(0.75, 0.82, 0.8), 0.1, 8)
	b.pop()
	# Hängeschrank, offenes Fach mit Vorräten, Wasserkocher auf der Fensterseite
	b.box(Vector3(0.32, 0.55, 0.95), Vector3(4.23, Y + 1.98, -1.97), white)
	for z: float in [-2.2, -1.73]:
		b.box(Vector3(0.012, 0.5, 0.44), Vector3(4.065, Y + 1.98, z), white.lightened(0.15))
		b.box(Vector3(0.02, 0.09, 0.015), Vector3(4.05, Y + 1.8, z + 0.17), Color(0.6, 0.6, 0.62))
	# gegenüber ein schmales Regal mit Nudeln, Dosen, Ketchup
	for y: float in [1.15, 1.5]:
		b.box(Vector3(0.15, 0.02, 0.72), Vector3(B.FLAT_X0 + 0.09, Y + y, -2.62), BROWN)
		for i in 7:
			var h := rng.randf_range(0.1, 0.24)
			b.box(Vector3(0.08, h, rng.randf_range(0.05, 0.085)), Vector3(B.FLAT_X0 + 0.09, Y + y + 0.01 + h * 0.5, -2.92 + i * 0.1), RoomProps.pick(rng, RoomProps.PRODUCTS))
	RoomProps.clock(b, Vector3(3.95, Y + 1.98, -1.475), PI, 0.12)
	# Lampe: Leuchtstoffröhre
	b.box(Vector3(0.08, 0.05, 0.9), Vector3(3.3, B.FLAT_H - 0.03, -2.25), Color(0.85, 0.85, 0.83))
	_switch(b, Vector3(3.76, 1.3, -3.158), PI)
	_switch(b, Vector3(3.68, 1.3, -1.458), PI)


static func bath(b: RoomBatch) -> void:
	var cer := Color(0.93, 0.94, 0.93)
	# Waschbecken links, Spiegel, Ablage, Handtuch
	b.push(Vector3(B.FLAT_X0 + 0.02, Y, -0.62), PI * 0.5)
	b.box(Vector3(0.42, 0.13, 0.32), Vector3(0, 0.82, 0.16), cer)
	b.box(Vector3(0.32, 0.012, 0.2), Vector3(0, 0.888, 0.18), cer.darkened(0.18))
	b.cyl(0.05, 0.06, 0.74, Vector3(0, 0.02, 0.1), cer.darkened(0.05), 0.0, 8)
	b.cyl(0.012, 0.012, 0.1, Vector3(0, 0.885, 0.05), Color(0.75, 0.76, 0.78), 0.0, 6)
	b.box(Vector3(0.018, 0.018, 0.1), Vector3(0, 0.98, 0.09), Color(0.75, 0.76, 0.78))
	b.box(Vector3(0.4, 0.55, 0.015), Vector3(0, 1.5, 0.008), Color(0.42, 0.52, 0.56), 0.25)
	b.box(Vector3(0.44, 0.02, 0.1), Vector3(0, 1.17, 0.05), Color(0.8, 0.82, 0.82))
	b.cyl(0.025, 0.028, 0.08, Vector3(-0.13, 1.18, 0.05), Color(0.35, 0.6, 0.75), 0.0, 8)
	b.box(Vector3(0.008, 0.13, 0.008), Vector3(-0.13, 1.25, 0.05), Color(0.8, 0.2, 0.2))
	b.box(Vector3(0.1, 0.03, 0.03), Vector3(0.1, 1.195, 0.05), Color(0.9, 0.9, 0.95))
	b.box(Vector3(0.3, 0.05, 0.05), Vector3(0, 1.84, 0.04), Color(1.0, 0.93, 0.8), 1.7)
	b.pop()
	b.box(Vector3(0.02, 0.5, 0.26), Vector3(B.FLAT_X0 + 0.03, Y + 1.15, -1.12), Color(0.2, 0.42, 0.5))
	# Dusche rechts: Wanne, Stange, Vorhang halb offen, Brause, Abfluss
	b.box(Vector3(0.8, 0.1, 1.06), Vector3(3.98, Y + 0.05, -0.8), cer)
	b.box(Vector3(0.7, 0.012, 0.96), Vector3(3.98, Y + 0.1, -0.8), cer.darkened(0.1))
	b.cyl(0.04, 0.04, 0.012, Vector3(3.98, Y + 0.105, -0.8), Color(0.5, 0.5, 0.52), 0.0, 8)
	b.box(Vector3(0.025, 0.025, 1.08), Vector3(3.6, Y + 2.02, -0.8), Color(0.8, 0.8, 0.82))
	for i in 5:
		b.box(Vector3(0.03 + 0.03 * (i % 2), 1.75, 0.075), Vector3(3.6, Y + 1.12, -1.28 + i * 0.07), Color(0.6, 0.78, 0.8).lightened(0.1 * (i % 2)))
	b.box(Vector3(0.05, 0.12, 0.16), Vector3(4.365, Y + 1.1, -0.8), Color(0.75, 0.76, 0.78))
	b.cyl(0.012, 0.012, 1.0, Vector3(4.36, Y + 1.1, -0.62), Color(0.75, 0.76, 0.78), 0.0, 6)
	b.box(Vector3(0.2, 0.02, 0.02), Vector3(4.27, Y + 2.08, -0.62), Color(0.75, 0.76, 0.78))
	b.cyl(0.07, 0.05, 0.04, Vector3(4.15, Y + 2.04, -0.62), Color(0.7, 0.71, 0.73), 0.0, 10)
	for i in 3:
		b.box(Vector3(0.05, 0.17 - i * 0.02, 0.05), Vector3(4.34, Y + 0.19, -1.18 + i * 0.08), [Color(0.2, 0.5, 0.3), Color(0.85, 0.5, 0.15), Color(0.9, 0.9, 0.92)][i])
	b.box(Vector3(0.6, 0.02, 0.4), Vector3(3.15, Y + 0.01, -0.85), Color(0.24, 0.36, 0.42))         # Badematte
	b.solid(Vector3(0.8, 0.04, 1.06), Vector3(3.98, Y + 0.02, -0.8))          # flach: Man kann in die Dusche treten


## Eingang: Garderobe, Schuhe, Sicherungskasten, Kasten Wasser.
static func entry(b: RoomBatch) -> void:
	var z := B.BACK_Z
	b.box(Vector3(1.1, 0.1, 0.03), Vector3(3.5, Y + 1.72, z + 0.02), BROWN)
	for i in 5:
		b.box(Vector3(0.02, 0.05, 0.07), Vector3(3.08 + i * 0.21, Y + 1.7, z + 0.06), Color(0.7, 0.7, 0.72))
	b.box(Vector3(0.4, 0.85, 0.14), Vector3(3.12, Y + 1.24, z + 0.12), Color(0.1, 0.1, 0.12))
	b.box(Vector3(0.36, 0.7, 0.13), Vector3(3.55, Y + 1.32, z + 0.11), Color(0.3, 0.33, 0.2))
	b.box(Vector3(0.14, 0.14, 0.12), Vector3(3.92, Y + 1.66, z + 0.1), Color(0.6, 0.12, 0.1))
	for i in 3:
		for s: float in [-0.055, 0.055]:
			b.box(Vector3(0.09, 0.05, 0.27), Vector3(3.0 + i * 0.3 + s, Y + 0.025, z + 0.22), [Color(0.85, 0.85, 0.82), Color(0.16, 0.12, 0.1), Color(0.15, 0.2, 0.4)][i])
			b.box(Vector3(0.085, 0.07, 0.16), Vector3(3.0 + i * 0.3 + s, Y + 0.08, z + 0.17), [Color(0.15, 0.4, 0.3), Color(0.2, 0.15, 0.12), Color(0.8, 0.8, 0.82)][i])
	b.box(Vector3(0.05, 0.4, 0.32), Vector3(B.FLAT_X0 + 0.025, Y + 1.7, -4.5), Color(0.82, 0.82, 0.8))
	b.box(Vector3(0.09, 0.055, 0.005), Vector3(4.2, Y + 1.5, z + 0.004), Color(0.95, 0.94, 0.9))
	b.sphere(0.12, Vector3(3.4, B.FLAT_H - 0.08, -4.0), Color(1.0, 0.92, 0.76), Vector3(1, 0.7, 1), 1.0, 10, 5)


## Dinge aus den Modellen von `finds` und Schilder: kleine Schritte für den Haupt-Thread (teilen sich dort einen Speicher).
static func extras(root: Node3D) -> Array[Callable]:
	return [
		func() -> void: HomeBuilder.litter(root, "home_room", ROOM_LITTER, 26.0),
		func() -> void: HomeBuilder.litter(root, "home_kitchen", KITCHEN_LITTER, 20.0),
		func() -> void:
			_poster(root, "w_poster2", Vector3(B.ROOM_X0 + 0.006, 1.7, -1.35), PI * 0.5, 1.0)
			_poster(root, "w_poster5", Vector3(B.ROOM_X0 + 0.006, 1.62, -2.35), PI * 0.5, 0.9)
			_poster(root, "w_poster6", Vector3(B.END_X - 0.006, 1.8, -3.7), -PI * 0.5, 1.0)
			HomeBuilder.text(root, "MIETE!!", Vector3(B.END_X - 0.014, 1.52, -1.52), -PI * 0.5, 0.0009, Color(0.1, 0.1, 0.12)),
	]
