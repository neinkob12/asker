class_name WantedBalance
extends RefCounted
## Stellwerte des Systems „Fahndung“ (Auftrag 55, Strang `wanted`): Zeugen, Fahndungsstufen, Streifenwagen, Straßensperren,
## Rettungsdienst und Feuerwehr. Zeiten in Sekunden (echte Zeit), Längen in Metern. Größer/kleiner steht jeweils am Wert.
## Jede Neuerung hat einen eigenen Schalter; steht er auf `false`, läuft das Spiel wie vorher.

# --- Schalter ---
const ENABLED := true                    # ganzes System (false: nichts davon läuft, die Streife bleibt wie in Auftrag 54)
const WITNESSES_ENABLED := true          # Zeugen rufen die Polizei (false: Verbrechen zählt nur, wenn eine Streife es sieht)
const CARS_ENABLED := true               # Streifenwagen und Straßensperren (false: nur Beamte zu Fuß, wie vorher)
const EMS_ENABLED := true                # Rettungswagen und Sanitäter
const FIRE_ENABLED := true               # Feuerwehr bei brennenden Autos
const HUD_ENABLED := true                # Sterne und Richtungspfeil

# --- Zeugen ---
const WITNESS_RANGE := 30.0              # so weit sieht ein Zeuge ein Verbrechen (Meter); größer = mehr Meldungen
const WITNESS_FOV_DEG := 110.0           # Blickkegel, volle Breite in Grad; ein Zeuge schaut dorthin, wohin sein Körper zeigt
const WITNESS_NEAR := 3.5                # so nah merkt jeder etwas, auch im Rücken (Schlag, Schuss neben dem Ohr)
const WITNESS_EYE := 1.55                # Augenhöhe für die Sichtlinie
const WITNESS_CALL_MIN := 3.0            # so lange dauert der Anruf (Sekunden, gewürfelt zwischen beiden)
const WITNESS_CALL_MAX := 8.0
const WITNESS_MAX := 4                   # so viele rufen gleichzeitig an; größer = schneller Alarm bei Gedränge
const WITNESS_PER_CRIME := 2             # so viele Zeugen kommen aus einem Verbrechen (die nächsten)
const WITNESS_COOLDOWN := 25.0           # derselbe Passant ruft frühestens nach so langer Zeit wieder an
const WITNESS_FLEE_ABORT := 48.0         # läuft der Zeuge weiter als das vom Ort weg (er flieht), bricht der Anruf ab
const WITNESS_SEED := 55011              # fester Samen der Würfe (Dauer des Anrufs)
const REPORT_BONUS := 0.15               # jede weitere Meldung in den letzten 20 s zählt so viel mehr

