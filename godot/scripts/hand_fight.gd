class_name HandFight
extends RefCounted
## Faustkampf in Ego-Sicht (Auftrag 56, Strang „haende“): Haltungen und Schläge als Daten, dazu die reine Rechnung (ohne Knoten).
## Beschreibung und Stellschrauben: `godot/docs/haende.md`, Abschnitt „Faustkampf“.
##
## Gedacht wird **vom Bild aus**, alle Orte stehen im Kamerabild (m: rechts, hoch, −Z nach vorn; x = y = 0 ist das Fadenkreuz) und
## gelten für die rechte Hand (die linke wird gespiegelt).
##
## Ruhige Haltungen (`REST`, `GUARD` …):
##   k  Knöchel    h  Richtung der Faust    b  Richtung des Handrückens    e  Ort des Ellbogens
##   c  Krümmung der Finger (0 offen, 1 Faust; fehlt = 1)    s  Größe der Hand (1 = echt)
##
## Schläge (zweite Runde, „niemand streckt nur den Arm aus“) sind eine **Kette aus Schulter, Ellbogen und Faust**. Jeder Schlüssel
## einer Bahn nennt alle drei: `sh` Schulter (wandert mit der Körperdrehung), `e` wohin der Ellbogen zeigt, `k` Knöchel. Der Ellbogen
## selbst wird aus den echten Längen gerechnet (`arm`). **`a` ist der Winkel im Ellbogen (Grad, 180 = gestreckt)**: Er hat seine eigene Kurve über
## die Zeit, damit der Arm sich im Schwung öffnet und danach wieder zusammenrollt statt als starrer Winkel durchs Bild zu fahren (Vorbild:
## Messungen an Boxern, Ellbogen im Treffer im Mittel rund 117° beim Haken, 100° beim Aufwärtshaken, am schnellsten kurz davor). Der Unterarm
## gibt die Richtung der Faust vor (gerades Handgelenk), `b` nur die Drehung darum. Gelenke laufen zeitlich versetzt (`LEAD_*`): erst der
## Körper, dann der Ellbogen, zuletzt die Faust.

# --- Haltungen ---
const REST := {"k": Vector3(0.27, -0.42, -0.42), "h": Vector3(-0.12, 0.3, -1.0), "b": Vector3(0.75, 0.65, 0.1), "e": Vector3(0.36, -0.62, -0.1), "c": 0.45}
const GUARD := {"k": Vector3(0.165, -0.13, -0.56), "h": Vector3(-0.22, 0.86, -0.46), "b": Vector3(0.7, -0.15, -0.7), "e": Vector3(0.25, -0.5, -0.4), "c": 0.86, "s": 0.92}
const BLOCK := {"k": Vector3(0.092, -0.01, -0.47), "h": Vector3(-0.1, 1.0, -0.08), "b": Vector3(0.45, 0.0, -0.9), "e": Vector3(0.155, -0.43, -0.45), "s": 0.92}
const RUN := {"k": Vector3(0.24, -0.35, -0.46), "h": Vector3(-0.25, 0.45, -0.85), "b": Vector3(0.95, 0.3, 0.0), "e": Vector3(0.36, -0.55, -0.12), "c": 0.75}
const CHARGE := {"k": Vector3(0.35, 0.0, -0.31), "e": Vector3(0.62, -0.08, -0.02), "sh": Vector3(0.25, -0.17, 0.12), "b": Vector3(0.5, 0.5, -0.6), "c": 1.0}
const COVER := Vector3(-0.035, 0.03, 0.05)       # so weit geht die andere Faust beim Schlag zum Kinn (Zuschlag auf die Deckung)

