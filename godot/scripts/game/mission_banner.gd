class_name MissionBanner
extends RefCounted
## Einblendungen der Missionen (Auftrag 54, seit 56 auf dem großen Band der Anzeige, `HudBanner`): „Auftrag“ beim Start, „Auftrag
## erledigt“ oder „Gescheitert“ am Ende, mit Titel und Lohn bzw. Grund.

var band: HudBanner
var visible: bool:
	get:
		return band != null and band.visible


func _init(b: HudBanner) -> void:
	band = b


func show_start(mission_title: String) -> void:
	band.play("start", mission_title, "Neuer Auftrag", "", 2.6)


func show_result(success: bool, mission_title: String, detail_text: String) -> void:
	band.play("success" if success else "fail", "Auftrag erledigt" if success else "Gescheitert", mission_title, detail_text, 3.4)
