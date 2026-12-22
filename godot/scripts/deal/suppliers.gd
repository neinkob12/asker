class_name Suppliers
extends RefCounted
## Lieferanten (Auftrag 56): Daten und Regeln ohne Oberfläche. Der Zustand liegt in `GameState.suppliers` (Kennung -> Dictionary):
##   met (kennt dich), hint (0 nichts gehört, 1 Gerücht), trust (0 bis 10), spent (Umsatz seit dem letzten Punkt), day (Tag des
##   Bestands), sold (Sorte -> heute verkauft), disc (heute ausgehandelt), tries (Versuche heute), debt (Kommission), due (Frist).
## Hein kennt man von Anfang an. Alle Namen sind erfunden.
##
##   goods  Sorte -> [Preisfaktor auf den Einkaufspreis, Vertrauen ab, Bestand am Tag (g)]
##   min    Mindestmenge je Geschäft (g)     phone  Vertrauen, ab dem man übers Handy bestellen kann     hours  wann er da steht
##   rep    Ruf, ab dem er mit Fremden redet (mit Gerücht reicht `rep_hint`)     risk  Chance, dass die Ablage bewacht ist
##   cheat  Chance, dass die Tüte leichter ist     credit  Höchstbetrag auf Kommission     step  Schrittweite der Mengen (g)

