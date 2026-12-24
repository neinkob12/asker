class_name Credits
extends RefCounted
## Mitwirkende (Auftrag 59): wessen Arbeit im Spiel steckt, als Daten, dazu die Seite für Hauptmenü und Pausenmenü (`Credits.page()`).
## Wer fremdes Material ins Spiel holt, trägt es hier UND in `assets/LIZENZ.md` ein. `must`: Die Lizenz verlangt die Nennung (Name,
## Quelle, Lizenz, bei CC BY auch, dass etwas geändert wurde); diese Einträge prüft `tools/check_mocap.gd` und dürfen nie wegfallen.

const CC_BY := ["CC BY 4.0", "https://creativecommons.org/licenses/by/4.0/"]
const CC0 := ["CC0 1.0", "https://creativecommons.org/publicdomain/zero/1.0/"]
const CC_BY_SA := ["CC BY-SA 4.0", "https://creativecommons.org/licenses/by-sa/4.0/deed.de"]
const DL_ZERO := ["Datenlizenz Deutschland Zero 2.0", "https://www.govdata.de/dl-de/zero-2-0"]
const OFL := ["SIL Open Font License 1.1", "https://openfontlicense.org/"]

## [Überschrift, Einträge]; Eintrag: what, by, use, src (Quelle), lic [Name, Link], must
const GROUPS := [
	["Bewegungen", [
		{"what": "100STYLE Dataset", "by": "Ian Mason", "use": "Gehen, Joggen und Stehen der Leute, rudernde Arme auf der Flucht, Schieben, Ziehen und Zeichen der Einsatzkräfte. Die Aufnahmen wurden angepasst: auf unsere Figuren übertragen, gekürzt, zu Schleifen geschlossen.",
			"src": "https://zenodo.org/records/8127870", "lic": CC_BY, "must": true},
		{"what": "Environment-aware Motion Matching (Datensatz)", "by": "Jose Luis Ponton, Sheldon Andrews, Carlos Andújar, Nuria Pelechano",
			"use": "Loslaufen, Anhalten und Umdrehen der Leute. Die Aufnahmen wurden angepasst: auf unsere Figuren übertragen, gekürzt, Füße geheftet.",
			"src": "https://zenodo.org/records/17220516", "lic": CC_BY, "must": true},
		{"what": "AndyData-lab-onePerson", "by": "Pauline Maurice, Adrien Malaisé, Serena Ivaldi, Olivier Rochel, Clélie Amiot, Nicolas Paris, Guy-Junior Richard, Lars Fritzsche",
			"use": "Knien, Hocken, Heben und Überkopfarbeit bei Rettungsdienst und Feuerwehr. Die Aufnahmen wurden angepasst: auf unsere Figuren übertragen, gekürzt, Füße und Knie geheftet.",
			"src": "https://zenodo.org/records/3254403", "lic": CC_BY, "must": true},
		{"what": "AndyData-lab-onePersonWithShoes", "by": "Adrien Malaisé, Pauline Maurice, Francis Colas, Olivier Rochel, Serena Ivaldi",
			"use": "Vorbeugen und Aufheben bei Rettungsdienst und Feuerwehr. Die Aufnahmen wurden angepasst: auf unsere Figuren übertragen, gekürzt, Füße geheftet.",
			"src": "https://zenodo.org/records/1472122", "lic": CC_BY, "must": true},
		{"what": "Emotional body motion data", "by": "Jung Myeongul, Cho Youngwug, Kim Jejoong, Kim Hyungsook, Kim Kwanguk (Kenny)",
			"use": "Angst der Leute vor einer Waffe. Die Aufnahmen wurden angepasst: ausgewählt, in Haltungen umgerechnet, geglättet, zu Schleifen geschlossen.",
			"src": "https://zenodo.org/records/10052504", "lic": CC_BY, "must": true},
		{"what": "Constructing predictive models of human running (Messdaten)", "by": "Horst-Moritz Maus, Shai Revzen, John Guckenheimer, Christian Ludwig, Johann Reger, Andre Seyfarth",
			"use": "Rennen der Leute, aus Messpunkten echter Läufer berechnet und für schnelles Rennen angepasst",
			"src": "https://zenodo.org/records/4969580", "lic": CC0, "must": false},
		{"what": "CMU Graphics Lab Motion Capture Database", "by": "Carnegie Mellon University Graphics Lab, BVH-Fassung von B. Hahne", "use": "Deine Faustschläge und deine Deckung in der Ich-Sicht (Aufnahmen 14_01 bis 14_03, 17_10), die Hiebe mit Schläger, Latte und Eisen (124_07, 80_71) und die Schläge der Leute, einzeln ausgeschnitten und angepasst. Dazu Wälzen am Boden, wenn die Kleidung brennt (Aufnahme 111_21), auf unsere Figuren übertragen und zur Schleife geschlossen. The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217.",
			"src": "http://mocap.cs.cmu.edu", "lic": ["Frei verwendbar, Nennung erbeten", "http://mocap.cs.cmu.edu/faqs.php"], "must": true},
		{"what": "Universal Animation Library 1 und 2", "by": "Quaternius", "use": "Skelett der Figuren, Handlungen wie Werfen, Zielen, Fallen und Aufstehen",
			"src": "https://quaternius.com", "lic": CC0, "must": false},
	]],
	["Karte", [
		{"what": "OpenStreetMap", "by": "© OpenStreetMap-Mitwirkende", "use": "Straßen, Häuser und Gleise der Südstadt, für das Spiel umgebaut. Läden und Namen sind erfunden.",
			"src": "https://www.openstreetmap.org/copyright", "lic": ["Open Database License (ODbL) 1.0", "https://opendatacommons.org/licenses/odbl/1-0/"], "must": true},
		{"what": "Overture Maps", "by": "Overture Maps Foundation", "use": "Aufbereitung der Kartendaten", "src": "https://overturemaps.org",
			"lic": ["Quellen und Lizenzen", "https://docs.overturemaps.org/attribution/"], "must": true},
		{"what": "Gebäudemodelle LoD2 und Gebäudereferenzen", "by": "Geobasis NRW", "use": "Traufhöhe, Firsthöhe und Dachform der Häuser, Hausnummern",
			"src": "https://www.bezreg-koeln.nrw.de/geobasis-nrw", "lic": DL_ZERO, "must": false},
		{"what": "Luftbild (True Orthophoto 2022)", "by": "Stadt Köln, 2023", "use": "Farbe und Deckung der Dächer, kein Bild steckt im Spiel",
			"src": "https://geoportal.stadt-koeln.de", "lic": DL_ZERO, "must": false},
		{"what": "Straßenfotos", "by": "die Mitwirkenden von Panoramax", "use": "nur angesehen: Vorlage für Häuser und Straßen, kein Bild steckt im Spiel",
			"src": "https://panoramax.fr", "lic": CC_BY_SA, "must": true},
		{"what": "360°-Straßenfotos", "by": "die Mitwirkenden von Mapillary", "use": "nur angesehen: Farbe, Fenster und Aufbau der Häuser, Lage von Bänken und Mülleimern, kein Bild steckt im Spiel",
			"src": "https://www.mapillary.com", "lic": CC_BY_SA, "must": true},
		{"what": "Hausfotos aus Köln-Neustadt-Süd (Wikimedia Commons)", "by": "GeorgDerReisende", "use": "nur angesehen: Farbe, Material und Aufbau einzelner Häuser, kein Bild steckt im Spiel",
			"src": "https://commons.wikimedia.org/wiki/User:GeorgDerReisende", "lic": CC_BY_SA, "must": true},
		{"what": "Listen der Baudenkmäler in Köln-Altstadt-Süd und Köln-Neustadt-Süd", "by": "die Mitwirkenden der Wikipedia", "use": "welche Häuser Denkmäler sind und wann sie gebaut wurden",
			"src": "https://de.wikipedia.org/wiki/Liste_der_Baudenkmäler_im_Kölner_Stadtteil_Neustadt-Süd", "lic": CC_BY_SA, "must": true},
	]],
	["Schrift", [
		{"what": "Barlow", "by": "The Barlow Project Authors", "use": "Schrift aller Anzeigen, unverändert", "src": "https://github.com/jpt/barlow", "lic": OFL, "must": true},
		{"what": "Oswald, Lora, Lobster, Pacifico, Federant, Baloo 2", "by": "die jeweiligen Project Authors", "use": "Buchstaben auf den Ladenschildern",
			"src": "https://fonts.google.com", "lic": OFL, "must": false},
		{"what": "Abril Fatface, Alfa Slab One, Anton, Bebas Neue, Cabin Sketch, Caveat Brush, Crimson Text SemiBold, DM Serif Display, Gloria Hallelujah, Lobster Two, Monoton, Pacifico, Patrick Hand, Poiret One, Righteous", "by": "die jeweiligen Project Authors", "use": "Tafeln, Plakate, Einbände und Etiketten in den Läden",
			"src": "https://fonts.google.com", "lic": OFL, "must": false},
	]],
	["Oberflächen, Modelle und Töne", [
		{"what": "Texturen", "by": "Poly Haven", "use": "Putz, Klinker, Asphalt, Pflaster, Holz, Erde und Parkwege, Leder, Möbel und Theken in den Läden", "src": "https://polyhaven.com", "lic": CC0, "must": false},
		{"what": "Himmel", "by": "Poly Haven", "use": "Wolken, Abend und Nacht am Vorzeige-Platz (HDR)", "src": "https://polyhaven.com", "lic": CC0, "must": false},
		{"what": "Texturen", "by": "ambientCG", "use": "Gras, Halme, Blätter und Laub der Wiesen, Kunststoff und Metall in den Läden", "src": "https://ambientcg.com", "lic": CC0, "must": false},
		{"what": "Texturen", "by": "Poly Haven", "use": "Rinde der Bäume am Vorzeige-Platz (bark_platanus, bark_brown_02)", "src": "https://polyhaven.com", "lic": CC0, "must": false},
		{"what": "Texturen", "by": "ambientCG", "use": "Laub der Bäume am Vorzeige-Platz (LeafSet010, LeafSet014, LeafSet024)", "src": "https://ambientcg.com", "lic": CC0, "must": false},
		{"what": "Human Base Meshes", "by": "Blender Studio", "use": "Form der Hände und Unterarme aus der Ich-Sicht, umgeformt und neu bemalt", "src": "https://www.blender.org/download/demo-files/", "lic": CC0, "must": false},
		{"what": "Low Poly Arms Rigged", "by": "DevMops", "use": "deine Arme und Hände", "src": "https://opengameart.org/content/low-poly-arms-rigged", "lic": CC0, "must": false},
		{"what": "MakeHuman Grundkörper", "by": "MakeHuman Team", "use": "Vorlage für neue Arme und Hände", "src": "http://www.makehumancommunity.org", "lic": CC0, "must": false},
		{"what": "RPG Audio", "by": "Kenney", "use": "Stoff, Leder, Münzen", "src": "https://kenney.nl", "lic": CC0, "must": false},
		{"what": "Texturen und Modelle", "by": "Poly Haven", "use": "Stein, Asphalt, Pflaster, Putz und Bankholz am Vorzeige-Platz, Pflanzen, Möbel und Waren in den Schaufenstern und davor, Klimageräte", "src": "https://polyhaven.com", "lic": CC0, "must": false},
		{"what": "Blätter und Halme", "by": "ambientCG", "use": "Laub und Unkraut am Vorzeige-Platz", "src": "https://ambientcg.com", "lic": CC0, "must": false},
	]],
	["Technik", [
		{"what": "Godot Engine", "by": "Juan Linietsky, Ariel Manzur und die Godot-Mitwirkenden", "use": "das Programm, in dem das Spiel läuft (Lizenztext unten)",
			"src": "https://godotengine.org", "lic": ["MIT", "https://godotengine.org/license/"], "must": true},
	]],
	["Leute am Vorzeige-Platz", [
		# Auftrag 68, Leute (figuren)
		{"what": "MakeHuman und MPFB (Grundkörper, Formen, Gewichte, Haut, Augen, Brauen, Kleidung)", "by": "MakeHuman Team und Community; Kleidung von MRT, Namuhekam, cortu; Brillen von spamrakuen und MRT; Bartmaske von jartur69",
			"use": "Körper, Gesichter und ein Teil der Kleidung der realistischen Leute. Alle Menschen sind erfunden.",
			"src": "https://static.makehumancommunity.org", "lic": CC0, "must": false},
		{"what": "MakeHuman-Kleidung: classic jeans, half-boots", "by": "punkduck", "use": "Kleidung der Leute, angepasst: umgeformt, neu gewichtet, vereinfacht, eingefärbt",
			"src": "https://static.makehumancommunity.org", "lic": CC_BY, "must": true},
		{"what": "MakeHuman-Kleidung: tight jeans, v-neck top, tennis shoes, comfortable sneakers", "by": "punkduck", "use": "Kleidung der Leute, angepasst: umgeformt, neu gewichtet, vereinfacht, eingefärbt",
			"src": "https://static.makehumancommunity.org", "lic": ["CC BY 3.0", "https://creativecommons.org/licenses/by/3.0/"], "must": true},
		{"what": "MakeHuman-Kleidung: knitted sweater 01 und 02, cardigan, male trousers 1, female trousers 1, oxford shoes", "by": "Mindfront (Sweden)",
			"use": "Kleidung der Leute, angepasst: umgeformt, neu gewichtet, vereinfacht, eingefärbt", "src": "https://static.makehumancommunity.org", "lic": CC_BY, "must": true},
		{"what": "MakeHuman-Kleidung: hooded sweat jacket, button-down shirt", "by": "Elvaerwyn", "use": "Kleidung der Leute, angepasst: umgeformt, neu gewichtet, vereinfacht, eingefärbt",
			"src": "https://static.makehumancommunity.org", "lic": ["CC BY (ohne Versionsangabe)", "https://creativecommons.org/licenses/by/4.0/"], "must": true},
	]],
]


