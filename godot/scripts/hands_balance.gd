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

const FADE_NEAR := 0.08              # m vor der Kamera: näher als das ist unsichtbar
const FADE_FAR := 0.18              # m vor der Kamera: weiter als das ist ganz da, dazwischen Raster

# --- Handy in der Hand (Maße im Raum der Hand: X quer, Y dick, Z lang) ---
const PHONE_SIZE := Vector3(0.072, 0.0088, 0.15)
const PHONE_POS := Vector3(0.0, -0.037, -0.075)      # auf der Handfläche (die Fläche schaut nach −Y)
const PHONE_TILT := 0.0                              # Grad um X: Neigung zusätzlich zur Handhaltung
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
const ELBOW_DIR := Vector3(0.18, -0.8, 0.57)   # Richtung des Oberarms im Kamerabild: nach unten und zur Kamera hin, leicht nach außen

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
const FLASH_TIME := 0.06
const FLASH_SCALE := 2.1             # Größe des Mündungsfeuers = Wert der Waffe (`flash`) mal dieser Faktor (in m)
const SUPPORT_FOLLOW := 0.9
const SHELL_POOL := 8
const SHELL_LIFE := 0.9
const SHELL_GRAVITY := 9.0
const SHELL_SEED := 5501

# --- Hiebe (Schläger, Messer) ---
const SWING_TIMES := {"bat": 0.78, "knife": 0.46}          # Dauer eines Hiebes
const SWING_HIT_AT := {"bat": 0.5, "knife": 0.42}          # Anteil der Dauer, an dem der Treffer zählt (Signal `swing_hit`)

# --- Haltung je Waffenart `hold` (Daten) ---
## `hold` kommt aus `WeaponDefs` (Feld `hold`), fehlt es, gilt diese Zuordnung.
const HOLDS := ["pistol", "two_hand", "melee_swing", "knife"]     # alle Haltungen, die `Hands` kennt (anderes aus den Daten wird ersetzt)
const DEFAULT_HOLD := {"pistol": "pistol", "revolver": "pistol", "smg": "two_hand", "shotgun": "two_hand", "bat": "melee_swing", "knife": "knife"}

## Je Waffe: `scale` (Maßstab im Arm), `pos` (Faust um den Griff, im Maßstab des Arms), `yaw_hip` (Drehung zur Bildmitte aus der Hüfte),
## `kick_deg` (Kippen der Hand beim Schuss), `slide_back` (beweglicher Teil beim Schuss, m), `eject` ("fire", "pump", "reload", ""),
## `flash` (Größe des Mündungsfeuers), `reach` (Abstand der Spitze von der Kamera in der Hüfthaltung, m: so weit rückt die Waffe vor einer Wand zurück), `ads_y` (Höhe der Mündung im Bild beim Zielen, m), `reload` ("mag", "cylinder", "shells", ""),
## `support` ("legacy" feste Stützhand, "rod" Vorderschaft von unten, "vertical" senkrechter Griff), `pump_delay` (nur Pumpe).
const WEAPONS := {
	"pistol": {"reach": 0.74, "scale": 1.3, "pos": Vector3(0.0, -0.028, -0.079), "yaw_hip": 30.0, "kick_deg": 9.0, "slide_back": 0.034,
		"eject": "fire", "flash": 0.05, "ads_y": -0.012, "reload": "mag", "support": "legacy",
		"right_hip": Vector3(0.2, -0.22, -0.46), "right_rot": Vector3(3, 3, -88)},
	"revolver": {"reach": 0.78, "scale": 1.3, "pos": Vector3(0.0, -0.028, -0.079), "yaw_hip": 30.0, "kick_deg": 13.0, "slide_back": 0.0,
		"eject": "reload", "flash": 0.07, "ads_y": -0.012, "reload": "cylinder", "support": "legacy",
		"right_hip": Vector3(0.2, -0.22, -0.46), "right_rot": Vector3(3, 3, -88)},
	"smg": {"reach": 0.82, "scale": 1.05, "pos": Vector3(0.0, -0.028, -0.079), "yaw_hip": 24.0, "kick_deg": 5.0, "slide_back": 0.03,
		"eject": "fire", "flash": 0.055, "ads_y": -0.02, "reload": "mag", "support": "vertical",
		"right_hip": Vector3(0.21, -0.24, -0.4), "right_rot": Vector3(3, 3, -88)},
	"shotgun": {"reach": 1.0, "scale": 0.82, "pos": Vector3(0.0, -0.028, -0.079), "yaw_hip": 22.0, "kick_deg": 12.0, "slide_back": 0.075,
		"eject": "pump", "flash": 0.09, "ads_y": -0.026, "reload": "shells", "support": "rod", "pump_delay": 0.32,
		"right_hip": Vector3(0.22, -0.26, -0.4), "right_rot": Vector3(3, 3, -88)},
	"bat": {"reach": 0.66, "scale": 1.0, "pos": Vector3(0.0, -0.025, -0.085), "yaw_hip": 0.0, "kick_deg": 0.0, "slide_back": 0.0,
		"eject": "", "flash": 0.0, "ads_y": 0.0, "reload": "", "support": "handle"},
	"knife": {"reach": 0.64, "scale": 1.25, "pos": Vector3(0.0, -0.022, -0.082), "yaw_hip": 0.0, "kick_deg": 0.0, "slide_back": 0.0,
		"eject": "", "flash": 0.0, "ads_y": 0.0, "reload": "", "support": ""},
}

