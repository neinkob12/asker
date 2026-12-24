class_name ImpactBalance
extends RefCounted
## Stellwerte des Systems „Wucht“ (Auftrag 55, Strang `impact`): Autos, Verkehr und Bahn fahren Passanten um und über sie.
## Alles, was man zum Abstimmen dreht, steht hier. Einheiten: Meter, Sekunden, m/s, kg. Beschrieben in docs/impact.md.

# --- Schalter (jede Neuerung einzeln abschaltbar; false = das alte Verhalten, nichts davon läuft) ---
const ENABLED := true                    # Hauptschalter des ganzen Systems
const PLAYER_CAR_ENABLED := true         # das Auto des Spielers trifft Passanten
const OVERRUN_ENABLED := true            # Liegende werden überrollt (Vorder- und Hinterachse)
const TRAFFIC_ENABLED := true            # Verkehrsautos und Busse treffen Passanten, wenn sie nicht mehr bremsen können
const TRAM_ENABLED := true               # die Bahn erfasst Passanten und den Spieler zu Fuß im Gleis
const TRAM_PLAYER_ENABLED := true        # …auch den Spieler
const SEED := 55001                      # fester Samen für die Streuung der Wirkung
const TEST_PEDS_MAX := 20                # Testmenü: so viele erzeugte Passanten bleiben höchstens, der älteste verschwindet

# --- Stufen nach Aufprallgeschwindigkeit (m/s, Annäherungstempo; bei Bus und Bahn mal KIND_FACTOR) ---
const SHOVE_MAX := 1.5                   # darunter: schieben, der Passant weicht erschrocken aus, kein Schaden
const STUMBLE_MAX := 4.0                 # bis hier: Stoß, er taumelt und fällt, wenig Schaden
const HARD_MAX := 9.0                    # bis hier: Wurf über die Haube; darüber „tödlich“ (meist tot, siehe LETHAL_DAMAGE)
const MIN_SPEED := 0.8                   # das Auto muss mindestens so schnell sein, damit überhaupt geprüft wird
const KIND_FACTOR := {"car": 1.0, "bus": 1.35, "tram": 2.4, "police": 1.0, "ambulance": 1.0, "fire": 1.35,
		"bike": 0.54, "scooter": 0.55, "moped": 0.69, "motorbike": 0.76}   # schwerer = wirkt wie schneller (Bus, Bahn); Zweiräder: ihr
		# Anteil an der gemeinsamen Masse mit dem Getroffenen (m / (m + 80 kg), Fahrer eingerechnet)

# --- Schaden am Passanten (Gesundheit eines Passanten: `Balance.PED_HEALTH` = 55) ---
const STUMBLE_DAMAGE_PER_MS := 5.0       # Stoß: Schaden = Tempo * das (2 m/s → 10)
const HARD_DAMAGE_BASE := 20.0           # Wurf: Schaden = BASE + (Tempo − STUMBLE_MAX) * PER_MS (bei 9 m/s: 60, also meist tot)
const HARD_DAMAGE_PER_MS := 8.0
const LETHAL_DAMAGE := 120.0             # tödliche Stufe: immer tot
const DAMAGE_JITTER := Vector2(0.85, 1.15)   # Streuung des Schadens (mal)
const HARD_STAYS_DOWN_FROM := 0.5        # ab so viel Schaden (Anteil der Gesundheit) bleibt der Getroffene liegen
const HIT_COOLDOWN := 1.4                # derselbe Passant wird vom selben Ziel höchstens so oft getroffen (s)

# --- Maße und Vorausschau ---
const PED_RADIUS := 0.32                 # Passant als Kreis in der Draufsicht
const PLAYER_RADIUS := 0.45              # der Spieler zu Fuß (Kapsel) gegen die Bahn
const LOOKAHEAD_S := 0.12                # Verkehr und Bahn: so weit voraus (Sekunden) wird genauer hingesehen
const LOOKAHEAD_MAX := 1.4               # …aber höchstens so viele Meter
const NEAR_RANGE := 8.0                  # nur Passanten so nah am Auto werden geprüft
const HEIGHT_RANGE := 1.6                # höchstens so weit über oder unter dem Auto
const TRAFFIC_EVERY := 0.05              # Verkehr und Bahn prüfen in diesem Takt (Sekunden); das Auto des Spielers jedes Bild
const TRAFFIC_RANGE := 90.0              # Fahrzeuge weiter als so weit vom Spieler werden nicht geprüft
const TRAFFIC_PED_RANGE := 11.4          # Verkehr: nur Passanten so nah an der Fahrzeugmitte werden gegen den Kasten geprüft (Meter, Bus eingeschlossen)
const TRAFFIC_MIN_SPEED := 1.5           # Verkehrsauto langsamer als das trifft niemanden

