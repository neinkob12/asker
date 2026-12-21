extends RefCounted
## Stellwerte des Straßenlebens (Auftrag 55, Strang `life`: Wetter, Menschen am Platz, Tauben, Fenster, Autoradio).
## Alles, was man zum Abstimmen dreht, steht hier. Einheiten: Meter, Sekunden (echte Zeit), Spielstunden, m/s.
## Jeder Teil hat einen Schalter `*_ENABLED`; ist er aus, wird der Teil gar nicht erst gebaut.
## Beschreibung: docs/leben.md.

# --- Schalter (Priorität von oben nach unten) ---
const WEATHER_ENABLED := true            # Wetter (Zustände, Himmel, nasse Straße)
const RAIN_FX_ENABLED := true            # Regen um die Kamera (ein Netz, bewegt im Shader)
const LIGHTNING_ENABLED := true          # Blitz und Donner bei Gewitter
const UMBRELLAS_ENABLED := true          # Schirme, schnelleres Gehen, Unterstellen
const TRAFFIC_WEATHER_ENABLED := true    # Verkehr bei Regen langsamer und etwas dünner
const SOUND_ENABLED := true              # Regenton, Donner, Tauben, Straßenmusik, Radio (alle Klänge des Systems)
const STREET_PEOPLE_ENABLED := true      # Gäste im Café, Gruppen, Raucher, Straßenmusiker, Betrunkene, Lieferanten
const PIGEONS_ENABLED := true            # Taubenschwarm am Platz
const CROWS_ENABLED := true              # Krähen nachts (selten)
const WINDOWS_ENABLED := true            # Fensterlichter nach Uhrzeit, Fernseher-Flackern
const WIND_ENABLED := true               # Wind (Geräusch) und Papier, das weht
const LANTERN_HUM_ENABLED := true        # Laternen brummen leise (nachts, nur die nächsten)
const RADIO_ENABLED := true              # Autoradio

# --- Wetter: Zustände ---
# Reihenfolge = Kennung. Je Zustand die Zielwerte (0 bis 1, wenn nicht anders gesagt):
#   cloud  Bewölkung (Himmel wird grau, Sonne schwächer)      rain   Regenstärke        fog   Nebel
#   wind   Wind                                              wet    so nass wird der Boden mindestens (trocknet langsam)
#   dark   Himmel und Sonne dunkler (zusätzlich zur Bewölkung)  storm  Gewitter (Blitz)
const STATES := ["clear", "cloudy", "drizzle", "shower", "storm", "fog"]
const STATE_NAMES := {
	"clear": "klar", "cloudy": "bewölkt", "drizzle": "leichter Regen", "shower": "Schauer", "storm": "Gewitter",
	"fog": "Nebel",
}
const TARGETS := {
	"clear": {"cloud": 0.05, "rain": 0.0, "fog": 0.0, "wind": 0.12, "dark": 0.0, "storm": 0.0},
	"cloudy": {"cloud": 0.65, "rain": 0.0, "fog": 0.05, "wind": 0.3, "dark": 0.05, "storm": 0.0},
	"drizzle": {"cloud": 0.8, "rain": 0.35, "fog": 0.12, "wind": 0.28, "dark": 0.15, "storm": 0.0},
	"shower": {"cloud": 0.92, "rain": 0.75, "fog": 0.18, "wind": 0.45, "dark": 0.3, "storm": 0.0},
	"storm": {"cloud": 1.0, "rain": 1.0, "fog": 0.22, "wind": 0.85, "dark": 0.5, "storm": 1.0},
	"fog": {"cloud": 0.5, "rain": 0.0, "fog": 1.0, "wind": 0.04, "dark": 0.05, "storm": 0.0},
}
## Wie sich der Tag zusammensetzt: Gewicht des nächsten Zustands nach dem aktuellen. Gewitter ist selten und kommt nur nach
## Schauer oder bewölktem Himmel; Nebel nur am Morgen (siehe FOG_HOURS).
const NEXT_WEIGHTS := {
	"clear": {"clear": 3.0, "cloudy": 2.0},
	"cloudy": {"clear": 2.0, "cloudy": 2.0, "drizzle": 2.0, "shower": 0.8, "storm": 0.25},
	"drizzle": {"cloudy": 2.0, "drizzle": 1.0, "shower": 1.4, "clear": 0.6},
	"shower": {"drizzle": 2.0, "cloudy": 1.6, "storm": 0.45, "shower": 0.6},
	"storm": {"shower": 3.0, "drizzle": 1.4, "cloudy": 0.8},
	"fog": {"clear": 2.0, "cloudy": 2.0},
}
const START_WEIGHTS := {"clear": 3.0, "cloudy": 3.0, "drizzle": 1.0, "fog": 0.6}   # womit ein Tag beginnt
const SEGMENT_HOURS_MIN := 2.0           # ein Zustand hält mindestens so viele Spielstunden
const SEGMENT_HOURS_MAX := 7.0
const STORM_HOURS_MAX := 2.0             # Gewitter hält höchstens so lange
const FOG_HOURS := [4.5, 9.0]            # Nebel nur zwischen diesen Stunden (am Morgen)
const FOG_CHANCE_DAY := 0.22             # so oft beginnt ein Tag mit Nebel (würfelt aus dem Tag)
const WEATHER_SEED := 5512               # Grundzahl; der Zufall kommt aus (Weltsamen, Tag, diese Zahl)
const TRANSITION_SECONDS := 55.0         # so lange (echte Zeit) dauert der Übergang von einem Zustand zum anderen
const RAIN_RISE_SECONDS := 40.0          # Regen setzt so schnell ein (größer = sanfter)
const WET_UP_SECONDS := 45.0             # so schnell wird der Boden nass
const WET_DOWN_SECONDS := 260.0          # und so langsam trocknet er wieder (Pfützen bleiben länger)
const PUDDLE_UP_SECONDS := 110.0         # Pfützen bilden sich langsamer als nasser Boden
const PUDDLE_DOWN_SECONDS := 420.0

