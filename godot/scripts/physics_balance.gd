class_name PhysicsBalance
extends RefCounted
## Stellschrauben der Fahrzeug- und Körperphysik (Auftrag 55, Strang `physics`). Einheiten: Meter, Sekunden, m/s, Kilogramm, Grad nur
## dort, wo es dabeisteht. Jede Neuerung hat einen Schalter `*_ENABLED`; steht er auf false, gilt das Verhalten von vor Auftrag 55.
## Die alten Auto-Werte (Schaden, Rauch, Beulen) bleiben in `Balance.CAR_*`, hier stehen nur die neuen.

# --- Fahrverhalten ---
const GRIP_ENABLED := true
const GRIP_BASE := 3.2                 # Reibbeiwert der Reifen bei Haftung (Godot `wheel_friction_slip`)
const SLIP_PEAK := 0.12                # Schräglaufwinkel (rad, ≈ 7°), bis dahin volle Haftung
const SLIP_FULL := 0.46                # ab diesem Winkel (≈ 26°) rutscht der Reifen ganz: nur noch GRIP_SLIDING
const GRIP_SLIDING := 0.58             # Anteil der Haftung bei vollem Rutschen (kleiner = schneller Kontrollverlust)
const SLIP_MIN_SPEED := 2.5            # unter diesem Tempo (m/s) zählt der Schräglauf nicht (Rangieren)

const TRANSFER_ENABLED := true         # Gewichtsverlagerung: beim Bremsen mehr Haftung vorn, beim Gasgeben hinten
const TRANSFER_LONG := 0.22            # Änderung der Haftung je g Längsbeschleunigung (0,22 = 22 % bei 1 g)
const TRANSFER_MIN := 0.78
const TRANSFER_MAX := 1.25

const ANTI_ROLL_ENABLED := true        # Stabilisator: dreht das Auto zurück, solange es nicht ganz kippt
const ANTI_ROLL_K := 5.5               # Rückstellmoment je kg und rad Wankwinkel
const ANTI_ROLL_DAMP := 1.3            # Dämpfung je kg und rad/s
const ANTI_ROLL_MAX := 650.0           # größtes Moment je kg·(1/s²) (N·m je kg)
const ANTI_ROLL_FADE_FROM := 0.35      # ab diesem Wankwinkel (rad ≈ 20°) lässt die Hilfe nach ...
const ANTI_ROLL_FADE_TO := 0.80        # ... und ist ab hier (≈ 46°) ganz weg: dann kippt es durch
const ROLLOVER_FREE_TIME := 2.5        # Sekunden ohne Stabilisator nach einem Gewaltstoß (damit ein Überschlag gelingen kann)
const ROLLOVER_IMPACT := 13.0          # seitlicher Aufprall (m/s), ab dem das Auto zum Überschlag angestoßen wird
const ROLLOVER_SPIN := 2.4             # Dreh-Stoß dabei (rad/s je 10 m/s Aufprall)

const STEER_ENABLED := true            # Lenkwinkel nach Tempo (Querbeschleunigung begrenzt)
const STEER_MAX := 0.55                # größter Radeinschlag (rad ≈ 31°)
const STEER_MIN := 0.045               # kleinster Einschlag bei Höchsttempo
const STEER_LAT_G := 1.0               # angenommene Querbeschleunigung (g), nach der der Einschlag bemessen wird (Auftrag 56: 0,85 → 1,0, × `lat_g` je Modell)
const STEER_RATE_LOW := 4.4            # rad/s, wie schnell der Einschlag nachläuft, im Stand (Auftrag 56: 3,2 → 4,4)
const STEER_RATE_HIGH := 2.2           # ... bei 25 m/s (1,5 → 2,2)
const STEER_RETURN := 2.0              # Faktor beim Zurückdrehen zur Mitte

