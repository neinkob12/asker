class_name RoomDoor
extends StaticBody3D
## Die Tür im Innenraum: „E  Raus“. Sitzt dünn vor dem Türblatt in der Wand der Tür.

var system: Node


func interact_hint(_player: Node) -> String:
	return "E  Raus" if system != null and system.call("can_leave_now") else ""


func interact(_player: Node) -> void:
	if system != null:
		system.call("leave")
