class_name TrafficBalance
extends RefCounted
## Stellwerte des Straßenverkehrs (Auftrag 54, Teil Verkehr). Alles, was man zum Abstimmen dreht, steht hier; die Rechnung
## steht in `traffic_sim.gd`, das Netz in `traffic_net.gd`. Einheiten: Meter, Sekunden, m/s.

const STEP := 1.0 / 25.0                 # fester Rechenschritt der Simulation (das Bild blendet dazwischen über)
const MAX_FRAME_STEPS := 4               # so viele Schritte holt das System je Bild höchstens nach

# --- Dichte nach Uhrzeit: (Stunde, Autos, Räder und Roller); dazwischen wird gerade verbunden ---
const DENSITY := [
	[0.0, 7, 6], [5.0, 7, 6], [6.5, 12, 7], [7.5, 22, 9], [8.5, 27, 10], [10.0, 22, 10], [12.0, 24, 10],
	[15.0, 24, 10], [17.0, 28, 10], [19.0, 24, 9], [21.0, 17, 8], [22.5, 10, 6], [24.0, 7, 6],
]
const SPAWN_EVERY := 1.4                  # alle so viele Sekunden eine Chance auf ein neues Fahrzeug am Rand
const SPAWN_CLEAR := 14.0                 # so viel Platz muss am Spurbeginn frei sein
const SPAWN_AWAY := 32.0                  # nicht näher am Betrachter einsetzen (kein Aufpoppen vor der Nase)
# --- Verkehr um den Betrachter (Auftrag 56) ---
## Die Karte ist fünfmal so groß wie zuerst; die Dichte oben gilt für ein Fenster um den Betrachter (rund die alte Karte), nicht für
## die ganze Fläche. Fahrzeuge kommen am Rand des Fensters dazu (weiter weg, als Fahrzeugkörper gebaut werden) oder an einer echten
## Einfahrt am Kartenrand und verschwinden, wenn sie das Fenster verlassen. Busse fahren ihre ganze Linie.
const WINDOW := 235.0                     # Radius des Fensters
const WINDOW_IN := 185.0                  # neue Fahrzeuge zwischen WINDOW_IN und WINDOW (Körper gibt es bis 160 m)
const WINDOW_OUT := 275.0                 # weiter weg: Fahrzeug verlässt die Simulation
const WINDOW_JUMP := 60.0                 # springt der Betrachter weiter als das, wird das Fenster neu gefüllt
const DETOUR_TRIES := 6                   # so viele Zwischenstationen werden für einen Umweg probiert
const EM_WINDOW_IN := 170.0               # Einsatzfahrzeuge setzen so weit vom Betrachter ein ...
const EM_WINDOW_OUT := 300.0              # ... bis höchstens so weit (oder an einer echten Einfahrt)
const DETOUR_CHANCE := 0.45               # Anteil der Fahrten, die erst über eine Zwischenstation im Viertel führen