## Verbrechen: `points` (Fahndungswert, wenn es einer sieht und meldet), `attention` (kommt an die Streife, wenn gemeldet).
## `floor` (Auftrag 65): Danach steht der Wert mindestens so hoch. `repeat`: Punkte statt `points`, wenn dieselbe Art in den letzten
## `REPEAT_WINDOW` Sekunden schon gezählt hat (ein ganzes Magazin ist nicht zwölfmal ein Schuss). `severity`: erst ab dieser Schwere.
const CRIMES := {
	"shot": {"points": 14.0, "attention": 40.0, "floor": 48.0, "repeat": 3.0, "text": "Schüsse"},
	"shot_loud": {"points": 18.0, "attention": 50.0, "floor": 50.0, "repeat": 4.0, "text": "Schüsse"},      # Revolver, Schrotflinte: fehlte bis Auftrag 65
	"kill": {"points": 26.0, "attention": 80.0, "floor": 70.0, "text": "Ein Toter"},
	"theft": {"points": 14.0, "attention": 15.0, "floor": 26.0, "severity": 20.0, "text": "Ladendiebstahl"},     # nur, wenn ihn der Verkäufer bemerkt hat
	"arson": {"points": 14.0, "attention": 50.0, "floor": 0.0, "text": "Jemand zündet Zweiräder an"},       # Auftrag 67 (`details/bike_fire.gd`)
	"explosion": {"points": 45.0, "attention": 90.0, "floor": 70.0, "text": "Ein Auto ist explodiert"},       # Auftrag 56 (`carfire`)
	"run_over": {"points": 22.0, "attention": 55.0, "text": "Jemand wurde überfahren"},
	"robbery": {"points": 40.0, "attention": 85.0, "floor": 58.0, "text": "Überfall"},
	"car_theft": {"points": 12.0, "attention": 35.0, "text": "Autodiebstahl"},
	"bike_theft": {"points": 7.0, "attention": 18.0, "text": "Fahrraddiebstahl"},      # Auftrag 63: Rad, Roller, Moped
	"assault": {"points": 10.0, "attention": 30.0, "text": "Schlägerei"},
	"robbery_ped": {"points": 26.0, "attention": 65.0, "text": "Raub auf der Straße"},         # Auftrag 55 (`actions`)
	"vandalism": {"points": 7.0, "attention": 20.0, "text": "Eingeschlagene Scheibe"},         # Auftrag 67 (`details`)
	"pickpocket": {"points": 6.0, "attention": 15.0, "text": "Taschendiebstahl"},
}
const REPEAT_WINDOW := 8.0               # s, siehe `repeat`
const ROBBERY_ALARM_FLOOR := 69.0        # der stille Alarm eines Überfalls (nicht der eines Ladendiebs) hebt den Wert mindestens darauf
const COP_DOWN_POINTS := 14.0            # jeder gefallene Beamte zusätzlich zur Tat selbst; größer = die Lage kippt schneller
const COP_DOWN_FLOOR := 94.0             # danach mindestens (Mannschaftswagen, Lagestufe 8)
const CAR_DOWN_POINTS := 8.0             # ein zerstörter Einsatzwagen
const DURATION_RISE := 0.12              # Wert je Sekunde, solange sie dich sehen: Die Lage wächst innerhalb deines Sterns, nie darüber
const DEFAULT_POINTS := 8.0              # unbekannte Verbrechen
const SEEN_BY_COP_FACTOR := 1.0          # sieht die Streife selbst zu, zählt der volle Wert
const CARJACK_CALL_POINTS := 8.0         # Wert einer Meldung aus dem System Autoraub (`carjack_police_called`)
const EMERGENCY_THEFT_ENABLED := true     # Einsatzfahrzeuge (Streife, Rettung, Feuerwehr) lassen sich klauen (false: nur Autos)
const POLICE_THEFT_LEVEL := 3             # einen besetzten Streifenwagen nehmen: mindestens diese Fahndungsstufe
const EMERGENCY_THEFT_POINTS := 40.0      # wer einen Einsatzwagen nimmt, fällt sofort auf: so viel Fahndungswert

# --- Fahndungsstufen ---
const HEAT_MAX := 200.0                  # der Fahndungswert hat eine Obergrenze
const STAR_AT := [24.0, 46.0, 68.0, 92.0, 118.0]   # ab diesem Wert gilt Stufe 1 bis 5
const ATTENTION_HEAT_MAX := 50.0         # ... aber höchstens bis hier (2 Sterne): Vorher machte jeder Schuss vor einer Streife sofort 3 Sterne
const ATTENTION_TO_HEAT := 0.9           # die Aufmerksamkeit der Streife (0 bis 100) hebt den Wert mindestens auf dieses Vielfache
const DECAY := [0.0, 0.95, 0.72, 0.55, 0.5, 0.55]    # Wert je Sekunde, der außer Sicht abfällt, je Stufe (höher = schneller ruhig)
const LOST_SIGHT_GRACE := 4.0            # so lange nach der letzten Sichtung fällt der Wert noch nicht
const SHOP_DECAY := 4.0                  # im Laden fällt er so viel schneller (Verstecken)
const SWAP_DECAY := 2.5                  # nach einem Fahrzeugwechsel (Täterbeschreibung passt nicht mehr) so viel schneller
const HIDDEN_DECAY := 1.4                # weit vom letzten bekannten Ort und außer Sicht: so viel schneller
const HIDDEN_DISTANCE := 60.0
const SEEN_RAISE_LEVEL := 2              # ab dieser Stufe erkennt jede Streife, die dich (passend zur Beschreibung) sieht, sofort
const ATTENTION_ON_SIGHT := 70.0         # dann steigt die Aufmerksamkeit mindestens darauf (= Verfolgung)
const REPORT_ATTENTION_MAX := 60.0       # eine Meldung hebt die Aufmerksamkeit höchstens darauf (die Streife kennt nur den Ort, nicht dich)
const RECOGNIZE_TIME := 3.0              # so lange muss eine Streife dich in einem neuen Fahrzeug sehen, bis sie das neue Bild hat

