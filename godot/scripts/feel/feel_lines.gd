class_name FeelLines
extends RefCounted
## Alle Sprüche des Systems „Gefühl“ als Daten: was Leute auf der Straße sagen, was aus der Gegensprechanlage kommt, was im Radio läuft.
## Alles erfunden, keine echten Personen, Vereine oder Sender. Platzhalter: {auto}, {ort}, {uhr}, {tag}.

## Anlass -> Sprüche. Die Anlässe prüft `remarks.gd`, in dieser Reihenfolge (oben gewinnt).
const REMARKS := {
	"gun": ["Ach du Scheiße, der Mensch hat ne Waffe!", "Weg hier! Weg!", "Is die echt? Die is echt!", "Mama, ich ruf dich später an!"],
	"fight": ["Ey! Hört auf, ihr Bekloppten!", "Dat jibt Ärger, sag ich dir.", "Lass gut sein, der hat genug!", "So wat am hellen Tag.", "Immer feste druff, wa?"],
	"run_over": ["Bist du wahnsinnig?!", "Führerschein im Lotto gewonnen, oder wat?", "Ruf einer nen Krankenwagen!"],
	"crash": ["Dat wird teuer.", "Parken nach Gehör, ne?", "Dä schöne Lack!", "Bremse is die in der Mitte!"],
	"horn": ["Ja, ja, ich geh ja schon!", "Hup nit so, ich bin nit taub!", "Hupen macht dich auch nit schneller.", "Is ja jut, fahr doch!", "Wat hupst du denn so?", "Drängler!"],
	"theft": ["Moment mal, dat is doch gar nicht dein Auto!", "Hey! Dat hab ich gesehen!", "Schon wieder einer. Jede Woche einer."],
	"blood": ["Du blutest da. Ne, ich will gar nix wissen.", "Um Himmels willen, wie siehst du denn aus?", "Wasch dir mal dat Gesicht, bevor dich einer anhält."],
	"wanted": ["Dich suchen die doch! Ich hab nix gesehen, ne?", "Da vorne steht Polizei, nur so als Tipp.", "Blaulicht die ganze Zeit. Wat is denn los heut?"],
	"wreck": ["Fährt dat noch oder rollt dat nur?", "Die Karre is reif für die Presse.", "Damit kommste nit durch den TÜV."],
	"car_police": ["Seit wann fahrt ihr denn allein?", "Schicke Uniform. Ach so, ohne."],
	"car_taxi": ["Taxi! Sind Sie frei? Ne? Typisch.", "Einmal zum Rhein, bitte. Hallo?"],
	"car": ["Schicker Wagen. {auto}, oder?", "Hier is Dreißig, du Rennfahrer.", "Mach ma die Mucke leiser!", "Wer hier nen Parkplatz findet, darf ihn behalten."],
	"bike": ["Klingel is an der Lenkstange!", "Gehweg heißt Gehweg, ne?", "Vorbildlich. Aber Licht wär schön."],
	"carry": ["Ziehst du um?", "Schwer? Sieht schwer aus.", "Da hinten im Kiosk suchen se noch wen zum Schleppen."],
	"smell": ["Riechste dat? Also ich riech dat.", "Hier riecht et nach Schulhof.", "Puh. Mein Neffe riecht auch so."],
	"famous": ["Dat is die Person, von der alle reden.", "Tach. Ich kenn dich. Von… ach, nix.", "Hein sagt, du bist in Ordnung.", "Machen Se Platz, hier kommt wer."],
	"rain": ["Köln bei Regen: nass, aber herzlich.", "Den Schirm hab ich extra zu Hause gelassen.", "Et rähnt. Et rähnt immer, wenn ich nix dabei hab."],
	"night": ["Die letzte Bahn is weg. Wie immer.", "Um die Uhrzeit nur noch Verliebte und Verrückte.", "Haste mal nen Euro für die Bahn?", "Leise, hier schlafen Leute. Hab ich gehört."],
	"evening": ["Feierabend! Ein Kölsch, dann nach Haus. Oder zwei.", "Et is noch immer jut jegange.", "Kommste mit auf'n Platz? Alle sind da."],
	"morning": ["Morjen. Ohne Kaffee sag ich nix.", "Die Bahn hat Verspätung. Ich mein: Die Bahn fährt.", "Brötchen sind schon wieder teurer geworden."],
	"day": ["Tach zusammen.", "Bei uns im Veedel kennt jeder jeden. Leider.", "Weißte noch, wie dat hier früher aussah? Genauso.", "Baustelle, Baustelle, Dom. Dat is Köln.",
			"Mein Dealer hat jetzt Bonuskarten. Also, mein Bäcker.", "Schön hier. Sagt keiner, stimmt aber.", "Wat willste machen, et kütt wie et kütt."],
}
const FILM := ["Dat stell ich ins Netz!", "Wartet, ich film dat!", "Handy raus, dat glaubt mir sonst keiner.", "Macht weiter, ich hab euch drauf!"]
const NAMES := {"m": "Passant", "f": "Passantin"}