const DRIFT_ENABLED := true            # Handbremse: Heck bricht aus
const HAND_REAR_GRIP := 0.42           # Haftung der Hinterachse bei gezogener Handbremse (Anteil)
const HAND_STEER := 0.26               # Radeinschlag (rad), der mit gezogener Handbremse auch bei Tempo erlaubt ist (Gegenlenken im Drift)
const DRIFT_CATCH_FROM := 0.35         # ab diesem Schwimmwinkel (rad ≈ 20°) fängt eine Hilfe das Heck ab, damit der Drift kein Kreisel wird (Auftrag 56)
const DRIFT_CATCH_K := 26.0            # Rückdrehung (rad/s²) je rad darüber
const DRIFT_CATCH_DAMP := 7.0          # ... und je rad/s, mit dem der Winkel noch wächst
const DRIFT_CATCH_MAX := 26.0          # Obergrenze (rad/s²)
const HAND_RECOVER := 0.7              # Sekunden, bis die Haftung nach dem Lösen zurück ist
const HAND_BRAKE_K := 0.04             # Bremskraft der Handbremse je kg (nur hinten)

const GEARBOX_ENABLED := true          # Getriebe mit Stufen: Drehzahl, Schaltpausen
const GEAR_COUNT := 5
const GEAR_TOP := [0.2, 0.37, 0.56, 0.77, 1.0]    # Anteil von MAX_SPEED, den jeder Gang bei Höchstdrehzahl erreicht
const SHIFT_UP_RPM := 0.93             # normierte Drehzahl (0 Leerlauf .. 1 Rotlicht), ab der hochgeschaltet wird
const SHIFT_DOWN_RPM := 0.40
const SHIFT_TIME := 0.11               # Sekunden ohne Antrieb beim Schalten (Auftrag 56: 0,16 → 0,11, der Ruck kommt aus GEAR_PULL)
const GEAR_PULL := [1.34, 1.16, 1.0, 0.88, 0.78]   # Zugkraft je Gang (Auftrag 56): unten kräftig, oben ruhiger, man spürt jede Stufe
const IDLE_RPM := 0.18
const TORQUE_CURVE := [[0.0, 0.62], [0.35, 0.9], [0.62, 1.0], [0.85, 0.94], [1.0, 0.78]]   # [Drehzahl, Drehmoment]
const REVERSE_MAX_SPEED := 9.0         # m/s, schneller geht es rückwärts nicht
const REVERSE_POWER := 0.55

const BRAKE_K := 0.028                 # Bremskraft je kg bei voller Bremse (alter Wert, ≈ 1 g)
const ABS_ENABLED := true
const ABS_MODELS := ["kombi", "limousine", "suv", "van", "taxi", "kompakt", "coupe", "minivan"]   # Modelle mit ABS; „klein“ blockiert die Räder
const LOCK_SLIP := 0.28                # Schlupf (1 − Radtempo/Fahrtempo), ab dem ein Rad blockiert
const ABS_RELEASE := 0.55              # so viel Bremskraft bleibt bei ABS-Eingriff
const NOABS_BRAKE_GAIN := 1.5          # Fahrer ohne ABS treten fester: ohne Eingriff blockieren die Räder eher
const LOCKED_GRIP := 0.55              # Haftung eines blockierenden Rades (Anteil)
const ABS_MIN_SPEED := 3.0             # darunter wird nicht moduliert

const RESIST_ENABLED := true           # Rollwiderstand, Luftwiderstand
const ROLL_RESIST := 0.012             # Rollwiderstandszahl
const AIR_DRAG_CD := 0.33
const AIR_DENSITY := 1.2
const ENGINE_GAIN := 0.58              # Ausgleich dafür, dass Drehmomentkurve und Schaltpausen den Mittelwert senken (Beschleunigung wie vor Auftrag 55)
const ENGINE_BRAKE := 0.35             # m/s² Schubbremse beim Gaswegnehmen (nur gefahren)
const COM_HEIGHT := 0.25               # Schwerpunkt-Höhe über der Wagenunterkante (tief = kippt nicht von selbst)

