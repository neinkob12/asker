class_name UiProgress
extends VBoxContainer
## Fortschritt in der Bildmitte („Ausrauben …“, „Kasse wird geleert“) ohne Kasten (Auftrag 56, Strang hud): Titel, schmaler schräger
## Balken, Tastenzeile.

var title: Label
var bar: ProgressBar
var keys: Label
var _color := Color(0, 0, 0, 0)


func _init(width := 280.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 5)
	title = UiStyle.text("", 21, UiStyle.WHITE, UiStyle.F.BOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar = Glass.bar(width, 7, UiStyle.DIRTY)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	keys = UiStyle.text("", 16, UiStyle.DIM)
	keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	add_child(bar)
	add_child(keys)
	visible = false


func show_value(text: String, value: float, key_text: String, color: Color) -> void:
	visible = true
	title.text = text
	bar.value = clampf(value, 0.0, 1.0) * 100.0
	keys.text = key_text
	keys.visible = key_text != ""
	if color != _color:
		_color = color
		Glass.set_bar_color(bar, color)


## In die Bildmitte heften, `up` Punkte über dem Fadenkreuz.
func pin_center(up: float) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_top -= up
	offset_bottom -= up
