class_name BetriebBalance
extends RefCounted
## Zahlen und Listen des Stadtbetriebs (Auftrag 69, docs/betrieb.md). Neues ist hier eine Zeile: ein Teil in `PARTS`, eine Fahrt in `ROUNDS`,
## eine Kleidung in `STAFF`.

## Teil -> Datei und niedrigste Grafikstufe, in der er noch läuft (1 hoch, 2 mittel, 3 niedrig)
const PARTS := {
	"service": {"file": "res://scripts/betrieb/service.gd", "level": 3},
	"works": {"file": "res://scripts/betrieb/works.gd", "level": 3},
	"wardens": {"file": "res://scripts/betrieb/wardens.gd", "level": 3},
	"cars": {"file": "res://scripts/betrieb/car_life.gd", "level": 3},
	"tram": {"file": "res://scripts/betrieb/tram_life.gd", "level": 2},
	"lamps": {"file": "res://scripts/betrieb/lamps.gd", "level": 3},
	"sky": {"file": "res://scripts/betrieb/sky.gd", "level": 3},
	"cellars": {"file": "res://scripts/betrieb/cellars.gd", "level": 2},
	"sound": {"file": "res://scripts/betrieb/city_sound.gd", "level": 3},
	"rhythm": {"file": "res://scripts/betrieb/rhythm.gd", "level": 3},
}

# --- Dienstfahrten ---
## Fahrt -> Skript, Stunden, Wochentage (0 = Montag), Pause zwischen zwei Fahrten in Spielminuten, Leute an Bord (Kleidung)
const ROUNDS := {
	"garbage": {"file": "res://scripts/betrieb/round_garbage.gd", "hours": Vector2(6.0, 14.0), "days": [0, 1, 2, 3, 4], "rest": Vector2(12.0, 30.0), "staff": ["muell", "muell"]},
	"parcel": {"file": "res://scripts/betrieb/round_parcel.gd", "hours": Vector2(8.0, 20.0), "days": [0, 1, 2, 3, 4, 5], "rest": Vector2(10.0, 28.0), "staff": ["post"]},
	"cargo": {"file": "res://scripts/betrieb/round_cargo.gd", "hours": Vector2(5.5, 12.0), "days": [0, 1, 2, 3, 4, 5], "rest": Vector2(25.0, 60.0), "staff": ["liefer"]},
	"tow": {"file": "res://scripts/betrieb/round_tow.gd", "hours": Vector2(9.0, 21.0), "days": [0, 1, 2, 3, 4, 5], "rest": Vector2(70.0, 160.0), "staff": ["schlepp"]},
	"away": {"file": "res://scripts/betrieb/round_away.gd", "hours": Vector2(0.0, 24.0), "days": [0, 1, 2, 3, 4, 5, 6], "rest": Vector2(3.0, 9.0), "staff": ["privat"]},
	"home": {"file": "res://scripts/betrieb/round_home.gd", "hours": Vector2(0.0, 24.0), "days": [0, 1, 2, 3, 4, 5, 6], "rest": Vector2(3.0, 9.0), "staff": ["privat"]},
	"errand": {"file": "res://scripts/betrieb/round_errand.gd", "hours": Vector2(7.0, 23.5), "days": [0, 1, 2, 3, 4, 5, 6], "rest": Vector2(10.0, 28.0), "staff": ["privat"]},
	"sweeper": {"file": "res://scripts/betrieb/round_sweeper.gd", "hours": Vector2(4.5, 9.5), "days": [0, 1, 2, 3, 4, 5, 6], "rest": Vector2(30.0, 70.0), "staff": []},
}
const PRIVATE := ["away", "home", "errand"]                # Anwohner: zählen für sich
const PRIVATE_MAX := 2
const ERRAND_KINDS := ["kiosk", "imbiss", "doener", "baeckerei", "getraenke", "pizzeria", "apotheke", "nudel"]
const ROUNDS_MAX := 2                    # so viele Dienstwagen zugleich im Fenster
const SPAWN := Vector2(70.0, 165.0)      # m vom Spieler: hier taucht ein Dienstwagen auf, nie im Blick
const FREE_AWAY := 45.0                  # m: so weit weg (oder ungesehen) darf eine Kraft verschwinden
const BEHIND_MAX := 7.0                  # s: wartet jemand länger dahinter, wird die Arbeit abgekürzt
const WATCH := 120.0                     # m: weiter weg wird nichts im Einzelnen gespielt, der Wagen fährt nur
const EDGE := 7.0                        # m Abstand eines Halts zu den Enden der Spur

