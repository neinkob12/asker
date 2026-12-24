class_name HandsBalance
extends RefCounted
## Stellwerte für die Ego-Hände und die Waffenmodelle (Auftrag 55, Strang „hands“). Maße in Metern (im Maßstab des Arms, der
## in `Hands` mit `ARM_SCALE` vergrößert wird), Winkel in Grad, Zeiten in Sekunden. Beschreibung: `godot/docs/haende.md`.

# --- Schalter je Neuerung (false = die Neuerung ist aus) ---
const SHOW_WATCH := true            # Uhr am linken Handgelenk
const SHOW_RING := true             # Siegelring an der rechten Hand
const SHOW_BRACELET := true         # Armband am rechten Handgelenk
const SHOW_TATTOO := true           # Tattoos (Handrücken links, Unterarm, wenn der Ärmel hochgekrempelt ist)
const SHELLS := true                # Hülsenauswurf als kleine Teilchen
const MUZZLE_LIGHT := true          # Mündungsfeuer beleuchtet kurz die Umgebung
const WALL_GUARD := true            # Hände weichen zurück, wenn vor der Kamera eine Wand ist
const TREMOR := true                # Zittern bei niedriger Gesundheit oder Anstrengung
const SUPPORT_TRACKING := true      # Stützhand folgt dem Vorderschaft bzw. Griff der Waffe (Repetieren, Schwung)
const NEAR_FADE := true             # Teile von Arm und Ärmel dicht vor der Kamera blenden aus (Ellbogen füllt nie das Bild)
const LANDING := true               # Landestoß der Hände (auch ohne Zutun des Spielers erkannt)
const SHOW_PHONE := true            # Handy in der offenen Hand (`Hands.start_phone`)
const WARM_GRIPS := true            # alle Griffe beim Bauen der Hände vorrechnen (sonst ruckt das erste Ziehen jeder Waffe)

const FADE_NEAR := 0.08              # m vor der Kamera: näher als das ist unsichtbar
const FADE_FAR := 0.18              # m vor der Kamera: weiter als das ist ganz da, dazwischen Raster

# --- Handy in der Hand (Maße im Raum des Handys: X quer, Y hoch, Z dick; der Bildschirm schaut nach +Z) ---
const PHONE_SIZE := Vector3(0.09, 0.19, 0.011)
const PHONE_GLOW := 1.1                              # Helligkeit des Bildschirms

# --- Körper, Aussehen (Standard; `Hands.set_look` überschreibt es, später wählbar) ---
const ARM_SCALE := 1.0             # Maßstab der Arme (die frühere 1,32 wirkte nie: `basis` setzen überschreibt den Maßstab; alle Haltungen sind für 1,0 eingestellt)
const LOOK := {
	"skin": Color(0.7, 0.52, 0.41),         # Hautton
	"sleeve": Color(0.24, 0.29, 0.2),       # Ärmelfarbe
	"cuff": Color(0.36, 0.4, 0.3),          # Bündchen
	"sleeve_kind": "jacket",                # "jacket" (Saum), "hoodie" (dickes Bündchen), "tee" (nackte Unterarme)
	"sleeve_roll": 0.0,                     # 0..1: Ärmel hochgekrempelt (zeigt Unterarm und Tattoo)
	"watch": true, "ring": true, "bracelet": true, "tattoo": true,
}
const HAND_SUN_CAP := 0.25          # Obergrenze für das direkte Licht einer einzelnen Lichtquelle auf der Haut (hellster Farbkanal; kleiner = flacher, aber kein weißer Schleier um die Faust, siehe shaders/hand_skin.gdshader; große Werte = keine Grenze)
const HAND_LIFT := 0.06             # Eigenhelligkeit der Haut: abends bleiben Hände lesbar
const CLOTH_LIFT := 0.12            # Eigenhelligkeit der Ärmel
const GUN_LIFT := 0.3               # Eigenhelligkeit der Waffe: nachts bleibt sie lesbar
const UPPER_START_R := 0.058        # Radius des Oberarms am Ellbogen
const UPPER_END_R := 0.072
const UPPER_LEN := 0.95             # Oberarm hinter dem Unterarm (vor ARM_SCALE): Der Ansatz liegt immer außerhalb des Bildes
const UPPER_OVER := 0.1             # so weit (m) reicht der Oberarm einer Faust über die Schulter hinaus (sie liegt neben oder hinter der Bildkante)
const UPPER_RINGS := [0.0, 0.1, 0.22, 0.36, 0.52, 0.74, 1.0]     # Ringe des biegsamen Oberarms (Anteil des Bogens, am Ellbogen dichter)
const ELBOW_BEND := 0.11             # so weit (m) läuft der Arm am Ellbogen geradeaus weiter, bevor er einbiegt: größer = runder
const ELBOW_DIR := Vector3(0.18, -0.8, 0.57)   # Richtung des Oberarms im Kamerabild: nach unten und zur Kamera hin, leicht nach außen

# --- Arm aus Schulter, Ellbogen und Handgelenk (20.12.2026): Wer etwas hält, bekommt einen gerechneten Arm ---
const SHOULDER := Vector3(0.2, -0.33, 0.16)      # rechte Schulter im Raum der Hände (links gespiegelt): unter und hinter der Kamera
const UPPER_ARM := 0.3                           # Länge des Oberarms (m)
const ELBOW_POLE := Vector3(0.55, -1.0, 0.3)     # dorthin hängt der Ellbogen (rechts: außen, unten)
const SHOULDER_LONG := Vector3(0.25, -0.16, 0.22) # rechte Schulter beim Zielen mit langer Waffe: Der Kolben liegt an, die Schulter kommt hoch zur Waffe
const ELBOW_POLE_LONG := Vector3(0.7, -1.0, 0.4)   # rechter Ellbogen an der langen Waffe: seitlich abgespreizt statt unter der Hand
const ELBOW_SINK := 0.12                          # … und so weit hängt der Ellbogen dabei nach unten (Anteil der Länge)
const ARM_IN_LINE := 0.15                          # an der Schusswaffe: so weit dreht der Unterarm von der Hand zur Laufachse (0 = Handgelenk ganz gerade)
const WRIST_FLEX := 62.0                         # Grad: so weit knickt das Handgelenk zur Handfläche bzw. zum Handrücken
const WRIST_SIDE := 40.0                         # Grad: so weit zur Daumen- bzw. Kleinfingerseite

# --- Finger: größter Beugewinkel je Glied bei Krümmung 1 ---
const PROX_MAX := 82.0
const MID_MAX := 98.0
const DIST_MAX := 66.0
# Daumen: bei Krümmung 1 (Faust) Beugung des Grundgelenks, Mittel- und Endgliedes und Gieren zur Handmitte (Grad); offen: Gieren nach außen
const THUMB_OPEN_YAW := 34.0
const THUMB_FIST := [30.5, 7.3, -15.0, -24.0, -22.0, -20.0]   # Beugung Grund, Mittel, Ende, dann Gieren Grund, Mittel, Ende (Grad): legt sich quer über die gekrümmten Finger
const FINGER_BASE_YAW := [-3.0, -1.0, 1.5, 4.5]   # Ruhe-Spreizung je Finger (Zeigefinger zuerst), Grad
# Je Finger (Zeige-, Mittel-, Ring-, kleiner Finger) ein Faktor auf Grund-, Mittel- und Endgelenk bei der Beugung; der kleine Finger rollt sich weiter ein
const JOINT_SCALE := [[1.0, 1.0, 1.0], [1.0, 1.02, 1.0], [1.03, 1.04, 1.02], [1.08, 1.07, 1.04]]
# Ruhe-Beugung offener Finger in Grad (Zeigefinger zuerst): die Hand ist entspannt nie ganz gestreckt
const REST_CASCADE := [3.0, 4.5, 6.0, 7.5]
const FINGER_SPREAD_MAX := 11.0                  # Spreizung bei `spread` 1
const IDLE_FINGER_MOTION := 2.2                  # Grad: die Finger sind nie ganz still