# --- Schläge ---
## Bahn: Deckung → `wind` (Ausholen) → `hit` (Fadenkreuz) → `past` (Ausschwung) → `back` (Rückweg, andere Bahn) → Deckung, Zeiten in `at`
## (Sekunden, die fünfte ist das Ende). Dazwischen glatte Bögen: `v0` Tempo der Faust am Umkehrpunkt, `v1` im Treffer (m/s im Bild).
## **`v1` macht die Schlagart**: Haken quer, Aufwärtshaken hoch, Überhand herunter.
## `cam`: Drehung der Kamera in Grad (Nicken hoch, Gieren nach links, Rollen nach links) beim Ausholen, beim Treffer und als Stoß, wenn es
## trifft; `dip` so weit duckt sich der Kopf (m). `push` Weg, den ein Getroffener rutscht (m), `dir` Richtung (rechts, hoch, vorn): dorthin fliegt auch der Kopf der getroffenen Person,
## `stop` Halt beim Treffer (s).
const STRIKES := {
	# Haken: Faust holt außen aus, der Arm öffnet sich im Schwung und rollt sich danach um den Gegner; Knöchel zur Mitte, Daumen oben
	"hook": {"side": 0, "at": [0.11, 0.215, 0.33, 0.5, 0.72], "stop": 0.035, "push": 0.2, "dir": Vector3(-0.85, 0.1, 0.5), "dip": 0.0,
		"v0": Vector3(1.0, 0.6, -3.4), "v1": Vector3(-7.6, 0.3, 1.2),
		"keys": {
			"wind": {"k": Vector3(0.47, -0.14, -0.37), "e": Vector3(0.5, -0.3, 0.05), "sh": Vector3(0.26, -0.3, 0.16), "a": 82, "b": Vector3(0.7, 0.4, -0.4), "c": 0.9},
			"hit": {"k": Vector3(0.0, 0.0, -0.56), "e": Vector3(0.5, 0.2, -0.95), "sh": Vector3(0.25, -0.26, 0.0), "a": 116, "b": Vector3(0.0, 0.35, -1.0), "s": 1.12},
			"past": {"k": Vector3(-0.37, -0.02, -0.42), "e": Vector3(0.14, 0.0, -0.66), "sh": Vector3(0.12, -0.27, -0.14), "a": 74, "b": Vector3(-0.5, 0.35, -0.8), "s": 1.06},
			"back": {"k": Vector3(-0.04, -0.23, -0.4), "e": Vector3(0.3, -0.45, -0.3), "sh": Vector3(0.18, -0.3, -0.02), "a": 58, "b": Vector3(0.3, 0.0, -0.9), "c": 0.88}},
		"cam": {"wind": Vector3(0.0, -2.4, 1.0), "hit": Vector3(-0.3, 3.8, 1.4), "shock": Vector3(0.3, 1.8, 1.8)}},
	# Aufwärtshaken: Arm fällt neben die Hüfte, schaufelt nach vorn und steigt steil durch die Mitte, Handfläche zum Spieler
	"upper": {"side": 1, "at": [0.12, 0.225, 0.345, 0.52, 0.74], "stop": 0.04, "push": 0.12, "dir": Vector3(-0.1, 0.8, 0.5), "dip": 0.05, "rise": true,
		"v0": Vector3(-0.4, -1.4, -3.0), "v1": Vector3(-1.0, 7.4, 0.6),
		"keys": {
			"wind": {"k": Vector3(0.25, -0.33, -0.36), "e": Vector3(0.34, -0.7, -0.02), "sh": Vector3(0.26, -0.3, 0.14), "a": 118, "b": Vector3(0.5, -0.8, -0.3), "c": 0.88},
			"hit": {"k": Vector3(0.0, 0.0, -0.54), "e": Vector3(0.14, -0.6, -0.46), "sh": Vector3(0.26, -0.36, 0.0), "a": 98, "b": Vector3(0.1, -0.1, -1.0), "s": 1.1},
			"past": {"k": Vector3(-0.1, 0.31, -0.42), "e": Vector3(0.13, -0.12, -0.62), "sh": Vector3(0.22, -0.3, -0.14), "a": 58, "b": Vector3(-0.1, 0.5, -1.0), "s": 1.05},
			"back": {"k": Vector3(0.23, 0.08, -0.44), "e": Vector3(0.42, -0.3, -0.32), "sh": Vector3(0.22, -0.3, 0.0), "a": 66, "b": Vector3(0.5, 0.0, -0.8), "c": 0.88}},
		"cam": {"wind": Vector3(-2.0, -1.4, 0.8), "hit": Vector3(3.4, 1.2, -0.8), "shock": Vector3(2.2, 0.3, 0.8)}},
	# Überhand: Faust hinter dem Ohr, der Arm klappt wie beim Werfen über den Kopf auf und fällt schräg herunter, Handfläche nach unten
	"over": {"side": 1, "at": [0.12, 0.23, 0.35, 0.52, 0.74], "stop": 0.04, "push": 0.14, "dir": Vector3(-0.35, -0.45, 0.8), "dip": 0.0,
		"v0": Vector3(0.2, 2.6, -2.4), "v1": Vector3(-3.4, -6.4, -0.6),
		"keys": {
			"wind": {"k": Vector3(0.37, 0.17, -0.32), "e": Vector3(0.55, -0.02, 0.06), "sh": Vector3(0.26, -0.24, 0.14), "a": 60, "b": Vector3(0.7, 0.3, 0.1), "c": 0.88},
			"hit": {"k": Vector3(0.0, 0.0, -0.57), "e": Vector3(0.42, 0.55, -0.36), "sh": Vector3(0.28, -0.16, 0.0), "a": 122, "b": Vector3(0.25, 0.8, -0.6), "s": 1.12},
			"past": {"k": Vector3(-0.25, -0.33, -0.48), "e": Vector3(0.3, 0.1, -0.46), "sh": Vector3(0.18, -0.24, -0.14), "a": 104, "b": Vector3(-0.1, 0.6, -0.8), "s": 1.06},
			"back": {"k": Vector3(0.08, -0.3, -0.42), "e": Vector3(0.38, -0.45, -0.2), "sh": Vector3(0.2, -0.3, -0.02), "a": 62, "b": Vector3(0.5, 0.2, -0.7), "c": 0.88}},
		"cam": {"wind": Vector3(1.8, -1.8, 0.8), "hit": Vector3(-3.0, 2.0, -0.4), "shock": Vector3(-2.0, 0.8, 0.8)}},
	# Körperhaken: kurz und tief in die Rippen, der ganze Körper duckt sich hinein
	"body": {"side": 0, "at": [0.1, 0.2, 0.31, 0.47, 0.68], "stop": 0.035, "push": 0.16, "dir": Vector3(-0.5, 0.1, 0.8), "dip": 0.09,
		"v0": Vector3(1.8, -0.8, -3.0), "v1": Vector3(-6.0, 2.2, 0.6),
		"keys": {
			"wind": {"k": Vector3(0.42, -0.24, -0.36), "e": Vector3(0.5, -0.5, 0.04), "sh": Vector3(0.26, -0.34, 0.16), "a": 78, "b": Vector3(0.6, 0.0, -0.6), "c": 0.9},
			"hit": {"k": Vector3(0.02, -0.17, -0.54), "e": Vector3(0.55, -0.08, -0.95), "sh": Vector3(0.26, -0.38, 0.0), "a": 106, "b": Vector3(0.0, 0.1, -1.0), "s": 1.1},
			"past": {"k": Vector3(-0.27, -0.06, -0.43), "e": Vector3(0.18, -0.24, -0.64), "sh": Vector3(0.14, -0.34, -0.14), "a": 70, "b": Vector3(-0.3, 0.2, -0.9), "s": 1.06},
			"back": {"k": Vector3(0.02, -0.03, -0.42), "e": Vector3(0.33, -0.35, -0.34), "sh": Vector3(0.18, -0.3, -0.02), "a": 60, "b": Vector3(0.4, 0.0, -0.9), "c": 0.88}},
		"cam": {"wind": Vector3(-1.0, -1.8, -0.6), "hit": Vector3(-1.8, 2.8, 1.6), "shock": Vector3(0.6, 1.4, 1.4)}},
	# Jab: selten, kurz, schnappt aus dem gebeugten Arm und bleibt im Treffer gebeugt
	"jab": {"side": 0, "at": [0.06, 0.14, 0.18, 0.31, 0.48], "stop": 0.03, "push": 0.1, "dir": Vector3(0, 0.15, 1), "dip": 0.0,
		"v0": Vector3(0.0, 0.2, -1.4), "v1": Vector3(-1.4, 1.1, -3.4),
		"keys": {
			"wind": {"k": Vector3(0.21, -0.11, -0.4), "e": Vector3(0.5, -0.45, -0.08), "sh": Vector3(0.22, -0.3, 0.12), "a": 62, "b": Vector3(0.7, 0.3, -0.4), "c": 0.9},
			"hit": {"k": Vector3(0.0, 0.0, -0.58), "e": Vector3(0.5, -0.32, -0.26), "sh": Vector3(0.2, -0.28, -0.02), "a": 132, "b": Vector3(0.3, 1.0, 0.0), "s": 1.18},
			"past": {"k": Vector3(-0.035, 0.03, -0.64), "e": Vector3(0.5, -0.3, -0.3), "sh": Vector3(0.18, -0.28, -0.04), "a": 140, "b": Vector3(0.2, 1.0, 0.0), "s": 1.18},
			"back": {"k": Vector3(0.13, -0.15, -0.46), "e": Vector3(0.45, -0.48, -0.22), "sh": Vector3(0.2, -0.3, 0.04), "a": 76, "b": Vector3(0.6, 0.2, -0.6), "c": 0.9}},
		"cam": {"wind": Vector3(0.2, -0.5, 0.2), "hit": Vector3(-0.2, 1.2, -0.5), "shock": Vector3(1.0, 0.3, 0.5)}},
	# Schwer: weit ausgeholter Schwinger, der ganze Körper dreht sich hinein, leicht von oben
	"heavy": {"side": 1, "at": [0.07, 0.2, 0.34, 0.56, 0.86], "stop": 0.07, "push": 0.0, "dir": Vector3(-0.8, 0.12, 0.75), "dip": 0.03,
		"v0": Vector3(1.4, 1.6, -4.0), "v1": Vector3(-9.0, -2.8, 1.2),
		"keys": {
			"wind": {"k": Vector3(0.47, 0.04, -0.33), "e": Vector3(0.52, -0.16, 0.08), "sh": Vector3(0.28, -0.24, 0.2), "a": 92, "b": Vector3(0.7, 0.4, -0.4)},
			"hit": {"k": Vector3(0.0, 0.0, -0.58), "e": Vector3(0.52, 0.32, -0.85), "sh": Vector3(0.28, -0.22, 0.02), "a": 128, "b": Vector3(0.0, 0.5, -1.0), "s": 1.14},
			"past": {"k": Vector3(-0.44, -0.17, -0.42), "e": Vector3(0.1, 0.02, -0.68), "sh": Vector3(0.08, -0.26, -0.18), "a": 84, "b": Vector3(-0.5, 0.4, -0.8), "s": 1.12},
			"back": {"k": Vector3(-0.04, -0.31, -0.4), "e": Vector3(0.3, -0.5, -0.3), "sh": Vector3(0.16, -0.32, -0.04), "a": 60, "b": Vector3(0.4, 0.0, -0.9), "c": 0.9}},
		"cam": {"wind": Vector3(0.8, -4.2, 1.8), "hit": Vector3(-1.4, 5.6, 1.6), "shock": Vector3(-0.8, 2.6, 2.4)}},
	# Wurf: offene Hand schnellt über die Schulter nach vorn (nur Bild, trifft selbst nichts)
	"throw": {"side": 1, "at": [0.02, 0.08, 0.16, 0.28, 0.44], "stop": 0.0, "push": 0.0, "dir": Vector3(0, 0, 1), "dip": 0.0,
		"v0": Vector3(0.0, 1.0, -1.0), "v1": Vector3(-1.4, -2.2, -2.0),
		"keys": {
			"wind": {"k": Vector3(0.27, 0.03, -0.36), "e": Vector3(0.6, 0.0, 0.0), "sh": Vector3(0.24, -0.18, 0.04), "b": Vector3(0.4, 0.5, -0.4), "c": 0.6},
			"hit": {"k": Vector3(0.12, 0.0, -0.56), "e": Vector3(0.5, 0.05, -0.2), "sh": Vector3(0.24, -0.12, -0.1), "b": Vector3(0.2, 1.0, 0.0), "c": 0.2},
			"past": {"k": Vector3(0.0, -0.2, -0.54), "e": Vector3(0.5, -0.1, -0.3), "sh": Vector3(0.18, -0.16, -0.14), "b": Vector3(0.1, 1.0, -0.2), "c": 0.15},
			"back": {"k": Vector3(0.12, -0.28, -0.44), "e": Vector3(0.4, -0.5, -0.2), "sh": Vector3(0.2, -0.26, 0.0), "b": Vector3(0.6, 0.3, -0.6), "c": 0.6}},
		"cam": {"wind": Vector3(0.4, -0.8, 0.4), "hit": Vector3(-0.9, 1.4, -0.7), "shock": Vector3.ZERO}},
	# Schubsen: beide offenen Handflächen stoßen aus gebeugten Armen vor (die Bahn gilt für beide Hände, `both`; `h` = Finger nach oben)
	"shove": {"side": 1, "both": true, "at": [0.08, 0.17, 0.25, 0.38, 0.56], "stop": 0.06, "push": 0.0, "dir": Vector3(0, 0.1, 1), "dip": 0.02,
		"v0": Vector3(0.0, 0.0, -0.8), "v1": Vector3(-0.3, 0.5, -3.6),
		"keys": {
			"wind": {"k": Vector3(0.15, -0.15, -0.36), "e": Vector3(0.6, -0.5, -0.1), "sh": Vector3(0.2, -0.26, 0.06), "h": Vector3(-0.1, 1.0, -0.4), "b": Vector3(0.1, 0.4, 1.0), "c": 0.25},
			"hit": {"k": Vector3(0.1, -0.12, -0.6), "e": Vector3(0.7, -0.4, -0.35), "sh": Vector3(0.2, -0.24, -0.14), "h": Vector3(-0.1, 1.0, -0.45), "b": Vector3(0.05, 0.45, 1.0), "c": 0.08, "s": 1.06},
			"past": {"k": Vector3(0.09, -0.1, -0.66), "e": Vector3(0.7, -0.4, -0.4), "sh": Vector3(0.19, -0.24, -0.18), "h": Vector3(-0.1, 1.0, -0.5), "b": Vector3(0.05, 0.5, 1.0), "c": 0.08, "s": 1.06},
			"back": {"k": Vector3(0.17, -0.2, -0.46), "e": Vector3(0.5, -0.5, -0.25), "sh": Vector3(0.2, -0.26, 0.0), "h": Vector3(-0.2, 1.0, -0.6), "b": Vector3(0.5, 0.2, 0.3), "c": 0.5}},
		"cam": {"wind": Vector3(0.8, 0.0, 0.0), "hit": Vector3(-1.4, 0.0, 0.0), "shock": Vector3(1.4, 0.0, 0.4)}},
}

