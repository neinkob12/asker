class_name UiPalettes
extends RefCounted
## Farbwelten der Oberfläche, reine Daten. `UiStyle.apply_palette(id)` legt eine davon an, jede Anzeige liest danach aus `UiStyle`.
## Regeln und Begründungen: godot/docs/hud.md, Abschnitt „Farbwelten“; die Abstände misst `tools/check_look.gd`.
##
## Eine Farbwelt nennt nur, was von `BASE` abweicht. Rollen:
##   ACCENT     Hauptfarbe: gewähltes Fach, Linie am Fensterrand, gedrückter Knopf
##   SECOND     Zweitton für Schrift auf dunklem Grund (Uhrzeit, Namen, Überschriften)
##   INFO       ruhiger Ton für Regler, Reiter und Rubriken
##   INK        Dunkelton: Schatten hinter Text, Fenster, Rand der Karte
##   FILL       Hauptknopf und Zähler; die Schrift darauf wählt `UiStyle.on(farbe)`
##   ROUTE      Weg und Wegpunkt auf der Karte
##   RAMP       drei Farben von links nach rechts (Tacho, Linien am Band)
## Bedeutungsfarben (CLEAN, DIRTY, MISSION, LAW, DANGER …) darf eine Farbwelt nur verschieben, damit ihr Akzent ihnen nicht zu nahe kommt;
## Grün bleibt Grün, Gelb bleibt Gelb, Blau bleibt Blau, Rot bleibt Rot.

const DEFAULT := "bisher"
const ORDER := ["bisher", "laterne", "rhein", "kupfer", "ziegel", "emaille"]

const BASE := {
	"WHITE": Color(1.0, 0.985, 0.96), "DIM": Color(0.93, 0.92, 0.9, 0.86), "SHADE": Color(0.02, 0.022, 0.028),
	"CLEAN": Color(0.56, 0.93, 0.62), "DIRTY": Color(1.0, 0.77, 0.32), "GOODS": Color(0.74, 0.92, 0.42), "JOINT": Color(0.98, 0.76, 0.56),
	"DANGER": Color(1.0, 0.27, 0.24), "LAW": Color(0.36, 0.64, 1.0), "MISSION": Color(1.0, 0.83, 0.3), "HEALTH": Color(0.5, 0.86, 0.5),
	"ARMOR": Color(0.45, 0.72, 1.0), "STAMINA": Color(1.0, 0.86, 0.5), "FIRE": Color(1.0, 0.56, 0.24), "NOTE": Color(1.0, 0.68, 0.42),
	"LOSS": Color(1.0, 0.72, 0.68), "DROP": Color(0.4, 0.85, 0.88), "SHOP": Color(0.95, 0.94, 0.9), "HOME": Color(1.0, 0.98, 0.92),
	"CASE": Color("2f3236"), "CASE_EDGE": Color("8b8f94"),
}