## Gegensprechanlage: [wer, was]
const DOORS := [
	["Gegensprechanlage", "Ja? … Ne, wir kaufen nix."],
	["Gegensprechanlage", "Bist du die Pizza? Dann komm ich runter. Nicht? Dann nicht."],
	["Gegensprechanlage", "Dritter Stock, Aufzug kaputt, seit 1987."],
	["Gegensprechanlage", "Schon wieder! Ich weiß genau, dass ihr dat seid!"],
	["Gegensprechanlage", "Paket? Leg et bei der Frau von unten ab. Die nimmt alles."],
	["Gegensprechanlage", "Hier wohnt kein Schmitz. Hier wohnen vier Schmitz."],
	["Gegensprechanlage", "Klingeln is erst ab neun erlaubt. Hausordnung, Paragraf eins."],
	["Gegensprechanlage", "…", ],
]
const DOORS_NIGHT := [
	["Gegensprechanlage", "Weißt du, wie spät dat is?! Ich ruf die Polizei!"],
	["Gegensprechanlage", "Wenn du nochmal klingelst, komm ich runter. Und ich bin groß."],
	["Gegensprechanlage", "Schatz, hast du wieder den Schlüssel vergessen? … Du bist nicht Schatz."],
]
const DOOR_ORDER := ["Gegensprechanlage", "Pssst. Du bist doch die Person mit dem… Zeug. Ich schreib dir gleich."]

const TAXI := ["Wohin? Hauptsache nicht über den Ring.", "Anschnallen. Ich fahr wie ich red: schnell und ohne Punkt.", "Ich hatte heute schon einen, der wollte nach Düsseldorf. Den hab ich rausgelassen."]
const KOELSCH := ["Wohl bekomm's.", "Dat zischt.", "Eins geht immer.", "Kleine Gläser, damit et frisch bleibt."]
const DRUNK := "Das war eins zu viel."

## Radio: Sender (Nummer wie `RADIO_STATIONS`) -> wer spricht, dazu Texte ohne Bedingung und nach Lage.
const RADIO := {
	0: {"who": "Radio Rheinblick", "any": [
		"Hier ist Radio Rheinblick mit Jule am Regler. Fenster runter, Lautstärke rauf, und immer schön Abstand zum Dom halten.",
		"Radio Rheinblick! Wer jetzt noch im Büro sitzt, macht was falsch. Oder kriegt Geld dafür.",
		"Grüße gehen raus an alle, die am Chlodwigplatz im Kreis fahren. Die dritte Ausfahrt, Leute. Die dritte.",
		"Ihr hört Rheinblick. Unser Wettermann hat gekündigt, wir gucken jetzt einfach aus dem Fenster.",
		"Wunschlied von Trude aus der Südstadt: „Irgendwas ohne Text, Hauptsache laut.“ Bitte sehr."]},
	1: {"who": "Stadtfunk Nachrichten", "any": [
		"Stadtfunk, die Nachrichten. Die Sanierung des Tunnels wird später fertig als die Verspätung der Sanierung.",
		"Stadtfunk. Auf den Ringen Stau, auf der Bonner Straße Stau, auf dem Wasser: ein Schiff.",
		"Aus dem Rathaus: Ein Ausschuss hat beschlossen, einen Ausschuss einzusetzen. Es gab Schnittchen.",
		"Die Polizei bittet um Hinweise zu einem verschwundenen Lastenrad. Es ist gelb und hört auf den Namen Heinz."]},
	2: {"who": "Kammerklang", "any": [
		"Kammerklang. Sie hörten ein Stück in Moll. Sie hören jetzt eins in Moll.",
		"Bleiben Sie bei uns. Der nächste Satz ist langsam und dauert so lange wie ein Parkvorgang am Eigelstein.",
		"Kammerklang, für alle, die im Auto lieber leise fluchen."]},
}
const RADIO_CASE := {
	"wanted": {
		0: "Eilmeldung: In der Südstadt ist die Hölle los. Wenn ihr Blaulicht seht: winken und weiterfahren. Es sei denn, ihr seid gemeint.",
		1: "Stadtfunk Eilmeldung: Die Polizei sucht in der Südstadt nach einer flüchtigen Person. Beschreibung: „{was}“.",
		2: "Wir unterbrechen ungern. Draußen sind Sirenen. Sie sind nicht im Programm.",
	},
	"rain": {
		0: "Es regnet, Leute! Rheinblick empfiehlt: Dach zu, Kneipe auf.",
		1: "Das Wetter: Regen. Danach Regen. Am Wochenende Abwechslung durch Schauer.",
	},
	"night": {
		0: "Rheinblick bei Nacht. Für alle, die noch fahren, noch feiern oder schon wieder arbeiten.",
		2: "Kammerklang in der Nacht. Atmen Sie. Schalten Sie. In dieser Reihenfolge.",
	},
	"crash": {1: "Verkehrsmeldung: Unfall in der Südstadt. Der Verursacher soll „kurz aufs Radio geguckt“ haben."},
	"famous": {0: "Man munkelt, in der Südstadt gibt es ein neues Gesicht mit sehr gutem… Gemüse. Mehr sag ich nicht."},
}

## Wer im Hof der Wohnung steht.
const NEIGHBOUR := [
	"Morjen. Du bist der Neue von oben, oder?",
	"Machst du nachts das Tor leise zu? Danke.",
	"Die Tonne ist schon wieder voll. Ich sag's nur.",
	"Schön hier, ne? Wenn man die Augen zumacht.",
	"Paket für dich? Hab ich nicht. Ehrlich nicht.",
	"Bisschen Luft schnappen. Drinnen wird man bekloppt.",
]
