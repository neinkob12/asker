class_name FiguresBalance
extends RefCounted
## Alle Stellschrauben des Strangs „Figuren“ (Auftrag 55): Aussehen, Detailstufen, Haltung, Blick, Begegnungen.
## Meter, Sekunden, Grad bzw. Bogenmaß; wer am Gefühl drehen will, ändert nur diese Datei. Beschreibung: docs/figuren.md.

## Hauptschalter je Neuerung (false = altes Verhalten bzw. aus)
const ENABLED := true                  # das ganze System `figures` (Haltung, Blick, Begegnungen, Testmenü)
const LOD_ENABLED := true              # drei Detailstufen der Figuren (sonst immer die volle)
const STYLE_ENABLED := true            # persönliche Haltung und Atmung
const EYES_ENABLED := true             # Augen folgen dem Spieler, Lidschlag
const ENCOUNTERS_ENABLED := true       # Gruß, Ausweichen, Erschrecken zwischen Figuren
const CARRY_ENABLED := true            # Gegenstände in der Hand (Kaffeebecher, Einkaufstüte, Schirm)

# --- Detailstufen (Abstand zur Kamera in m)
const LOD1_DIST := 18.0                # ab hier der einfachere Körper
const LOD2_DIST := 36.0                # ab hier die ferne Stufe, ohne Schatten
const LOD_MARGIN := 2.0                # Schaltschwelle mit Spielraum (kein Flackern an der Grenze)
const FAR_NO_SHADOW := true            # ferne Figuren werfen keinen Schatten (spart den zweiten Durchgang)
## Dreiecksgrenzen je Figur (die Prüfung `check_figures` misst sie an 200 gewürfelten Aussehen)
const TRI_BUDGET_NEAR := 12000
const TRI_BUDGET_MID := 4000
const TRI_BUDGET_FAR := 1200
const MAX_FIGURES := 90                # so viele Figuren auf einmal (Passanten, Kunden, Polizei, Verkäufer, Fahrer)
const MESH_CACHE_MAX := 180            # so viele zusammengesetzte Meshes bleiben im Zwischenspeicher
const SMOOTH_AMOUNT := 1.0             # 0 = ganz flach schattiert (alter Stil), 1 = weiche Normalen je Platz

# --- Licht
const NIGHT_LIFT := 0.07               # so stark leuchten Figuren nachts von selbst (Gesichter saufen nicht ab)
const WET_AT_NIGHT := 0.35             # Nässe bei voller Nacht (wie die Straße, `Mats.set_wetness`); Regen setzt es höher

# --- Haltung je Person (aus dem Seed, `PersonStyle`)
const GAIT_SPEED_MIN := 0.82           # persönliches Gehtempo, Faktor auf WALK_SPEED
const GAIT_SPEED_MAX := 1.12
const GAIT_STRIDE_MIN := 0.88          # Schrittlänge: Faktor auf die Schritte je Sekunde (kleiner = längere Schritte)
const GAIT_STRIDE_MAX := 1.14
const SHOULDER_ROLL_MAX := 0.07        # rad: Schultern kippen im Takt des Gehens
const HIP_SWAY_MAX := 0.05             # rad: Becken schaukelt
const HEAD_PITCH_MAX := 0.16           # rad: Kopf vorgeschoben (Alter, Handy, schlechte Haltung)
const SLOUCH_MAX := 0.14               # rad: Rücken rund
const SHOULDER_HUNCH_MAX := 0.10       # rad: Schultern hochgezogen (nervös, kalt)
const BREATH_RATE := 0.26              # Hz, Atemzüge pro Sekunde in Ruhe
const BREATH_AMOUNT := 0.014           # rad: Brustkorb hebt und senkt sich
const POSE_WEIGHT_ARMED := 0.3          # Stärke der Haltungs-Schicht bei Zielen, Drohen, Befehlen und Kämpfen (0 = aus)
const BREATH_WALK_FACTOR := 1.6        # beim Gehen atmet man schneller