# --- Federung und Ruhelage (Auftrag 56) ---
# Die alten Dämpfer (0,6 / 0,85) waren nur ein Zehntel der kritischen Dämpfung: Jedes Auto schwang nach dem Einsteigen sekundenlang nach.
# Kritisch gedämpft wäre √k (bei k = 70 also 8,4 je Rad); die Hälfte bis drei Viertel davon ist sportlich straff, aber nicht bockig.
const SUSP_STIFFNESS := 70.0           # Federhärte (Kraft je kg und m), × `stiff` des Modells
const SUSP_COMPRESSION := 0.52         # Dämpfung beim Einfedern (Anteil der kritischen)
const SUSP_RELAXATION := 0.72          # ... beim Ausfedern
const SUSP_REST := 0.16                # Länge der entlasteten Feder (m)
const SUSP_TRAVEL := 0.22
const CURB_FACE_NORMAL := 0.5            # Radkontakt mit steilerer Normale (y) zählt als Bordsteinseite, nicht als Boden
const CURB_FACE_STEP := 0.03             # so weit rückt das Auto zur Seite, wenn ein Rad genau an der Kante entlangrollt (m)
const CURB_FACE_TOWARDS := 0.02          # rollt es schneller als das auf die Kante zu (m/s), geht es hinauf, sonst weg von ihr
const FIRM_EVERY := 0.5                  # so oft merkt sich ein Auto, wo es sicher steht (s), falls es durch den Boden gerät
const FIRM_DROP := 2.0                    # so tief (m) unter der letzten festen Stelle gilt ein Auto als durch den Boden gefallen
const PLACE_REACH := 1.6               # so weit unter dem Rad sucht `Vehicle.place` den Boden (m); sonst fällt das Auto
const HOLD_SPEED := 0.45               # ohne Gas unter diesem Tempo (m/s) hält die Bremse: kein Wegrollen im Stand
const HOLD_BRAKE := 0.4                # ... mit diesem Anteil der vollen Bremse

# --- Bild und Kamera am Steuer (Auftrag 56) ---
const CAM_FOV := 70.0                  # Sichtfeld im Stand (Grad)
const CAM_FOV_SPEED := 20.0            # so viel weiter bei Höchsttempo (Coupé)
const CAM_PULL := 0.075                # Kamera fällt beim Beschleunigen zurück (m je m/s²), beim Bremsen rückt sie auf
const CAM_PULL_MAX := 0.75
const CAM_LAG := 5.0                   # wie schnell die Kamera der Fahrtrichtung folgt (je s)
const CAM_DRIFT_LOOK := 0.35           # Anteil des Schwimmwinkels, um den die Kamera in den Drift schaut
const CAM_ROLL := 0.0032               # Neigung in der Kurve (rad je m/s² Querbeschleunigung)
const ENGINE_SOUND_ENABLED := true     # Motorton des eigenen Autos aus der Drehzahl (Datei des Verkehrs)
const ENGINE_SOUND_DB := -17.0

# --- Kollisionsfolgen ---
const CRASH_ENABLED := true            # Schwere aus dem Geschwindigkeitssprung, Teile, Glas, Reifen, Brand
const SEVERITY_DENT := 5.0             # Aufprall (m/s): ab hier Beulen und Kratzer
const SEVERITY_HEAVY := 10.0           # schwerer Unfall: Glas bricht, Teile lösen sich
const SEVERITY_SEVERE := 16.0          # sehr schwer: Reifen platzen, Fahrer verletzt
const SEVERITY_TOTAL := 24.0           # Totalschaden (Aufprall)
const WRECK_DAMAGE := 100.0            # Schaden, ab dem das Auto Wrack ist

const PARTS_ENABLED := true
const PARTS_MAX := 30                  # so viele abgefallene Teile gleichzeitig in der ganzen Welt (ältestes verschwindet zuerst)
const PART_LIFE := 22.0                # Sekunden bis ein Teil verschwindet
const PART_BUMPER_IMPACT := 7.5        # Aufprall (m/s), ab dem die Stoßstange abfällt
const PART_DOOR_IMPACT := 12.0         # Tür (Seitenaufprall)
const PART_KICK := 4.0                 # Geschwindigkeit (m/s), mit der ein Teil wegfliegt, dazu die Wagengeschwindigkeit

