class_name HomeBad
extends RefCounted
## Einrichtung des Bads.
## Modelle: tools/home_bad.py -> assets/home/kueche.glb (docs/wohnung.md). `m` stellt Modelle auf (ShopModels), `b` sammelt nur noch Körper.

const B := preload("res://scripts/home/home_balance.gd")
const Y := HomeBalance.FLOOR_Y
## Küche und Bad sind in eigenen Maßen gezeichnet und stehen um 90° gedreht im Haus (HomeRooms.at_kitchen): x von der Wand mit der Zeile (KX0)
## zur Fensterwand (KX1), z von der Tür zum Zimmer (KZ1) zur Wand mit der Badtür (KZ0), dahinter das Bad (TZ1 bis TZ0).
const KX0 := HomeRooms.KX0
const KX1 := HomeRooms.KX1
const KZ1 := HomeRooms.KZ1
const KZ0 := HomeRooms.KZ0
const TZ1 := HomeRooms.TZ1
const TZ0 := HomeRooms.TZ0
const TILE := 0.01                       # Dicke der Fliesen an der Wand


static func fill(m: ShopModels, _b: RoomBatch) -> void:
	# Waschbecken der Tür gegenüber, Ablage, Spiegel, Schalter
	m.push(Vector3(27.0, Y, TZ0 + TILE))
	m.put("wb_waschbecken", Vector3.ZERO)
	m.put("wb_seifen", Vector3(0, 0.8615, 0))
	m.put("wb_ablage", Vector3(0, 1.14, 0))
	m.put("wb_spiegel", Vector3(0, 1.6, 0))
	m.put("wb_schalter", Vector3(0.34, 1.32, 0))
	m.pop()
	# gefliester Rohrkasten in der Ecke, links davor das petrolfarbene Handtuch am Haken
	m.put("wb_rohrkasten", Vector3(27.5, Y, TZ0 + 0.002))
	m.put("wb_handtuch", Vector3(27.375, Y + 1.17, TZ0 + TILE))
	# rechts an der Außenwand: Hängeschrank, darunter Wasseranschluss, Treteimer, grüne Kehrschaufel
	m.push(Vector3(KX1 - TILE, Y, -4.92), -PI * 0.5)       # Front nach −x; längs: +x' = −z … gespiegelt, −x' = Waschbecken
	m.put("wb_haengeschrank", Vector3.ZERO)
	m.put("wb_wasseranschluss", Vector3.ZERO)
	m.put("wb_eckventil", Vector3(-0.12, 0.98, 0))
	m.put("wb_treteimer", Vector3(-0.42, 0, 0.24), 0.5)
	m.put("wb_besen", Vector3.ZERO)
	m.pop()
	# Heizkörper mit rot-weißem Badetuch
	m.push(Vector3(27.74, Y, TZ1 - 0.1), PI)
	m.put("wb_heizkoerper", Vector3.ZERO, 0.0, {"solid": true})
	m.put("wb_badetuch", Vector3.ZERO)
	m.pop()
	# Dusche über die ganze linke Schmalseite: Wanne auf einem Sockel, Schiebetüren in Alu, rechts übereinander geschoben
	m.push(Vector3(KX0, Y, (TZ0 + TZ1) * 0.5))
	m.put("wb_duschwanne", Vector3.ZERO)
	m.put("wb_duschtuer", Vector3.ZERO, 0.0, {"solid": true})
	m.put("wb_brause", Vector3.ZERO)
	m.pop()
	# WC, Papierhalter gegenüber, Durchlauferhitzer darüber, Matte, Türkeil
	m.put("wb_wc", Vector3(26.4, Y, TZ0 + TILE), 0.0, {"solid": true})
	m.put("wb_papierhalter", Vector3(26.22, Y + 0.735, TZ1 - TILE), PI)
	m.put("wb_boiler", Vector3(26.3, Y + 1.75, TZ0 + TILE))
	m.put("wb_matte", Vector3(27.0, Y, -4.95), 0.06)
	m.put("wb_keil", Vector3(26.16, Y, -4.14), 1.2)


## Leuchte des Raums; `on`: leuchtet selbst.
static func lamp(m: ShopModels, _b: RoomBatch, on: bool) -> void:
	m.put("wb_leuchte_" + ("an" if on else "aus"), Vector3(27.0, 2.36, TZ0 + TILE))
