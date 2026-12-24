extends RefCounted
## Zahlen des Rettungsdienstes und der Feuerwehr bei der Arbeit (Auftrag 66, `docs/rettung.md`). Wann ein Wagen kommt, steht in `WantedBalance`.

const FULL_RANGE := 95.0                 # m bis zum Spieler: so nah wird alles gezeigt, dahinter gilt der kurze Ablauf ohne Geräte
const PACE_RUN := 3.0                    # m/s: hin zum Verletzten
const PACE_WALK := 1.5                   # m/s: mit Gerät in der Hand
const PACE_FOLLOW := 2.4                 # m/s: höchstens, wenn jemand einem Gerät folgt (Trage, Tür)
const PACE_FAR := 2.4                    # m/s: wer weit laufen muss (`FAR`), trabt
const FAR := 14.0                        # m
const ACCEL := 5.0
const ARRIVE := 0.05                     # m
const ARRIVE_YAW := 0.07                 # rad
const TURN := 3.6                        # rad/s
const GO_TIMEOUT := 12.0                 # s je Weg über seine eigene Dauer hinaus, danach geht es dort weiter, wo die Figur steht
const STEP_TIMEOUT := 14.0               # s je Schritt (über seine eigene Dauer hinaus)
const SYNC_TIMEOUT := 25.0               # s: so lange wartet einer auf den anderen
const JOB_TIMEOUT := 480.0               # s: dann wird aufgeräumt, egal wo sie stehen
const STUCK_TIME := 1.6                  # s ohne Fortschritt: ein Stück ohne Kollision weiter
const STEER_PATIENCE := 5.0             # s über der geplanten Gehzeit: so lange weicht er noch im Bogen aus
const CAR_GAP := 0.42                    # m Abstand zum eigenen Wagen beim Herumgehen

const REACH_TIME := 0.34                 # s: so lange greift eine Hand hin
const CONTACT := 0.045                   # m: näher als das gilt als „hat es in der Hand“
const WAIT_BLAST := 25.0                 # s: so lange wartet die Feuerwehr im Wagen, wenn es daneben gleich knallt
const AFTER_BLAST := 5.0                 # s danach: Die ersten Knalle folgen kurz aufeinander, und Teile fliegen noch
const CREW_REACH := 2.0                  # m: so weit um den Wagen herum arbeiten sie
const LOST := 3.0                        # m: bleibt jemand so weit vor seinem Platz stecken, bricht der Einsatz ab
const ARM := 0.8                         # m: weiter weg liegendes Gerät holt sie erst nach ein paar Schritten
const BESIDE := 0.5                      # m davor
const FADE := 0.28                       # s Übergang zwischen zwei Aufnahmen
const HELP_BEND := 0.95                  # rad: so weit beugt sich der Rücken höchstens zum Ziel
const HELP_SHIFT := 0.34                 # m: so weit geht die Hüfte höchstens mit

const DOOR_ANGLE := 1.75                 # rad: Hecktür ganz auf
const BED_HIGH := 0.94                   # m: Liegefläche der ausgeklappten Trage, gleich hoch wie im Wagen
const BED_LOW := 0.4                     # m: abgesenkt neben dem Verletzten
const LEG_HALF := 0.65                   # halbe Länge der Scherenbeine
const LEG_FOLDED := 0.12                 # rad: eingeklappt
const BED_SIDE := 0.82                   # m von der Mitte des Verletzten bis zur Mitte der Trage
const BED_HALF := Vector2(0.32, 1.05)    # halbe Breite und Länge für die Platzprüfung
const BED_SPEED := 1.8                   # m/s leer
const BED_SPEED_LOADED := 1.35
const BED_SLOW := 0.6                    # m/s: langsamer ist sie im Mittel nie (für die Fristen)
const BED_STEP := 1.1                    # m/s: schneller muss außen in der Kurve niemand mitgehen
const PASS := Vector2(0.44, 1.1)         # Breite und Höhe, die ein Mensch neben dem Wagen braucht
const STUCK_GIVE_UP := 1.2               # s: wer so lange vor etwas hängt, arbeitet von dort aus weiter
const STUCK_FAR := 4.0                   # s: dasselbe, solange der Platz noch weiter als `LOST` weg ist (volle Terrasse)
const NO_PROGRESS := 2.5                 # s ohne Näherkommen, danach geht es geradeaus durch das, was im Weg steht
const BED_TURN := 1.1                    # rad/s: so schnell schwenkt sie höchstens
const BED_OUT := 2.35                    # m hinter dem Heck: hier steht sie, wenn sie draußen ist (Mitte)
const BED_ROOM_BACK := 3.9               # m hinter dem Heck, die frei sein müssen

const SPOT_MAX_AWAY := 80.0              # m vom Wagen: weiter schieben sie keine Trage (am großen Platz hält er oft 50 m weg)
const LOOSE_KEEP := 40.0                 # s: so lange bleibt liegen gelassenes Gerät (Trage, Rucksack) nach einem Abbruch
const PRESS_RATE := 1.85                 # Druckmassagen je Sekunde (rund 110 je Minute)
const PRESS_DEPTH := 0.05

# Feuerwehr
const HOSE_RADIUS := 0.032
const HOSE_STEP := 0.45                  # m Abstand der Stützpunkte
const HOSE_MAX := 75.0                   # m
const SPRAY_RANGE := 7.0                 # m: aus dieser Entfernung wird gelöscht (mindestens `safe_distance` des Feuers)
const SPRAY_POWER := 6.0                 # Punkte je Sekunde und Kopf am Rohr (Session D: 12 für ein Rohr zu zweit)
const EXT_POWER := 8.0
const EXT_TOTAL := 80.0
const EXT_RANGE := 2.6
const DOUSE_TIMEOUT := 70.0               # s: länger löscht niemand an einem Feuer
const JET_SPEED := 15.0
const JET_REACH := 15.0                  # m: weiter trägt der Strahl nicht sicher
const ROLL_RATE := 2.4                   # m Schlauch je Sekunde beim Einrollen

# --- Wann und wie (`WantedSystem._start_job`) ---
const ENABLED := true                      # false: der alte kurze Ablauf ohne Geräte
const REVIVE_BELOW := 0.1                  # Anteil der Gesundheit: darunter Wiederbelebung
const WAIT_LAID := 8.0                     # s: so lange warten sie im Wagen, bis der Gestürzte liegt
const LEVEL_MAX := 1.5                     # m über oder unter der Straße: weiter weg (U-Bahn, Dächer) nur der kurze Ablauf
const TRIES_MAX := 3                       # so oft kommt nach einem Abbruch noch ein Wagen
const RETRY_AFTER := 20.0                  # s bis dahin
const COLLECT_WAIT := 90.0                 # s: kommt so lange kein Wagen zum Abholen, verschwindet der Tote wie früher
