class_name Clients
extends RefCounted
## Kundentypen (Auftrag 56): Charakter als Zahlen und Sätze. Jede Kundenfigur (Kennung) hat fest einen Typ.
##   margin    Schmerzgrenze über der eigenen Vorstellung     patience  Runden, die er mitmacht     mood  Grundlaune (±)
##   amount    Menge an der Ecke (g)     stretch  höchstens so viel mal seiner Menge, wenn der Preis stimmt
##   likes     Beliebtheit je Sorte (1 = normal; unter 0,5 nimmt er sie nicht)     phase  Gewicht je Tageszeit
##   late      wie übel er Unpünktlichkeit nimmt (Faktor)     corners  Ecken, an die er bestellt

const TYPES := {
	"studi": {
		"name": "Studi", "margin": 1.10, "patience": [2, 4], "mood": 0.02, "amount": [1, 3], "stretch": 2.0, "late": 0.6,
		"phase": {"day": 1.2, "evening": 1.1, "night": 0.8}, "corners": ["ubierring", "merowinger", "severin", "alteburger"],
		"likes": {"Veedelsmische": 1.05, "Gras": 1.1, "Platanenharz": 1.0, "Hopfengold": 0.95, "Domspitze": 0.85, "Rheinnebel": 0.7, "Nachtschicht": 0.65, "Rosenmontag": 0.55},
		"about": "Rechnet jeden Euro zweimal, hat aber Zeit zum Reden.",
	},
	"dauergast": {
		"name": "Dauergast", "margin": 1.12, "patience": [2, 3], "mood": 0.05, "amount": [3, 5], "stretch": 2.5, "late": 0.8,
		"phase": {"day": 1.0, "evening": 1.2, "night": 1.0}, "corners": ["chlodwig", "merowinger", "volksgarten", "ulrepforte"],
		"likes": {"Veedelsmische": 0.8, "Gras": 1.05, "Platanenharz": 1.2, "Hopfengold": 0.9, "Domspitze": 1.15, "Rheinnebel": 1.05, "Nachtschicht": 0.9, "Rosenmontag": 0.85},
		"about": "Kommt wieder, wenn der Preis fair war. Kennt die Preise.",
	},
	"feier": {
		"name": "Feierbiest", "margin": 1.30, "patience": [1, 2], "mood": 0.1, "amount": [2, 4], "stretch": 2.0, "late": 1.3,
		"phase": {"day": 0.3, "evening": 1.1, "night": 1.7}, "corners": ["chlodwig", "ubierring", "severin", "rheinau"],
		"likes": {"Veedelsmische": 0.6, "Gras": 0.9, "Platanenharz": 0.7, "Hopfengold": 1.25, "Domspitze": 1.0, "Rheinnebel": 1.0, "Nachtschicht": 0.9, "Rosenmontag": 1.15},
		"about": "Hat es eilig und zahlt dafür. Lange verhandeln geht nicht.",
	},
	"anzug": {
		"name": "Anzugträger", "margin": 1.34, "patience": [1, 2], "mood": -0.03, "amount": [1, 3], "stretch": 2.0, "late": 1.6,
		"phase": {"day": 0.9, "evening": 1.2, "night": 0.5}, "corners": ["rheinau", "ubierring", "alteburger"],
		"likes": {"Veedelsmische": 0.3, "Gras": 0.75, "Platanenharz": 0.8, "Hopfengold": 0.9, "Domspitze": 1.0, "Rheinnebel": 1.2, "Nachtschicht": 1.2, "Rosenmontag": 1.25},
		"about": "Will Gutes und keine Umstände. Beim Preis großzügig, bei der Uhrzeit nicht.",
	},
	"kunst": {
		"name": "Künstlerseele", "margin": 1.20, "patience": [3, 4], "mood": 0.06, "amount": [1, 4], "stretch": 2.0, "late": 0.4,
		"phase": {"day": 0.7, "evening": 1.1, "night": 1.2}, "corners": ["volksgarten", "ulrepforte", "severin", "merowinger"],
		"likes": {"Veedelsmische": 0.7, "Gras": 0.95, "Platanenharz": 1.15, "Hopfengold": 0.9, "Domspitze": 0.95, "Rheinnebel": 1.0, "Nachtschicht": 1.25, "Rosenmontag": 1.0},
		"about": "Redet gern. Eine Probe wirkt hier Wunder.",
	},
	"urgestein": {
		"name": "Südstadt-Urgestein", "margin": 1.08, "patience": [1, 3], "mood": 0.0, "amount": [2, 4], "stretch": 1.6, "late": 1.2,
		"phase": {"day": 1.4, "evening": 1.0, "night": 0.4}, "corners": ["severin", "chlodwig", "alteburger", "volksgarten"],
		"likes": {"Veedelsmische": 0.55, "Gras": 1.15, "Platanenharz": 1.05, "Hopfengold": 1.0, "Domspitze": 1.25, "Rheinnebel": 0.8, "Nachtschicht": 0.75, "Rosenmontag": 0.8},
		"about": "Weiß, was es früher gekostet hat, und sagt es auch.",
	},
	"haendler": {
		"name": "Weiterverkäufer", "margin": 1.05, "patience": [3, 5], "mood": -0.05, "amount": [4, 5], "stretch": 4.0, "late": 1.0,
		"phase": {"day": 0.8, "evening": 1.0, "night": 1.1}, "corners": ["ulrepforte", "alteburger", "merowinger", "rheinau"],
		"likes": {"Veedelsmische": 1.15, "Gras": 1.05, "Platanenharz": 1.0, "Hopfengold": 1.05, "Domspitze": 1.0, "Rheinnebel": 1.0, "Nachtschicht": 1.0, "Rosenmontag": 0.9},
		"about": "Nimmt viel, zahlt wenig. Nur die Menge macht hier das Geld.",
	},
}

