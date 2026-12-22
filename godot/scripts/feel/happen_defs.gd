class_name HappenDefs
extends RefCounted
## Zufallsereignisse auf der Straße als Daten (Auftrag 56, Strang `gefuehl`). Ein neues Ereignis ist ein Eintrag hier, ohne Code.
##
## Felder: `hours` [von, bis] (bis über 24 = nach Mitternacht), `weight`, `cast` (wer dabei ist, siehe unten), `lines` [[Nummer in cast,
## Text], …] (werden der Reihe nach gesagt, sobald der Spieler in Hörweite ist), `after` = [Sekunden nach dem ersten Satz, Folgen] (was
## ohne dich passiert), `title` und `ask` (Kopf und Satz des Auswahlfensters), `choices` = [{text, do: Folgen, need: {clean: n}}],
## `min_grams` (nur, wenn du so viel dabei hast), `dry` (nicht bei Regen).
##   cast: {at: [x, z] neben der Mitte, act: Zeitvertreib aus `IdleActs`, name, face: Nummer (sonst zur Mitte), kind: "officer"|"civil",
##          down: true (liegt verletzt da), run: true (rennt von Anfang an weg; stellen mit E, Schlag oder Schubsen)}
## Folgen (Liste aus kleinen Befehlen, `Happenings._do`):
##   ["say", Nummer, Text]  ["dirty", €]  ["clean", €]  ["grams", g]  ["rep", n]  ["crime", Art]  ["star"]  ["fight", Nummer]
##   ["brawl", a, b] (a schlägt b)  ["run", Nummer]  ["go", Nummer]  ["rescue", Nummer]  ["busker"]  ["push", Liste] (danach)  ["taxi", Nummer]
##   ["chance", 0..1, dann, sonst]  ["end"] (vorbei, alle gehen)

