class_name CarjackBalance
extends RefCounted
## Stellwerte für den Autoraub (Auftrag 55, Strang „carjack“): Fahrer-Typen, Ringkampf, Bedrohen, Zeugen. Zeiten in Sekunden
## (echte Zeit), Strecken in Metern, Tempo in m/s. Beschreibung und Bedienung: docs/autoraub.md.

## Hauptschalter. Aus: Der Verkehr verhält sich wie vorher (der Fahrer steigt aus und ist sauer), geparkte Autos bleiben folgenlos.
const ENABLED := true

# --- Fahrer-Typen: Anteile (Summe 1), fest aus dem Samen des Fahrzeugs ---
const TYPE_SALT := 0x2c9277b5            # wird mit dem Fahrzeug-Samen vermischt (anderer Würfel als Lack und Modell)
const TYPE_SHARES := [
	["scared", 0.30],                    # ängstlich: steigt aus, flieht, ruft die Polizei
	["angry", 0.30],                     # wütend: will das Auto zurück, zerrt den Dieb heraus
	["fighter", 0.15],                   # Kämpfer: zerrt UND schlägt zu
	["armed", 0.05],                     # bewaffnet: zieht eine Waffe und schießt
	["frozen", 0.20],                    # erstarrt: Hände hoch, wartet
]
const TYPE_NAMES := {"scared": "Ängstlich", "angry": "Wütend", "fighter": "Kämpfer", "armed": "Bewaffnet", "frozen": "Erstarrt"}
const WITNESS_SEED := 70421              # fester Samen für die Würfe der Zeugen (Typ, Anruf)

# --- Bewegen und Aufgeben ---
const RUN_SPEED := 5.6                   # so schnell rennt ein wütender Fahrer hinterher (der Spieler sprintet mit 7,4 m/s)
const SEE_DISTANCE := 20.0               # so weit sieht ein Fahrer den Dieb und bleibt dran
const REACT_TIME := 0.9                 # erst starrt der Wütende dem Dieb nach, dann rennt er los (wer sofort Gas gibt, ist weg)
const GIVE_UP_TIME := 3.5                # so lange darf der Dieb weiter weg sein (SEE_DISTANCE), dann gibt er auf
const CASE_MAX_TIME := 60.0              # spätestens dann ist der Fall zu Ende
const RETARGET_EVERY := 0.25             # so oft stellt der Verfolger sein Ziel neu ein
const FLEE_FAR := 38.0                   # Fliehende gelten ab diesem Abstand als entkommen
const FLEE_KEEP_AWAY := 60.0             # so weit läuft ein Fliehender mindestens weg (Pedestrian.flee_min), auch über Bordsteine und nach Ablauf der Fluchtzeit
const FLEE_MAX := 14.0                   # oder nach so vielen Sekunden Flucht

# --- Rauszerren (Ringkampf im Auto) ---
const GRAB_REACH := 1.9                  # so nah an der Fahrertür packt der Wütende zu
const GRAB_MAX_SPEED := 3.8              # schneller als das (m/s) kann er sich nicht festhalten
const GRAB_START := 0.40                 # Anfangsstand des Balkens (0 verloren, 1 gewonnen)
const GRAB_PULL_RATE := 0.20             # Balken sinkt so viel je Sekunde, wenn der Fahrer zieht
const GRAB_ESCALATE := 0.06              # er zieht je Sekunde Ringkampf um diesen Anteil stärker
const GRAB_PRESS := 0.075                # Gewinn je Tastendruck (Leertaste oder E)
const GRAB_PUNCH := 0.20                 # Gewinn je Faustschlag auf den Fahrer
const GRAB_SHOT := 0.50                  # Gewinn je Schuss auf den Fahrer
const GRAB_MAX_TIME := 14.0              # danach hat der Fahrer gewonnen
const GRAB_DRAG := 2.4                   # Dämpfung des Autos je Sekunde, solange der Fahrer sich festhält (kein Wegfahren)
const GRAB_PULL_BY_TYPE := {"angry": 1.0, "fighter": 1.25}   # Stärke des Fahrers je Typ
const GRAB_PUNCH_COOLDOWN := 0.5         # so oft kann der Spieler aus dem Auto schlagen
const FIGHTER_HIT_EVERY := 1.3           # der Kämpfer schlägt so oft durch das Fenster
const FIGHTER_HIT_DAMAGE := 8.0          # Schaden je Schlag auf den Spieler (Deckung gibt es im Auto nicht)
const FIGHTER_HIT_PUSH := 0.07           # und er zieht den Balken zusätzlich um so viel zurück
const WIN_DAMAGE := 8.0                  # Schaden am Fahrer, wenn der Spieler gewinnt (er taumelt und rennt weg)
const SHOT_DAMAGE := 28.0                # Schaden eines Schusses auf den Fahrer (wie die Pistole)
const PULL_DAMAGE := 12.0                # Schaden für den Spieler, wenn er herausgezerrt wird
const PULL_STUN := 1.1                   # so lange kann er danach nichts tun (Taumeln)
const PULL_FLASH := 0.6                  # roter Blitz am Bildrand
const OWNER_MIN := 1.6                   # so lange (mindestens) brüllt er, ehe er einsteigt
const OWNER_AFTER_PULL := 5.0            # spätestens nach so vielen Sekunden steigt er ein
const OWNER_DRIVE_AWAY := 5.0            # so lange fährt er dann davon, bevor das Auto aus der Welt ist
const REGRAB_PROGRESS := 0.30            # steigt der Spieler zu früh wieder ein, startet der Balken so tief