# --- Fahren ---
const ACCEL := 2.2                        # Beschleunigung Auto (m/s²)
const ACCEL_BUS := 1.3
const ACCEL_BIKE := 1.0
const BRAKE := 7.5                        # stärkste Verzögerung eines Pkw (Notbremsung, m/s²)
const BUS_ALARM_WAIT := 25.0               # nach einem Schuss im Bus: so lange steht er mit offenen Türen, bis der Fahrer weiterfährt (Auftrag 67)
const BUS_ROLL_OUT := 2.2                  # so bremst ein Bus, dessen Fahrer tot ist (m/s²)
const BRAKE_BUS := 4.5                    # Notbremsung eines Busses (schwer, Fahrgäste stehen)
const BRAKE_BIKE := 4.5
const COMFORT := 2.6                      # bequemes Bremsen: daraus rechnet sich das Tempo vor Hindernissen
const BUS_COMFORT := 1.6                  # Bus: Komfortbremsung 1,2 bis 2 m/s²
const COMFORT_CAP := 1.35                 # bequeme Bremsung höchstens so viel mal COMFORT (Bus rund 2,2, Pkw rund 3,5 m/s²)
const URGENT_EXCESS := 1.0                # liegt das Tempo mehr als so viel (m/s) über dem Sollwert, bremst es mit voller Kraft
const DRIVER_REACTION_MIN := 0.3          # Reaktionszeit des Fahrers auf ein plötzliches Hindernis (Sekunden, fest je Fahrzeug)
const DRIVER_REACTION_MAX := 0.8
const OBSTACLE_PLAN_EXTRA := 10.0         # Vorausschau-Zuschlag zum Bremsweg (Meter)
const REACTION := 0.5                     # Reaktionszeit im Abstandsmodell (Krauss)
const MIN_GAP := 1.6                      # so viel Luft bleibt vor dem Vordermann im Stand
const LOOK_AHEAD := 42.0                  # so weit voraus schauen die Fahrzeuge
const LATERAL_ACCEL := 2.5                # Querbeschleunigung in Kurven (steckt schon in den Spurdaten, `LATERAL_ACCEL` in build_lanes.py)
const REAR_AXLE := 0.58                   # Hinterachse hinter der Mitte, als Anteil der halben Länge (Auftrag 63)
const PACE_MIN := 0.82                    # persönliches Tempo als Anteil des Spurtempos
const PACE_MAX := 1.0
const TWO_WHEELERS := ["bike", "scooter", "motorbike"]
const MOTORBIKE_SHARE := 16                # von 100 Zweirädern sind so viele Motorräder (sie fahren im Tempo der Autos mittig in der Spur)
const ACCEL_MOTORBIKE := 3.2
const BIKE_SPEED := 5.2
const SCOOTER_SPEED := 6.2
## Gänge der Radfahrer im Verkehr (Auftrag 55, riders3): jeder Radler hat einen festen Gang (aus seinem Samen, Gang 2 bis 4) und fährt das
## dazu passende Reisetempo (km/h); die Kurbel dreht im Takt von Tempo und Gang, im Stand und beim Ausrollen steht sie (Freilauf).
## false = wie früher (alle um 18 km/h, Kurbel nach Tempo).
const BIKE_GEARS_ON := true
const BIKE_AI_KMH := [20.0, 25.0, 30.0]    # Reisetempo in Gang 2, 3, 4
const BIKE_PACE_SPREAD := 0.3              # wie viel der zufälligen Tempo-Streuung (0,9 bis 1,1) übrig bleibt
const BIKE_PEDAL_MIN_SPEED := 0.6          # m/s: darunter wird nicht getreten (kein Zittern der Kurbel im Stand)

# --- Kreuzungen ---
const REQUEST_BRAKE := 4.0                # Anfrage an die Kreuzung, wenn man mit dieser Verzögerung noch halten kann
const REQUEST_MIN := 7.0
const YIELD_HORIZON := 3.2                # so früh kommende Vorfahrtberechtigte zählen (Sekunden bis zur Haltelinie)
const ROOM_PATIENCE := 6.0                # so lange wartet man an der Linie, bevor eine knappere Lücke reicht (s)
const YIELD_PATIENCE := 5.0               # so lange wartet man auf Vorfahrtberechtigte, dann gilt nur noch die Reservierung
const TURN_PATIENCE := 7.0                 # wer so lange an der Haltelinie steht, ist als Nächster dran (s), Auftrag 63
const RING_FILL := 0.34                   # Kreisel: Einfahrt nur, wenn der Ring höchstens so voll ist
const STORAGE_EXTRA := 1.0                # Platz hinter einer Kreuzung/Gleiszone über die Wagenlänge hinaus
const STORAGE_LOOKAHEAD := 1.5            # ein fahrender Vordermann zählt so viele Sekunden voraus (Meter = Tempo × Sekunden)
const STOP_BEHIND_LINE := 0.25            # Abstand der Front zur Haltelinie

# --- Bahn ---
const RAIL_MARGIN := 0.4                  # so weit vor der Gleiszone bleibt die Front stehen
const RAIL_RADIUS := 7.0                  # Zug näher als so viel am Übergang (Meter)
const RAIL_EXTRA_HORIZON := 1.5           # Reserve über die Räumzeit hinaus (Sekunden)
const RAIL_ASK_EVERY := 0.2               # Rückfrage beim Bahnsystem höchstens so oft (je Zone)

