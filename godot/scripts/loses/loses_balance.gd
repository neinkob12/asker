class_name LosesBalance
extends RefCounted
## Werte des Systems `loses` (Auftrag 69, docs/loses.md): Papier im Wind, Flyer, Haufen, Werfen, Treten, Rollen.

## Teile: Datei und bis zu welcher Grafikstufe sie laufen (1 = nur hoch, 2 = auch mittel, 3 = auch niedrig).
const PARTS := {
	"air": {"file": "res://scripts/loses/air_field.gd", "level": 3},
	"papers": {"file": "res://scripts/loses/papers.gd", "level": 3},
	"splats": {"file": "res://scripts/loses/splats.gd", "level": 3},
	"rolling": {"file": "res://scripts/loses/rolling.gd", "level": 3},
	"lots": {"file": "res://scripts/loses/lots.gd", "level": 3},
	"birds": {"file": "res://scripts/loses/birds.gd", "level": 3},
	"piles": {"file": "res://scripts/loses/piles.gd", "level": 3},
	"flyers": {"file": "res://scripts/loses/flyer_man.gd", "level": 3},
	"posters": {"file": "res://scripts/loses/posters.gd", "level": 3},
	"money": {"file": "res://scripts/loses/money_rain.gd", "level": 3},
}

# ------------------------------------------------------------------------------------------------ Luft

const WIND_BASE := 0.5                   # m/s, wenn das Wetter „still“ meldet
const WIND_FULL := 9.5                   # m/s dazu bei Windstärke 1 (Sturm liegt bei 0,85)
const GUST_LEN := 34.0                   # m: Länge einer Bö, die über den Platz wandert
const GUST_LOW := 0.35                   # zwischen den Böen bleibt so viel vom Wind …
const GUST_HIGH := 2.1                   # … und in ihnen steigt er so hoch
const GROUND_DRAG := 0.62                # dicht am Boden weht nur so viel davon
const WAKE_MIN := 4.5                    # m/s: erst ab diesem Tempo reißt ein Fahrzeug Luft mit
const WAKE_LEN := 9.0                    # m hinter dem Heck
const WAKE_TAKE := 0.62                  # Anteil des Tempos, den die Luft direkt hinter dem Heck annimmt
const WAKE_SIDE := 0.30                  # Bugwelle zur Seite
const WAKE_LIFT := 0.24                  # Aufwind im Wirbel hinter dem Heck
const WAKE_MAX := 10                     # so viele Fahrzeuge zugleich
const WAKE_RANGE := 48.0
## Art des Fahrzeugs → [halbe Länge, halbe Breite, Stärke]
const WAKE_SIZE := {"car": [2.2, 0.95, 1.0], "bus": [6.0, 1.3, 1.6], "train": [14.0, 1.35, 1.7], "truck": [4.0, 1.25, 1.45], "bike": [0.9, 0.4, 0.45], "foot": [0.3, 0.4, 0.6]}
const RUN_WAKE_MIN := 4.0                # Läufer: ab hier (Rennen) flattert Papier hinterher
const BLAST_TIME := 0.55                 # s: Druckwelle einer Explosion
const BLAST_REACH := 17.0                # m
const BLAST_SPEED := 26.0                # m/s an der Quelle
const TWIRL_EVERY := Vector2(28.0, 75.0) # s zwischen zwei Windhosen (erst ab `TWIRL_WIND`)
const TWIRL_WIND := 0.22
const TWIRL_TIME := Vector2(5.0, 9.0)
const TWIRL_R := 2.1                     # m: Kern der Windhose
const TWIRL_SPEED := 5.2                 # m/s im Kreis

# ------------------------------------------------------------------------------------------------ Bögen

