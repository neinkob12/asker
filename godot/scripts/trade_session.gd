class_name TradeSession
extends RefCounted
## Eine Verhandlung ohne Oberfläche (Auftrag 56: mehrere Runden, Sorten, Taktiken): Der Kunde nennt Sorte, Menge und Preisvorstellung,
## der Spieler bietet. Verdeckt hat er eine Schmerzgrenze (`limit_for`) und eine Laune (`mood`); beides liest man nur an Gesicht
## (`face()`) und Sätzen ab. Alles fest aus Kennung und Besuch (eigener Würfel `_dice`), kein Zufall von außen.
##
## Ablauf: `offer(preis, gramm)` → kind = deal | counter | refuse | nostock | short | ripoff | fake, dazu price und line.
## Taktiken: `sample()` Probe, `firm()` hart bleiben, `walk()` weggehen, `check_notes()` Scheine prüfen, `set_sort()` andere Sorte.
## Mit `remote` (Handy) wird nichts übergeben: `deal` heißt dann nur „abgemacht“.

var customer: Dictionary     # id, name, type, amount, want, sort, factor, patience, trust, margin, twist
var fair := 11.0             # Preisniveau: fairer Preis je Gramm für normales Gras, hier und jetzt
var sort := Sorts.BASE
var amount := 1              # Gramm, über die gerade geredet wird
var patience := 1
var mood := 0.55
var counter_price := -1.0
var last_offer := -1.0
var rounds := 0
var finished := false
var sold := false
var sold_price := 0.0        # Preis je Gramm des Abschlusses
var sold_total := 0.0
var sold_grams := 0
var sold_sort := ""
var line := ""
var world_pos := Vector3.ZERO
var remote := false
var ripped := false          # Abzieher: Ware weg, er rennt
var fake := false            # mit Falschgeld bezahlt
var inspected := false       # Scheine werden geprüft
var short_cash := 0.0        # so viel Geld hat er wirklich dabei (nur bei „kein Geld dabei“)
var debt := 0.0              # beim Anschreiben offen geblieben
var order: Dictionary = {}   # Bestellung vom Handy: Übergabe zum abgemachten Preis
var _shift := 0.0            # Zugeständnisse: so weit ist er seit dem Anfang hochgegangen (Anteil)
var _sampled := false
var _walked := false
var _agreed := false
var _dice := RandomNumberGenerator.new()


## Kunde aus fester Kennung bauen. `visit` zählt die Besuche (andere Menge und Laune pro Besuch, aber fest aus dem Seed).
static func make_customer(identity_id: int, visit: int, fair_price: float, wish := Sorts.BASE) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("kunde:%d:%d:%d" % [GameState.world_seed, identity_id, visit])
	var type := Clients.type_of(identity_id)
	var trust := GameState.trust_of(identity_id)
	var factor := rng.randf_range(Balance.WANT_FACTOR_MIN, Balance.WANT_FACTOR_MAX)
	var bonus := 1.0 + Balance.TRUST_PRICE_BONUS * float(clampi(trust, 0, Balance.TRUST_MAX))
	if trust < 0:
		bonus = 1.0 + 0.03 * trust
	factor *= bonus
	var amounts: Array = type["amount"]
	var pat: Array = type["patience"]
	var c := {
		"id": identity_id,
		"name": customer_name(identity_id),
		"type": Clients.type_id(identity_id),
		"sort": wish,
		"factor": factor,
		"amount": rng.randi_range(int(amounts[0]), int(amounts[1])),
		"want": maxf(snapped(fair_price * Sorts.factor(wish) * like_factor(identity_id, wish) * factor, 0.5), 1.0),
		"patience": rng.randi_range(int(pat[0]), int(pat[1])),
		"trust": trust,
		"margin": maxf(float(type["margin"]) + rng.randf_range(-DealBalance.LIMIT_SPREAD, DealBalance.LIMIT_SPREAD), 1.02),
		"key": visit,
		"twist": "",
	}
	c["twist"] = _roll_twist(identity_id, visit, trust)
	return c


