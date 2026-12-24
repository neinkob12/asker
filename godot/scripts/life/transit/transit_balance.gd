extends RefCounted
## Stellwerte für das Mitfahren in Bahn und Bus (Auftrag 56). Einheiten: Meter, Sekunden, m/s. Beschrieben in docs/bahn.md.

# --- Bild
const NEAR_LOD := 48.0                 # bis hierher Innenraum, Glas und einzelne Türen, dahinter die grobe Stufe
const INNER_RANGE := 13.0             # an Bord: so nah an einem Fahrzeugteil (m) zeigt es den genauen Innenraum (transit_innen.glb), dahinter den einfachen
const INNER_RANGE_OUT := 8.0          # dasselbe von draußen, durch die getönten Scheiben
const LIGHT_RANGE := 14.0              # Innenlicht (eine Lampe je Fahrzeug) nur so nah
const DRIVER_RANGE := 26.0             # Person am Steuer nur so nah
const SIGN_RANGE := 45.0               # Zielanzeigen lesbar bis hierher
const SIGN_COLOR := Color(0.86, 0.95, 0.22)   # gelbgrüne Punktschrift (Fotos)
const JOINT_BLEND := 0.6               # am Gelenk so weit davor und dahinter zwischen zwei Teilen überblenden
const LEAF_OUT := 0.075                # so weit schwenkt ein Türblatt heraus, bevor es zur Seite gleitet
const WRAP_EVERY := 6                  # jeder sechste Zug trägt Vollwerbung (0 = nie)
const WRAP_TEXTS := ["Büdchen Köbes · bis spät offen", "Südtor-Kiosk · Kaffee für unterwegs", "Rheinblick Röstkaffee"]   # erfunden

# --- Linien der Busse: Ziel und Halte auf den Anzeigen (erfunden; die Kennungen kommen aus lanes.json)
const BUS_DESTS := {"31": "Kiesgrube", "33": "Marktplatz", "36": "Villenring", "42": "Hafentor"}
const BUS_DEST_OTHER := "Stadtmitte"
const BUS_STOP_NAMES := ["Chlodwigplatz", "Severinskirche", "Ubierring", "Rheinauhafen", "Ulrepforte"]

# --- Fahrgäste an Bord (transit_riders.gd)
const RIDER_RANGE := 26.0              # Figuren nur, wenn die Kamera so nah am Fahrzeug ist
const RIDER_MAKE_EVERY := 0.07         # höchstens alle so viele Sekunden eine neue Figur je Wagen (gegen Ruckler)
const RIDER_MAX := 16                  # höchstens so viele Personen je Wagen
const RIDER_SHARE_DAY := [0.10, 0.24]  # besetzte Plätze beim Einsetzen, Anteil von .. bis
const RIDER_SHARE_NIGHT := [0.03, 0.10]
const RIDER_WALK := 1.35               # Gehtempo im Wagen (m/s)
const RIDER_ALIGHT_REACH := 9.0        # nur wer so nah an der Tür sitzt, steigt dort aus (sonst schließen die Türen vorher)

# --- Der Spieler an Bord (transit_ride.gd)
const COUPLER := 0.5                   # Lücke zwischen den Wagen eines Zuges (wie tram_balance.gd COUPLER_GAP)
const RIDE_DOOR_MIN := 0.6             # ab dieser Öffnung kommt man hinein
const RIDE_DOOR_EDGE := 0.12           # so weit innerhalb des Türrahmens muss die Körpermitte sein
const RIDE_HOLD_REACH := 2.4           # wer so nah vor der offenen Tür steht und darauf zugeht, für den bleibt sie auf (m)
const RIDE_IN := 0.44                  # Einstieg, sobald die Mitte so nah an der Außenhaut ist (Kollisionsradius 0,34 plus Spiel)
const RIDE_OUT := 0.47                 # Ausstieg, sobald sie so weit draußen ist (größer als RIDE_IN: kein Hin und Her)
const WHEEL_REACH := 1.25                # Bus: so nah am Fahrersitz kommt man ans Steuer (m, Auftrag 67)
const RIDE_E_REACH := 2.2              # E „Einsteigen“: so nah an einer Tür, längs gemessen
const RIDE_RADIUS := 0.22              # Körper im Gang schmaler als draußen: der Gang im Bus ist 0,57 m breit
const RIDE_HEAD := 1.80                # Höhe des Kopfes über den Füßen (Decke)
const RIDE_SPEED_MAX := 3.6            # im Wagen läuft niemand Sprint
const RIDE_JUMP := 3.4
const RIDE_GLIDE := 1.9                # Tempo beim Gehen von selbst (E-Einstieg, Aufstehen)
const RIDE_SIT_DROP := 0.47            # so viel tiefer liegen die Augen im Sitzen
const RIDE_SIT_TIME := 0.7             # so lange dauert Hinsetzen und Aufstehen (Auftrag 63)
const RIDE_SEAT_REACH := 1.9
const RIDE_MOVED := 1.6                # weiter von der letzten Lage: jemand hat den Spieler versetzt (Festnahme, Respawn)
const RIDE_FORCE_AFTER := 20.0         # steht der Wagen so lange auf der Strecke, geht die Notöffnung
const RIDE_EDGE := 26.0                # so weit vor dem Kartenrand beginnt die Abblende
const RIDE_TURN_FADE := 0.8
const RIDE_TURN_HOLD := 1.6
const RIDE_TURN_MINUTES := 12.0        # Spielminuten für das Wenden
const RIDE_TURN_IN := 20.0             # so weit hinter dem Rand steht der Spieler danach wieder auf der Karte

# --- Treffer im Wagen (Auftrag 67)
const GLASS_BAND := {"tram": [1.42, 2.55], "bus": [1.2, 2.3]}      # Höhe der Scheiben über der Modell-Unterkante
const HOLES_MAX := 14                                             # Einschusslöcher je Wagen, danach verschwindet das älteste
const CAB_REACH := 3.3                                            # so weit hinter der Nase erreicht man den Fahrerplatz der Bahn
const CAB_BODY := 3.75                                            # dort im Gang liegt der tote Fahrer, wenn man ihn aus dem Sitz zieht
const CAB_OUT := 2.75                                             # dort steht man nach dem Aufstehen
