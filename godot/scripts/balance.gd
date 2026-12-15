class_name Balance
extends RefCounted
## Alle Stellschrauben des Spiels an einer Stelle. Preise in Euro, Mengen in Gramm, Zeiten in Sekunden (echte Zeit),
## Spielzeit in Stunden. Wer am Gefühl drehen will, ändert nur diese Datei.

# --- Start ---
const START_DIRTY := 1250.0
const START_CLEAN := 320.0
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
const DEALER_PRICE := 7.0            # Hein verlangt je Gramm
const DEALER_PACK := 28              # Paketgröße in Gramm
const DEALER_PACK_MAX := 4           # so viele Pakete auf einmal

# --- Kunden ---
const CUSTOMER_IDENTITIES := 16      # so viele feste Kundenfiguren gibt es
const CUSTOMER_MAX_BY_PHASE := {"day": 2, "evening": 3, "night": 4}
const CUSTOMER_SPAWN_BY_PHASE := {"day": 55.0, "evening": 28.0, "night": 18.0}   # Sekunden bis zum nächsten Kunden
const CUSTOMER_WAIT_MIN := 110.0     # so lange wartet einer am Spot
const CUSTOMER_WAIT_MAX := 190.0
const CUSTOMER_AMOUNT_MIN := 1
const CUSTOMER_AMOUNT_MAX := 5
const WANT_FACTOR_MIN := 0.9         # Preisvorstellung relativ zum fairen Preis
const WANT_FACTOR_MAX := 1.25
const HAGGLE_TOLERANCE := 0.16       # bis so viel über der Vorstellung wird gehandelt
const HAGGLE_COUNTER := 1.06         # Gegenangebot relativ zur Vorstellung
const PATIENCE_MIN := 1
const PATIENCE_MAX := 3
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
const PED_HEALTH := 55.0
const PED_PUNCH_DAMAGE := 9.0
const PED_PUNCH_REACH := 1.5
const PED_PUNCH_COOLDOWN := 1.5
const BLOCK_REDUCTION := 0.75        # Deckung fängt so viel Schaden ab (Blick auf den Angreifer)
const TEMPER_FIGHT := 0.25           # Anteil der Passanten, die zurückschlagen
const TEMPER_FLEE := 0.40            # Anteil, der flieht; der Rest gafft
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

# --- Ton ---
const MASTER_VOLUME_DB := -6.0
