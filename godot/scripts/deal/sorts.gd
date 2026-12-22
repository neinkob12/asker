class_name Sorts
extends RefCounted
## Die Sorten (Auftrag 56): erfundene Namen mit reinen Spielzahlen. Die Kennung im Vorrat (`GameState.stock`) ist der Name.
##   buy    Einkaufspreis je Gramm (Richtwert, Lieferanten weichen ab)     street  Straßenpreis je Gramm am Abend
##   q      Güte 1 bis 5     smell  Geruch 1 bis 5 (fällt Beamten auf)     color   Farbe in der Anzeige

const ALL := {
	"Veedelsmische": {"buy": 4.6, "street": 7.5, "q": 1, "smell": 2, "color": Color(0.66, 0.68, 0.44), "text": "Billig, von allem etwas. Sagt keiner Danke."},
	"Gras": {"buy": 7.0, "street": 11.0, "q": 2, "smell": 3, "color": Color(0.55, 0.82, 0.42), "text": "Das Normale. Geht immer."},
	"Platanenharz": {"buy": 8.0, "street": 12.5, "q": 2, "smell": 1, "color": Color(0.72, 0.52, 0.34), "text": "Riecht kaum. Für Leute mit Ruhe."},
	"Hopfengold": {"buy": 9.0, "street": 14.0, "q": 3, "smell": 3, "color": Color(0.95, 0.8, 0.34), "text": "Gute Laune, vor allem am Wochenende."},
	"Domspitze": {"buy": 10.5, "street": 16.5, "q": 3, "smell": 4, "color": Color(0.5, 0.76, 0.7), "text": "Der Klassiker im Veedel."},
	"Rheinnebel": {"buy": 13.0, "street": 20.0, "q": 4, "smell": 5, "color": Color(0.6, 0.76, 0.95), "text": "Stark. Riecht man noch in der nächsten Bahn."},
	"Nachtschicht": {"buy": 15.5, "street": 24.0, "q": 4, "smell": 3, "color": Color(0.7, 0.58, 0.95), "text": "Für Leute, die spät arbeiten."},
	"Rosenmontag": {"buy": 21.0, "street": 33.0, "q": 5, "smell": 2, "color": Color(0.98, 0.5, 0.62), "text": "Das Beste, was es gibt. Kostet auch so."},
}
const BASE := "Gras"


static func ids() -> Array:
	return ALL.keys()


static func has(sort: String) -> bool:
	return ALL.has(sort)


static func get_def(sort: String) -> Dictionary:
	return ALL.get(sort, ALL[BASE])


static func color(sort: String) -> Color:
	return get_def(sort)["color"]


static func quality(sort: String) -> int:
	return int(get_def(sort)["q"])


## Straßenpreis der Sorte im Verhältnis zu normalem Gras.
static func factor(sort: String) -> float:
	return float(get_def(sort)["street"]) / float(ALL[BASE]["street"])


static func stars(sort: String) -> String:
	var q := quality(sort)
	return "●".repeat(q) + "○".repeat(5 - q)


## Sorten, die man gerade dabeihat, die teuerste zuerst.
static func carried(stock: Dictionary) -> Array:
	var out: Array = []
	for s in ALL:
		if int(stock.get(s, 0)) > 0:
			out.append(s)
	out.reverse()
	return out


## Wie stark ein Vorrat riecht (Gramm mal Geruch).
static func smell_of(stock: Dictionary) -> float:
	var sum := 0.0
	for s in stock:
		sum += float(stock[s]) * float(get_def(String(s))["smell"])
	return sum
