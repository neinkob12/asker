class_name AnprallTable
extends RefCounted
## Jedes Ding der Welt und was passiert, wenn man es trifft (Auftrag 69). `check_anprall` sammelt alle Arten aus den Daten und wird rot, sobald eine hier
## keine Zeile hat; daraus entsteht auch die Tabelle in docs/anprall.md (`--schreiben`). Tempi in km/h kommen aus `ObstaclesBalance.BREAK`.

const COLUMNS := ["zu Fuß", "Rad, Roller", "Auto langsam", "Auto schnell", "Bus, Bahn", "Schuss", "Explosion"]

## Gruppe → sieben Spalten. {knick} und {riss} werden je Art eingesetzt.
const GROUPS := {
	"mast": ["fest", "Sturz", "Delle, neigt sich", "knickt ab {knick}, reißt ab {riss} km/h", "wie Auto", "Loch, Funken", "verbiegt, nah reißt er ab"],
	"schrauben": ["fest", "Sturz", "Schramme", "reißt ab {riss} km/h aus dem Boden und fliegt mit", "wie Auto", "Loch", "nah reißt es ab"],
	"weich": ["fest", "Sturz", "biegt sich vor dem Auto", "reißt ab", "wie Auto", "Loch", "verbiegt"],
	"flach": ["darüber", "darüber", "darüber", "darüber, klappert", "darüber", "Loch", "bleibt"],
	"lose": ["lässt sich schieben", "wird umgestoßen", "wird weggeschoben", "fliegt weg, geht kaputt", "wird überrollt", "Stoß, Loch", "fliegt weg"],
	"klein": ["wird angestoßen", "darüber", "wird überrollt", "wird platt", "wird platt", "hüpft weg", "fliegt weg"],
	"behaelter": ["fest", "Sturz", "kippt um", "fliegt weg, Inhalt fällt heraus", "wird überrollt", "Loch", "fliegt weg"],
	"zweirad": ["aufheben, aufsteigen", "Sturz, fällt um", "fällt um", "wird Schrott und überrollt", "wird überrollt", "Loch, Reifen platt", "brennt oder fliegt"],
	"auslage": ["wird angestoßen", "fällt um", "wird überrollt", "zersplittert, Ware rollt", "wird überrollt", "Loch", "fliegt weg"],
	"bild": ["nur Bild an der Wand", "die Wand dahinter hält", "die Wand dahinter hält", "die Wand dahinter hält", "nicht erreichbar", "Loch", "bleibt"],
	"wand": ["fest", "Sturz", "Kratzer und Lack", "Putz platzt ab, ab 40 km/h liegen Ziegel frei", "Bus wie Auto", "Loch, Staub", "bleibt"],
	"blech": ["fest", "Sturz", "Kratzer und Lack", "Delle", "Bus wie Auto", "Loch, Funken", "bleibt"],
	"scheibe": ["fest, einschlagen geht", "Sturz", "bleibt ganz", "zerspringt, Ware fliegt heraus", "zerspringt", "bricht", "zerspringt"],
	"baum": ["fest", "Sturz", "Krone schwankt, Laub fällt", "Äste brechen, Rinde ist ab", "wie Auto", "Loch im Holz", "schwankt, Laub fällt"],
	"duenn": ["fest", "Sturz", "Krone schwankt, Laub fällt", "Stamm bricht ab {riss} km/h und fällt um", "wie Auto", "Loch im Holz", "schwankt, Laub fällt"],
	"busch": ["hindurch, raschelt", "hindurch", "wird plattgedrückt, bremst weich", "Blätter fliegen, bleibt niedriger", "nicht erreichbar", "nichts", "nichts"],
	"efeu": ["die Wand dahinter hält", "die Wand dahinter hält", "die Wand dahinter hält", "die Wand dahinter hält", "nicht erreichbar", "Loch in der Wand", "nichts"],
	"parker": ["einsteigen", "Sturz", "Alarm, Warnblinker, der Besitzer kommt", "rutscht weg, Delle, Alarm", "Bus wie Auto", "Loch, Scheiben brechen, Alarm", "Alarm in der ganzen Straße"],
	"verkehr": ["wird umgefahren", "Sturz", "Delle, Hupen", "Totalschaden", "Schaden", "Loch, Fahrer flieht", "brennt"],
	"bahn": ["wird umgefahren", "Sturz", "Schaden, Bahn hält", "Schaden, Bahn hält", "hält an", "Scheibe bricht", "Scheiben brechen"],
	"person": ["Rempeln", "Sturz", "stolpert, fällt", "wird weggeschleudert", "wird weggeschleudert", "Treffer", "wird weggeschleudert"],
	"wasser": ["Geländer hält, man kann hinüberklettern und schwimmen", "Geländer hält", "Geländer hält", "bricht ab 14 km/h durchs Geländer, treibt und versinkt", "Bus wie Auto", "spritzt", "nichts"],
	"kante": ["Stufe", "holpert", "holpert", "Stoß in die Federn", "fährt nicht darüber", "Loch", "bleibt"],
}