const DEFS := {
	"hein": {
		"name": "Hein", "role": "Büdchen am Chlodwigplatz", "place": "am Büdchen", "x": -6.5, "z": 4.0, "seed": 31337, "yaw": 180.0,
		"goods": {"Veedelsmische": [1.0, 0, 110], "Gras": [1.0, 0, 170], "Platanenharz": [1.02, 1, 70], "Hopfengold": [1.03, 3, 80], "Domspitze": [1.05, 5, 60]},
		"min": 5, "step": 5, "phone": 2, "hours": [0.0, 24.0], "rep": 0, "rep_hint": 0, "risk": 0.05, "cheat": 0.0, "credit": 0.0, "mood": 0.1,
		"hello": ["Na, was brauchst du? Nur Schwarzgeld, du weißt ja.", "Tach. Frisch rein, schau's dir an.", "Du schon wieder. Kaffee oder Ware?"],
		"about": "Der Erste, den man kennt. Von allem etwas, nichts davon billig.",
	},
	"mirella": {
		"name": "Mirella", "role": "Severinstraße, Hauseingang", "place": "in der Severinstraße, Höhe Severinskirche", "x": -58.3, "z": -229.8, "seed": 4471, "yaw": 80.0,
		"goods": {"Hopfengold": [0.92, 0, 160], "Gras": [0.97, 0, 150], "Rosenmontag": [1.02, 6, 40], "Rheinnebel": [1.0, 4, 60]},
		"min": 15, "step": 5, "phone": 1, "hours": [15.0, 4.0], "rep": 14, "rep_hint": 4, "risk": 0.08, "cheat": 0.0, "credit": 0.0, "mood": 0.15,
		"hello": ["Schätzelein, was darf's sein?", "Komm rein ins Warme. Also, in den Hauseingang.", "Für dich hab ich was zurückgelegt."],
		"about": "Kennt jede Kneipe im Veedel. Stark bei allem, was zum Feiern passt. Nur nachmittags bis nachts.",
	},
	"pfoertner": {
		"name": "Der Pförtner", "role": "Ulrepforte, Sachsenring", "place": "an der Ulrepforte", "x": -317.5, "z": -135.8, "seed": 9042, "yaw": 30.0,
		"goods": {"Veedelsmische": [0.78, 0, 500], "Gras": [0.84, 0, 420], "Platanenharz": [0.86, 2, 260]},
		"min": 50, "step": 25, "phone": 1, "hours": [20.0, 6.0], "rep": 18, "rep_hint": 8, "risk": 0.12, "cheat": 0.3, "credit": 0.0, "mood": -0.1,
		"hello": ["Losung? Egal. Wie viel?", "Unter fünfzig fang ich nicht an.", "Leise. Hier hört die Mauer mit."],
		"about": "Masse, billig. Wiegt nicht immer ehrlich nach: Mit Vertrauen wird es besser. Nur nachts.",
	},
	"linden": {
		"name": "Frau Linden", "role": "Volksgarten", "place": "am Volksgarten", "x": -519.2, "z": 126.2, "seed": 2207, "yaw": 210.0,
		"goods": {"Platanenharz": [0.88, 0, 120], "Nachtschicht": [0.94, 0, 90], "Domspitze": [0.95, 2, 90], "Rosenmontag": [1.0, 5, 35]},
		"min": 10, "step": 5, "phone": 2, "hours": [9.0, 21.0], "rep": 24, "rep_hint": 12, "risk": 0.03, "cheat": 0.0, "credit": 0.0, "mood": 0.0,
		"hello": ["Setzen Sie sich ruhig. Was brauchen Sie denn?", "Schönes Wetter, oder? Ich habe nicht viel, aber Gutes.", "Bitte nicht so laut, die Enten schlafen."],
		"about": "Kleine Mengen, hohe Güte, tadellose Manieren. Drängeln beim Preis mag sie nicht. Nur bei Tageslicht.",
	},
	"kranich": {
		"name": "Kranich", "role": "Rheinauhafen", "place": "im Rheinauhafen, Agrippinawerft", "x": 595.7, "z": 40.5, "seed": 6630, "yaw": 290.0,
		"goods": {"Domspitze": [0.84, 0, 400], "Rheinnebel": [0.84, 0, 350], "Nachtschicht": [0.88, 3, 250], "Rosenmontag": [0.9, 6, 150]},
		"min": 40, "step": 10, "phone": 1, "hours": [18.0, 5.0], "rep": 34, "rep_hint": 20, "risk": 0.16, "cheat": 0.0, "credit": 0.0, "mood": -0.05,
		"hello": ["Kam gestern übers Wasser. Schau.", "Du bist also der, von dem man redet.", "Schnell. Das Boot legt gleich ab."],
		"about": "Gutes in Mengen, frisch vom Schiff. Der Hafen wird beobachtet: Seine Ablagen sind öfter bewacht.",
	},
	"bo": {
		"name": "Onkel Bo", "role": "Mainzer Straße, Garage", "place": "in der Mainzer Straße", "x": 325.4, "z": 164.9, "seed": 1189, "yaw": 250.0,
		"goods": {"Gras": [0.8, 0, 600], "Hopfengold": [0.82, 0, 400], "Domspitze": [0.86, 2, 300], "Rheinnebel": [0.9, 4, 200]},
		"min": 60, "step": 20, "phone": 2, "hours": [10.0, 23.0], "rep": 45, "rep_hint": 30, "risk": 0.08, "cheat": 0.0, "credit": 1500.0, "mood": 0.0,
		"hello": ["Setz dich auf den Reifen. Geschäft ist Geschäft.", "Ich geb dir Ware, du gibst mir Geld. Irgendwann. Bald.", "Na, Geschäftsmensch?"],
		"about": "Gibt Ware auf Kommission: jetzt mitnehmen, in zwei Tagen zahlen. Wer zu spät zahlt, zahlt mehr.",
	},
}

## Was Kunden, Aufträge und Zufälle über ihn erzählen (Gerücht).
const HINTS := {
	"mirella": ["In der Severinstraße, Höhe Severinskirche, steht abends eine Mirella im Hauseingang. Frag nett.", "Kennst du Mirella? Severinstraße. Die hat das Zeug für die guten Abende."],
	"pfoertner": ["Nachts steht an der Ulrepforte einer, den alle nur den Pförtner nennen. Billig, aber wieg nach.", "Wenn du viel brauchst: Ulrepforte, nach acht. Frag nach dem Pförtner."],
	"linden": ["Am Volksgarten sitzt tagsüber eine ältere Dame. Frau Linden. Du würdest nie drauf kommen.", "Die Künstler kaufen alle bei Frau Linden am Volksgarten."],
	"kranich": ["Im Rheinauhafen, an der Agrippinawerft, kommt abends was übers Wasser. Er heißt Kranich.", "Die Leute in den Glasbüros reden von einem Kranich am Hafen."],
	"bo": ["In der Mainzer Straße hat Onkel Bo eine Garage. Der gibt sogar auf Pump.", "Onkel Bo, Mainzer Straße. Aber zahl pünktlich, hörst du?"],
}


const WOMEN := ["mirella", "linden"]

static var _seeds := {}


