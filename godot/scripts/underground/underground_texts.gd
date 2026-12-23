class_name UndergroundTexts
extends RefCounted
## Texte der Station: Tafeln und Durchsagen. Haltestellen heißen wie in echt, der Rest ist erfunden (docs/auftraege/62-…).

const STATION := "Chlodwigplatz"
const NEXT := {"gleis1": "17 Sürth", "gleis2": "17 Severinstraße"}
const GONGS := [
	"Chlodwigplatz. Wegen einer Signalstörung kommt es zu unregelmäßigen Fahrten. Wir bitten um Ihr Verständnis.",
	"Bitte lassen Sie Ihr Gepäck nicht unbeaufsichtigt.",
	"Bitte Vorsicht an der Bahnsteigkante.",
	"Der Aufzug fährt bis zur Straße. Bitte lassen Sie Fahrgästen mit Kinderwagen den Vortritt.",
]


## Anzeige auf den Tafeln; `hour` ist die Uhr des Spiels.
static func board(kind: String, hour: float) -> String:
	match kind:
		"uhr":
			return "%02d:%02d" % [int(hour) % 24, int(fposmod(hour, 1.0) * 60.0)]
		"tafel":
			return "Gleis 1   %s\nGleis 2   %s\nZüge fahren unregelmäßig" % [NEXT["gleis1"], NEXT["gleis2"]]
	return "Chlodwigplatz                  %02d:%02d\n%s            Gleis %s\nZüge fahren unregelmäßig" % [int(hour) % 24, int(fposmod(hour, 1.0) * 60.0), NEXT.get(kind, STATION), kind.right(1)]