# --- Aufstehende unter dem Auto (Auftrag 55, Prüfung): Wer unter oder vor dem Auto aufsteht, hat für diese Zeit keine Kapsel ---
const GHOST_ENABLED := true              # false = alte Lage (die Kapsel erscheint sofort, das Auto springt dabei in die Höhe)
const GHOST_MARGIN := 1.0                # Meter um den Fußabdruck des Autos, in denen Taumelnde und Aufstehende „durchlässig“ sind
const GHOST_SPEED_REACH := 0.25          # …plus so viele Meter je m/s Tempo nach vorn (das Auto kommt gleich an), höchstens GHOST_REACH_MAX
const GHOST_REACH_MAX := 2.5
const GHOST_RELEASE_EXTRA := 0.4         # erst so viel weiter weg wird die Kapsel wieder eingeschaltet (verhindert Flackern)

# --- Zusammenstoß (Auftrag 65): Der Körper prallt wirklich vom Blech ab (`impact_plate.gd`), hier steht nur, wie der Stoß beginnt ---
const NUDGE_MAX := 2.2                   # darunter (m/s) schiebt der Wagen den Menschen nur vor sich her, er stolpert, fällt aber nicht
const TOUCH_RADIUS := 0.17               # so dick ist der Körper von vorn (m): erst wenn das Blech ihn berührt, beginnt der Stoß
const TOUCH_SIDE := 0.24                 # …und so breit (halbe Schultern); weiter außen geht der Wagen vorbei
const LEG_FOLLOW := 0.95                 # was unter der Haubenkante liegt, hat sofort fast das Tempo des Wagens
const TORSO_FOLLOW := 0.48               # der Oberkörper bleibt zurück (Trägheit) und schlägt auf die Haube
const FLAT_FOLLOW := 0.88                # hohe Front (Bus, Transporter, Bahn): der ganze Körper wird auf einmal weggestoßen
const HIP_LIFT := 0.26                   # die Haubenkante hebt die Hüfte an (Anteil des Tempos) …
const LEG_LIFT := 0.07                   # … die Füße weniger, sonst schlagen die Beine wie Stöcke hoch
const CAP_FACTOR := 1.05                 # schneller als der Wagen wird kein Körperteil (mal Tempo)
const CAP_MIN := 4.6
const GRAZE_SPIN := 1.1                  # Streifschuss an der Ecke: Drehung um die Hochachse (rad/s je m/s)
const SLIDE_OFF := 5.0                   # wer auf der Haube liegen bleibt, rutscht zur näheren Seite herunter (m/s²)
const SLIDE_OFF_AFTER := 0.45            # …nach dieser Zeit (s)
const PLATE_TIME := 3.0                  # so lange nach dem letzten Treffer bleibt das Blech am Wagen
const GLASS_FROM := 5.5                  # Kopf oder Brust auf der Scheibe: ab diesem Tempo springt sie (m/s)
const TRAM_LATERAL_MARGIN := 0.12        # Bahn: Passanten erst so weit neben dem Wagenkasten (Wartende stehen mind. 1,7 m von der Achse)
const TRAM_MIN_HALF_WIDTH := 1.3         # Bahn: halbe Breite des Kastens mindestens so viel (Meter)
const TRAM_OVERRUN_REPEAT := 0.8         # Bahn über einem Liegenden: höchstens alle so viele Sekunden Schaden, Blut und Ton
const TRAM_SIDE_THROW := 0.8             # Bahn: Wurf zur Seite (Anteil), neben dem nach vorn

