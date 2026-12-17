class_name MissionBanner
extends PanelContainer
## Kurze Einblendung am Ende einer Mission (Auftrag 54, Gerüst): „Mission geschafft“ oder „Mission gescheitert“ mit Titel und
## Lohn bzw. Grund. Verschwindet nach wenigen Sekunden von selbst.

var head: Label
var title: Label
var detail: Label
var _tween: Tween


func _init() -> void:
	add_theme_stylebox_override("panel", Glass.style(Glass.BG_STRONG, 16, 24))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	head = Glass.label("", 14)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title = Glass.label("", 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail = Glass.label("", 17, Glass.DIM)
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	v.add_child(title)
	v.add_child(detail)
	add_child(v)
	custom_minimum_size = Vector2(340, 0)
	modulate.a = 0.0
	visible = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_top += 190
	offset_bottom += 190


func show_result(success: bool, mission_title: String, detail_text: String) -> void:
	head.text = "MISSION GESCHAFFT" if success else "MISSION GESCHEITERT"
	head.add_theme_color_override("font_color", Glass.MONEY_CLEAN if success else Glass.DANGER)
	title.text = mission_title
	detail.text = detail_text
	detail.visible = detail_text != ""
	visible = true
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, 0.3)
	_tween.tween_interval(3.2)
	_tween.tween_property(self, "modulate:a", 0.0, 0.8)
	_tween.tween_callback(func() -> void: visible = false)
