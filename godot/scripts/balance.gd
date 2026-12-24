class_name Balance
extends RefCounted
## Alle Stellschrauben des Spiels an einer Stelle. Preise in Euro, Mengen in Gramm, Zeiten in Sekunden (echte Zeit),
## Spielzeit in Stunden. Wer am Gefühl drehen will, ändert nur diese Datei.

# --- Start ---
const START_DIRTY := 350.0            # Auftrag 56: der Anfang ist knapp (vorher 1.250 €)
const START_CLEAN := 120.0
const START_GRAMS := 20
const START_JOINTS := 2
const START_HOUR := 18.7
const START_WEEKDAY := 4            # 0 Montag .. 6 Sonntag; 4 = Freitag
const WORLD_SEED := 20261215
const PRODUCT := "Gras"

# --- Zeit ---
const HOURS_PER_SECOND := 0.0125     # 1 Spielstunde = 80 s; ein Tag = 32 Minuten
const AUTOSAVE_SECONDS := 150.0

# --- Preise ---
const STREET_PRICE := 11.0           # fairer Preis je Gramm am Abend
const PRICE_BY_HOUR := [             # Faktor auf den Straßenpreis: [von Stunde, Faktor]
	[0.0, 1.25], [5.0, 1.1], [9.0, 0.95], [17.0, 1.0], [22.0, 1.2],
]
const PRICE_MIN := 5.0
const PRICE_MAX := 24.0
const PRICE_CHEAP := 0.8             # Knopf „billig“
const PRICE_EXPENSIVE := 1.35        # Knopf „teuer“
# Einkaufspreise, Bestand und Rabatte der Lieferanten: scripts/deal/suppliers.gd und deal_balance.gd (Auftrag 56)

# --- Kunden ---
const CUSTOMER_IDENTITIES := 24      # so viele feste Kundenfiguren gibt es (Namen und Typen in scripts/deal/clients.gd)
const CUSTOMER_MAX_BY_PHASE := {"day": 2, "evening": 3, "night": 4}
const CUSTOMER_SPAWN_BY_PHASE := {"day": 55.0, "evening": 28.0, "night": 18.0}   # Sekunden bis zum nächsten Kunden
const CUSTOMER_WAIT_MIN := 110.0     # so lange wartet einer am Spot
const CUSTOMER_WAIT_MAX := 190.0
const WANT_FACTOR_MIN := 0.9         # Preisvorstellung relativ zum fairen Preis
const WANT_FACTOR_MAX := 1.25
const TRUST_MAX := 10
const TRUST_PRICE_BONUS := 0.025     # je Vertrauenspunkt zahlt ein Stammkunde so viel mehr
const TRUST_SPAWN_WEIGHT := 0.5      # je Vertrauenspunkt so viel mehr Gewicht bei der Auswahl
const TRUST_FAIR_RATIO := 1.05       # bis zu diesem Verhältnis zum fairen Preis gilt es als fair
const TRUST_GREEDY_RATIO := 1.2      # darüber zählt es als gierig
const SPOT_RADIUS := 3.2             # so nah muss man am Kunden sein, um ihn anzusprechen
const TALK_DISTANCE := 3.0

# --- Polizei ---
const COP_COUNT := 2
const COP_PATROL_SPEED := 1.4
const COP_CHASE_SPEED := 6.6         # knapp unter dem Rennen des Spielers (7,4)
const COP_VIEW_DISTANCE := 24.0
const COP_VIEW_ANGLE := 58.0         # Grad nach links und rechts
const COP_EYE_HEIGHT := 1.6
const SALE_SEEN_ATTENTION := 45.0
const SALE_SEEN_CLOSE_BONUS := 30.0  # Aufschlag, wenn der Verkauf näher als CLOSE_DISTANCE passiert
const CLOSE_DISTANCE := 9.0
const FIGHT_SEEN_ATTENTION := 35.0
const ATTENTION_ALERT := 70.0        # ab hier rufen sie und laufen dir nach
const ATTENTION_CHASE_END := 30.0    # darunter geben sie auf
const ATTENTION_DECAY := 1.5         # je Sekunde, wenn niemand schaut
const ATTENTION_DECAY_CHASE := 6.0   # je Sekunde auf der Flucht, solange sie dich nicht sehen
const ATTENTION_SEEN_CHASE := 85.0   # sehen sie dich auf der Flucht, fällt der Wert nie unter diesen
const ARREST_DISTANCE := 1.25
const ARREST_MONEY_SHARE := 0.25     # so viel Schwarzgeld wird eingezogen
const ARREST_MONEY_MIN := 100.0
const ARREST_FADE := 2.4

