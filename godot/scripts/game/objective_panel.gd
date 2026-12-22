class_name ObjectivePanel
extends VBoxContainer
## Ziel-Zeile unten in der Mitte (Auftrag 54, neu mit 56 im Strang hud): das aktuelle Ziel in einem Satz, wichtige Wörter farbig,
## darüber Zähler oder Restzeit. Ein neues Ziel steht `HOLD` Sekunden und blendet dann aus (Zähler und Zeit bleiben, Taste Z holt es
## zurück). Ein erledigtes Ziel steht kurz mit Haken da. `goal_label` und `title_label` halten den rohen Text.

const HOLD := 9.0

var title_label: Label
var tag_label: Label
var goal_label: Label
var goal_rich: RichTextLabel
var counter_label: Label
var done_row: HBoxContainer
var done_label: Label
var words: Dictionary = {}             # Wort -> Farbe
var hud: Hud
var _done_tween: Tween
var _fade: HudFade


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 3)
	title_label = Label.new()
	tag_label = Label.new()
	goal_label = Label.new()
	for l in [title_label, tag_label, goal_label]:
		(l as Label).visible = false
		add_child(l)
	done_row = HBoxContainer.new()
	done_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	done_row.alignment = BoxContainer.ALIGNMENT_CENTER
	done_row.add_theme_constant_override("separation", 8)
	done_row.add_child(CheckMark.new(CheckMark.Mode.DONE))
	done_label = UiStyle.text("", 19, UiStyle.CLEAN, UiStyle.F.BOLD)
	done_row.add_child(done_label)
	done_row.visible = false
	counter_label = UiStyle.text("", 34, UiStyle.WHITE, UiStyle.F.NUM)
	counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal_rich = Hud.rich(24)
	add_child(done_row)
	add_child(counter_label)
	add_child(goal_rich)
	visible = false
	_fade = HudFade.new(goal_rich, HOLD)
	_fade.hide_when_gone = false
	goal_rich.visible = true


func show_mission(title: String, demo: bool) -> void:
	title_label.text = title.to_upper()
	tag_label.text = "VORFÜHRUNG" if demo else ""
	done_row.visible = false
	visible = true


func clear() -> void:
	visible = false
	done_row.visible = false


## Setzt Ziel und Zähler. `flash` = neues Ziel, es blendet frisch ein.
func set_goal(text: String, counter: String, flash := false) -> void:
	if text != goal_label.text or flash:
		goal_label.text = text
		goal_rich.text = "[center]%s[/center]" % UiStyle.colorize(text, words)
		_fade.poke()
		if flash:
			goal_rich.modulate.a = 0.0
	set_counter(counter)


func set_counter(counter: String) -> void:
	if counter != counter_label.text and not counter.contains(":"):
		_fade.poke(4.0)
	counter_label.text = counter
	counter_label.visible = counter != ""
	counter_label.add_theme_color_override("font_color", UiStyle.DANGER if _seconds(counter) in range(0, 16) else UiStyle.WHITE)


static func _seconds(counter: String) -> int:
	var p := counter.split(":")
	return int(p[0]) * 60 + int(p[1]) if p.size() == 2 else -1


## Das eben erledigte Ziel bleibt kurz mit Haken stehen.
func show_done(text: String) -> void:
	done_label.text = text
	done_row.visible = true
	done_row.modulate.a = 1.0
	if _done_tween:
		_done_tween.kill()
	_done_tween = create_tween()
	_done_tween.tween_interval(1.8)
	_done_tween.tween_property(done_row, "modulate:a", 0.0, 0.6)
	_done_tween.tween_callback(func() -> void: done_row.visible = false)


func _process(delta: float) -> void:
	if visible:
		_fade.tick(delta, hud != null and (hud.show_all or Input.is_action_pressed("hud_all")))


## Belegte Fläche auf dem Bild (nur, was wirklich zu sehen ist).
func area() -> Rect2:
	if not is_visible_in_tree():
		return Rect2()
	var out := Rect2()
	var parts: Array = []
	if done_row.visible:
		parts.append(done_row.get_global_rect())
	if counter_label.visible:
		var r := counter_label.get_global_rect()
		var w := UiStyle.text_width(counter_label.text, 34, UiStyle.F.NUM)
		parts.append(Rect2(r.get_center().x - w * 0.5, r.position.y, w, r.size.y))
	if goal_rich.modulate.a > 0.02:
		parts.append(goal_rich.get_global_rect())
	for r in parts:
		out = r if out.size.x == 0.0 else out.merge(r)
	return out