const DEFS := {
	"streit": {
		"hours": [9.0, 26.0], "weight": 3.0, "title": "Streit um einen Parkplatz", "ask": "Die beiden stehen kurz davor, sich zu schlagen.",
		"cast": [
			{"at": [-0.7, 0.0], "act": "hips", "name": "Südstadt-Original"},
			{"at": [0.7, 0.0], "act": "talk", "name": "Zugezogene Person"},
		],
		"lines": [
			[0, "Dat is MEIN Parkplatz! Ich steh hier seit zwanzig Jahren!"],
			[1, "Steht da dein Name dran? Ne? Dann fahr ich da rein."],
			[0, "Sag dat nochmal. Sag dat nochmal!"],
			[1, "Dat. Nochmal."],
			[0, "Jetzt reicht et mir aber!"],
		],
		"after": [21.0, [["brawl", 0, 1], ["end"]]],
		"choices": [
			{"text": "Dazwischengehen", "do": [["chance", 0.72, [["say", 1, "Is ja jut. Wegen nem Parkplatz. Bekloppt sind wir."], ["rep", 1.5], ["end"]],
					[["say", 0, "Und du hältst dich da raus!"], ["fight", 0], ["go", 1]]]]},
			{"text": "10 € auf das Original setzen", "need": {"clean": 10.0}, "do": [["brawl", 0, 1], ["chance", 0.5,
					[["say", 0, "Ha! Der hat gesessen."], ["clean", 10.0], ["end"]], [["say", 1, "Noch wat? Nein? Jut."], ["clean", -10.0], ["end"]]]]},
		],
	},
	"taschendieb": {
		"hours": [10.0, 23.0], "weight": 3.0, "title": "Du hast den Dieb", "ask": "In der Hand: eine fremde Geldbörse.",
		"cast": [
			{"at": [0.0, 0.0], "act": "look", "name": "Bestohlene Person"},
			{"at": [4.0, 1.0], "act": "idle", "name": "Taschendieb", "run": true},
		],
		"lines": [[0, "Haltet den Dieb! Mein Portemonnaie! Da rennt er!"], [0, "Kann den nicht mal einer aufhalten?!"]],
		"after": [40.0, [["say", 0, "Weg. Natürlich. Danke für nix, Leute."], ["end"]]],
		"talk": [1],
		"choices": [
			{"text": "Zurückgeben lassen", "do": [["say", 1, "Is ja gut, is ja gut! Hier! Lass mich los!"], ["run", 1], ["clean", 20.0], ["rep", 3.0], ["end"]]},
			{"text": "Geldbörse selbst behalten", "do": [["say", 1, "Du bist ja schlimmer als ich!"], ["run", 1], ["dirty", 65.0], ["crime", "pickpocket"], ["end"]]},
		],
	},
	"panne": {
		"hours": [7.0, 24.0], "weight": 2.5, "title": "Der Wagen springt nicht an", "ask": "„Kannste mal eben mit anschieben?“",
		"near": "parked",
		"cast": [{"at": [0.0, 0.0], "act": "hips", "name": "Mensch mit Panne"}],
		"lines": [[0, "Och nö. Nicht heute. Nicht HIER."], [0, "Hallo? Kann mal wer mit anpacken? Der springt nicht an!"], [0, "Alle gucken, keiner hilft. Dat is Köln."]],
		"after": [60.0, [["say", 0, "Dann eben mit der Bahn."], ["end"]]],
		"choices": [
			{"text": "Anschieben", "do": [["say", 0, "Und … hau ruck! Hau ruck!"],
					["push", [["say", 0, "Er läuft! Er läuft! Hier, kauf dir wat Schönes."], ["clean", 15.0], ["rep", 2.0], ["end"]]]]},
			{"text": "„Ich guck mal in den Kofferraum“", "do": [["say", 0, "Joh, mach mal. … Hey! Dat is mein Werkzeug!"], ["dirty", 30.0], ["crime", "pickpocket"], ["end"]]},
		],
	},
	"unfall": {
		"hours": [6.0, 26.0], "weight": 2.0, "title": "Jemand liegt am Boden", "ask": "Umgekippt, mitten auf dem Gehweg. Die Person atmet, blutet aber am Kopf.",
		"cast": [
			{"at": [0.0, 0.0], "down": true, "name": "Verletzte Person"},
			{"at": [1.3, 0.4], "act": "nervous", "name": "Stimme aus der Menge", "face": 0},
		],
		"lines": [[1, "Hilfe! Hier is jemand umgekippt!"], [1, "Mein Akku is leer! Hat denn keiner ein Handy?!"]],
		"after": [55.0, [["rescue", 0], ["say", 1, "Endlich! Einer oben im Haus hat angerufen."], ["end"]]],
		"choices": [
			{"text": "Den Rettungsdienst rufen", "do": [["rescue", 0], ["say", 1, "Danke! Echt. Die meisten laufen einfach weiter."], ["rep", 3.0], ["end"]]},
			{"text": "Heimlich in die Taschen greifen", "do": [["dirty", 40.0], ["say", 1, "Sag mal, spinnst du?! Ich hab dat gesehen!"], ["crime", "robbery_ped"], ["end"]]},
		],
	},
	"razzia": {
		"hours": [14.0, 26.0], "weight": 2.0, "title": "Kontrolle", "ask": "Zwei Beamte durchsuchen jemanden, den du vom Platz kennst.",
		"cast": [
			{"at": [0.0, 0.0], "act": "nervous", "name": "Junge Person mit Bauchtasche"},
			{"at": [1.2, 0.5], "kind": "officer", "name": "Polizei", "face": 0},
			{"at": [-1.1, 0.7], "kind": "officer", "name": "Polizei", "face": 0},
		],
		"lines": [[1, "So. Einmal die Taschen ausleeren, bitte."], [0, "Dat is Tee. Kräutertee. Für meine Oma."], [2, "Ihre Oma. Vierzig Gramm."], [0, "Sie hat sehr viel Husten."]],
		"after": [45.0, [["say", 1, "Dann kommen Sie mal mit."], ["go", 0], ["end"]]],
		"talk": [0, 1, 2],
		"choices": [
			{"text": "„Da vorne wird einer überfallen!“", "do": [["chance", 0.65,
					[["say", 1, "Wo? Los, komm!"], ["run", 0], ["rep", 4.0], ["grams", 5], ["end"]],
					[["say", 2, "Netter Versuch. Ihren Ausweis, bitte."], ["star"], ["end"]]]]},
			{"text": "Freundlich nicken und weitergehen", "do": [["say", 1, "Weitergehen. Hier gibt es nichts zu sehen."]]},
		],
	},
	"gasse": {
		"hours": [18.0, 28.0], "weight": 2.5, "title": "Ein Deal, der nicht deiner ist", "ask": "Zwei Fremde zählen Geld. In deinem Veedel.",
		"cast": [
			{"at": [-0.6, 0.0], "act": "nervous", "name": "Fremder Dealer"},
			{"at": [0.6, 0.0], "act": "look", "name": "Kundschaft"},
		],
		"lines": [[0, "Zehn für sechzig. Sonderpreis, weil Dienstag is."], [1, "Heut is doch gar nicht Dienstag."], [0, "Willste oder willste nicht?"]],
		"after": [40.0, [["go", 1], ["end"]]],
		"choices": [
			{"text": "10 g für 60 € mitnehmen", "need": {"dirty": 60.0}, "do": [["dirty", -60.0], ["grams", 10], ["say", 0, "Man sieht sich. Oder besser nicht."], ["end"]]},
			{"text": "„Das ist mein Platz. Verzieh dich.“", "do": [["chance", 0.55, [["say", 0, "Schon gut, schon gut! Ich war nie hier."], ["rep", 3.0], ["run", 0], ["go", 1], ["end"]],
					[["say", 0, "Sagt wer?"], ["fight", 0], ["run", 1]]]]},
			{"text": "Den Beutel wegreißen", "do": [["grams", 15], ["crime", "robbery_ped"], ["say", 0, "Du bist so was von tot!"], ["fight", 0], ["run", 1]]},
		],
	},
	"musik": {
		"hours": [13.0, 22.5], "weight": 2.0, "dry": true,
		"cast": [{"at": [2.6, 2.4], "act": "look", "name": "Person im Publikum"}, {"at": [3.6, 1.2], "act": "coffee", "name": "Person mit Stadtplan"}],
		"start": [["busker"]],
		"lines": [[0, "Dat Lied kenn ich. Dat spielt der jeden Tag."], [1, "Bei uns zu Hause gibt et so wat nicht."], [0, "Hier auch nur, wenn et nit rähnt."]],
		"after": [70.0, [["end"]]],
		"choices": [
			{"text": "Mitwippen und zuhören", "do": [["say", 0, "Siehste, geht doch. Musik is für alle da."], ["rep", 0.5]]},
		],
	},
	"tourist": {
		"hours": [9.0, 21.0], "weight": 2.0, "title": "„Entschuldigung, wo geht es zum Dom?“", "ask": "Stadtplan verkehrt herum, Sonnenbrand, sehr freundlich.",
		"cast": [{"at": [0.0, 0.0], "act": "watch", "name": "Person mit Stadtplan"}],
		"lines": [[0, "Hallo? Sorry? Der Dom, bitte?"], [0, "Alle sagen: „Kannste nicht verfehlen.“ Ich verfehle ihn seit zwei Stunden."]],
		"after": [50.0, [["say", 0, "Ich frage den Mann mit der Taube."], ["end"]]],
		"choices": [
			{"text": "Severinstraße hoch, immer geradeaus", "do": [["say", 0, "Danke! Endlich jemand, der hier wohnt. Für Sie, ein Kölsch!"], ["clean", 5.0], ["rep", 1.0], ["end"]]},
			{"text": "Über den Rhein, dann links", "do": [["say", 0, "Über den… Oh. Schwimmen? Okay!"], ["rep", -0.5], ["end"]]},
			{"text": "Dom ist zu. Aber ich hätte da was anderes", "do": [["chance", 0.5, [["say", 0, "Oh! Ja. Souvenir! Sehr gut."], ["grams", -2], ["dirty", 40.0], ["end"]],
					[["say", 0, "Nein, nein, danke. Ich nehme den Magneten."], ["end"]]]], "need": {"grams": 2}},
		],
	},
	"heimweg": {
		"hours": [22.5, 28.5], "weight": 3.0, "title": "Zu viel gefeiert", "ask": "Sucht seit einer Stunde die eigene Haustür. Es ist die falsche Straße.",
		"cast": [{"at": [0.0, 0.0], "act": "scratch", "name": "Person auf dem Heimweg"}],
		"lines": [[0, "Der Schlüssel passt nicht. Der hat gestern noch gepasst!"], [0, "Viva… Dings. Colonia. Wo wohn ich noch mal?"]],
		"after": [55.0, [["say", 0, "Ich schlaf hier. Is schön hier."], ["end"]]],
		"choices": [
			{"text": "Ein Taxi zahlen (15 €)", "need": {"clean": 15.0}, "do": [["clean", -15.0], ["taxi", 0], ["say", 0, "Du bist ein juter Mensch. Ich vergess dat nie. Wie heißte?"], ["rep", 3.5], ["end"]]},
			{"text": "Beim Suchen „helfen“", "do": [["dirty", 35.0], ["crime", "pickpocket"], ["say", 0, "Danke, sehr nett! … Wo is mein Geld?"], ["end"]]},
		],
	},
}