## Art → [Name, Gruppe]; ab dem dritten Wert Abweichungen {Spalte: Text}
const ROWS := {
	# Möbel der Straße (`placement.props`)
	"lantern": ["Laterne", "mast", {4: "wie Auto, Licht geht aus", 5: "Lampe lässt sich ausschießen"}],
	"sign_square": ["Schild eckig", "mast"], "sign_round": ["Schild rund", "mast"], "sign_triangle": ["Schild dreieckig", "mast"], 
	"sign": ["Straßenschild", "mast"], "mailbox": ["Briefkasten", "mast", {3: "knickt ab {knick}, reißt ab {riss} km/h, Briefe fliegen"}],
	"hydrant": ["Hydrant", "mast", {3: "reißt ab {riss} km/h ab, Fontäne"}],
	"bollard": ["Poller", "mast", {3: "legt sich um ab {knick}, reißt ab {riss} km/h; die Reihe vor dem Tor hält immer"}],
	"bikestand": ["Fahrradbügel", "mast", {3: "legt sich um ab {knick}, reißt ab {riss} km/h"}],
	"bench": ["Bank", "schrauben", {0: "hinsetzen"}], "bench_grid": ["Gitterbank", "schrauben", {0: "hinsetzen"}], "bench_grid_red": ["Gitterbank rot", "schrauben", {0: "hinsetzen"}],
	"ticket": ["Parkautomat", "mast", {3: "knickt ab {knick}, reißt ab {riss} km/h, Münzen rollen"}],
	"cabinet": ["Schaltkasten", "schrauben", {3: "reißt ab {riss} km/h ab, die Straße wird dunkel"}],
	"planterbox": ["Pflanzkasten", "schrauben", {3: "kippt ab {riss} km/h und rutscht mit, Erde und Grün fliegen"}],
	"glasscont": ["Glascontainer", "schrauben", {3: "kippt ab {riss} km/h, Scherben und Flaschen"}],
	"column": ["Litfaßsäule", "wand"], "manhole": ["Kanaldeckel", "flach"],
	# Bewegliches
	"bin240": ["Mülltonne", "lose"], "litter": ["Mülleimer", "mast"], "litter_park": ["Mülleimer im Park", "mast"], "chair": ["Stuhl", "lose"], "table": ["Tisch", "lose"], "planter": ["Kübel", "lose"], "planter2": ["Kübel groß", "lose"],
	"cone": ["Hütchen", "lose"], "aframe": ["Aufsteller", "lose"], "crate": ["Getränkekiste", "lose"], "fruitcrate": ["Obstkiste", "auslage"], "bottle": ["Flasche", "lose", {3: "zerbricht", 5: "zerspringt"}],
	"veh_bike": ["Fahrrad am Bügel", "zweirad"],
	# Fest gebaute Welt
	"haus": ["Hauswand", "wand"], "mauer": ["Mauer, Sockel", "wand"], "tor": ["Torturm", "wand"], "rollgitter": ["Rollgitter, Garagentor", "blech"], "ladenfenster": ["Schaufenster", "scheibe"], "hausfenster": ["Hausfenster", "scheibe", {3: "zerspringt"}],
	"bauzaun": ["Bauzaun am Kartenrand", "blech", {6: "bleibt"}], "bahnsteig": ["Bahnsteig", "wand", {0: "Stufen und Rampen"}], "bordstein": ["Bordstein", "kante"], "wasser": ["Rhein", "wasser"],
	"bahnmast": ["Oberleitungsmast", "blech", {3: "hält, Delle im Auto, Funken"}], "bahnsteiglampe": ["Lampe am Bahnsteig", "blech"],
	"haltestelle_glas": ["Wartehäuschen, Scheibe", "scheibe", {2: "zerspringt", 3: "zerspringt, Krümel bleiben liegen"}], "haltestelle": ["Wartehäuschen, Gestell", "blech"],
	# Grün
	"baum": ["Baum", "baum"], "baum_duenn": ["Junger Baum (unter 6,8 m)", "duenn"], "busch": ["Busch", "busch"], "hecke": ["Hecke", "busch"], "efeu": ["Efeu", "efeu"],
	# Was fährt und lebt
	"parkendes_auto": ["Parkendes Auto", "parker"], "verkehr": ["Auto im Verkehr", "verkehr"], "bahn": ["Stadtbahn", "bahn"], "person": ["Mensch", "person"],
	# Kleinleben (`finds`)
	"container_blue": ["Papiercontainer", "behaelter"], "container_black": ["Müllcontainer", "behaelter"], "container_green": ["Container grün", "behaelter"], "container_full0": ["Container voll", "behaelter"], "container_full1": ["Container voll", "behaelter"],
	"bin_shut0": ["Tonne zu", "behaelter"], "bin_shut1": ["Tonne zu", "behaelter"], "bin_shut2": ["Tonne zu", "behaelter"], "bin_full0": ["Tonne voll", "behaelter"], "bin_full1": ["Tonne voll", "behaelter"], "bin_full2": ["Tonne voll", "behaelter"],
	"switchbox": ["Stromkasten", "behaelter", {3: "reißt ab, Funken"}], "chairs_red": ["Stuhlstapel", "behaelter"], "parasol_shut": ["Schirm zu", "behaelter"], "barrier": ["Absperrung", "behaelter"],
	"sofa": ["Sofa", "behaelter"], "mattress": ["Matratze", "behaelter"], "shelf": ["Regal", "behaelter"], "cart": ["Einkaufswagen", "behaelter"], "chalkboard": ["Tafel", "behaelter"],
}