# --- Bewaffneter Fahrer ---
const ARMED_WEAPON_NAME := "Schreckschuss-Revolver „Domspatz“"   # erfundener Name
const ARMED_DAMAGE := 10.0               # Schaden je Treffer
const ARMED_WARN := 1.0                  # so lange zielt er, ehe der erste Schuss fällt
const ARMED_INTERVAL := 1.3              # Sekunden zwischen den Schüssen
const ARMED_RANGE := 24.0                # weiter schießt er nicht
const ARMED_GIVE_UP := 34.0              # und ab dieser Entfernung gibt er auf
const ARMED_HIT_NEAR := 0.55             # Trefferchance auf kurze Distanz
const ARMED_HIT_FAR := 0.06
const ARMED_HIT_NEAR_DIST := 4.0
const ARMED_HIT_VEHICLE := 0.5           # Faktor, wenn der Spieler im Auto sitzt
const ARMED_LOUDNESS := 55.0             # so weit hört man den Schuss (Passanten rennen weg)
const ARMED_SEED := 3319

# --- Bedrohen (mit gezogener Waffe zielen, bevor man das Auto nimmt) ---
const THREAT_RANGE := 16.0               # so nah darf das Auto sein
const THREAT_HOLD := 0.5                 # so lange muss der Blick auf dem Auto bleiben
const THREAT_LOST := 2.5                 # so lange darf die Waffe weg sein, ehe die Lage kippt
const HELD_HANDS_MAX := 20.0             # so lange halten die Hände oben, ohne dass etwas passiert
const AIM_MEMORY := 0.4                  # so lange zählt ein kurzer Blick daneben nicht

# --- Zeugen am geparkten Auto ---
const WITNESS_RADIUS := 25.0
const WITNESS_EYE := 1.5                 # Augenhöhe des Zeugen für die Sichtlinie
const GAWK_ENABLED := true               # Schalter: Passanten schauen dem Dieb am fahrenden Auto nach
const GAWK_RADIUS := 15.0
const GAWK_MAX := 3
const GAWK_CHANCE := 0.6
const WITNESS_MAX := 3                   # so viele Zeugen reagieren höchstens
const CALL_DELAY := 3.0                  # so lange nach dem Klau ruft jemand die Polizei an
const CALL_ATTENTION := 18.0             # Aufmerksamkeit, die ein Anruf bringt
const CALL_CHANCE := {"scared": 1.0, "angry": 0.5, "fighter": 0.3, "frozen": 0.7, "armed": 0.0}   # Anteil, der anruft
const FROZEN_HOLD := 6.0                 # so lange stehen Erstarrte mit erhobenen Händen

# --- Aufräumen ---
const CULL_EVERY := 2.0                  # so oft (Sekunden) prüft das System, ob entkommene Fahrer weg können
const CULL_DISTANCE := 60.0              # ein entkommener Fahrer, der so weit weg ist, wird aus der Welt genommen (m)
const RETIRED_MAX := 6                   # mehr entkommene Fahrer als das bleiben nie stehen (die ältesten gehen zuerst) ...
const CULL_NEAR := 25.0                  # ... aber nie näher als so viele Meter am Spieler (er soll sie nicht verschwinden sehen)
