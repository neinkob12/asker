class_name HomeKueche
extends RefCounted
## Einrichtung der Küche.
## Modelle: tools/home_kueche.py -> assets/home/kueche.glb (docs/wohnung.md). `m` stellt Modelle auf (ShopModels), `b` sammelt nur noch Körper.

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
const COUNTER := Vector3(25.56, Y, -1.88)          # Mitte der Zeile
const WALL := -0.31                      # Wand hinter der Zeile, davor 12 mm Fliesen
const TILE := -0.298
const TOP := 0.9                         # Oberkante der Arbeitsplatte
const STOVE := -0.59                     # Mitte des Herds
const TABLE := 0.7575                    # Oberkante des Tischs: Darauf steht das Kleinzeug aus HomeRooms
const CEILING := 3.26                    # Decke der Küche
const LAMP := Vector3(27.6, Y + 2.35, KZ1)


static func fill(m: ShopModels, _b: RoomBatch) -> void:
	_counter(m)
	# --- Wand zwischen Zeile und Badtür: Topflappen und gestreiftes Geschirrtuch am Haken, darüber zwei Pfannen
	m.put("wk_topflappen", Vector3(26.1, Y + 1.5, KZ0))
	m.put("wk_geschirrtuch", Vector3(26.3, Y + 1.5, KZ0))
	m.put("wk_hakenpfanne0", Vector3(26.09, Y + 1.98, KZ0))
	m.put("wk_hakenpfanne1", Vector3(26.33, Y + 1.98, KZ0))
	# --- Tisch am Fenster, voll (die Flaschen, Dosen und Gläser dazwischen stehen in HomeRooms.KITCHEN_LITTER); Bürostuhl, Bugholzstuhl
	m.push(Vector3(27.46, Y, -2.42))
	m.put("wk_tisch", Vector3.ZERO, 0.0)
	m.put("wk_teller_klein0", Vector3(-0.05, TABLE, 0.1), 0.4)
	m.put("wk_teller_klein1", Vector3(0.22, TABLE, 0.2))
	m.put("wk_lappen_rosa", Vector3(-0.345, TABLE, 0.075), 0.2)
	m.put("wk_riegel", Vector3(-0.18, TABLE, 0.24), 0.15)
	m.put("wk_holzkiste", Vector3(0.435, TABLE, 0.12), 0.06)
	m.pop()
	m.put("wk_buerostuhl", Vector3(27.6, Y, -3.24), -0.3, {"solid": true})
	m.put("wk_bugholzstuhl", Vector3(27.39, Y, -1.72), PI - 0.12, {"solid": true})
	m.put("wk_fensterbank", Vector3(27.97, 1.0575, -3.15), -PI * 0.5)
	# --- Sonnenuntergang am Meer (zwischen Fenster und Kühlschrank)
	m.put("wk_bild_meer", Vector3(KX1, 1.75, -1.55), -PI * 0.5)
	# --- schwarzer Kühlschrank mit Karten und Zetteln, obenauf Pflanzen und Kartons (den Körper stellt der Ort „fridge“)
	m.push(Vector3(27.74, Y, -0.92), -PI * 0.5)
	m.put("wk_kuehlschrank", Vector3.ZERO)
	m.put("wk_kuehlpflanzen", Vector3(0.06, 1.84, 0.13))
	m.put("wk_kartons", Vector3(-0.13, 1.84, -0.13))
	m.pop()
	# --- grüne Klappkiste mit Grünzeug
	m.push(Vector3(27.835, Y, -1.5), 0.04)
	m.put("wk_klappkiste", Vector3.ZERO, 0.0, {"solid": true})
	for q: Array in [[-0.09, 0.05, 0.4], [0.08, -0.05, 2.1], [0.09, 0.08, 4.0]]:
		m.put("salatkopf", Vector3(q[0], 0.0135, q[1]), q[2], {"shadow": false})
	m.pop()
	# --- Wandleuchte (wirft den gelben Kegel an die Decke) und Lichtschalter neben beiden Türen
	m.put("wk_wandleuchte", LAMP, PI)
	m.put("wk_schalter", Vector3(27.2, 1.3, KZ1), PI)
	m.put("wk_schalter", Vector3(27.45, 1.3, KZ0), 0.0)