# --- Hindernisse (Spieler, Passanten, Spielerauto, Rad) ---
const OBSTACLE_MARGIN := 0.45             # seitlicher Zuschlag im Korridor
const OBSTACLE_SPEED_MARGIN := 0.12       # dazu je m/s Tempo
const OBSTACLE_SAMPLE := 1.0              # Abstand der Probepunkte entlang des Weges
const SQUEEZE_AFTER := 4.0                # steht so lange jemand am Rand und rührt sich nicht, fährt man im Schritt knapp an ihm vorbei (s) …
const SQUEEZE_MARGIN := 0.12              # … mit so viel Luft (m) …
const SQUEEZE_SPEED := 1.4                # … so langsam (m/s; darunter trifft `impact` niemanden) …
const SQUEEZE_TIME := 4.0                 # … und so lange noch, nachdem er rollt (s)
const OBSTACLE_REACH := 30.0
const HORN_AFTER := 3.0                   # so lange blockiert der Spieler, bis gehupt wird
const HORN_EVERY := 4.0
# --- Wirkung der Hupe (Auftrag 63): Leute vor dem Wagen gehen zur Seite, stehende Autos rücken auf, weichen oder setzen zurück
const HORN_KEY_EVERY := 0.7                # Taste gehalten: so oft hupt der eigene Wagen (s)
const HORN_REACH := 14.0                   # so weit vor der Stoßstange wirkt sie auf Leute (m), dazu …
const HORN_REACH_TIME := 1.6               # … der Weg in so vielen Sekunden
const HORN_REACH_MAX := 26.0
const HORN_SIDE := 0.9                     # so weit neben dem Wagen steht jemand noch im Weg
const HORN_LEVEL := 0.45                   # wer so viel höher steht (Bahnsteig, Treppe), ist nicht im Weg
const HORN_CLEAR := 0.75                   # so viel Luft hat er danach
const HORN_STARTLE := 14.0                 # wer daneben steht, zuckt so weit weg noch zusammen
const HORN_STARTLE_SIDE := 5.0
const HORN_WALK := 2.3                     # Tempo beim Ausweichen (m/s), eilig: der Wagen ist in unter 2 s da
const HORN_RUN := 3.4
const HORN_CARS := 18.0                    # so weit vor der Stoßstange wirkt sie auf Autos
const HORN_ACTIVE := 5.0                   # so lange beeilt sich ein Angehupter
const HORN_HASTE := 1.15                   # so viel schneller fährt er
const HORN_CLOSE_UP := 0.9                 # so viel dichter rückt er auf (von `MIN_GAP`)
const HORN_BACK := 3.5                     # wer dem Wagen entgegen steht, setzt höchstens so weit zurück (m)

# --- Bus ---
const BUS_DWELL_MIN := 10.0
const BUS_DWELL_MAX := 18.0
const BUS_KERB_RAMP := 36.0              # so weit vor dem Halt beginnt der Bus, an den Bordstein zu ziehen (m), Auftrag 56
const BUS_KERB_OUT := 32.0               # und so weit danach ist er wieder in der Spurmitte
const BUS_KERB_SLOPE := 0.125            # höchstens so viel Seitenversatz je Meter Anfahrt (kurze Anfahrt = weniger Versatz)
const BUS_KERB_GAP := 0.14               # Spalt zwischen Bus und Bordstein (m)
const BUS_KERB_MARGIN := 0.08            # seitlicher Zuschlag im Hindernis-Korridor, solange der Bus am Bordstein entlangfährt (m)
const BUS_KERB_MAX := 4.2                # am Karolingerring liegt ein Parkstreifen zwischen Spur und Bordstein: rund 3,9 m
const BUS_SIDE := 0.8                      # so viel mehr Luft braucht ein Bus, um neben jemandem herzufahren (m), Auftrag 63
const BUS_TURN_IN := 22.0                 # nach dem Wenden am Kartenrand steht die Mitte des Busses so weit auf seiner neuen Linie (m)
const BUS_HOLD_AT := 4.0                  # ab dieser Restzeit wartet der Bus, solange jemand zur Tür geht (s)
const BUS_HOLD_MAX := 32.0                # höchstens so lange zusätzlich (zusammen mit der Standzeit rund 50 s)
const BUS_ORDER_DWELL := 8.0           # Polizeikontrolle: so lange steht der Bus mindestens (Auftrag 63, `ride_stop.gd` verlängert)

