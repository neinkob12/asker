class_name ActionsHud
extends CanvasLayer
## Anzeige des Systems „Aktionen“ (Auftrag 55, Aussehen neu mit 56), eigene Ebene über dem Bestand-HUD:
##  * Balken in der Bildmitte („Ausrauben“, „Taschen durchsuchen“, „Wurf“, „Schlag“), darunter eine Tastenzeile
##  * Ausdauer: der Balken neben der Gesundheit unter der Karte (`Hud.set_stamina`)
##  * Zeile unten in der Mitte für das, was man in der Hand hat; der lange Text steht nur kurz, danach nichts (Taste Z holt ihn zurück)

const HELD_HOLD := 5.0

var panel: UiProgress
var held_label: Label
var hint: UiPrompt
var hud: Hud
var _held_fade: HudFade


func setup() -> void:
	layer = 13
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel = UiProgress.new(260.0)
	add_child(panel)
	panel.pin_center(150.0)
	held_label = UiStyle.text("", 18, UiStyle.WHITE, UiStyle.F.BOLD)
	held_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	held_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	held_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	held_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	held_label.offset_top -= 170.0
	held_label.offset_bottom -= 170.0
	held_label.visible = false
	add_child(held_label)
	_held_fade = HudFade.new(held_label, HELD_HOLD)
	_held_fade.hide_when_gone = false
	hint = UiPrompt.new()
	hint.set_anchors_preset(Control.PRESET_CENTER)
	hint.offset_top = 96.0
	hint.offset_bottom = 96.0
	hint.visible = false
	add_child(hint)


func _process(delta: float) -> void:
	if hint.visible:                                 # steht am Gegenstand schon ein Hinweis („E  Einsteigen“), rückt dieser darunter
		var under := hud != null and hud.prompt.visible and hud.prompt.text != ""
		hint.global_position = hud.prompt.position + Vector2(0, 34) if under else get_viewport().get_visible_rect().size * 0.5 + Vector2(0, 96)
	_held_fade.tick(delta, hud != null and (hud.show_all or Input.is_action_pressed("hud_all")))


## Balken in der Bildmitte; `value` 0..1.
func set_bar(active: bool, text := "", value := 0.0, key_text := "", color: Color = Glass.MONEY_DIRTY) -> void:
	panel.visible = active
	if active:
		panel.show_value(text, value, key_text, color)


## Ausdauer 0..1, gezeigt am Balken unter der Karte.
func set_stamina(frac: float, _used: bool, _delta: float) -> void:
	if hud != null:
		hud.set_stamina(frac)


func set_held(text: String) -> void:
	if text == held_label.text and held_label.visible == (text != ""):
		return
	held_label.visible = text != ""
	held_label.text = text
	_held_fade.poke()


## Hinweiszeile unter dem Fadenkreuz („E  Ausrauben“).
func set_hint(text: String) -> void:
	hint.visible = text != ""
	hint.text = text
