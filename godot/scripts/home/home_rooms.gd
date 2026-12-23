class_name HomeRooms
extends RefCounted
## Einrichtung der Wohnung (Auftrag 56, Runde 3 nach einem Video des Spielers): Zimmer mit Schrankwand, Schreibtisch und Bett, Küche mit
## Schachbrettboden, Bad. Kleinteile je Raum in einem Netz (RoomBatch), Pfand und Müll aus den Modellen des Systems `finds`.
## Benutzbares meldet `spots` dem System: Name -> [Größe, Mitte]. Alles in lokalen Metern (HomeBalance).

const B := preload("res://scripts/home/home_balance.gd")
const Y := HomeBalance.FLOOR_Y
const WHITE := Color(0.91, 0.91, 0.89)
const BLACK := Color(0.07, 0.07, 0.075)
const CHROME := Color(0.72, 0.73, 0.75)
const BEECH := Color(0.66, 0.5, 0.34)
## Küche und Bad sind in eigenen Maßen gezeichnet und stehen um 90° gedreht im Haus (`at_kitchen`): x von der Wand mit der Zeile (KX0) zur
## Fensterwand (KX1), z von der Tür zum Zimmer (KZ1) zur Wand mit der Badtür (KZ0), dahinter das Bad (TZ1 bis TZ0).
const KX0 := 25.25
const KX1 := 28.05
const KZ1 := -0.55
const KZ0 := -3.85
const TZ1 := -4.0
const TZ0 := -5.65

## Feste, benutzbare Dinge: Name -> [Größe, Mitte] (die Form steht auch als Kollision)
const SPOTS := {
	"bed": [Vector3(1.46, 0.6, 2.08), Vector3(20.75, Y + 0.3, -1.53)],
	"pc": [Vector3(1.6, 1.25, 0.66), Vector3(20.87, Y + 0.625, 1.66)],
	"stash": [Vector3(2.36, 2.1, 0.55), Vector3(23.27, Y + 1.05, -2.32)],
	"weapons": [Vector3(0.42, 0.42, 0.8), Vector3(20.24, Y + 0.21, 0.2)],
	"clothes": [Vector3(0.8, 0.3, 0.8), Vector3(21.95, Y + 0.15, -1.3)],
	"fridge": [Vector3(0.6, 1.85, 0.62), Vector3(25.62, Y + 0.925, -0.08)],
	"kitchen": [Vector3(3.26, 0.92, 0.6), Vector3(26.91, Y + 0.46, -2.26)],
	"shower": [Vector3(0.4, 1.1, 0.08), Vector3(29.45, Y + 1.3, -2.51)],
	"sink": [Vector3(0.42, 0.3, 0.52), Vector3(30.12, Y + 0.76, -0.82)],
	"light_room": [Vector3(0.22, 0.22, 0.03), Vector3(21.85, 1.3, 1.98)],
	"light_kitchen": [Vector3(0.03, 0.22, 0.22), Vector3(25.27, 1.3, -0.62)],
	"light_bath": [Vector3(0.03, 0.22, 0.22), Vector3(28.53, 1.3, -0.37)],
}
## Leere Flaschen: Lage der einzelnen Stücke im Zimmer (Reihenfolge wie HomeBalance.PFAND_CENT), unter dem Fenster und neben dem Schreibtisch
const BOTTLES := [Vector3(23.95, 0.16, 1.45), Vector3(24.1, 0.16, 1.28), Vector3(24.26, 0.16, 1.18), Vector3(24.38, 0.16, 1.0), Vector3(24.55, 0.16, 0.86),
		Vector3(21.82, 0.16, 1.85), Vector3(21.94, 0.16, 1.72), Vector3(21.8, 0.16, 1.62)]
const BOTTLE_MODELS := ["bottle_brown_stand", "bottle_pet", "bottle_pet", "bottle_green_stand", "bottle_brown_stand", "bottle_pet", "bottle_brown_stand", "bottle_green_stand"]

const ROOM_LITTER := [
		["can2_stand", Vector3(21.5, Y + 0.76, 1.52), 1.0, 1.0], ["glass_stand", Vector3(20.2, Y + 0.76, 1.6), 0.0, 1.0], ["cigpack", Vector3(20.4, Y + 0.76, 1.46), 0.6, 1.0],
		["news_ball", Vector3(21.9, Y, 0.85), 0.4, 1.0], ["receipt", Vector3(23.6, Y + 0.008, 0.9), 0.8, 1.0], ["pizza_shut", Vector3(20.3, Y, 0.92), 0.2, 1.0],
		["pizza_shut", Vector3(20.32, Y + 0.045, 0.9), 0.5, 1.0], ["bag_white", Vector3(21.75, Y, -0.25), 1.4, 1.0]]