# --- Streife zu Fuß ---
const SEARCH_SECONDS := 40.0             # so lange sucht die Streife am letzten bekannten Ort
const SEARCH_FROM_LEVEL := 1             # ab dieser Stufe geht die Streife zum letzten bekannten Ort

# --- Streifenwagen und Sperren ---
## Lagestufen (Auftrag 65): Der Spieler sieht 1 bis 5 Sterne, dahinter liegen 14 Stufen. Aus der Stufe folgt alles, was kommt.
##   from      ab diesem Fahndungswert        star      so viele Sterne sieht der Spieler (Schwellen wie `STAR_AT`)
##   cars      die eine Obergrenze: Streifen, Mannschaftswagen, Sperren und Rettung zusammen
##   blocks    davon höchstens so viele Straßensperren          teams     davon höchstens so viele Mannschaftswagen
##   officers  so viele Beamte sind höchstens auf den Beinen (Fußstreife und Verstärkung zu Fuß eingeschlossen)
##   every     Abstand zwischen zwei Wagen einer Welle (s)      pause     Atempause, bis Ersatz für Ausfälle losfährt (s)
const STAGES := [
	{"from": 0.0, "star": 0, "cars": 0, "blocks": 0, "teams": 0, "officers": 14, "every": 8.0, "pause": 30.0},
	{"from": 24.0, "star": 1, "cars": 0, "blocks": 0, "teams": 0, "officers": 4, "every": 8.0, "pause": 30.0},
	{"from": 35.0, "star": 1, "cars": 1, "blocks": 0, "teams": 0, "officers": 5, "every": 8.0, "pause": 30.0},
	{"from": 46.0, "star": 2, "cars": 1, "blocks": 0, "teams": 0, "officers": 6, "every": 8.0, "pause": 30.0},
	{"from": 51.0, "star": 2, "cars": 2, "blocks": 0, "teams": 0, "officers": 8, "every": 7.0, "pause": 28.0},
	{"from": 68.0, "star": 3, "cars": 3, "blocks": 0, "teams": 0, "officers": 11, "every": 6.0, "pause": 25.0},
	{"from": 76.0, "star": 3, "cars": 4, "blocks": 1, "teams": 0, "officers": 12, "every": 5.0, "pause": 23.0},
	{"from": 84.0, "star": 3, "cars": 4, "blocks": 1, "teams": 0, "officers": 14, "every": 4.5, "pause": 21.0},
	{"from": 92.0, "star": 4, "cars": 5, "blocks": 2, "teams": 1, "officers": 16, "every": 4.0, "pause": 20.0},
	{"from": 105.0, "star": 4, "cars": 6, "blocks": 2, "teams": 1, "officers": 17, "every": 4.0, "pause": 18.0},
	{"from": 118.0, "star": 5, "cars": 7, "blocks": 3, "teams": 2, "officers": 19, "every": 3.5, "pause": 16.0},
	{"from": 134.0, "star": 5, "cars": 8, "blocks": 3, "teams": 2, "officers": 19, "every": 3.5, "pause": 15.0},
	{"from": 150.0, "star": 5, "cars": 9, "blocks": 4, "teams": 2, "officers": 19, "every": 3.5, "pause": 14.0},
	{"from": 166.0, "star": 5, "cars": 9, "blocks": 3, "teams": 3, "officers": 19, "every": 3.0, "pause": 12.0},
	{"from": 184.0, "star": 5, "cars": 9, "blocks": 2, "teams": 3, "officers": 19, "every": 3.0, "pause": 10.0},
]
const BLOCK_SHARE := 0.5                 # höchstens dieser Anteil der Plätze sind Sperren (auch wenn Rettungswagen Plätze belegen)
const SURPLUS_DELAY := 4.0               # sinkt die Lage, fahren überzählige Wagen nach so langer Zeit ab, einer nach dem anderen
const SURPLUS_EVERY := 2.0
const WAVE_SEEN := 20.0                  # Ersatz kommt nur, wenn sie dich in den letzten so vielen Sekunden gesehen haben (sonst kannst du entkommen)
const HOME_UNSEEN := 10.0                # Heimkehrer hinter deinem Rücken sind nach so langer Zeit weg (nur ab `HOME_FAR` und außer Sicht)
const HOME_FAR := 45.0
const HOME_NEAR := 120.0                 # Heimkehrer bis hierher halten neue Wagen auf (kein Stau vor Ort), aber höchstens `HOME_WAIT` lang
const HOME_WAIT := 25.0
const EMPTY_MAX := 3                     # mehr leere Wagen und Wracks räumt jemand ab, sobald du nicht hinsiehst
const EMPTY_FAR := 28.0
const FALLEN_MAX := 8                    # mehr gefallene Beamte bleiben nicht liegen (die ältesten zuerst, weg vom Spieler und außer Sicht)
const FALLEN_FAR := 25.0
const DIRECTION_COST := 220.0            # so viel längeren Weg nimmt ein Wagen in Kauf, um nicht aus derselben Richtung zu kommen wie die letzten (m)
# Größtwerte je Stern aus der Tabelle (für Prüfungen und die reine Verkehrsprobe `check_chase`; `check_wanted_stages` vergleicht sie)
const CARS_BY_LEVEL := [0, 1, 2, 3, 4, 7]    # Streifen und Mannschaftswagen ohne Sperren
const CARS_MAX := 9                      # nie mehr als so viele Einsatzwagen
const BLOCKS_BY_LEVEL := [0, 0, 0, 1, 2, 4]  # so viele Straßensperren an Ausfahrten je Stufe
const FIRST_CAR_DELAY := 2.0             # so lange nach Erreichen der Stufe fährt der erste Wagen los
const CAR_INTERVAL := 3.5                # Abstand zwischen zwei Sperren (Wagen: `every` in STAGES)
const OFFICERS_PER_CAR := 3              # so viele Beamte steigen aus
# Mannschaftswagen (Auftrag 56): Kastenwagen mit Einsatzzug, der eine Linie bildet
const TEAMS_BY_LEVEL := [0, 0, 0, 0, 1, 3]    # so viele der Wagen aus CARS_BY_LEVEL sind höchstens Mannschaftswagen
const TEAM_SIZE := 5                     # so viele steigen aus (Schiebetür rechts), jeder zweite mit Schild
const TEAM_LIMIT := 19                   # Obergrenze aller Beamten, solange ein Einsatzzug aussteigt (sonst OFFICERS_MAX)
const TEAM_HEALTH := 1.35                # Helm, Weste und Schild: so viel mehr als ein Beamter
const TEAM_LINE_AHEAD := 5.0             # so weit vor dem Wagen (zum Täter hin) steht die Linie (Meter)
const TEAM_LINE_STEP := 1.25             # Abstand der Leute in der Linie
const TEAM_LINE_SPEED := 2.6             # so schnell gehen sie an ihren Platz (Meter je Sekunde)
const TEAM_LINE_FREE := true             # Auftrag 63: die Linie weicht versperrten Plätzen aus (false: wie vorher)
const TEAM_LINE_TIME := 22.0             # so lange hält sie, dann rücken sie vor (Sekunden)
const TEAM_EXIT_STAGGER := 0.6           # einer nach dem anderen
# Wieder einsteigen (Auftrag 56): Ist der Gesuchte weg, steigen die Beamten ein und fahren hinterher; ohne Beamte bleibt der Wagen leer stehen
const RETARGET_MOVE := 25.0              # so weit muss er sich entfernt haben, damit ein Wagen unterwegs ein neues Ziel bekommt (Meter)
const RETARGET_EVERY := 2.0              # s
const RESUME_DISTANCE := 85.0            # so weit weg vom angekommenen Wagen: einsteigen und hinterher
const RESUME_AFTER := 6.0                # frühestens so lange nach der Ankunft
const BOARD_TIME := 14.0                 # so lange dauert das Einsteigen höchstens
const BOARD_AWAY := 5.0                  # weit weg vom Spieler und ungesehen: so lange, dann sitzen alle drin
const BOARD_REACH := 2.6                 # so nah am Wagen ist man drin (Abstand zur Karosserie, Meter)
const BOARD_AT_DOOR := 1.1               # so nah am erreichbaren Punkt vor der Tür gilt er als angekommen (`go_to` hält 0,8 m davor)
const BOARD_SPEED := 3.4                 # Lauftempo zum Wagen
const EMPTY_KEEP := 60.0                 # leerer Wagen verschwindet frühestens nach so langer Zeit, nur weit weg und ungesehen
const CREW_HOSTILE := 40.0               # so lange bleiben Beamte nach dem Diebstahl ihres Wagens schussbereit
const CREW_LOOSE_TIME := 45.0            # Sanitäter und Feuerwehrleute ohne Wagen bleiben so lange auf der Straße
const EXIT_STAGGERED := true             # Beamte steigen nacheinander aus, an ihrer Tür (false: wie vorher, sofort am Schlag)
const EXIT_FIRST := 0.4                  # so lange nach dem Halten steigt der erste Beamte aus (Sekunden)
const EXIT_STAGGER := 0.45               # jeder weitere Beamte so viel später (Fahrer zuerst, dann die Beifahrerseite)
const EXIT_WALK := 1.2                   # Gehtempo beim Aussteigen (Meter je Sekunde)
const OFFICERS_MAX := 14                 # nie mehr als so viele Beamte auf der Karte (Streife, Verstärkung, Wagen)
const CAR_STAY := 110.0                  # so lange bleibt ein Wagen am Ort, dann fährt er weiter (Sekunden)
const CAR_RELEASE_DISTANCE := 6.0        # Beamte steigen so weit neben dem Wagen aus
const BLOCK_MIN_PLAYER := 38.0           # Sperren stehen nie näher als das am Spieler
const BLOCK_BACK := 18.0                 # Abstand der Sperre vor dem Ende der Ausfahrtsspur (Meter)
const BLOCK_STAY := 180.0                # so lange hält eine Sperre, wenn die Stufe nicht fällt
const HOSTILE_AT_LEVEL := 4              # ab dieser Stufe schießen die Beamten sofort (feindlich ohne Warnung)
const HOSTILE_REFRESH := 12.0            # Dauer, die die Streife dann bewaffnet bleibt (wird aufgefrischt)
const SURROUND_FROM_LEVEL := 3            # ab dieser Stufe fahren die Wagen von verschiedenen Seiten an (umzingeln)
const SURROUND_RADIUS := 28.0            # Abstand der Zielpunkte vom letzten bekannten Ort (Meter); 0 = alle zum selben Punkt

