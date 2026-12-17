class_name ClerkTalk
extends RefCounted
## Macht den Verkäufer ansprechbar (Meta `interactable` am Pedestrian, so muss `pedestrian.gd` nicht angefasst werden).

var shop: ShopPlace
var system: Node


func interact_hint(_player: Node) -> String:
	return "E  Bei %s kaufen" % shop.title if system != null and system.call("current_shop") == shop else ""


func interact(_player: Node) -> void:
	if system != null:
		system.call("open_buy", shop)
