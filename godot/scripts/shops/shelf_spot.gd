class_name ShelfSpot
extends StaticBody3D
## Ein Warenfach im Innenraum (Auftrag 55): dünner Körper auf der Vorderseite eines Regals, Kühlschranks oder Tischs. E nimmt die
## Ware in den Korb (bezahlt wird am Tresen). Auf der Kollisionsebene der Welt, damit der Blickstrahl des Spielers ihn trifft;
## er ragt nur 2 cm aus dem Möbel heraus.

var system: Node = null
var shop: Node = null
var ware: Dictionary = {}
var hint_label := ""
var action := Callable()          # statt einer Ware: eine eigene Handlung (Geldautomat)


func interact_hint(_player: Node) -> String:
	if system == null or system.call("current_shop") != shop:
		return ""
	if action.is_valid():
		return hint_label
	if ware.is_empty():
		return ""
	var left := int(system.call("stock_of", shop, ware))
	if left <= 0:
		return "%s: ausverkauft" % ware["name"]
	if not bool(system.call("basket_can_add")):
		return "Der Korb ist voll"
	return "E  %s nehmen (%s)" % [ware["name"], ShopWare.euro(float(ware["price"]))]


func interact(_player: Node) -> void:
	if action.is_valid():
		action.call()
		return
	if system != null:
		system.call("take_ware", shop, ware)