const STANDS := {"board": "Klapptafel", "clothes": "Kleiderständer", "socks": "Sockenständer", "papers": "Zeitungsständer", "flowers": "Blumenstand", "bargain": "Wühltisch", "stack": "Kartonstapel", "fruit": "Obststand",
	"crates": "Kistenstapel", "parasol": "Sonnenschirm", "trashbags": "Müllsäcke", "cartons": "Kartons", "bistro": "Bistrotisch", "newspaper": "Zeitungskasten", "crates_fruit": "Obstkisten", "crates_drinks": "Getränkekisten"}
const TWO := {"bike": "Fahrrad", "scooter": "E-Roller", "ebike": "E-Bike", "moped": "Moped", "motorbike": "Motorrad", "bike_black": "Fahrrad schwarz", "bike_blue": "Fahrrad blau", "bike_green": "Fahrrad grün",
	"bike_ochre": "Fahrrad ocker", "bike_rent": "Mietrad", "escooter": "E-Roller am Straßenrand"}
## Beiwerk der Fronten, flach an der Wand oder am Boden
const FRONT_FLAT := ["mat", "bell", "number_a", "number_b", "number_c", "cellar", "vent", "poster_a", "poster_b", "poster_c", "sign_a", "sign_b", "sign_c", "wallbox"]


static func row(kind: String) -> Array:
	if ROWS.has(kind):
		return ROWS[kind]
	if STANDS.has(kind):
		return [STANDS[kind], "auslage"]
	if TWO.has(kind):
		return [TWO[kind], "zweirad"]
	return [kind, "bild"] if kind in FRONT_FLAT else []


static func cells(kind: String) -> Array:
	var r := row(kind)
	var out: Array = (GROUPS[r[1]] as Array).duplicate()
	if r.size() > 2:
		for i: int in r[2]:
			out[i] = r[2][i]
	var spec: Dictionary = ObstaclesBalance.BREAK.get(kind, {})
	var knick := float(spec.get("kink", 0.0))
	var riss := float(spec.get("tear", AnprallBalance.TREE_BREAK))
	return out.map(func(t: String) -> String: return t.replace("{knick}", str(roundi(knick * 3.6))).replace("{riss}", str(roundi(riss * 3.6))))
