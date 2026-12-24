class_name RidersBalance
extends RefCounted
## Stellwerte für Rad- und Rollerfahrer im Verkehr (Auftrag 55, Strang „riders“): vom Rad holen, abschießen, das Rad danach,
## was der Fahrer nach dem Sturz tut. Einheiten: Meter, Sekunden, m/s, kg. Die Rechnung steht in `riders_system.gd` und
## `fallen_bike.gd`, die Beschreibung in docs/zweiraeder.md.

## Hauptschalter. Aus: Rad- und Rollerfahrer bleiben Kulisse (kein „E Runterziehen“, Schläge und Schüsse treffen nur den Körper).
const ENABLED := true
## Schalter je Neuerung (alles hängt am Hauptschalter)
const PUNCH_ON := true                 # Faustschläge treffen Fahrer
const SHOT_ON := true                  # Schüsse treffen Fahrer und Rad
const RAM_ON := true                   # das Spielerauto wirft Fahrer ab
const PLAYER_THROWN_ON := true         # ein Verkehrsauto wirft den Spieler vom Rad

# --- Vom Rad holen ---
const PULL_RANGE := 3.8                # so nah muss der Spieler sein (der Blickstrahl ist 3,2 m lang)
const REACH_CONE := 0.45               # ohne genau zu zielen: so weit darf der Fahrer neben der Blickrichtung sein (Kosinus, Auftrag 63)
const PULL_SPEED_BOOST := 1.0          # Wucht: so viel m/s schiebt der Zug den Fahrer vom Spieler weg
const PULL_DAMAGE := 6.0               # Schaden durch das Herunterziehen
const FALL_DAMAGE_PER_MS := 1.6        # Sturzschaden je m/s Tempo des Rades (Rad 5 m/s etwa 8)
const FALL_DAMAGE_MAX := 22.0

# --- Fäuste ---
const PUNCH_KNOCKDOWN_CHANCE := 0.7    # so oft wirft ein Schlag den Fahrer vom Rad (sonst wackelt er nur und bremst)
const PUNCH_WOBBLE_SLOW := 0.45        # nach einem Schlag ohne Sturz: Tempo mal diesen Faktor
const PUNCH_PUSH := 3.2                # m/s, mit denen ein Schlag den Fahrer wegwirft

# --- Schüsse ---
const BIKE_HIT_FALL := 0.8             # ein Treffer auf Rad oder Roller (unter `BIKE_ZONE_BELOW`) wirft den Fahrer mit dieser Chance
const BIKE_ZONE_BELOW := 0.85          # Trefferhöhe unter der es Rad statt Mensch ist (m über dem Boden)
const HEAD_ZONE_FROM := 1.38           # Trefferhöhe ab der es der Kopf ist (der Fahrer sitzt und beugt sich vor, also tiefer als zu Fuß)
const ZONE_MULT := {"head": 2.6, "torso": 1.0, "legs": 0.6}   # nur, wenn die Waffe keine eigenen Faktoren hat
const SHOT_PUSH := 2.0                 # m/s zusätzlich in Schussrichtung
const BIKE_SHOT_DAMAGE := 3.0          # Schaden, wenn nur das Rad getroffen wird und der Fahrer stürzt
const RIDER_HEALTH := 55.0             # wie ein Passant (`Balance.PED_HEALTH`); dort nachlesen, wenn sich das ändert
const RIDER_LEG_COLLAPSE := 0.5        # unter diesem Anteil der Gesundheit nach einem Beintreffer bleibt er liegen

# --- Das Rad nach dem Sturz (RigidBody3D, danach ein ganz normales Rad zum Aufsteigen) ---
const BIKE_MASS := 14.0                # kg
const SCOOTER_MASS := 16.0
const MOTORBIKE_MASS := 180.0
const MOPED_MASS := 95.0
const BIKE_FRICTION := 0.85
const BIKE_BOUNCE := 0.12
const BIKE_LINEAR_DAMP := 0.35         # bremst das Rutschen (größer: bleibt früher liegen)
const BIKE_ANGULAR_DAMP := 1.1
const BIKE_TUMBLE := 4.5               # rad/s Anfangsdrehung um die Fahrtachse (kippt zur Seite)
const BIKE_KEEP_SPEED := 0.8           # Anteil des Fahrtempos, mit dem das Rad weiterrutscht
const BIKE_SETTLE_SPEED := 0.12        # unter dieser Geschwindigkeit (m/s) gilt es als liegengeblieben
const BIKE_SETTLE_TIME := 0.7          # so lange muss es ruhig liegen, ehe es zum aufsteigbaren Rad wird
const BIKE_MAX_AGE := 9.0              # spätestens dann wird es zum Rad am Boden, egal wie es rollt
const WHEEL_SPIN_DECAY := 1.7          # Räder drehen noch kurz: Abklingrate (1/s)
const LAY_ANGLE := 1.35                # Lage des liegenden Rades im Modell (rad), wie `TwoWheeler.tip_over`

