class_name GoreBalance
extends RefCounted
## Stellwerte für Blut, Wunden und Trefferreaktionen (Auftrag 55, Strang „gore“). Zeiten in Sekunden (echte Zeit), Längen in m.
## Die alten Werte für Flecken und Einschüsse (Pool 40/60, Lebensdauer) stehen weiter in `CrimeBalance`; hier steht alles Neue.
## Blut ist Flüssigkeit und Flecken, nie Fleisch: keine Körperteile, kein Zerplatzen. `ENABLED = false` schaltet alle Neuerungen ab
## (dann bleibt das alte Verhalten aus Auftrag 54).

const ENABLED := true

# --- Stufen des Blutschalters (Pausenmenü: aus / wenig / viel) ---
const LEVEL_OFF := 0
const LEVEL_FEW := 1
const LEVEL_MANY := 2
const LEVEL_DEFAULT := LEVEL_MANY
const LEVEL_NAMES := ["aus", "wenig", "viel"]
## Wie viel von allem es je Stufe gibt (Obergrenzen der Pools und Anzahl der Tropfen werden damit mal genommen).
const LEVEL_SCALE := [0.0, 0.45, 1.0]
const SPLASH_SIZE_SCALE := [0.0, 0.7, 1.0]      # Größe der Spritzer und Flecken
## Ab welcher Stufe es eine Sorte gibt (0 = nie ausgeschaltet nur durch „aus“).
const MIN_LEVEL := {"drops": 1, "puddle": 1, "trail": 1, "wounds": 1, "vehicle": 1, "walls": 2, "prints": 2, "soak": 2, "mist": 2}

# --- Obergrenzen der Pools (bei „viel“; Ringpuffer, der älteste weicht) ---
const POOL_MAX := {
	"stain": 40,       # Flecken am Boden (Treffer, Überfahren) – gleich wie `CrimeBalance.BLOOD_STAINS_MAX`
	"drop": 200,       # kleine Tropfen (gelandete Spritzer, Tropfspur)
	"puddle": 14,      # Lachen unter Verletzten und Toten
	"wall": 36,        # Spritzer an Wänden, Autos, Scheiben
	"print": 150,       # Fußabdrücke in Blut
	"vehicle": 24,     # Blut auf Fahrzeugen (alle zusammen)
	"wound": 36,       # Wunden auf Figuren (alle zusammen, `BodyWounds.MAX`)
}
const VEHICLE_BLOOD_PER_CAR := 6         # so viele Flecken trägt ein Fahrzeug höchstens
const WOUNDS_PER_PED := 8                # Wunden je Figur (die älteste weicht)
const PUDDLE_MAX_DIST := 90.0            # weiter weg als das wächst eine Lache nicht mehr weiter (spart Rechnung)

# --- Lebensdauer: bleiben `life` Sekunden stehen, verblassen dann in `fade` ---
const LIFE := {"stain": 70.0, "drop": 75.0, "puddle": 150.0, "wall": 100.0, "print": 90.0, "vehicle": 150.0}
const FADE := {"stain": 35.0, "drop": 30.0, "puddle": 60.0, "wall": 40.0, "print": 25.0, "vehicle": 60.0}
## Sichtweite je Sorte (m): weiter weg ist das Teil aus (Godot blendet es selbst weich aus).
const VIS_RANGE := {"stain": 70.0, "drop": 40.0, "puddle": 90.0, "wall": 55.0, "print": 30.0, "vehicle": 60.0, "wound": 35.0}
const DRY_TIME := 45.0                   # so lange dauert es, bis frisches Blut dunkel und matt ist
const COLOR_WET := Color(0.62, 0.035, 0.04)
const COLOR_DRY := Color(0.30, 0.055, 0.04)
const TICK := 0.1                        # Takt der Rechnung (alle Flecken, Spuren, Lachen): ein Rundlauf, keine Tweens
const PENDING_MAX := 160                 # so viele Tropfen sind gleichzeitig in der Luft (gedeckelt)
const LAND_PER_TICK := 16                # so viele Tropfen landen höchstens je Takt (der Rest im nächsten; vermeidet Spitzen)

## Bilder (`tools/build_blood.py`): Name im Code -> Datei in `assets/blood/`
const PICTURES := {
	"stain0": "fleck_0", "stain1": "fleck_1", "stain2": "fleck_2", "stain3": "fleck_3", "drop0": "tropfen_0", "drop1": "tropfen_1", "drop2": "tropfen_2",
	"dash0": "strich_0", "dash1": "strich_1", "puddle0": "lache_0", "puddle1": "lache_1", "puddle2": "lache_2", "spray0": "wand_0", "spray1": "wand_1",
	"spray2": "wand_2", "sole_l0": "sohle_l_0", "sole_l1": "sohle_l_1", "sole_l2": "sohle_l_2", "sole_r0": "sohle_r_0", "sole_r1": "sohle_r_1",
	"sole_r2": "sohle_r_2", "fan0": "faecher_0", "fan1": "faecher_1", "burst0": "schwall_0", "burst1": "schwall_1", "step0": "tritt_0", "step1": "tritt_1", "track": "reifen", "smear0": "schmier_0", "smear1": "schmier_1",
}