const GLASS_ENABLED := true
const GLASS_CRACK_IMPACT := 7.0        # die nächste Scheibe reißt (Frontscheibe) oder krümelt
const GLASS_BREAK_IMPACT := 12.0       # Seiten- und Heckscheiben in Reichweite fallen heraus
const GLASS_TEAR_IMPACT := 18.0        # die Frontscheibe reißt auf (Loch im Netz)
const GLASS_REACH := 1.45              # so weit vom Treffer brechen Scheiben bei `GLASS_BREAK_IMPACT` (m) ...
const GLASS_REACH_PER_MS := 0.14       # ... und je m/s darüber weiter
const GLASS_SHOTS_OPEN := 3            # so viele Einschüsse hält eine Seiten- oder Heckscheibe höchstens aus
const GLASS_SHARDS := 70               # Krümel in der Luft je Scheibe, höchstens

# Radierende Reifen (Auftrag 67, `Vehicle._rub`): je von … bis (0 … 1)
const RUB_SLIP := Vector2(0.20, 0.50)      # Schräglauf der Achse (rad)
const RUB_DECEL := Vector2(4.4, 7.6)       # Verzögerung beim Bremsen (m/s²)
const RUB_PUSH := Vector2(2.6, 5.0)        # Schub der Antriebsräder (N je kg)
const RUB_LAUNCH := Vector2(2.0, 6.5)      # ... nur beim Anfahren: ab hier greift der Reifen wieder (m/s)
const RUB_SPIN_RATE := 34.0                # so viel schneller dreht ein durchdrehendes Rad (rad/s)

const TIRE_BURST_ENABLED := true
const TIRE_BURST_IMPACT := 14.0        # ab hier kann ein Reifen platzen (Seite des Aufpralls)
const TIRE_BURST_CHANCE := 0.55        # Wahrscheinlichkeit (fest gewürfelt aus Auto und Wurf)
const TIRE_FLAT_GRIP := 0.42           # Haftung eines platten Rades
const TIRE_FLAT_DRAG := 0.03          # zusätzliche Bremskraft je kg
const TIRE_FLAT_PACE := 0.80           # Höchstgeschwindigkeit je plattem Reifen (malgenommen)
const TIRE_FLAT_PULL := 0.05           # Lenkversatz (rad), mit dem ein platter Vorderreifen das Auto zur Seite zieht
const TIRE_FLAT_SQUASH := 0.78         # Höhe des platten Rades (Anteil, nur Bild)
const TIRE_FLAT_WIDE := 1.14           # über 1: mit Gummi, der unten breit quillt (`CarWheel.squash`)
const TIRE_FLAT_BULGE := 0.035         # m je Seite

## Druckwelle, Hitze und Löschen: `scripts/carfire/fire_balance.gd` (Auftrag 66).
const FIRE_ENABLED := true
const FIRE_DELAY := 3.5                # Sekunden vom Totalschaden bis es brennt
const EXPLODE_DELAY := 8.0             # Sekunden Brand bis zur Explosion
const EXPLODE_WARN := 3.0              # so lange vorher zischt es und die Flammen schlagen hoch (Auftrag 56)
const FIRE_LIGHTS_MAX := 2             # so viele Brände haben gleichzeitig echtes Licht (Auftrag 56)
const EXPLODE_IMPULSE := 9.0           # m/s, Geschwindigkeitsänderung für leichte Körper am Rand der Nähe
const EXPLODE_DRIVER_DAMAGE := 200.0   # Schaden für den Fahrer, wenn er noch drinsitzt
const FIRE_BURN_TIME := 25.0           # Sekunden, die das Wrack nach der Explosion weiter brennt
const FIRE_DRIVER_DAMAGE_PER_S := 3.0  # Schaden je Sekunde im brennenden Auto (mit dem Knall zusammen tödlich)

const DRIVER_HURT_ENABLED := true
const DRIVER_HURT_MIN := 8.0           # Aufprall (m/s), ab dem der Fahrer etwas abbekommt
const DRIVER_HURT_PER_MS := 2.2        # Gesundheit je m/s darüber
const DRIVER_HURT_MAX := 70.0
const CAM_KICK := 0.07                 # Kameraruck (rad) je 10 m/s Aufprall, kehrt zurück
const TUNNEL_TIME := 1.3               # Sekunden Tunnelblick
const TUNNEL_MIN_IMPACT := 7.0

