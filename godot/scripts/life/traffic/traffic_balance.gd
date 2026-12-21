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
const DETOUR_CHANCE := 0.45               # Anteil der Fahrten, die erst über eine Zwischenstation im Viertel führen

# --- Fahren ---
const ACCEL := 2.2                        # Beschleunigung Auto (m/s²)
const ACCEL_BUS := 1.3
const ACCEL_BIKE := 1.0
const BRAKE := 7.5                        # stärkste Verzögerung eines Pkw (Notbremsung, m/s²)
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
const LATERAL_ACCEL := 2.2                # Querbeschleunigung in Kurven (steckt schon in den Spurdaten)
const PACE_MIN := 0.82                    # persönliches Tempo als Anteil des Spurtempos
const PACE_MAX := 1.0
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
const OBSTACLE_REACH := 30.0
const HORN_AFTER := 3.0                   # so lange blockiert der Spieler, bis gehupt wird
const HORN_EVERY := 4.0

# --- Bus ---
const BUS_DWELL_MIN := 10.0
const BUS_DWELL_MAX := 18.0
const BUS_KERB_RAMP := 26.0              # so weit vor dem Halt beginnt der Bus, an den Bordstein zu ziehen (m), Auftrag 56
const BUS_KERB_OUT := 20.0               # und so weit danach ist er wieder in der Spurmitte
const BUS_KERB_SLOPE := 0.075            # höchstens so viel Seitenversatz je Meter Anfahrt (kurze Anfahrt = weniger Versatz)
const BUS_KERB_GAP := 0.14               # Spalt zwischen Bus und Bordstein (m)
const BUS_KERB_MAX := 2.4
const BUS_TURN_IN := 22.0                 # nach dem Wenden am Kartenrand steht die Mitte des Busses so weit auf seiner neuen Linie (m)
const BUS_HOLD_AT := 4.0                  # ab dieser Restzeit wartet der Bus, solange jemand zur Tür geht (s)
const BUS_HOLD_MAX := 32.0                # höchstens so lange zusätzlich (zusammen mit der Standzeit rund 50 s)

# --- Festgefahren ---
const STUCK_SPEED := 0.3                  # langsamer gilt als stehend
const STUCK_REMOVE := 40.0                # so lange stehen, außer Sicht herausnehmen
const STUCK_REMOVE_NEAR := 120.0          # in Sicht erst viel später
const VISIBLE_RADIUS := 45.0
const WRECK_REMOVE := 75.0                # Unfallauto verschwindet nach so langer Zeit, wenn der Spieler weg ist

# --- Maße (halbe Länge, halbe Breite; ohne Spiegel) und Aussehen ---
const DIMS := {
	"klein": [1.965, 0.95], "kombi": [2.34, 0.97], "limousine": [2.365, 0.98], "suv": [2.265, 1.0],
	"van": [2.74, 1.1], "taxi": [2.365, 0.98], "bus_solo": [6.04, 1.30], "firetruck": [3.95, 1.26],
	"bike": [0.9, 0.3], "scooter": [0.75, 0.28],
}
# --- Einsatzfahrzeuge (Auftrag 55, System `wanted`): Streifenwagen, Rettungswagen, Feuerwehr ---
const EM_MODEL := {"police": "limousine", "ambulance": "van", "fire": "firetruck"}   # Karosserie je Art (Maße aus DIMS)
const EM_PAINT := {"police": Color(0.86, 0.89, 0.95), "ambulance": Color(0.95, 0.95, 0.92), "fire": Color(0.72, 0.1, 0.08)}
const EM_SPEED_FACTOR := 1.3              # Reisetempo gegenüber dem Spurtempo (Sonderrecht)
const EM_SPEED_MAX := 17.0                # m/s, höchstens (rund 60 km/h)
const EM_ACCEL := 3.4                     # Beschleunigung (m/s²)
const EM_COMFORT := 4.5                   # bequemes Bremsen: er bremst später als ein Pkw
const EM_YIELD_AHEAD := 38.0              # so weit voraus weichen Fahrzeuge der Fahrspur aus (Meter vor dem Einsatzfahrzeug)
const EM_PULL_LAT := 1.25                 # so weit rücken Ausweichende nach rechts (m aus der Spurmitte)
const EM_PASS_LAT := 1.15                 # so weit versetzt sich das Einsatzfahrzeug nach links, wenn es vorbeifährt
const EM_YIELD_SPEED := 1.4               # Ausweichende kriechen mit diesem Tempo (m/s), bis das Einsatzfahrzeug vorbei ist
const EM_JUNCTION_HORIZON := 34.0         # an Kreuzungen halten Fremde zurück, wenn ein Einsatzfahrzeug so nah an der Haltelinie ist (m)
const EM_ARRIVE_DIST := 0.8               # so nah an der Zielmarke gilt es als angekommen (m)
const CAR_WEIGHTS := [["klein", 3.0], ["kombi", 2.4], ["limousine", 2.2], ["suv", 1.6], ["van", 1.0], ["taxi", 0.7]]
const PAINTS := [
	Color(0.725, 0.737, 0.753), Color(0.114, 0.122, 0.137), Color(0.902, 0.902, 0.886), Color(0.141, 0.204, 0.306),
	Color(0.478, 0.122, 0.122), Color(0.337, 0.353, 0.376), Color(0.184, 0.29, 0.227), Color(0.541, 0.561, 0.588),
	Color(0.78, 0.714, 0.541), Color(0.227, 0.247, 0.275), Color(0.082, 0.09, 0.102), Color(0.847, 0.847, 0.831),
	Color(0.353, 0.141, 0.188), Color(0.165, 0.353, 0.541),
]
const TAXI_PAINT := Color(0.93, 0.78, 0.18)
const BUS_PAINT := Color(0.85, 0.86, 0.88)