# --- Strang police3: Rammen, Deckung, Funkruf (jeder Teil einzeln abschaltbar) ---
const RAM_ENABLED := true                # Streifenwagen schubsen das Spielerauto seitlich am Heck an (false: wie vorher)
const RAM_FROM_LEVEL := 3                # ab dieser Stufe
const RAM_RANGE := 5.5                   # so nah (Meter, Mitte zu Mitte) muss der Streifenwagen am Spielerauto sein
const RAM_COOLDOWN := 7.0                # Abklingzeit je Streifenwagen (Sekunden); größer = seltener
const RAM_IMPULSE := 5.5                 # seitlicher Schubs in m/s Geschwindigkeitsänderung (klein: ein Schubs, kein Wegschleudern)
const RAM_IMPACT := 9.0                  # Aufprallgeschwindigkeit für das Schadenssystem (m/s); Schaden ergibt sich aus `Balance`
const RAM_MIN_SPEED := 3.0               # steht das Spielerauto, wird nicht gerammt
const COVER_ENABLED := true              # Beamte gehen hinter ihren Streifenwagen in Deckung und zielen von dort (false: wie vorher)
const COVER_FROM_LEVEL := 3
const COVER_BEHIND := 1.6                # so weit hinter der Karosserie (von der Fahndungsstelle aus gesehen) steht der Beamte
const COVER_HOLD := 14.0                 # so lange bleiben sie in Deckung, dann rücken sie vor (Sekunden)
const COVER_RAIL_CLEAR := 3.5            # Deckung liegt mindestens so weit von Gleisen weg (Meter)
const RADIO_ENABLED := true              # ein Schuss in Sichtweite einer Streife ruft Verstärkung früher (false: wie vorher)
const RADIO_RANGE := 55.0                # so weit darf der Beamte vom Schuss weg sein
const RADIO_DELAY := 0.5                 # der nächste Wagen fährt nach so langer Zeit los (statt nach dem normalen Abstand)
const RADIO_EXTRA_CARS := 1              # so viele Wagen fahren sofort statt erst mit der nächsten Welle (Auftrag 65: nie über `cars` der Lagestufe)
const RADIO_STAY := 45.0                 # frühestens so lange danach wirkt der nächste Funkruf (Sekunden)

