class_name ActorBalance
extends RefCounted
## Stellwerte für das Laden nach Bedarf bei Akteuren (Auftrag 55, Strang `stream2`, „Teil B“): Passanten und Verkehr rechnen und
## zeichnen nur so viel, wie ihr Abstand zum Betrachter verlangt. Einheiten: Meter, Sekunden. Beschreibung und Messwerte:
## godot/docs/leistung.md, Abschnitt „Teil B“. Aus mit dem Startargument `-- --stream=0` (schaltet auch Teil A ab).

## Hauptschalter für Teil B. Aus: alle Passanten und Fahrzeuge sind immer voll da (Stand vor Teil B).
const ENABLED := true

# --- Stufenleiter der Passanten (nach Abstand zum Betrachter, in der Ebene gemessen) ---
## Stufe 0 nah: alles (Animation, Blick, Gesicht, Schatten). Stufe 1 mittel: kein Blick und keine Gesichtsregung, kein Schatten,
## Animation seltener (der Abstand bestimmt 2/4/8 Bilder, siehe `Pedestrian._update_lod`). Stufe 2 fern: Animation und Skelett
## eingefroren, keine Ausweichrechnung, keine Schrittgeräusche (die Figur gleitet in ihrer letzten Pose über den Weg).
const TIER_NEAR := 40.0                  # bis hierher voll
const TIER_MID := 90.0                   # bis hierher mittel
const TIER_FAR := 140.0                  # bis hierher fern; weiter weg ist die Figur ein Datensatz (Pool)
const HYSTERESIS := 12.0                 # eine Stufe bleibt so viel Meter länger, bevor eine fernere gilt (kein Flattern an der Grenze)
const BEHIND_BONUS := 25.0               # hinter der Kamera zählt der Abstand so viel größer (dort sieht niemand hin); 0 = aus
const BEHIND_MIN := 20.0                 # näher als das gilt „hinter der Kamera“ nicht (Schritte hinter dem Rücken)
const TICK := 0.25                       # so oft werden die Stufen neu bestimmt (Sekunden)

# --- Pool: ferne Passanten sind nur noch Datensätze ---
## Wer weiter als `POOL_OUT` entfernt ist und nichts tut, wird freigegeben (Position, Aussehen-Samen und Ziel bleiben im Datensatz);
## kommt der Betrachter näher als `POOL_IN`, wird die Figur neu gebaut (höchstens eine alle `WAKE_INTERVAL` Sekunden). Beide
## liegen um die Sichtweite der Figuren (`StreamBalance.PED_RANGE`, 150 m, mit Überblenden): ein Aufbauen fällt im Randbereich kaum auf.
const POOL_ENABLED := true
const POOL_OUT := 160.0                  # weiter als das (echter Abstand, ohne Zuschlag für „hinter der Kamera“): ab in den Pool
const POOL_IN := 145.0                   # näher als das: wieder aufbauen (Hysterese 15 m; die Figur blendet bei 150 m aus, der Aufbau fällt kaum auf)
const POOL_PER_TICK := 2                 # so viele Figuren gehen je Takt höchstens in den Pool
const MIN_LIVE := 6                      # mindestens so viele Figuren bleiben immer gebaut (Prüfungen und Spielcode greifen auf `peds.peds[0..5]` zu)
const WAKE_INTERVAL := 0.12              # so viele Sekunden liegen zwischen zwei Aufbauten (jeder kostet einige Millisekunden)
const WAKE_BURST := 3                    # nach einem Sprung des Betrachters (Testmenü, Laden, Tod): so viele Aufbauten je Takt zusätzlich
const START_BUILD_PER_FRAME := 3         # beim Spielstart: so viele Figuren je Bild (statt alle im ersten Bild)

# --- Menschen um den Betrachter (Auftrag 56) ---
const CROWD_RADIUS := 215.0              # in diesem Umkreis verteilen sich die Passanten des Verwalters
const RECYCLE_OUT := 235.0               # ein Datensatz weiter weg als das bekommt einen neuen Ort im Ring um den Betrachter
const RECYCLE_TICK := 0.5                # so oft wird nachgesehen (Sekunden) ...
const RECYCLE_PER_TICK := 3              # ... und so viele ziehen dabei höchstens um

