class_name Shop
extends RefCounted
## Einkauf bei Hein als Kurzform (Rechnung und Bestand stehen in `Suppliers`, Auftrag 56). Prüfskripte und das Testmenü nutzen sie.

## Was `grams` Gramm einer Sorte bei Hein heute kosten.
static func price(grams: int, sort := Sorts.BASE) -> float:
	return float(Suppliers.bill("hein", {sort: grams})["total"])


## Kauft bei Hein und steckt es ein. Gibt {ok, reason, total, …} zurück.
static func buy(grams: int, sort := Sorts.BASE) -> Dictionary:
	return Suppliers.buy("hein", {sort: grams})
