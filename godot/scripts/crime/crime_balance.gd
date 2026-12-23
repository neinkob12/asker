class_name CrimeBalance
extends RefCounted
## Stellwerte für Waffen, Überfälle, Blut und die bewaffnete Polizei (Auftrag 54, Teil „Überfälle“). Die Werte einer Waffe
## selbst stehen in `WeaponDefs`. Zeiten in Sekunden (echte Zeit), Spielzeit in Stunden.

# --- Waffen und Munition ---
const AMMO_RESERVE_START := 48           # Schuss in Reserve, wenn `--pistol` oder der Händler die Waffe gibt
const WEAPON_SEED := 8815                # fester Samen für die Streuung (Prüfskripte stellen Schüsse nach)

# --- Trefferzonen ---
const ARM_MULT := 0.65                 # Treffer in den Arm: Anteil des Rumpfschadens (Auftrag 65)
const LYING_PUSH := 1.3               # Stoß auf einen Liegenden (N·s) je Schadenspunkt der Waffe, zwischen MIN und MAX
const LYING_PUSH_MIN := 24.0
const LYING_PUSH_MAX := 65.0
const ZONE_MULT := {"head": 2.6, "torso": 1.0, "legs": 0.6}
const ZONE_HEAD_FROM := 1.46             # Trefferhöhe (m, auf Körpergröße 1 umgerechnet) ab der es der Kopf ist
const ZONE_LEGS_BELOW := 0.86

# --- Blut und Einschüsse ---
const BLOOD_STAINS_MAX := 40
const BULLET_HOLES_MAX := 60
const STAIN_LIFETIME := 70.0             # so lange bleibt ein Fleck stehen, dann verblasst er
const STAIN_FADE := 35.0                 # Dauer des Verblassens
const SPURT_PARTICLES := 14
const EFFECT_POOL := 6                   # Teilchenquellen je Art, die der Reihe nach benutzt werden
const BLOOD_VIGNETTE := 0.55             # Stärke des roten Bildrands bei einem Treffer auf den Spieler

# --- Passanten ---
const THREAT_RANGE := 11.0               # so nah muss man zielen, damit jemand die Hände hebt
const THREAT_RANGE_CLERK := 14.0
const THREAT_TIME_MIN := 3.0             # so lange hält ein Passant die Hände hoch (oder duckt sich), dann rennt er
const THREAT_TIME_MAX := 6.0
const THREAT_DUCK_SHARE := 0.4           # Anteil, der sich duckt statt die Hände zu heben
const THREAT_RELEASE := 1.6              # so lange nicht mehr gezielt, dann beruhigt sich der Bedrohte
const PANIC_DELAY_MAX := 0.5             # Reaktionszeit der Umstehenden nach einem Schuss (je nach Abstand)
const WOUNDED_SPEED := 0.55              # Tempo Verletzter auf der Flucht (Anteil)
const LEG_COLLAPSE_HEALTH := 0.5         # Beintreffer unter so viel Gesundheit (Anteil) werfen um
const DEAD_LINGER := 90.0                # so lange liegt ein Toter, dann steht an anderer Stelle ein neuer Passant
const BODY_BLOOD_SIZE := 1.1             # Fleck unter einem Toten (m)