## Typ je Kundenkennung (0 bis 23) und Name dazu. Die ersten 16 gab es schon.
const PEOPLE := [
	["Jonas", "studi"], ["Mehmet", "dauergast"], ["Lea", "studi"], ["Dario", "feier"], ["Sven", "urgestein"], ["Aylin", "kunst"],
	["Tobi", "dauergast"], ["Nico", "feier"], ["Ranya", "anzug"], ["Kevin", "haendler"], ["Jule", "studi"], ["Emre", "dauergast"],
	["Pascal", "anzug"], ["Mara", "kunst"], ["Luca", "feier"], ["Henrik", "urgestein"], ["Sandra", "urgestein"], ["Boris", "haendler"],
	["Wiebke", "kunst"], ["Yunus", "studi"], ["Carlo", "feier"], ["Friederike", "anzug"], ["Ingo", "dauergast"], ["Selma", "haendler"],
]

## Sätze je Anlass. "*" gilt für alle, dazu kommen die Sätze des Typs. Platzhalter: {g} Gramm, {sorte}, {preis} je Gramm, {max}.
const LINES := {
	"hello_warm": {"*": ["Na, Chef.", "Da ist ja der Mensch meines Vertrauens.", "Schön, dass du da bist."], "urgestein": ["Ah, dich kenn ich. Tach."], "feier": ["Eeey, du schon wieder! Perfekt."], "studi": ["Hey, du rettest meine Woche."]},
	"hello": {"*": ["Hey.", "Tach.", "Na?", "Hi, du bist das, oder?"], "anzug": ["Guten Abend. Kurz und schmerzlos, bitte.", "Hallo. Ich hab fünf Minuten."], "urgestein": ["Tach zusammen.", "Na, Jung oder Mädel, ejal, komm her."], "feier": ["Yo! Gut, dass du da bist.", "Schnell, die anderen warten."], "kunst": ["Oh, hallo. Du siehst aus, als könntest du helfen."], "haendler": ["Reden wir übers Geschäft.", "Du verkaufst, ich kauf. Wie viel hast du?"]},
	"hello_cold": {"*": ["Ach, du …", "Du schon wieder. Diesmal fair, ja?"]},
	"ask": {"*": ["{g} g {sorte}, ich dachte an {preis} € je Gramm.", "Hast du {sorte}? {g} g, für {preis} € das Gramm?", "Ich such {g} g {sorte}. {preis} € das Gramm zahl ich."], "studi": ["{g} g {sorte}? Mehr als {preis} € je Gramm hab ich eigentlich nicht."], "haendler": ["{g} g {sorte} zu {preis} € das Gramm. Bei mehr reden wir anders."], "anzug": ["{g} g {sorte}. {preis} € das Gramm, einverstanden?"], "urgestein": ["{g} g {sorte}. {preis} € das Gramm, das ist ein ehrlicher Preis."]},
	"ask_other": {"*": ["Eigentlich wollte ich {wunsch}. Na gut, {sorte}? {g} g für {preis} € je Gramm.", "Kein {wunsch}? Hm. Dann {g} g {sorte}, aber nur für {preis} € das Gramm."]},
	"ask_less": {"*": ["Ich hätte mehr genommen, aber gib mir, was du hast: {g} g {sorte}. Ich dachte an {preis} € das Gramm."]},
	"ask_bulk": {"*": ["{g} g? Dann aber für {preis} € das Gramm.", "Für {g} g geh ich mit, wenn du auf {preis} € das Gramm runtergehst."]},
	"too_many": {"*": ["So viel brauch ich nicht. Mehr als {max} g nehm ich nicht.", "{max} g, dann ist Schluss."]},
	"dislike": {"*": ["{sorte}? Nee, das ist nichts für mich.", "Lass mal, {sorte} nehm ich nicht."], "anzug": ["{sorte}? Ich bitte dich."]},
	"counter": {"*": ["Hmm. {preis} € das Gramm, dann haben wir's.", "Uff. Sagen wir {preis} € das Gramm?", "Das tut weh. {preis} € das Gramm kann ich machen."], "studi": ["Puh, das ist mein Mensaessen. {preis} € das Gramm?", "Ich krieg nächste Woche erst Geld. {preis} € das Gramm?"], "haendler": ["Ich muss auch noch was dran verdienen. {preis} € das Gramm."], "anzug": ["Von mir aus. {preis} € das Gramm, aber dann Schluss."], "kunst": ["Du verhandelst wie meine Galeristin. {preis} € das Gramm?"], "feier": ["Ey komm, {preis} € das Gramm und wir sind durch!"], "urgestein": ["Früher gab es dafür die doppelte Menge. {preis} € das Gramm."]},
	"counter_far": {"*": ["Nie im Leben. {preis} € das Gramm, und das ist schon nett.", "Da bin ich ganz woanders. {preis} € das Gramm.", "Träum weiter. {preis} € das Gramm."], "anzug": ["Das ist nicht Ihr Ernst. {preis} € das Gramm."], "urgestein": ["Jung, willst du mich verkohlen? {preis} € das Gramm."], "feier": ["Wie bitte? {preis} € das Gramm, sonst bin ich weg."]},
	"last_word": {"*": ["Letztes Wort: {preis} € das Gramm.", "{preis} € das Gramm. Mehr ist nicht drin, wirklich."]},
	"deal": {"*": ["Passt. Danke dir.", "Abgemacht.", "Alles klar, gib her."], "feier": ["Läuft! Du bist die Rettung."], "anzug": ["Einverstanden. Wir haben uns nie gesehen."], "urgestein": ["So macht man Geschäfte. Bis die Tage."], "kunst": ["Schön. Das wird ein guter Abend."], "haendler": ["Gut. Wenn das Zeug läuft, komm ich wieder."]},
	"deal_dear": {"*": ["Na gut. Ist teuer, aber okay.", "Du machst mich arm. Hier.", "Meinetwegen. Aber das merk ich mir."]},
	"refuse_price": {"*": ["So viel? Vergiss es.", "Nee, das ist mir zu teuer. Tschüss.", "Dafür krieg ich woanders das Doppelte."], "anzug": ["Danke, nein. Auf Wiedersehen."], "urgestein": ["Dat is doch Wucher. Tschö."]},
	"refuse_annoyed": {"*": ["Du nervst. Ich such mir jemand anderen.", "Weißt du was? Lass gut sein.", "Mir reicht's. Ich hab nicht den ganzen Tag."]},
	"sample_good": {"*": ["Oh. Oh, das ist gut.", "Okay, das überzeugt mich.", "Moment … doch, das kann was."], "kunst": ["Das riecht nach einem ganzen Album. Wunderbar."]},
	"sample_bad": {"*": ["Hm. Das soll ich kaufen?", "Naja. Ich hatte schon Besseres."]},
	"firm_yes": {"*": ["Du bleibst hart, was? Na gut, {preis} € das Gramm.", "Okay, okay. {preis} € das Gramm. Gib her."]},
	"firm_no": {"*": ["Ich auch. {preis} € das Gramm.", "Dann stehen wir halt beide hier. {preis} € das Gramm."]},
	"call_back": {"*": ["Warte! Warte. {preis} € das Gramm, okay?", "Jetzt lauf doch nicht weg. {preis} € das Gramm.", "Halt, halt. {preis} € das Gramm, mein letztes Wort."]},
	"let_go": {"*": ["Dann eben nicht.", "Tja. Schade.", "Geh ruhig."]},
	"check_ok": {"*": ["Prüf ruhig, ist alles echt.", "Klar, schau nach."]},
	"check_hurt": {"*": ["Im Ernst? Nach all der Zeit?", "Du traust mir nicht? Na toll."]},
	"check_fake": {"*": ["Äh … den hab ich so bekommen, ehrlich!", "Oh. Woher kommt der denn? Ich, äh, muss los."]},
	"short": {"*": ["Mist. Ich hab nur {geld} dabei. Kann ich den Rest morgen bringen?", "Warte, das war mal mehr … {geld}. Schreibst du mir den Rest an?"]},
	"ripoff": {"*": ["Danke dir! Und tschüss!", "Zeig mal her … bis dann!"]},
	"nostock": {"*": ["Hast du nichts?"]},
	"handover": {"*": ["Da bist du ja. {g} g {sorte}, wie abgemacht?", "Perfekt. {total}, richtig?"], "anzug": ["Pünktlich. Das schätze ich. {g} g {sorte}."], "feier": ["Endlich! {g} g {sorte}, ja?"]},
	"handover_late": {"*": ["Ich wollte gerade gehen. {g} g {sorte}, mach schnell.", "Das hat gedauert."]},
	"handover_new_price": {"*": ["Abgemacht ist abgemacht, dachte ich.", "Jetzt fängst du wieder an?"]},
	# Handy
	"sms_order": {"*": ["Hey, hast du {g} g {sorte}? {ort}, {zeit}. Zahl {total}.", "Brauch {g} g {sorte}, {zeit} {ort}. {total} okay?", "Bist du unterwegs? {g} g {sorte}, {ort}, {zeit}. Dachte an {total}."], "studi": ["Hii, WG-Abend :) {g} g {sorte}? {zeit}, {ort}. Wir kriegen {total} zusammen."], "anzug": ["{g} g {sorte}. {ort}, {zeit}. {total}. Bitte pünktlich."], "feier": ["DIGGA {g} g {sorte} {zeit} {ort}?? {total} sofort auf die Hand"], "kunst": ["Vernissage bei Freunden. {g} g {sorte}, {ort}, {zeit}? Ich hätte {total}."], "urgestein": ["Guten Tag. Ich hätte gern {g} g {sorte}. {ort}, {zeit}. {total}. Gruß."], "haendler": ["{g} g {sorte}. {total}. {ort}, {zeit}. Ja oder nein."]},
	"sms_ok": {"*": ["Top. {zeit}, {ort}.", "Super, ich bin da. {ort}.", "Passt! {zeit}."], "anzug": ["Notiert. {zeit}."], "feier": ["YES. {zeit}!"]},
	"sms_counter": {"*": ["Uff. {total} geht, mehr nicht.", "Hmm, sagen wir {total}?", "Bisschen viel. {total}?"]},
	"sms_no": {"*": ["Nee, dann frag ich jemand anderen.", "Zu teuer, sorry.", "Lass gut sein."]},
	"sms_sort_ok": {"*": ["{sorte}? Ja, geht auch. {total}.", "Okay, dann {sorte}. {total}."]},
	"sms_sort_no": {"*": ["{sorte}? Eher nicht. Bleibt es beim anderen?", "Nee, das mag ich nicht. Was ist mit dem anderen?"]},
	"sms_later_ok": {"*": ["Okay, dann {zeit}.", "Geht auch. {zeit}."]},
	"sms_later_no": {"*": ["Später kann ich nicht. {zeit} oder gar nicht."]},
	"sms_declined": {"*": ["Schade. Dann beim nächsten Mal.", "Okay, kein Ding."]},
	"sms_gone": {"*": ["Hat sich erledigt.", "Hab was gefunden, danke."]},
	"sms_waiting": {"*": ["Bin da. {ort}.", "Steh hier. {ort}, bis {bis}."]},
	"sms_missed": {"*": ["Ich hab ewig gewartet. Danke für nichts.", "Bin jetzt weg. So wird das nichts."], "anzug": ["Unzuverlässig. Enttäuschend."]},
	"sms_debt_paid": {"*": ["Hab dir die {total} in den Briefkasten geworfen. Danke fürs Warten!"]},
	"sms_debt_late": {"*": ["Du, das mit den {total} dauert noch …"]},
	"sms_tip": {"*": ["Übrigens: {tipp}", "Kleiner Tipp, weil du fair bist: {tipp}"]},
}