## Aufschlag der Ecke auf einzelne Sorten (gefragt, Gerücht): {Sorte: Faktor}. Vor dem Anlegen der Verhandlung rufen.
static func apply_boost(c: Dictionary, boosts: Dictionary) -> void:
	c["boost"] = boosts
	c["want"] = maxf(snapped(float(c["want"]) * float(boosts.get(String(c["sort"]), 1.0)), 0.5), 1.0)


static func _roll_twist(identity_id: int, visit: int, trust: int) -> String:
	if trust > DealBalance.TWIST_MAX_TRUST or GameState.sales_count < DealBalance.TWIST_FROM_SALES:
		return ""
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("haken:%d:%d:%d" % [GameState.world_seed, identity_id, visit])
	var r := rng.randf()
	for k in DealBalance.TWIST_CHANCE:
		r -= float(DealBalance.TWIST_CHANCE[k])
		if r <= 0.0:
			return String(k)
	return ""


static func customer_name(identity_id: int) -> String:
	return Clients.name_of(identity_id)


## Was die Beliebtheit einer Sorte am Preis ausmacht: 1,2 → 5 % mehr, 0,6 → 10 % weniger.
static func like_factor(identity_id: int, s: String) -> float:
	return 0.75 + 0.25 * Clients.like(identity_id, s)


## Preis je Gramm als Text: "11" oder "7,50".
static func eur(p: float) -> String:
	if absf(p - roundf(p)) < 0.01:
		return str(int(roundf(p)))
	return ("%.2f" % p).replace(".", ",")


func _init(c: Dictionary, fair_price: float, far := false) -> void:
	customer = c
	fair = fair_price
	remote = far
	sort = String(c.get("sort", Sorts.BASE))
	amount = int(c["amount"])
	patience = int(c["patience"])
	_dice.seed = hash("runde:%d:%d:%d" % [GameState.world_seed, int(c["id"]), int(c.get("key", 0))])
	var type := Clients.type_of(int(c["id"]))
	mood = clampf(DealBalance.MOOD_START + float(type["mood"]) + DealBalance.MOOD_PER_TRUST * float(c["trust"]), 0.15, 0.95)
	if remote:
		return
	var wished := sort
	if GameState.grams_of(sort) <= 0:
		sort = _best_carried()
	var have := GameState.grams_of(sort)
	if have > 0:
		amount = mini(amount, have)
	_greet(wished)


## Was der Kunde von dem, was da ist, am liebsten nimmt.
func _best_carried() -> String:
	var best := sort
	var top := -1.0
	for s in Sorts.carried(GameState.stock):
		var l := Clients.like(int(customer["id"]), String(s))
		if l > top:
			top = l
			best = String(s)
	return best


func _greet(wished: String) -> void:
	var id := int(customer["id"])
	var key := int(customer.get("key", 0))
	if GameState.grams_of(sort) <= 0:
		line = Clients.line("nostock", id, key)
		return
	var t: int = int(customer["trust"])
	var hello := Clients.line("hello_warm" if t >= 4 else ("hello" if t >= 0 else "hello_cold"), id, key)
	var occasion := "ask"
	if sort != wished:
		occasion = "ask_other"
	elif amount < int(customer["amount"]):
		occasion = "ask_less"
	line = "%s %s" % [hello, Clients.line(occasion, id, key, _vars({"wunsch": wished, "preis": eur(want())}))]


func _vars(extra := {}) -> Dictionary:
	var v := {"g": amount, "sorte": sort, "max": max_grams(), "preis": eur(maxf(counter_price, 0.0)), "geld": Glass.euro(short_cash)}
	v.merge(extra, true)
	return v


func _say(occasion: String, extra := {}) -> String:
	return Clients.line(occasion, int(customer["id"]), int(customer.get("key", 0)) + rounds * 7, _vars(extra))


# --- Zahlen des Kunden ---

