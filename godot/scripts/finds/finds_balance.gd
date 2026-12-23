class_name FindsBalance
extends RefCounted
## Stellwerte des Kleinlebens (Auftrag 56, System `finds`, Beschreibung godot/docs/kleinleben.md).

# --- Zellen und Sicht ---
const CELL := 32.0                       # Kantenlänge einer Zelle (m); je Zelle höchstens drei Netze
const LOAD_RADIUS := 78.0                # Zellen, deren Rand näher liegt, werden gebaut
const FREE_RADIUS := 104.0               # weiter weg werden sie freigegeben
const VIEW_BIG := 72.0                   # Sichtweite großer Dinge (Säcke, Sofa, Kartons)
const VIEW_SMALL := 36.0                 # Kleinkram (Becher, Dosen, Zettel)
const VIEW_DECAL := 46.0                 # Auflagen (Flecken, Laub, Graffiti)
const VIEW_FADE := 6.0                   # Übergang, damit nichts aufploppt
const MAX_TASKS := 2                     # so viele Zellen entstehen gleichzeitig im Hintergrund
const MAP_LIMIT := 1500.0                # dahinter liegen die Innenräume der Läden: dort ruht das System
const REFRESH_MIN := 45.0                # beim Tageswechsel wechseln nur Zellen, die weiter weg sind, sofort

# --- Verteilung ---
const TRACK_CLEAR := 2.1                 # Abstand zur Gleismitte (m)
const DOOR_CLEAR := 0.75                 # Kleines hält diesen Abstand zur Türmitte
const DOOR_CLEAR_BIG := 1.6              # Säcke und Sperrmüll halten mehr Abstand
const CURB_STEP := 1.0                   # Raster der Punkte am Bordstein
const WALL_STEP := 1.0                   # Raster der Punkte an Hauskanten
const NOISE := 7.0                       # Größe der Dreck-Nester (m): dazwischen ist es sauberer
const GUTTER := 0.62                     # Dichte in der Rinne, mal `FindsPlan.dirt` (0 sauber … 1 überall)
const WALL := 0.40                       # Dichte an Hauskanten, mal `FindsPlan.dirt`
const DIRT_NEAR := 4.0                   # Auftrag 65: loser Müll nur um Büdchen, Imbiss, Kneipe, Haltestelle, Container; bis hier voll …
const DIRT_FAR := 11.0                   # … und ab hier nur noch der Rest
const DIRT_BASE := 0.07                  # Anteil fern von solchen Stellen: hier und da ein Zettel
const CROWD := 0.5                       # Anteil dessen, was direkt an den Stellen selbst liegt (vorher 1)
const LAWN := 0.04                       # Funde je m² Rasen und Wurf (Parks)
const SMALL_SCALE := 1.2                 # Kleinkram etwas größer als echt, sonst verschwindet er im Low-Poly-Bild
const NESTS := 0.03                      # Dreck-Nester (Essen, Feier, Papier, Kippen) je Meter Wand und Bordstein
const PLAZA_BITS := 26                   # Würfe je Zelle für Kaugummi, Flecken und Zettel auf freien Flächen
const PICKUP_ZONE := 96.0                # Kantenlänge eines Abfuhr-Bezirks (m)
const SACKS_BESIDE := 0.45               # Auftrag 65: Säcke stecken in Tonnen; so oft lehnt am Abfuhrtag einer daneben
const BINS_CURB := [0.0, 0.035, 0.07]    # Tonnen am Bordstein je Meter: sonst, am Tag vor der Abfuhr, am Abfuhrtag
const BIKES_RACK := 0.55                 # Auftrag 65: so oft steht an einem Fahrradbügel ein Rad
const BIKES_RACK_GAP := 1.6              # nie an zwei Bügeln nebeneinander, sonst ist die Reihe eine Wand, an der Leute hängen bleiben
const BINS_GAP := 11.0                   # Abstand zwischen zwei Gruppen (m), damit man dazwischen durchkommt
const BINS_WALL := 0.005                 # Tonnen am Hauseingang je Meter Hauswand, das ganze Jahr
const BULKY := 0.0014                    # Sperrmüll-Haufen je Meter Hauswand
const TAGS := 0.14                       # Schriftzüge und Kürzel je Meter Hauswand
const POSTERS := 0.09                    # Plakate je Meter Hauswand
const CONTAINERS := 0.0042               # Reihen großer Müllcontainer je Meter Bordstein (Fotos: vier Stück mit blauem Deckel am Kreisel)
const BIKES_LANTERN := 0.42              # Knäuel abgestellter Räder an einer Laterne
const BIKES_CURB := 0.013                # … frei am Bordstein, je Meter
const BIKES_WALL := 0.012                # einzelnes Rad an der Hauswand, je Meter
const RENTAL := 0.0026                   # Reihe rot-weißer Leihräder je Meter Bordstein
const SCOOTERS := 0.011                  # Leihroller je Meter Bordstein (einer von dreien liegt)
const MOPEDS := 0.004                    # Motorroller je Meter Bordstein
const SWITCHBOX := 0.010                 # graue Schaltkästen mit Aufklebern je Meter Hauswand
const BARRIERS := 0.0016                 # Absperrgitter je Meter Bordstein
const CHALK := 0.10                      # Kreidebilder je Zelle