# --- Mini-Bewegungen ---
const BREATHE_AMP := 0.004          # Atmen im Stand (m)
const BREATHE_RATE := 1.7
const TREMOR_FROM_HEALTH := 0.45    # unter diesem Anteil der Gesundheit beginnt das Zittern
const TREMOR_AMP := 0.0045          # Ausschlag der Hand bei vollem Zittern (m)
const TREMOR_ROT := 1.3             # dazu Wackeln in Grad
const TREMOR_RATE := 19.0           # Schwingungen je Sekunde (Mischung zweier Frequenzen)
const LAND_MIN_SPEED := 3.5         # ab dieser Fallgeschwindigkeit (m/s) gibt es einen Landestoß
const LAND_FULL_SPEED := 9.0
const LAND_DIP := 0.05              # so weit sinken die Hände bei vollem Stoß (m)
const LAND_TILT := 7.0              # und kippen so viele Grad
const LAND_RECOVER := 7.0           # wie schnell der Stoß abklingt (je Sekunde)

# --- Wandschutz ---
const WALL_REACH := 0.95            # so weit vor der Kamera darf nichts sein (m), sonst weichen die Hände
const WALL_PULL_BACK := 0.3         # so weit rücken Hände und Waffe bei einer Wand dicht davor zurück (m)
const WALL_DROP := 0.11             # und sinken (m)
const WALL_TILT := 26.0             # Waffe kippt nach oben (Grad)
const WALL_SPEED := 9.0
const WALL_MASK := 1 | 4 | 8 | 32   # Welt, Fahrzeuge, Passanten, Gegenstände (der Spieler selbst ist Ebene 2)
const WALL_MARGIN := 0.04           # so viel Luft (m) bleibt zwischen Waffenspitze und Wand: die Waffe rückt nach hinten, bis sie nicht mehr eindringt
const WALL_OPEN_SPEED := 3.0        # so schnell (m/s) wird der gemerkte Wandabstand wieder größer, wenn die Wand weg ist (kleiner werden gilt sofort)

# --- Waffe ziehen, zielen, Rückstoß ---
const DRAW_TIME := 0.3
const AIM_RATE := 7.0
const RECOIL_DECAY := 9.0
const SHELL_POOL := 16               # so viele Hülsen fliegen höchstens zugleich (die MP wirft 13 je Sekunde)
const SHELL_LIFE := 1.2
const SHELL_GRAVITY := 9.8
const SHELL_SIZE := 1.25             # etwas größer als echt, sonst sieht man sie im Flug nicht
const SHELL_SEED := 5501

# --- Hiebe (Schläger, Messer) ---
## Der Treffer gehört ins Trefferbild: `SWING_HIT_AT` mal `SWING_TIMES` ist genau `windup` der Waffe in `WeaponDefs`
## (`check_melee_feel` prüft das), der dritte Schlüssel mit `hit` in den Bahnen unten liegt auf derselben Zeit.
const SWING_TIMES := {"bat": 0.64, "knife": 0.38, "crowbar": 0.52, "plank": 0.76, "broken_bottle": 0.42}          # Dauer eines Hiebes (ohne Halt beim Treffer)
const SWING_HIT_AT := {"bat": 0.375, "knife": 0.2632, "crowbar": 0.3846, "plank": 0.3947, "broken_bottle": 0.3095}      # Anteil der Dauer, an dem der Treffer zählt (Signal `swing_hit`)
const SWING_AGAIN := 0.7            # ab diesem Anteil darf der nächste Hieb beginnen (der Halt beim Treffer verlängert den Hieb über den Cooldown hinaus)
const SWING_STOP := {"bat": 0.085, "knife": 0.05, "crowbar": 0.075, "plank": 0.09, "broken_bottle": 0.06}          # Halt beim Treffer (s)
const SWING_CAM := {                                       # Kameradrehung (Grad: Nicken hoch, Gieren links, Rollen links) wie in `HandFight`
	"bat": {"wind": Vector3(0.6, -1.8, -1.0), "hit": Vector3(-0.8, 2.6, 1.6), "shock": Vector3(1.4, -1.8, -1.2)},
	"knife": {"wind": Vector3(0.2, -0.5, 0.3), "hit": Vector3(-0.5, 0.9, -0.5), "shock": Vector3(0.9, -0.3, 0.4)},
	"crowbar": {"wind": Vector3(0.9, -1.0, -0.6), "hit": Vector3(-1.8, 1.0, 0.8), "shock": Vector3(1.7, -0.5, -0.5)},
	"plank": {"wind": Vector3(1.4, -0.4, 0.0), "hit": Vector3(-2.6, 0.4, 0.3), "shock": Vector3(2.0, -0.2, -0.3)},
	"broken_bottle": {"wind": Vector3(0.1, -0.7, 0.4), "hit": Vector3(0.3, 0.6, -0.7), "shock": Vector3(1.0, 0.2, 0.5)},
}

# --- Kampfgefühl und Trägheit (Auftrag 56) ---
const HIT_STOP := true               # kurzer Halt der Faust im Trefferbild (nur die Hände, nie die Spielzeit)
const HIT_BOUNCE := 1.5              # so schnell (m/s) prallt die Faust vom Ziel zurück
const CAM_FEEL := true               # Kamera geht bei Schlag, Treffer und Ausweichen mit (`cam_rot`, `cam_pos`)
const CAM_SHOCK := 34.0              # Stoß der Kamera beim Treffer: Tempo (Grad/s) je Grad in `cam.shock`
const CAM_PUSH := 0.035              # so weit (m) geht der Kopf mit in den Schlag
const LEAN_ROLL := 5.0               # Ausweichschritt: der Kopf legt sich so viele Grad in die Richtung
const LEAN_DIP := 0.07               # und duckt sich so weit (m)
const CHARGE_RATE := 5.5             # so schnell holt die Faust (oder der Schläger) aus und geht zurück (Anteil je Sekunde)
const STRIKE_CURL_RATE := 34.0       # so schnell ballt sich die Hand im Schlag zur Faust
const BLEND_RATE := 12.0             # Übergang zwischen ruhigen Haltungen (je Sekunde)
const BLEND_RATE_FIGHT := 17.0       # ... zwischen Schlägen
const BLEND_RATE_BLOCK := 24.0       # ... in den Block: Deckung muss sofort stehen
const GUARD_BOUNCE := 0.0055         # Deckung federt (m)
const GUARD_BOUNCE_RATE := 4.6
const LOOK_SWAY := true              # Hände laufen beim Umsehen nach
const SWAY_GAIN := 0.95              # Grad Nachlauf je rad/s Drehung
const SWAY_MAX := 3.4                # höchstens so viele Grad
const SWAY_FREQ := 13.0              # Tempo der Feder (1/s): kleiner = träger
const SWAY_AIM := 0.15               # Anteil von Nachlauf und Gang, der im Visier übrig bleibt
const STRAFE_ROLL := 1.6             # Grad Neigung beim Seitwärtslaufen
const WALK_SWING := Vector3(0.011, 0.013, 0.007)   # Weg der Hände im Gang (m: quer, hoch, vor)
const RUN_FROM := 0.72               # ab diesem Anteil des Lauftempos (7 m/s) pumpen die Arme
const RUN_PUMP := 0.075              # Hub der Fäuste beim Rennen (m)