# --- Strang police5: Verhalten der Beamten zu Fuß (jeder Teil einzeln abschaltbar) ---
const KEEP_DISTANCE_ENABLED := true      # feindliche Beamte halten Abstand statt auf die Füße des Spielers zu laufen (false: wie vorher)
const KEEP_DISTANCE := 8.0               # so nah kommt ein feindlicher Beamte dem Spieler (Meter, flach); darin zielt er
const SPREAD_ENABLED := true             # die Beamten eines Wagens bekommen je eigene Deckung und Vorrückpunkt (false: alle auf einen Punkt)
const SPREAD_STEP := 2.2                 # Abstand zwischen zwei Beamten eines Wagens beim Vorrücken (Meter, seitlich)

# --- Der Gesuchte sitzt in Bus oder Bahn (Auftrag 63, `ride_stop.gd`) ---
const RIDE_STOP_ENABLED := true          # false: wie vorher (Beamte stellen sich um den Wagen und niemand kommt weiter)
const RIDE_SEEN_BEFORE := 3.0            # wer dich so kurz vor dem Einsteigen gesehen hat, weiß, wo du sitzt (Sekunden)
const RIDE_PEEK_RANGE := 8.0             # so nah sieht ein Beamter durch die Scheibe (Meter)
const RIDE_PEEK_TIME := 1.2              # so lange muss er hinschauen, bis er dich erkennt
const RIDE_FORCE_RANGE := 45.0           # erst wenn so nah Beamte oder ihr Wagen sind, wird der Bus angehalten
const RIDE_FORGET := 60.0                # so lange ohne Beamte in der Nähe, dann haben sie den Wagen verloren
const RIDE_BOARD_WAIT := 13.0            # so lange wartet der stehende Wagen auf Beamte, dann fährt er weiter
const RIDE_BOARD_WAIT_TRAM := 38.0       # an der Bahn länger: Von der Straße geht es nur über Rampe oder Stufen auf den Bahnsteig (bis 110 m Weg)
const RIDE_RETRY := 25.0                 # frühestens so lange danach wird er noch einmal angehalten
const RIDE_OP_MAX := 70.0                # nie länger als das steht der Wagen insgesamt
const RIDE_WALK := 1.6                   # Gehtempo der Beamten im Gang (m/s)
const RIDE_GRAB_DIST := 1.05             # so nah greifen sie zu
const RIDE_GRAB_TIME := 1.1              # so lange hast du dann noch Zeit wegzukommen
const RIDE_KEEP_CLEAR := 30.0            # so weit vor dem Wagen gehen Beamte von der Fahrbahn
const RIDE_CAR_MOVE := 4.0               # steht ein Einsatzwagen im Weg, steigen seine Leute nach so vielen Sekunden Stillstand ein
const RIDE_CAR_FORCE := 12.0             # und spätestens dann fährt er weg