func fair_of(s: String) -> float:
	return maxf(snapped(fair * Sorts.factor(s) * _boost(s), 0.5), 1.0)


func _boost(s: String) -> float:
	return float((customer.get("boost", {}) as Dictionary).get(s, 1.0))


## Seine Vorstellung je Gramm für `g` Gramm (steigt, wenn er nachgibt).
func want_for(g: int) -> float:
	var base: float
	if sort == String(customer.get("sort", sort)):
		base = float(customer["want"])
	else:
		base = fair * Sorts.factor(sort) * like_factor(int(customer["id"]), sort) * float(customer.get("factor", 1.0)) * _boost(sort)
	return maxf(snapped(base * (1.0 + _shift) * _amount_factor(g), 0.5), 0.5)


## Verdeckte Schmerzgrenze je Gramm.
func limit_for(g: int) -> float:
	var base := want_for(g) / (1.0 + _shift)
	return base * float(customer.get("margin", 1.16)) * (1.0 + (mood - 0.5) * DealBalance.MOOD_LIMIT)


func _amount_factor(g: int) -> float:
	var a := maxf(float(customer["amount"]), 1.0)
	var r := float(g) / a
	if r > 1.0:
		return 1.0 - DealBalance.BULK_DISCOUNT * clampf(r - 1.0, 0.0, 3.0) * (0.6 if r > 2.0 else 1.0)
	return 1.0 - DealBalance.LESS_PRICE * clampf((1.0 - r) * 2.0, 0.0, 1.0)


func want() -> float:
	return want_for(amount)


## Mehr als das nimmt er nicht, egal zu welchem Preis.
func max_grams() -> int:
	var stretch := float(Clients.type_of(int(customer["id"]))["stretch"])
	return maxi(int(ceilf(float(customer["amount"]) * stretch)), 1)


func likes(s: String) -> bool:
	return Clients.like(int(customer["id"]), s) >= DealBalance.LIKE_REFUSE


## Gesicht für die Anzeige: 0 sauer, 1 genervt, 2 neutral, 3 zufrieden, 4 bestens.
func face() -> int:
	if finished and not sold:
		return 0
	return clampi(int(mood * 5.0), 0, 4)


func preset_prices() -> Dictionary:
	var f := fair_of(sort)
	return {
		"cheap": maxf(snapped(f * Balance.PRICE_CHEAP, 0.5), 1.0),
		"fair": f,
		"expensive": snapped(f * Balance.PRICE_EXPENSIVE, 0.5),
	}


## Kleinster und größter Preis des Reglers.
func price_range() -> Vector2:
	var f := fair_of(sort)
	return Vector2(maxf(snapped(f * 0.45, 0.5), 1.0), maxf(ceilf(f * 2.0), Balance.PRICE_MAX if sort == Sorts.BASE else 0.0))


# --- Runden ---

## Andere Sorte anbieten. Gibt zurück, ob er darüber redet.
func set_sort(s: String) -> bool:
	if finished or s == sort:
		return s == sort
	if not likes(s):
		mood = maxf(mood - DealBalance.WISH_SWITCH_MOOD, 0.0)
		line = Clients.line("dislike", int(customer["id"]), rounds, {"sorte": s})
		return false
	if s != String(customer.get("sort", s)):
		mood = maxf(mood - DealBalance.WISH_SWITCH_MOOD * 0.5, 0.0)
	sort = s
	counter_price = -1.0
	last_offer = -1.0
	_shift = 0.0
	if not remote:
		amount = clampi(int(customer["amount"]), 1, maxi(GameState.grams_of(sort), 1))
	line = _say("ask", {"preis": eur(want())})
	return true