# --- Rückwirkung auf das Fahrzeug ---
const PED_MASS := 80.0                   # kg; das Auto verliert Tempo nach Massenverhältnis (mal CAR_DRAG_FACTOR)
const CAR_DRAG_FACTOR := 1.0             # größer = der Aufprall bremst das Auto spürbarer
const CAR_DAMAGE_MIN_SPEED := 4.0        # ab so viel m/s Annäherungstempo gibt es eine Delle (`Vehicle.apply_damage`)
const RIDER_DENT := 0.12                 # Anteil der Delle, wenn der Getroffene auf einem Zweirad saß: Leichtes hält kein Auto auf (`check_run_over`)
const CAR_DAMAGE_PER_MS := 1.4           # Schaden am Auto je m/s darüber
const CAR_SHAKE := 0.35                  # Kamerawackeln beim Aufprall (0 bis 1)

# --- Überrollen ---
const AXLE_FRAC := 0.30                  # Achsen liegen bei ± so viel mal Autolänge von der Mitte
const OVERRUN_HEIGHT := 0.6              # wer höher liegt (auf der Haube, in der Luft), wird nicht überrollt
const OVERRUN_MIN_SPEED := 0.9           # langsamer überrollt nichts
const OVERRUN_DAMAGE_BASE := 14.0        # Schaden je Achse: BASE + Tempo * PER_MS
const OVERRUN_DAMAGE_PER_MS := 2.5
const OVERRUN_BUMP := 0.45               # Stoß nach oben auf das Auto je Achse (m/s Geschwindigkeitsänderung)
const OVERRUN_SHAKE := 0.2
const OVERRUN_DRAG := 0.65               # so viel vom Tempo des Wagens bekommt, was unter einem Rad liegt (höchstens OVERRUN_DRAG_MAX m/s)
const OVERRUN_DRAG_MAX := 4.0
const OVERRUN_WHEEL_OFFSET := 0.7       # seitlicher Abstand der Räder von der Mitte, an dem der Stoß nach oben am Auto ansetzt (Meter)
const OVERRUN_BLOOD := 0.55              # Blutmenge je Achse (1 = ein Treffer)

# --- Umgebung ---
const FRIGHT_DELAY := Vector3(0.14, 0.03, 0.22)      # s, bis ein Umstehender losrennt: Grundzeit, je Meter Abstand, Streuung je Person
const PANIC_RADIUS := 16.0               # so nah erschrecken andere Passanten und laufen weg
const CRIME_SEEN_SEVERITY := 55.0        # Schwere des Verbrechens `run_over`, getötet: `KILL_SEVERITY`
const KILL_SEVERITY := 90.0
const SOUND_HIT_DB := -1.0               # Ersatzklang (Sfx "hit"), falls die eigenen Dateien fehlen (dB)
const SOUND_THUD_DB := -3.0
const SOUND_BODY_DB := 0.0               # eigene Klänge `assets/audio/impact/`: leichter Aufprall
const SOUND_HARD_DB := 2.0               # harter Aufprall
const SOUND_OVERRUN_DB := 0.0            # Überrollen
const SOUND_TRAM_DB := 5.0               # Bahn erfasst jemanden
const SOUND_UNIT := 12.0                 # Reichweite (unit_size des räumlichen Players)

# --- Verkehr ---
const TRAFFIC_HOLD := 6.0                # so lange bleibt ein Verkehrsauto nach dem Treffer stehen (Warnblinker, Fahrer sitzt)
const TRAFFIC_HORN := true               # es hupt nach dem Treffer

# --- Bahn ---
const TRAM_HOLD := 10.0                  # so lange steht die Bahn nach einem Treffer (Sekunden)
const TRAM_BRAKE := 4.0                  # Notbremsung nach einem Treffer (m/s²)
const TRAM_PLAYER_DAMAGE_BASE := 10.0    # Schaden am Spieler: BASE + Tempo * PER_MS (bei 8 m/s: 82)
const TRAM_PLAYER_DAMAGE_PER_MS := 9.0
const TRAM_PLAYER_MIN_SPEED := 1.0       # langsamer als das schiebt die Bahn den Spieler nur weg (altes Verhalten)
const TRAM_PLAYER_THROW := 7.0           # Wurf des Spielers zur Seite (m/s), dazu TRAM_PLAYER_LIFT nach oben
const TRAM_PLAYER_LIFT := 3.5
const TRAM_PLAYER_PUSH := 0.4            # der Spieler fliegt zusätzlich mit so viel Anteil des Bahntempos in Fahrtrichtung
const TRAM_PLAYER_COOLDOWN := 2.0