# --- Festgefahren ---
const STUCK_SPEED := 0.3                  # langsamer gilt als stehend
const STUCK_REMOVE := 25.0                # so lange stehen, außer Sicht herausnehmen (Auftrag 56: vorher 40)
const STUCK_REMOVE_NEAR := 120.0          # in Sicht erst viel später
const VISIBLE_RADIUS := 45.0
# Auftrag 67: Der Fahrer ist tot, niemand bremst. Das Auto rollt aus; auf Gleisen und in Kreuzungen schleppt es sich noch heraus.
const LIMP_DECEL := 2.4
const LIMP_CREEP := 2.2                    # m/s
const LIMP_CREEP_TIME := 9.0               # höchstens so lange (s)
const LIMP_KERB := 0.55                    # so weit kommt es dabei über den Rand seiner Spur (m)
const WRECK_REMOVE := 75.0                # Unfallauto verschwindet nach so langer Zeit, wenn der Spieler weg ist

# --- Maße (halbe Länge, halbe Breite; ohne Spiegel) und Aussehen ---
const DIMS := {
	"klein": [1.965, 0.95], "kombi": [2.34, 0.97], "limousine": [2.365, 0.98], "suv": [2.265, 1.0],
	"van": [2.74, 1.1], "taxi": [2.365, 0.98], "bus_solo": [6.04, 1.30], "firetruck": [3.95, 1.26], "mannschaftswagen": [3.02, 1.05], "rettungswagen": [3.05, 1.05],
	"kompakt": [2.15, 0.98], "coupe": [2.28, 1.03],          # Auftrag 56
	"minivan": [2.375, 1.0],
	"muellwagen": [3.8, 1.23], "kehrmaschine": [2.15, 0.75], "koffer": [3.6, 1.225], "abschlepper": [3.7, 1.225],      # Auftrag 69 (Stadtbetrieb)
	"bike": [0.9, 0.3], "scooter": [0.75, 0.28], "motorbike": [1.05, 0.4],
}
# --- Dienstwagen der Stadt (Auftrag 69, System `betrieb`): fahren als Autos mit, geschickt von `scripts/betrieb/service.gd`
const SERVICE_MODEL := {"garbage": "muellwagen", "parcel": "van", "cargo": "koffer", "sweeper": "kehrmaschine", "tow": "abschlepper", "home": "klein", "away": "klein", "errand": "klein"}
const SERVICE_PAINT := {"garbage": Color(0.93, 0.42, 0.05), "parcel": Color(0.86, 0.70, 0.10), "cargo": Color(0.88, 0.88, 0.86), "sweeper": Color(0.93, 0.42, 0.05), "tow": Color(0.80, 0.62, 0.06)}
# --- Einsatzfahrzeuge (Auftrag 55, System `wanted`): Streifenwagen, Rettungswagen, Feuerwehr ---
const EM_MODEL := {"police": "limousine", "ambulance": "rettungswagen", "fire": "firetruck"}   # Karosserie je Art (Maße aus DIMS)
const EM_PAINT := {"police": Color(0.86, 0.89, 0.95), "ambulance": Color(0.95, 0.95, 0.92), "fire": Color(0.72, 0.1, 0.08)}
const TEAM_MODEL := "mannschaftswagen"    # Karosserie des Mannschaftswagens der Polizei (Auftrag 56, tools/build_teamvan.py)
const EM_CREW := {"police": 3, "ambulance": 2, "fire": 3}   # so viele Einsatzkräfte sitzen drin, wenn er kommt
const TEAM_CREW := 5                      # ... im Mannschaftswagen
const EM_RAM_SPEED := 9.0                 # m/s: erst ein so harter Stoß legt einen Einsatzwagen still (darunter fährt er weiter)
const EM_SPEED_FACTOR := 1.3              # Reisetempo gegenüber dem Spurtempo (Sonderrecht)
const EM_SPEED_MAX := 17.0                # m/s, höchstens (rund 60 km/h)
const EM_ACCEL := 3.4                     # Beschleunigung (m/s²)
const EM_COMFORT := 4.5                   # bequemes Bremsen: er bremst später als ein Pkw
const EM_YIELD_AHEAD := 38.0              # so weit voraus weichen Fahrzeuge der Fahrspur aus (Meter vor dem Einsatzfahrzeug)
const EM_PULL_LAT := 1.25                 # (früher fester Versatz der Ausweichenden; heute bis an den Rand der Spur, `TrafficPursuit.lat_range`)
const EM_YIELD_SPEED := 3.2               # Ausweichende fahren höchstens so schnell, solange sie nach rechts rücken (m/s)
const EM_YIELD_CREEP := 1.3               # steht der Wagen dicht hinter ihnen: Schritttempo, aber nie ganz stehen (m/s)
const EM_YIELD_PATIENCE := 6.0            # so lange schleichen sie, wenn er trotzdem nicht vorbeikommt (s) ...
const EM_YIELD_RUN := 7.0                 # ... dann fahren sie so lange normal voraus und machen dort wieder Platz (s)
# --- Rettungsgasse, Vorbeifahren, Entklemmen (Auftrag 56, `traffic_pursuit.gd`) ---
const PLAN_EVERY := 0.2                   # so oft sucht ein Einsatzfahrzeug seinen Versatz neu (s)
const PLAN_STEP := 2.0                    # Abstand der Proben auf dem Weg (m)
const PLAN_REACH_MAX := 44.0              # so weit schaut der Seitenplan höchstens
const PLAN_SLOPE := 0.42                  # so viel seitlich je Meter Fahrt
const PLAN_SLOPE_SLOW := 0.8              # ... im Schritttempo, mit vollem Einschlag
const PASS_SIDE := 0.14                   # Luft zur Seite beim Vorbeifahren (m)
const PASS_SIDE_PERSON := 0.55            # ... neben Menschen und Rädern (m)
const EM_KERB := 0.35                     # Einsatzfahrzeuge dürfen so weit über die Kante (Bordstein, Gleisbett); bei 0,5 m stehen die Laternen (Auftrag 56)
const PASS_KERB := 0.2                    # Zivile, die an einem Hindernis vorbeifahren
const PASS_KERB_AFTER := 9.0               # stehen sie so lange (s), nehmen sie auch den Gehweg halb mit ...
const PASS_KERB_LATE := 0.9                # ... so weit (m)
const PARK_FROM := 26.0                    # so weit vor dem Einsatzort zieht ein Einsatzfahrzeug an den Rand (m)
const YIELD_KERB := 0.15                  # Ausweichende
const LAT_RATE_EM := 2.4                  # m/s seitlich, höchstens (Einsatzfahrzeug in Fahrt)
const LAT_RATE := 0.9                     # m/s seitlich, Zivile
const LAT_SLOPE := 0.22                   # ... und höchstens so viel je Meter Fahrt (rund 12 Grad schräg), Auftrag 63
const LAT_ACCEL := 1.2                    # Querbeschleunigung beim Rücken zur Seite (m/s²)
const LAT_ACCEL_EM := 3.5
const EASE_OFF := 0.012                   # verhakt: so weit rückt einer je Schritt vom anderen weg (m)
const EM_STOP_WIDTH := 4.2                # auf schmaleren Einbahnstraßen halten Einsatzwagen ungern (es käme keiner mehr vorbei)
const GRIDLOCK_PATIENCE := 12.0           # so lange wartet jeder an der Haltelinie auf Stehende in der Kreuzung (s)
const EM_FOOT_MAX := 60.0                 # weiter als so weg vom Ziel steigt niemand aus (m)
const EM_FOOT_ANY := 45.0                 # so nah am Ziel dürfen sie überall aussteigen (m)
const EM_FOOT_LAST := 130.0               # nach mehreren vergeblichen Versuchen laufen sie auch von so weit her (m)
const PASS_ROOM := 3.4                    # so viel mehr Abstand bleibt vor stehenden Einsatzwagen, Unfall- und fremden Autos (m)
const EM_LEAVE_RUN := 45.0                # so weit fährt ein Einsatzwagen nach dem Einsatz noch mit Blaulicht (m)
const PASS_WAIT := 1.8                    # so lange wartet ein ziviles Fahrzeug hinter etwas Stehendem, bis es vorbeifährt (s)
const PASS_REACH := 24.0
const PASS_NEED := 9.0                    # so viel freier Weg gehört dazu (m, plus halbe Wagenlänge)
const PASS_SPEED := 4.2                   # m/s beim Vorbeifahren
const PASS_ONCOMING := 48.0               # auf die Gegenspur nur, wenn so weit niemand entgegenkommt (m)
const TURN_AHEAD := 5.0                   # so weit voraus reicht die Wendeschleife (m)
const TURN_TIME := 2.6                    # so lange dauert sie (s)
const CIVIL_TURN_AFTER := 14.0            # so lange steht ein Auto, bis es wendet (nur Straßen mit Gegenspur)
const EM_JAM_REVERSE := 1.6               # Einsatzfahrzeug steht so lange: zurücksetzen (s)
const EM_JAM_REROUTE := 4.0               # ... anderer Weg oder wenden
const EM_DETOUR := 300.0                  # so viel länger (m) darf der andere Weg höchstens sein
const EM_JAM_LEAVE := 8.0                 # ... die Beamten steigen aus und laufen
const EM_JAM_RAIL := 14.0                 # vor einer Bahn darf es so lange warten
const EM_REVERSE := 5.0                   # m
const EM_REVERSE_SPEED := 2.4             # m/s
const EM_PATIENCE := 1.0                  # so lange achtet ein Einsatzfahrzeug an der Haltelinie auf Stehende in der Kreuzung (s)
const EM_DEFER_STILL := 5.0                # steckt es selbst länger fest, warten sie nicht mehr darauf: sonst hält jeder den anderen auf (s)
const EM_JUNCTION_HORIZON := 34.0         # an Kreuzungen halten Fremde zurück, wenn ein Einsatzfahrzeug so nah an der Haltelinie ist (m)
const EM_ARRIVE_DIST := 0.8               # so nah an der Zielmarke gilt es als angekommen (m)
const CAR_WEIGHTS := [["klein", 3.0], ["kombi", 2.4], ["limousine", 2.2], ["suv", 1.6], ["van", 1.0], ["taxi", 0.7],
	["kompakt", 0.55], ["coupe", 0.35], ["minivan", 0.8]]          # Auftrag 56: selten