const KITCHEN_LITTER := [["can0_stand", Vector3(27.29, Y + 0.76, -0.81), 0.0, 1.0], ["can2_stand", Vector3(26.86, Y + 0.76, -0.28), 1.0, 1.0], ["bottle_brown_stand", Vector3(27.16, Y + 0.76, -0.11), 0.0, 1.0],
			["bottle_brown_stand", Vector3(26.94, Y + 0.76, 0.09), 0.0, 1.0], ["bottle_green_stand", Vector3(27.36, Y + 0.76, 0.01), 0.0, 1.0], ["glass_stand", Vector3(26.94, Y + 0.76, -0.68), 0.0, 1.0],
			["glass_stand", Vector3(27.40, Y + 0.76, -0.43), 0.0, 1.0], ["cup_stand", Vector3(27.38, Y + 0.76, -0.21), 0.0, 1.0], ["napkin", Vector3(27.12, Y + 0.77, -0.53), 0.5, 1.0],
			["cigpack", Vector3(27.26, Y + 0.76, -0.61), 0.9, 1.0], ["lighter", Vector3(27.14, Y + 0.76, -0.71), 1.2, 1.0], ["can3_stand", Vector3(27.30, Y + 0.9, -2.10), 0.0, 1.0]]


## Von den Maßen der Küche in die des Hauses
static func at_kitchen(v: Vector3) -> Vector3:
	return Vector3(B.KITCHEN_X0 - (v.z - KZ1), v.y, B.KITCHEN_Z0 + v.x - KX0)


## Ort und Größe eines benutzbaren Dings im Haus: [Größe, Mitte]
static func spot(id: String) -> Array:
	var e: Array = SPOTS[id]
	return [(B.FLAT.basis * (e[0] as Vector3)).abs(), B.FLAT * (e[1] as Vector3)]


static func bottle(i: int) -> Vector3:
	return B.FLAT * (BOTTLES[i] as Vector3)


## Kleinteile aus den Maßen der Wohnung ins Haus
static func _placed(list: Array) -> Array:
	return list.map(func(e: Array) -> Array: return [e[0], B.FLAT * (e[1] as Vector3), float(e[2]) - PI * 0.5, e[3]])


static func _turn(b: RoomBatch) -> void:
	HomeBuilder.flat_push(b)
	b.push(at_kitchen(Vector3.ZERO), -PI * 0.5)


static func room(b: RoomBatch) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 56108
	HomeBuilder.flat_push(b)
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
	b.pop()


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


## Leuchten der drei Räume; `on`: leuchtet selbst.
static func shade(b: RoomBatch, key: String, on: bool) -> void:
	HomeBuilder.flat_push(b)
	match key:
		"room":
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
		"kitchen":
			b.box(Vector3(0.3, 0.02, 0.1), at_kitchen(Vector3(25.62, Y + 1.595, -1.29)), Color(1.0, 0.95, 0.82), 2.6 if on else 0.0)
			b.sphere(0.09, at_kitchen(Vector3(27.6, Y + 2.43, KZ1 - 0.3)), Color(1.0, 0.82, 0.45), Vector3(1, 0.8, 1), 1.6 if on else 0.0, 12, 8)
		"bath":
			b.cyl(0.2, 0.2, 0.07, at_kitchen(Vector3(27.0, B.BATH_H - 0.07, -5.2)), Color(1.0, 0.98, 0.94), 1.8 if on else 0.0, 24)
	b.pop()


static func kitchen(b: RoomBatch) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	_turn(b)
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


static func bath(b: RoomBatch) -> void:
	var cer := Color(0.95, 0.955, 0.95)
	_turn(b)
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
	b.pop()


