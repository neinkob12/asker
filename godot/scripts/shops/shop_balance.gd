class_name ShopBalance
extends RefCounted
## Stellwerte der Läden (Auftrag 54, Teil Läden). Preise der Waren und Öffnungszeiten stehen in data/shop_kinds.json.

const ROOM_ORIGIN := Vector3(3000.0, 0.0, 0.0)   # Mitte des Innenraums, weit außerhalb der Karte
const OUTSIDE_LIMIT := 1500.0                     # wer in |x| oder |z| darüber steht, ist nicht auf der Karte
const DOOR_BODY_SIZE := Vector3(1.15, 2.3, 0.06)  # ansprechbarer Körper vor der Haustür
const DOOR_BODY_OFFSET := 0.03                    # so weit vor der Tür (die liegt vorn auf der Ladenfront)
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

# --- Auftrag 55 (Strang shops2): Einkaufen am Regal, Bestand, Kunden, Diebstahl, Überfall-Varianten, Ladenschluss ---
## Schalter je Neuerung: auf false schaltet sie ab (der Laden läuft dann wie vorher).
const SHELVES_ENABLED := true           # Regale zum Nehmen (E am Regal), Korb, Bezahlen am Tresen
const CUSTOMERS_ENABLED := true         # Kunden im Raum
const THEFT_ENABLED := true             # Ladendiebstahl (mit Korb unbezahlt hinausgehen)
const ROBBERY_VARIANTS_ENABLED := true  # Tresor mit Zeitschloss, Verkäufer mit Waffe, stiller Alarm, Kameras
const CLOSING_ENABLED := true           # Feiertage, Rollgitter, Schild „Geschlossen“, Hinauskomplimentieren bei Ladenschluss
const FRONT_LIGHTS_ENABLED := true      # Eingangslicht abends

# Korb und Bestand
const BASKET_MAX := 6                   # so viele Waren passen in den Korb; jede Tasche (`bag`) gibt BASKET_BAG_BONUS dazu
const BASKET_BAG_BONUS := 3
const BAG_MAX := 6                      # so viele Taschen zählt der Spielstand höchstens (schützt vor kaputten Ständen)
const STOCK_RESTOCK_HOURS := 3.0        # alle so viele Spielstunden kommt eine Einheit je Ware nach (kleiner = schneller)
const STOCK_DAILY_SOLD_MAX := 3         # höchstens so viele Einheiten je Ware sind über Nacht „verkauft“ (Tagesgeschäft; fest gewürfelt)
const STOCK_UNLIMITED := 50             # Waren mit `stock` ab hier (Dienste wie Haarschnitt) werden nie knapp

# Feiertage (Spieltage seit Start): jeder HOLIDAY_PERIOD-te Tag ab HOLIDAY_OFFSET; Läden mit `open_on_holiday` haben trotzdem auf.
const HOLIDAY_PERIOD := 14
const HOLIDAY_OFFSET := 9
const CLOSING_GRACE := 14.0             # Sekunden, die der Verkäufer wartet, bis er dich bei Ladenschluss hinauskomplimentiert
const FRONT_LIGHT_ENERGY := 0.9
const FRONT_LIGHT_RANGE := 4.5
const FRONT_LIGHT_FROM := 17.0          # Eingangslicht an von … bis (über Mitternacht)
const FRONT_LIGHT_TO := 6.0
const FRONT_TICK := 0.5                 # Sekunden zwischen zwei Aktualisierungen der Läden draußen