# --- Haltung je Waffenart `hold` (Daten) ---
## `hold` kommt aus `WeaponDefs` (Feld `hold`), fehlt es, gilt diese Zuordnung.
const HOLDS := ["pistol", "two_hand", "melee_swing", "knife", "melee_one"]     # alle Haltungen, die `Hands` kennt (anderes aus den Daten wird ersetzt)
const DEFAULT_HOLD := {"pistol": "pistol", "revolver": "pistol", "smg": "two_hand", "shotgun": "two_hand", "bat": "melee_swing", "knife": "knife", "plank": "melee_swing", "crowbar": "melee_one", "broken_bottle": "melee_one"}

## Je Waffe: `scale` (Maßstab im Arm), `kick_deg` (Kippen beim Schuss), `slide_back` (beweglicher Teil beim Schuss, m),
## `eject` ("fire", "pump", "reload", ""), `reach` (Abstand der Spitze von der Kamera in der
## Hüfthaltung, m: so weit rückt die Waffe vor einer Wand zurück), `reload` ("mag", "cylinder", "shells", ""), `pump_delay` (nur Pumpe).
## Lage im Bild, von der Waffe aus gedacht (die Hände ergeben sich aus den Griffen): `hip` = Ort des Griffs `p` und Winkel `a`
## (Nicken hoch, Gieren nach links, Kanten nach links, Grad) aus der Hüfte; `aim` = Tiefe `z` und Winkel beim Zielen, quer und
## hoch rückt die Mündung von selbst in die Bildmitte (`ads_y` = Höhe der Mündung im Bild, m).
## Griffe (`GRIPS`): `r` rechte Hand, `l` linke Hand (fehlt = einhändig, die Linke bleibt unten), `l_reload` = Griff der Linken
## nur beim Nachladen. Kleine Pistole einhändig, alles Größere beidhändig (Wunsch des Spielers, 20.12.2026).
const WEAPONS := {
	"pistol": {"reach": 0.74, "scale": 1.3, "kick_deg": 9.0, "slide_back": 0.034, "eject": "fire", "ads_y": -0.012, "reload": "mag",
		"hip": {"p": Vector3(0.17, -0.19, -0.46), "a": Vector3(2, 4, 8)}, "aim": {"z": -0.5, "a": Vector3(0, 0, 0)},
		"r": "pistol_r", "l_reload": "mag_l", "l_mag": "mag_hold", "l_rack": "slide_l"},
	"revolver": {"reach": 0.78, "scale": 1.3, "kick_deg": 13.0, "slide_back": 0.0, "eject": "reload", "ads_y": -0.012, "reload": "cylinder",
		"hip": {"p": Vector3(0.11, -0.2, -0.44), "a": Vector3(2, 5, 0)}, "aim": {"z": -0.55, "a": Vector3(0, 0, 0)},
		"r": "revolver_r", "l": "revolver_l", "l_open": "cyl_open_l", "l_eject": "cyl_eject_l", "l_load": "cyl_load_l"},
	"smg": {"reach": 0.9, "scale": 1.25, "kick_deg": 5.0, "slide_back": 0.03, "eject": "fire", "ads_y": -0.042, "reload": "mag",
		"hip": {"p": Vector3(0.16, -0.22, -0.42), "a": Vector3(2, 6, 6)}, "aim": {"z": -0.34, "a": Vector3(0, 0, 0)},
		"r": "smg_r", "l": "smg_l", "l_mag": "smg_mag_l", "l_rack": "smg_bolt_l"},
	"shotgun": {"reach": 1.15, "scale": 1.1, "kick_deg": 12.0, "slide_back": 0.075, "eject": "pump", "ads_y": -0.026, "reload": "shells", "pump_delay": 0.32,
		"hip": {"p": Vector3(0.17, -0.24, -0.42), "a": Vector3(3, 7, 8)}, "aim": {"z": -0.4, "a": Vector3(0, 0, 0)},
		"r": "shotgun_r", "l": "shotgun_l", "l_shell": "shell_l"},
	"bat": {"reach": 0.66, "scale": 1.0, "kick_deg": 0.0, "slide_back": 0.0, "eject": "", "ads_y": 0.0, "reload": "",
		"r": "bat_r", "l": "bat_l"},
	"knife": {"reach": 0.64, "scale": 1.25, "kick_deg": 0.0, "slide_back": 0.0, "eject": "", "ads_y": 0.0, "reload": "",
		"r": "knife_r", "r_stab": "knife_stab_r"},
	"crowbar": {"reach": 0.78, "scale": 1.1, "kick_deg": 0.0, "slide_back": 0.0, "eject": "", "ads_y": 0.0, "reload": "",
		"r": "crowbar_r"},
	"plank": {"reach": 0.68, "scale": 1.0, "kick_deg": 0.0, "slide_back": 0.0, "eject": "", "ads_y": 0.0, "reload": "",
		"r": "plank_r", "l": "plank_l"},
	"broken_bottle": {"reach": 0.62, "scale": 1.15, "kick_deg": 0.0, "slide_back": 0.0, "eject": "", "ads_y": 0.0, "reload": "",
		"r": "broken_bottle_r"},
}

## Maßstab der Waffen für die echte Hand (Stil `echt`): Die Rohmaße der Modelle sind echte Maße. Der Faktor oben (bis 1,3) war für die
## breiten alten Hände; eine echte Hand kommt um einen so dicken Griff nicht herum und sieht daneben dünn aus. `near` rückt Waffe und
## Hände näher an die Kamera, damit die Waffe im Bild nicht schrumpft. Gleiche Zahlen stehen in `tools/fit_grips.py` (`SCALE`).
const REAL_WEAPONS := {
	"pistol": {"scale": 1.1, "near": 1.0}, "revolver": {"scale": 1.1, "near": 1.0}, "smg": {"scale": 1.1, "near": 0.92}, "knife": {"scale": 1.12, "near": 1.0},
}
static var _real_weapons := {}


## Daten einer Waffe im gewählten Stil der Hände.
static func weapon(id: String) -> Dictionary:
	if not HandStyle.flag("real") or not REAL_WEAPONS.has(id):
		return WEAPONS.get(id, {})
	if not _real_weapons.has(id):
		var w: Dictionary = (WEAPONS[id] as Dictionary).duplicate(true)
		var own: Dictionary = REAL_WEAPONS[id]
		w["scale"] = own["scale"]
		if w.has("hip"):
			w["hip"]["p"] = (w["hip"]["p"] as Vector3) * float(own["near"])
			w["aim"]["z"] = float(w["aim"]["z"]) * float(own["near"])
		_real_weapons[id] = w
	return _real_weapons[id]


