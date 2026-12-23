extends RefCounted
## Wie ein Auto abbrennt und zerfällt (Auftrag 66, docs/autobrand.md): nur Daten. Zeiten laufen auf der Zündschnur (`EXPLODE_DELAY`), beim
## Löschen bleiben sie also stehen.

# --- Abbrennen: der Brand frisst sich vom Motorraum nach hinten (Weite in Wagenlängen je Anteil der Zündschnur) ---
const REACH := [Vector2(0.0, 0.05), Vector2(0.25, 0.26), Vector2(0.6, 0.62), Vector2(0.95, 1.1)]
## Kleine Knalle und Verformungen, bevor es richtig kracht. `at` = Sekunden Brand; `what`: "hood" Haube springt auf, "sag" Blech sackt ein.
const STEPS := [
	{"at": 1.4, "what": "sag", "z": -0.30, "y": 0.62, "deep": 26.0},
	{"at": 2.6, "what": "hood", "boom": 0.34},
	{"at": 4.4, "what": "sag", "z": 0.02, "y": 1.0, "deep": 34.0},
	{"at": 6.2, "what": "sag", "z": 0.16, "y": 1.0, "deep": 40.0},
]
const PANE_LAG := 0.12                   # Scheiben platzen, sobald das Feuer so weit (Wagenlängen) an ihnen vorbei ist
const TIRE_LAG := 0.10

# --- Zerfall: mehrere Explosionen nacheinander. `after` = Sekunden nach dem ersten Knall, `parts` lösen sich, `wheels` = so viele Räder fliegen,
# `z` = Ort in halben Wagenlängen (−1 vorn), `size` = Bild und Klang, `blast` = Druckwelle (0 = keine) ---
const BLASTS := [
	{"after": 0.0, "parts": ["hood", "bumper_f", "door_l", "door_r", "engine"], "wheels": 1, "z": -0.5, "size": 0.85, "blast": 1.0, "kick": 1.0},
	{"after": 0.75, "parts": ["trunk", "roof", "door_rl", "door_rr", "bumper_r"], "wheels": 1, "z": 0.55, "size": 1.1, "blast": 0.7, "kick": 1.15},
	{"after": 2.3, "parts": ["seat"], "wheels": 1, "z": -0.6, "size": 0.45, "blast": 0.0, "kick": 0.6},
	{"after": 4.1, "parts": [], "wheels": 0, "z": 0.4, "size": 0.38, "blast": 0.0, "kick": 0.4},
]
const PART_KICK := Vector2(2.6, 5.5)     # m/s vom Auto weg
const PART_UP := Vector2(3.5, 7.5)
const PART_SPIN := 9.0                   # rad/s
const PART_LIFE := 50.0                  # s, dann verschwindet ein Teil
const PART_FIRE := ["hood", "engine", "roof", "wheel", "trunk", "seat", "roof_2", "rear", "left_2", "right_1"]      # diese brennen am Boden weiter …
const PART_FIRE_TIME := Vector2(5.0, 11.0)
const PART_FIRES_MAX := 6                # … aber nie mehr als so viele gleichzeitig
const COOL_TIME := 16.0                  # s, bis das Blech nicht mehr glüht
const MASS := {"hood": 18.0, "trunk": 16.0, "roof": 24.0, "engine": 120.0, "wheel": 18.0, "seat": 12.0, "bumper_f": 9.0, "bumper_r": 9.0, "roof_1": 55.0, "roof_2": 55.0, "roof_3": 55.0, "front": 40.0, "rear": 60.0}
# --- Bus: Bleche in Feldern, zu jedem Knall lösen sich welche (der Rest bleibt am Gerippe hängen). Heckmotor, also zuerst hinten ---
const BUS_FIELDS := 4                    # so viele Felder von vorn (0) nach hinten je Seite und Dach
const BUS_BLASTS := [
	["rear", "left_3", "right_3", "roof_3"],
	["roof_2", "left_2", "right_1", "roof_1"],
	["right_2", "front"],
	["left_0"],
]
const MASS_DOOR := 22.0