# Kunden im Raum (0 bis CUSTOMERS_MAX je Laden, fest aus Kennung, Tag und Stunde gewürfelt)
const CUSTOMERS_MAX := 3
const CUSTOMER_DENSITY := {              # größte Zahl Kunden zur Stoßzeit je Art; sonst CUSTOMER_DENSITY_DEFAULT
	"cafe": 3, "kneipe": 3, "bar": 3, "friseur": 3, "supermarkt": 3, "spaeti": 2, "getraenke": 2, "kiosk": 2, "baeckerei": 3,
	"doener": 3, "imbiss": 2, "pizzeria": 2, "nudel": 3, "waschsalon": 2, "bank": 3, "apotheke": 2, "kleidung": 2, "mode": 2,
	"elektro": 2, "handy": 2, "buch": 2, "buecher": 2, "blumen": 2, "fahrrad": 2, "optiker": 1,
	"drogerie": 3, "haushalt": 3, "kaufhaus": 3, "sonderposten": 3, "schuhe": 2, "wein": 1, "sanitaetshaus": 1,
}
const CUSTOMER_DENSITY_DEFAULT := 2
const QUEUE_KINDS := ["supermarkt", "spaeti", "getraenke", "kiosk", "baeckerei", "bank", "apotheke", "doener", "imbiss", "pizzeria", "drogerie", "haushalt", "sonderposten"]
const QUEUE_X := 1.05                   # Schlange vor der Theke: so weit seitlich der Kasse (außerhalb des freien Wegs, links oder rechts)
const QUEUE_Z := 0.95                   # erster Platz: so weit vor der Kasse
const QUEUE_STEP := 0.8                 # Abstand der Plätze in der Schlange
const SPOT_MIN_DIST_SPAWN := 1.7        # Kunden stehen nie näher als so viel am Erscheinungspunkt des Spielers
const BROWSE_MOVE_EVERY := Vector2(9.0, 22.0)   # alle so viele Sekunden geht ein stöbernder Kunde zu einem anderen Regal
const THREAT_DELAY := 1.6               # Kunde sieht dich mit gezogener Waffe: so lange, bis er die Hände hebt
const THREAT_TIME := Vector2(2.5, 4.5)  # so lange Hände hoch/ducken, dann rennt er zur Tür
const FLEE_SPEED := 4.6                 # m/s
const LEAVE_SPEED := 1.3               # m/s, ein Kunde geht ruhig hinaus (Haarschnitt fertig, wieder auf den Beinen)
const FLEE_STUCK_TIME := 2.5           # s ohne Fortschritt (weniger als FLEE_STUCK_MOVE): der Kunde gilt als hinaus, statt festzustehen
const FLEE_STUCK_MOVE := 0.15           # m
const FLEE_EXIT_DIST := 0.7             # so nah an der Tür gilt ein fliehender Kunde als hinaus (m); größer = verschwindet früher
const WEAPON_VIEW_RANGE := 12.0         # Kunden im Blickfeld dieser Weite reagieren auf die gezogene Waffe
const WEAPON_VIEW_ANGLE := 55.0         # Grad
const WEAPON_ALL_AFTER := 3.0           # gezogene Waffe so lange: alle im Raum reagieren

# Ladendiebstahl
const CLERK_VIEW_ANGLE := 50.0          # Grad zu jeder Seite (zusammen 100°)
const CLERK_VIEW_RANGE := 14.0          # m
const CLERK_TURN_EVERY := Vector2(14.0, 28.0)   # alle so viele Sekunden dreht sich der Verkäufer weg (Regal einräumen)
const CLERK_TURN_TIME := Vector2(3.5, 7.0)      # so lange schaut er weg
const THEFT_WATCH_DOOR := 3.2           # läufst du mit Ware auf die Tür zu, prüft der Verkäufer innerhalb dieser Strecke, ob er dich sieht
const THEFT_WATCH_NEAR := 1.1           # unmittelbar vor der Tür prüft er immer
const THEFT_ALARM_VOLUME := -14.0       # dB, kleiner Ton am Ausgang
const THEFT_SEVERITY_QUIET := 8.0       # Polizei-Aufmerksamkeit (Ereignis `crime`), wenn der Verkäufer nichts merkte (Kamera)
const THEFT_SEVERITY_SEEN := 24.0       # wenn er es sah
const THEFT_ALARM_VALUE := 20.0         # ab diesem Warenwert (€) löst ein bemerkter Diebstahl den Alarm für die Streife aus
const THEFT_CHASE_SPEED := 4.2          # m/s, Verkäufer läuft hinter dem Dieb her
const THEFT_GRAB_DISTANCE := 1.3        # so nah, dann packt er zu
const THEFT_SHOVE_DAMAGE := 4.0         # Gesundheit
const THEFT_BAT_CHANCE := 0.12          # Verkäufer holt den Schläger unterm Tresen (fest gewürfelt)
const THEFT_BAT_DAMAGE := 14.0
const THEFT_BAT_DELAY := 1.2            # Sekunden, bis er den Schläger geholt hat

# Überfall-Varianten (je Überfall aus Laden und Nummer gewürfelt)
const VARIANTS_FROM_DAY := 3            # vor diesem Spieltag laufen Überfälle ohne Varianten (Eingewöhnung)
const VARIANT_SAFE_KINDS := ["supermarkt", "apotheke", "spaeti", "getraenke", "elektro", "handy", "kleidung", "mode", "kneipe", "bar"]
const VARIANT_SAFE_CHANCE := 0.35
const SAFE_SLOW := 0.4                  # Anteil, um den der Überfall langsamer läuft (0,4 = etwa 1,7-mal so lang)
const SAFE_LOOT_MULT := 2.0             # Beute mit Tresor: so viel mal die Kassenbeute (Zusatz am Ende)
const VARIANT_GUN_KINDS := ["kiosk", "spaeti", "getraenke", "kneipe", "bar", "doener", "imbiss", "pizzeria", "waschsalon", "baeckerei"]
const VARIANT_GUN_CHANCE := 0.3
const GUN_DAMAGE := 13.0                # Schuss des Verkäufers
const GUN_REACT_AFTER := 0.3            # so lange wegsehen, dann schießt er
const VARIANT_SILENT_CHANCE := 0.3
const SILENT_ALARM_AT := 0.9            # Sekunden nach Beginn
const CAMERA_CHANCE := 0.6              # Anteil der Läden mit Kamera (fest je Laden)
const CAMERA_DELAY := 40.0              # Sekunden bis „Verbrechen erkannt“
const CAMERA_SEVERITY := 35.0

