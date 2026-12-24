class_name HomeZimmer
extends RefCounted
## Einrichtung des Zimmers in den Maßen der Wohnung (HomeBalance.FLAT): Schrankwand, Bett, Schreibtisch, Dinge am Fenster in der Schräge.
## Modelle: tools/home_zimmer.py -> assets/home/zimmer.glb (docs/wohnung.md). `m` stellt Modelle auf (ShopModels), `b` sammelt nur noch Körper.

const B := preload("res://scripts/home/home_balance.gd")
const Y := HomeBalance.FLOOR_Y
const FLAT := {"shadow": false}                # liegt flach: kein Schattenfleck darunter


static func fill(m: ShopModels, b: RoomBatch) -> void:
	_wardrobe(m, b)
	_solid(m, b, "wz_bett", Vector3(20.75, Y, -1.53), 0.0)
	_desk(m, b)
	_window(m)
	# Klamotten: Haufen zwischen Bett und Tür, zwei Shirts und eines einzeln, Schuhe an der Wohnungstür
	m.put("wz_kleiderhaufen", Vector3(21.95, Y, -1.3), 0.0, FLAT)
	m.put("wz_shirt_paar", Vector3(22.86, Y, -1.45), 0.4, FLAT)
	m.put("wz_shirt_schwarz", Vector3(24.2, Y, 0.5), 2.0, FLAT)
	m.put("wz_turnschuhe", Vector3(23.445, Y, 1.8))
	m.put("wz_rucksack", Vector3(22.58, Y, -2.02), PI + 0.15)
	m.put("wz_kleiderstaender", Vector3(24.90, Y, -0.36), PI * 0.5)
	_solid(m, b, "wz_metallkiste", Vector3(20.24, Y, 0.2), PI * 0.5)
	_solid(m, b, "wz_regal", Vector3(20.205, Y, 0.97), PI * 0.5)
	m.put("wz_lichtschalter", Vector3(21.85, 1.3, B.ROOM_Z1), PI)


## Möbel mit Körper, `pos` in Metern der Wohnung (nicht innerhalb von `m.push`). Der Körper geht direkt in `b`: Dort steckt `FLAT` schon drin.
static func _solid(m: ShopModels, b: RoomBatch, key: String, pos: Vector3, yaw := 0.0) -> void:
	m.put(key, pos, yaw)
	b.push(pos, yaw)
	for q: Array in m.info(key).get("solids", []):
		b.solid(Vector3(float(q[3]), float(q[4]), float(q[5])), Vector3(float(q[0]), float(q[1]), float(q[2])))
	b.pop()


## Weiße Schrankwand: links schmaler Spiegel über einer Kommode, drei Türen, die rechte offen; obenauf Bildschirm und Säge; davor drei Klappstühle.
static func _wardrobe(m: ShopModels, b: RoomBatch) -> void:
	_solid(m, b, "wz_kommode", Vector3(22.645, Y, -2.368))
	m.push(Vector3(22.645, Y, -2.368))
	m.put("wz_kommode_kram", Vector3(0, 0.56, 0.02))
	m.put("wz_spiegel", Vector3(0.03, 0.56, B.ROOM_Z0 + 2.368))
	m.pop()
	_solid(m, b, "wz_schrank", Vector3(23.70, Y, -2.303))
	m.push(Vector3(23.70, Y, -2.303))
	m.put("wz_fernseher", Vector3(-0.30, 2.01, 0.06), 0.06)
	m.put("wz_kappsaege", Vector3(0.40, 2.01, 0.02), -0.12)
	m.pop()
	# hintereinander an den Türen (z = -2.014)
	m.put("wz_klappstuhl_dunkel", Vector3(23.67, Y, -2.012))
	m.put("wz_klappstuhl_hell", Vector3(23.60, Y, -1.925))
	m.put("wz_klappstuhl_dunkel", Vector3(23.84, Y, -1.838), -0.03)
	_solid(m, b, "wz_tritt", Vector3(24.8, Y, -2.34), 0.0)


## Schreibtisch rechts neben der Wohnungstür (von innen gesehen): Man sitzt mit dem Gesicht zur Wand, rechts Maus und Regal. Darüber der große Fernseher.
static func _desk(m: ShopModels, b: RoomBatch) -> void:
	_solid(m, b, "wz_schreibtisch", Vector3(20.87, Y, 1.66), PI)
	m.push(Vector3(20.87, Y, 1.66), PI)
	m.put("wz_monitor", Vector3(-0.20, 0.758, -0.15), 0.06)
	m.put("wz_monitor2", Vector3(0.40, 0.758, -0.145), -0.42)
	m.put("wz_rechner", Vector3(0.10, 0.758, -0.235))
	m.put("wz_tastatur", Vector3(0, 0.758, 0))
	m.put("wz_maus", Vector3(0.355, 0.7602, 0.15), 0.1)
	m.put("wz_tisch_kram", Vector3(0, 0.758, 0))
	m.put("wz_wandschirm", Vector3(-0.05, 1.78, -0.34))
	m.pop()
	_solid(m, b, "wz_drehstuhl", Vector3(20.97, Y, 0.9), 0.3)


## Fenster in der Schräge: helle Vorhänge zur Seite gezogen, Heizkörper, Krempel auf der Bank. x läuft an der Wand entlang, das Zimmer liegt bei -z.
static func _window(m: ShopModels) -> void:
	m.push(Vector3(B.SLANT.x, 0, B.SLANT.y), PI * 0.25)
	var mid := B.SLANT_LEN * 0.5
	m.put("wz_vorhang", Vector3(mid, 3.1, 0), PI)
	m.put("wz_heizkoerper", Vector3(mid, Y, 0), PI)
	m.put("wz_fensterbank", Vector3(mid, 1.009, -0.06), PI)
	m.pop()


## Leuchte des Raums; `on`: leuchtet selbst.
static func lamp(m: ShopModels, _b: RoomBatch, on: bool) -> void:
	m.put("wz_korblampe_an" if on else "wz_korblampe_aus", Vector3(22.75, B.FLAT_H, -0.2))
