class_name WheelBalance
extends RefCounted
## Stellwerte des Auswahlrads (Auftrag 56, Strang hud).

const ENABLED := true
const HOLD_SECONDS := 0.17               # so lange muss die Taste gedrückt sein, bis das Rad aufgeht; kürzer = letzte Waffe
const TIME_SCALE := 0.15                 # so langsam läuft das Spiel bei offenem Rad (1 = normal)
const SLOW_TICKS := 240                  # Physikschritte je Spielsekunde in der Zeitlupe (sonst ruckelt sie), danach wieder der alte Wert
const DEAD_ZONE := 34.0                  # so weit muss die Maus aus der Mitte, bis ein Fach gewählt ist (Punkte)
const REACH := 120.0                     # weiter läuft der unsichtbare Zeiger nicht hinaus (kleiner = schnellerer Wechsel auf die andere Seite)
const SMOKE_SECONDS := 1.9               # Dauer der Handbewegung beim Joint
const JOINT_HEAL := 35.0                 # Gesundheit für einen Joint im Stehen

## Die Fächer im Uhrzeigersinn, das erste oben.
const GROUPS := [
	{"id": "handgun", "name": "Pistolen", "icon": "gun_shop"},
	{"id": "shotgun", "name": "Schrotflinte", "icon": "ammo"},
	{"id": "smg", "name": "Maschinenpistole", "icon": "ammo"},
	{"id": "consume", "name": "Verbrauch", "icon": "joint"},
	{"id": "fists", "name": "Hände", "icon": "fist"},
	{"id": "throw", "name": "Werfen", "icon": "throw"},
	{"id": "melee", "name": "Nahkampf", "icon": "hand"},
]

# Volle Balken in der Mitte des Rads
const FULL_DAMAGE := 100.0
const FULL_RATE := 11.0                  # Schüsse oder Schläge je Sekunde
const FULL_RANGE := 90.0                 # Meter
const FULL_REACH := 3.0                  # Meter, Nahkampf
