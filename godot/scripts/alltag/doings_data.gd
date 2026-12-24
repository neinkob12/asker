class_name DoingsData
extends RefCounted
## Kleine Handlungen als Daten (docs/alltag.md): eine Zeile je Handlung, darin Schritte.
##  w      Gewicht beim Würfeln; `hours` [von, bis]; `wet` 1 = nur bei Regen, 0 = nur trocken
##  walk   1 = geht im Gehen (die Figur läuft weiter)
##  needs  nur mit einem dieser Dinge in der Hand (`CarryData.KINDS`); `free` 1 = nur mit leerer Haupthand (gilt für alles ohne `walk`)
##  near   Ziel in der Nähe: "gate" (Tor), "ticket", "mailbox", "column", "window" (Schaufenster), "bin" (Mülleimer); `go` = hingehen
##  two    1 = braucht eine zweite Person; deren Schritte stehen in `mate`
## Schritt: t = Sekunden (Zahl oder [von, bis]), main/off = Haltung aus `CarryData.POSES`, bend/nod/turn (rad), squat (m), rate,
##  clip = Aufnahme aus der Rettungsbibliothek, prop = Ding in der Haupthand, sound, say (Sätze), run = Funktion in `doings.gd`,
##  go = "ziel" oder "weg", speed, face = "ziel", "mate", "away"; beat = im Takt nicken