# --- Gegenstände, Körper, Budget ---
const PROP_SLEEP_ENABLED := true
const PROP_REST_SPEED := 0.06          # darunter (m/s) und ...
const PROP_REST_SPIN := 0.25           # ... (rad/s) zählt ein Körper als ruhend
const PROP_REST_TIME := 1.2            # Sekunden Ruhe, dann schläft er ein
const PROP_MAX_SPEED := 32.0           # Geschwindigkeitsgrenze der Gegenstände (m/s), nie ins Unendliche
const PROP_KILL_Y := -30.0             # darunter ist ein Gegenstand durch den Boden gefallen und kehrt an den Start zurück
const PARKED_JOLT_ENABLED := true      # parkende Autos ruckeln bei Anstoß
const PARKED_JOLT_MIN := 2.0           # Aufprall (m/s), ab dem ein parkendes Auto reagiert
const PARKED_JOLT_SHIFT := 0.06        # Ausschlag (m) je m/s Aufprall
const PARKED_JOLT_MAX := 0.22          # größter Ausschlag (m)
const PARKED_JOLT_TIME := 0.9          # Sekunden Nachschwingen
const PHYS_BUDGET := 150               # Obergrenze aller aktiven Zusatzkörper (Gegenstände, Teile, Trümmer); darüber werden Teile gestrichen

const RAGDOLL_IMPACT_MAX := 12.5       # größte Geschwindigkeit (m/s), die ein Aufprall einem Körperteil gibt (unter Pedestrian.BLOWN_SPEED 14, sonst legt sich die Figur sofort glatt hin)
const RAGDOLL_IMPACT_CAP_TIME := 0.7   # so lange gilt die erhöhte Geschwindigkeitsgrenze nach einem Aufprall (s)
const RAGDOLL_IMPACT_SPREAD := 0.9     # Radius (m), in dem Körperteile den vollen Stoß bekommen
const RAGDOLL_REST_LIN := 0.06         # unter dieser Geschwindigkeit (m/s) wird ein Körperteil ganz still gestellt
const RAGDOLL_GROUND_PUSH := 1.8       # Auftrieb (m/s), wenn ein Körperteil im Boden steckt
const FLUNG_SLOW := 0.7                # vom Auto Geworfene (Auftrag 65): unter diesem Tempo der Hüfte (m/s) kommen sie zur Ruhe
const FLUNG_SPIN := 20.0               # …und so schnell (rad/s) darf sich ein Körperteil dabei drehen
const FLUNG_BRACE := 0.25              # …so lange (s) ist der Körper beim Aufprall noch angespannt
const FLUNG_FRICTION := 0.6            # Reibung Kleidung auf Asphalt (Wurfmodelle rechnen mit 0,5 bis 0,7)
const FLUNG_MAX_TIME := 8.0            # spätestens dann liegt er
const RAGDOLL_GROUND_CHECK := 0.12     # Sekunden zwischen den Boden-Proben

const FALL_ENABLED := true             # Sturzschaden des Spielers
const FALL_SAFE_HEIGHT := 3.0          # bis zu dieser Fallhöhe (m) passiert nichts
const FALL_DAMAGE_PER_M := 11.0        # Gesundheit je Meter darüber
const FALL_DIZZY_FROM := 5.0           # ab dieser Höhe (m) ist man danach benommen
const FALL_DIZZY_TIME := 2.5

# Auf einem anderen Auto festgefahren (`Vehicle._slide_off`)
const PERCH_LEVEL := 0.985           # flacher als das (Aufwärtsachse, etwa 10 Grad) gilt als schräg
const PERCH_ROLL := 0.3              # stärker zur Seite geneigt (Sinus, etwa 17 Grad) hilft sie nicht
const PERCH_WAIT := 0.5              # Sekunden mit Gas im Stand, bis die Hilfe greift
const PERCH_SPEED := 2.5             # m/s, schneller schiebt sie nicht
const PERCH_PUSH := 9.0              # m/s² in Fahrtrichtung
const PERCH_LIFT := 6.5              # m/s² nach oben: nimmt Gewicht vom anderen Auto