## Zeile an der linken Wand, wenn man reinkommt. Front nach +x; längs: +x' = −z (links die Wand mit der Zimmertür, rechts die mit der Badtür).
static func _counter(m: ShopModels) -> void:
	m.push(COUNTER, PI * 0.5)
	m.put("wk_unterschraenke", Vector3.ZERO)
	m.put("wk_arbeitsplatte", Vector3.ZERO)
	m.put("wk_herd", Vector3(STOVE, 0, 0))
	m.put("wk_kochfeld", Vector3(STOVE, TOP, 0.01))
	m.put("wk_fritteuse", Vector3(STOVE - 0.1, TOP + 0.0072, -0.08), 0.1)
	m.put("wk_blaue_packung", Vector3(STOVE + 0.17, TOP + 0.0072, -0.14))
	m.put("wk_stieltopf", Vector3(STOVE + 0.17, TOP + 0.0072, 0.12), -0.35)
	m.put("wk_dose", Vector3(STOVE - 0.36, TOP, 0.16), 0.3)
	# links am Türende: Wasserkocher, Eierkarton, Filterschachtel, fünf Flaschen; darüber die Mikrowelle auf ihrem Brett
	m.put("wk_wasserkocher", Vector3(-1.13, TOP, -0.05), 0.25)
	m.put("wk_eierkarton", Vector3(-1.12, TOP, 0.17), 0.05)
	m.put("wk_filterschachtel", Vector3(-0.965, TOP, 0.03), -0.3)
	m.put("wk_eckflaschen", Vector3(-1.07, TOP, -0.225))
	m.put("wk_steckdosen", Vector3.ZERO)
	m.put("wk_mikrowelle", Vector3(-1.098, 1.66, WALL))
	m.put("pflanze_klein", Vector3(-1.13, 1.9525, -0.13), 0.6)
	m.put("wk_fliesenbild0", Vector3(-1.17, 1.4, TILE))
	m.put("wk_fliesenbild1", Vector3(-0.95, 1.28, TILE))
	# Mitte: Küchenrollen, bunte Tüten, Teller, Gewürzleisten
	m.put("wk_kuechenrolle", Vector3(-0.2, TOP, 0.06), 0.5)
	m.put("wk_kuechenrolle", Vector3(-0.09, TOP, 0.14), 2.2, {"scale": Vector3(0.9, 1.0, 0.9)})
	m.put("wk_tueten", Vector3(0.14, TOP, 0.03))
	m.put("wk_teller_broetchen", Vector3(0.44, TOP, 0.17))
	m.put("wk_gewuerze0", Vector3(0.2, 1.18, TILE))
	m.put("wk_gewuerze1", Vector3(0.2, 1.35, TILE))
	# Spüle rechts an der Wand mit Pfanne, Abtropfgitter, Spülmittel
	m.put("wk_spuele", Vector3(1.48, TOP, -0.025))
	m.put("wk_pfanne", Vector3(1.585, TOP - 0.135, 0.03), 0.35, {"roll": -0.55, "shadow": false})
	m.put("wk_abtropf", Vector3(1.235, TOP + 0.004, -0.03))
	m.put("wk_spuelzeug", Vector3(1.80, TOP + 0.004, -0.2), 0.2)
	# Haube, darüber das Brett mit Flaschen und Packungen, rechts der viertürige Hängeschrank
	m.put("wk_haube", Vector3(STOVE, 1.605, WALL))
	m.put("wk_wandbrett", Vector3(STOVE + 0.12, 1.865, WALL))
	m.put("wk_brettflaschen", Vector3(STOVE + 0.12, 1.865, -0.165))
	m.put("wk_oberschrank", Vector3(0.94, 1.59, WALL))
	m.put("wk_keksdose", Vector3(0.75, 2.33, -0.12), 0.3)
	m.pop()


## Leuchte des Raums; `on`: leuchtet selbst.
static func lamp(m: ShopModels, _b: RoomBatch, on: bool) -> void:
	var state := "an" if on else "aus"
	m.push(COUNTER, PI * 0.5)
	m.put("wk_haubenlicht_" + state, Vector3(STOVE, 1.605, WALL + 0.402))
	m.pop()
	m.put("wk_wandlicht_" + state, LAMP, PI)
	m.put("wk_deckenlampe_" + state, Vector3((KX0 + KX1) * 0.5, CEILING, (KZ0 + KZ1) * 0.5))
