class_name ActionsHud
extends CanvasLayer
## Anzeige des Systems „Aktionen“ im Glas-Look (Auftrag 55, Strang `actions`), eigene Ebene über dem Bestand-HUD:
##  * Balken in der Bildmitte („Ausrauben“, „Taschen durchsuchen“, „Wurf“, „Schlag“), darunter eine Tastenzeile
##  * Ausdauerbalken unten links, nur sichtbar, solange er gebraucht wurde oder nicht voll ist
##  * Zeile unten in der Mitte für das, was man in der Hand hat („Flasche · 3 Stück“)

var panel: PanelContainer
var title: Label
var bar: ProgressBar
var keys: Label
var stamina_panel: PanelContainer
var stamina_bar: ProgressBar
var held_label: Label
var hint: Label
var _bar_color := Color(0, 0, 0, 0)
var _stamina_idle := 99.0


func setup() -> void:
	layer = 13
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel = Glass.panel(Glass.BG_STRONG, 12, 14)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	title = Glass.label("", 18)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar = Glass.bar(260, 10, Glass.MONEY_DIRTY)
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
	panel.offset_top -= 150.0
	panel.offset_bottom -= 150.0
	panel.visible = false
	# Ausdauer: klein, unten links über dem Bestand (Geld, Ware, Gesundheit)
	stamina_panel = Glass.panel(Glass.BG, 8, 6)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 3)
	sv.add_child(Glass.label("AUSDAUER", 11, Glass.DIM))
	stamina_bar = Glass.bar(120, 6, Glass.ACCENT)
	sv.add_child(stamina_bar)
	stamina_panel.add_child(sv)
	add_child(stamina_panel)
	stamina_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE)
	stamina_panel.offset_left += 18.0
	stamina_panel.offset_right += 18.0
	stamina_panel.offset_top -= 150.0
	stamina_panel.offset_bottom -= 150.0
	stamina_panel.visible = false
	held_label = Glass.label("", 14, Glass.DIM)
	held_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	held_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	held_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	held_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	held_label.offset_top -= 96.0
	held_label.offset_bottom -= 96.0
	held_label.visible = false
	add_child(held_label)
	hint = Glass.label("", 16)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint.offset_top += 46.0
	hint.offset_bottom += 46.0
	hint.visible = false
	add_child(hint)


## Balken in der Bildmitte; `value` 0..1.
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


## Ausdauer 0..1; `used` setzt die Sichtbarkeit zurück (zuletzt gebraucht). Blendet aus, wenn lange voll.
func set_stamina(frac: float, used: bool, delta: float) -> void:
	_stamina_idle = 0.0 if (used or frac < 0.999) else _stamina_idle + delta
	stamina_panel.visible = _stamina_idle < ActionsBalance.BAR_FADE
	stamina_bar.value = clampf(frac, 0.0, 1.0) * 100.0
	Glass.set_bar_color(stamina_bar, Glass.DANGER if frac < ActionsBalance.STAMINA_EMPTY_BLOCK / ActionsBalance.STAMINA_MAX else Glass.ACCENT)


func set_held(text: String) -> void:
	held_label.visible = text != ""
	held_label.text = text


## Hinweiszeile unter dem Fadenkreuz („E  Ausrauben“).
func set_hint(text: String) -> void:
	hint.visible = text != ""
	hint.text = text
