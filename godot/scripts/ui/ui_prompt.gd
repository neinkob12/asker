class_name UiPrompt
extends Control
## Taste mit Text („E  Ansprechen“), frei auf dem Bild (Auftrag 56, Strang hud). `text` ist der ganze Hinweis; beginnt er mit einer Taste
## und zwei Leerzeichen, steht die Taste in einer kleinen hellen Kappe. Zeichnet nur bei Änderungen neu.
## Mittelpunkt der Zeile ist der Ursprung des Knotens (`centered`) oder die Kappe sitzt auf dem Ursprung.

const SIZE := 20
const CAP := 26.0

var text := "":
	set(v):
		if v != text:
			text = v
			_parse()
var centered := true
var key := ""
var body := ""
var color := UiStyle.WHITE

static var _rx: RegEx


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _parse() -> void:
	if _rx == null:
		_rx = RegEx.create_from_string("^([A-ZÄÖÜ0-9]|Tab|Esc|Enter|Alt|Umschalt|Leertaste)\\s{2,}(.+)$")
	var m := _rx.search(text)
	key = m.get_string(1) if m != null else ""
	body = m.get_string(2) if m != null else text
	queue_redraw()


func cap_width() -> float:
	return 0.0 if key == "" else maxf(CAP, UiStyle.text_width(key, 17, UiStyle.F.NUM) + 14.0)


func text_size() -> Vector2:
	if text == "":
		return Vector2.ZERO
	return Vector2(cap_width() + (9.0 if key != "" else 0.0) + UiStyle.text_width(body, SIZE, UiStyle.F.BOLD), CAP + 4.0)


## Belegte Fläche auf dem Bild (für die Überlappungs-Prüfung).
func area() -> Rect2:
	var s := text_size()
	var o := global_position
	return Rect2(o - Vector2(s.x * 0.5 if centered else cap_width() * 0.5, s.y * 0.5), s)


func _draw() -> void:
	if text == "":
		return
	var x := -text_size().x * 0.5 if centered else -cap_width() * 0.5
	if key != "":
		draw_key(self, Vector2(x, -CAP * 0.5), key)
		x += cap_width() + 9.0
	UiStyle.draw_text(self, Vector2(x, 7.0), body, SIZE, color, UiStyle.F.BOLD)


## Tastenkappe: helles, unten rechts abgeschrägtes Feld mit dunklem Buchstaben. Gibt die Breite zurück.
static func draw_key(ci: CanvasItem, at: Vector2, k: String, h := CAP) -> float:
	var fs := int(h * 0.68)
	var w := maxf(h, UiStyle.text_width(k, fs, UiStyle.F.NUM) + h * 0.54)
	var c := h * 0.24
	var pts := PackedVector2Array([at, at + Vector2(w, 0), at + Vector2(w, h - c), at + Vector2(w - c, h), at + Vector2(0, h)])
	var sh := PackedVector2Array()
	for p in pts:
		sh.append(p + Vector2(1.5, 2.5))
	ci.draw_colored_polygon(sh, Color(UiStyle.INK, 0.6))
	ci.draw_colored_polygon(pts, UiStyle.WHITE)
	var f := UiStyle.font(UiStyle.F.NUM)
	ci.draw_string(f, at + Vector2((w - UiStyle.text_width(k, fs, UiStyle.F.NUM)) * 0.5, h * 0.5 + fs * 0.35), k, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiStyle.INK)
	return w