const PAPER_MAX := [170, 120, 70]        # je Grafikstufe
const AWAKE_MAX := [26, 18, 10]          # so viele fliegen zugleich
const AWAKE_ALL := 55                    # mit den Hängenden zusammen; darüber rutscht jeder gleich ab
const PAPER_RANGE := 46.0                # m um den Spieler
const CELL := 9.0                        # m: ein Feld der festen Verteilung
const FIRST_FILL := 9                    # Plätze je Physikschritt, solange noch Platz ist
const LIFT_SPEED := 3.3                  # m/s Luft am Boden: ab da hebt trockenes Papier ab (mal `heavy` der Art)
const WET_HEAVY := 2.4                   # nass braucht es so viel mal mehr Wind; ab `WET_STICK` klebt es ganz
const WET_STICK := 0.55
const WET_UP := 0.16                     # je s im Regen
const WET_DOWN := 0.02                   # je s im Trockenen
const FALL := 1.05                       # m/s: so schnell sinkt ein flach liegendes Blatt
const SPIN := 11.0                       # Drehmoment aus schräger Anströmung
const SPIN_DAMP := 2.6
const HANG_WIND := 1.6                   # m/s gegen die Wand: ab da hält es sich an Zaun, Mast und Mauer
const HANG_CATCH := 0.03                 # je Schritt an der Wand: so oft bleibt ein Bogen hängen, bis dahin trägt ihn der Stau die Wand hinauf
const HANG_RISE := 0.75                  # Teil des Winds gegen die Wand, der nach oben ausweicht
const HANG_LAID := 12                    # so viele hängen schon da, wenn man in eine Straße kommt
const HANG_FRONT := 4.5                  # m um eine Ladentür: dort steht die Front vor der Wand, Papier hinge unsichtbar dahinter
const HANG_SHARE := 0.45                 # Anteil der Bögen an einer Hauswand, die hängen statt zu liegen
const HANG_HEIGHT := Vector2(0.35, 2.7)  # m
const HANG_LONG := Vector2(90.0, 500.0)
const HANG_TIME := Vector2(2.5, 14.0)
const RIDE_TIME := Vector2(3.0, 16.0)    # s: so lange klebt ein Blatt an einem Auto
const RIDE_MAX := 6
const SETTLE_SPEED := 0.55
const FAR_STEP := 22.0                   # weiter weg wird nur jeder zweite Schritt gerechnet

## Zelle im Bogen `assets/loses/papier.png` (Reihenfolge aus tools/build_loses_atlas.py)
const ATLAS := ["flyer_club", "flyer_floh", "flyer_pizza", "flyer_konzert", "flyer_umzug", "flyer_kurs", "flyer_back", "zeitung",
		"zeitung_innen", "bon", "fahrschein", "serviette", "baecker", "brief", "strafzettel", "folie",
		"blatt_ahorn", "blatt_platane", "blatt_linde", "blatt_eiche", "blatt_birke", "blatt_braun", "bon_back", "eur5",
		"eur10", "eur20", "eur50", "plakat", "verkohlt", "pappe", "abreisser", "blanko"]