# --- Kampf ---
const HEALTH_MAX := 100.0
const HEALTH_REGEN_DELAY := 8.0      # Sekunden ohne Treffer, dann Erholung
const HEALTH_REGEN_PER_SECOND := 2.0
const PUNCH_DAMAGE := 22.0
const PUNCH_COOLDOWN := 0.5
const PUNCH_REACH := 1.9
const PUNCH_WHIFF := 0.08          # Schlag ins Leere: so lange (s) braucht man länger bis zum nächsten (Auftrag 67, nur neue Schläge)
const PUNCH_LUNGE := 0.7           # so weit (m) geht man höchstens mit einem Schritt in den Schlag (Auftrag 56)
const PUNCH_STAND := 1.0           # bis auf diesen Abstand (m, Mitte zu Mitte)
const PUNCH_SLIDE_TIME := 0.12     # so lange rutscht jemand nach einem Treffer weg (Weg je Schlag in `HandFight.STRIKES`)
## Spaziergang mit Richtung (siehe `Pedestrian._wander_angle`): Passanten gehen Straßen entlang, statt zufällig umzukehren.
const WANDER_PURPOSE := true
const WANDER_CANDIDATES := 5              # so viele Richtungen werden verglichen
const WANDER_TURN := 1.0                  # rad: so weit weichen sie von ihrer bisherigen Richtung ab (±)
const WANDER_TURN_COST := 4.0             # m Abzug je rad Abbiegen (bevorzugt geradeaus)
const WANDER_UTURN_CHANCE := 0.12         # Wahrscheinlichkeit, dass die letzte Richtung eine Kehrtwende ist
const PED_HEALTH := 55.0
const PED_PUNCH_DAMAGE := 9.0
const PED_PUNCH_REACH := 1.5
const PED_PUNCH_COOLDOWN := 1.5
const BLOCK_REDUCTION := 0.75        # Deckung fängt so viel Schaden ab (Blick auf den Angreifer)
const TEMPER_FIGHT := 0.34           # Anteil der Passanten, die zurückschlagen (Auftrag 63: jeder Dritte)
const TEMPER_FLEE := 0.38            # Anteil, der flieht; der Rest gafft (und geht nach dem zweiten Schlag auch)
# Wer sich wehrt (Auftrag 63, docs/schlaegerei.md)
const FIGHTER_TOUGH := 0.5           # so viel Schaden eines Faustschlags kommt bei ihm an: fünf Schläge statt drei
const FIGHT_FIRST := 0.3             # s bis zum ersten Gegenschlag (er kommt erst näher)
const FIGHT_AGAIN := [0.75, 1.35]    # s zwischen zwei Schlägen
const FIGHT_WINDUP := 0.27           # s Ausholen (Schulter zurück), sichtbar, bevor der Arm losgeht
const FIGHT_IMPACT := 0.32           # s vom Losgehen des Arms bis zum Treffer
const FIGHT_FLINCH := 2.2            # s: ein Treffer unterbricht das Ausholen höchstens einmal in dieser Zeit
const FIGHT_CROSS := 0.4             # Anteil harter Schläge …
const FIGHT_CROSS_MULT := 1.35       # … und ihr Schaden
const FIGHT_LEAVE := 15.0            # m: so weit läuft er hinterher, dann ist es gut
const FIGHT_GIVE_UP := 0.32          # Anteil der Gesundheit: darunter gibt er auf (Hände hoch) oder läuft weg
const FIGHT_STUBBORN := 0.25         # Anteil, der bis zum Umfallen weitermacht
const FIGHT_VS_GUN := 0.05           # Anteil, der auch vor einer gezogenen Schusswaffe nicht wegläuft
const FIGHT_VS_BLADE := 0.45         # dasselbe bei Messer, Schläger und Flasche
const FIGHT_TURNS := 0.45            # s zwischen den Schlägen zweier Leute: nie treffen zwei im selben Augenblick
const FLEE_TIME := 10.0
const GAWK_TIME := 9.0

# --- Sterben ---
const JOINT_HEALTH := 0.35
const DIZZY_TIME := 6.0
const DIZZY_SPEED := 0.72
const DOWN_TIMEOUT := 20.0
const GIVE_UP_HOURS := 6.0
const GIVE_UP_MONEY_SHARE := 0.30
const GIVE_UP_MONEY_MIN := 100.0