# --- Überfall ---
const ROBBERY_RANGE := 9.0               # so nah am Verkäufer
const ROBBERY_TIME := 8.0                # so lange dauert das Leeren der Kasse höchstens, wenn der Verkäufer schon hinter der Theke steht
const ROBBERY_ALARM_DELAY := 2.5         # nach so vielen Sekunden löst der Verkäufer den Alarm aus
const ROBBERY_AIM_ANGLE := 28.0          # Grad: so weit darf der Blick vom Verkäufer abweichen
const ROBBERY_AIM_MOVING := 16.0         # Grad mehr Spielraum, solange die Kassenkraft zur Kasse geht oder sie öffnet
const ROBBERY_GRACE := 0.7               # Waffe weg oder zu weit fort: nach so vielen Sekunden ist der Überfall vorbei
const ROBBERY_LOOK_AWAY := 3.0           # mit der Waffe in der Hand darf man so lange wegsehen, der Verkäufer zögert nur
const ROBBERY_HESITATE := 0.18           # Tempo des Verkäufers, solange man wegsieht
const ROBBERY_SHOT_RANGE := 14.0         # so nah gilt ein Schuss dem Laden (Warnschuss, Polizei)
const ROBBERY_PARTIAL := 0.5             # Abbruch: Anteil der Beute, die schon im Beutel ist (mal Fortschritt)
const ROBBERY_PARTIAL_MIN := 0.25        # unter diesem Fortschritt gibt es gar nichts
const LOCKOUT_HOURS := 6.0               # Spielstunden, bis derselbe Laden wieder ausgeraubt werden kann
const LOCKOUT_ABORT_HOURS := 2.0
const CLERK_RELEASE := 3.5               # so lange nach dem Überfall bleiben die Hände oben
## Beute je Art [von, bis] in €; unbekannte Arten nehmen "default"; Arten in `NOT_ROBBABLE` nie.
const LOOT := {
	"kiosk": [300.0, 600.0], "buedchen": [300.0, 600.0], "spaeti": [300.0, 600.0], "supermarkt": [600.0, 1000.0],
	"baeckerei": [300.0, 500.0], "apotheke": [600.0, 1000.0], "tabak": [300.0, 600.0], "kneipe": [300.0, 600.0],
	"imbiss": [300.0, 500.0], "cafe": [300.0, 500.0], "friseur": [300.0, 450.0], "kleidung": [400.0, 800.0],
	"elektro": [700.0, 1000.0], "default": [300.0, 700.0],
	# Arten aus godot/data/shop_kinds.json, die man betreten kann
	"doener": [300.0, 500.0], "pizzeria": [300.0, 500.0], "nudel": [300.0, 500.0], "bar": [300.0, 600.0],
	"waschsalon": [300.0, 400.0],
}
## Kasse (Auftrag rob2): die Kassenkraft geht an die Kasse, öffnet sie und legt die Beute auf den Tresen; der Spieler
## sammelt sie ein, sobald er in `TILL_PICK_RANGE` steht (automatisch), liegt sie länger als `TILL_PILE_LIFETIME`, ist sie weg.
const TILL_REACH := 0.9                  # so nah an der Kasse gilt der Verkäufer als angekommen (m)
const TILL_WALK_MAX := 8.0               # länger als so viele Sekunden zu Fuß: die Kassenkraft steht direkt an der Kasse
const TILL_OPEN_TIME := 1.4              # so lange dauert das Öffnen der Kasse (s), dann liegt das Geld auf dem Tresen
const TILL_PICK_RANGE := 2.5             # so nah muss der Spieler am Geld stehen, um es einzustecken (m)
const TILL_PILE_LIFETIME := 60.0         # so lange liegt das Geld auf dem Tresen, danach ist es weg (s)
const NOT_ROBBABLE := ["bank", "sparkasse", "post"]
const NOT_ROBBABLE_IDS := ["buedchen", "hein"]   # Heins Büdchen wird nicht überfallen (Hein ist der Lieferant des Spielers)
const WALLET_REACH_TIME := 0.8           # Ausrauben: so lange greift die Figur in die Jacke, dann hält sie die Geldbörse hin (s)
const ROBBERY_AIM_HOLD := 0.35           # so lange muss die Waffe auf den Verkäufer zeigen, bis es losgeht

