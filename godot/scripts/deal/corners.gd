class_name Corners
extends RefCounted
## Die Ecken der Südstadt (Auftrag 56): wo man verkauft, wohin bestellt wird, wo Ablagen liegen. Koordinaten x, z in Metern, beim Start
## rastet jeder Punkt auf die Navigationsfläche ein. `price` ist das Preisniveau, `crowd` wie viele Kunden dort stehen.
## `at` ist der Name im Dativ mit Ortswort („am Ubierring“), `where` die genaue Stelle für Treffen.

const DEFS := {
	"chlodwig": {"name": "Chlodwigplatz", "at": "am Chlodwigplatz", "x": 0.0, "z": 30.0, "price": 1.0, "crowd": 1.0,
		"meets": [["vor der Torburg", -3.5, -3.0], ["an der Haltestelle Chlodwigplatz", 40.0, 60.0], ["oben an der Bonner Straße", 5.1, 150.7]]},
	"severin": {"name": "Severinstraße", "at": "in der Severinstraße", "x": -58.0, "z": -200.0, "price": 1.04, "crowd": 1.1,
		"meets": [["Severinstraße, Höhe Kirche", -58.1, -191.0], ["Severinstraße, nah am Tor", -36.2, -118.8], ["obere Severinstraße", -76.9, -302.6]]},
	"ubierring": {"name": "Ubierring", "at": "am Ubierring", "x": 250.0, "z": 5.0, "price": 1.06, "crowd": 1.0,
		"meets": [["Ubierring, Mitte", 250.0, 7.3], ["Ubierring, Richtung Rhein", 402.1, 19.1], ["An der Bottmühle", 238.6, -47.4]]},
	"rheinau": {"name": "Rheinauhafen", "at": "im Rheinauhafen", "x": 595.0, "z": 0.0, "price": 1.2, "crowd": 0.7,
		"meets": [["Rheinauhafen, Agrippinawerft", 599.0, -23.7], ["Rheinauhafen, Südende", 570.5, 118.7], ["Rheinauhafen, Anna-Schneider-Steig", 534.2, -252.7]]},
	"volksgarten": {"name": "Volksgarten", "at": "am Volksgarten", "x": -515.0, "z": 128.0, "price": 1.1, "crowd": 0.8,
		"meets": [["Volksgartenstraße, Parkseite", -485.1, 149.0], ["Volksgartenstraße, Westende", -616.9, 59.4], ["Vorgebirgstraße", -574.5, -16.9]]},
	"ulrepforte": {"name": "Ulrepforte", "at": "an der Ulrepforte", "x": -315.0, "z": -140.0, "price": 0.98, "crowd": 0.8,
		"meets": [["Sachsenring, an der alten Mauer", -302.9, -125.6], ["Kartäuserwall", -203.8, -100.6], ["Sachsenring, Richtung Westen", -379.4, -182.4]]},
	"merowinger": {"name": "Merowingerstraße", "at": "in der Merowingerstraße", "x": -200.0, "z": 150.0, "price": 1.02, "crowd": 0.9,
		"meets": [["Merowingerstraße, Mitte", -198.0, 148.0], ["Merowingerstraße, Westende", -327.9, 189.5], ["Elsaßstraße", -147.4, 148.9]]},
	"alteburger": {"name": "Alteburger Straße", "at": "in der Alteburger Straße", "x": 176.0, "z": 134.0, "price": 1.08, "crowd": 0.8,
		"meets": [["Alteburger Straße, Mitte", 162.4, 132.1], ["Alteburger Straße, Südende", 195.5, 223.9], ["Trajanstraße", 428.4, 137.6]]},
}

