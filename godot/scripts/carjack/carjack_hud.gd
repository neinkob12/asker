class_name CarjackHud
extends CanvasLayer
## Anzeige des Autoraubs im Glas-Look (Auftrag 55), liegt über dem Bestand-HUD (`hud.gd` bleibt unberührt):
##  * Balken in der Bildmitte oben („Der Fahrer zerrt dich raus“ mit den Tasten darunter, oder „Fahrer bedrohen …“)
##  * Hinweiszeile unter dem Fadenkreuz („Fahrer bedroht – E Auto nehmen, er wehrt sich nicht“)
## Wie `CrimeHud`: eigener CanvasLayer, nichts am Bestand-HUD geändert.

var panel: PanelContainer
var title: Label
var bar: ProgressBar
var keys: Label
var hint: Label
var _bar_color := Color(0, 0, 0, 0)


func setup() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel = Glass.panel(Glass.BG_STRONG, 12, 14)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	title = Glass.label("", 18)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar = Glass.bar(300, 12, Glass.MONEY_DIRTY)
	keys = Glass.label("", 13, Glass.DIM)
	keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	v.add_child(bar)
	v.add_child(keys)
	panel.add_child(v)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_top -= 110.0
	panel.offset_bottom -= 110.0
	panel.visible = false
	hint = Glass.label("", 16)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint.offset_top += 46.0
	hint.offset_bottom += 46.0
	hint.visible = false
	add_child(hint)


## Balken zeigen oder verbergen. `value` 0..1, `good_when_full`: voll = gut (Ringkampf) oder voll = Fortschritt (Bedrohen).
func set_bar(active: bool, text := "", value := 0.0, key_text := "", color: Color = Glass.MONEY_DIRTY) -> void:
	panel.visible = active
	if not active:
		return
	title.text = text
	bar.value = clampf(value, 0.0, 1.0) * 100.0
	keys.text = key_text
	keys.visible = key_text != ""
	if color != _bar_color:
		_bar_color = color
		Glass.set_bar_color(bar, color)


func set_hint(text: String) -> void:
	hint.visible = text != ""
	hint.text = text