# --- Rettungsdienst ---
const EMS_DELAY_MIN := 6.0               # so lange nach dem Unfall, bis ein Wagen losfährt (Sekunden, gewürfelt)
const EMS_DELAY_MAX := 11.0
const EMS_MAX := 2                       # so viele Rettungswagen gleichzeitig
const EMS_CREW := 2                      # Sanitäter je Wagen
const EMS_TREAT_TIME := 4.5              # so lange dauert die Behandlung
const EMS_WALK_TIMEOUT := 22.0           # so lange darf der Weg zum Verletzten dauern, sonst gilt er als erreicht
const EMS_REACH := 1.9                   # so nah am Verletzten gilt er als erreicht
const EMS_COVER_AFTER := 3.0             # so lange nach Ankunft decken sie einen Toten zu
const EMS_REMOVE_AFTER := 22.0           # so lange liegt ein zugedeckter Toter noch, dann ist er weg (kein langes Verweilen)
const EMS_REVIVE_HEALTH := 0.5           # Anteil der Gesundheit nach der Behandlung
const EMS_RETURN_TIMEOUT := 18.0         # so lange darf der Rückweg zum Wagen dauern, dann verschwindet die Crew trotzdem
const EMS_SCAN := 1.0                    # so oft sucht das System nach Verletzten
const EMS_FORGET := 120.0                # so lange wird ein Verletzter, der nicht versorgt werden kann, noch gemerkt
const EMS_SEED := 55021