## Seed des Aussehens (Auftrag 56, Strang hud): Hein behält seine Weste, die anderen sehen aus wie eigene Leute und passen zum Namen.
static func look_seed(id: String) -> int:
	if id == "hein":
		return int(def(id)["seed"])
	if not _seeds.has(id):
		_seeds[id] = Clients.find_look(int(def(id)["seed"]), "civil", "f" if WOMEN.has(id) else "m")
	return int(_seeds[id])


static func ids() -> Array:
	return DEFS.keys()


static func def(id: String) -> Dictionary:
	return DEFS[id]


## Zustand eines Lieferanten; legt ihn an und stellt den Bestand auf heute.
static func state(id: String) -> Dictionary:
	if not GameState.suppliers.has(id):
		GameState.suppliers[id] = {"met": id == "hein", "hint": 0, "trust": 0, "spent": 0.0, "day": GameState.day, "sold": {}, "disc": 0.0,
			"tries": 0, "debt": 0.0, "due": 0.0, "stock_trust": 0}
	var s: Dictionary = GameState.suppliers[id]
	if int(s["day"]) != GameState.day:
		s["day"] = GameState.day
		s["sold"] = {}
		s["disc"] = 0.0
		s["tries"] = 0
		s["stock_trust"] = int(s["trust"])      # der Bestand wächst erst am nächsten Tag mit dem Vertrauen
	return s


static func is_met(id: String) -> bool:
	return bool(state(id)["met"])


static func met_ids() -> Array:
	var out: Array = []
	for id in DEFS:
		if is_met(String(id)):
			out.append(id)
	return out


static func trust(id: String) -> int:
	return int(state(id)["trust"])


## Ist er gerade da? (Hein immer.)
static func is_there(id: String, h := -1.0) -> bool:
	var hour := GameState.hour if h < 0.0 else h
	var span: Array = def(id)["hours"]
	var a := float(span[0])
	var b := float(span[1])
	return (hour >= a and hour < b) if a <= b else (hour >= a or hour < b)


static func hours_text(id: String) -> String:
	var span: Array = def(id)["hours"]
	if float(span[1]) - float(span[0]) >= 23.9:
		return "immer da"
	return "%d bis %d Uhr" % [int(span[0]), int(span[1])]


## Redet er schon mit dir?
static func will_talk(id: String) -> bool:
	if is_met(id):
		return true
	var need := float(def(id)["rep_hint"]) if int(state(id)["hint"]) > 0 else float(def(id)["rep"])
	return GameState.reputation >= need


static func meet(id: String) -> void:
	state(id)["met"] = true
	state(id)["hint"] = 1
	Events.send("supplier_met", {"supplier": id})


## Lieferanten, von denen man noch nichts gehört hat und deren Ruf-Schwelle in Reichweite liegt.
static func unheard() -> Array:
	var out: Array = []
	for id in DEFS:
		if not is_met(String(id)) and int(state(String(id))["hint"]) == 0 and GameState.reputation >= float(def(String(id))["rep_hint"]) - 3.0:
			out.append(id)
	return out


## Sorten, die man bisher irgendwo kaufen kann (oder dabeihat): danach fragen die Kunden.
static func known_sorts() -> Array:
	var out: Array = []
	for s in Sorts.ALL:
		var known := GameState.grams_of(String(s)) > 0
		for id in met_ids():
			var g: Dictionary = def(String(id))["goods"]
			if g.has(s) and trust(String(id)) >= int(g[s][1]):
				known = true
		if known:
			out.append(s)
	return out


# --- Angebot ---

static func _roll(id: String, what: String) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = hash("lieferant:%d:%s:%s:%d" % [GameState.world_seed, id, what, GameState.day])
	return r.randf()


