class_name ClerkTalk
extends RefCounted
## Macht den Verkäufer ansprechbar (Meta `interactable` am Pedestrian, so muss `pedestrian.gd` nicht angefasst werden).

var shop: ShopPlace
var system: Node


## Mit erhobenen Händen verkauft er nichts.
func _held_up() -> bool:
	return shop != null and is_instance_valid(shop.clerk) and (shop.clerk as Pedestrian).state == Pedestrian.State.THREAT


func interact_hint(_player: Node) -> String:
	if system == null or system.call("current_shop") != shop or _held_up():
		return ""
	var n := int(system.call("basket_count"))
	if n > 0:
		return "E  Bezahlen (%s)" % ShopWare.euro(float(system.call("basket_total")))
	if (shop.kind_def.get("wares", []) as Array).is_empty():
		return "E  Am Schalter fragen"
	return "E  Bei %s kaufen" % shop.title


func interact(_player: Node) -> void:
	if system != null:
		system.call("open_buy", shop)