## Auftrag 59 (`--anim=neu`): dieselben Schläge mit denselben Trefferzeiten, aber mit längerem Weg aus dem Körper. Der Ellbogen bleibt unten
## außen (vorher lag der Ärmel quer im Bild), Schulter und Kopf gehen weiter mit. Der Wurf hat hier ein echtes Ausholen und einen Durchschwung:
## `h` führt das Handgelenk (hinten abgeknickt, im Loslassen gerade, danach nach unten geklappt).
const STRIKES_NEW := {
	"jab": {"side": 0, "at": [0.05, 0.14, 0.175, 0.3, 0.5], "stop": 0.03, "push": 0.1, "dir": Vector3(0, 0.15, 1), "dip": 0.0,
		"v0": Vector3(-0.2, 0.3, -2.6), "v1": Vector3(-1.2, 0.7, -5.0),
		"keys": {
			"wind": {"k": Vector3(0.2, -0.13, -0.36), "e": Vector3(0.4, -0.5, -0.06), "sh": Vector3(0.24, -0.3, 0.14), "a": 54, "b": Vector3(0.9, 0.1, -0.3), "c": 0.92},
			"hit": {"k": Vector3(0.0, 0.0, -0.64), "e": Vector3(0.36, -0.4, -0.26), "sh": Vector3(0.17, -0.27, -0.1), "a": 138, "b": Vector3(0.25, 1.0, 0.0), "s": 1.14},
			"past": {"k": Vector3(-0.03, 0.015, -0.71), "e": Vector3(0.34, -0.36, -0.32), "sh": Vector3(0.15, -0.26, -0.15), "a": 146, "b": Vector3(0.1, 1.0, 0.0), "s": 1.14},
			"back": {"k": Vector3(0.12, -0.1, -0.46), "e": Vector3(0.4, -0.48, -0.2), "sh": Vector3(0.2, -0.3, 0.05), "a": 72, "b": Vector3(0.7, 0.3, -0.5), "c": 0.9}},
		"cam": {"wind": Vector3(0.3, -1.2, 0.4), "hit": Vector3(-0.5, 2.4, -0.9), "shock": Vector3(1.4, 0.5, 0.8)}},
	"over": {"side": 1, "at": [0.12, 0.23, 0.35, 0.53, 0.78], "stop": 0.045, "push": 0.14, "dir": Vector3(-0.35, -0.45, 0.8), "dip": 0.03,
		"v0": Vector3(0.3, 2.6, -2.6), "v1": Vector3(-3.2, -6.4, -1.0),
		"keys": {
			"wind": {"k": Vector3(0.38, 0.17, -0.31), "e": Vector3(0.5, -0.32, -0.1), "sh": Vector3(0.28, -0.26, 0.18), "a": 56, "b": Vector3(0.8, 0.2, 0.0), "c": 0.9},
			"hit": {"k": Vector3(0.0, 0.0, -0.6), "e": Vector3(0.46, -0.06, -0.23), "sh": Vector3(0.28, -0.2, -0.03), "a": 130, "b": Vector3(0.15, 1.0, -0.2), "s": 1.12},
			"past": {"k": Vector3(-0.14, -0.32, -0.53), "e": Vector3(0.27, -0.24, -0.36), "sh": Vector3(0.16, -0.26, -0.18), "a": 118, "b": Vector3(-0.2, 0.9, -0.5), "s": 1.06},
			"back": {"k": Vector3(0.05, -0.34, -0.42), "e": Vector3(0.36, -0.5, -0.2), "sh": Vector3(0.2, -0.3, -0.02), "a": 64, "b": Vector3(0.6, 0.3, -0.6), "c": 0.88}},
		"cam": {"wind": Vector3(1.8, -3.4, 1.4), "hit": Vector3(-2.8, 4.0, -1.4), "shock": Vector3(-2.2, 1.0, 1.0)}},
	"hook": {"side": 0, "at": [0.11, 0.215, 0.325, 0.5, 0.76], "stop": 0.045, "push": 0.2, "dir": Vector3(-0.85, 0.1, 0.5), "dip": 0.02,
		"v0": Vector3(1.4, 0.8, -3.6), "v1": Vector3(-7.8, 0.4, 0.8),
		"keys": {
			"wind": {"k": Vector3(0.46, -0.17, -0.34), "e": Vector3(0.5, -0.42, 0.02), "sh": Vector3(0.28, -0.3, 0.2), "a": 78, "b": Vector3(0.7, 0.4, -0.4), "c": 0.9},
			"hit": {"k": Vector3(0.0, 0.0, -0.56), "e": Vector3(0.54, 0.02, -0.7), "sh": Vector3(0.26, -0.28, -0.02), "a": 112, "b": Vector3(0.0, 0.5, -1.0), "s": 1.1},
			"past": {"k": Vector3(-0.33, 0.05, -0.52), "e": Vector3(0.16, -0.2, -0.56), "sh": Vector3(0.1, -0.29, -0.18), "a": 76, "b": Vector3(-0.5, 0.35, -0.8), "s": 1.05},
			"back": {"k": Vector3(-0.05, -0.28, -0.4), "e": Vector3(0.28, -0.52, -0.28), "sh": Vector3(0.17, -0.32, -0.04), "a": 58, "b": Vector3(0.3, 0.0, -0.9), "c": 0.88}},
		"cam": {"wind": Vector3(-0.4, -3.8, 1.6), "hit": Vector3(-0.3, 5.4, 2.0), "shock": Vector3(0.4, 2.4, 2.2)}},
	"upper": {"side": 1, "at": [0.12, 0.225, 0.34, 0.52, 0.78], "stop": 0.05, "push": 0.12, "dir": Vector3(-0.1, 0.8, 0.5), "dip": 0.085, "rise": true,
		"v0": Vector3(-0.6, -1.0, -3.0), "v1": Vector3(-0.8, 6.8, -0.8),
		"keys": {
			"wind": {"k": Vector3(0.27, -0.37, -0.34), "e": Vector3(0.36, -0.7, 0.0), "sh": Vector3(0.28, -0.36, 0.18), "a": 104, "b": Vector3(0.5, -0.8, -0.3), "c": 0.9},
			"hit": {"k": Vector3(0.0, 0.0, -0.56), "e": Vector3(0.15, -0.6, -0.42), "sh": Vector3(0.26, -0.38, -0.02), "a": 100, "b": Vector3(0.1, -0.1, -1.0), "s": 1.08},
			"past": {"k": Vector3(-0.07, 0.2, -0.52), "e": Vector3(0.14, -0.4, -0.42), "sh": Vector3(0.24, -0.38, -0.1), "a": 78, "b": Vector3(-0.1, 0.4, -1.0), "s": 1.03},
			"back": {"k": Vector3(0.24, 0.05, -0.46), "e": Vector3(0.36, -0.42, -0.3), "sh": Vector3(0.24, -0.34, 0.0), "a": 66, "b": Vector3(0.6, 0.0, -0.8), "c": 0.88}},
		"cam": {"wind": Vector3(-3.0, -2.4, 1.2), "hit": Vector3(4.2, 1.8, -1.2), "shock": Vector3(2.8, 0.4, 1.0)}},
	"throw": {"side": 1, "at": [0.055, 0.14, 0.24, 0.42, 0.66], "stop": 0.0, "push": 0.0, "dir": Vector3(0, 0, 1), "dip": 0.03,
		"v0": Vector3(-0.2, 1.4, -2.6), "v1": Vector3(-2.6, -1.4, -4.2),
		"keys": {
			"wind": {"k": Vector3(0.35, 0.12, -0.33), "e": Vector3(0.6, -0.12, 0.0), "sh": Vector3(0.28, -0.22, 0.16), "h": Vector3(0.0, 0.85, -0.35), "b": Vector3(1.0, 0.05, 0.15), "a": 66, "c": 0.7},
			"hit": {"k": Vector3(0.14, 0.09, -0.6), "e": Vector3(0.44, -0.24, -0.16), "sh": Vector3(0.24, -0.2, -0.08), "h": Vector3(-0.15, 0.3, -1.0), "b": Vector3(1.0, 0.25, 0.0), "a": 138, "c": 0.35},
			"past": {"k": Vector3(-0.13, -0.24, -0.58), "e": Vector3(0.32, -0.4, -0.22), "sh": Vector3(0.16, -0.26, -0.2), "h": Vector3(-0.4, -0.55, -0.85), "b": Vector3(0.6, 0.8, -0.5), "a": 156, "c": 0.12},
			"back": {"k": Vector3(0.0, -0.46, -0.42), "e": Vector3(0.36, -0.55, -0.16), "sh": Vector3(0.2, -0.3, -0.02), "h": Vector3(-0.3, 0.0, -1.0), "b": Vector3(0.5, 0.8, -0.2), "a": 112, "c": 0.35}},
		"cam": {"wind": Vector3(1.4, -3.6, 1.6), "hit": Vector3(-1.6, 2.8, -1.2), "shock": Vector3.ZERO}},
}
## Ausholen zum Wurf (volle Kraft) und die freie Hand, die dabei zum Ziel zeigt
const THROW_COCK := {"k": Vector3(0.345, 0.04, -0.34), "e": Vector3(0.6, -0.2, 0.0), "sh": Vector3(0.27, -0.24, 0.13), "h": Vector3(0.0, 0.8, -0.5), "b": Vector3(1.0, 0.0, 0.1), "c": 0.7}
const THROW_AIM := {"k": Vector3(0.2, -0.2, -0.6), "h": Vector3(-0.1, 0.5, -1.0), "b": Vector3(0.6, 0.75, 0.2), "e": Vector3(0.34, -0.5, -0.24), "c": 0.22}
static var neu := false            # gesetzt von `Hands`, wenn die neue Bewegung läuft