const DATA := {
	# Das Aussehen seit Auftrag 56: Violett, Pink, Orange
	"bisher": {
		"name": "bisher", "tag": "0", "why": "Abendrot aus Violett, Pink und Orange.",
		"DIM": Color(0.93, 0.9, 0.93, 0.86), "SHADE": Color(0.03, 0.01, 0.05),
		"ACCENT": Color(1.0, 0.27, 0.53), "SECOND": Color(1.0, 0.56, 0.24), "INFO": Color(0.55, 0.74, 1.0), "INK": Color(0.055, 0.035, 0.085),
		"FILL": Color(1.0, 0.56, 0.24), "ROUTE": Color(1.0, 0.27, 0.53),
		"RAMP": [Color(0.5, 0.3, 0.95), Color(1.0, 0.27, 0.53), Color(1.0, 0.56, 0.24)],
		"SHOP": Color(0.95, 0.9, 1.0), "PEOPLE": Color(0.75, 0.62, 1.0), "SUPPLIER": Color(0.78, 0.62, 1.0), "CUSTOMER": Color(0.98, 0.6, 0.32),
		"BUBBLE": Color("6a3fc4"), "BUBBLE_IN": Color("332a40"), "SPOT": Color("4a3358"), "GLASS": Color("120d1b"), "GLOW": Color("3a1d3d"),
		"CASE": Color("3b3742"), "CASE_EDGE": Color("8d8794"),
		"APPS": {"messages": Color("ff8f3d"), "contacts": Color("b48cff"), "suppliers": Color("bdeb6b"), "jobs": Color("ffd34d"), "map": Color("ff5a92")},
		"MAP": {"land": Color("2a2536"), "green": Color("33513f"), "water": Color("2f5688"), "foot": Color("423c54"), "casing": Color("17121f"),
				"small": Color("655e79"), "minor": Color("9a93a8"), "major": Color("ece4da"), "rail": Color("7a4f8f"), "houses": Color("463f5a"), "gate": Color("e0b071")},
	},
	"laterne": {
		"name": "Laterne", "tag": "A", "why": "Natriumlicht auf nassem Asphalt: warmes Orange auf kaltem Blaugrau.",
		"ACCENT": Color("ff8420"), "SECOND": Color("ffcdb0"), "INFO": Color("a9bac8"), "INK": Color("0c1016"),
		"FILL": Color("ff8420"), "ROUTE": Color("ff8420"), "RAMP": [Color("a85312"), Color("ff8420"), Color("ffb27a")],
		"DIRTY": Color("ffe27a"), "MISSION": Color("fff06b"), "STAMINA": Color("ffe9b8"), "DANGER": Color("ff3352"), "FIRE": Color("ff6a1f"),
		"PEOPLE": Color("b8c7d6"), "SUPPLIER": Color("b8c7d6"), "CUSTOMER": Color("ffcdb0"),
		"BUBBLE": Color("8a430d"), "BUBBLE_IN": Color("262d36"), "SPOT": Color("38424e"), "GLASS": Color("0d1117"), "GLOW": Color("2e2419"),
		"APPS": {"messages": Color("ff8420"), "contacts": Color("b8c7d6"), "suppliers": Color("bdeb6b"), "jobs": Color("fff06b"), "map": Color("ffcdb0")},
		"MAP": {"land": Color("20252c"), "green": Color("2f4838"), "water": Color("2c4a68"), "foot": Color("353b43"), "casing": Color("101419"),
				"small": Color("575e67"), "minor": Color("8d939a"), "major": Color("ece6da"), "rail": Color("7a6a55"), "houses": Color("3c434b"), "gate": Color("ffcdb0")},
	},
	"rhein": {
		"name": "Rhein", "tag": "B", "why": "Tiefes Petrol wie der Fluss und die Kacheln der Kneipe, dazu das Messing vom Zapfhahn.",
		"ACCENT": Color("127f7c"), "SECOND": Color("cfb285"), "INFO": Color("8fc4be"), "INK": Color("071416"),
		"FILL": Color("cfb285"), "ROUTE": Color("35c9c0"), "RAMP": [Color("0d5f60"), Color("1fa39d"), Color("cfb285")],
		"DROP": Color("d3e3df"), "PEOPLE": Color("b9cfca"), "SUPPLIER": Color("b9cfca"), "CUSTOMER": Color("f0a868"),
		"BUBBLE": Color("0f6a69"), "BUBBLE_IN": Color("1f3032"), "SPOT": Color("24494a"), "GLASS": Color("08161a"), "GLOW": Color("10393b"),
		"APPS": {"messages": Color("2bb3ac"), "contacts": Color("cfb285"), "suppliers": Color("bdeb6b"), "jobs": Color("ffd34d"), "map": Color("8fc4be")},
		"MAP": {"land": Color("17292b"), "green": Color("2c4f3b"), "water": Color("24597a"), "foot": Color("283d3e"), "casing": Color("0a1718"),
				"small": Color("4c6261"), "minor": Color("869b98"), "major": Color("ece6d6"), "rail": Color("8a7750"), "houses": Color("2e4647"), "gate": Color("cfb285")},
	},
	"kupfer": {
		"name": "Kupferdach", "tag": "C", "why": "Blankes Kupfer und die grüne Patina der alten Dächer.",
		"ACCENT": Color("d8976a"), "SECOND": Color("a3cfc6"), "INFO": Color("a3cfc6"), "INK": Color("0c1312"),
		"FILL": Color("d8976a"), "ROUTE": Color("e8a071"), "RAMP": [Color("8a5232"), Color("d8976a"), Color("a3cfc6")],
		"DANGER": Color("ff3030"), "PEOPLE": Color("c3d3cc"), "SUPPLIER": Color("c3d3cc"), "CUSTOMER": Color("f3c9a5"),
		"BUBBLE": Color("80492b"), "BUBBLE_IN": Color("26312f"), "SPOT": Color("38504b"), "GLASS": Color("0d1514"), "GLOW": Color("1f3a36"),
		"APPS": {"messages": Color("d8976a"), "contacts": Color("a3cfc6"), "suppliers": Color("bdeb6b"), "jobs": Color("ffd34d"), "map": Color("f3c9a5")},
		"MAP": {"land": Color("1f2826"), "green": Color("35523f"), "water": Color("2a5268"), "foot": Color("33403c"), "casing": Color("0e1412"),
				"small": Color("58665f"), "minor": Color("8f9c94"), "major": Color("ece6da"), "rail": Color("8a6750"), "houses": Color("394844"), "gate": Color("a3cfc6")},
	},
	"ziegel": {
		"name": "Ziegel", "tag": "D", "why": "Der dunkle Backstein der Altbauten und Kreide auf der Kneipentafel.",
		"ACCENT": Color("a94431"), "SECOND": Color("eadccb"), "INFO": Color("c9b8a6"), "INK": Color("130d0b"),
		"FILL": Color("eadccb"), "ROUTE": Color("e2694c"), "RAMP": [Color("6f2b1f"), Color("a94431"), Color("eadccb")],
		"DANGER": Color("ff4a55"), "PEOPLE": Color("c4cbd0"), "SUPPLIER": Color("c4cbd0"), "CUSTOMER": Color("f0b080"),
		"BUBBLE": Color("84382a"), "BUBBLE_IN": Color("332925"), "SPOT": Color("553c33"), "GLASS": Color("150f0d"), "GLOW": Color("3d2019"),
		"APPS": {"messages": Color("d9674f"), "contacts": Color("eadccb"), "suppliers": Color("bdeb6b"), "jobs": Color("ffd34d"), "map": Color("c9b8a6")},
		"MAP": {"land": Color("2a2421"), "green": Color("3c4f38"), "water": Color("34536e"), "foot": Color("413833"), "casing": Color("15100e"),
				"small": Color("665b54"), "minor": Color("9c9188"), "major": Color("eee4d4"), "rail": Color("7d6a52"), "houses": Color("573a30"), "gate": Color("eadccb")},
	},
	"emaille": {
		"name": "Emaille", "tag": "E", "why": "Altes Emailleschild an der Hauswand: Cremeweiß und Stahlgrau, bunt ist nur, was etwas bedeutet.",
		"ACCENT": Color("f1e9da"), "SECOND": Color("a9b8c2"), "INFO": Color("a9b8c2"), "INK": Color("0d0f12"),
		"FILL": Color("f1e9da"), "ROUTE": Color("ffffff"), "RAMP": [Color("7d868c"), Color("f1e9da"), Color("f1e9da")],
		"CLEAN": Color("6fe389"), "HEALTH": Color("6cd67c"), "PEOPLE": Color("a9b8c2"), "SUPPLIER": Color("a9b8c2"), "CUSTOMER": Color("f0b080"),
		"BUBBLE": Color("4c5860"), "BUBBLE_IN": Color("262a2e"), "SPOT": Color("40484e"), "GLASS": Color("0f1114"), "GLOW": Color("272c31"),
		"APPS": {"messages": Color("f1e9da"), "contacts": Color("a9b8c2"), "suppliers": Color("bdeb6b"), "jobs": Color("ffd34d"), "map": Color("cdc5b6")},
		"MAP": {"land": Color("22262a"), "green": Color("36493d"), "water": Color("2c4c66"), "foot": Color("363b40"), "casing": Color("101214"),
				"small": Color("50565c"), "minor": Color("70777d"), "major": Color("a0a5a7"), "rail": Color("6b6455"), "houses": Color("3d4449"), "gate": Color("a9b8c2")},
	},
}


