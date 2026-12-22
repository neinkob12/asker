class_name CarjackHud
extends CanvasLayer
## Anzeige des Autoraubs (Auftrag 55, Aussehen neu mit 56), liegt über dem Bestand-HUD:
##  * Balken in der Bildmitte oben („Der Fahrer zerrt dich raus“ mit den Tasten darunter, oder „Fahrer bedrohen …“)
##  * Hinweiszeile unter dem Fadenkreuz („Fahrer bedroht – E Auto nehmen, er wehrt sich nicht“)

var panel: UiProgress
var hint: UiPrompt


func setup() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel = UiProgress.new(300.0)
	add_child(panel)
	panel.pin_center(110.0)
	hint = UiPrompt.new()
	hint.set_anchors_preset(Control.PRESET_CENTER)
	hint.offset_top = 96.0
	hint.offset_bottom = 96.0
	hint.visible = false
	add_child(hint)


## Balken zeigen oder verbergen. `value` 0..1, `good_when_full`: voll = gut (Ringkampf) oder voll = Fortschritt (Bedrohen).
func set_bar(active: bool, text := "", value := 0.0, key_text := "", color: Color = Glass.MONEY_DIRTY) -> void:
	panel.visible = active
	if active:
		panel.show_value(text, value, key_text, color)


func set_hint(text: String) -> void:
	hint.visible = text != ""
	hint.text = text
