class_name TradeSession
extends RefCounted
## Ein Handel am Spot, ohne Oberfläche: Kunde nennt Menge und Preisvorstellung, der Spieler bietet, der Kunde nimmt an,
## handelt herunter oder geht. Alles fest aus den Zahlen des Kunden (Seed je Kunde), kein Zufall im Ablauf.

var customer: Dictionary     # id, name, amount, want, patience, trust, seed
var fair := 11.0
var amount := 1
var patience := 1
var counter_price := -1.0
var finished := false
var sold := false
var sold_price := 0.0        # Preis je Gramm des Abschlusses
var sold_total := 0.0
var sold_grams := 0
var line := ""
var world_pos := Vector3.ZERO


## Kunde aus fester Kennung bauen. `visit` zählt die Besuche (andere Menge und Laune pro Besuch, aber fest aus dem Seed).
static func make_customer(identity_id: int, visit: int, fair_price: float) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("kunde:%d:%d:%d" % [GameState.world_seed, identity_id, visit])
	var trust := GameState.trust_of(identity_id)
	var factor := rng.randf_range(Balance.WANT_FACTOR_MIN, Balance.WANT_FACTOR_MAX)
	var bonus := 1.0 + Balance.TRUST_PRICE_BONUS * float(clampi(trust, 0, Balance.TRUST_MAX))
	if trust < 0:
		bonus = 1.0 + 0.03 * trust
	return {
		"id": identity_id,
		"name": customer_name(identity_id),
		"amount": rng.randi_range(Balance.CUSTOMER_AMOUNT_MIN, Balance.CUSTOMER_AMOUNT_MAX),
		"want": maxf(roundf(fair_price * factor * bonus), 1.0),
		"patience": rng.randi_range(Balance.PATIENCE_MIN, Balance.PATIENCE_MAX),
		"trust": trust,
	}


const NAMES := ["Jonas", "Mehmet", "Lea", "Dario", "Sven", "Aylin", "Tobi", "Nico", "Ranya", "Kevin", "Jule", "Emre", "Pascal", "Mara", "Luca", "Henrik",
		"Sandra", "Boris"]

static func customer_name(identity_id: int) -> String:
	return NAMES[identity_id % NAMES.size()]


func _init(c: Dictionary, fair_price: float) -> void:
	customer = c
	fair = fair_price
	amount = int(c["amount"])
	patience = int(c["patience"])
	var have := GameState.grams_of(Balance.PRODUCT)
	if have > 0:
		amount = mini(amount, have)
	_greet()


func _greet() -> void:
	var have := GameState.grams_of(Balance.PRODUCT)
	if have <= 0:
		line = "Hast du nichts?"
		return
	var t: int = int(customer["trust"])
	var hello := "Na, Chef." if t >= 4 else ("Hey." if t >= 0 else "Ach, du …")
	if amount < int(customer["amount"]):
		line = "%s Ich hätte %d g genommen, aber gib mir, was du hast: %d g. Ich dachte an %d € je Gramm." % [hello, int(customer["amount"]), amount, int(customer["want"])]
	else:
		line = "%s %d g, ich dachte an %d € je Gramm." % [hello, amount, int(customer["want"])]


func want() -> float:
	return float(customer["want"])


func preset_prices() -> Dictionary:
	return {
		"cheap": clampf(roundf(fair * Balance.PRICE_CHEAP), Balance.PRICE_MIN, Balance.PRICE_MAX),
		"fair": clampf(fair, Balance.PRICE_MIN, Balance.PRICE_MAX),
		"expensive": clampf(roundf(fair * Balance.PRICE_EXPENSIVE), Balance.PRICE_MIN, Balance.PRICE_MAX),
	}


## Der Spieler nennt einen Preis je Gramm. Ergebnis: kind = deal | counter | refuse | nostock, dazu price und line.
func offer(price: float) -> Dictionary:
	if finished:
		return {"kind": "refuse", "price": price, "line": line}
	if GameState.grams_of(Balance.PRODUCT) <= 0:
		finished = true
		line = "Hast du nichts?"
		return {"kind": "nostock", "price": price, "line": line}
	var w := want()
	var r := price / w
	if r <= 1.0 + 0.0001:
		return _deal(price)
	var tolerance := 0.08 + 0.08 * float(patience)
	if patience > 0 and r <= 1.0 + tolerance:
		patience -= 1
		counter_price = minf(price, maxf(ceilf(w * Balance.HAGGLE_COUNTER), w + 1.0))
		line = "Hmm. %d € je Gramm, mehr nicht." % int(counter_price)
		return {"kind": "counter", "price": counter_price, "line": line}
	finished = true
	if r > 1.0 + tolerance:
		line = "So viel? Vergiss es." if patience > 0 else "Nee, das ist mir zu teuer. Tschüss."
		GameState.add_trust(int(customer["id"]), -1)
	else:
		line = "Du nervst. Ich such mir jemand anderen."
		GameState.add_trust(int(customer["id"]), -1)
	return {"kind": "refuse", "price": price, "line": line}


func accept_counter() -> Dictionary:
	if counter_price < 0.0:
		return {"kind": "refuse", "price": 0.0, "line": line}
	return _deal(counter_price)


func _deal(price: float) -> Dictionary:
	var grams := mini(amount, GameState.grams_of(Balance.PRODUCT))
	var total := price * grams
	GameState.take_grams(Balance.PRODUCT, grams)
	GameState.add_dirty(total)
	# Fairness: zu dem Preis, den der Kunde selbst nannte (oder dem Straßenpreis), ist fair; gierig ist, wer deutlich darüber geht
	var ratio := price / fair
	var accepted_price := price <= maxf(want(), fair * Balance.TRUST_FAIR_RATIO) + 0.001
	if ratio > Balance.TRUST_GREEDY_RATIO and not accepted_price:
		GameState.add_trust(int(customer["id"]), -1)
	elif accepted_price:
		GameState.add_trust(int(customer["id"]), 1)
	GameState.sales_count += 1
	GameState.sales_total += total
	sold = true
	finished = true
	sold_price = price
	sold_total = total
	sold_grams = grams
	line = "Passt. Danke dir." if accepted_price else "Na gut. Ist teuer, aber okay."
	GameState.sale_made.emit(total, grams, world_pos)
	return {"kind": "deal", "price": price, "line": line, "total": total, "grams": grams}