# Haltung der Hände mit Waffe, Finger: [Zeige-, Mittel-, Ring-, kleiner Finger, Daumen] (Krümmung 0..1)
const FINGERS_PISTOL_R := [0.3, 0.98, 1.0, 1.0, 0.28]
const FINGERS_PISTOL_L := [0.92, 0.95, 0.95, 0.95, 0.4]
const FINGERS_GRIP := [0.95, 0.97, 1.0, 1.0, 0.7]          # Faust um Schläger, Messer, Vorderschaft
const FINGERS_ROD := [0.78, 0.8, 0.82, 0.84, 0.5]          # Hand von unten um den Vorderschaft
const FINGERS_LONG_R := [0.3, 0.98, 1.0, 1.0, 0.3]

const AIM_SHIFT_LEGACY := Vector3(-0.145, 0.075, 0.05)      # Pistole: beim Zielen wandert die Waffe zur Bildmitte (Versatz zur Hüfte)
const SUPPORT_LEGACY := {"p": Vector3(-0.065, -0.235, -0.4), "r": Vector3(40, 10, -78), "c": 0.9}   # linke Hand umfasst die rechte von unten
## Stützhand relativ zum Marker `Support` (Waffen-Raum, X rechts, Y oben, −Z vorn): Mitte der Faust im Griff, Drehung in Grad
## als Ausrichtung der Handachsen: "rod" (Vorderschaft, Unterarm kommt von links), "vertical" (senkrechter Griff, Unterarm nach hinten links), "handle" (Schaft des Schlägers, Unterarm gerade nach hinten).
const SUPPORT_RIG := {
	"rod": {"x": Vector3(0, 0, -1), "z": Vector3(-0.9, -0.42, 0.0), "palm": Vector3(0, -0.032, -0.075)},
	"vertical": {"x": Vector3(0, 1, 0), "z": Vector3(-0.6, 0.0, 0.8), "palm": Vector3(0, -0.026, -0.08)},
	"handle": {"x": Vector3(0, 1, 0), "z": Vector3(0.0, 0.0, 1.0), "palm": Vector3(0, -0.026, -0.08)},
}

# --- Schläger (Pose in Kamerabildern: Ort der Hand, Richtung des Schlagkopfs, Richtung des Unterarms) ---
## Schlüssel: Zeit 0..1 des Hiebs. `d` zeigt vom Griff zum Kopf, `f` ist die Richtung, in die der Unterarm zeigt.
const BAT_READY := {"p": Vector3(0.24, -0.2, -0.43), "d": Vector3(0.28, 0.92, -0.18), "f": Vector3(-0.12, 0.08, -1.0)}
const BAT_KEYS := [
	{"t": 0.0, "p": Vector3(0.24, -0.2, -0.43), "d": Vector3(0.28, 0.92, -0.18), "f": Vector3(-0.12, 0.08, -1.0)},
	{"t": 0.28, "p": Vector3(0.34, -0.06, -0.3), "d": Vector3(0.55, 0.62, 0.56), "f": Vector3(-0.3, 0.1, -1.0)},      # ausholen, Kopf hinter die Schulter
	{"t": 0.46, "p": Vector3(0.16, -0.12, -0.5), "d": Vector3(0.06, 0.16, -1.0), "f": Vector3(-0.6, 0.0, -1.0)},      # Mitte des Hiebs: Kopf zeigt nach vorn
	{"t": 0.62, "p": Vector3(-0.1, -0.1, -0.56), "d": Vector3(-0.92, 0.2, -0.45), "f": Vector3(-0.4, 0.6, -0.6)},     # Schlagende links
	{"t": 0.8, "p": Vector3(-0.2, -0.04, -0.42), "d": Vector3(-0.9, 0.42, 0.1), "f": Vector3(0.1, 0.42, -0.9)},        # Nachschwung
	{"t": 0.9, "p": Vector3(0.02, -0.12, -0.43), "d": Vector3(-0.3, 0.85, -0.2), "f": Vector3(-0.3, 0.6, -0.7)},
	{"t": 1.0, "p": Vector3(0.24, -0.2, -0.43), "d": Vector3(0.28, 0.92, -0.18), "f": Vector3(-0.12, 0.08, -1.0)},
]
const KNIFE_READY := {"p": Vector3(0.22, -0.2, -0.4), "d": Vector3(-0.05, 0.62, -0.78), "f": Vector3(-0.62, 0.66, -0.1)}
const KNIFE_KEYS := [
	{"t": 0.0, "p": Vector3(0.22, -0.2, -0.4), "d": Vector3(-0.05, 0.62, -0.78), "f": Vector3(-0.62, 0.66, -0.1)},
	{"t": 0.3, "p": Vector3(0.27, -0.16, -0.3), "d": Vector3(-0.1, 0.8, -0.5), "f": Vector3(-0.62, 0.66, -0.1)},          # zurückziehen
	{"t": 0.42, "p": Vector3(0.1, -0.2, -0.66), "d": Vector3(-0.1, 0.18, -0.98), "f": Vector3(-0.62, 0.66, -0.1)},      # Stoß
	{"t": 0.6, "p": Vector3(0.14, -0.2, -0.58), "d": Vector3(-0.1, 0.3, -0.95), "f": Vector3(-0.62, 0.66, -0.1)},
	{"t": 1.0, "p": Vector3(0.22, -0.2, -0.4), "d": Vector3(-0.05, 0.62, -0.78), "f": Vector3(-0.62, 0.66, -0.1)},
]
const MELEE_BREATH := 0.006          # Waffe in Ruhe schwankt leicht
