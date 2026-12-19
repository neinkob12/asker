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
const KIND_FACTOR := {"car": 1.0, "bus": 1.35, "tram": 2.4}   # schwerer = wirkt wie schneller (Bus, Bahn)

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
const LOOKAHEAD_S := 0.12                # Sekunden, die das Auto vorausschaut (kommt der Passant in den Kasten, bevor die Physik ihn rammt)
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

# --- Wurf und Mitnehmen ---
const LAUNCH_FORWARD := 0.85             # Anteil des Autotempos, mit dem der Körper nach vorn fliegt (Ragdoll begrenzt auf 7 m/s)
const LAUNCH_UP_BASE := 1.8              # Wurf nach oben (m/s): BASE + Tempo * PER_MS, höchstens MAX
const LAUNCH_UP_PER_MS := 0.28
const LAUNCH_UP_MAX := 5.2
const CARRY_TIME := 0.28                 # so lange rutscht der Körper auf der Haube mit (Sekunden)
const CARRY_FOLLOW := 0.95               # Anteil des Autotempos, dem Hüfte, Brust und Kopf dabei folgen
const CARRY_GRIP := 0.7                  # wie fest die Körper je Bild an das Tempo des Autos gezogen werden (0 nichts, 1 sofort)
const CARRY_BONES := ["DEF-hips", "DEF-spine.002", "DEF-head"]
const TRAM_LATERAL_MARGIN := 0.12        # Bahn: Passanten erst so weit neben dem Wagenkasten (Wartende stehen mind. 1,7 m von der Achse)
const TRAM_MIN_HALF_WIDTH := 1.3         # Bahn: halbe Breite des Kastens mindestens so viel (Meter)
const TRAM_OVERRUN_REPEAT := 0.8         # Bahn über einem Liegenden: höchstens alle so viele Sekunden Schaden, Blut und Ton
const TRAM_SIDE_THROW := 0.8             # Bahn: Wurf zur Seite (Anteil), neben dem nach vorn

# --- Rückwirkung auf das Fahrzeug ---
const PED_MASS := 80.0                   # kg; das Auto verliert Tempo nach Massenverhältnis (mal CAR_DRAG_FACTOR)
const CAR_DRAG_FACTOR := 1.6             # größer = der Aufprall bremst das Auto spürbarer
const CAR_DAMAGE_MIN_SPEED := 4.0        # ab so viel m/s Annäherungstempo gibt es eine Delle (`Vehicle.apply_damage`)
const CAR_DAMAGE_PER_MS := 1.4           # Schaden am Auto je m/s darüber
const CAR_SHAKE := 0.35                  # Kamerawackeln beim Aufprall (0 bis 1)

# --- Überrollen ---
const AXLE_FRAC := 0.30                  # Achsen liegen bei ± so viel mal Autolänge von der Mitte
const OVERRUN_MIN_SPEED := 0.9           # langsamer überrollt nichts
const OVERRUN_DAMAGE_BASE := 14.0        # Schaden je Achse: BASE + Tempo * PER_MS
const OVERRUN_DAMAGE_PER_MS := 2.5
const OVERRUN_BUMP := 0.45               # Stoß nach oben auf das Auto je Achse (m/s Geschwindigkeitsänderung)
const OVERRUN_SHAKE := 0.2
const OVERRUN_SLIDE := 0.35              # eine Leiche rutscht je Achse so viele Meter mit
const OVERRUN_WHEEL_OFFSET := 0.7       # seitlicher Abstand der Räder von der Mitte, an dem der Stoß nach oben am Auto ansetzt (Meter)
const OVERRUN_PUSH := 1.4                # Ragdoll: Stoß in Fahrtrichtung und nach unten (m/s)
const OVERRUN_BLOOD := 0.55              # Blutmenge je Achse (1 = ein Treffer)

# --- Umgebung ---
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
