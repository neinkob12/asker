extends RefCounted
## Stellwerte für Feuer als Gefahr (Auftrag 66, docs/autobrand.md): Schaden nach Abstand, brennende Personen, Löschen, Druckwelle.
## Abstände zählen ab dem Rand der Flammen bzw. der Karosserie, nicht ab der Mitte des Autos.

# --- Hitze ---
const FLAME_DPS := 24.0                  # Schaden je Sekunde mitten in den Flammen (Spieler hat 100, Passanten 55)
const TOUCH := 0.3                       # so nah am Rand steht man noch in den Flammen (m)
const HEAT_DPS := 7.0                    # direkt daneben, nur durch die Hitze …
const HEAT_REACH := 1.9                  # … fällt bis hierher auf 0 (m ab dem Rand)
const HEIGHT := 1.8                      # so weit über den Flammen verbrennt man sich noch (auf dem Autodach stehend)

# --- Kleidung fängt Feuer ---
const CATCH_PLAYER := 1.2                # Sekunden in den Flammen, bis der Spieler selbst brennt
const CATCH_PERSON := 0.35               # Passanten
const BURN_PLAYER_DPS := 9.0             # brennender Spieler, solange die Kleidung brennt
const BURN_PLAYER_TIME := 3.2            # so lange nach dem Verlassen der Flammen
const BURN_PERSON_DPS := 8.5             # brennende Person (55 Gesundheit): Wer sich wälzt, überlebt oft knapp
const ROLL_DPS := 2.5                    # beim Wälzen erstickt das Feuer
const RUN_TIME := Vector2(1.6, 3.4)      # so lange rennt eine brennende Person, bevor sie sich hinwirft
const RUN_SPEED := 5.2
const ROLL_TIME := 4.2                   # so lange wälzt sie sich
const PEOPLE_MAX := 8                    # mehr brennen nie gleichzeitig (die Druckwelle zündet sonst einen Platz an)
const CREW_FACTOR := 0.15                # Feuerwehr in Schutzkleidung

# --- Abstand halten ---
const FEAR := 7.5                        # wer so nah am Rand eines Feuers unterwegs ist, läuft weg
const FEAR_BOOM := 26.0                  # vor einem Knall fliehen alle bis hierher (m)

# --- Löschen (Punkte je Größe 1) ---
const DOUSE_FLAMES := 60.0
const DOUSE_HEAT := 40.0
const SMOTHER := 1.5                     # Schaum und Pulver: Flammen schneller aus …
const SMOTHER_COOL := 0.5                # … aber nur halb so gut gekühlt
const RELIGHT_HEAT := 0.35
const RELIGHT_AFTER := 5.0
const FUSE_STOPS := 0.5                  # unter dieser Stärke läuft die Zündschnur nicht weiter

# --- Verlauf ---
const START_POWER := 0.35
const GROW_TIME := 4.0                   # s bis zur vollen Stärke
const FADE_TIME := 7.0                   # s, in denen ein Wrack am Ende ausbrennt
const DRAW_DIST := 130.0                 # weiter weg wird nichts gezeichnet (m)
const HAZE_DIST := 16.0                  # Hitzeflimmern nur so nah

# --- Druckwelle (Abstand s ab der Karosserie) ---
const BLAST_DEAD := 2.8                  # näher: tot
const BLAST_HURT := 6.6                  # hier endet der Schaden
const BLAST_THROW := 7.5                 # bis hierher wirft es Leute um (den Spieler stößt es weg)
const BLAST_PLAYER := 78.0               # Schaden für den Spieler knapp außerhalb des tödlichen Kreises
const BLAST_PERSON := 62.0
const COVER_SHARE := 0.9                 # volle Deckung (Wand) hält so viel ab
const COVER_CAR := 0.55                  # ein Auto dazwischen
const THROW_SPEED := 9.5                 # m/s direkt am Auto
const TOPPLE := 4.5                      # so schnell kippt der Körper dabei um (1/s)
const GLASS_REACH := 9.0                 # so weit gehen Autoscheiben zu Bruch
const NEIGHBOUR_REACH := 4.5             # geparkte Autos so nah (Mitte) bekommen Beulen, Schub und kaputte Scheiben
const NEIGHBOURS_MAX := 2                # je Knall höchstens so viele (jedes wird ein echtes Auto)
const LOOSEN := 4.0                      # so weit um das Auto fallen Räder, Eimer und Gerümpel um
