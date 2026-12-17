class_name ObjectivePanel
extends PanelContainer
## Ziel-Anzeige oben links (Auftrag 54, Gerüst): Titel der Mission, das aktuelle Ziel in einem Satz, daneben Zähler oder
## Restzeit. Ein neues Ziel blendet kurz auf, ein erledigtes steht noch einen Moment mit Haken da.

var title_label: Label
var tag_label: Label
var goal_label: Label
var counter_label: Label
var done_row: HBoxContainer
var done_label: Label
var _goal_tween: Tween
var _done_tween: Tween
var _width := 310.0


func _init() -> void:
	add_theme_stylebox_override("panel", Glass.style(Glass.BG, 14, 16))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	title_label = Glass.label("", 13, GameBalance.COLORS["mission"])
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tag_label = Glass.label("VORFÜHRUNG", 11, Glass.DIM)
	head.add_child(title_label)
	head.add_child(tag_label)
	done_row = HBoxContainer.new()
	done_row.add_theme_constant_override("separation", 6)
	done_row.add_child(CheckMark.new(CheckMark.Mode.DONE))
	done_label = Glass.label("", 16, Glass.MONEY_CLEAN)
	done_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	done_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	done_row.add_child(done_label)
	done_row.visible = false
	goal_label = Glass.label("", 19)
	goal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	counter_label = Glass.label("", 15, Glass.DIM)
	v.add_child(head)
	v.add_child(done_row)
	v.add_child(goal_label)
	v.add_child(counter_label)
	add_child(v)
	visible = false
	fit_to_viewport()


## Schmaler auf kleinen Fenstern, damit der Hinweis der ersten Minute (oben Mitte) frei bleibt.
func fit_to_viewport() -> void:
	var vp := get_viewport().get_visible_rect().size.x if is_inside_tree() else 1600.0
	_width = 228.0 if vp < 1150.0 else 310.0
	custom_minimum_size = Vector2(_width, 0)
	title_label.custom_minimum_size = Vector2(_width - 110.0, 0)
	goal_label.custom_minimum_size = Vector2(_width - 32.0, 0)


func _ready() -> void:
	fit_to_viewport()
	get_viewport().size_changed.connect(fit_to_viewport)


func show_mission(title: String, demo: bool) -> void:
	title_label.text = title.to_upper()
	tag_label.visible = demo
	done_row.visible = false
	visible = true


func clear() -> void:
	visible = false
	done_row.visible = false


## Setzt Ziel und Zähler. `flash` = neues Ziel: der Satz leuchtet kurz in der Missionsfarbe auf.
func set_goal(text: String, counter: String, flash := false) -> void:
	goal_label.text = text
	counter_label.text = counter
	counter_label.visible = counter != ""
	if flash:
		if _goal_tween:
			_goal_tween.kill()
		goal_label.add_theme_color_override("font_color", GameBalance.COLORS["mission"])
		goal_label.modulate.a = 0.0
		_goal_tween = create_tween()
		_goal_tween.tween_property(goal_label, "modulate:a", 1.0, 0.35)
		_goal_tween.tween_interval(1.0)
		_goal_tween.tween_callback(func() -> void: goal_label.add_theme_color_override("font_color", Glass.TEXT))


func set_counter(counter: String) -> void:
	counter_label.text = counter
	counter_label.visible = counter != ""


## Das eben erledigte Ziel bleibt kurz mit Haken stehen.
func show_done(text: String) -> void:
	done_label.text = text
	done_row.visible = true
	done_row.modulate.a = 1.0
	if _done_tween:
		_done_tween.kill()
	_done_tween = create_tween()
	_done_tween.tween_interval(1.4)
	_done_tween.tween_property(done_row, "modulate:a", 0.0, 0.6)
	_done_tween.tween_callback(func() -> void: done_row.visible = false)
