class_name CarryData
extends RefCounted
## Was Leute bei sich haben, als Daten: eine Zeile je Ding (docs/alltag.md).
##  model  Name in `AlltagModels` (auch Ladenmodelle), mehrere = einer davon fest aus dem Seed
##  hold   Halteart: hang (hängt an der Hand und pendelt), arm (hängt am Unterarm), level (bleibt aufrecht), fixed (fest an der Hand),
##         roll (rollt an der Hand hinterher), stick (Gehstock), push (wird geschoben, beide Hände), back (auf dem Rücken), head (am Kopf)
##  pose   Handhaltung aus `POSES` ("" = der Arm schwingt wie immer, nur etwas weiter außen)
##  hand   "off" freie Hand, "main" Haupthand, "both"
##  w      Gewicht beim Würfeln; dazu `sex`, `age` (0 jung, 1 mittel, 2 alt), `hours` [von, bis], `rain` 0 = nicht bei Regen
##  tint   Farben, aus denen die Person ihre hat
##  spill  was herausfällt: [[Modell, Anzahl], …]; `keep` = das Ding selbst bleibt dabei in der Hand; `break` = Modell nach dem Aufprall
##  acts   Handlungen aus `DoingsData`, die nur mit diesem Ding gehen, z. B. trinken
##  shadow 1 = groß genug für einen Schatten

const BAGS: Array[Color] = [Color(0.75, 0.70, 0.55), Color(0.17, 0.22, 0.30), Color(0.52, 0.16, 0.14), Color(0.20, 0.32, 0.24), Color(0.10, 0.10, 0.11), Color(0.45, 0.30, 0.18)]
const PLASTIC: Array[Color] = [Color(0.92, 0.92, 0.90), Color(0.82, 0.70, 0.14), Color(0.16, 0.40, 0.62), Color(0.72, 0.15, 0.13), Color(0.18, 0.46, 0.28)]
const DARK: Array[Color] = [Color(0.09, 0.09, 0.10), Color(0.13, 0.16, 0.22), Color(0.24, 0.13, 0.10), Color(0.32, 0.29, 0.26)]