## Eine Zeile je Papierart. `front`: Zellen zur Auswahl, `back`: Rückseite, `size`: Breite × Höhe in m, `heavy`: braucht so viel mal mehr Wind,
## `fall`: Sinktempo mal `FALL`, `stiff`: 0 weich … 1 starr, `share`: Gewicht in der Verteilung auf dem Gehweg, `road`: auf der Fahrbahn,
## `sound`: Klang beim Greifen und Drauftreten, `name`: was der Spieler liest.
const PAPER := {
	"flyer": {"front": [0, 1, 2, 3, 4, 5], "back": 6, "size": Vector2(0.105, 0.148), "heavy": 1.15, "fall": 1.25, "stiff": 0.7, "share": 20, "road": 5, "sound": "paper", "name": "Flyer"},
	"zeitung": {"front": [7, 8], "back": 8, "size": Vector2(0.29, 0.40), "heavy": 1.0, "fall": 0.85, "stiff": 0.2, "share": 9, "road": 6, "sound": "paper_big", "name": "Zeitungsseite"},
	"bon": {"front": [9], "back": 22, "size": Vector2(0.058, 0.17), "heavy": 0.8, "fall": 0.9, "stiff": 0.15, "share": 18, "road": 3, "sound": "paper", "name": "Kassenbon"},
	"fahrschein": {"front": [10], "back": 31, "size": Vector2(0.06, 0.09), "heavy": 0.95, "fall": 1.1, "stiff": 0.6, "share": 9, "road": 2, "sound": "paper", "name": "Fahrschein"},
	"serviette": {"front": [11], "back": 11, "size": Vector2(0.17, 0.17), "heavy": 0.65, "fall": 0.7, "stiff": 0.05, "share": 13, "road": 5, "sound": "paper", "name": "Serviette"},
	"baecker": {"front": [12], "back": 12, "size": Vector2(0.16, 0.24), "heavy": 0.95, "fall": 0.95, "stiff": 0.35, "share": 7, "road": 4, "sound": "paper_big", "name": "Brötchentüte"},
	"brief": {"front": [13], "back": 31, "size": Vector2(0.21, 0.297), "heavy": 0.95, "fall": 1.0, "stiff": 0.35, "share": 2, "road": 1, "sound": "paper_big", "name": "Brief"},
	"folie": {"front": [15], "back": 15, "size": Vector2(0.075, 0.15), "heavy": 0.7, "fall": 0.8, "stiff": 0.2, "share": 8, "road": 5, "sound": "foil", "name": "Riegelpapier"},
	"abreisser": {"front": [30], "back": 31, "size": Vector2(0.21, 0.297), "heavy": 0.95, "fall": 1.0, "stiff": 0.35, "share": 1, "road": 0, "sound": "paper_big", "name": "Suchzettel"},
	"pappe": {"front": [29], "back": 29, "size": Vector2(0.34, 0.26), "heavy": 2.3, "fall": 2.2, "stiff": 1.0, "share": 2, "road": 1, "sound": "card", "name": "Pappe"},
	"laub": {"front": [16, 17, 18, 19, 20, 21], "back": -1, "size": Vector2(0.12, 0.13), "heavy": 0.75, "fall": 0.95, "stiff": 0.5, "share": 16, "road": 14, "sound": "leaf", "name": "Laub"},
	# kommen nicht von selbst in die Welt
	"strafzettel": {"front": [14], "back": 31, "size": Vector2(0.105, 0.148), "heavy": 1.1, "fall": 1.1, "stiff": 0.5, "share": 0, "road": 0, "sound": "paper", "name": "Strafzettel"},
	"schein5": {"front": [23], "back": 23, "size": Vector2(0.12, 0.062), "heavy": 1.0, "fall": 1.0, "stiff": 0.35, "share": 0, "road": 0, "sound": "paper", "name": "5 €"},
	"schein10": {"front": [24], "back": 24, "size": Vector2(0.127, 0.067), "heavy": 1.0, "fall": 1.0, "stiff": 0.35, "share": 0, "road": 0, "sound": "paper", "name": "10 €"},
	"schein20": {"front": [25], "back": 25, "size": Vector2(0.133, 0.072), "heavy": 1.0, "fall": 1.0, "stiff": 0.35, "share": 0, "road": 0, "sound": "paper", "name": "20 €"},
	"schein50": {"front": [26], "back": 26, "size": Vector2(0.14, 0.077), "heavy": 1.0, "fall": 1.0, "stiff": 0.35, "share": 0, "road": 0, "sound": "paper", "name": "50 €"},
	"fetzen": {"front": [27], "back": 31, "size": Vector2(0.26, 0.24), "heavy": 1.1, "fall": 1.0, "stiff": 0.3, "share": 0, "road": 0, "sound": "paper_big", "name": "Plakatfetzen"},
	"asche": {"front": [28], "back": 28, "size": Vector2(0.11, 0.12), "heavy": 0.5, "fall": 0.55, "stiff": 0.3, "share": 0, "road": 0, "sound": "paper", "name": "verkohltes Papier"},
}

# ------------------------------------------------------------------------------------------------ Werfen, Rollen, Kleckse (die Liste steht in `ThrowList`)