# --- Physik: Gegenstände (RigidBody3D, schlafen bis zur Berührung) ---
const PROP_ACTIVATE_RADIUS := 45.0   # nur so nah am Spieler gibt es Körper; weiter weg bleibt es ein MultiMesh
const PROP_DEACTIVATE_RADIUS := 62.0
const PROP_MAX_ACTIVE := 90          # Obergrenze gleichzeitiger Körper (Draw Calls: je einer)
const FRONT_REACH := 2.8                 # so nah am Spieler (m) werden Stühle und Tische der Lokale zu Körpern (Auftrag 56) …
const FRONT_LOOKAHEAD := 0.6         # … unterwegs um den Weg dieser Sekunden weiter (Auto)
const FRONT_KEEP := 25.0             # verrückte bleiben bis hierhin Körper, danach nur noch Bild
const PROP_SPECS := {                # Masse (kg), Reibung, Sprungkraft, Verkleinerung der Form gegenüber dem Modell
	"bin240": {"mass": 18.0, "friction": 0.4, "bounce": 0.12, "shrink": Vector3(0.92, 0.97, 0.92)},
	"litter": {"mass": 12.0, "friction": 0.4, "bounce": 0.12, "shrink": Vector3(0.9, 0.97, 0.9)},
	"litter_park": {"mass": 22.0, "friction": 0.5, "bounce": 0.1, "shrink": Vector3(0.9, 0.97, 0.9)},
	"chair": {"mass": 4.5, "friction": 0.55, "bounce": 0.1, "shrink": Vector3(0.9, 0.98, 0.9)},
	"table": {"mass": 9.0, "friction": 0.55, "bounce": 0.1, "shrink": Vector3(0.95, 0.98, 0.95)},
	"veh_bike": {"mass": 14.0, "friction": 0.5, "bounce": 0.08, "shrink": Vector3(0.7, 0.98, 0.95)},
	"planter": {"mass": 55.0, "friction": 0.7, "bounce": 0.05, "shrink": Vector3(0.95, 0.98, 0.95)},
	"planter2": {"mass": 45.0, "friction": 0.7, "bounce": 0.05, "shrink": Vector3(0.95, 0.98, 0.95)},
	"cone": {"mass": 3.0, "friction": 0.6, "bounce": 0.2, "shrink": Vector3(0.85, 0.98, 0.85)},
	"aframe": {"mass": 7.0, "friction": 0.55, "bounce": 0.1, "shrink": Vector3(0.95, 0.98, 0.95)},
	"crate": {"mass": 14.0, "friction": 0.6, "bounce": 0.08, "shrink": Vector3(1.0, 1.0, 1.0)},
	"fruitcrate": {"mass": 7.0, "friction": 0.7, "bounce": 0.05, "shrink": Vector3(0.98, 0.95, 0.98)},
	"bottle": {"mass": 0.4, "friction": 0.35, "bounce": 0.25, "shrink": Vector3(1.0, 1.0, 1.0)},
}
const PUSH_SHARE := 0.85             # so viel von der Geschwindigkeit des Spielers übernimmt ein angerempelter Körper je Schritt
const PUSH_HEAVY_MASS := 60.0        # ab dieser Masse wird das Schieben deutlich zäher
const PUSH_MAX_DV := 0.9             # größter Geschwindigkeitszuwachs eines Körpers durch einen Schritt des Spielers (m/s)
const PUSH_TORQUE := 0.35            # Hebelarm des Anrempelns (1 = am Berührpunkt, 0 = im Schwerpunkt): Gehen schiebt, Rennen kippt
const PUSH_HIT_HEIGHT := 0.8         # hohe Gegenstände trifft der Körper so weit oben (Anteil ihrer Höhe) …
const PUSH_HIP_Y := 0.95             # … aber nie höher als die Hüfte (m über dem Fuß des Gegenstands)
const PUSH_TIP_SPEED := [4.0, 6.5]   # m/s Annäherung: darunter (Gehen) greift der Stoß unten an, darüber (Rennen) oben
const PUNCH_PROP_SPEED := 5.5        # Geschwindigkeit, die ein Schlag einem leichten Gegenstand gibt
const PROP_SOUND_MIN_IMPACT := 1.6   # Geschwindigkeitsänderung (m/s), ab der ein Gegenstand klingt
const PROP_SOUND_RADIUS := 25.0