# --- Über die Straße (Auftrag 56, scripts/crossings.gd) ---
## Wege mit Ziel: so viel teurer ist ein Meter als auf dem Gehweg. Höher = eher zum Übergang, niedriger = eher geradeaus hinüber.
const CROSS_COST := 1.0
const ROAD_COST := 2.5
const RAIL_COST := 4.0
const CROSS_SHARE := 0.3                 # so oft geht ein Passant nach einer Pause zum nächsten Übergang und hinüber (0 = nie)
const CROSS_NEAR := 45.0                 # so weit (m) geht er dafür höchstens
const CROSS_SPEED := 1.75                # hinüber geht es zügig (m/s)
const CROSS_LOOK := [0.9, 1.9]           # so lange steht er vorher am Rand und schaut (s, von bis)
const CROSS_WISH := 2.5                  # nach so vielen Sekunden am Rand halten die Autos, die noch können
const WISH_TIME := 7.0                   # … höchstens so lange; dann fahren sie weiter
const CROSS_GIVE_UP := 25.0              # kommt er so lange nicht hinüber, lässt er es
const CORNER_PACE := 2.6                # wer rennt, nimmt eine Ecke im rechten Winkel höchstens so schnell (m/s) …
const CORNER_BRAKE := 7.0               # … und bremst davor so stark (m/s²)
const CROSS_RAIL_PATIENCE := 1.6         # … über die Gleise so viel länger (er sieht ja, warum: die Bahn steht noch da)
# Wer beim Schlendern gegen etwas läuft, das das Wegenetz nicht kennt (`Pedestrian._along_wall`)
const WALL_AFTER := 0.35               # so lange (s) drückt er dagegen, bevor er daran entlanggeht
const WALL_ALONG := 0.9                # so lange (s) geht er beim ersten Versuch daran entlang, danach zur anderen Seite länger
const WALL_FREE := 1.5                 # so weit (m) weg gilt er als vorbei
const WALL_GIVE_UP := 5.0              # nach so vielen Sekunden an derselben Stelle sucht er ein anderes Ziel
const CROSS_ASTRAY := 5.0               # so weit (m) vom Übergang weg gilt die Querung als abgebrochen
const CROSS_REST := 7.0                  # Pause (s) nach einer Querung, bis die nächste Gruppe Autos anhalten darf (sonst stünde der Verkehr)
const YIELD_RANGE := 110.0               # so nah am Betrachter hält der Verkehr für sie (`TrafficSystem.HOLD_RANGE`); weiter weg nur in echte Lücken
const STROLL_MAX := 2.3                  # wer mit Ziel langsamer geht, schaut am Bordstein auch; Laufende (Polizei, Verfolger) nicht
const STAY_EVERY := 0.1                  # so oft (s) sieht ein Schlendernder nach, ob er auf dem Gehweg bleibt (fern: `STAY_FAR`)
const STAY_FAR := 0.4
const STAY_LOOK := 0.4                   # so weit voraus (m)
const STAY_SPEED := 1.9                  # so eilig (m/s) geht zurück, wer auf der Fahrbahn oder vor der Bahn steht
const RAIL_AHEAD := 3.5                  # kommt binnen so vieler Sekunden eine Bahn, wartet jeder mit Ziel vor dem Gleis

# --- Ragdoll-Budget und Liegende ---
const RAGDOLL_MAX := 6                   # so viele Passanten simulieren gleichzeitig ein Ragdoll; die ältesten legen sich sofort hin
const RAGDOLL_FAR_STOP := 90.0           # weiter weg als das legt sich ein fallender Passant sofort hin (ohne Simulation)
const LIE_FAR_REMOVE := 4.0              # Liegende (K. o., tot) jenseits von `TIER_MID` verschwinden nach so vielen Sekunden (sonst bis 90 s)

# --- Verkehr: Körper nur in der Nähe ---
## Die Rechnung (`TrafficSim`, reine Daten) läuft für alle Fahrzeuge weiter; einen Körper mit Meshes bekommt nur, wer näher als
## `TRAFFIC_BODY_RADIUS` am Betrachter fährt. Wer weiter als Radius + Hysterese weg ist, verliert ihn wieder.
const TRAFFIC_ENABLED := true
const TRAFFIC_BODY_RADIUS := 160.0       # Fahrzeuge weiter weg sieht man kaum (Zellen zeigen bis 175 m, Autos blenden bei 125 m aus)
const TRAFFIC_BODY_HYST := 25.0
const TRAFFIC_BUILD_PER_FRAME := 2       # so viele Körper werden je Physikbild höchstens neu gebaut
const TRAFFIC_MIN_BODIES := 16           # mindestens so viele Körper (die nächsten Fahrzeuge) bleiben immer: Prüfungen zählen Körper

# --- Betrachter außerhalb der Karte (Laden-Innenraum bei x=3000) ---
const VIEW_LIMIT := WorldArea.FAR                # weiter als das vom Mittelpunkt: der Betrachter ist nicht in der Welt, nichts wird umgeschaltet