# --- Bewegliches ---
const BODY_RADIUS := 3.2                 # näher am Spieler wird ein Ding zum Körper
const BODY_RADIUS_CAR := 5.0             # im Auto weiter voraus
const BODY_MAX := 14                     # höchstens so viele Körper gleichzeitig
const BODY_FREE := 26.0                  # weiter weg und ruhig: zurück ins Netz
const KICK_RANGE := 0.5                  # der Fuß trifft Dosen und Flaschen
const KICK_SPEED := 1.5                  # Anteil der Laufgeschwindigkeit, den eine Dose bekommt
const TEAR_IMPACT := 4.5                 # ab diesem Stoß (m/s) platzt ein Sack
const BAGS := 1                          # wehende Tüten um den Spieler, und auch die nur bei Wind (`WindBag.Turn`)
const BAG_RANGE := 26.0
const DRAFT_SPEED := 8.0                 # ab diesem Tempo wirbelt ein Auto Papier auf (m/s)

# --- Funde ---
const PICK_RANGE := 2.1                  # E greift so weit (m vom Auge)
const COIN_RANGE := 0.75                 # Münzen gehen beim Drüberlaufen mit
const SHOW_RADIUS := 26.0
const SHOW_MAX := 16                     # sichtbare Fundstücke gleichzeitig
const COINS_VIEW := 14.0
const COIN_CURB := 0.0018                # Münze je Bordsteinpunkt
const COIN_ANCHOR := 0.085               # Münze je guter Stelle (Haltestelle, Kneipe, Bank, Kiosk); Auftrag 56: etwas weniger, seit am Rhein 31 Bänke mehr stehen, und mit den neuen Haltestellen und Läden; Auftrag 65: gut 130 Bänke mehr
const NOTE_ANCHOR := 0.0125              # Schein je guter Stelle
const PFAND_BIN := 0.42                  # Pfand neben einem Abfalleimer
const PFAND_BENCH := 0.22                # Pfand an einer Bank
const PFAND_BAR := 0.32                  # Pfand vor Kneipe, Bar, Kiosk
const STUB_ANCHOR := 0.035
const LIGHTER_ANCHOR := 0.014
const WALLET_ANCHOR := 0.0022            # Geldbörse: etwa alle zwei Tage eine auf der ganzen Karte
const COIN_VALUES := {"coin_ct": [1, 2, 5], "coin_gold": [10, 20, 50], "coin_eur": [100, 200]}      # Cent
const NOTE_WEIGHTS := [["note5", 500, 0.70], ["note10", 1000, 0.21], ["note20", 2000, 0.075], ["note50", 5000, 0.015]]
const PFAND_CENT := {"bottle_brown_stand": 8, "bottle_green_stand": 8, "bottle_pet": 25, "can0_stand": 25, "can2_stand": 25, "can1_lie": 25}
const PFAND_MAX := 40                    # mehr passt nicht in die Tüte
const STUBS_PER_JOINT := 3
const STUBS_WITH_LIGHTER := 2
const WALLET_CASH := [2000, 6500]        # Cent in der Geldbörse
const WALLET_REWARD := [500, 1000]       # Finderlohn
const WALLET_KEEP_ATTENTION := 6.0       # Aufmerksamkeit, wenn man sie behält
const WALLET_RETURN_ATTENTION := 15.0    # so viel sinkt sie, wenn man sie bei der Streife abgibt
const WALLET_SHOP_ATTENTION := 6.0       # … beim Verkäufer
const DESK_RANGE := 3.0                  # Nähe zu Büdchen oder Streife