## Griffe: So sitzt eine Hand am Gegenstand. `x` und `z` sind die Achsen der Hand im Raum des Gegenstands (X der rechten Hand
## zeigt zum kleinen Finger, der linken zum Daumen; Z zeigt zum Handgelenk; der Handrücken ergibt sich), der Punkt `palm` der
## Hand (m, im Raum der Hand: Finger nach −Z, Handfläche nach −Y) liegt auf dem Punkt `at` des Gegenstands (in dessen Maßen;
## mit `mark` zählt `at` ab diesem Marker des Modells). `fingers` und `thumb` gehen an den Griff-Rechner (`HandGrip.solve`),
## der die Finger schließt, bis sie anliegen; `skip` sind Teile des Modells, an denen die Finger nicht hängen bleiben sollen.
## Hautton, mit dem die Textur der echten Hand gemalt ist; der Ton des Looks wird darauf bezogen.
const REAL_SKIN := Color(0.785, 0.565, 0.435)


## Punkt der alten Hand (96 mm breit) auf der echten (71 mm breit, kürzere Mittelhand). Nur im Stil `echt`, sonst unverändert.
static func real_palm(p: Vector3) -> Vector3:
	if not HandStyle.flag("real"):
		return p
	if p.y < -0.035 and absf(p.x) > 0.04:          # Stiel quer durch die Faust: liegt an den Fingerwurzeln
		if p.y < -0.052:                             # dicke Dinge (Dose): mittig in der Hand, an den Knöcheln
			return Vector3(p.x * 0.1, p.y - 0.002, p.z * 1.18)
		return Vector3(p.x * 0.45, p.y - 0.002, p.z * 1.05)
	var z := p.z * 0.81 if p.z > -0.108 else -0.0875 + (p.z + 0.108) * 0.88
	return Vector3(p.x * 0.74, p.y, z)


## Feinwerte der Griffe für die echte Hand (Stil `echt`), gesucht mit `tools/tune_grips.gd`: ersetzen je Griff einzelne Angaben aus `GRIPS`.
const REAL_GRIPS := {
	"goods": {"palm": Vector3(-0.062, -0.042, -0.123), "thumb": {"base": Vector3(30.0, 0.0, 0.0), "tip": Vector3(0.004, -0.029, 0.0185), "bend": Vector2(-6, 14), "yaw": Vector2(0, 0), "lo": Vector2(-35, -10), "deep": true, "on_fingers": false}},
	"cash": {"palm": Vector3(-0.058, -0.034, -0.15), "thumb": {"base": Vector3(30.0, 0.0, 0.0), "tip": Vector3(0.012, -0.045, 0.0296), "bend": Vector2(-6, 14), "yaw": Vector2(0, 0), "lo": Vector2(-35, -10), "deep": true, "on_fingers": false}},
	"phone": {"fingers": [{"tip": Vector3(-0.026, 0.008, -0.004)}, {"tip": Vector3(-0.045, -0.0217, 0.003)}, {"tip": Vector3(-0.045, -0.056, 0.003)}, {"tip": Vector3(-0.043, -0.082, 0.0)}], "palm": Vector3(-0.058, -0.04, -0.139), "thumb": {"base": Vector3(30.0, 0.0, 0.0), "tip": Vector3(0.01, -0.04, 0.0055), "bend": Vector2(-4, -10), "yaw": Vector2(-12, -18)}},
	"broken_bottle_r": {"x": Vector3(0.0833, -0.9588, -0.2715), "z": Vector3(-0.2007, -0.2830, 0.9379), "palm": Vector3.ZERO, "at": Vector3(0.0140, 0.0069, 0.0651), "pose": [61.1, 83.4, 46.0, 75.4, 87.2, 47.0, 76.9, 78.6, 43.1, 85.1, 72.2, 35.8, -2.0, 0.5, 0.6, -3.1, 0.4, -8.7, 8.9, 24.1, -1.9, -0.7, -9.0]},
	"knife_stab_r": {"x": Vector3(0, -0.6, -0.8), "z": Vector3(-0.2, -0.8, 0.57), "palm": Vector3(0.004, -0.052, -0.0907), "thumb": {"base": Vector3(38.0, 10.0, 0.0), "tip_hand": Vector3(-0.0296, -0.078, -0.0689), "bend": Vector2(-30, -45), "yaw": Vector2(0, 0), "deep": true, "hi": Vector2(105, 45)}},
	"lighter": {"palm": Vector3(0.0056, -0.043, -0.089), "thumb": {"base": Vector3(30.0, 0.0, 0.0), "tip": Vector3(0.014, 0.049, 0.0), "bend": Vector2(10, 25), "yaw": Vector2(0, 0)}},
	"joint": {"palm": Vector3(-0.0339, -0.03, -0.1542)},
	"bat_l": {"x": Vector3(0.0350, 0.9208, 0.3886), "z": Vector3(0.0166, -0.3893, 0.9210), "palm": Vector3.ZERO, "at": Vector3(-0.0365, -0.0176, 0.0719), "pose": [31.1, 81.2, 39.4, 62.9, 83.1, 44.9, 70.8, 71.5, 42.3, 83.0, 56.6, 31.4, -8.5, 0.2, 1.6, -2.0, -14.1, -14.2, -11.2, 35.0, 0.4, -0.5, -23.2]},
	"plank_r": {"x": Vector3(-0.0278, -0.9066, -0.4210), "z": Vector3(0.1484, -0.4203, 0.8952), "palm": Vector3.ZERO, "at": Vector3(0.0522, 0.0446, 0.0694), "pose": [5.1, 62.9, 31.2, 29.9, 75.3, 43.2, 37.1, 72.2, 42.9, 52.3, 61.0, 33.4, -11.9, -6.9, -0.8, 10.3, 9.8, -14.5, -14.6, 37.1, -0.8, -2.3, 0.2]},
	"plank_l": {"x": Vector3(-0.0499, 0.9071, 0.4179), "z": Vector3(-0.0452, -0.4201, 0.9064), "palm": Vector3.ZERO, "at": Vector3(-0.0429, -0.1383, 0.0719), "pose": [11.9, 60.7, 31.6, 35.3, 74.1, 43.7, 42.2, 72.6, 43.7, 58.4, 63.5, 36.2, -11.9, -7.0, -1.2, 8.9, 11.9, -14.5, -14.7, 37.5, -0.5, -1.1, 5.2]},
	"pistol_r": {"x": Vector3(0.1259, -0.9909, 0.0474), "z": Vector3(-0.1903, 0.0227, 0.9815), "palm": Vector3.ZERO, "at": Vector3(0.0221, -0.0007, 0.0812), "pose": [3.8, 52.2, 40.6, 45.7, 71.4, 41.1, 45.8, 63.0, 38.3, 53.9, 49.8, 30.0, 1.4, -8.1, -1.1, 10.0, 24.1, -13.6, -14.4, 20.6, -3.6, -7.9, 31.8]},
	"revolver_r": {"x": Vector3(-0.0674, -0.9977, -0.0079), "z": Vector3(-0.1305, 0.0010, 0.9914), "palm": Vector3.ZERO, "at": Vector3(0.0330, -0.0058, 0.0867), "pose": [19.1, 25.5, 16.6, 40.9, 50.9, 35.7, 42.6, 51.8, 35.4, 49.2, 46.0, 23.2, -6.2, -10.3, -2.5, 10.0, 12.0, 13.3, -14.7, 19.8, -4.8, 2.5, -24.7]},
	"knife_r": {"x": Vector3(0.0256, -0.9759, -0.2168), "z": Vector3(-0.0038, -0.2169, 0.9762), "palm": Vector3.ZERO, "at": Vector3(0.0332, 0.0335, 0.0638), "pose": [50.7, 86.4, 43.4, 70.7, 78.3, 44.1, 71.7, 69.2, 42.8, 79.1, 60.4, 34.9, -4.2, 0.3, 1.8, -1.6, -4.7, -13.5, -11.6, 26.0, -2.0, -0.6, -14.8]},
	"shotgun_r": {"x": Vector3(-0.3234, -0.9447, 0.0535), "z": Vector3(0.0124, 0.0523, 0.9986), "palm": Vector3.ZERO, "at": Vector3(0.0497, -0.0269, 0.0821), "pose": [29.7, 10.4, 5.3, 41.3, 35.5, 19.2, 34.9, 43.2, 21.5, 27.5, 54.6, 17.4, -11.4, -9.8, -2.8, 13.2, 15.3, 52.2, -13.1, -41.1, 5.4, 7.9, -24.8]},
	"shotgun_l": {"x": Vector3(-0.4936, -0.0275, -0.8693), "z": Vector3(-0.8471, -0.2110, 0.4877), "palm": Vector3.ZERO, "at": Vector3(-0.0570, -0.0272, -0.2295), "pose": [2.5, 51.2, 28.8, 28.7, 59.5, 33.0, 39.1, 55.3, 31.3, 53.4, 42.7, 22.3, -11.9, -6.8, 0.6, 13.8, 5.2, -13.8, -14.6, 37.2, -0.5, -2.2, -5.8]},
	"crowbar_r": {"x": Vector3(0.0326, -0.9553, -0.2938), "z": Vector3(-0.1865, -0.2946, 0.9372), "palm": Vector3.ZERO, "at": Vector3(0.0218, -0.0047, 0.0707), "pose": [43.4, 77.0, 40.0, 66.3, 81.8, 43.2, 71.8, 72.0, 41.5, 81.8, 59.0, 32.3, -5.9, 0.4, 1.8, -2.0, -14.4, -11.7, -11.4, 37.6, -0.2, -0.9, -22.1]},
	"smg_r": {"x": Vector3(-0.1952, -0.9792, -0.0557), "z": Vector3(0.0215, -0.0610, 0.9979), "palm": Vector3.ZERO, "at": Vector3(0.0449, -0.0195, 0.0732), "pose": [10.4, 49.0, 27.3, 49.8, 53.9, 37.3, 50.4, 56.7, 37.0, 58.6, 52.4, 28.3, -5.0, -10.4, -2.9, 7.4, 35.1, -14.7, -14.6, 28.2, -6.1, 1.2, -21.1]},
	"bat_r": {"x": Vector3(-0.0270, -0.9551, -0.2952), "z": Vector3(0.0116, -0.2956, 0.9553), "palm": Vector3.ZERO, "at": Vector3(0.0391, 0.0901, 0.0719), "pose": [42.5, 78.1, 36.1, 66.4, 81.3, 45.1, 71.0, 72.2, 43.9, 81.5, 59.8, 33.9, -6.0, 0.6, 1.7, -1.7, -18.9, -13.4, 7.4, 33.6, 0.4, -1.2, -24.1]},
	"revolver_l": {"x": Vector3(-0.3139, 0.9441, -0.1010), "z": Vector3(-0.2123, 0.0339, 0.9766), "palm": Vector3.ZERO, "at": Vector3(-0.0583, -0.0276, 0.0582), "pose": [31.8, 48.1, 23.4, 45.3, 30.4, 19.7, 46.2, 33.3, 22.7, 55.8, 28.5, 17.1, -11.6, -7.1, -1.3, 13.6, -7.1, -7.4, 13.4, 17.4, -0.3, -1.0, -23.3]},
	"smg_l": {"x": Vector3(-0.2013, 0.9622, 0.1837), "z": Vector3(-0.1732, -0.2195, 0.9601), "palm": Vector3.ZERO, "at": Vector3(-0.0502, 0.0037, -0.1110), "pose": [9.8, 40.4, 25.4, 11.5, 63.6, 32.5, 1.3, 63.4, 34.5, 0.7, 53.9, 31.8, -11.5, -7.5, -3.2, 5.5, -7.2, -11.5, 11.7, -23.6, -2.1, 2.1, -8.2]},
}