## Kennungen mit weiblichem Namen: Die Figur auf der Straße und das Porträt sollen dazu passen (Auftrag 56, Strang hud).
const WOMEN := [2, 5, 8, 10, 13, 16, 18, 21, 23]

static var _seeds := {}


## Fester Seed des Aussehens. Vom Schlüssel aus das nächste Aussehen, das zum Namen passt (ohne Sonnenbrille und Kapuze: man will das
## Gesicht lesen können).
static func look_seed(identity: int) -> int:
	if not _seeds.has(identity):
		var want := "f" if WOMEN.has(posmod(identity, PEOPLE.size())) else "m"
		_seeds[identity] = find_look(hash("kunde:%d" % identity) & 0x7fffffff, "customer", want)
	return int(_seeds[identity])


static func find_look(from: int, role: String, sex: String) -> int:
	for i in 60:
		# Die Startwerte benachbarter Kennungen liegen nebeneinander: weiter weg springen, sonst sähen Nachbarn gleich aus
		var key := (from + i * 7919) & 0x7fffffff
		var look := PersonLook.roll(key, role)
		if String(look["sex"]) == sex and not String(look["glasses"]) in ["shades", "aviator"] and String(look["hat"]) != "hood_up":
			return key
	return from


static func type_id(identity: int) -> String:
	return String(PEOPLE[posmod(identity, PEOPLE.size())][1])


