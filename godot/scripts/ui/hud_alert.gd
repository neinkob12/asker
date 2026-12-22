class_name HudAlert
extends Control
## Warnung oben in der Mitte (Auftrag 56, Strang hud), für Augenblicke, in denen Sekunden zählen („Motor brennt“): großer kursiver Titel
## mit Zeichen, daneben die Sekunden, darunter die Taste. Kein Kasten; das Zeichen pulst. `text` setzt nur den Titel, `warn` alles.

const TITLE := 40
const TOP := 84.0

var title := ""
var icon := "fire"
var key_text := ""                     # „E  Aussteigen“ (Taste, zwei Leerzeichen, Wirkung)
var seconds := -1                      # unter 0: keine Zahl
var text: String:                      # alles in einer Zeile (für Prüfungen)
	get:
		return "%s %s %s" % [title.to_upper(), key_text, "" if seconds < 0 else "%d s" % seconds]
var _beat := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_top = TOP
	visible = false
	add_to_group("hud_area")
	set_meta("area_name", "Warnung")


func warn(big: String, key := "", left := -1, sign_name := "fire") -> void:
	if visible and big == title and key == key_text and left == seconds and sign_name == icon:
		return
	title = big
	key_text = key
	seconds = left
	icon = sign_name
	visible = true
	queue_redraw()


func off() -> void:
	visible = false


func _process(_delta: float) -> void:
	if not visible:
		return
	var b := int(Time.get_ticks_msec() / 260.0) % 2
	if b != _beat:
		_beat = b
		queue_redraw()


func _width() -> float:
	return 44.0 + UiStyle.text_width(title.to_upper(), TITLE, UiStyle.F.TITLE) + (0.0 if seconds < 0 else 20.0 + UiStyle.text_width("99", 48, UiStyle.F.NUM))


func area() -> Rect2:
	return Rect2(global_position + Vector2(-_width() * 0.5, 0), Vector2(_width(), 44.0 if key_text == "" else 78.0))


func _draw() -> void:
	var w := _width()
	var x := -w * 0.5
	HudIcons.draw(self, icon, Vector2(x + 16.0, 24.0), 36.0, UiStyle.ORANGE if _beat == 0 else UiStyle.DANGER)
	x += 44.0
	UiStyle.draw_text(self, Vector2(x, 39.0), title.to_upper(), TITLE, UiStyle.WHITE, UiStyle.F.TITLE)
	if seconds >= 0:
		UiStyle.draw_text(self, Vector2(w * 0.5, 39.0), str(seconds), 48, UiStyle.DANGER if seconds <= 3 else UiStyle.ORANGE, UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	if key_text != "":
		var parts := key_text.split("  ", false, 1)
		var kw := maxf(UiPrompt.CAP, UiStyle.text_width(parts[0], 17, UiStyle.F.NUM) + 14.0)
		var total := kw + 9.0 + UiStyle.text_width(parts[1], 20, UiStyle.F.BOLD)
		UiPrompt.draw_key(self, Vector2(-total * 0.5, 52.0), parts[0])
		UiStyle.draw_text(self, Vector2(-total * 0.5 + kw + 9.0, 72.0), parts[1], 20, UiStyle.WHITE, UiStyle.F.BOLD)