# --- Wetter: Wirkung auf Licht und Himmel (DayNight.set_weather) ---
const SUN_DIM := 0.82                    # bei Bewölkung 1 und dark 1: Sonne mal (1 − SUN_DIM)
const SKY_GRAY := Color(0.42, 0.45, 0.5) # Himmelsfarbe bei dichter Wolkendecke (am Tag)
const SKY_GRAY_NIGHT := Color(0.06, 0.07, 0.1)
const FOG_DENSITY_ADD := 0.012           # zusätzliche Nebeldichte bei fog = 1 (Grundwert 0,0022 bis 0,0042)
const FOG_RAIN_ADD := 0.0035             # zusätzlicher Dunst im Regen (bei rain = 1)
const FOG_GRAY := Color(0.62, 0.66, 0.7)
const FLASH_AMBIENT := 3.2               # so viel Umgebungslicht kommt beim Blitz dazu
const FLASH_SUN := 2.2                   # und so viel Sonne
const FLASH_FADE := 5.5                  # Abklingen des Blitzes je Sekunde

# --- Wetter: Regen als Teilchen ---
const RAIN_MAX_PARTICLES := 2200         # so viele Striche hat das Netz (Gewitter: alle); weniger Regen zeigt nur den ersten Teil
const RAIN_AREA := 24.0                  # Kantenlänge des Regenkastens um die Kamera (m); größer = dünner
const RAIN_HEIGHT := 12.0                # Höhe des Kastens
const RAIN_BELOW := 3.5                  # so weit reicht er unter die Kamera (Augenhöhe plus Bordstein)
const RAIN_SPEED := 17.0                 # Fallgeschwindigkeit (m/s)
const RAIN_DROP_LENGTH := 0.62           # Länge eines Strichs (m)
const RAIN_DROP_WIDTH := 0.010
const RAIN_ALPHA := 0.46
const RAIN_NIGHT_BRIGHTNESS := 0.5     # nachts ist der Regen so viel dunkler (1 = wie am Tag); die Laternen hellen ihn auf
const RAIN_LAMP_GLOW := 1.3              # wie stark er im Schein einer Laterne leuchtet (0 = gar nicht)
const RAIN_LAMP_RANGE := 7.5             # so weit reicht der Schein im Regen (m)
const RAIN_LAMP_TICK := 0.4              # die nächsten Laternen so oft neu suchen (Sekunden)
const RAIN_MIN_SHOWN := 0.06             # unter dieser Stärke gibt es noch keinen sichtbaren Regen