## Prüft alle Einträge (für `check_feel`): Fehler als Liste, leer = in Ordnung.
static func problems() -> Array:
	var out: Array = []
	var verbs := {"say": 2, "dirty": 1, "clean": 1, "grams": 1, "rep": 1, "crime": 1, "star": 0, "fight": 1, "brawl": 2, "run": 1, "go": 1, "rescue": 1,
			"busker": 0, "push": 1, "taxi": 1, "chance": 3, "end": 0}
	for id: String in DEFS:
		var d: Dictionary = DEFS[id]
		var n: int = (d["cast"] as Array).size()
		var lists: Array = [d.get("start", []), d["after"][1]]
		for c: Dictionary in d["choices"]:
			lists.append(c["do"])
		while not lists.is_empty():
			for a: Array in lists.pop_back():
				if not verbs.has(a[0]) or a.size() - 1 != int(verbs[a[0]]):
					out.append("%s: Befehl %s" % [id, a])
				elif a[0] in ["say", "fight", "run", "go", "rescue", "taxi", "brawl"] and int(a[1]) >= n:
					out.append("%s: Figur %s fehlt" % [id, a[1]])
				elif a[0] == "chance":
					lists.append(a[2])
					lists.append(a[3])
				elif a[0] == "push":
					lists.append(a[1])
		for l: Array in d["lines"]:
			if int(l[0]) >= n or String(l[1]).length() > 130:
				out.append("%s: Satz %s" % [id, l])
	return out
