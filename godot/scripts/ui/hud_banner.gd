class_name HudBanner
extends Control
## Ereignis-Band über die ganze Breite (Auftrag 56, Strang hud): Auftrag beginnt, Auftrag erledigt, verhaftet, gestorben. Ein dunkler,
## seitlich auslaufender Streifen mit dünnen Linien im Verlauf von Petrol zu Messing, darauf ein großer kursiver Titel, darunter eine Zeile.
## Nacheinander gemeldete Ereignisse warten.

const HEIGHT := 168.0
const STRENGTH := {"start": 0.5, "success": 0.62, "fail": 0.66, "arrest": 0.75, "death": 0.75}

var title := ""
var sub := ""
var detail := ""
var accent := UiStyle.MISSION
var strength := 0.6
var progress := 0.0                  # 0 zu, 1 offen
var _tween: Tween
var _queue: Array = []
var _busy := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	visible = false


func _ready() -> void:
	anchor_left = 0.0
	anchor_right = 1.0
	anchor_top = 0.3
	anchor_bottom = 0.3
	offset_left = 0
	offset_right = 0
	offset_top = -HEIGHT * 0.5
	offset_bottom = HEIGHT * 0.5


func set_progress(v: float) -> void:
	progress = v
	queue_redraw()


## `style`: start, success, fail, arrest, death. `hold` Sekunden offen; 0 = bleibt, bis `close` kommt.
func play(style: String, big: String, line := "", extra := "", hold := 3.4) -> void:
	if _busy and hold > 0.0:
		_queue.append([style, big, line, extra, hold])
		return
	_busy = true
	accent = UiStyle.LAW if style == "arrest" else (UiStyle.DANGER if style in ["fail", "death"] else UiStyle.MISSION)
	strength = STRENGTH.get(style, STRENGTH["start"])
	title = big.to_upper()
	sub = line
	detail = extra
	visible = true
	modulate.a = 1.0
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(set_progress, 0.0, 1.0, 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if hold > 0.0:
		_tween.tween_interval(hold)
		_tween.tween_property(self, "modulate:a", 0.0, 0.5)
		_tween.tween_callback(_done)


func close(time := 0.6) -> void:
	if not _busy:
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, time)
	_tween.tween_callback(_done)


func _done() -> void:
	visible = false
	_busy = false
	if not _queue.is_empty():
		var n: Array = _queue.pop_front()
		play(n[0], n[1], n[2], n[3], n[4])


func _draw() -> void:
	var w := size.x
	var c := w * 0.5
	var h := size.y * lerpf(0.35, 1.0, progress)
	var top := size.y * 0.5 - h * 0.5
	var none := Color(UiStyle.INK, 0.0)
	var dark := Color(UiStyle.INK.lerp(Color(accent, 1.0), 0.06), strength * progress)
	for side in 2:
		var x0 := 0.0 if side == 0 else w
		var x1 := w * 0.34 if side == 0 else w * 0.66
		draw_polygon(PackedVector2Array([Vector2(x0, top), Vector2(x1, top), Vector2(x1, top + h), Vector2(x0, top + h)]), PackedColorArray([none, dark, dark, none]))
	draw_rect(Rect2(w * 0.34, top, w * 0.32, h), dark)
	# Linien oben und unten: Verlauf von Petrol zu Messing, bei Gefahr und Polizei die Farbe des Ereignisses
	var span := w * 0.36 * progress
	for y in [top, top + h - 2.0]:
		for i in 24:
			var a := float(i) / 24.0
			var b := float(i + 1) / 24.0
			var col := (UiStyle.ramp(a) if accent == UiStyle.MISSION else accent)
			col.a = sin(a * PI) * 0.95 + 0.05
			draw_rect(Rect2(c - span + a * span * 2.0, y, (b - a) * span * 2.0 + 0.5, 2.0), col)
	if progress < 0.3:
		return
	var alpha := clampf((progress - 0.3) / 0.6, 0.0, 1.0)
	var slide := (1.0 - alpha) * 40.0
	var fs := 74
	while UiStyle.text_width(title, fs, UiStyle.F.TITLE) > w * 0.7 and fs > 40:
		fs -= 4
	var y0 := size.y * 0.5 + (fs * 0.33 if sub == "" and detail == "" else fs * 0.08)
	UiStyle.draw_text(self, Vector2(c - slide, y0), title, fs, Color(accent.lerp(Color.WHITE, 0.12), alpha), UiStyle.F.TITLE, HORIZONTAL_ALIGNMENT_CENTER)
	if sub != "":
		UiStyle.draw_text(self, Vector2(c + slide, y0 + 34), sub, 26, Color(UiStyle.WHITE, alpha), UiStyle.F.BOLD, HORIZONTAL_ALIGNMENT_CENTER)
	if detail != "":
		UiStyle.draw_text(self, Vector2(c + slide, y0 + (62 if sub != "" else 34)), detail, 21, Color(UiStyle.DIM, alpha * 0.85), UiStyle.F.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