# --- Wetter: Gewitter ---
const LIGHTNING_MIN_GAP := 7.0           # Sekunden zwischen zwei Blitzen
const LIGHTNING_MAX_GAP := 26.0
const LIGHTNING_MIN_STORM := 0.55        # erst ab dieser Gewitterstärke blitzt es
const THUNDER_DELAY_MIN := 0.25          # Sekunden vom Blitz bis zum Donner (nah)
const THUNDER_DELAY_MAX := 4.2           # (fern)
const THUNDER_VOLUME_DB := -3.0
const DOUBLE_FLASH_CHANCE := 0.4         # so oft flackert ein Blitz ein zweites Mal

# --- Wetter: Töne ---
const RAIN_LIGHT_DB := -17.0             # Lautstärke bei voller Stärke der jeweiligen Schleife
const RAIN_HEAVY_DB := -11.0
const MUFFLE_INDOOR_DB := -9.0           # im Laden sind Regen und Wind dumpf und leiser (dB, abgezogen)
const MUFFLE_CAR_DB := -5.0              # im Auto etwas gedämpft (dB, abgezogen)
const WIND_SOUND_DB := -14.0             # Windschleife bei voller Stärke (Gewitter)
const WIND_SOUND_MIN := 0.12             # darunter ist es still

# --- Passanten bei Regen ---
const UMBRELLA_SHARE := 0.6              # so viele der Passanten in Reichweite tragen bei kräftigem Regen einen Schirm
const UMBRELLA_MIN_RAIN := 0.22          # ab dieser Regenstärke gehen Schirme auf
const UMBRELLA_MAX := 14                 # höchstens so viele Schirme gleichzeitig
const UMBRELLA_RANGE := 70.0             # nur nahe am Spieler (Meter)
const UMBRELLA_RADIUS := 0.52            # Schirmdach
const UMBRELLA_HEIGHT := 2.05            # Höhe der Spitze über dem Boden (Stiel in der Hand)
const HURRY_FACTOR := 1.28               # Gehtempo bei Regen (mal), bei Gewitter noch etwas mehr
const HURRY_MIN_RAIN := 0.3
const SHELTER_MIN_RAIN := 0.55           # ab hier stellen sich einige unter
const SHELTER_MAX := 6                   # so viele Passanten gleichzeitig unterstellen
const SHELTER_SHARE := 0.35              # Anteil der Passanten in Reichweite, die sich unterstellen
const SHELTER_RANGE := 60.0              # Passanten, die weiter weg sind, bleiben im Regen
const SHELTER_SPOT_RANGE := 45.0         # Unterstellplätze nur bis hierher vom Spieler
const SHELTER_TRACK_SECONDS := 90.0     # so lange zählt jemand als „untergestellt“ (danach geht er wieder seiner Wege)
const WEATHER_CHECK_EVERY := 1.5         # Sekunden zwischen zwei Durchgängen über die Passanten

# --- Verkehr bei Regen ---
const TRAFFIC_SPEED_RAIN := 0.82         # Tempo-Faktor bei Regen 1 (linear von 1)
const TRAFFIC_SPEED_FOG := 0.88          # und bei Nebel 1
const TRAFFIC_DENSITY_RAIN := 0.75       # Dichte-Faktor bei Regen 1