static func type_of(identity: int) -> Dictionary:
	return TYPES[type_id(identity)]


static func name_of(identity: int) -> String:
	return String(PEOPLE[posmod(identity, PEOPLE.size())][0])


static func like(identity: int, sort: String) -> float:
	return float((type_of(identity)["likes"] as Dictionary).get(sort, 0.8))


## Ein Satz zum Anlass, fest aus dem Schlüssel gewählt; `vars` füllt die Platzhalter.
static func line(occasion: String, identity: int, key: int, vars := {}) -> String:
	var by: Dictionary = LINES.get(occasion, {})
	var pool: Array = []
	var own: Array = by.get(type_id(identity), [])
	# die eigenen Sätze des Typs zählen doppelt, sonst gehen sie zwischen den allgemeinen unter
	pool.append_array(own)
	pool.append_array(own)
	pool.append_array(by.get("*", []))
	if pool.is_empty():
		return ""
	var s := String(pool[posmod(hash("%s:%d:%d" % [occasion, identity, key]), pool.size())])
	return s.format(vars)


## Wunschsorte eines Besuchs: gewichtet nach Beliebtheit, bekannt müssen die Sorten sein (`known`: was es schon zu kaufen gab).
static func wish(identity: int, rng: RandomNumberGenerator, known: Array) -> String:
	var weights: Array = []
	var sum := 0.0
	for s in known:
		var w := pow(maxf(like(identity, String(s)) - 0.45, 0.0), 1.6)
		weights.append(w)
		sum += w
	if sum <= 0.0:
		return Sorts.BASE
	var r := rng.randf() * sum
	for i in known.size():
		r -= weights[i]
		if r <= 0.0:
			return String(known[i])
	return String(known[known.size() - 1])