const POSES := {
	"traegt": {"anchor": "DEF-hips", "at": Vector3(0.25, -0.12, 0.02), "pole": Vector3(1.0, -0.1, -1.0), "grip": 0.8, "w": 0.65},
	"schiebt": {"anchor": "DEF-hips", "at": Vector3(0.24, 0.0, 0.25), "pole": Vector3(0.6, -0.4, -1.0), "grip": 0.7},
	"becher": {"anchor": "DEF-spine.002", "at": Vector3(0.10, -0.05, 0.27), "pole": Vector3(0.6, -1.0, -0.2), "palm": Vector3(-0.2, -0.05, 0.27), "grip": 0.55},
	"trinkt": {"anchor": "DEF-head", "at": Vector3(0.05, -0.06, 0.18), "pole": Vector3(0.55, -1.0, -0.1), "palm": Vector3(-0.2, 0.0, 0.2), "grip": 0.55},
	"eis": {"anchor": "DEF-spine.003", "at": Vector3(0.08, -0.10, 0.28), "pole": Vector3(0.6, -1.0, -0.1), "palm": Vector3(-0.3, -0.10, 0.28), "grip": 0.7},
	"isst": {"anchor": "DEF-head", "at": Vector3(0.04, -0.13, 0.17), "pole": Vector3(0.5, -1.0, -0.1), "palm": Vector3(-0.2, -0.08, 0.17), "grip": 0.6},
	"unterarm": {"anchor": "DEF-hips", "at": Vector3(0.14, 0.22, 0.22), "pole": Vector3(0.9, -0.9, -0.7), "grip": 0.5},
	"strauss": {"anchor": "DEF-spine.002", "at": Vector3(0.07, -0.02, 0.26), "pole": Vector3(0.7, -1.0, -0.1), "palm": Vector3(-0.2, -0.02, 0.26), "grip": 0.75},
	"tablett": {"anchor": "DEF-hips", "at": Vector3(0.13, 0.17, 0.33), "pole": Vector3(0.9, -0.8, -0.5), "palm": Vector3(0.13, 0.6, 0.33), "grip": 0.15},
	"paket": {"anchor": "DEF-hips", "at": Vector3(0.20, 0.16, 0.33), "pole": Vector3(1.0, -0.7, -0.5), "palm": Vector3(0.0, 0.2, 0.33), "grip": 0.2},
	"zieht": {"anchor": "DEF-hips", "at": Vector3(0.24, -0.06, -0.14), "pole": Vector3(0.8, 0.0, -1.0), "grip": 0.8},
	"stock": {"anchor": "DEF-hips", "at": Vector3(0.25, -0.03, 0.13), "pole": Vector3(0.7, -0.2, -1.0), "grip": 0.8, "swing": 0.10},
	"zeitung": {"anchor": "DEF-spine.003", "at": Vector3(0.27, -0.12, 0.34), "pole": Vector3(1.0, -0.8, -0.2), "palm": Vector3(0.0, -0.12, 0.34), "grip": 0.6},
	"leine": {"anchor": "DEF-hips", "at": Vector3(0.20, 0.10, 0.17), "pole": Vector3(0.9, -0.8, -0.8), "grip": 0.8},
	# Haltungen der kleinen Handlungen (DoingsData)
	"nase": {"anchor": "DEF-head", "at": Vector3(0.03, -0.02, 0.15), "pole": Vector3(0.6, -1.0, 0.1), "palm": Vector3(0.0, 0.02, 0.05), "grip": 0.35},
	"armbeuge": {"anchor": "DEF-head", "at": Vector3(-0.24, -0.02, 0.10), "pole": Vector3(0.1, 0.1, 1.0)},
	"tasche_a": {"anchor": "DEF-hips", "at": Vector3(0.17, 0.02, 0.10), "pole": Vector3(1.0, -0.2, -0.8), "wobble": Vector3(0.012, 0.03, 0.02), "freq": 1.6},
	"tasche_b": {"anchor": "DEF-hips", "at": Vector3(0.15, 0.03, -0.13), "pole": Vector3(1.0, -0.2, -0.8), "wobble": Vector3(0.012, 0.03, 0.01), "freq": 1.4},
	"brust": {"anchor": "DEF-spine.003", "at": Vector3(-0.04, -0.08, 0.16), "pole": Vector3(0.9, -1.0, 0.1), "wobble": Vector3(0.03, 0.02, 0.0), "freq": 1.5},
	"zeigt": {"anchor": "DEF-spine.003", "at": Vector3(0.12, 0.05, 0.50), "pole": Vector3(0.6, -1.0, 0.0), "palm": Vector3(0.12, -0.5, 0.5)},
	"vorhalten": {"anchor": "DEF-spine.003", "at": Vector3(0.06, -0.12, 0.30), "pole": Vector3(0.7, -1.0, 0.0), "palm": Vector3(0.06, 0.4, 0.3), "grip": 0.35},
	"hoch": {"anchor": "DEF-head", "at": Vector3(0.24, 0.20, 0.10), "pole": Vector3(0.9, -0.2, -0.3)},
	"winkt": {"anchor": "DEF-head", "at": Vector3(0.26, 0.26, 0.08), "pole": Vector3(0.9, -0.2, -0.2), "wobble": Vector3(0.09, 0.02, 0.0), "freq": 2.4},
	"strecken": {"anchor": "DEF-head", "at": Vector3(0.20, 0.36, -0.02), "pole": Vector3(1.0, 0.2, 0.2)},
	"umarmt_o": {"anchor": "DEF-spine.003", "at": Vector3(-0.06, 0.06, 0.38), "pole": Vector3(1.0, 0.1, 0.4)},
	"umarmt_u": {"anchor": "DEF-spine.003", "at": Vector3(-0.04, -0.12, 0.36), "pole": Vector3(1.0, -0.5, 0.3)},
	"schimpft_a": {"anchor": "DEF-spine.003", "at": Vector3(0.18, 0.02, 0.36), "pole": Vector3(0.8, -1.0, 0.0), "wobble": Vector3(0.10, 0.10, 0.06), "freq": 2.1},
	"schimpft_b": {"anchor": "DEF-spine.003", "at": Vector3(0.28, -0.05, 0.28), "pole": Vector3(0.8, -1.0, 0.0), "wobble": Vector3(0.08, 0.09, 0.05), "freq": 1.7},
	"abwehr": {"anchor": "DEF-spine.003", "at": Vector3(0.12, 0.0, 0.40), "pole": Vector3(0.8, -1.0, 0.0), "palm": Vector3(0.12, 0.05, 1.2)},
	"kamera": {"anchor": "DEF-head", "at": Vector3(0.07, -0.02, 0.33), "pole": Vector3(0.8, -1.0, 0.0), "palm": Vector3(-0.4, 0.0, 0.33), "grip": 0.5},
	"dach": {"anchor": "DEF-head", "at": Vector3(0.02, 0.17, 0.06), "pole": Vector3(1.0, 0.2, 0.3), "palm": Vector3(0.0, -0.4, 0.0)},
	"kopf": {"anchor": "DEF-head", "at": Vector3(0.10, 0.08, 0.03), "pole": Vector3(1.0, -0.2, 0.4), "palm": Vector3(0.0, 0.05, 0.0)},
	"ohren": {"anchor": "DEF-head", "at": Vector3(0.10, 0.04, 0.02), "pole": Vector3(1.0, -0.3, 0.3), "palm": Vector3(0.0, 0.04, 0.0)},
	"wirft": {"anchor": "DEF-spine.003", "at": Vector3(0.20, 0.10, 0.42), "pole": Vector3(0.6, -0.8, 0.0)},
	"boden": {"anchor": "DEF-hips", "at": Vector3(0.10, -0.62, 0.48), "pole": Vector3(0.8, 0.2, -1.0), "grip": 0.4},
	"zieht_figur": {"anchor": "DEF-spine.003", "at": Vector3(-0.02, -0.18, 0.50), "pole": Vector3(0.8, -0.8, 0.0), "palm": Vector3(-0.02, -0.7, 0.5), "grip": 0.55},
	"uhr_druecken": {"anchor": "DEF-spine.003", "at": Vector3(0.14, -0.16, 0.46), "pole": Vector3(0.8, -0.8, 0.0), "palm": Vector3(0.14, -0.7, 0.46), "grip": 0.3},
	"knie": {"anchor": "DEF-hips", "at": Vector3(0.13, -0.32, 0.30), "pole": Vector3(1.0, 0.2, -0.4)},
	"tippt": {"anchor": "DEF-spine.003", "at": Vector3(0.02, -0.02, 0.42), "pole": Vector3(0.6, -1.0, 0.0), "wobble": Vector3(0.05, 0.05, 0.0), "freq": 1.1},
}

