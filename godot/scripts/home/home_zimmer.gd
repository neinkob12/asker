class_name HomeZimmer
extends RefCounted
## Einrichtung des Zimmers in den Maßen der Wohnung (HomeBalance.FLAT): Schrankwand, Bett, Schreibtisch, Dinge am Fenster in der Schräge.
## Modelle: tools/home_zimmer.py -> assets/home/zimmer.glb (docs/wohnung.md). `m` stellt Modelle auf (ShopModels), `b` sammelt nur noch Körper.

const B := preload("res://scripts/home/home_balance.gd")
const Y := HomeBalance.FLOOR_Y
const SOLID := {"solid": true}


static func fill(m: ShopModels, b: RoomBatch) -> void:
	_wardrobe(m, b)
	m.put("wz_bett", Vector3(20.75, Y, -1.53), 0.0, SOLID)
	_desk(m)
	_window(m)
	# Klamotten: Haufen zwischen Bett und Tür, zwei Shirts und eines einzeln, Schuhe an der Wohnungstür
	m.put("wz_kleiderhaufen", Vector3(21.95, Y, -1.3))
	m.put("wz_shirt_paar", Vector3(21.66, Y, 0.38), 0.4)
	m.put("wz_shirt_schwarz", Vector3(24.2, Y, 0.5), 2.0)
	m.put("wz_turnschuhe", Vector3(23.445, Y, 1.8))
	m.put("wz_rucksack", Vector3(24.86, Y, -0.1), -(PI * 0.5 + 0.5))
	m.put("wz_metallkiste", Vector3(20.24, Y, 0.2), PI * 0.5, SOLID)
	m.put("wz_wandregal", Vector3(20.0, 1.42, 0.95), PI * 0.5)
	m.put("wz_lichtschalter", Vector3(21.85, 1.3, B.ROOM_Z1), PI)


## Weiße Schrankwand: links Spiegel über einer Kommode, drei Türen, die rechte offen; obenauf Fernseher, Säge und Koffer; davor Klappstühle.
static func _wardrobe(m: ShopModels, _b: RoomBatch) -> void:
	m.push(Vector3(21.76, Y, -2.39))
	m.put("wz_kommode", Vector3.ZERO, 0.0, SOLID)
	m.put("wz_kommode_kram", Vector3(0, 0.66, 0))
	m.put("wz_spiegel", Vector3(0, 0.66, B.ROOM_Z0 + 2.39))
	m.pop()
	m.push(Vector3(23.27, Y, -2.32))
	m.put("wz_schrank", Vector3.ZERO, 0.0, SOLID)
	m.put("wz_schrank_inhalt", Vector3.ZERO)
	m.put("wz_fernseher", Vector3(-0.42, 2.08, 0.02), 0.12)
	m.put("wz_kappsaege", Vector3(0.52, 2.08, 0.0), -0.3)
	m.put("wz_werkzeugkoffer", Vector3(1.0, 2.08, -0.05))
	m.pop()
	# lehnen mit der Oberkante an den Türen (z = -2.045)
	m.put("wz_klappstuhl_hell", Vector3(23.0, Y, -2.043), 0.0)
	m.put("wz_klappstuhl_dunkel", Vector3(23.42, Y, -2.043), 0.0)
	m.put("wz_tritt", Vector3(24.8, Y, -2.34), 0.0, SOLID)


## Schreibtisch rechts neben der Wohnungstür (von innen gesehen); gesessen wird zum Zimmer hin, der Tisch schaut deshalb nach -z.
static func _desk(m: ShopModels) -> void:
	m.push(Vector3(20.87, Y, 1.66), PI)
	m.put("wz_schreibtisch", Vector3.ZERO, 0.0, SOLID)
	m.put("wz_monitor", Vector3(0, 0.758, -0.18))
	m.put("wz_tastatur", Vector3(0, 0.758, 0))
	m.put("wz_rechner", Vector3(0.56, 0, -0.05))
	for x: float in [-0.62, 0.62]:
		m.put("wz_box", Vector3(x, 0.758, -0.18))
	m.pop()
	m.put("wz_drehstuhl", Vector3(20.97, Y, 0.9), 0.3, SOLID)


## Fenster in der Schräge: helle Vorhänge zur Seite gezogen, Heizkörper, Krempel auf der Bank. x läuft an der Wand entlang, das Zimmer liegt bei -z.
static func _window(m: ShopModels) -> void:
	m.push(Vector3(B.SLANT.x, 0, B.SLANT.y), PI * 0.25)
	var mid := B.SLANT_LEN * 0.5
	m.put("wz_vorhang", Vector3(mid, 3.1, 0), PI)
	m.put("wz_heizkoerper", Vector3(mid, Y, 0), PI)
	m.put("wz_fensterbank", Vector3(mid, 1.009, 0.03), PI)
	m.pop()


## Leuchte des Raums; `on`: leuchtet selbst.
static func lamp(m: ShopModels, _b: RoomBatch, on: bool) -> void:
	m.put("wz_korblampe_an" if on else "wz_korblampe_aus", Vector3(22.75, B.FLAT_H, -0.2))