const GRIPS := {
	"pistol_r": {"x": Vector3(0, -0.995, 0.1), "z": Vector3(0.0, 0.1, 0.995), "palm": Vector3(-0.047, -0.022, -0.05), "at": Vector3(0.004, 0.035, 0.016),
		"fingers": [{"tip": Vector3(-0.004, 0.031, -0.059)}],
		"thumb": {"base": Vector3(30, 0, 0), "tip": Vector3(-0.013, 0.048, -0.025), "bend": Vector2(-15, -20), "yaw": Vector2(0, 0), "deep": true}},
	# Beidhändig (Rückmeldung des Spielers, 22.12.2026: Daumen lag wie ein Brett über dem Griff, Finger der Linken als Leiter in der Lücke):
	# Die Rechte sitzt hinter dem Griff, ihr Daumen liegt gebeugt über den Fingern; der Ballen der Linken schließt die linke Seite.
	"revolver_r": {"x": Vector3(0, -0.995, 0.1), "z": Vector3(-0.21, 0.095, 0.978), "palm": Vector3(-0.047, -0.022, -0.05), "at": Vector3(0.004, 0.037, 0.021),
		"fingers": [{"tip": Vector3(-0.004, 0.032, -0.064)}],
		"thumb": {"base": Vector3(30, 0, 0), "tip": Vector3(-0.02, 0.032, -0.014), "bend": Vector2(5, 45), "yaw": Vector2(0, 0), "deep": true}},
	"revolver_l": {"x": Vector3(0, 1, 0), "z": Vector3(0.05, 0, 0.999), "palm": Vector3(0.0, -0.027, -0.043), "at": Vector3(-0.02, -0.005, 0.022), "wrap": true,
		"thumb": {"base": Vector3(30, 0, 0), "tip": Vector3(-0.02, 0.03, -0.05), "bend": Vector2(-15, 5), "yaw": Vector2(0, 0), "deep": true}},
	"mag_l": {"x": Vector3(-0.704, -0.141, -0.696), "z": Vector3(-0.682, -0.137, 0.718), "palm": Vector3(0.0, -0.03, -0.08), "at": Vector3(0, -0.11, 0.02), "curl": [0.7, 0.75, 0.8, 0.85, 0.5]},
	# Magazin auf dem Handteller, Finger daran hoch (Auftrag 59): So schiebt der Ballen es in den Schacht
	"mag_hold": {"x": Vector3(-0.8, -0.1, -0.6), "z": Vector3(-0.55, -0.45, 0.72), "palm": Vector3(0.0, -0.028, -0.075), "at": Vector3(0, -0.064, 0.017), "curl": [0.5, 0.6, 0.66, 0.72, 0.12]},
	# Linke über den Schlitten gelegt, zum Durchladen (Auftrag 59): Finger rechts herunter, Daumen zum Schützen
	"slide_l": {"x": Vector3(0.25, 0.35, 0.9), "z": Vector3(-0.8, -0.5, 0.42), "palm": Vector3(0.0, -0.026, -0.095), "at": Vector3(-0.004, 0.094, 0.008),
		"thumb": {"base": Vector3(30, 0, 0), "bend": Vector2(-15, -20), "yaw": Vector2(0, 0)}},
	# Handgriffe beim Nachladen (Auftrag 59, nur neue Bewegung): Trommel aufdrücken, Auswerfer, Schnelllader; Magazin und Verschluss der MP; Patrone
	"cyl_open_l": {"x": Vector3(0, 1, 0), "z": Vector3(-0.45, -0.25, 0.86), "palm": Vector3(0.0, -0.026, -0.1), "at": Vector3(-0.026, 0.07, -0.07), "curl": [0.22, 0.25, 0.3, 0.35, 0.3]},
	"cyl_eject_l": {"x": Vector3(0, 1, 0), "z": Vector3(-0.92, -0.35, -0.15), "palm": Vector3(0.0, -0.022, -0.09), "at": Vector3(0, 0.066, -0.125), "curl": [0.35, 0.4, 0.45, 0.5, 0.35]},
	"cyl_load_l": {"x": Vector3(0.1, 1, 0.2), "z": Vector3(-0.86, -0.42, 0.3), "palm": Vector3(0.012, -0.034, -0.142), "at": Vector3(0, 0.0725, -0.03), "curl": [0.4, 0.42, 0.46, 0.52, 0.5]},
	"smg_mag_l": {"x": Vector3(-0.3, 0.75, -0.6), "z": Vector3(-0.8, -0.5, 0.34), "palm": Vector3(0.0, -0.04, -0.085), "at": Vector3(0, -0.055, -0.098), "curl": [0.55, 0.6, 0.64, 0.7, 0.4]},
	"smg_bolt_l": {"x": Vector3(0.25, 0.35, 0.9), "z": Vector3(-0.8, -0.5, 0.42), "palm": Vector3(0.0, -0.03, -0.11), "at": Vector3(0, 0.112, 0.002), "curl": [0.5, 0.55, 0.6, 0.66, 0.35]},
	"shell_l": {"x": Vector3(-0.95, 0.1, -0.3), "z": Vector3(-0.3, -0.5, 0.82), "palm": Vector3(0.022, -0.036, -0.135), "at": Vector3(0, 0, 0), "curl": [0.38, 0.42, 0.5, 0.58, 0.5]},
	"smg_r": {"skip": ["Mag"], "axis": Vector3(0, -0.978, 0.208), "side": Vector3(1, 0, 0), "psi": 10.0, "lean": 10.0, "palm": Vector3(-0.047, -0.022, -0.05), "at": Vector3(0.008, 0.036, 0.018),
		"fingers": [{"tip": Vector3(0.003, 0.031, -0.055)}],
		"thumb": {"base": Vector3(30, 0, 0), "tip": Vector3(-0.02, 0.058, -0.02), "bend": Vector2(-15, -20), "yaw": Vector2(0, 0), "deep": true}},
	"smg_l": {"x": Vector3(0, 1, 0.1), "z": Vector3(-0.45, -0.2, 0.87), "palm": Vector3(0.047, -0.022, -0.05), "at": Vector3(-0.004, 0.028, 0.017), "mark": "Support",
		"thumb": {"base": Vector3(38, 10, 0), "tip_hand": Vector3(-0.04, -0.076, -0.085), "bend": Vector2(-30, -45), "yaw": Vector2(0, 0), "deep": true, "hi": Vector2(105, 45)}},
	"shotgun_r": {"axis": Vector3(0, -0.97, 0.242), "side": Vector3(1, 0, 0), "psi": 10.0, "lean": 10.0, "palm": Vector3(-0.047, -0.022, -0.05), "at": Vector3(0.008, 0.016, 0.018),
		"fingers": [{"tip": Vector3(0.003, 0.01, -0.063)}],
		"thumb": {"base": Vector3(30, 0, 0), "tip": Vector3(-0.02, 0.04, -0.02), "bend": Vector2(-15, -20), "yaw": Vector2(0, 0), "deep": true}},
	"shotgun_l": {"x": Vector3(-0.8, 0, -0.6), "z": Vector3(-0.55, -0.3, 0.78), "palm": Vector3(0.0, -0.027, -0.085), "at": Vector3(0, -0.008, 0), "mark": "Support",
		"thumb": {"base": Vector3(38, 10, 0), "tip": Vector3(-0.022, 0.012, -0.03), "bend": Vector2(-15, -20), "yaw": Vector2(0, 0), "deep": true}},
	"bat_r": {"axis": Vector3(0, -1, 0), "side": Vector3(1, 0, 0), "lean": 30.0, "palm": Vector3(-0.064, -0.042, -0.075), "at": Vector3(0, 0.155, 0),
		"thumb": {"base": Vector3(38, 10, 0), "tip_hand": Vector3(-0.04, -0.072, -0.085), "bend": Vector2(-30, -45), "yaw": Vector2(0, 0), "deep": true, "hi": Vector2(105, 45)}},
	"bat_l": {"hand": 0, "axis": Vector3(0, -1, 0), "side": Vector3(-1, 0, 0), "lean": 30.0, "palm": Vector3(0.064, -0.042, -0.075), "at": Vector3(0, 0.028, 0),
		"thumb": {"base": Vector3(38, 10, 0), "tip_hand": Vector3(-0.04, -0.072, -0.085), "bend": Vector2(-30, -45), "yaw": Vector2(0, 0), "deep": true, "hi": Vector2(105, 45)}},
	"knife_r": {"x": Vector3(0, -0.94, -0.342), "z": Vector3(-0.2, -0.342, 0.92), "palm": Vector3(-0.064, -0.044, -0.075), "at": Vector3(0, 0.076, 0),
		"thumb": {"base": Vector3(38, 10, 0), "tip_hand": Vector3(-0.04, -0.076, -0.085), "bend": Vector2(-30, -45), "yaw": Vector2(0, 0), "deep": true, "hi": Vector2(105, 45)}},
	"knife_stab_r": {"x": Vector3(0, -0.64, -0.77), "z": Vector3(-0.2, -0.77, 0.6), "palm": Vector3(-0.064, -0.044, -0.075), "at": Vector3(0, 0.072, 0),      # Stich: Klinge in Verlängerung des Unterarms
		"thumb": {"base": Vector3(38, 10, 0), "tip_hand": Vector3(-0.04, -0.076, -0.085), "bend": Vector2(-30, -45), "yaw": Vector2(0, 0), "deep": true, "hi": Vector2(105, 45)}},
	"crowbar_r": {"x": Vector3(0, -0.94, -0.342), "z": Vector3(-0.2, -0.342, 0.92), "palm": Vector3(-0.064, -0.043, -0.075), "at": Vector3(0, 0.07, 0),
		"thumb": {"base": Vector3(38, 10, 0), "tip_hand": Vector3(-0.04, -0.074, -0.085), "bend": Vector2(-30, -45), "yaw": Vector2(0, 0), "deep": true, "hi": Vector2(105, 45)}},
	"broken_bottle_r": {"x": Vector3(0, -0.94, -0.342), "z": Vector3(-0.2, -0.342, 0.92), "palm": Vector3(-0.064, -0.044, -0.075), "at": Vector3(0, 0.05, 0),
		"thumb": {"base": Vector3(38, 10, 0), "tip_hand": Vector3(-0.04, -0.074, -0.085), "bend": Vector2(-30, -45), "yaw": Vector2(0, 0), "deep": true, "hi": Vector2(105, 45)}},
	"plank_r": {"axis": Vector3(0, -1, 0), "side": Vector3(1, 0, 0), "lean": 24.0, "palm": Vector3(-0.064, -0.045, -0.078), "at": Vector3(0, 0.16, 0),
		"thumb": {"base": Vector3(38, 10, 0), "tip_hand": Vector3(-0.04, -0.08, -0.09), "bend": Vector2(-30, -45), "yaw": Vector2(0, 0), "deep": true, "hi": Vector2(105, 45)}},
	"plank_l": {"hand": 0, "axis": Vector3(0, -1, 0), "side": Vector3(-1, 0, 0), "lean": 24.0, "palm": Vector3(0.064, -0.045, -0.078), "at": Vector3(0, 0.02, 0),
		"thumb": {"base": Vector3(38, 10, 0), "tip_hand": Vector3(-0.04, -0.08, -0.09), "bend": Vector2(-30, -45), "yaw": Vector2(0, 0), "deep": true, "hi": Vector2(105, 45)}},
	# Requisiten (rechte Hand): Handy, Tütchen, Geldscheine, Joint
	"phone": {"ix": Vector3(-0.4913, 0.3746, 0.7863), "iy": Vector3(-0.8480, 0.0000, -0.5299), "palm": Vector3(-0.0561, -0.0529, -0.1312), "at": Vector3(0, 0, 0),
		"fingers": [{"tip": Vector3(-0.0450, 0.0178, 0.0030)}, {"tip": Vector3(-0.0450, -0.0217, 0.0030)}, {"tip": Vector3(-0.0450, -0.0612, 0.0030)}, {"tip": Vector3(-0.0450, -0.0954, 0.0030)}],
		"thumb": {"base": Vector3(30, 0, 0), "tip": Vector3(0.0200, -0.0550, 0.0055), "bend": Vector2(-4,-10), "yaw": Vector2(-12,-18)}},
	# Übergabe: Seitgriff wie beim Geldreichen. Die Hand steht wie zum Handschlag (Daumen oben), die Finger sind zur lockeren Faust
	# gebogen, der Gegenstand liegt flach auf der Daumenseite des Zeigefingers und ragt nach vorn, der Daumen drückt von oben.
	"goods": {"ix": Vector3(0, 1, 0), "iy": Vector3(0, 0, -1), "palm": Vector3(-0.072, -0.012, -0.135), "at": Vector3(0, 0, 0),
		"fingers": [{"fixed": true, "from": Vector3(40, 60, 35)}, {"fixed": true, "from": Vector3(55, 70, 40)}, {"fixed": true, "from": Vector3(65, 80, 45)}, {"fixed": true, "from": Vector3(70, 85, 50)}],
		"thumb": {"base": Vector3(30, 0, 0), "tip": Vector3(0.0, -0.023, 0.0105), "bend": Vector2(8, 14), "yaw": Vector2(0, 0), "on_fingers": false}},
	"cash": {"ix": Vector3(0, 1, 0), "iy": Vector3(0, 0, -1), "palm": Vector3(-0.067, -0.012, -0.157), "at": Vector3(0, 0, 0),
		"fingers": [{"fixed": true, "from": Vector3(40, 60, 35)}, {"fixed": true, "from": Vector3(55, 70, 40)}, {"fixed": true, "from": Vector3(65, 80, 45)}, {"fixed": true, "from": Vector3(70, 85, 50)}],
		"thumb": {"base": Vector3(30, 0, 0), "tip": Vector3(0.0, -0.056, 0.0056), "bend": Vector2(8, 14), "yaw": Vector2(0, 0), "on_fingers": false}},
	"joint": {"ix": Vector3(1, 0, 0), "iy": Vector3(0, 0, 1), "palm": Vector3(-0.035, 0.02, -0.152), "at": Vector3(0, 0, 0.016),
		"fingers": [{"fixed": true, "from": Vector3(12, 18, 10)}, {"fixed": true, "from": Vector3(14, 20, 12)}, {"fixed": true, "from": Vector3(60, 75, 45)}, {"fixed": true, "from": Vector3(65, 80, 50)}],
		"thumb": {"base": Vector3(30, -5, 0), "fixed": true, "from": Vector3(30, 20, 25)}},
	# Feuerzeug in der linken Faust, Daumen oben am Rad (Auftrag 66)
	"lighter": {"hand": 0, "axis": Vector3(0, -1, 0), "side": Vector3(-1, 0, 0), "lean": 15.0, "palm": Vector3(0.04, -0.035, -0.1), "at": Vector3(0, 0.004, 0),
		"thumb": {"base": Vector3(30, 0, 0), "tip": Vector3(-0.002, 0.041, 0.004), "bend": Vector2(10, 25), "yaw": Vector2(0, 0)}},
}