# Rollgitter und Eingangslicht
# Ladenfronten aus tools/shop_fronts.py (Auftrag 56)
const FRONT_CELL := 48.0                 # Kantenlänge einer Zelle, muss zu CELL in tools/shop_fronts.py passen
const FRONT_LOAD := 55.0                 # ab dieser Entfernung (m, zum Rand der Zelle) kommt die nahe Stufe, dahinter reicht die ferne
const FRONT_KEEP := 25.0                 # so viel weiter weg wird sie wieder freigegeben
const FRONT_THREADS := 2                 # so viele Zellen packen höchstens gleichzeitig aus
const FRONT_QUADS := 16384               # so viele Vierecke hat ein Netz höchstens (uint16-Indizes)
const FRONT_WORLD := 2000.0              # |x| der Kamera darüber: Innenraum, draußen wird nichts umgeladen
const FRONT_PART_STEPS := 1               # so viele davon entstehen höchstens je Bild
const FRONT_PART_RANGE := 45.0           # Rollgitter und Auslagen so nah am Spieler (m)
const FRONT_INNER_RANGE := 120.0         # gemalte Auslage der Läden mit echtem Raum: so weit reicht die nahe Stufe der Front höchstens
const FRONT_LIGHT_MAX := 6                  # höchstens so viele Eingangslichter gleichzeitig (die nächsten)

# Wege im Raum (kein Navigationsnetz): Raster für den Verkäufer und die Kunden
const GRID_CELL := 0.3                      # Zellgröße (m)
const GRID_BODY := 0.5                      # so breit ist ein Körper beim Test auf Möbel (m)
const GRID_AROUND := 0.8                    # so weit machen Wege der Kunden einen Bogen um den Spieler (m, Mitte zu Mitte)
const SPOT_PATH_CLEAR := 0.95                 # Kunden stehen nie näher als so viel am freien Weg zur Kasse (m)

# Läden ohne Ladebild (Auftrag 62, Teil B)
const HOUSE_BUILD := 26.0                   # so nah an der Tür entsteht der Raum zum Hineinschauen: Möbel und Licht, noch keine Leute (m)
const HOUSE_FREE := 36.0                    # so weit weg wird er wieder weggeräumt
const HOUSE_MAX := 6                        # höchstens so viele Räume zugleich
const HOUSE_LIVE := 15.0                    # so nah kommen Verkäufer, Kunden, Körper und Regale dazu
const HOUSE_LIVE_FREE := 30.0               # so weit weg gehen sie wieder
const HOUSE_LIVE_MAX := 3                   # höchstens so viele Läden mit Leuten zugleich
const HOUSE_BEHIND := 7.0                   # Läden, deren Front man von hier gar nicht sieht, entstehen erst so nah (m)
const HOUSE_SPEED := 9.0                    # schneller als das (m/s) vorbei: Die gemalte Auslage reicht
const HOUSE_TICK := 0.25                    # so oft wird neu entschieden (s)
const HOUSE_LAMP_NEAR := 13.0               # bis hier leuchten alle Lampen eines Raums (zur Kamera), dann blenden sie aus bis auf eine
const HOUSE_OUT := 1.3                      # so weit vor der Innenseite der Vorderwand endet der Weg hinaus (m)
const HOUSE_SHOT_RANGE := 14.0              # Schüsse so nah an der Raummitte erschrecken die Kunden (m)
const DOOR_OPEN_AT := 2.0                   # so nah an der Tür geht sie auf (m)
const DOOR_SPEED := 2.6                     # so schnell (Anteil je Sekunde)
const DOOR_YIELD_AT := 2.4                  # steht der Spieler so nah davor, lassen ihm die Leute den Vortritt (m vor der Hauswand)
const DOOR_YIELD_MAX := 6.0                 # so lange warten sie höchstens (s)
const VISITOR_EVERY := Vector2(7.0, 16.0)   # alle so viele Sekunden geht ein Passant hinein
const VISITOR_STAY := Vector2(8.0, 22.0)    # so lange sieht er sich um
const VISITOR_RANGE := 16.0                 # so nah an der Tür muss er gerade sein
const VISITOR_MAX := 2
const STROLLER_FAR := 45.0                  # Kunden, die hinausgegangen sind, verschwinden ungesehen oder so weit weg (m)
const CLOSING_LAST := 30.0                  # so lange redet der Verkäufer nach Ladenschluss auf dich ein, dann stehst du draußen
const HOUSE_LIGHT_NIGHT := 2.4              # abends heller als die alten Räume: Man sieht hinein, daneben leuchten die Nachbarn