# --- Menschen am Platz ---
const PEOPLE_RANGE := 90.0               # nur Figuren innerhalb dieser Entfernung vom Spieler bleiben da; weiter weg werden sie abgebaut
const PEOPLE_RESERVE := 4                # so viele Straßenmenschen stehen fertig gebaut bereit (`figure_reserve.gd`)
const PEOPLE_BUDGET := 14                # alle Figuren dieses Systems zusammen (zusätzlich zu den Passanten und Kunden)
const ORPHAN_MIN_SECONDS := 20.0         # eine vom Spiel übernommene Figur (umgehauen, geflohen) bleibt mindestens so lange
const ORPHAN_FAR := 60.0                 # dann wird sie entfernt, sobald sie weiter weg und nicht im Bild ist
const ORPHAN_MAX_SECONDS := 300.0        # spätestens nach so langer Zeit (wenn gerade niemand hinsieht)
const PEOPLE_POP_SAFE := 45.0            # näher als das erscheint niemand im Bild (nur hinter dem Spieler oder um die Ecke)
const PEOPLE_SCARED_PAUSE := 20.0        # nach einem Schreck (jemand flieht, liegt) kommt so viele Sekunden niemand Neues dazu
const PEOPLE_TICK := 2.0                 # Sekunden zwischen zwei Planungsdurchgängen
const CAFE_GUESTS_MAX := 4               # Gäste an den Tischen draußen (Stühle aus der Welt)
const CAFE_HOURS := [10.0, 22.0]         # so lange sitzen Gäste draußen (nicht bei Regen)
const CAFE_STAY := [60.0, 160.0]         # Sekunden Aufenthalt
const GROUPS_MAX := 2                    # Gesprächsgruppen gleichzeitig
const GROUP_SIZE := [2, 4]
const GROUP_HOURS := [9.0, 25.0]
const GROUP_STAY := [50.0, 140.0]
const GROUP_RADIUS := 0.95               # Kreis der Gruppe (m)
const GROUP_LAUGH_EVERY := [8.0, 22.0]   # Gesten und Lachen
const SMOKERS_MAX := 3
const SMOKER_HOURS := [18.0, 27.0]       # vor Kneipen und Bars am Abend und in der Nacht (bis 3 Uhr)
const SMOKER_STAY := [40.0, 110.0]
const SMOKER_KINDS := ["kneipe", "bar", "club"]
const WAITERS_MAX := 3
const WAITER_HOURS := [8.0, 23.0]        # Wartende am Ladeneingang (Handy, Telefonat), nicht bei Regen
const WAITER_STAY := [30.0, 90.0]
const WAITER_ACTS := ["phone", "call"]
const BUSKER_HOURS := [17.0, 22.5]       # Straßenmusiker abends
const BUSKER_NIGHTLY_CHANCE := 0.75      # so oft kommt er an einem Abend (aus dem Tag gewürfelt)
const BUSKER_HEARING := 38.0             # so weit hört man die Gitarre (Meter)
const BUSKER_VOLUME_DB := -9.0
const BUSKER_TIP := [0.5, 2.0]           # Euro, wenn man ihm etwas gibt (E)
const BUSKER_COIN_MAX := 40              # Münzen im Hut (nur Anzeige)
const DRUNK_HOURS := [23.0, 28.0]        # nachts bis 4 Uhr
const DRUNK_MAX := 2
const DRUNK_SPEED := 0.85                # m/s (langsam, schwankend)
const DRUNK_SWAY := 0.55                 # seitliches Torkeln (m), Periode DRUNK_SWAY_PERIOD
const DRUNK_SWAY_PERIOD := 2.4
const DELIVERY_MAX := 2
const DELIVERY_HOURS := [6.0, 11.0]      # Lieferanten morgens
const DELIVERY_STAY := [20.0, 45.0]      # so lange sind sie mit Kisten beschäftigt

