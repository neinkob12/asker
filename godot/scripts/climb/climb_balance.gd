class_name ClimbBalance
extends RefCounted
## Werte des Kletterns (docs/klettern.md). Längen in Metern, Zeiten in Sekunden, Winkel in Grad. Höhen zählen ab den Füßen.

static var enabled := true                # `-- --climb=0` schaltet das System ab

const MASK := 1 | 4 | 32                  # Welt, Fahrzeuge, bewegliche Dinge (`PhysProps.LAYER`)

# Was als Hindernis zählt
const MIN_HEIGHT := 0.52                  # darunter reicht der normale Sprung (Fensterbänke der Läden liegen auf 0,47)
const MIN_HEIGHT_AIR := 0.3               # im Sprung: so weit über den Füßen darf die Kante schon liegen
const VAULT_MAX := 1.18                   # bis hier: mit einer Hand abstützen und drüber
const VAULT_DEPTH := 0.72                 # so tief darf das Ding dabei sein …
const VAULT_DEPTH_RUN := 1.0              # … und so tief aus dem Rennen
const MANTLE_MAX := 1.5                   # bis hier: hochdrücken; darüber: anspringen, greifen, hochziehen
const HIGH_MAX := 2.25                    # höher kommt man nicht (Füße am Boden)
const AIR_MAX := 2.55                     # im Sprung gegriffen: höchstens so hoch über dem Boden, von dem man abgesprungen ist
const STAND_DEPTH := 0.3                  # so tief muss die Fläche sein, um darauf zu stehen; schmaler geht es gleich drüber
const TOP_FLAT := 0.74                    # Neigung der Oberseite (Normale.y), steiler hält keine Hand
const REACH := 0.62                       # so weit vor dem Körper (Rand der Kapsel) darf es anfangen
const REACH_RUN := 0.13                   # Zuschlag je m/s Lauftempo
const FACING := 0.6                       # Kosinus: so schräg darf man davorstehen
const DROP_VAULT := 1.3                   # so tief darf es hinter dem Geländer hinuntergehen
const DROP_OVER := 2.7                    # … und hinter einer schmalen hohen Mauer
const PROP_MASS := 35.0                   # leichtere bewegliche Dinge rutschen weg, darauf klettert niemand
const NAV_REACH := 1.7                    # so nah muss hinter dem Hindernis begehbarer Boden sein (nicht in geschlossene Höfe)

# Tempo
const VAULT_MIN_SPEED := 3.3              # drüberschwingen aus dem Stand
const VAULT_TIME := 0.55                  # so lange dauert es mindestens, auch aus dem Rennen (0,3 s war dem Spieler zu schnell)
const VAULT_SLOWEST := 2.2                # m/s: langsamer wird es über der Hand nicht
const VAULT_FALL := 1.5                   # m/s: so schnell sinken die Augen im Augenblick der Landung

# Landung: So stark geht man in die Knie (m/s der Federung in `player.gd`) und nickt der Kopf (Grad/s), je nach Höhe des Hindernisses
const LAND_DIP := [2.2, 3.4]              # bei 0,5 m und ab 1,1 m
const LAND_NOD := [70.0, 125.0]
const TOP_DIP := 1.1                      # oben angekommen: nur ein sanftes Nachgeben
const TOP_NOD := 22.0
const LAND_SPRING := [15.0, 0.5]          # Federung des Kopfes: Tempo (1/s) und Dämpfung
const VAULT_KEEP := 0.88                  # so viel Tempo nimmt man mit hinaus
const MANTLE_TIME := 0.95                 # bei 1 m Höhe
const MANTLE_TIME_PER_M := 0.35
const HIGH_TIME := 1.5                    # bei 1,8 m
const HIGH_TIME_PER_M := 0.45
const TIRED := 1.3                        # ohne Ausdauer dauert Hochziehen so viel länger
const STAMINA := {"vault": 4.0, "mantle": 8.0, "high": 20.0}

# Abbruch
const MOVED := 0.06                       # so weit darf sich das Hindernis rühren
const SPEED_MAX := 0.25                   # schneller als das ist es kein Hindernis zum Klettern
const PUSHED := 0.5                       # so weit daneben: Jemand hat den Spieler versetzt
const LOOK_YAW := 55.0                    # weiter dreht sich der Kopf beim Klettern nicht weg

# Kamera
const NOD_UP := 11.0                      # beim Hängen schaut man zur Kante hinauf
const NOD_VAULT := 23.0                   # beim Drüberschwingen kürzer, dafür mehr
const NOD := 19.0                         # höchstens so weit nickt der Blick zu den Händen
const LOOK_DOWN := {"vault": 38.0, "mantle": 32.0, "high": 26.0}      # dorthin geht der Blick (wer schon hinunterschaut, nickt weniger)
const LOOK_LOW := 8.0                     # Grad: so viel tiefer bei ganz niedrigen Kanten (Bahnsteig)
const ROLL := {"vault": 7.0, "mantle": 2.2, "high": 2.6}
const HINT := "Leertaste vor Mauern, Autos und Geländern: klettern"
const HELP := "Leertaste   vor einem Hindernis: drüberschwingen, hochdrücken, hochziehen (auch im Sprung)"

# --- Verfolger und Fliehende (`ClimbPeople`) ---
const PEOPLE := true
const PEOPLE_MAX := 4                       # so viele klettern höchstens gleichzeitig
const PEOPLE_MAX_HEIGHT := 1.5              # m: höher klettern sie nicht (niedrige und mittlere Hindernisse)
const PEOPLE_EVERY := 0.3                   # s: so oft schaut jemand in Eile, ob es geradeaus kürzer geht
const PEOPLE_AHEAD := 5.0                   # m: so weit voraus
const PEOPLE_HURRY := 2.8                   # m/s: Wer langsamer geht, klettert nicht
const PEOPLE_COST := 2.5                    # m: So viel länger muss der Weg außen herum sein
const PEOPLE_JUMP := 0.06                   # s: so früh vor dem Punkt geht es los
const PEOPLE_GO := 0.92                     # Anteil der Bewegung, ab dem er oben schon weiterläuft
const PEOPLE_GO_SPEED := 1.4                # m/s dabei
const PEOPLE_PULL := 0.22                   # m: so weit geht der Körper höchstens zur Hand hin
const PEOPLE_VAULT_SLOW := 1.24              # so viel länger als beim Spieler dauert das Drüberschwingen