## Requisiten im Bild, vom Gegenstand aus gedacht: Ort `p` im Kamerabild (m) und Winkel `a` (Nicken, Gieren, Rollen, Grad).
const PROPS := {
	"phone": {"p": Vector3(0.096, -0.002, -0.36), "a": Vector3(-18,-10,4)},
	"goods": {"p": Vector3(0.096, -0.05, -0.5), "d": Vector3(-0.25, 0.6, -0.75), "e": Vector3(-0.1, -0.75, -0.65)},     # liegt flach, ragt nach vorn zum Gegenüber, Daumen obenauf
	"cash": {"p": Vector3(0.096, -0.05, -0.5), "d": Vector3(-0.25, 0.6, -0.75), "e": Vector3(-0.1, -0.75, -0.65)},
	"joint": {"p": Vector3(0.048, -0.05, -0.32), "d": Vector3(0.4, -0.9, 0.0), "e": Vector3(-0.55, 0.25, -0.8)},      # Glut nach vorn, Mundstück zum Gesicht
}

const KNIFE_LEFT := Vector3(-0.05, -0.13, 0.03)     # Messer: die freie Linke hält die Deckung tiefer (Zuschlag auf `HandFight.GUARD`, m im Bild)

# --- Schläger und Messer (im Bild, von der Waffe aus: Ort des Griffs `p`, Richtung zur Spitze `d`, Richtung der Schneide bzw. der Fingerknöchel `e`) ---
## `e` zeigt vom Körper (zwischen den Ellbogen) zum Griff: Dann liegen die Handgelenke auf der Körperseite und kein Arm verdreht sich.
## Schlüssel: Zeit 0..1 des Hiebs; `p` im Kamerabild (m); `ease` = Tempo auf dem Weg zu diesem Schlüssel (`Hands._key_pose`).
## Der erste Schlüssel ist zugleich die Ruhelage.
const BAT_KEYS := [
	{"t": 0.0, "p": Vector3(0.32, -0.37, -0.42), "d": Vector3(0.25, 0.93, 0.1), "e": Vector3(0.09, 0.08, -0.99)},
	{"t": 0.16, "p": Vector3(0.432, -0.242, -0.32), "d": Vector3(0.5, 0.62, 0.6), "e": Vector3(0.25, 0.55, -0.79)},       # ausholen, Kopf hinter die Schulter
	{"t": 0.29, "ease": "in", "p": Vector3(0.4, -0.242, -0.4), "d": Vector3(0.84, 0.45, -0.3), "e": Vector3(-0.37, 0.09, -0.92)},    # der Kopf kommt rechts außen herum
	{"t": 0.375, "ease": "lin", "p": Vector3(0.272, -0.29, -0.47), "d": Vector3(-0.55, 0.22, -0.8), "e": Vector3(0.83, 0.26, -0.5)},    # Treffer: der Schläger liegt schräg nach vorn links im Bild, der Kopf vor der Bildmitte
	{"t": 0.5, "ease": "out", "p": Vector3(-0.096, -0.29, -0.46), "d": Vector3(-0.95, 0.05, -0.3), "e": Vector3(0.3, 0.37, -0.88)},    # Schlagende links
	{"t": 0.7, "p": Vector3(-0.256, -0.21, -0.4), "d": Vector3(-0.86, 0.41, 0.3), "e": Vector3(-0.14, 0.39, -0.91)},    # Nachschwung
	{"t": 0.86, "p": Vector3(0.032, -0.274, -0.42), "d": Vector3(-0.3, 0.9, 0.0), "e": Vector3(0.1, 0.03, -0.99)},
	{"t": 1.0, "p": Vector3(0.32, -0.37, -0.42), "d": Vector3(0.25, 0.93, 0.1), "e": Vector3(0.09, 0.08, -0.99)},
]
const KNIFE_KEYS := [
	{"t": 0.0, "p": Vector3(0.32, -0.37, -0.46), "d": Vector3(-0.15, 0.9, -0.4), "e": Vector3(0.0, -0.4, -0.9)},
	{"t": 0.13, "p": Vector3(0.43, -0.2, -0.37), "d": Vector3(0.3, 0.93, 0.05), "e": Vector3(-0.05, -0.1, -0.99)},     # Hand geht außen hoch
	{"t": 0.2632, "ease": "in", "p": Vector3(0.07, -0.185, -0.62), "d": Vector3(-0.2, 0.8, -0.56), "e": Vector3(-0.2, -0.55, -0.8)},   # Schnitt schräg durch die Mitte
	{"t": 0.42, "ease": "out", "p": Vector3(-0.2, -0.27, -0.5), "d": Vector3(-0.75, 0.55, -0.36), "e": Vector3(-0.4, -0.25, -0.88)},    # zieht nach links unten durch
	{"t": 0.7, "p": Vector3(0.08, -0.4, -0.43), "d": Vector3(-0.4, 0.87, -0.3), "e": Vector3(-0.1, -0.35, -0.93)},    # unten herum zurück
	{"t": 1.0, "p": Vector3(0.32, -0.37, -0.46), "d": Vector3(-0.15, 0.9, -0.4), "e": Vector3(0.0, -0.4, -0.9)},
]
## Brechstange (eine Hand): von hinten über die Schulter schräg herunter, der Haken voran
const CROWBAR_KEYS := [
	{"t": 0.0, "p": Vector3(0.29, -0.31, -0.48), "d": Vector3(-0.05, 0.93, -0.3), "e": Vector3(0.0, -0.3, -0.95)},
	{"t": 0.18, "p": Vector3(0.42, -0.13, -0.3), "d": Vector3(0.3, 0.72, 0.62), "e": Vector3(-0.1, 0.62, -0.78)},
	{"t": 0.29, "ease": "in", "p": Vector3(0.33, -0.1, -0.44), "d": Vector3(0.12, 0.92, -0.36), "e": Vector3(-0.2, -0.33, -0.92)},
	{"t": 0.3846, "ease": "lin", "p": Vector3(0.11, -0.25, -0.58), "d": Vector3(-0.23, 0.52, -0.82), "e": Vector3(-0.1, -0.83, -0.55)},
	{"t": 0.52, "ease": "out", "p": Vector3(-0.02, -0.37, -0.55), "d": Vector3(-0.7, 0.25, -0.67), "e": Vector3(0.0, -0.75, -0.66)},
	{"t": 0.76, "p": Vector3(0.18, -0.42, -0.46), "d": Vector3(-0.45, 0.65, -0.6), "e": Vector3(0.0, -0.65, -0.76)},
	{"t": 1.0, "p": Vector3(0.29, -0.31, -0.48), "d": Vector3(-0.05, 0.93, -0.3), "e": Vector3(0.0, -0.3, -0.95)},
]
## Holzlatte (zwei Hände): über den Kopf und senkrecht herunter
const PLANK_KEYS := [
	{"t": 0.0, "p": Vector3(0.27, -0.35, -0.46), "d": Vector3(0.12, 0.92, -0.32), "e": Vector3(0.09, -0.32, -0.95)},
	{"t": 0.2, "p": Vector3(0.2, -0.1, -0.33), "d": Vector3(0.12, 0.66, 0.74), "e": Vector3(0.0, 0.74, -0.67)},
	{"t": 0.31, "ease": "in", "p": Vector3(0.15, -0.08, -0.42), "d": Vector3(0.04, 0.96, -0.28), "e": Vector3(0.0, -0.28, -0.96)},
	{"t": 0.3947, "ease": "lin", "p": Vector3(0.07, -0.35, -0.5), "d": Vector3(-0.1, 0.54, -0.83), "e": Vector3(0.0, -0.83, -0.55)},
	{"t": 0.52, "ease": "out", "p": Vector3(0.04, -0.44, -0.52), "d": Vector3(-0.16, 0.24, -0.95), "e": Vector3(0.0, -0.93, -0.35)},
	{"t": 0.76, "p": Vector3(0.18, -0.44, -0.42), "d": Vector3(0.02, 0.78, -0.62), "e": Vector3(0.05, -0.62, -0.78)},
	{"t": 1.0, "p": Vector3(0.27, -0.35, -0.46), "d": Vector3(0.12, 0.92, -0.32), "e": Vector3(0.09, -0.32, -0.95)},
]
## Abgebrochene Flasche (eine Hand): kurzer Stoß nach vorn, am Ziel dreht das Handgelenk ein
const BROKEN_BOTTLE_KEYS := [
	{"t": 0.0, "p": Vector3(0.3, -0.35, -0.45), "d": Vector3(-0.25, 0.78, -0.57), "e": Vector3(0.0, -0.58, -0.8)},
	{"t": 0.15, "p": Vector3(0.4, -0.33, -0.33), "d": Vector3(-0.12, 0.5, -0.86), "e": Vector3(0.15, -0.85, -0.5)},
	{"t": 0.3095, "ease": "in", "p": Vector3(0.05, -0.15, -0.68), "d": Vector3(-0.15, 0.55, -0.82), "e": Vector3(0.05, -0.8, -0.58)},
	{"t": 0.46, "ease": "out", "p": Vector3(0.03, -0.17, -0.66), "d": Vector3(-0.4, 0.42, -0.81), "e": Vector3(0.12, -0.82, -0.55)},
	{"t": 0.72, "p": Vector3(0.24, -0.38, -0.42), "d": Vector3(-0.25, 0.6, -0.76), "e": Vector3(-0.1, -0.77, -0.6)},
	{"t": 1.0, "p": Vector3(0.3, -0.35, -0.45), "d": Vector3(-0.25, 0.78, -0.57), "e": Vector3(0.0, -0.58, -0.8)},
]
const MELEE_KEYS := {"bat": BAT_KEYS, "knife": KNIFE_KEYS, "crowbar": CROWBAR_KEYS, "plank": PLANK_KEYS, "broken_bottle": BROKEN_BOTTLE_KEYS}
const KNUCKLES_AT := Vector3(0.0, 0.0, -0.022)     # Schlagring am Grundglied des Mittelfingers (Raum des Knochens)

# --- Tragen (Auftrag 56, `Hands.start_carry`) ---
const CARRY_COCK := Vector3(0.13, 0.2, 0.17)       # Ausholen mit einem kleinen Ding: so weit (m) geht die Hand zurück neben den Kopf
const CARRY_COCK_TILT := 38.0                      # … und kippt dabei nach hinten (Grad)
const CARRY_REACH := 0.72                          # weiter (m ab Schulter) greift beim Hochheben keine Hand
const MELEE_BREATH := 0.006          # Waffe in Ruhe schwankt leicht