# --- Blick
const EYE_RANGE := 9.0                 # so nah muss die Kamera sein, damit die Augen gerechnet werden
const EYE_SPEED := 14.0                # 1/s: so schnell springen die Augen zum Ziel (schneller als der Kopf)
const EYE_MAX := 0.95                  # größter Ausschlag der Iris (1 = Rand des Augenweiß)
const BLINK_MIN := 2.2                 # Sekunden zwischen zwei Lidschlägen
const BLINK_MAX := 6.5
const BLINK_TIME := 0.16               # so lange dauert ein Lidschlag
const SACCADE_MIN := 0.6               # Sekunden zwischen kleinen Blicksprüngen, wenn niemand angesehen wird
const SACCADE_MAX := 2.4
const SACCADE_SIZE := 0.6

# --- Begegnungen
const ENCOUNTER_RANGE := 3.2           # Figuren so nah beieinander bemerken sich
const ENCOUNTER_CHECK := 0.7           # Sekunden zwischen den Prüfungen je Figur
const GREET_CHANCE := 0.16             # Wahrscheinlichkeit für einen Gruß bei einer Begegnung (Bekannte: Kunden, Verkäufer)
const GREET_TIME := 1.6                # so lange hebt jemand die Hand zum Gruß
const GREET_ROLE_BOOST := 2.2          # Kunden, Verkäufer und Hein grüßen so viel öfter
const NOD_TIME := 0.7                  # Kopfnicken
const STARTLE_TIME := 0.45             # Zusammenzucken bei einem lauten Schuss in der Nähe
const STARTLE_RANGE := 14.0
const STARTLE_AMOUNT := 0.5            # rad: Schultern hoch, Kopf zurück

# --- Gegenstände
const UMBRELLA_RAIN_SHARE := 0.85      # so viele Figuren haben einen Schirm (bei Regen spannen sie ihn auf); 0 = niemand

# --- System und Testmenü
const WET_NIGHT_ENABLED := true        # Nacht macht die Figuren leicht feucht (wie die Straße); aus: nur Regen und Wetter machen nass
const GALLERY_COUNT := 20              # Testmenü: so viele Leute auf einmal
const GALLERY_MAX := 40                # so viele Galerie-Figuren höchstens zugleich
const GALLERY_ROW := 10                # Leute je Reihe
const GALLERY_SPACING := 0.95          # Abstand in der Reihe in Metern
const GALLERY_DIST := 3.4              # erste Reihe, Meter vor dem Spieler
const GALLERY_SEED := 880000           # Seeds der Galerie (jede neue Figur zählt weiter)