static func has(id: String) -> bool:
	return DATA.has(id)


## Alle Werte einer Farbwelt samt Grundwerten.
static func full(id: String) -> Dictionary:
	var out := BASE.duplicate()
	out.merge(DATA[id] if DATA.has(id) else DATA[DEFAULT], true)
	# Jede Rolle bekommt eine eigene Zahl: Gleiche Farben weichen um 1/255 im Blau ab (unsichtbar). So weiß `UiLook.repaint` bei einem
	# schon gebauten Text, welche Rolle er hat.
	# Reines Weiß und Schwarz bleiben frei, die stehen auch als feste Farben in Abdunklung und Blende.
	var used := {Color.WHITE.to_rgba32(): true, Color.BLACK.to_rgba32(): true}
	for k: String in out:
		if out[k] is Color:
			out[k] = _own(out[k], used)
	for k: String in out:                    # Karten und App-Symbole danach, damit die Hauptrollen ihre genauen Werte behalten
		var v: Variant = out[k]
		if v is Dictionary:
			out[k] = (v as Dictionary).duplicate()
			for sub: String in v:
				out[k][sub] = _own(v[sub], used)
		elif v is Array:
			out[k] = (v as Array).map(func(c: Color) -> Color: return _own(c, used))
	return out


static func _own(c: Color, used: Dictionary) -> Color:
	while used.has(Color(c, 1.0).to_rgba32()):
		c.b += -1.0 / 255.0 if c.b > 0.5 else 1.0 / 255.0
	used[Color(c, 1.0).to_rgba32()] = true
	return c


## Findet eine Farbwelt nach Kennung, Name oder Buchstabe („B“); "" wenn es sie nicht gibt.
static func find(what: String) -> String:
	for id: String in ORDER:
		if what.to_lower() in [id, String(DATA[id]["name"]).to_lower(), String(DATA[id]["tag"]).to_lower()]:
			return id
	return ""


## Namen für den Schalter im Pausenmenü, in der Reihenfolge von `ORDER`.
static func labels() -> Array:
	return ORDER.map(func(id: String) -> String: return String(DATA[id]["name"]) if id == DEFAULT else "%s %s" % [DATA[id]["tag"], DATA[id]["name"]])


## Alle einzelnen Farben flach: Rolle -> Farbe („MAP.land“, „RAMP.0“), zum Umfärben offener Fenster.
static func flat(id: String) -> Dictionary:
	var out := {}
	var p := full(id)
	for k: String in p:
		var v: Variant = p[k]
		if v is Color:
			out[k] = v
		elif v is Dictionary:
			for sub: String in v:
				out["%s.%s" % [k, sub]] = v[sub]
		elif v is Array:
			for i in (v as Array).size():
				out["%s.%d" % [k, i]] = v[i]
	return out