## Der Spieler nennt Preis je Gramm und Menge (0 = wie gewünscht).
func offer(price: float, grams := 0) -> Dictionary:
	if finished:
		return _result("refuse", price)
	if not remote and GameState.grams_of(sort) <= 0:
		finished = true
		line = Clients.line("nostock", int(customer["id"]), 0)
		return _result("nostock", price)
	var g := grams if grams > 0 else amount
	if not remote:
		g = mini(g, GameState.grams_of(sort))
	if g > max_grams():
		mood = maxf(mood - 0.02, 0.0)
		line = _say("too_many")
		amount = mini(max_grams(), g)
		return _result("counter", counter_price if counter_price > 0.0 else want())
	amount = g
	last_offer = price
	rounds += 1
	var w := want()
	if price <= w + 0.001:
		return _deal(price)
	var limit := limit_for(g)
	var over := price / limit - 1.0
	if over > DealBalance.TOO_MUCH or patience <= 0:
		return _refuse(price, "refuse_price" if over > 0.0 else "refuse_annoyed")
	patience -= 1
	if over <= 0.0 and remote and price <= w * DealBalance.ORDER_SMALL_RAISE:
		return _deal(price)                   # am Handy feilscht niemand um ein paar Cent
	if over <= 0.0:
		# drin: er gibt ein Stück nach und kommt entgegen
		mood = maxf(mood - 0.04, 0.0)
		counter_price = minf(snapped(lerpf(w, price, DealBalance.CONCEDE), 0.5), price)
		counter_price = maxf(counter_price, minf(w + 0.5, price))
		_raise_to(counter_price)
		if counter_price >= price - 0.25:
			return _deal(price)
		line = _say("counter" if patience > 0 else "last_word")
	else:
		# über der Schmerzgrenze: kaum Bewegung, schlechte Laune
		mood = maxf(mood - 0.08 - over * 0.4, 0.0)
		counter_price = maxf(minf(snapped(w * 1.02, 0.5), price - 0.5), 0.5)
		_raise_to(counter_price)
		line = _say("counter_far" if patience > 0 else "last_word")
	return _result("counter", counter_price)


func _raise_to(price: float) -> void:
	var base := want_for(amount) / (1.0 + _shift)
	_shift = maxf(price / maxf(base, 0.1) - 1.0, _shift)


func _refuse(price: float, occasion: String) -> Dictionary:
	finished = true
	line = _say(occasion)
	GameState.add_trust(int(customer["id"]), -1)
	return _result("refuse", price)


func _result(kind: String, price: float) -> Dictionary:
	return {"kind": kind, "price": price, "line": line, "total": sold_total, "grams": sold_grams}


func accept_counter() -> Dictionary:
	if counter_price < 0.0 or finished:
		return _result("refuse", 0.0)
	return _deal(counter_price)


# --- Taktiken ---

func can_sample() -> bool:
	return not _sampled and not finished and not remote and GameState.grams_of(sort) >= 2


## Eine Probe: kostet ein Gramm, hebt Laune und Schmerzgrenze, je besser die Sorte.
func sample() -> Dictionary:
	if not can_sample():
		return _result("counter", counter_price)
	_sampled = true
	GameState.take_grams(sort, 1)
	amount = mini(amount, GameState.grams_of(sort))
	var q := Sorts.quality(sort)
	if q <= 1 or Clients.like(int(customer["id"]), sort) < 0.75:
		mood = maxf(mood - 0.03, 0.0)
		line = _say("sample_bad")
	else:
		mood = minf(mood + DealBalance.SAMPLE_MOOD, 1.0)
		customer["margin"] = float(customer.get("margin", 1.16)) * (1.0 + DealBalance.SAMPLE_PER_QUALITY * float(q - 1))
		patience += 1
		line = _say("sample_good")
	return _result("counter", counter_price)


func can_be_firm() -> bool:
	return last_offer > 0.0 and counter_price > 0.0 and last_offer > counter_price + 0.01 and not finished


