class_name ShopBalance
extends RefCounted
## Stellwerte der Läden (Auftrag 54, Teil Läden). Preise der Waren und Öffnungszeiten stehen in data/shop_kinds.json.

const ROOM_ORIGIN := Vector3(3000.0, 0.0, 0.0)   # Mitte des Innenraums, weit außerhalb der Karte (±220 m)
const OUTSIDE_LIMIT := 230.0                      # wer in |x| oder |z| darüber steht, ist nicht auf der Karte
const DOOR_BODY_SIZE := Vector3(1.15, 2.3, 0.06)  # ansprechbarer Körper vor der Haustür
const DOOR_BODY_OFFSET := 0.05                    # so weit vor der Wandfläche
const OUT_DISTANCE := 1.5                         # so weit vor der Tür steht der Spieler nach dem Verlassen
const FADE_OUT := 0.22
const FADE_IN := 0.3
const INTERACT_ROOM_DOOR := Vector3(1.0, 2.2, 0.1)
const MARKER_KIND := "shop"
const ROOM_HEIGHT := 3.1
const LOW_LIGHT_RANGE := 8.0

## Helligkeit aller Lampen in den Innenräumen (ein Faktor auf jede Lampe aus RoomKit.lamp). Kleiner = gemütlicher,
## größer = greller. Ansehen ohne die Stadt: tools/shot_room.gd.
const LIGHT_SCALE := 0.42
## Anteil der Lampen am hellen Tag (1 = wie nachts). Dazwischen blendet das ShopSystem nach dem Umgebungslicht über.
const LIGHT_DAY := 0.45