const KINDS := {
	"einkauf_papier": {"model": ["tuete_papier"], "hold": "hang", "hand": "off", "w": 9.0, "shadow": 1, "swing": 0.5,
			"spill": [["orange", 4], ["brot_laib_c", 1], ["tetra_milch", 1]], "break": "tuete_papier_leer"},
	"einkauf_plastik": {"model": ["tuete_plastik"], "hold": "hang", "hand": "off", "w": 9.0, "tint": PLASTIC, "shadow": 1,
			"spill": [["apfel", 3], ["dose_konserve_a", 2], ["ei", 5]], "keep": true},
	"jutebeutel": {"model": ["jutebeutel"], "hold": "hang", "hand": "off", "w": 7.0, "tint": BAGS, "shadow": 1,
			"spill": [["apfel", 2], ["brot_laib_c", 1], ["buch_offen", 1]], "keep": true},
	"orangen": {"model": ["orangennetz"], "hold": "hang", "hand": "off", "w": 2.5, "spill": [["orange", 7]]},
	"handtasche": {"model": ["handtasche"], "hold": "arm", "pose": "unterarm", "hand": "off", "w": 6.0, "sex": "f", "tint": DARK, "shadow": 1,
			"spill": [["schluesselbund", 1], ["taschentuch", 1], ["handy", 1]], "keep": true},
	"kaffee": {"model": ["kaffeebecher"], "hold": "level", "pose": "becher", "hand": "off", "w": 8.0, "hours": [6.0, 14.0], "splat": "kaffee", "acts": ["trinken"]},
	"kaffee_spaet": {"model": ["kaffeebecher"], "hold": "level", "pose": "becher", "hand": "off", "w": 3.0, "hours": [14.0, 19.0], "splat": "kaffee", "acts": ["trinken"]},
	"eis": {"model": ["eis_a", "eis_b"], "hold": "level", "pose": "eis", "hand": "off", "w": 7.0, "hours": [12.0, 21.0], "rain": 0, "break": "eis_klecks", "acts": ["schlecken"]},
	"doener": {"model": ["doener_fertig"], "hold": "level", "pose": "eis", "hand": "off", "w": 5.0, "hours": [11.5, 24.0], "splat": "sosse", "acts": ["abbeissen"], "after": "knaeuel_0"},
	"brezel": {"model": ["brezel"], "hold": "level", "pose": "eis", "hand": "off", "w": 4.0, "hours": [6.0, 13.0], "acts": ["abbeissen"], "crumbs": 1},
	"blumen": {"model": ["strauss_0", "strauss_1", "strauss_2", "strauss_3"], "hold": "level", "pose": "strauss", "hand": "off", "w": 3.5, "hours": [9.0, 21.0], "shadow": 1, "acts": ["riechen"]},
	"koffer": {"model": ["koffer_0", "koffer_1"], "hold": "roll", "pose": "zieht", "hand": "off", "w": 5.0, "shadow": 1, "grip_h": 0.93, "len": 0.62, "sound": "rollen"},
	"hackenporsche": {"model": ["hackenporsche"], "hold": "roll", "pose": "zieht", "hand": "off", "w": 9.0, "age": [2], "hours": [7.0, 19.0], "tint": PLASTIC, "shadow": 1, "grip_h": 0.985, "len": 0.66, "sound": "rollen"},
	"rollator": {"model": ["rollator"], "hold": "push", "hand": "both", "w": 7.0, "age": [2], "hours": [7.0, 20.0], "tint": PLASTIC, "shadow": 1},
	"gehstock": {"model": ["gehstock"], "hold": "stick", "pose": "stock", "hand": "main", "w": 16.0, "age": [2]},
	"pizza": {"model": ["pizzakarton"], "hold": "level", "pose": "tablett", "hand": "both", "w": 3.0, "hours": [11.5, 24.0], "shadow": 1},
	"paket": {"model": ["paket"], "hold": "level", "pose": "paket", "hand": "both", "w": 3.5, "hours": [8.0, 20.0], "shadow": 1},
	"geige": {"model": ["geigenkasten"], "hold": "back", "hand": "", "w": 1.6, "tint": DARK, "shadow": 1},
	"kopfhoerer": {"model": ["kopfhoerer_an"], "hold": "head", "hand": "", "w": 5.0, "age": [0, 1], "tint": DARK, "acts": ["wippen"]},
	# w 0: nie gewürfelt, nur von `places.gd` ausgeteilt
	"zeitung": {"model": ["zeitung_offen"], "hold": "level", "pose": "zeitung", "hand": "both", "w": 0.0, "shadow": 1},
	"narrenkappe": {"model": ["narrenkappe"], "hold": "head", "hand": "", "w": 0.0, "shadow": 1},
	"rote_nase": {"model": ["rote_nase"], "hold": "head", "hand": "", "w": 0.0},
}

## So viele gehen mit leeren Händen (Anteil), je Alter jung, mittel, alt
const EMPTY := [0.42, 0.40, 0.22]
## Wer in den Händen nichts haben kann (Hände in den Taschen, verschränkt), bekommt höchstens etwas für Rücken und Kopf
const HANDLESS := ["back", "head"]