## Lampen (Licht) der Räume: Name -> [OmniLight3D]
static func lamps(parent: Node3D) -> Dictionary:
	var warm := Color(1.0, 0.8, 0.58)
	return {
		"room": [_lamp(parent, B.FLAT * Vector3(22.75, 2.4, -0.2), warm, 1.6, 7.0, true), _lamp(parent, B.FLAT * Vector3(21.2, 2.2, -0.4), warm, 0.35, 3.6, false)],
		"screen": [_lamp(parent, B.FLAT * Vector3(20.87, 1.3, 1.25), Color(0.7, 0.78, 1.0), 0.4, 2.4, false)],
		"kitchen": [_lamp(parent, B.FLAT * at_kitchen(Vector3(26.7, 2.7, -2.2)), Color(1.0, 0.76, 0.42), 0.9, 4.6, true), _lamp(parent, B.FLAT * at_kitchen(Vector3(25.75, 1.62, -1.29)), Color(1.0, 0.95, 0.75), 0.4, 1.6, false),
				_lamp(parent, B.FLAT * at_kitchen(Vector3(27.6, 2.78, -0.95)), Color(1.0, 0.68, 0.14), 0.7, 1.7, false)],
		"bath": [_lamp(parent, B.FLAT * at_kitchen(Vector3(26.9, 2.35, -4.85)), Color(1.0, 0.98, 0.94), 0.8, 3.0, false)],
		"hall": [_lamp(parent, Vector3(19.5, 3.7, -2.4), Color(1.0, 0.8, 0.48), 1.3, 5.6, false)],
	}


static func _lamp(parent: Node3D, pos: Vector3, color: Color, energy: float, reach: float, shadow: bool) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.shadow_enabled = shadow
	l.shadow_bias = 0.08
	l.shadow_normal_bias = 2.0
	l.visible = false
	parent.add_child(l)
	return l


## Drinnen gilt nicht das Licht des Himmels: Sonden (Zimmer in drei Stücken, Küche mit Bad, Treppenhaus) mit eigener, dunkler Grundhelligkeit.
static func probes(parent: Node3D) -> Array[ReflectionProbe]:
	var corner := HomeBuilder.dark_room(parent, Vector3.ZERO, Vector3(B.SLANT_LEN, 3.6, 1.2), 0.3)          # Ecke an der Schräge
	corner.transform = HomeBuilder.slant_frame() * Transform3D(Basis.IDENTITY, Vector3(B.SLANT_LEN * 0.5, 1.7, -0.5))
	return [corner, HomeBuilder.dark_room(parent, B.FLAT * Vector3(21.8, 1.7, -0.35), Vector3(4.85, 3.6, 3.85), 0.3), HomeBuilder.dark_room(parent, B.FLAT * Vector3(24.45, 1.7, -1.05), Vector3(3.4, 3.6, 1.5), 0.3),
			HomeBuilder.dark_room(parent, B.FLAT * Vector3(27.85, 1.7, -1.17), Vector3(3.0, 3.6, 5.3), 0.3), HomeBuilder.dark_room(parent, Vector3(19.15, 2.2, -3.2), Vector3(3.9, 4.7, 5.7), 0.3)]


## Dinge aus den Modellen von `finds` und Schilder: kleine Schritte für den Haupt-Thread (teilen sich dort einen Speicher).
static func extras(root: Node3D) -> Array[Callable]:
	return [
		func() -> void: HomeBuilder.litter(root, "home_room", _placed(ROOM_LITTER), 26.0),
		func() -> void: HomeBuilder.litter(root, "home_kitchen", _placed(KITCHEN_LITTER), 20.0),
	]


## Alles fertig auf einmal, ohne das System (tools/shot_block.gd).
static func preview(node: Node3D, home: Dictionary, night: float) -> void:
	var sh := HomeShell.new()
	HomeBuilder.shell(sh, home)
	sh.commit(node, "Huelle")
	for f: Callable in [room, kitchen, bath]:
		var b := RoomBatch.new()
		f.call(b)
		print("  Dreiecke: ", b.triangles())
		HomeBuilder.batch_node(b, node, "Raum")
	var t := RoomBatch.new()
	HomeBuilder.trim(t, home)
	HomeBuilder.windows(node, t, home)
	HomeBuilder.batch_node(t, node, "Leisten")
	for k: String in ["room", "kitchen", "bath"]:
		var s := RoomBatch.new()
		shade(s, k, true)
		HomeBuilder.batch_node(s, node, "Leuchte", false)
	for c: Callable in extras(node):
		c.call()
	for i in BOTTLES.size():
		var mi := HomeBuilder.litter(node, "home_b_" + String(BOTTLE_MODELS[i]), [[BOTTLE_MODELS[i], Vector3.ZERO, 0.0, 1.0]], 18.0)
		if mi != null:
			mi.position = bottle(i)
	for p in probes(node):
		p.ambient_color_energy = lerpf(0.34, 0.13, night)
	var l := lamps(node)
	for k: String in l:
		for o: OmniLight3D in l[k]:
			o.visible = true
	(HomeBuilder.inner_doors(node)["kitchen"] as HomeDoor).set_open(true, true)