## Welche Schläge ein Tipp zieht (Gewicht) und welche beim dritten, stärkeren. Die Hände wechseln sich ab, eine Art kommt nie zweimal
## hintereinander (`next_kind`).
const MIX := {"hook": 3.0, "upper": 2.6, "over": 2.4, "body": 2.0, "jab": 0.9}
const MIX_STRONG := {"hook": 1.0, "upper": 1.0, "over": 1.0}

# --- Stellschrauben ---
const MISS_SLOWER := 0.06          # so viel länger dauert das Zurückziehen nach einem Fehlschlag (s)
const LANDED_SWING := 0.85         # Anteil des Ausschwungs, der nach einem Treffer bleibt (der Körper bremst die Faust, sie zieht aber durch)
const LANDED_SPEED := 0.6          # und Anteil des Tempos gleich nach dem Treffer
const STOP_CREEP := 0.25           # Halt beim Treffer: so langsam läuft der Schlag weiter (0 = friert ein)
const LEAD_BODY := 0.045           # Peitsche: so viel Vorsprung (s) hat die Schulter vor der Faust
const LEAD_ELBOW := 0.026          # und der Ellbogen
const HOME_FROM := 0.35            # ab diesem Anteil des Rückwegs geht der Arm in die Haltung der Deckung über
const UPPER_ARM := 0.3             # Länge des Oberarms (m, Raum der Hände)
const VARY := {"tilt": 9.0, "high": 0.02, "wide": 0.12, "speed": 0.06}     # kleine Abweichung je Schlag: Bahn gekippt (Grad), Höhe des Ausholens (m), Weite, Tempo
const DEPTH_MIN := 0.42            # näher als das trifft die Faust nie (m vor der Kamera: sonst füllt sie das Bild)
const DEPTH_MAX := 0.78            # weiter als das reicht kein Arm
const CHAIN_WINDOW := 1.1          # so lange nach einem Schlag geht die Reihe weiter (wie `ActionsBalance.COMBO_WINDOW`)