const DOINGS := {
	"niesen": {"w": 5.0, "steps": [
		{"t": 0.55, "nod": -0.30, "main": "nase", "rate": 6.0},
		{"t": 0.42, "sound": "niesen", "nod": -0.38, "main": "armbeuge", "rate": 9.0},
		{"t": 0.5, "nod": 0.40, "bend": 0.34, "squat": 0.05, "main": "armbeuge", "rate": 20.0, "run": "bless"},
		{"t": 1.5, "main": "nase", "prop": "taschentuch", "nod": 0.12, "rate": 5.0},
		{"t": 0.5, "main": "tasche_a"}]},
	"schuh": {"w": 6.0, "needs_not": ["rollator", "koffer", "hackenporsche", "pizza", "paket"], "steps": [
		{"t": 0.5, "nod": 0.55}, {"t": 0.95, "clip": "Kneel_Down"}, {"t": [3.0, 4.6], "clip": "Kneel_Idle", "loop": 1, "tie": 1, "nod": 0.3},
		{"t": 1.0, "clip": "Kneel_Up"}, {"t": 0.4}]},
	"schluessel": {"w": 5.0, "steps": [
		{"t": 1.3, "main": "tasche_a", "nod": 0.35}, {"t": 1.1, "main": "tasche_b", "nod": 0.2, "turn": 0.4}, {"t": 1.0, "main": "brust", "nod": 0.45},
		{"t": 0.8, "main": "tasche_a", "off": "tasche_b", "nod": 0.0, "say": ["Wo hab ich denn … der Schlüssel war doch eben noch da.", "Schlüssel, Handy, Geldbeutel … Schlüssel?"]},
		{"t": 1.7, "main": "vorhalten", "prop": "schluesselbund", "sound": "schluessel", "nod": 0.35}, {"t": 0.6, "main": "tasche_a", "sound": "schluessel"}]},
	"foto": {"w": 14.0, "near": "gate", "hours": [8.0, 21.0], "wet": 0, "steps": [
		{"t": 0.8, "face": "ziel"}, {"t": 1.8, "main": "kamera", "prop": "handy", "nod": -0.12, "face": "ziel"},
		{"t": 0.5, "main": "kamera", "sound": "klick", "nod": -0.12}, {"t": 1.1, "main": "kamera", "nod": -0.2, "squat": 0.14, "turn": 0.1}, {"t": 0.5, "main": "kamera", "sound": "klick", "squat": 0.14},
		{"t": 1.6, "main": "vorhalten", "nod": 0.45}]},
	"zusammen_foto": {"w": 9.0, "near": "gate", "hours": [8.0, 21.0], "wet": 0, "two": 1, "gap": 2.3, "steps": [
		{"t": 1.0, "face": "mate"}, {"t": 2.0, "main": "kamera", "prop": "handy", "say": ["Ein Stück nach links … noch eins … ja!", "Und jetzt mal lächeln.", "Das Tor muss ganz drauf."]},
		{"t": 0.5, "main": "kamera", "sound": "klick", "squat": 0.12}, {"t": 0.9, "main": "winkt"}, {"t": 1.5, "main": "vorhalten", "nod": 0.4}],
		"mate": [{"t": 1.2, "face": "mate"}, {"t": 1.6, "main": "strecken", "off": "strecken", "nod": -0.1}, {"t": 1.4, "main": "hoch", "nod": 0.05, "turn": 0.15, "sound": "lachen"}, {"t": 1.6}]},
	"vergessen": {"w": 5.0, "steps": [
		{"t": 0.5, "nod": -0.15}, {"t": 1.0, "main": "kopf", "nod": 0.3, "rate": 12.0, "say": ["Ach, Mist. Den Herd!", "Och nee. Das Portemonnaie liegt noch auf dem Tisch.", "Halt. Ich wollte doch Milch holen."]},
		{"t": 0.5}, {"t": 7.0, "go": "zurueck", "speed": 2.0}]},
	"schaufenster": {"w": 9.0, "near": "window", "hours": [8.0, 22.0], "go": 1, "steps": [
		{"t": 1.5, "face": "ziel", "nod": 0.05}, {"t": 2.0, "bend": 0.28, "nod": 0.0, "main": "dach"}, {"t": 1.2, "main": "zeigt", "turn": 0.1}, {"t": [1.0, 2.5], "turn": -0.3}]},
	"strecken": {"w": 3.0, "hours": [5.0, 11.0], "steps": [
		{"t": 1.7, "main": "strecken", "off": "strecken", "nod": -0.3, "bend": -0.12, "rate": 3.0}, {"t": 0.8, "bend": 0.05}, {"t": 1.0, "main": "nase", "nod": -0.1}]},
	"regenhand": {"w": 16.0, "wet": 1, "steps": [
		{"t": 1.6, "main": "vorhalten", "nod": -0.35}, {"t": 0.7, "main": "vorhalten", "nod": 0.3}, {"t": 6.0, "go": "weg", "speed": 2.3}]},
	"winken": {"w": 6.0, "two": 1, "gap": 0.0, "far": [7.0, 20.0], "steps": [
		{"t": 0.5, "face": "mate"}, {"t": 2.3, "main": "winkt", "nod": -0.08, "say": ["Ey, lange nicht gesehen!", "Huhu! Hier drüben!", "Grüß deine Mutter!"]}, {"t": 0.8}],
		"mate": [{"t": 1.2, "face": "mate"}, {"t": 1.9, "main": "winkt"}, {"t": 0.6}]},
	"umarmung": {"w": 7.0, "two": 1, "gap": 0.42, "steps": [
		{"t": 0.35, "face": "mate", "main": "schimpft_b", "off": "schimpft_b"}, {"t": 2.1, "main": "umarmt_o", "off": "umarmt_u", "bend": 0.10, "turn": 0.35, "nod": 0.12, "sound": "lachen"},
		{"t": 1.2, "main": "abwehr", "say": ["Mensch, gut siehst du aus!", "Endlich! Wie lange ist das her?", "Komm her, du."]}, {"t": 2.0, "main": "schimpft_a"}],
		"mate": [{"t": 0.35, "face": "mate", "off": "schimpft_b"}, {"t": 2.1, "main": "umarmt_u", "off": "umarmt_o", "bend": 0.10, "turn": 0.35, "nod": 0.12}, {"t": 2.0, "nod": 0.08}, {"t": 1.2, "main": "schimpft_a", "nod": -0.05}]},
	"streit": {"w": 5.0, "two": 1, "gap": 0.95, "steps": [
		{"t": 2.4, "face": "mate", "main": "schimpft_a", "nod": 0.05, "say": ["Du hast gesagt um sechs. Um SECHS!", "Ich zahl nicht schon wieder für uns beide!", "Dann ruf ihn doch an, deinen tollen Freund!"]},
		{"t": 1.8, "turn": 0.5, "nod": -0.15}, {"t": 2.2, "main": "schimpft_a", "off": "schimpft_b", "bend": 0.10}, {"t": 1.2, "main": "kopf", "nod": 0.35}, {"t": 6.0, "go": "zurueck", "speed": 2.1}],
		"mate": [{"t": 2.0, "face": "mate", "nod": 0.1}, {"t": 2.4, "main": "abwehr", "off": "abwehr"}, {"t": 2.6, "main": "schimpft_b", "nod": -0.05}, {"t": 2.0, "main": "schimpft_b", "off": "schimpft_b", "turn": 0.2}, {"t": 1.2, "nod": 0.35}]},
	"automat": {"w": 16.0, "near": "ticket", "go": 1, "steps": [
		{"t": 1.0, "face": "ziel"}, {"t": [2.4, 4.2], "main": "tippt", "nod": 0.12}, {"t": 0.7, "main": "tasche_a"}, {"t": 0.9, "main": "zeigt", "sound": "muenzen"},
		{"t": 1.2, "nod": 0.2}, {"t": 0.8, "main": "traegt", "bend": 0.30, "nod": 0.2}, {"t": 1.0, "main": "vorhalten", "nod": 0.35}]},
	"brief": {"w": 12.0, "near": "mailbox", "go": 1, "steps": [
		{"t": 0.7, "face": "ziel", "main": "tasche_b"}, {"t": 1.1, "main": "vorhalten", "nod": 0.35}, {"t": 0.8, "main": "zeigt", "sound": "papier"}, {"t": 0.8, "nod": 0.05}]},
	"plakat": {"w": 9.0, "near": "column", "go": 1, "steps": [
		{"t": 2.2, "face": "ziel", "nod": -0.15}, {"t": 1.4, "main": "zeigt", "nod": 0.0}, {"t": 1.6, "main": "nase", "nod": 0.1}]},
	"kaugummi": {"w": 3.0, "steps": [
		{"t": 0.7, "nod": 0.5, "say": ["Och nee. Kaugummi.", "Wer spuckt denn sowas auf den Boden?"]}, {"t": 0.35, "nod": 0.55, "squat": 0.05, "rate": 14.0}, {"t": 0.35, "nod": 0.55, "squat": 0.0, "rate": 14.0},
		{"t": 0.35, "nod": 0.55, "squat": 0.05, "rate": 14.0}, {"t": 0.9, "nod": 0.45, "off": "schimpft_b"}]},
	# --- im Gehen, mit dem, was man in der Hand hat
	"trinken": {"w": 12.0, "walk": 1, "needs": ["kaffee", "kaffee_spaet"], "steps": [{"t": 0.55, "item": "trinkt"}, {"t": 0.9, "item": "trinkt", "nod": -0.22, "sound": "schluerfen"}, {"t": 0.4}]},
	"schlecken": {"w": 14.0, "walk": 1, "needs": ["eis"], "steps": [{"t": 0.45, "item": "isst"}, {"t": 1.1, "item": "isst", "beat": 1.6, "nod": 0.10}, {"t": 0.4}]},
	"eis_faellt": {"w": 1.6, "walk": 1, "needs": ["eis"], "steps": [{"t": 0.5, "item": "isst"}, {"t": 0.3, "run": "lose_item"}, {"t": 2.0, "nod": 0.55, "rate": 7.0, "say": ["Nein … mein Eis!", "Das war Stracciatella."]}]},
	"abbeissen": {"w": 14.0, "walk": 1, "needs": ["doener", "brezel"], "steps": [{"t": 0.45, "item": "isst"}, {"t": 0.55, "item": "isst", "nod": 0.16, "sound": "biss", "run": "bite"}, {"t": 1.2, "beat": 2.2}]},
	"riechen": {"w": 7.0, "walk": 1, "needs": ["blumen"], "steps": [{"t": 0.6, "item": "isst"}, {"t": 1.1, "item": "isst", "nod": 0.28, "sound": "schnueffeln"}, {"t": 0.5, "nod": -0.08}]},
	"wippen": {"w": 14.0, "walk": 1, "needs": ["kopfhoerer"], "steps": [{"t": [5.0, 9.0], "beat": 1.9}]},
	"wegwerfen": {"w": 0.0, "near": "bin", "go": 1, "steps": [{"t": 0.4, "face": "ziel", "main": "vorhalten"}, {"t": 0.35, "main": "wirft", "run": "throw_away", "rate": 12.0}, {"t": 0.6}]},
	"fallenlassen": {"w": 0.0, "walk": 1, "steps": [{"t": 0.4, "main": "vorhalten"}, {"t": 0.5, "run": "litter"}]},
	# --- ausgelöst, nie gewürfelt (w 0)
	"bahn_kriegen": {"w": 0.0, "steps": [{"t": 9.0, "go": "ziel", "speed": 4.6, "say": ["Halt! Warten Sie! Halt!", "Die krieg ich noch!"]}, {"t": 0.6, "face": "ziel"}, {"t": 1.6, "bend": 0.55, "nod": 0.2, "main": "tasche_a", "off": "tasche_a"}, {"t": 1.4, "nod": -0.1}]},
	"bahn_weg": {"w": 0.0, "steps": [{"t": 1.2, "main": "winkt", "off": "winkt", "face": "ziel", "say": ["Das gibt's doch nicht! Der hat mich doch gesehen!", "Na toll. Genau vor der Nase."]}, {"t": 1.3, "main": "schimpft_a", "off": "schimpft_b"}, {"t": 1.6, "nod": 0.4}]},
	"ohren": {"w": 0.0, "steps": [{"t": 1.5, "main": "ohren", "off": "ohren", "nod": 0.3, "squat": 0.05, "rate": 14.0}, {"t": 0.6, "nod": -0.05, "face": "ziel"}]},
	"zucken": {"w": 0.0, "walk": 1, "steps": [{"t": 0.3, "squat": 0.07, "nod": 0.25, "main": "abwehr", "rate": 22.0}, {"t": 0.6, "main": "abwehr"}]},
	"nasezu": {"w": 0.0, "walk": 1, "steps": [{"t": 1.8, "main": "nase", "turn": 0.5}]},
	"nass": {"w": 0.0, "steps": [{"t": 0.35, "main": "abwehr", "off": "abwehr", "squat": 0.06, "rate": 18.0}, {"t": 1.5, "main": "schimpft_b", "off": "schimpft_b", "nod": 0.6, "say": ["Meine Hose! Frisch gewaschen!", "Bist du bescheuert? Alles nass!", "Danke auch, du Vollidiot!"]}, {"t": 1.3, "main": "tasche_a", "off": "tasche_a", "bend": 0.4}]},
	"gerempelt": {"w": 0.0, "steps": [{"t": 0.55, "bend": -0.12, "turn": 0.5, "main": "abwehr", "squat": 0.06, "rate": 16.0}, {"t": 0.5, "face": "ziel"}]},
	"schimpfen": {"w": 0.0, "steps": [{"t": 1.9, "face": "ziel", "main": "schimpft_a", "nod": -0.05, "bend": 0.08}, {"t": 1.3, "main": "schimpft_a", "off": "schimpft_b"}, {"t": 0.7, "turn": 0.5}]},
	"entschuldigen": {"w": 0.0, "steps": [{"t": 1.5, "face": "ziel", "main": "abwehr", "nod": 0.12}, {"t": 0.8, "nod": 0.15}]},
	"handy_schau": {"w": 0.0, "steps": [{"t": 2.6, "main": "vorhalten", "prop": "handy_riss", "nod": 0.5, "say": ["Das Display! Das war neu!", "Super. Ganz toll. Spider-App."]}, {"t": 1.4, "main": "schimpft_b", "face": "ziel"}]},
	"istwas": {"w": 0.0, "steps": [{"t": 1.0, "face": "ziel", "turn": 0.0}, {"t": 1.5, "main": "schimpft_b", "nod": -0.12}, {"t": 6.0, "go": "zurueck", "speed": 1.7}]},
	"kamelle": {"w": 0.0, "steps": [{"t": 0.6, "main": "tasche_a"}, {"t": 0.35, "main": "hoch", "nod": -0.15, "rate": 12.0}, {"t": 0.3, "main": "wirft", "run": "throw_sweets", "rate": 16.0}, {"t": 1.6, "main": "winkt", "off": "winkt", "say": ["Kamelle!", "Alaaf! Hier, fang!", "Strüßjer hab ich keine mehr!"]}]},
	"danke": {"w": 0.0, "steps": [{"t": 1.4, "face": "ziel", "main": "brust", "nod": 0.22}, {"t": 0.8, "main": "winkt"}]},
	"kopfdach": {"w": 0.0, "walk": 1, "steps": [{"t": 4.0, "main": "dach", "nod": 0.2, "bend": 0.12}]},
}
