class_name WheelView
extends Control
## Zeichnet das Auswahlrad (Auftrag 56, Strang hud). Umriss und Zier liefert die gewählte Form (`WheelForm`, Ordner wheel_forms/), die Farbe
## die Farbwelt (`UiStyle`). Das gewählte Fach rückt heraus und bekommt die Akzentfarbe; in der Mitte stehen Name, Munition und Werte.

const PUSH := 9.0                        # so weit rückt das gewählte Fach heraus

static var form_id := WheelForm.DEFAULT

var sys: Node
var shown := 0.0                         # 0 zu, 1 offen
var _want := false
var _push: Array = []                    # je Fach, wie weit es herausgerückt ist
var _t := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func show_wheel(on: bool) -> void:
	_want = on
	if on:
		visible = true
		_push.resize(sys.groups.size())
		_push.fill(0.0)


func tick(real: float) -> void:
	if not visible:
		return
	_t += real
	shown = move_toward(shown, 1.0 if _want else 0.0, real * (9.0 if _want else 12.0))
	for i in _push.size():
		_push[i] = lerpf(_push[i], 1.0 if i == sys.picked else 0.0, clampf(real * 18.0, 0.0, 1.0))
	if shown <= 0.0 and not _want:
		visible = false
	queue_redraw()


func form() -> WheelForm:
	return WheelForm.get_form(form_id)


func radius() -> float:
	return form().tip + PUSH + 3.0


## Belegte Fläche (für die Prüfung).
func area() -> Rect2:
	return Rect2(size * 0.5 - Vector2.ONE * radius(), Vector2.ONE * radius() * 2.0)


func _draw() -> void:
	if sys == null or sys.groups.is_empty():
		return
	var f := form()
	var ease_in := 1.0 - pow(1.0 - shown, 3.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiStyle.INK, 0.5 * ease_in))
	var c := size * 0.5
	var k := lerpf(0.86, 1.0, ease_in)
	draw_circle(c, (f.inner - 5.0) * k, Color(UiStyle.INK, 0.62 * ease_in), true, -1.0, true)
	if f.frame_mesh() != null:
		draw_mesh(f.frame_mesh(), null, Transform2D(0.0, Vector2(k, k), 0.0, c), Color(1, 1, 1, 0.22 * ease_in))
	var n: int = sys.groups.size()
	var on_fill := UiStyle.WHITE if UiStyle.palette == UiPalettes.DEFAULT else UiStyle.on(UiStyle.ACCENT)
	for i in n:
		var g: Dictionary = sys.groups[i]
		var items: Array = g["items"]
		var sel: bool = i == sys.picked
		var seg := f.segment(i, n)
		var mid: float = seg["mid"]
		var cc := c + Vector2.from_angle(mid) * float(_push[i]) * PUSH
		var empty := items.is_empty()
		draw_set_transform(cc, 0.0, Vector2(k, k))
		if sel and not empty:
			draw_polygon(seg["points"], _fill(seg["points"], ease_in))
		else:
			draw_colored_polygon(seg["points"], Color(UiStyle.INK, (0.45 if empty else 0.78) * ease_in))
		if sel:
			if seg["zier"] != null:
				draw_mesh(seg["zier"], null, Transform2D.IDENTITY, Color(on_fill, 0.4 * ease_in) if not empty else Color(1, 1, 1, 0.12 * ease_in))
			draw_mesh(seg["edge"], null, Transform2D.IDENTITY, Color(1, 1, 1, 0.8 * ease_in))
		else:
			draw_mesh(seg["all"], null, Transform2D.IDENTITY, Color(1, 1, 1, (0.1 if empty else 0.19) * ease_in))
		draw_set_transform(Vector2.ZERO)
		var at := cc + Vector2.from_angle(mid) * f.item_r * k
		if empty:
			HudIcons.draw(self, String(g["icon"]), at, 38.0, Color(1, 1, 1, 0.16 * ease_in), 0.0)
			continue
		var it: Dictionary = items[sys.index_of(i)]
		var tone := Color(on_fill if sel else Color.WHITE, ease_in * (1.0 if bool(it.get("ok", true)) else (0.35 if not sel else 0.5)))
		_draw_item(it, at - Vector2(0, 8 if it.has("count") or items.size() > 1 else 0), tone)
		if it.has("count"):
			UiStyle.draw_text(self, at + Vector2(0, 33), String(it["count"]).replace(" / ", "/"), 19, tone, UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		if items.size() > 1:
			_pips(at + Vector2(0, 46 if it.has("count") else 34), items.size(), sys.index_of(i), tone)
	_draw_center(c, ease_in)


## Füllung des gewählten Fachs: im alten Look der Verlauf über das ganze Rad, sonst die Akzentfarbe, zur Mitte hin etwas dunkler.
func _fill(pts: PackedVector2Array, alpha: float) -> PackedColorArray:
	var f := form()
	var cols := PackedColorArray()
	for p in pts:
		if UiStyle.palette == UiPalettes.DEFAULT:
			cols.append(Color(UiStyle.ramp(0.25 + 0.75 * clampf((p.x + f.outer) / (f.outer * 2.0), 0.0, 1.0)).lerp(UiStyle.INK, 0.12), 0.96 * alpha))
		else:
			cols.append(Color(UiStyle.ACCENT.darkened(0.16 * (1.0 - smoothstep(f.inner, f.tip, p.length()))), 0.97 * alpha))
	return cols


func _draw_item(it: Dictionary, at: Vector2, tone: Color) -> void:
	var box := Rect2(at - Vector2(48, 26), Vector2(96, 52))
	var dark := 0.5 if tone.get_luminance() > 0.4 else 0.0          # dunkle Zeichen auf heller Fläche brauchen keinen Schatten
	if it.has("shape") and HudIcons.draw_shape(self, it["shape"], box, tone, 0.0, dark):
		return
	if it.has("weapon"):
		var small := String(it.get("group", "")) == "handgun"
		if HudIcons.draw_weapon(self, String(it["weapon"]), box.grow(-10.0) if small else box, tone, -0.22 if String(it.get("group", "")) == "melee" else 0.0, dark):
			return
	HudIcons.draw(self, String(it.get("icon", "box")), at, 48.0, tone, dark * 1.1)


## Kleine Rauten: wie viele Einträge im Fach liegen.
func _pips(at: Vector2, count: int, index: int, tone: Color) -> void:
	for i in count:
		var p := at + Vector2((i - (count - 1) * 0.5) * 12.0, 0)
		var r := 4.2 if i == index else 3.0
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)]), Color(tone, tone.a * (1.0 if i == index else 0.45)))