# --- Verbrechen und Polizei ---
## Verbrechen: wie viel Aufmerksamkeit ein von der Polizei gesehenes (`seen`) oder gehörtes (`heard`, im Abstand `radius`)
## Verbrechen bringt. `hostile`: die Streife greift zur Waffe, wenn sie es mitbekommt.
const CRIMES := {
	"shot_loud": {"seen": 60.0, "heard": 55.0, "radius": 65.0, "hostile": true, "text": "Schüsse!"},   # Revolver, Schrotflinte (Auftrag 55)
	"shot": {"seen": 60.0, "heard": 45.0, "radius": 45.0, "hostile": true, "text": "Schüsse!"},
	"kill": {"seen": 100.0, "heard": 70.0, "radius": 60.0, "hostile": true, "text": "Jemand wurde getötet!"},
	"run_over": {"seen": 60.0, "heard": 0.0, "radius": 0.0, "hostile": false, "text": "Eine Streife hat gesehen, wie du jemanden angefahren hast."},
	"robbery": {"seen": 100.0, "heard": 0.0, "radius": 0.0, "hostile": true, "text": "Überfall!"},
	"car_theft": {"seen": 45.0, "heard": 0.0, "radius": 0.0, "hostile": false, "text": "Eine Streife hat den Autodiebstahl gesehen."},
	"bike_theft": {"seen": 28.0, "heard": 0.0, "radius": 0.0, "hostile": false, "text": "Eine Streife hat gesehen, wie du ein Rad klaust."},
	"assault": {"seen": 35.0, "heard": 0.0, "radius": 0.0, "hostile": false, "text": "Eine Streife hat die Schlägerei gesehen."},
	"robbery_ped": {"seen": 55.0, "heard": 0.0, "radius": 0.0, "hostile": true, "text": "Jemand wird auf der Straße überfallen!"},    # Auftrag 55 (`actions`): Passant ausgeraubt
	"pickpocket": {"seen": 20.0, "heard": 0.0, "radius": 0.0, "hostile": false, "text": "Eine Streife hat einen Taschendiebstahl gesehen."},
}
const DRAWN_SEEN_PER_SECOND := 25.0      # Aufmerksamkeit je Sekunde, wenn eine Streife die gezogene Waffe sieht
const HOSTILE_HOLD := 14.0               # so lange bleibt die Streife bewaffnet in Alarmbereitschaft, nachdem der Anlass vorbei ist
const ALARM_HOLD := 90.0                 # so lange läuft ein Alarm (Streife kommt zur Tür)
const COP_FIRE_RANGE := 38.0               # Auftrag 55 police2: weiter (war 30)
const COP_STANDOFF := 12.0               # näher als das kommen sie nur, um festzunehmen; sie bleiben stehen und zielen
const COP_WARN_TIME := 0.9               # rufen und zielen, ehe der erste Schuss fällt
const COP_FIRE_INTERVAL := 0.85
const COP_DAMAGE := 13.0
const COP_HIT_NEAR := 0.74               # Trefferchance auf kurze Distanz (≤ HIT_NEAR_DIST)
const COP_HIT_FAR := 0.17                # Trefferchance in COP_FIRE_RANGE
const COP_HIT_NEAR_DIST := 5.0
const COP_HIT_SPRINT := 0.55             # Faktor, wenn der Spieler rennt
const COP_HIT_MOVE := 0.8                # Faktor, wenn er geht
const COP_HIT_COVER := 0.6               # Faktor, wenn er in Deckung ist (rechte Maustaste, ohne Waffe)
const COP_HIT_VEHICLE := 0.68            # Faktor im Auto oder auf dem Rad
const OFFICER_HEALTH_FACTOR := 1.8           # Schutzweste: Beamte halten so viel mehr aus als Passanten (1,0 = wie vorher)
const COP_SEED := 4093
const REINFORCE_MAX := 10                # Beamte insgesamt (Streife und Verstärkung zusammen)
const REINFORCE_BATCH := 3
const REINFORCE_DELAY := 3.5             # so lange nach dem Anlass kommt die Verstärkung an den Kartenrand
const REINFORCE_COOLDOWN := 10.0
const REINFORCE_RETURN := 14.0           # nach Ende der Verfolgung gehen sie so lange später zurück zum Rand und sind weg
const REINFORCE_EDGE := 190.0            # Abstand der Einstiegspunkte vom Spieler (Auftrag 56, vorher von der Kartenmitte)

# --- Autodiebstahl ---
const OWNER_CHANCE := 0.5                # so oft kommt ein Besitzer wütend angerannt
const OWNER_RADIUS := 45.0
const OWNER_SEED := 6151

# --- Waffenhändler ---
const DEALER_POS := Vector3(-88.7, 0.0, 8.9)    # ruhige Seitenstraße im Westen (wird auf die Navigationsfläche gesetzt)
const DEALER_NAME := "Zapp"                     # erfundener Name
const DEALER_SEED := 77013
const DEALER_STARTER_RESERVE := 12              # Schuss in Reserve beim Kauf der Pistole (das Magazin ist voll)