## Alles, was er führt: [{sort, price, left, locked (Vertrauen, das noch fehlt; 0 = frei), trend (−1 billig, 0, 1 teuer)}].
static func offers(id: String) -> Array:
	var st := state(id)
	var out: Array = []
	var goods: Dictionary = def(id)["goods"]
	for s in goods:
		var e: Array = goods[s]
		var swing := (_roll(id, "preis:" + String(s)) * 2.0 - 1.0) * DealBalance.SUPPLIER_SWING
		var p := float(Sorts.get_def(String(s))["buy"]) * float(e[0]) * (1.0 + swing) * (1.0 - DealBalance.SUPPLIER_TRUST_PRICE * float(st["trust"]))
		var amount := float(e[2]) * lerpf(0.6, 1.3, _roll(id, "menge:" + String(s))) * (1.0 + 0.06 * float(st.get("stock_trust", 0)))
		var step := int(def(id)["step"])
		var left := maxi(int(snappedf(amount, float(step))) - int((st["sold"] as Dictionary).get(s, 0)), 0)
		out.append({"sort": String(s), "price": maxf(snapped(p, 0.1), 0.5), "left": left, "locked": maxi(int(e[1]) - int(st["trust"]), 0),
			"trend": -1 if swing < -0.05 else (1 if swing > 0.05 else 0)})
	return out


static func offer_of(id: String, sort: String) -> Dictionary:
	for o in offers(id):
		if String(o["sort"]) == sort:
			return o
	return {}


static func tier(grams: int) -> float:
	var d := 0.0
	for t in DealBalance.SUPPLIER_TIERS:
		if grams >= int(t[0]):
			d = float(t[1])
	return d


## Ab wie viel Gramm gibt es den nächsten Rabatt? (0 = schon der größte)
static func next_tier(grams: int) -> int:
	for t in DealBalance.SUPPLIER_TIERS:
		if grams < int(t[0]):
			return int(t[0])
	return 0


## Rechnung für einen Korb (Sorte -> Gramm): {grams, sum, discount, total}.
static func bill(id: String, cart: Dictionary, fee := 0.0) -> Dictionary:
	var grams := 0
	var sum := 0.0
	for s in cart:
		var g := int(cart[s])
		if g <= 0:
			continue
		var o := offer_of(id, String(s))
		if o.is_empty():
			continue
		grams += g
		sum += g * float(o["price"])
	var d := 1.0 - (1.0 - tier(grams)) * (1.0 - float(state(id)["disc"]))
	return {"grams": grams, "sum": sum, "discount": d, "total": roundf(sum * (1.0 - d) * (1.0 + fee))}


## Prüft einen Korb; leer = in Ordnung, sonst der Satz dazu. `credit` = auf Kommission.
static func problem(id: String, cart: Dictionary, credit := false, fee := 0.0) -> String:
	var b := bill(id, cart, fee)
	if int(b["grams"]) <= 0:
		return "Nichts gewählt."
	if int(b["grams"]) < int(def(id)["min"]):
		return "%s verkauft erst ab %d g." % [def(id)["name"], int(def(id)["min"])]
	for s in cart:
		var o := offer_of(id, String(s))
		if int(cart[s]) > 0 and (o.is_empty() or int(o["locked"]) > 0):
			return "%s gibt es für dich noch nicht." % s
		if int(cart[s]) > int(o.get("left", 0)):
			return "So viel %s ist heute nicht da." % s
	if credit:
		var limit := credit_limit(id)
		if limit <= 0.0:
			return "Auf Kommission gibt es noch nichts."
		if float(state(id)["debt"]) > 0.0:
			return "Erst die alte Rechnung, dann neue Ware."
		if float(b["total"]) > limit:
			return "Auf Kommission höchstens %s." % Glass.euro(limit)
	elif GameState.dirty < float(b["total"]):
		return "Nicht genug Schwarzgeld."
	return ""


static func credit_limit(id: String) -> float:
	return float(def(id)["credit"]) * clampf(0.4 + 0.12 * float(trust(id)), 0.0, 1.0) if float(def(id)["credit"]) > 0.0 else 0.0