# --- Der Spieler wird angefahren (Auftrag 66, `player_fall.gd`): derselbe Stoß wie bei jedem Passanten, eigener Schaden ---
const PLAYER_FALL_ENABLED := true        # false = altes Verhalten (nur Schaden zu Fuß, `Riding.throw_rider` auf dem Rad)
const PLAYER_FALL_FROM := 4.0            # ab diesem (gewichteten) Annäherungstempo fällt er um (m/s, rund 15 km/h) …
const PLAYER_NUDGE_FROM := 3.0           # … darunter schiebt der Wagen ihn nur weg, noch langsamer passiert nichts
const PLAYER_DAMAGE_BASE := 5.0          # Schaden (Gesundheit 100) = BASE + PER_V2 × Tempo²: 15 km/h 11, 30 km/h 31, 50 km/h 76, ab 58 km/h tot
const PLAYER_DAMAGE_PER_V2 := 0.37
const PLAYER_SIDE := 0.35                # Streift ihn nur die Flanke eines Wagens, zählt so viel vom Tempo
const PLAYER_CRASH_SHARE := 0.6          # eigener Sturz (Wand, Überschlag): Anteil der Schadenskurve
## Eigener Sturz: Der Fahrer behält sein Tempo, die Beine hängen am Lenker nach, er überschlägt sich nach vorn
const TUMBLE_KEEP := 0.88                # so viel vom Tempo behält die Hüfte beim Aufprall
const TUMBLE_LIFT := Vector2(1.0, 0.17)  # Hub (m/s) fest und je m/s Tempo
const TUMBLE_LIFT_MAX := 3.8
const TUMBLE_SPIN := 0.62                # Drehung nach vorn (rad/s je m/s)
const TUMBLE_SPIN_MAX := 8.0
const TUMBLE_TWIST := 0.26               # dazu quer drehen, dann rollt er über die Straße, statt auf dem Bauch zu rutschen (rad/s je m/s)
const TUMBLE_TWIST_MAX := 3.4
const TUMBLE_BIKE := Vector2(0.6, 0.22)  # die Maschine: Anteil am Hindernis entlang, Anteil zurück
const TUMBLE_BIKE_SPIN := 0.28            # …und hinten hochkommen (rad/s je m/s)
const PLAYER_LIE := Vector2(0.25, 2.2)   # so lange bleibt er liegen (s), von leichtem Sturz bis zu 60 km/h
const LIE_MAX := 9.0                     # spätestens nach so viel Sekunden steht er auf
## Zweirad trifft jemanden (Auftrag 66): Wer höchstens so viel Tempo verliert (m/s), bleibt auf den Rädern, sonst stürzt der Fahrer.
## Der Verlust folgt aus der Masse (`KIND_FACTOR`): Moped und Motorrad fahren Leute um, Rad und E-Roller nur langsam.
const BIKE_UPRIGHT := {"bike": 2.2, "scooter": 1.7, "moped": 4.2, "motorbike": 5.0}
const BIKE_UNSTEADY := 0.6               # …auf einem Rad oder im Drift nur dieser Anteil davon
const BIKE_BAR := 0.06                   # so weit steht der Lenker über die Griffe hinaus (m)
const BIKE_WHEEL_SIDE := 0.3             # so weit neben der Spur liegt jemand noch unter den Rädern (m)
const BIKE_OVERRUN_FALL := {"bike": 6.0, "scooter": 3.6, "moped": 14.0, "motorbike": 24.0}      # ab diesem Tempo wirft ein Liegender den Fahrer ab (m/s)
const BIKE_OVERRUN_WEIGHT := {"bike": 0.25, "scooter": 0.25, "moped": 0.4, "motorbike": 0.6}      # Schaden je Rad, gemessen am Auto
const BIKE_OVERRUN_HOP := 1.3            # Hüpfer je Rad über einen Liegenden (m/s)
const BRAKE := 8.5                       # Vollbremsung eines Wagens im Verkehr nach einem Treffer (m/s²)
const PLAYER_HOLD := 3.0                 # so lange bleibt er danach stehen (s)

# --- Kamera beim Sturz des Spielers ---
const CAM_DIST := 3.0                    # Abstand zum Körper (m)
const CAM_RISE := 1.15                   # so viel höher als die Körpermitte
const OUT_TIME := 0.45                   # aus dem Kopf heraus (s)
const BACK_TIME := 0.7                   # beim Aufstehen zurück in die Augen (s)
