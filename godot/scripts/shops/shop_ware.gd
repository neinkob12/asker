class_name ShopWare
extends RefCounted
## Waren der Läden: Wirkung beim Bezahlen und Bezahlen selbst (Auftrag 55). Eine Ware ist {id, name, price, heal, kind, stock}
## und kann `joints` (Joints dazu), `attention` (Aufmerksamkeit der Polizei, negativ = verkleidet) und `bag` (Tasche) tragen.
## Arten (`kind`): essen, trinken, medizin, pflaster, zubehoer, kleidung, tasche, blumen, buch, dienst.

const KIND_TEXT := {"essen": "Essen", "trinken": "Trinken", "medizin": "Medizin", "pflaster": "Pflaster", "zubehoer": "Zubehör",
		"kleidung": "Kleidung", "tasche": "Tasche", "blumen": "Blumen", "buch": "Lesestoff", "dienst": "Dienst"}


static func euro(v: float) -> String:
	return ("%.2f €" % v).replace(".", ",")


## Kann der Spieler `amount` € bezahlen (Schwarzgeld und sauberes Geld zusammen)?
static func can_pay(amount: float) -> bool:
	return GameState.dirty + GameState.clean + 0.0001 >= amount


## Bezahlt bar: erst Schwarzgeld, dann sauberes Geld. Gibt false zurück, wenn es nicht reicht (dann ändert sich nichts).
static func pay(amount: float) -> bool:
	if not can_pay(amount):
		return false
	var from_dirty := minf(GameState.dirty, amount)
	if from_dirty > 0.0:
		GameState.spend_dirty(from_dirty)
	var rest := amount - from_dirty
	if rest > 0.0:
		GameState.clean = maxf(GameState.clean - rest, 0.0)
		GameState.changed.emit()
	return true


## Wirkung einer bezahlten (oder gestohlenen) Ware. `bag_add` ist ein Callable für Taschen (das ShopSystem zählt sie).
## Gibt den Satz zurück, der als Hinweis erscheint.
static func apply(ware: Dictionary, shop: Node, bag_add: Callable) -> String:
	var parts: Array = []
	var heal := float(ware.get("heal", 0.0))
	if heal > 0.0:
		GameState.heal(heal)
		parts.append("+%d Gesundheit" % int(heal))
	if String(ware.get("kind", "")) == "pflaster":
		Events.send("bandage_used", {"shop": shop, "ware": ware.get("name", "")})
		parts.append("Wunden versorgt")
	var joints := int(ware.get("joints", 0))
	if joints > 0:
		GameState.joints += joints
		GameState.changed.emit()
		parts.append("+%d Joints" % joints)
	var att := float(ware.get("attention", 0.0))
	if att != 0.0:
		GameState.add_attention(att)
		parts.append("weniger auffällig" if att < 0.0 else "auffälliger")
	var bag := int(ware.get("bag", 0))
	if bag > 0 and bag_add.is_valid():
		bag_add.call(bag)
		parts.append("mehr Platz im Korb")
	return "%s: %s" % [ware["name"], ", ".join(parts)] if not parts.is_empty() else String(ware["name"])