## Kauft den Korb und zahlt ihn. Gibt {ok, reason, goods (Sorte -> wirklich geliefert), total, short} zurück. Die Ware legt der Aufrufer ab
## (`take` = gleich einstecken).
static func buy(id: String, cart: Dictionary, take := true, credit := false, fee := 0.0) -> Dictionary:
	var why := problem(id, cart, credit, fee)
	if why != "":
		return {"ok": false, "reason": why}
	var st := state(id)
	var b := bill(id, cart, fee)
	var total := float(b["total"])
	if credit:
		st["debt"] = float(st["debt"]) + total * 1.08
		st["due"] = GameState.abs_hour() + 48.0
	else:
		GameState.add_dirty(-total, false)
	var goods := {}
	var missing := 0
	# Der Pförtner wiegt manchmal zu leicht: mit Vertrauen seltener
	var cheat := float(def(id)["cheat"]) * clampf(1.0 - 0.12 * float(st["trust"]), 0.0, 1.0)
	var light := cheat > 0.0 and _roll(id, "waage:%d" % int(st.get("deals", 0))) < cheat
	for s in cart:
		var g := int(cart[s])
		if g <= 0:
			continue
		(st["sold"] as Dictionary)[s] = int((st["sold"] as Dictionary).get(s, 0)) + g
		var real := g
		if light:
			real = maxi(int(g * 0.88), 1)
			missing += g - real
		goods[s] = real
		if take:
			GameState.add_grams(String(s), real)
	st["deals"] = int(st.get("deals", 0)) + 1
	_earn_trust(st, total)
	Events.send("goods_bought", {"supplier": id, "grams": int(b["grams"]), "total": total})
	return {"ok": true, "reason": "", "goods": goods, "total": total, "short": missing}


static func _earn_trust(st: Dictionary, euros: float) -> void:
	st["spent"] = float(st["spent"]) + euros
	while float(st["spent"]) >= DealBalance.SUPPLIER_TRUST_EURO * (1.0 + 0.25 * float(st["trust"])) and int(st["trust"]) < DealBalance.SUPPLIER_TRUST_MAX:
		st["spent"] = float(st["spent"]) - DealBalance.SUPPLIER_TRUST_EURO * (1.0 + 0.25 * float(st["trust"]))
		st["trust"] = int(st["trust"]) + 1


static func pay_debt(id: String) -> bool:
	var st := state(id)
	var d := float(st["debt"])
	if d <= 0.0 or GameState.dirty < d:
		return false
	GameState.add_dirty(-d)
	if GameState.abs_hour() <= float(st["due"]):
		st["trust"] = mini(int(st["trust"]) + 1, DealBalance.SUPPLIER_TRUST_MAX)
	st["debt"] = 0.0
	return true


# --- Feilschen ---

static func can_haggle(id: String) -> bool:
	return int(state(id)["tries"]) < DealBalance.HAGGLE_TRIES


## Bittet um `pct` Nachlass (0,05 = 5 %) auf alles für heute. Gibt {ok, line, disc} zurück. Wer zu viel will, vergeigt es für den Tag.
static func haggle(id: String, pct: float) -> Dictionary:
	var st := state(id)
	if not can_haggle(id):
		return {"ok": false, "line": "Für heute ist Schluss mit Feilschen.", "disc": float(st["disc"])}
	st["tries"] = int(st["tries"]) + 1
	var floor_pct := lerpf(float(DealBalance.HAGGLE_FLOOR[0]), float(DealBalance.HAGGLE_FLOOR[1]), _roll(id, "feilschen"))
	floor_pct += DealBalance.HAGGLE_FLOOR_TRUST * float(st["trust"]) + float(def(id)["mood"]) * 0.1
	if pct <= float(st["disc"]) + 0.001:
		return {"ok": true, "line": "Den Preis hast du doch schon.", "disc": float(st["disc"])}
	if pct <= floor_pct + 0.0001:
		st["disc"] = pct
		return {"ok": true, "line": "Na gut. %d Prozent, weil du es bist." % int(roundf(pct * 100.0)), "disc": pct}
	if pct > floor_pct * 2.2 + 0.02:
		st["tries"] = DealBalance.HAGGLE_TRIES
		return {"ok": false, "line": "Willst du mich beleidigen? Für heute reicht's.", "disc": float(st["disc"])}
	# nah dran: er sagt, wohin die Reise geht
	if can_haggle(id):
		return {"ok": false, "line": "Zu viel. %s" % ("Aber so weit weg bist du nicht." if pct < floor_pct * 1.5 else "Bleib mal auf dem Teppich."), "disc": float(st["disc"])}
	return {"ok": false, "line": "Nein. Und jetzt hör auf zu fragen.", "disc": float(st["disc"])}


static func hello(id: String) -> String:
	var pool: Array = def(id)["hello"]
	return String(pool[posmod(hash("%s:%d:%d" % [id, GameState.day, int(state(id).get("deals", 0))]), pool.size())])