## Zusätzliche Verkaufsstellen an den Ecken (die sechs am Chlodwigplatz stehen in `SpotsData.SPOTS`): [Ecke, Name, x, z].
const STREET_SPOTS := [
	["severin", "Severinstraße, Kirche", -58.1, -219.5], ["severin", "Severinstraße, Tor", -36.2, -118.8], ["severin", "Severinstraße, oben", -76.9, -302.6],
	["ubierring", "Ubierring, Mitte", 238.7, 10.6], ["ubierring", "Ubierring, Kunsthochschule", 303.1, -16.9], ["ubierring", "Ubierring, Rheinseite", 413.5, 19.5],
	["rheinau", "Agrippinawerft", 599.0, -23.7], ["rheinau", "Hafen, Südende", 570.5, 118.7],
	["volksgarten", "Volksgarten, Eingang", -492.3, 144.2], ["volksgarten", "Volksgartenstraße", -523.7, 124.6],
	["ulrepforte", "An der Stadtmauer", -302.9, -125.6], ["ulrepforte", "Kartäuserwall", -280.7, -166.3],
	["merowinger", "Merowingerstraße, Mitte", -205.8, 150.5], ["merowinger", "Merowingerstraße, West", -335.6, 192.0], ["merowinger", "Elsaßstraße", -139.2, 154.2],
	["alteburger", "Alteburger Straße", 176.4, 134.2], ["alteburger", "Alteburger Straße, Süd", 195.5, 223.9],
]

## Ablageorte: [Name (Nominativ mit Artikel, wo die Ware liegt), x, z]
const DROPS := {
	"drop_metzer": {"name": "hinter dem Stromkasten, Metzer Straße", "x": -352.6, "z": 80.2},
	"drop_kurfuersten": {"name": "im Hauseingang, Kurfürstenstraße", "x": 100.2, "z": 183.8},
	"drop_ferkulum": {"name": "neben dem Altglas, Im Ferkulum", "x": 34.6, "z": -148.8},
	"drop_korn": {"name": "unter der Treppe, Karl-Korn-Straße", "x": 223.2, "z": -200.8},
	"drop_bruno": {"name": "hinter der Mülltonne, Brunostraße", "x": -228.6, "z": -5.9},
	"drop_bonner": {"name": "am Bauzaun, Bonner Straße", "x": 46.1, "z": 296.7},
	"drop_mainzer": {"name": "im Fahrradkorb, Mainzer Straße", "x": 279.7, "z": 66.6},
	"drop_wall": {"name": "in der Mauerritze, Kartäuserwall", "x": -393.5, "z": -228.5},
}

## Für Aufträge: weitere Orte (Name im Dativ, damit „Bring es zu <Name>“ stimmt).
const PLACES := {
	"job_teutoburger": {"name": "der Teutoburger Straße", "x": 278.4, "z": 317.8},
	"job_roland": {"name": "der Rolandstraße", "x": -211.3, "z": 306.2},
	"job_lorelei": {"name": "der Loreleystraße", "x": -582.5, "z": 253.2},
	"job_darmstaedter": {"name": "der Darmstädter Straße", "x": 104.6, "z": 280.9},
	"job_hafen": {"name": "der Agrippinawerft", "x": 599.0, "z": -23.7},
	"job_severin": {"name": "der oberen Severinstraße", "x": -90.1, "z": -383.3},
	"job_bottmuehle": {"name": "der Bottmühle", "x": 238.6, "z": -47.4},
	"job_metzer": {"name": "der Metzer Straße", "x": -352.6, "z": 80.2},
	"job_volksgarten": {"name": "der Volksgartenstraße", "x": -485.1, "z": 149.0},
	"job_ring": {"name": "dem Sachsenring", "x": -217.7, "z": -60.9},
	"job_bonner": {"name": "der Bonner Straße", "x": 5.1, "z": 150.7},
	"job_ubierring": {"name": "dem Ubierring", "x": 402.1, "z": 19.1},
}


static func ids() -> Array:
	return DEFS.keys()


static func def(id: String) -> Dictionary:
	return DEFS.get(id, DEFS["chlodwig"])


## Zu welcher Ecke ein Punkt gehört: die nächste, höchstens 230 m weit weg (sonst "").
static func at(p: Vector3, reach := 230.0) -> String:
	var best := ""
	var d := reach
	for id in DEFS:
		var c: Dictionary = DEFS[id]
		var dist := Vector2(p.x - float(c["x"]), p.z - float(c["z"])).length()
		if dist < d:
			d = dist
			best = String(id)
	return best


static func pos(id: String) -> Vector3:
	var c := def(id)
	return Vector3(float(c["x"]), 0.0, float(c["z"]))


## Weg vom Chlodwigplatz in Metern (für den Aufschlag bei Bestellungen).
static func away(id: String) -> float:
	return Vector2(float(def(id)["x"]), float(def(id)["z"]) - 30.0).length()