## Beim eigenen Preis bleiben: klappt nur unter seiner Schmerzgrenze, und eher bei guter Laune.
func firm() -> Dictionary:
	if not can_be_firm():
		return _result("counter", counter_price)
	rounds += 1
	var limit := limit_for(amount)
	var chance := 0.0
	if last_offer <= limit + 0.001:
		chance = 0.35 + 0.5 * mood
	elif last_offer <= limit * 1.05:
		chance = 0.2 * mood
	if _dice.randf() < chance:
		line = _say("firm_yes", {"preis": eur(last_offer)})
		var res := _deal(last_offer)
		if String(res["kind"]) == "deal":
			line = _say("firm_yes", {"preis": eur(last_offer)})
			res["line"] = line
		return res
	mood = maxf(mood - DealBalance.FIRM_MOOD, 0.0)
	patience -= 1
	if patience < 0 or mood < 0.12:
		return _refuse(last_offer, "refuse_annoyed")
	line = _say("firm_no")
	return _result("counter", counter_price)


## Weggehen. Ruft er einen zurück, kommt kind "counter" mit einem besseren Preis; sonst "leave" (ohne Groll).
func walk() -> Dictionary:
	if finished or remote or counter_price < 0.0 or _walked:
		return _result("leave", 0.0)
	_walked = true
	var limit := limit_for(amount)
	var keen := clampf(1.0 - maxf(last_offer / limit - 1.0, 0.0) * 4.0, 0.0, 1.0)
	if _dice.randf() < DealBalance.WALK_BACK * (0.5 + mood) * keen:
		counter_price = maxf(snapped(minf(limit * 0.97, maxf(last_offer, counter_price)), 0.5), counter_price)
		_raise_to(counter_price)
		patience = maxi(patience, 1)
		line = _say("call_back")
		return _result("counter", counter_price)
	line = _say("let_go")
	return _result("leave", 0.0)


## Scheine prüfen: deckt Falschgeld beim Bezahlen auf. Stammkunden nehmen es übel.
func check_notes() -> String:
	if inspected or finished:
		return line
	inspected = true
	var hurt := int(customer["trust"]) >= 4
	mood = maxf(mood - DealBalance.CHECK_MOOD * (2.0 if hurt else 1.0), 0.0)
	line = _say("check_hurt" if hurt else "check_ok")
	return line


# --- Abschluss ---

func _deal(price: float) -> Dictionary:
	if remote:
		finished = true
		_agreed = true
		sold_price = price
		sold_grams = amount
		sold_sort = sort
		sold_total = price * amount
		return _result("deal", price)
	match String(customer.get("twist", "")):
		"ripoff":
			var stolen := mini(amount, GameState.grams_of(sort))
			GameState.take_grams(sort, stolen)
			finished = true
			ripped = true
			sold_grams = stolen
			sold_sort = sort
			line = _say("ripoff")
			GameState.add_trust(int(customer["id"]), -3)
			return _result("ripoff", price)
		"fake":
			if inspected:
				finished = true
				line = _say("check_fake")
				GameState.add_trust(int(customer["id"]), -2)
				return _result("fake", price)
			fake = true
		"short":
			if short_cash <= 0.0:
				short_cash = maxf(roundf(price * amount * _dice.randf_range(0.35, 0.7)), 1.0)
				sold_price = price
				line = _say("short")
				return _result("short", price)
	return _close(price, mini(amount, GameState.grams_of(sort)), -1.0)


## „Kein Geld dabei“: nur so viel geben, wie er bezahlen kann.
func short_partial() -> Dictionary:
	var price := sold_price
	customer["twist"] = ""
	var g := clampi(int(short_cash / price), 1, mini(amount, GameState.grams_of(sort)))
	return _close(price, g, minf(price * g, short_cash))


## „Kein Geld dabei“: alles geben und den Rest anschreiben (kann Ärger machen, bringt aber Vertrauen).
func short_credit() -> Dictionary:
	var price := sold_price
	customer["twist"] = ""
	var g := mini(amount, GameState.grams_of(sort))
	debt = maxf(price * g - short_cash, 0.0)
	var res := _close(price, g, short_cash)
	GameState.add_trust(int(customer["id"]), 1)
	return res


func short_refuse() -> void:
	finished = true
	line = _say("let_go")