const PAINTS := [
	Color(0.725, 0.737, 0.753), Color(0.114, 0.122, 0.137), Color(0.902, 0.902, 0.886), Color(0.141, 0.204, 0.306),
	Color(0.478, 0.122, 0.122), Color(0.337, 0.353, 0.376), Color(0.184, 0.29, 0.227), Color(0.541, 0.561, 0.588),
	Color(0.78, 0.714, 0.541), Color(0.227, 0.247, 0.275), Color(0.082, 0.09, 0.102), Color(0.847, 0.847, 0.831),
	Color(0.353, 0.141, 0.188), Color(0.165, 0.353, 0.541),
]
# --- Fahrdienste (Auftrag 66, `hail_brand.gd`, `ride_hail.gd`)
const HAIL_DWELL := 9.0                    # s, so lange steht der Wagen am Rand, wenn niemand trödelt
const SIGNAL_AHEAD := 26.0                 # m vor dem Abbiegen geht der Blinker an (Auftrag 69)
const SIGNAL_ANGLE := 0.55                 # … ab so viel Biegung (rad)
const NEVER_BLINKS := 12                   # so viele von hundert blinken nie
const HAIL_BLINK := 14.0                   # m vor dem Halt gehen die Warnblinker an
const HAIL_PULL := 34.0                    # m vor dem Halt zieht er nach rechts
const HAIL_KERB := 0.1                     # so weit darf er dabei über seinen Streifen hinaus (m)
const TAXI_PAINT := Color(0.93, 0.78, 0.18)
const BUS_PAINT := Color(0.85, 0.86, 0.88)