# Müllabfuhr
const BIN_REACH := 13.0                  # m vom Heck: diese Tonnen holen sie bei einem Halt
const BIN_LOOK := 150.0                  # m: so weit sucht der Wagen die nächsten Tonnen
const BINS_PER_STOP := 6
const HAUL_AHEAD := 1.02                 # m: so weit vor der Figur fährt die Tonne
const HAUL_LEAN := 0.42                  # rad: so weit ist sie dabei gekippt
const LIFT_TIME := 6.2                   # s: hochfahren, zweimal rütteln, herunter
const LIFT_ANGLE := 2.14                 # rad
const LIFT_WAIT := 2.4                   # s: so lange wartet die Schüttung auf die zweite Tonne
const FULL_AFTER := 14.0                 # Uhr: danach sind am Abfuhrtag auch die Straßen geleert, die niemand gesehen hat

# Lieferungen
const CARGO_KINDS := ["supermarkt", "kiosk", "getraenke", "restaurant", "cafe", "baeckerei", "blumen", "drogerie", "feinkost", "laden", "metzger", "imbiss", "pizzeria", "kneipe", "bar", "apotheke"]
const PARCELS_MAX := 8                   # so viele Pakete liegen höchstens vor Haustüren
const CAGES_MAX := 4
const PARCEL_CASH := Vector2i(8, 60)     # €: so viel ist ein mitgenommenes Paket wert
const INSIDE_AFTER := 40.0               # Spielminuten: danach holt jemand ein Paket oder einen Container herein, wenn niemand hinsieht

const TOWED_HOURS := 9.0                 # Spielstunden: danach steht ein abgeschlepptes Auto wieder da
const TOW_LINES := ["Der hat’s verdient, der steht da immer.", "Na, der wird sich freuen.", "300 Euro weg. Einfach so.", "Einmal mit Profis arbeiten. Respekt."]

# --- Kleidung: Oberteil, Hose, Ebene darüber, Mützen, Farben. Der Körper kommt aus `PersonLook.roll(seed, "worker")` ---
const ORANGE := Color(0.95, 0.40, 0.05)
const STAFF := {
	"muell": {"top": "sweater", "top_c": Color(0.16, 0.18, 0.20), "bottom": "cargo", "bottom_c": ORANGE, "layer": "hivis", "layer_c": ORANGE, "hats": ["cap", "beanie", ""], "hat_c": ORANGE, "grime": 0.55, "stock": 2},
	"post": {"top": "polo", "top_c": Color(0.86, 0.70, 0.10), "bottom": "shorts", "bottom_c": Color(0.15, 0.16, 0.19), "layer": "", "hats": ["cap", ""], "hat_c": Color(0.15, 0.16, 0.19), "grime": 0.1, "stock": 1},
	"liefer": {"top": "hoodie", "top_c": Color(0.17, 0.27, 0.33), "bottom": "cargo", "bottom_c": Color(0.12, 0.13, 0.15), "layer": "", "hats": ["cap", "beanie", ""], "hat_c": Color(0.12, 0.13, 0.15), "grime": 0.25, "stock": 1},
	"bau": {"top": "tee", "top_c": Color(0.42, 0.40, 0.36), "bottom": "cargo", "bottom_c": Color(0.30, 0.27, 0.20), "layer": "hivis", "layer_c": Color(0.86, 0.88, 0.12), "hats": ["hardhat"], "hat_c": Color(0.94, 0.92, 0.88), "grime": 0.8, "stock": 2},
	"schlepp": {"top": "hoodie", "top_c": Color(0.20, 0.22, 0.24), "bottom": "cargo", "bottom_c": Color(0.13, 0.14, 0.16), "layer": "hivis", "layer_c": Color(0.90, 0.60, 0.05), "hats": ["cap", ""], "hat_c": Color(0.80, 0.55, 0.05), "grime": 0.5, "stock": 1},
	"privat": {"any": true, "stock": 2},
	"amt": {"top": "polo", "top_c": Color(0.60, 0.70, 0.80), "bottom": "trousers", "bottom_c": Color(0.09, 0.11, 0.18), "layer": "", "hats": ["cap"], "hat_c": Color(0.09, 0.11, 0.18), "grime": 0.0, "stock": 1},
}


# --- Bahn ---
const TRAM_NEAR := 95.0                  # m: so nah müssen Züge sein, damit am Draht etwas passiert
const SPARK_DRY := 0.05                  # Funken je Sekunde und Zug bei Tempo …
const SPARK_WET := 0.45                  # … bei Nässe, dazu nachts das Doppelte
const HUM_AT := 7.0                      # m vom Gleis: hier hört man das Summen vor dem Zug
const HUM_AHEAD := 85.0                  # m: so weit läuft es ihm voraus

# --- Himmel ---
## Was am Himmel vorbeikommt: Skript-Art, Stunden, Pause in Sekunden, höchster Regen, Monatsneutral. `night`: nur dann (1) oder nur am Tag (0), −1 egal
const SKY := {
	"plane": {"hours": Vector2(5.5, 24.0), "gap": Vector2(50.0, 130.0), "rain": 0.25},
	"geese": {"hours": Vector2(7.0, 19.0), "gap": Vector2(200.0, 420.0), "rain": 0.3},
	"starlings": {"hours": Vector2(18.2, 20.6), "gap": Vector2(20.0, 60.0), "rain": 0.2},
	"heli": {"hours": Vector2(0.0, 24.0), "gap": Vector2(260.0, 600.0), "rain": 0.7},
	"balloon": {"hours": Vector2(17.5, 20.8), "gap": Vector2(240.0, 500.0), "rain": 0.05},
}