# --- Physik: Auto-Schaden ---
const CAR_DAMAGE_MIN_SPEED := 2.5     # m/s Aufprallgeschwindigkeit, darunter passiert nichts
const CAR_DAMAGE_PER_MS := 4.2        # Schaden (0 bis 100) je m/s über der Schwelle: 50 km/h gegen die Wand ≈ 50, 100 km/h ≈ 100
const CAR_DAMAGE_COOLDOWN := 0.3      # Sekunden zwischen zwei Schadensfällen
const CAR_PROP_MASS_RATIO := 0.2      # ein Körper zählt voll als Hindernis, wenn er mindestens so viel vom Autogewicht hat
const CAR_POWER_MIN := 0.45           # Motorleistung bei 100 Schaden (Anteil)
const CAR_PULL_STEER := 0.06          # Lenkeinschlag (rad), mit dem das Auto bei Schaden und vollem Tempo zur Seite zieht
const CAR_HOOD_FROM := 25.0           # Schaden vorn ab dem sich die Haube aufbiegt (voll bei 100)
const CAR_LIGHT_FLICKER_FROM := 40.0  # Schaden vorn: ein Scheinwerfer flackert
const CAR_LIGHT_LEFT_OUT := 70.0      # linker Scheinwerfer fällt aus
const CAR_LIGHT_RIGHT_OUT := 90.0     # rechter Scheinwerfer fällt aus
const CAR_SMOKE_FROM := 60.0          # ab diesem Gesamtschaden qualmt die Haube
const CAR_SMOKE_HEAVY := 85.0         # dichter, dunkler Rauch
const CAR_DENT_MAX := 0.5             # größte Verschiebung eines Karosseriepunktes durch Beulen (m)
const CAR_BODY_PITCH := 0.004         # Nicken des Aufbaus je m/s² Längsbeschleunigung (rad): 1 g Bremsen ≈ 2 Grad, zusätzlich zur Federung
const CAR_BODY_ROLL := 0.0035         # Wanken je m/s² Querbeschleunigung (rad)
const CAR_BODY_HEAVE := 0.004         # Einfedern (m) je m/s² senkrechter Beschleunigung (Bordstein, Landung)
const CAR_BODY_MAX_TILT := 0.06       # größter Neigungswinkel des Aufbaus (rad)
const CAR_SHAKE_PER_DAMAGE := 0.012   # Kamerawackeln je Schadenspunkt

# --- Animationen: was Leute im Stehen tun (Verhalten selbst in idle_acts.gd) ---
const ACT_CIVIL_CHANCE := 0.30        # Chance, dass ein Passant nach einer Pause etwas tut (Bank, Wand, Zigarette, Telefon), statt weiterzugehen
const ACT_SIT_RADIUS := 24.0          # so weit läuft jemand zu einer freien Bank
const ACT_REACHED := 2.5             # weiter weg (m) setzt oder lehnt sich niemand mehr hin
const ACT_SEAT_APPROACH := 0.64       # Abstand der Standfläche vor der Sitzmitte (m); Beine der Bank liegen bis 0,27 m davor
const ACT_SIT_SLIDE := 0.9            # Sekunden, in denen die Figur an den Sitzplatz rückt (läuft mit Sitting_Enter)
const ACT_SIT_ENTER_WAIT := 1.5       # bis die Sitz-Animation ganz greift (Sitting_Enter 1,29 s plus Überblendung)
const ACT_SIT_EXIT_TIME := 1.25       # Sitting_Exit (1,0 s) plus Überblendung, danach darf die Figur wieder gehen
const SIT_HIPS_BACK := 0.33           # Sitting_Idle: Hüfte liegt so weit hinter dem Ursprung der Figur (gemessen)
const SIT_HIPS_UP := 0.54             # und so hoch über dem Boden
const SIT_JOINT_ABOVE_SEAT := 0.09    # Hüftgelenk über der Sitzfläche
const LEAN_WALL_RANGE := 3.2          # so nah muss eine durchgehende Wand sein
const LEAN_FEET_GAP := 0.32           # Abstand der Füße zur Wand (Kapsel 0,28 plus Luft)
const LEAN_BACK_DEPTH := 0.12         # Tiefe des Rückens hinter der Körperachse
const LEAN_SHOULDER_HEIGHT := 1.4     # Kippen um die Füße, bis der Rücken an der Wand liegt
const LEAN_TIME := 1.0                # Sekunden bis zum Anlehnen
const SMOKE_DRAG_TIME := 1.7          # Hand am Mund
const SMOKE_HOLD_MIN := 3.0           # Pause dazwischen
const SMOKE_HOLD_MAX := 6.5
const ANIM_FAR_DISTANCE := 65.0       # weiter weg lassen Figuren die Zusatzhaltungen (Hände, Unruhe) aus

# --- Ton ---
const MASTER_VOLUME_DB := -6.0