# --- Der Fahrer danach ---
const LAUNCH_UP := 1.8                 # m/s nach oben beim Abwurf
const LAUNCH_KEEP_SPEED := 0.75        # Anteil des Fahrtempos, den der Körper mitnimmt
const REACT_FLEE := 0.50               # nach dem Aufstehen: flieht
const REACT_SWEAR := 0.25              # pöbelt (steht, sieht den Spieler an, flucht), dann flieht er
const REACT_CALL := 0.13               # ruft die Polizei (Zeuge), bleibt am Telefon stehen
const REACT_FIGHT := 0.12              # geht auf den Spieler los (Rest: Summe 1,0); mit `FIGHT_BONUS_PUNCHED` mehr
const FIGHT_BONUS_PUNCHED := 0.2       # wer geschlagen wurde, kämpft öfter
const SWEAR_TIME := 4.5                # Sekunden Gepöbel
const CALL_TIME := 5.0                 # Sekunden am Telefon, dann meldet er `crime`
const ASSAULT_SEVERITY := 30.0         # Schwere der Meldung an die Polizei
const DEAD_LINGER := 40.0              # so lange bleibt ein Toter (Fahrer) liegen, dann wird er entfernt
const FAR_REMOVE := 80.0               # Fahrer und Räder weiter als so weit vom Spieler werden aufgeräumt
const MAX_RIDER_PEDS := 8              # so viele abgeworfene Fahrer zugleich (der Älteste weit weg geht zuerst)
const MAX_BIKES := 8                   # so viele liegende Räder zugleich (das älteste weit weg wird entfernt)
const START_DELAY_FRAMES := 2          # Physikbilder zwischen dem Entstehen des Fahrers und dem Start der Ragdoll

# --- Vom Spielerauto gerammt ---
const RAM_DAMAGE_PER_MS := 3.4         # Schaden je m/s Annäherungstempo (8 m/s etwa 27, ab 16 m/s tot)
const RAM_HANDOVER_FROM := 4.0         # ab diesem Tempo rechnet `impact` den Stoß wie bei einem Fußgänger (Auftrag 66); darunter kippt er nur um
const RAM_PUSH := 0.7                  # Anteil des Autotempos, den der Fahrer als Wurf mitbekommt
const RAM_MAX_PUSH := 10.0             # m/s, damit die Ragdoll nicht „ausrastet“ (Grenze `Pedestrian.BLOWN_SPEED`)
const RAM_KILL_DAMAGE := 50.0          # ab diesem Schaden stirbt der Fahrer (16 m/s Annäherung und mehr)

# --- Aufräumen ---
const BIKE_LINGER := 50.0              # so lange liegt ein Rad auf der Straße, dann wird es entfernt (wenn der Spieler nicht nah ist)
const LINGER_NEAR := 14.0              # näher als so viel am Spieler wird nichts vor seinen Augen entfernt

# --- Der Spieler auf dem Rad ---
const THROWN_MIN_SPEED := 3.0          # ab diesem Tempo des Autos fliegt der Spieler vom Rad
const THROWN_PUSH := 0.7               # Anteil des Autotempos, den der Spieler als Stoß bekommt (m/s)
const THROWN_UP := 3.0                 # m/s nach oben
const THROWN_STAND_UP := 2.6           # so lange kann der Spieler danach nicht handeln (s)
const SKID_WALL_LOSS := 2.5             # 1/s: so stark bremst das Schrammen an einer Wand zusätzlich (größer = steht schneller, 2,5 = halbes Tempo in 0,3 s)
const SKID_FRICTION := 4.2             # m/s², mit denen das Rad ohne Fahrer ausrutscht (Rad des Spielers nach dem Sturz)

# --- Tonfall und Rufe ---
const SEED := 55021                    # fester Samen aller Entscheidungen der Fahrer (Prüfskripte)
const SOUND_PULL := "cloth"
const SOUND_FALL := "land"


## Gänge des Fahrrads (riders2): false = ein Gang wie früher (Höchsttempo 25 km/h, Tritte nach `cadence` der SPECS).
const GEARS_ON := true
## Weicher Auslauf an Pfosten und Laternen (riders2): false = altes Verhalten ohne Entklemmen.
const UNSTICK_ON := true
const BACK_SPEED := 1.6                 # m/s: Rückwärtsfahrt mit S aus dem Stand
const STUCK_AFTER := 0.12              # s, die das Rad gegen ein Hindernis drückt, bevor es sich selbst wegdreht
const TURN_LOOK := 0.7                 # rad: so weit gedreht wird geprüft, ob dort schon etwas steht
const TURN_BACK := 1.2                 # s ohne Erfolg: dann dreht es sich andersherum weg
const PIVOT_RATE := 3.2                # rad/s: Drehung im Stand an einem Hindernis (Lenkeingabe), von selbst ebenso

## Bremsquietschen des Fahrrads (riders3): leises Pfeifen beim kräftigen Bremsen ab hohem Tempo.
const SQUEAL_ON := true
const SQUEAL_MIN_SPEED := 6.9          # m/s (rund 25 km/h)
const SQUEAL_COOLDOWN := 0.55          # s zwischen zwei Tönen

## Fahrradklingel (riders2): Taste B, Passanten vor dir im Kegel zucken zusammen.
const BELL_ON := true
const BELL_COOLDOWN := 0.5             # s zwischen zwei Tönen
const BELL_RANGE := 14.0               # m, so weit hört man sie
const BELL_CONE := 0.35                # cos des halben Winkels vor dem Rad