func _close(price: float, grams: int, paid: float) -> Dictionary:
	var id := int(customer["id"])
	var total := price * grams
	var cash := total if paid < 0.0 else paid
	if fake:
		cash = roundf(total * DealBalance.FAKE_REAL_SHARE)
	GameState.take_grams(sort, grams)
	GameState.add_dirty(cash)
	# Fairness: zu dem Preis, den der Kunde selbst nannte (oder dem Straßenpreis), ist fair; gierig ist, wer deutlich darüber geht
	var street := fair_of(sort)
	var ratio := price / street
	var accepted_price := price <= maxf(want(), street * Balance.TRUST_FAIR_RATIO) + 0.001
	var rep := DealBalance.REP_SALE
	if ratio > Balance.TRUST_GREEDY_RATIO and not accepted_price:
		GameState.add_trust(id, -1)
		rep += DealBalance.REP_GREEDY
	elif accepted_price:
		GameState.add_trust(id, 1)
		rep += DealBalance.REP_FAIR
	if Sorts.quality(sort) >= 4:
		rep += 0.2
	elif Sorts.quality(sort) <= 1 and ratio > 1.1:
		rep -= 0.6
	GameState.add_reputation(rep)
	GameState.sales_count += 1
	GameState.sales_total += total
	sold = true
	finished = true
	sold_price = price
	sold_total = total
	sold_grams = grams
	sold_sort = sort
	mood = clampf(mood + (0.12 if accepted_price else -0.05), 0.0, 1.0)
	line = _say("deal" if accepted_price else "deal_dear")
	GameState.announce_sale(total, grams, world_pos)
	return _result("deal", price)


# --- Übergabe einer Bestellung ---

## Macht aus dem Gespräch die Übergabe einer Bestellung: Sorte, Menge und Preis stehen fest (`o`: sort, grams, price).
func begin_handover(o: Dictionary, late: bool) -> void:
	order = o
	customer["sort"] = String(o["sort"])
	customer["amount"] = int(o["grams"])
	customer["want"] = float(o["price"])
	customer["twist"] = ""
	sort = String(o["sort"])
	amount = int(o["grams"])
	_shift = 0.0
	mood = clampf(mood + (-0.18 if late else 0.1), 0.0, 1.0)
	line = _say("handover_late" if late else "handover", {"total": Glass.euro(float(o["price"]) * amount)})


## Übergeben, was abgemacht ist (oder was davon da ist). `tip` = Trinkgeld als Anteil.
func hand_over(tip := 0.0) -> Dictionary:
	var g := mini(int(order["grams"]), GameState.grams_of(sort))
	if g <= 0:
		line = Clients.line("nostock", int(customer["id"]), 0)
		return _result("nostock", 0.0)
	amount = g
	if g < int(order["grams"]):
		mood = maxf(mood - 0.2, 0.0)
	var res := _close(float(order["price"]), g, -1.0)
	if tip > 0.0:
		var extra := maxf(roundf(sold_total * tip), 1.0)
		GameState.add_dirty(extra)
		sold_total += extra
		res["tip"] = extra
	return res


# --- Speichern (Verhandlungen übers Handy laufen über Minuten) ---

func to_dict() -> Dictionary:
	return {"customer": customer.duplicate(true), "fair": fair, "sort": sort, "amount": amount, "patience": patience, "mood": mood,
		"counter": counter_price, "last": last_offer, "rounds": rounds, "shift": _shift}


static func restore(d: Dictionary) -> TradeSession:
	var c: Dictionary = (d["customer"] as Dictionary).duplicate(true)
	var s := TradeSession.new(c, float(d["fair"]), true)
	s.sort = String(d["sort"])
	s.amount = int(d["amount"])
	s.patience = int(d["patience"])
	s.mood = float(d["mood"])
	s.counter_price = float(d["counter"])
	s.last_offer = float(d["last"])
	s.rounds = int(d["rounds"])
	s._shift = float(d["shift"])
	return s