static func has(kind: String) -> bool:
	return STRIKES.has(kind)


static func data(kind: String) -> Dictionary:
	if neu and STRIKES_NEW.has(kind):
		return STRIKES_NEW[kind]
	return STRIKES.get(kind, STRIKES["hook"])


## Sekunden vom Beginn bis zum Trefferbild.
static func hit_time(kind: String) -> float:
	return float((data(kind)["at"] as Array)[1])


## Dauer des Schlags bis zurück in die Deckung (ohne Halt beim Treffer).
static func length(kind: String, landed: bool) -> float:
	return float((data(kind)["at"] as Array)[4]) + (0.0 if landed else MISS_SLOWER)


## Abweichung eines Schlags aus einem eigenen Würfel (`VARY`); ohne Würfel die reine Bahn.
static func vary(rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null:
		return {"tilt": 0.0, "high": 0.0, "wide": 1.0, "speed": 1.0}
	return {"tilt": rng.randf_range(-1.0, 1.0) * float(VARY["tilt"]), "high": rng.randf_range(-1.0, 1.0) * float(VARY["high"]),
		"wide": 1.0 + rng.randf_range(-1.0, 1.0) * float(VARY["wide"]), "speed": 1.0 + rng.randf_range(-1.0, 1.0) * float(VARY["speed"])}


## Nächste Schlagart: nie dieselbe wie `last`, beim stärkeren dritten Schlag nur eine mit Wucht.
static func next_kind(rng: RandomNumberGenerator, last: String, strong := false) -> String:
	var table: Dictionary = MIX_STRONG if strong else MIX
	var sum := 0.0
	for k in table:
		if k != last:
			sum += float(table[k])
	var roll := rng.randf() * sum
	var out := "hook"
	for k in table:
		if k == last:
			continue
		out = k
		roll -= float(table[k])
		if roll <= 0.0:
			break
	return out


## Haltung aus den Daten in Zahlen, für die linke Hand gespiegelt: {k, q (Drehung der Hand), e, c, s}.
static func resolve(p: Dictionary, side: int) -> Dictionary:
	var m := Vector3(-1.0 if side == 0 else 1.0, 1.0, 1.0)
	return {"k": (p["k"] as Vector3) * m, "q": hand_basis((p["h"] as Vector3) * m, (p["b"] as Vector3) * m).get_rotation_quaternion(),
		"e": (p["e"] as Vector3) * m, "c": float(p.get("c", 1.0)), "s": float(p.get("s", 1.0))}


## Drehung der Hand: Finger zeigen nach `h`, der Handrücken möglichst nach `b`.
static func hand_basis(h: Vector3, b: Vector3) -> Basis:
	var z := -h.normalized()
	var y := b - z * b.dot(z)
	if y.length() < 0.0001:
		y = Vector3.UP - z * z.y
	y = y.normalized()
	return Basis(y.cross(z), y, z)


static func mix(a: Dictionary, b: Dictionary, u: float) -> Dictionary:
	return {"k": (a["k"] as Vector3).lerp(b["k"], u), "q": (a["q"] as Quaternion).slerp(b["q"], clampf(u, 0.0, 1.0)), "e": (a["e"] as Vector3).lerp(b["e"], u),
		"c": lerpf(float(a["c"]), float(b["c"]), clampf(u, 0.0, 1.0)), "s": lerpf(float(a["s"]), float(b["s"]), u)}


## Kubischer Bogen zwischen `a` und `b` mit den Tempi `va`, `vb` (je Sekunde) über `span` Sekunden, `u` 0..1.
static func arc(a: Vector3, va: Vector3, b: Vector3, vb: Vector3, span: float, u: float) -> Vector3:
	var u2 := u * u
	var u3 := u2 * u
	return a * (2.0 * u3 - 3.0 * u2 + 1.0) + va * span * (u3 - 2.0 * u2 + u) + b * (3.0 * u2 - 2.0 * u3) + vb * span * (u3 - u2)


## Kamerabild ↔ Raum der Hände (Streckung `view` und Anhebung `lift` des Stils): Nur dort stimmen die Längen des Arms.
static func to_hands(v: Vector3) -> Vector3:
	var view := HandStyle.f("view")
	return Vector3(v.x / view, (v.y - HandStyle.f("lift")) / view, v.z)


static func to_cam(v: Vector3) -> Vector3:
	var view := HandStyle.f("view")
	return Vector3(v.x * view, v.y * view + HandStyle.f("lift"), v.z)


## Der ganze Arm aus Schulter `sh`, Richtung des Ellbogens `e` und Knöcheln `k` (Kamerabild, Seite schon gespiegelt): echte Längen, der
## Ellbogen knickt, wie er muss, die Faust steht gerade in Verlängerung des Unterarms (oder nach `h`, wenn die Hand abknicken soll).
## Gibt eine Haltung wie `resolve` zurück, dazu `sh` (Raum der Hände).
static func arm(p: Dictionary) -> Dictionary:
	var sc := float(p.get("s", 1.0))
	var k := to_hands(p["k"])
	var sh := to_hands(p["sh"])
	var pole := to_hands(p["e"])
	var l1 := UPPER_ARM * sc
	var l2 := HandMesh.elbow_z() * sc
	var kn := Vector3(0.0, -0.012, HandMesh.finger_origin(1, 1.0).z - 0.012) * sc
	var dir := (k - pole).normalized()
	var wrist := k
	var elbow := pole
	var hinge := sh
	var q := Basis.IDENTITY
	for n in 5:
		q = hand_basis(p["h"] if p.has("h") else dir, p["b"])
		wrist = k - q * kn
		var to := wrist - sh
		var d := clampf(to.length(), absf(l1 - l2) + 0.04, (l1 + l2) * 0.995)
		if p.has("a"):
			d = sqrt(l1 * l1 + l2 * l2 - 2.0 * l1 * l2 * cos(deg_to_rad(float(p["a"]))))     # die Schulter rückt so, dass der Winkel stimmt
		var ax := to.normalized()
		var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
		var out := pole - sh
		out = out - ax * out.dot(ax)
		elbow = wrist - ax * (d - along) + out.normalized() * sqrt(maxf(l1 * l1 - along * along, 0.0))
		dir = (wrist - elbow).normalized()
		if p.has("a"):
			hinge = wrist - ax * d
	return {"k": p["k"], "q": q.get_rotation_quaternion(), "e": to_cam(elbow), "c": float(p.get("c", 1.0)), "s": sc, "sh": hinge}


## Ein Schlüssel für die Seite gespiegelt und um die Abweichung `v` verändert (`turned`: Anteil, mit dem die Bahn gekippt wird).
static func _key(p: Dictionary, side: int, dz: float, v: Dictionary, wide: bool) -> Dictionary:
	var m := Vector3(-1.0 if side == 0 else 1.0, 1.0, 1.0)
	var out := p.duplicate()
	var k: Vector3 = p["k"]
	if wide:
		k = Vector3(k.x * float(v["wide"]), k.y + float(v["high"]), k.z)
	k = k.rotated(Vector3.BACK, deg_to_rad(float(v["tilt"])))      # um das Fadenkreuz gekippt: der Trefferpunkt bleibt, wo er ist
	out["k"] = (k + Vector3(0, 0, dz)) * m
	out["e"] = ((p["e"] as Vector3) + Vector3(0, 0, dz)) * m
	out["sh"] = ((p["sh"] as Vector3) + Vector3(0, 0, dz)) * m
	out["b"] = (p["b"] as Vector3) * m
	if p.has("h"):
		out["h"] = (p["h"] as Vector3) * m
	return out


## Haltung der schlagenden Hand `t` Sekunden nach Beginn (ohne Halt). `landed`: getroffen (schwingt kürzer aus), `depth`: Tiefe des
## Trefferpunkts vor der Kamera (m, 0 = aus den Daten; Schulter und Ellbogen gehen mit, der Knick bleibt), `home`: Deckung (aufgelöst),
## `home_sh`: Schulter in Ruhe (Raum der Hände), `v`: Abweichung (`vary`).
static func strike_pose(kind: String, side: int, t: float, landed: bool, depth: float, home: Dictionary, home_sh: Vector3, v: Dictionary) -> Dictionary:
	var d := data(kind)
	var keys: Dictionary = d["keys"]
	var at: Array = d["at"]
	var m := Vector3(-1.0 if side == 0 else 1.0, 1.0, 1.0)
	var hit_z := ((keys["hit"] as Dictionary)["k"] as Vector3).z
	var dz := 0.0 if depth <= 0.0 else -clampf(depth, DEPTH_MIN, DEPTH_MAX) - hit_z
	var h0 := {"a": _angle_of(home, home_sh), "k": home["k"], "e": home["e"], "sh": to_cam(home_sh), "b": (home["q"] as Quaternion) * Vector3.UP, "c": home["c"], "s": home["s"]}
	var ks := [h0, _key(keys["wind"], side, 0.0, v, true), _key(keys["hit"], side, dz, v, false), _key(keys["past"], side, dz, v, true), _key(keys["back"], side, dz * 0.5, v, false), h0]
	if landed:
		for c in ["k", "e", "sh"]:
			ks[3][c] = (ks[2][c] as Vector3).lerp(ks[3][c], LANDED_SWING)
	var ts := [0.0, float(at[0]), float(at[1]), float(at[2]), float(at[3]), length(kind, landed)]
	var tilt := deg_to_rad(float(v["tilt"]))
	var v0 := (d["v0"] as Vector3).rotated(Vector3.BACK, tilt) * m
	var v1 := (d["v1"] as Vector3).rotated(Vector3.BACK, tilt) * m
	var seg := 0
	while seg < 4 and t > float(ts[seg + 1]):
		seg += 1
	var out := {"c": 1.0, "s": 1.0}
	for c in ["k", "e", "sh"]:
		var tc := t
		if seg <= 1:
			# Vorsprung der Gelenke auf dem Weg zum Treffer: Körper zuerst, dann der Ellbogen; am Beginn und im Treffer null
			var lead := 0.0 if c == "k" else (LEAD_BODY if c == "sh" else LEAD_ELBOW)
			tc += lead * sin(PI * clampf(t / float(ts[2]), 0.0, 1.0))
		var i := seg
		while i < 4 and tc > float(ts[i + 1]):
			i += 1
		var span := float(ts[i + 1]) - float(ts[i])
		out[c] = arc(ks[i][c], _tangent(ks, ts, i, c, v0, v1, landed and i >= 2), ks[i + 1][c], _tangent(ks, ts, i + 1, c, v0, v1, false), span, clampf((tc - float(ts[i])) / span, 0.0, 1.0))
	var u := clampf((t - float(ts[seg])) / (float(ts[seg + 1]) - float(ts[seg])), 0.0, 1.0)
	var w := smoothstep(0.0, 1.0, u)
	out["b"] = (ks[seg]["b"] as Vector3).normalized().slerp((ks[seg + 1]["b"] as Vector3).normalized(), w) if (ks[seg]["b"] as Vector3).normalized().dot((ks[seg + 1]["b"] as Vector3).normalized()) > -0.95 else ks[seg + 1]["b"]
	out["c"] = lerpf(float(ks[seg].get("c", 1.0)), float(ks[seg + 1].get("c", 1.0)), w)
	out["s"] = lerpf(float(ks[seg].get("s", 1.0)), float(ks[seg + 1].get("s", 1.0)), w)
	if ks[seg + 1].has("h") or ks[seg].has("h"):
		var ha: Vector3 = ks[seg].get("h", (home["q"] as Quaternion) * Vector3.FORWARD)
		var hb: Vector3 = ks[seg + 1].get("h", (home["q"] as Quaternion) * Vector3.FORWARD)
		out["h"] = ha.normalized().lerp(hb.normalized(), w)
	var ka: Dictionary = ks[seg]
	var kb: Dictionary = ks[seg + 1]
	if kb.has("a") and ka.has("a"):
		# Öffnen des Ellbogens läuft der Faust voraus (am schnellsten vor dem Treffer), Schließen folgt dem Ausschwung
		var ua := clampf(u + (0.14 * sin(PI * u) if seg == 1 else 0.0), 0.0, 1.0)
		var span_a := float(ts[seg + 1]) - float(ts[seg])
		out["a"] = arc(Vector3(float(ka["a"]), 0, 0), Vector3(_angle_rate(ks, ts, seg), 0, 0), Vector3(float(kb["a"]), 0, 0), Vector3(_angle_rate(ks, ts, seg + 1), 0, 0), span_a, ua).x
	var pose := arm(out)
	# In die Deckung hinein (und aus ihr heraus) gilt deren Haltung: Der gerechnete Arm geht weich in sie über
	var guard := 0.0
	if t < float(ts[1]):
		guard = 1.0 - smoothstep(0.0, 0.8, t / float(ts[1]))
	elif seg == 4:
		guard = smoothstep(HOME_FROM, 1.0, u)
	if guard > 0.0:
		var sh: Vector3 = pose["sh"]
		pose = mix(pose, {"k": pose["k"], "q": home["q"], "e": home["e"], "c": home["c"], "s": home["s"]}, guard)
		pose["sh"] = sh.lerp(home_sh, guard)
	return pose


## Winkel im Ellbogen (Grad) einer Haltung mit Schulter `sh` (Raum der Hände).
static func _angle_of(p: Dictionary, sh: Vector3) -> float:
	var e := to_hands(p["e"])
	return rad_to_deg((sh - e).angle_to(to_hands(p["k"]) - e))


## Tempo des Ellbogenwinkels am Schlüssel `i` (Grad/s): an Umkehrpunkten null, sonst aus den Nachbarn.
static func _angle_rate(ks: Array, ts: Array, i: int) -> float:
	if i <= 0 or i >= ks.size() - 1:
		return 0.0
	var a := float(ks[i - 1].get("a", 100.0))
	var b := float(ks[i].get("a", 100.0))
	var c := float(ks[i + 1].get("a", 100.0))
	return 0.0 if (b - a) * (c - b) <= 0.0 else (c - a) / (float(ts[i + 1]) - float(ts[i - 1]))


## Tempo der Bahn `c` am Schlüssel `i`: am Umkehrpunkt und im Treffer aus den Daten, sonst aus den Nachbarn, an den Enden null.
static func _tangent(ks: Array, ts: Array, i: int, c: String, v0: Vector3, v1: Vector3, after_hit: bool) -> Vector3:
	if i <= 0 or i >= ks.size() - 1:
		return Vector3.ZERO
	if c == "k" and i == 1:
		return v0
	if c == "k" and i == 2:
		return v1 * (LANDED_SPEED if after_hit else 1.0)
	if i == 1:
		return Vector3.ZERO
	return (ks[i + 1][c] - ks[i - 1][c]) / (float(ts[i + 1]) - float(ts[i - 1]))


## Wie weit der Körper in den Schlag geht: −1 ausgeholt, +1 beim Treffer, danach zurück auf 0 (für Kamera und Schulter).
static func body(kind: String, t: float, landed: bool) -> float:
	var d := data(kind)
	var tw := float((d["at"] as Array)[0])
	var th := float((d["at"] as Array)[1])
	var tp := float((d["at"] as Array)[2])
	if t <= tw:
		return -smoothstep(0.0, 1.0, t / maxf(tw, 0.0001))
	if t <= th:
		return lerpf(-1.0, 1.0, (t - tw) / maxf(th - tw, 0.0001))
	var top := 1.15 if landed else 1.5                  # der Fehlschlag zieht den Körper weiter mit
	if t <= tp:
		return lerpf(1.0, top, (t - th) / maxf(tp - th, 0.0001))
	return top * (1.0 - smoothstep(0.0, 1.0, (t - tp) / maxf(length(kind, landed) - tp, 0.0001)))


## Wie tief sich der Kopf zum Körper-Wert `b` duckt (m). `rise`: nur beim Ausholen, mit dem Schlag kommt der Körper hoch.
static func dip(kind: String, b: float) -> float:
	var d := data(kind)
	var down := maxf(-b, 0.0) if bool(d.get("rise", false)) else (0.4 * maxf(-b, 0.0) + clampf(b, 0.0, 1.0))
	return float(d["dip"]) * down


## Kameradrehung (Grad) zum Körper-Wert `b`: beim Ausholen die eine Seite, beim Treffer die andere. Für links gespiegelt.
static func cam_target(kind: String, side: int, b: float) -> Vector3:
	var cam: Dictionary = data(kind)["cam"]
	var v: Vector3 = (cam["wind"] as Vector3) * -b if b < 0.0 else (cam["hit"] as Vector3) * b
	return mirror_rot(v, side)


static func cam_shock(kind: String, side: int) -> Vector3:
	return mirror_rot((data(kind)["cam"] as Dictionary)["shock"], side)


static func mirror_rot(v: Vector3, side: int) -> Vector3:
	return Vector3(v.x, -v.y, -v.z) if side == 0 else v


## Feder mit Dämpfung, exakt gelöst (bei jeder Schrittweite stabil). `x`, `v`, Ziel; gibt [x, v] zurück. `freq` in 1/s (Kreisfrequenz),
## `zeta` unter 1 = schwingt nach.
static func spring(x: Vector3, v: Vector3, target: Vector3, freq: float, zeta: float, dt: float) -> Array:
	var d := x - target
	if zeta >= 0.999:
		var e := exp(-freq * dt)
		var tmp := (v + d * freq) * dt
		return [target + (d + tmp) * e, (v - tmp * freq) * e]
	var wd := freq * sqrt(1.0 - zeta * zeta)
	var decay := exp(-zeta * freq * dt)
	var c := cos(wd * dt)
	var s := sin(wd * dt)
	var a := (v + d * zeta * freq) / wd
	var nx := (d * c + a * s) * decay
	var nv := (-d * wd * s + a * wd * c) * decay - nx * zeta * freq
	return [target + nx, nv]