# --- Spritzer ---
const DASH_FROM := 1.5                   # m/s waagerecht: schneller auftreffende Tropfen werden zu Strichen
const MIST_FROM := 0.5                   # ab dieser Menge steht kurz ein feiner Nebel am Treffer (ein Stich macht keinen)
const SMEAR_WIDTH := 0.24                # m: Schmierspur eines Kriechenden
const DROPS_PER_SPURT := 9               # Tropfen je Treffer (bei „viel“), landen als kleine Flecken
const DROP_SPEED_MIN := 1.4              # m/s
const DROP_SPEED_MAX := 4.2
const DROP_CONE := 0.55                  # Streuung der Richtung (0 = gerade)
const DROP_SIZE_MIN := 0.022             # Durchmesser m
const DROP_SIZE_MAX := 0.14
const WALL_SPLASH_RANGE := 2.4           # so weit hinter dem Treffer sucht der Strahl eine Wand/ein Auto
const WALL_SPLASH_SIZE := 0.73           # Durchmesser m
const WALL_SPLASH_CHANCE := 0.85         # Wahrscheinlichkeit je Treffer, wenn dahinter eine Fläche ist
const WALL_MIN_FACING := 0.25            # so frontal muss die Fläche zum Strahl stehen

# --- Lachen ---
const PUDDLE_START_R := 0.10             # Radius m am Anfang
const PUDDLE_R_WOUNDED := 0.42           # Endradius unter einem Verletzten am Boden
const PUDDLE_R_DEAD := 0.85              # unter einem Toten
const PUDDLE_GROW_TIME := 40.0           # so lange wächst sie bis zum Endradius
const PUDDLE_STILL_SPEED := 0.25         # m/s: wer langsamer ist als das, „liegt“ (Lache entsteht)
const PUDDLE_STILL_TIME := 1.2           # so lange muss er still liegen

# --- Tropfspur und Fußspuren ---
const TRAIL_STEP := 0.55                 # alle so viele m läuft ein Blutender einen Tropfen
const TRAIL_STEP_CRAWL := 0.35           # kriechend: dichter (Schmierspur)
const TRAIL_SIZE := 0.13
const PRINT_STRIDE := 0.62               # m zwischen zwei Abdrücken (zu Fuß)
const PRINT_STRIDE_RUN := 0.95
const PRINT_BLOOD_START := 1.0           # „Blut an den Sohlen“ nach dem Tritt in eine frische Lache
const PRINT_BLOOD_PER_STEP := 0.045      # so viel verbraucht ein Abdruck (nach gut zwanzig Schritten ist es weg)
const PRINT_WEAR := [0.72, 0.3]          # Blut an der Sohle: darüber satt und verschmiert, dazwischen klares Profil, darunter nur noch Kanten
const STEP_MIN_SIZE := 0.45              # m: erst eine so große, noch nasse Lache spritzt beim Reintreten auf
const STEP_WET := 0.55                   # so nass (Anteil der Trockenzeit) muss sie sein
const STEP_DROPS := 5                    # Tropfen, die ein Tritt herausschleudert (beim Rennen doppelt so viele)
const SLIP_LENGTH := 0.32                # m: Schmierer beim ersten Schritt aus der Lache (beim Rennen doppelt so lang)
const SLIP_WIDTH := 0.19
const SCUFF_CHANCE := 0.35                # so oft verwischt ein satter Abdruck nach vorn

# --- Schleifspur: ein blutender Körper rutscht über den Boden ---
const DRAG_STEP := 0.25                  # m je Stück
const DRAG_HIGH := 0.5                   # m: höher über dem Boden schleift nichts
const DRAG_WIDTH := 0.42