## Eintrag für `Menus._open_pause_page`.
static func page() -> Dictionary:
	return {"label": "Mitwirkende", "build": build, "width": 760.0}


static func build() -> Control:
	var roll := ScrollContainer.new()
	roll.name = "Mitwirkende"
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var tree := Engine.get_main_loop() as SceneTree
	roll.custom_minimum_size = Vector2(0, clampf(tree.root.get_visible_rect().size.y - 260.0, 200.0, 900.0))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	roll.add_child(v)
	v.add_child(_line("Danke an alle, deren Arbeit in diesem Spiel steckt.", 18, UiStyle.DIM))
	for g in GROUPS:
		v.add_child(_gap(16))
		v.add_child(UiStyle.text(String(g[0]).to_upper(), 17, UiStyle.SECOND, UiStyle.F.NUM_MEDIUM))
		for e in g[1]:
			v.add_child(_gap(6))
			v.add_child(_line("%s, %s" % [e["what"], e["by"]], 21, UiStyle.WHITE))
			v.add_child(_line(String(e["use"]), 16, UiStyle.DIM))
			var links := HFlowContainer.new()
			links.add_theme_constant_override("h_separation", 18)
			links.add_child(_link(String(e["src"]).trim_prefix("https://").trim_prefix("www."), e["src"]))
			links.add_child(_link(e["lic"][0], e["lic"][1]))
			v.add_child(links)
	v.add_child(_gap(20))
	v.add_child(_line(Engine.get_license_text(), 12, UiStyle.DIM))
	return roll


static func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


static func _line(text: String, size: int, color: Color) -> Label:
	var l := UiStyle.text(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func _link(text: String, url: String) -> LinkButton:
	var b := LinkButton.new()
	b.text = text
	b.uri = url
	b.tooltip_text = url
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_font_override("font", UiStyle.font(UiStyle.F.NUM_MEDIUM))
	return b