# --- Feuerwehr ---
const FIRE_DELAY := 9.0                  # so lange nach dem Brandbeginn bis der Wagen losfährt
const FIRE_TRUCKS_MAX := 1
const FIRE_TREAT_TIME := 6.0             # so lange löscht die Mannschaft
const FIRE_REACH := 5.5                  # so nah am Wrack stehen sie beim Löschen
const FIRE_CREW := 2

# --- Vorrat fertiger Einsatzkräfte (Auftrag 56, `figure_reserve.gd`, docs/leistung.md) ---
const OFFICER_RESERVE := 12              # so viele Beamte stehen fertig gebaut bereit (OFFICERS_MAX minus die zwei der Streife); 0 = aus
const TEAM_RESERVE := 5                  # Einsatzzug (ein Mannschaftswagen)
const EMS_RESERVE := 4                   # Sanitäter (zwei Wagen)
const FIRE_RESERVE := 2
const RESERVE_LOW := 3                   # solange gejagt wird, erst nachbauen, wenn weniger als so viele bereitstehen (sonst danach in Ruhe)
const RESERVE_STEP_FRAMES := 6           # ein Bauschritt (ein paar ms) höchstens alle so viele Bilder
const ORDER_PERIOD := 0.3                # so oft bekommt jeder Beamte in der Verfolgung einen neuen Auftrag (reihum, nicht alle in einem Bild)

# --- Anzeige ---
const HUD_TOP := 32.0                    # Abstand der Sterne vom oberen Rand (oben rechts seit Auftrag 56)
const STAR_SIZE := 33                    # Kantenlänge eines Sterns
const ARROW_FROM_LEVEL := 3              # ab dieser Stufe zeigt ein Pfeil am Rand zur nächsten Streife
const ARROW_MARGIN := 46.0               # Abstand des Pfeils vom Bildrand
const ARROW_NEAR := 14.0                 # näher als das ist keine Richtung nötig (Pfeil aus)
