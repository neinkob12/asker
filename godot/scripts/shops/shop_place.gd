class_name ShopPlace
extends StaticBody3D
## Ein betretbarer Laden (Gruppe `shops`, Auftrag 54). Der Körper sitzt dünn vor der Haustür und ist mit E ansprechbar.
## Felder laut Absprache: shop_id, kind, title, door_pos (draußen vor der Tür), counter_pos (Kasse im Innenraum, fest für die
## Art), clerk (Pedestrian oder null, nur solange der Spieler drin ist), is_open().

var shop_id := ""
var kind := ""
var title := ""
var door_pos := Vector3.ZERO
var counter_pos := Vector3.ZERO
var clerk: Node = null
var facing := Vector3.FORWARD           # Richtung aus der Tür heraus (Godot-Koordinaten)
var data: Dictionary = {}               # Eintrag aus shops.json
var kind_def: Dictionary = {}           # Art aus shop_kinds.json
var system: Node = null
var shutter: MeshInstance3D = null         # Rollgitter (nur in der Nähe gebaut, ShopFront)
var closed_label: Label3D = null
var sign_plate: MeshInstance3D = null       # Leuchtschild über der Tür (nachts, ShopFront)
var front_light: OmniLight3D = null


func is_open() -> bool:
	return system != null and system.call("open_now", self)


func interact_hint(_player: Node) -> String:
	if system == null or not system.call("can_enter_now"):
		return ""
	if is_open():
		return "E  %s betreten" % title
	return system.call("closed_text_of", self)


func interact(_player: Node) -> void:
	if system != null:
		system.call("request_enter", self)
