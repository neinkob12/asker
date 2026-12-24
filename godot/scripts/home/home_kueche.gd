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
const HOB := 0.0072                      # Höhe der Glasplatte über der Arbeitsplatte
const SILL := 1.0575                     # Oberkante der Fensterbank
const CEILING := 3.26                    # Decke der Küche
const LAMP := Vector3(27.6, Y + 2.35, KZ1)


static func fill(m: ShopModels, _b: RoomBatch) -> void:
	_counter(m)
	# --- Wand zwischen Zeile und Badtür: Topflappen und gestreiftes Geschirrtuch am Haken
	m.put("wk_topflappen", Vector3(26.1, Y + 1.5, KZ0))
	m.put("wk_geschirrtuch", Vector3(26.3, Y + 1.5, KZ0))
	# --- Tisch am Fenster voller Kleinkram (Flaschen, Dosen und Gläser dazwischen stehen in HomeRooms.KITCHEN_LITTER), Bürostuhl, Bistrostuhl
	m.put("wk_tisch", Vector3(27.46, Y, -2.42))
	m.put("wk_tischkram", Vector3(27.46, Y + TABLE, -2.42))
	m.put("wk_buerostuhl", Vector3(27.6, Y, -3.24), -0.3, {"solid": true})
	m.put("wk_bistrostuhl", Vector3(27.39, Y, -1.72), PI - 0.12, {"solid": true})
	# --- Fensterwand: Heizkörper, schwarze Platte mit Kram auf der Fensterbank, Kabel, Druck vom Strand am Abend
	m.put("wk_fensterheizung", Vector3(KX1, Y, -2.65), -PI * 0.5)
	m.put("wk_fensterbank", Vector3(27.98, SILL, -3.32), -PI * 0.5)
	m.put("wk_wandkabel", Vector3(KX1, Y, -1.5), -PI * 0.5)
	m.put("wk_wandstecker", Vector3(KX1, Y, -1.5), -PI * 0.5)
	m.put("wk_bild_strand", Vector3(KX1, 1.75, -1.55), -PI * 0.5)
	# --- schwarzer Kühlschrank mit Bildern und Magneten, obenauf Kräuter, Dose und Kartons (den Körper stellt der Ort „fridge“)
	m.push(Vector3(27.74, Y, -0.92), -PI * 0.5)
	m.put("wk_kuehlschrank", Vector3.ZERO)
	m.put("wk_kuehlpflanzen", Vector3(-0.17, 1.84, 0.17))
	m.put("wk_kuehldose", Vector3(0.0, 1.84, 0.03))
	m.put("wk_kuehlkartons", Vector3(0.155, 1.84, 0.15), 0.04)
	m.pop()
	m.put("wk_beutel", Vector3(27.8, Y, -1.48), 0.15, {"solid": true})
	# --- Birne am Kabel, Wandleuchte (wirft den gelben Schein an die Decke), Lichtschalter neben beiden Türen
	m.put("wk_pendel", Vector3(27.0, CEILING, -2.0))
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
	m.put("wk_fritteuse", Vector3(STOVE - 0.1, TOP + HOB, -0.08), 0.1)
	m.put("wk_packung_hoch", Vector3(STOVE + 0.17, TOP + HOB, -0.14), 0.05)
	m.put("wk_becher", Vector3(STOVE + 0.2, TOP + HOB, 0.14), -0.35)
	m.put("wk_dose_gruen", Vector3(STOVE - 0.37, TOP, 0.21), 0.3)
	# links am Türende: Wasserkocher, Eierkarton, Kram in der Ecke; darüber die Mikrowelle auf ihrem Brett; zwei Mustertafeln
	m.put("wk_wasserkocher", Vector3(-1.19, TOP, -0.06), 0.25)
	m.put("wk_lappen_weiss", Vector3(-1.1, TOP, -0.17), 0.15)
	m.put("wk_eierkarton", Vector3(-1.13, TOP, 0.15), 0.05)
	m.put("wk_eckkram", Vector3(0, TOP, 0))
	m.put("wk_steckdosen", Vector3.ZERO)
	m.put("wk_mikrowelle", Vector3(-1.098, 1.6475, WALL))
	m.put("wk_zweige", Vector3(-1.12, 1.9395, -0.13))
	m.put("wk_tafel0", Vector3(-1.31, 1.4, -0.04), PI * 0.5)
	m.put("wk_tafel1", Vector3(-1.0, 1.2, TILE))
	# Mitte: Papierrollen, bunte Tüten, Teller, schwarze Pfannen, Gewürzleisten
	m.put("wk_kuechenrolle", Vector3(-0.2, TOP, 0.06), 0.5)
	m.put("wk_kuechenrolle", Vector3(-0.09, TOP, 0.14), 2.2)
	m.put("wk_tueten", Vector3(0.14, TOP, 0.03))
	m.put("wk_teller_broetchen", Vector3(0.44, TOP, 0.17))
	m.put("wk_topfstapel", Vector3(0.6, TOP, -0.13))
	m.put("wk_gewuerze0", Vector3(0.2, 1.18, TILE))
	m.put("wk_gewuerze1", Vector3(0.2, 1.35, TILE))
	# Spüle rechts an der Wand, Teller im Becken, in der Ecke Glas, Bürsten und Schwamm
	m.put("wk_spuele", Vector3(1.48, TOP, -0.025))
	m.put("wk_spuelteller", Vector3(1.545, TOP - 0.152, 0.03), 0.0, {"roll": 0.12, "shadow": false})
	m.put("wk_spuelkram", Vector3(1.76, TOP + 0.004, -0.19))
	# Haube, obenauf das Brett mit Kram, rechts der viertürige Hängeschrank mit dem schwarz-gelben Ding darauf
	m.put("wk_haube", Vector3(STOVE, 1.605, WALL))
	m.put("wk_brettkram", Vector3(-0.475, 1.774, -0.14))
	m.put("wk_oberschrank", Vector3(0.94, 1.59, WALL))
	m.put("wk_helm", Vector3(0.75, 2.33, -0.10), 0.3)
	m.pop()


## Leuchte des Raums; `on`: leuchtet selbst.
static func lamp(m: ShopModels, _b: RoomBatch, on: bool) -> void:
	var state := "an" if on else "aus"
	m.push(COUNTER, PI * 0.5)
	m.put("wk_haubenlicht_" + state, Vector3(STOVE, 1.609, WALL + 0.2))
	m.pop()
	m.put("wk_wandlicht_" + state, LAMP, PI)
	if on:
		m.put("wk_lichtkante_an", Vector3(KX1, CEILING, -1.18), -PI * 0.5, {"shadow": false})