func _draw_center(c: Vector2, alpha: float) -> void:
	var it: Dictionary = sys.selected()
	var inner := form().inner
	var white := Color(UiStyle.WHITE, alpha)
	if it.is_empty():
		var g: Dictionary = sys.groups[sys.picked]
		UiStyle.draw_text(self, c + Vector2(0, -2), String(g["name"]).to_upper(), 27, Color(UiStyle.DIM, 0.8 * alpha), UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		UiStyle.draw_text(self, c + Vector2(0, 24), "nichts dabei", 18, Color(UiStyle.DIM, 0.6 * alpha), UiStyle.F.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var ok := bool(it.get("ok", true))
	var fs := 36
	var title := String(it["name"]).to_upper()
	while UiStyle.text_width(title, fs, UiStyle.F.NUM) > inner * 1.72 and fs > 20:
		fs -= 2
	var stats: Array = it.get("stats", [])
	var y := c.y - (58.0 if not stats.is_empty() else 12.0)
	UiStyle.draw_text(self, Vector2(c.x, y), title, fs, white, UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	var count := String(it.get("count", ""))
	if count.contains(" / "):
		var p := count.split(" / ")
		var w0 := UiStyle.text_width(p[0], 44, UiStyle.F.NUM)
		var w1 := UiStyle.text_width(p[1], 25, UiStyle.F.NUM_MEDIUM)
		var x := c.x - (w0 + w1 + 9.0) * 0.5
		UiStyle.draw_text(self, Vector2(x, y + 44), p[0], 44, Color(UiStyle.DANGER if int(p[0]) == 0 else UiStyle.WHITE, alpha), UiStyle.F.NUM)
		UiStyle.draw_text(self, Vector2(x + w0 + 9.0, y + 44), p[1], 25, Color(UiStyle.DIM, 0.75 * alpha), UiStyle.F.NUM_MEDIUM)
	elif count != "":
		UiStyle.draw_text(self, Vector2(c.x, y + 40), count, 36, white, UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	if stats.is_empty():
		var line := String(it.get("text", "")) if ok else String(it.get("why", ""))
		_wrapped(line, Vector2(c.x, y + (66.0 if count != "" else 28.0)), inner * 1.55, Color(UiStyle.DIM if ok else UiStyle.DANGER, 0.8 * alpha))
		return
	var by := y + (64.0 if count != "" else 24.0)
	for s in stats:
		UiStyle.draw_text(self, Vector2(c.x - 12, by + 8), String(s[0]), 17, Color(UiStyle.DIM, 0.85 * alpha), UiStyle.F.BOLD, HORIZONTAL_ALIGNMENT_RIGHT)
		UiStyle.draw_bar(self, Rect2(c.x, by - 1, 82, 6), clampf(float(s[1]), 0.03, 1.0), white)
		by += 21.0
	if not ok:
		_wrapped(String(it.get("why", "")), Vector2(c.x, by + 12), inner * 1.3, Color(UiStyle.DANGER, alpha))


## Bis zu drei kurze Zeilen, mittig.
func _wrapped(line: String, at: Vector2, width: float, color: Color) -> void:
	var row := ""
	var rows: Array = []
	for w in line.split(" "):
		if row != "" and UiStyle.text_width(row + " " + w, 18) > width:
			rows.append(row)
			row = w
		else:
			row = w if row == "" else row + " " + w
	rows.append(row)
	for i in mini(rows.size(), 3):
		UiStyle.draw_text(self, at + Vector2(0, i * 21.0), rows[i], 18, color, UiStyle.F.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