# --- Schwall einer Schrotladung (`Gore.blast`), Stärke = Anteil der Kugeln, die getroffen haben ---
const BLAST_MIN := 0.3                   # darunter bleibt es bei gewöhnlichen Spritzern
const BLAST_DROPS := 34
const BLAST_SPEED := Vector2(2.0, 8.5)   # m/s der Tropfen
const BLAST_CONE := 0.42
const BLAST_FAN := Vector2(1.15, 2.5)    # m: Breite und Länge des Fächers am Boden
const BLAST_WALL := 1.55                 # m: Schwall an der Wand
const BLAST_WALL_RANGE := 4.5
const PRINT_SIZE := Vector2(0.11, 0.28)  # Breite × Länge m
const PRINT_FRESH_MAX_AGE := 90.0        # Blut älter als das färbt keine Sohlen mehr
const PRINTS_PER_TICK := 3               # so viele Abdrücke entstehen höchstens je Takt (neue Flächen anzulegen kostet; vermeidet Spitzen)
const WALKERS_MAX := 12                  # so viele Läufer (Spieler und die nächsten Passanten) werden auf Spuren geprüft
const WALKER_RANGE := 28.0               # nur Passanten so nah am Spieler
const PLAYER_BLOODY_STEPS := 0.1         # so viel „Blut an den Händen“ bringt ein Tritt in eine Lache dem Spieler

# --- Wunden an der Figur (Radien der Körperteile in m, ohne Skalierung der Figur) ---
const BODY_RADIUS := {"head": 0.095, "chest": 0.16, "belly": 0.14, "arm": 0.045, "leg": 0.075}

# --- Blut auf dem Spieler (Ereignis `player_bloody`, `hands` baut den Hörer) ---
const PLAYER_BLOODY_SHOT_NEAR := 5.0     # Schuss aus so kurzer Entfernung bespritzt Hände
const PLAYER_BLOODY_SHOT := 0.45
const PLAYER_BLOODY_PUNCH := 0.25

# --- Verletzungen: Verbluten, Humpeln, Kriechen (alles in Sekunden und Gesundheitspunkten, `Balance.PED_HEALTH` = 55) ---
const BLEED_BELOW := 0.80                # wer nach einem Treffer unter so viel Gesundheit (Anteil) liegt, blutet
const BLEED_RATE := 0.45                 # Gesundheit je Sekunde (bei einer Wunde); jede weitere Wunde +40 %
const BLEED_RATE_PER_WOUND := 0.4
const BLEED_CLOT_ABOVE := 0.55           # wer über so viel Gesundheit (Anteil) hat, dessen Wunde gerinnt von selbst …
const BLEED_CLOT_TIME := 12.0            # … nach so vielen Sekunden (nur wenn er bis dahin nicht unter die Schwelle fällt)
const BLEED_EVENT_EVERY := 5.0           # `ped_bleeding` kommt beim Anfang und dann alle so viele Sekunden
const BLEED_ROLES := ["civil", "customer"]
const BLEED_FLEE_FACTOR := 0.6           # auf der Flucht blutet es langsamer (Wunde wird versorgt, Hand drauf)
const LIMP_SPEED := 0.42                 # Beintreffer: Tempo auf der Flucht (Anteil von FLEE_SPEED; Verletzte sonst 0,55)
const LIMP_SWAY := 0.075                 # rad: Schaukeln des Körpers beim Humpeln
const LIMP_DIP := 0.035                  # m: Absinken auf der kranken Seite
const TORSO_COLLAPSE_HEALTH := 0.3       # Rumpftreffer unter so viel Gesundheit (Anteil) werfen um
const CRAWL_SPEED := 0.42                # m/s Kriechen (Beintreffer unter `CrimeBalance.LEG_COLLAPSE_HEALTH`)
const CRAWL_TIME := 28.0                 # so lange kriecht jemand, dann bleibt er liegen
const CRAWL_STRIDE := 1.6                # s für einen vollen Armzug
const CRAWL_ROLES := ["civil", "customer"]
const ARM_NO_AIM_TIME := 2.4             # Polizist mit Treffer im Arm kann so lange nicht zielen
const DROP_PHONE_LIFETIME := 40.0        # ein fallengelassenes Handy bleibt so lange liegen
const DROPPED_MAX := 8                   # so viele fallengelassene Gegenstände gibt es gleichzeitig
const CRY_COOLDOWN := 4.0                # Hilferuf (Ereignis `ped_cry`) höchstens alle so viele Sekunden je Figur
const CRY_RANGE := 24.0                  # so weit hört man ihn (für Umstehende und Ton)
const CRY_SOUND := true                   # kurzer Schrei aus dem Code (`CryVoice`), ohne Wort
const CRY_VOLUME_DB := -4.0
const NEIGHBOUR_RANGE := 16.0            # so nah rennen Passanten beim Hilferuf eines Getroffenen mit weg
const NEIGHBOUR_FLEE_CHANCE := 0.7       # der Rest dreht sich nur nicht um (bleibt, wie er ist)
const NEIGHBOUR_DELAY_MAX := 0.7         # Reaktionszeit nach Abstand (s)
const SEED := 55021                      # fester Samen für alle Würfe dieses Strangs