const SPLAT_MAX := [48, 36, 20]          # je Grafikstufe
const SPLAT_RANGE := 55.0
const SPLAT_RUN := 5.0                   # s: so lange läuft Flüssiges an der Wand herunter
const RAIN_WASH := 6.0                   # im Regen altert ein Klecks so viel mal schneller
const LOT_RANGE := 42.0                  # m: so nah liegen die Dinge vor den Läden als Körper
const LOT_DROP := 60.0
const LOT_MAX := 26
const ROLL_VOICES := 3
const ROLL_MIN := 0.7                    # m/s: ab da hört man es rollen
const KICK_REACH := 0.55
const KICK_BALL := 1.75                  # Anteil des eigenen Tempos, den der Ball bekommt …
const KICK_BALL_MIN := 3.2               # … mindestens so viel m/s
const KICK_LIFT := 0.16
const GRASS_SLOWS := 3.2                 # Rollwiderstand auf Wiese mal so viel
const RETURN_CHANCE := 0.55              # so oft spielt ein Passant den Ball zurück
const RETURN_REACH := 1.5
const RETURN_SPEED := 7.0
const THROWN_STAYS := 600.0              # s: so lange bleibt liegen, was der Spieler geworfen oder abgelegt hat

# ------------------------------------------------------------------------------------------------ Haufen, Plakate, Verteiler, Geldregen

const PILE_SHARE := 0.3                  # so viele Bäume haben heute einen Laubhaufen
const PILE_RANGE := 60.0
const PILE_MAX := 14
const PILE_R := 0.75                     # m: Radius eines vollen Haufens
const PILE_STEP := 0.09                  # so viel nimmt ein Schritt mit …
const PILE_CAR := 0.6                    # … und so viel ein Reifen
const POSTER_REACH := 1.9
const BIRD_SCARE := 3.2                  # m: so nah muss etwas aufschlagen, damit Tauben auffliegen
const BIRD_BREAD_SCARE := 0.5
const BIRD_SMELL := 9.0                  # m: so weit kommen sie für ein Brötchen
const BIRD_PECKS := 45
const DOG_BALL := 0.35                   # s: so oft erfahren Hunde, wo ein rollender Ball ist (Ereignis `ball_rolls`)
const FLYER_HOURS := Vector2(9.5, 20.0)
const FLYER_RANGE := 75.0
const FLYER_TAKE := 0.45                 # so viele Passanten nehmen einen Flyer
const FLYER_DROP := 0.62                 # … und so viele davon werfen ihn ein paar Meter weiter weg
const FLYER_KEEP := Vector2(3.5, 11.0)   # s bis dahin
const FLYER_PLAYER_MAX := 12            # mehr Dinge trägt der Spieler dafür nicht
const MONEY_COST := 50
const MONEY_NOTES := 10                  # Scheine zu 5 €
const MONEY_RANGE := 16.0
const MONEY_PEOPLE := 6

# ------------------------------------------------------------------------------------------------ Klänge (assets/audio/loses/, tools/build_loses_audio.py)

## Name → [Zahl der Dateien, Lautstärke dB]
const SOUNDS := {
	"paper": [4, -9.0], "paper_big": [3, -7.0], "foil": [3, -9.0], "card": [3, -7.0], "leaf": [4, -9.0], "rip": [3, -4.0], "crumple": [3, -7.0],
	"egg": [3, -4.0], "squash": [3, -3.0], "splat": [3, -3.0], "fizz": [2, -6.0], "can_hit": [4, -4.0], "can_full": [3, -3.0], "crush": [2, -4.0],
	"glass_tap": [3, -5.0], "ceramic": [3, -2.0], "plastic": [3, -6.0], "ball": [3, -3.0], "rubber": [3, -5.0], "wood": [3, -4.0], "stone": [3, -3.0],
	"soft": [3, -6.0], "metal": [3, -4.0], "bag": [2, -5.0], "pop": [2, -1.0],
	"roll_can": [1, -12.0], "roll_glass": [1, -12.0], "roll_ball": [1, -17.0],
}