# --- Stadtklang ---
## Ferne und halbferne Klänge: Datei, Stunden, Wochentage ([] = alle), Pause in Sekunden, Lautstärke, Entfernung (m), Höhe (m); `from`: "river", "window", "any";
## `time`: Dauer einer Schleife in Sekunden, `lp`: Dämpfung ab dieser Frequenz
const SOUNDS := {
	"sirene": {"file": "sirene_fern", "hours": Vector2(0, 24), "days": [], "gap": Vector2(110, 300), "db": -13.0, "dist": Vector2(220, 330), "up": 6.0, "from": "any", "time": 16.0, "move": 14.0, "lp": 1400.0},
	"hupe": {"file": "hupe_fern", "hours": Vector2(6.5, 22), "days": [0, 1, 2, 3, 4, 5], "gap": Vector2(35, 110), "db": -9.0, "dist": Vector2(110, 190), "up": 2.0, "from": "any", "lp": 1800.0},
	"schiff": {"file": "schiffshorn", "hours": Vector2(5, 23), "days": [], "gap": Vector2(150, 380), "db": 0.0, "dist": Vector2(0, 0), "up": 5.0, "from": "river", "lp": 1500.0},
	"klavier": {"file": "klavier", "hours": Vector2(14.5, 19.5), "days": [], "gap": Vector2(70, 200), "db": -6.0, "dist": Vector2(12, 34), "up": 0.0, "from": "window", "lp": 2600.0},
	"frau": {"file": "feel/voice_f_1", "hours": Vector2(9, 22.5), "days": [], "gap": Vector2(45, 120), "db": -11.0, "dist": Vector2(8, 26), "up": 0.0, "from": "window", "lp": 1500.0},
	"mann": {"file": "feel/voice_m_2", "hours": Vector2(9, 23.5), "days": [], "gap": Vector2(45, 120), "db": -11.0, "dist": Vector2(8, 26), "up": 0.0, "from": "window", "lp": 1300.0},
	"geschirr": {"file": "handleCoins2", "hours": Vector2(11.5, 14), "days": [], "gap": Vector2(30, 90), "db": -14.0, "dist": Vector2(8, 22), "up": 0.0, "from": "window", "lp": 5000.0},
}
const PUB_KINDS := ["kneipe", "bar", "club"]
const PUB_HOURS := Vector2(18.0, 26.0)   # bis 2 Uhr
const PUB_REACH := 34.0

# --- Tage und Feste ---
## Verkehr und Leute je Wochentag (0 = Montag): Abschnitte [ab Stunde, Autos, Leute]. 1 = ein normaler Tag
const DAYS := {
	"werktag": [[0.0, 0.8, 0.45], [6.0, 1.0, 1.0], [23.0, 0.9, 0.7]],
	"freitag": [[0.0, 0.8, 0.45], [6.0, 1.0, 1.0], [15.0, 1.12, 1.0], [23.9, 1.05, 1.0]],
	"samstag": [[0.0, 1.1, 1.0], [3.0, 0.7, 0.5], [9.0, 1.0, 1.0], [23.9, 1.1, 1.0]],
	"sonntag": [[0.0, 1.1, 0.9], [4.0, 0.5, 0.35], [11.0, 0.55, 0.65], [14.0, 0.7, 1.0], [20.0, 0.6, 0.6]],
}
const WEEK := ["werktag", "werktag", "werktag", "werktag", "freitag", "samstag", "sonntag"]
const DAY_BLEND := 0.75                  # Stunden: so lange dauert der Übergang zwischen zwei Abschnitten
## Feste: Wochentag, Stunden der Stimmung, Anpfiff und Abpfiff, Anteil Leute mit Schal und Autos mit Fähnchen, Farben (erfundener Verein). `on` = false: nur vorbereitet
const FESTIVALS := {
	"spieltag": {"on": true, "day": 5, "every": 2, "hours": Vector2(12.0, 22.5), "game": Vector2(15.5, 17.3), "scarf": 0.42, "flags": 0.22, "colors": [Color(0.0, 0.42, 0.40), Color(0.93, 0.74, 0.22)], "name": "SV Südtor"},
	"karneval": {"on": false, "day": 3, "every": 52, "hours": Vector2(11.18, 26.0), "scarf": 0.0, "flags": 0.0, "colors": [Color(0.8, 0.1, 0.1), Color(0.95, 0.95, 0.95)], "name": "Karneval"},
}
const SCARVES_MAX := 14
const FLAGS_MAX := 6