# --- Gehen, Rennen, Flucht (Auftrag 56, `PedMotion`; Clips aus tools/build_gaits.gd)
const FULL_WALK_SPEED := 1.15          # m/s: ab hier ganze Schritte; langsamer = kürzere Schritte
const JOG_FROM := 1.75                 # m/s: ab hier geht Gehen in Joggen über, bei JOG_FULL ist es ganz Joggen
const JOG_FULL := 2.7
const RUN_FROM := 3.0                  # m/s: Joggen wird Rennen
const RUN_FULL := 4.2
const GAIT_RATE := 5.0                 # Mischraum 0 steht, 1 geht, 2 joggt, 3 rennt: höchstens so viel je Sekunde
const CADENCE_MIN := 0.3               # Doppelschritte je Sekunde
const CADENCE_MAX := 2.4
const FLEE_PACE_MIN := 0.94            # Tempo auf der Flucht, Faktor je Person
const FLEE_PACE_MAX := 1.08
const FLEE_PACE_OLD := 0.72            # Alte fliehen mit kurzen Schritten und langsamer
const FLEE_PACE_HEAVY := 0.92
const COVER_SHARE := 0.40              # bei Schüssen: so viele rennen geduckt mit den Händen über dem Kopf
const FLAIL_SHARE := 0.22              # … und so viele mit rudernden Armen
const COVER_SHARE_CALM := 0.06         # ohne Schüsse (Schlag, Überfall)
const FLAIL_SHARE_CALM := 0.16
const PANIC_MIN := 3.0                 # Sekunden in der Fluchthaltung, danach normales Rennen
const PANIC_MAX := 6.5
const PANIC_RATE := 4.0                # 1/s: so schnell kommt und geht die Fluchthaltung
const STUMBLE_CHANCE := 0.06           # je Sekunde im Rennen: Fußspitze bleibt hängen
const STUMBLE_SPEED := 0.62            # Tempo, solange die Figur strauchelt
const TRIP_SHARE := 0.15               # so oft endet das Stolpern am Boden (steht wieder auf und rennt weiter)
const LOOK_BACK_YAW := 1.25            # rad: Kopf beim Blick über die Schulter
const LOOK_BACK_TWIST := 0.55          # rad: Oberkörper dreht mit
const SPENT_AFTER := 8.0               # Sekunden Rennen, bis jemand ganz außer Atem ist
const SPENT_REST := 9.0                # Sekunden, bis der Atem wieder ruhig ist
const SPENT_LEAN := 0.42               # rad: so weit beugt sich vor, wer verschnauft

# --- Übergänge und Füße (Auftrag 59, `PedSteps`, `PedFeet`)
const STEPS_RANGE := 30.0              # m: so nah spielt eine Figur Loslaufen, Anhalten und Drehen aus Aufnahmen
const TURN_FROM := 0.80                # rad: ab hier dreht sich, wer steht, mit Schritten (darunter schiebt er nur nach)
const TURN_PACE := 1.2                 # so schnell läuft die Aufnahme der Drehung
const CURVE_RATE := 2.6                # rad/s: schneller dreht im ruhigen Gehen niemand
const CURVE_SPIN := 14.0               # rad/s²: so schnell kommt und geht die Drehung
const CURVE_CRAB := 0.45               # rad: so weit darf der Weg vom Blick abweichen
const WALK_ACCEL := 1.8                # m/s²: schneller werden im ruhigen Gehen
const LEAN_SIDE := 0.75                # Neigung in die Kurve (1 = wie die Fliehkraft es verlangt)
const LEAN_REST := 0.4                 # so viel davon bleibt, wenn die Aufnahme sich schon selbst hineinlegt
const LEAN_MOST := 0.1                 # rad: schräger liegt beim Losrennen mit Kehrtwende niemand (von den Füßen bis zum Kopf)
const LEAN_FRONT := 0.45
const LEAN_MAX := 0.2                  # rad
const FEET_RANGE := 14.0               # m: so nah werden die Füße am Boden festgehalten
const FEET_FADE := 3.0                 # m: davor blendet es aus
const FOOT_LOW := 0.03                 # m über der Ruhehöhe: so tief gilt der Ballen als am Boden
const FOOT_HIGH := 0.09                 # m: ein Fuß, der tragen soll, aber so hoch schwebt, wird nicht festgehalten
const FOOT_DRIFT := 0.17               # m: so weit darf die Haltung wegziehen, dann setzt die Figur den Fuß nach
const FOOT_TWIST := 0.55               # rad: dasselbe für die Drehung
const FOOT_STEP_TIME := 0.26           # s: ein Nachsetzen
const FOOT_STEP_LIFT := 0.05           # m
const LEG_REACH := 0.985               # Anteil der Beinlänge, bis zu dem ein festgehaltener Fuß das Bein streckt
const FOOT_RELEASE := 16.0              # 1/s: so schnell findet der abgehobene Fuß zurück zur Aufnahme
const FLINCH_DROP := 0.13              # m: so tief sackt zusammen, wer erschrickt
const FLINCH_CURL := 0.30              # rad: so weit rollt sich der Rücken ein
