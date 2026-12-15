class_name Shop
extends RefCounted
## Hein am Büdchen: Gras in Paketen gegen Schwarzgeld, unter Straßenpreis.

static func pack_price() -> float:
	return Balance.DEALER_PRICE * Balance.DEALER_PACK


## Kauft `packs` Pakete. Gibt {ok, reason} zurück.
static func buy(packs: int) -> Dictionary:
	if packs <= 0:
		return {"ok": false, "reason": "Nichts gewählt."}
	var cost := pack_price() * packs
	if GameState.dirty < cost:
		return {"ok": false, "reason": "Nicht genug Schwarzgeld."}
	GameState.add_dirty(-cost, false)
	GameState.add_grams(Balance.PRODUCT, Balance.DEALER_PACK * packs)
	GameState.toast.emit("−%s" % Glass.euro(cost).replace("−", ""), "loss")
	GameState.toast.emit("+%d g" % (Balance.DEALER_PACK * packs), "info")
	return {"ok": true, "reason": ""}


static func max_packs() -> int:
	return clampi(int(GameState.dirty / pack_price()), 0, Balance.DEALER_PACK_MAX)