# --- Tauben und Krähen ---
const PIGEON_COUNT := 14                 # Taubenschwarm am Platz (10 bis 20)
const PIGEON_HOME_RADIUS := 7.0          # Futterstelle: Radius, in dem sie landen
const PIGEON_HOME_RELOCATE := 45.0       # Sekunden, dann wechselt der Schwarm zu einem anderen Platz
const PIGEON_SCATTER_PLAYER := 4.2       # Spieler näher als so viel: sie fliegen auf (Meter)
const PIGEON_SCATTER_RUN := 7.0          # Läuft der Spieler, schon früher
const PIGEON_SCATTER_VEHICLE := 12.0     # Auto oder Rad näher als so viel (und schnell)
const PIGEON_SCATTER_SPEED := 3.5        # so schnell muss ein Fahrzeug dafür sein (m/s)
const PIGEON_FLY_SPEED := 6.5            # m/s
const PIGEON_WALK_SPEED := 0.5
const PIGEON_FLY_TIME := [3.0, 7.5]      # Sekunden in der Luft nach dem Auffliegen, bis die Landung beginnt
const PIGEON_FLOCK_HEIGHT := [4.0, 9.0]  # Flughöhe
const PIGEON_SIZE := 0.26                # Körperlänge (m)
const PIGEON_ACTIVE_RANGE := 120.0       # weiter vom Spieler weg schläft der Schwarm
const PIGEON_RAIN_LEAVE := 0.6           # bei Regen ab dieser Stärke suchen Tauben und Krähen Schutz (sind weg) ...
const PIGEON_RAIN_RETURN := 0.35         # ... und kommen unter dieser Stärke wieder
const PIGEON_LEAVE_TIME := 5.0          # Sekunden, die ein Vogel zur Schlafenszeit noch fliegt, dann ist er weg
const PIGEON_NIGHT := [22.0, 5.0]        # nachts schlafen Tauben (keine am Boden)
const PIGEON_COO_EVERY := [6.0, 20.0]
const CROW_COUNT := 2
const CROW_HOURS := [21.0, 28.0]

# --- Fenster, Wind, Papier ---
const WINDOW_LIT_BY_HOUR := [            # (Stunde, Anteil beleuchteter Fenster); dazwischen verbunden, 24 = 0
	[0.0, 0.10], [3.0, 0.05], [5.0, 0.12], [6.5, 0.32], [8.0, 0.16], [16.0, 0.22], [18.0, 0.55], [21.0, 0.62],
	[23.0, 0.36], [24.0, 0.10],
]
const TV_FLICKER_BY_HOUR := [[0.0, 0.5], [2.0, 0.2], [6.0, 0.0], [17.0, 0.0], [19.0, 0.5], [22.0, 0.9], [24.0, 0.5]]
const WIND_GUST_PERIOD := 17.0           # Sekunden, in denen der Wind auf- und abschwillt
const LITTER_MAX := 24                   # Papierstücke (Teilchen), die bei Wind wehen
const LITTER_WIND_MIN := 0.2             # erst ab dieser Böenstärke weht Papier
const LITTER_RAIN_MAX := 0.4             # bei stärkerem Regen weht nichts (nasses Papier fliegt nicht)
const LITTER_RANGE := 14.0               # um den Spieler herum (Meter)
const LITTER_SPEED := 3.5                # Windgeschwindigkeit bei voller Stärke (m/s)
const LITTER_LIFETIME := 4.0
const LANTERN_HUM_RANGE := 16.0          # so nah an einer Laterne hört man sie
const LANTERN_HUM_SLOTS := 3             # höchstens so viele brummen gleichzeitig
const LANTERN_HUM_DB := -26.0
const LANTERN_HEIGHT := 4.4              # Lampenkopf über dem Boden (Meter)
const LANTERN_HOURS := [18.5, 30.5]      # brennen von abends bis in den Morgen (30,5 = 6:30 am nächsten Tag)

# --- Autoradio ---
const RADIO_STATIONS := [
	["Radio Rheinblick", "radio_beat"],
	["Stadtfunk Nachrichten", "radio_talk"],
	["Kammerklang", "radio_classic"],
]
const RADIO_VOLUME_DB := -13.0
const RADIO_DAMAGE_OFF := 70.0           # ab diesem Gesamtschaden am Auto fällt das Radio aus
const RADIO_DAMAGE_MUFFLED := 35.0       # ab hier knistert und dumpft es
const RADIO_KEY := KEY_Y                 # Sender wechseln (R ist Nachladen)
const RADIO_START_STATION := -1          # −1 = zuletzt gehörter Sender, sonst Nummer; der erste Einstieg beginnt mit Sender 0
