class_name Hud
extends CanvasLayer
## Die Anzeige auf dem Bildschirm (Auftrag 56, Strang hud: neu im Stil großer Action-Spiele, Beschreibung in godot/docs/hud.md). Keine
## Kästen: Schrift und Symbole stehen frei auf dem Bild. Dauerhaft steht nur unten links die Karte mit Uhr und Gesundheit, alles
## andere kommt bei Bedarf und blendet weich aus; Taste Z (halten) zeigt alles.
##
## Plätze: unten links `slot_minimap` (die Karte des Gerüsts), darüber Uhr und Straße, darüber die Mitteilungen; unten in der Mitte
## `slot_bottom_center` (Ziel, Untertitel); über der Uhr `slot_feed` (Bestellungen); oben links `slot_top_left` (Hinweise); oben rechts die Sterne der Fahndung, darunter Geld,
## Ware, Joints und `slot_top_right` (FPS); unten rechts Waffe und Tacho; in der Mitte das Band für Ereignisse (`banner`).

const MAP_SIZE := Vector2(300, 186)
const BOTTOM_WIDTH := 600.0             # Breite der Mitte unten (Untertitel, Ziel)
const COLUMN := 300.0                 # Breite der Spalten links und rechts
const BASE := Vector2(1600, 900)      # für dieses Bild sind alle Größen gezeichnet; andere Fenster skalieren
const SCALE_MIN := 0.7
const PLACE_HOLD := 6.0
const CAR_HINT_HOLD := 4.0            # „E Aussteigen“ steht nur kurz nach dem Einsteigen

var clock_label: Label
var weekday_label: Label
var hint_label: Label                 # unsichtbar, hält den rohen Text; gezeichnet wird `prompt`
var prompt: UiPrompt
var speed_label: Label                # unsichtbar, hält den rohen Text; gezeichnet wird `speedo`
var speedo: HudSpeedo
var slot_switches: HudSwitches
var help_label: Label
var help_panel: PanelContainer
var fps_label: Label
var slot_top_left: VBoxContainer      # oben links: Hinweise der ersten Minuten
var slot_top_right: VBoxContainer     # oben rechts, unter dem Geld: FPS-Anzeige (F3)
var slot_feed: VBoxContainer          # über Uhr und Karte: laufende Dinge mit Restzeit (Bestellungen)
var slot_minimap: Control             # unten links: Minikarte
var slot_bottom_center: VBoxContainer # unten in der Mitte: Untertitel und Ziel der Mission
var right_column: VBoxContainer
var clean_label: Label
var dirty_label: Label
var goods_label: Label
var joint_label: Label
var money_clean: HudMoney
var money_dirty: HudMoney
var count_goods: HudCount
var count_joints: HudCount
var place_label: Label
var attention_row: HBoxContainer
var attention_bar: ProgressBar
var attention_label: Label
var health_panel: HudVitals
var health_bar: HudVitals
var vitals: HudVitals
var crosshair: Control
var toasts: VBoxContainer
var subtitle: RichTextLabel
var tip_panel: PanelContainer
var tip_label: Label
var tip_count: Label
var banner: HudBanner
var fade_rect: ColorRect
var fade_label: Label
var fade_banner: HudBanner
var gray_rect: ColorRect
var gray_mat: ShaderMaterial
var flash_rect: ColorRect
var down_panel: Control
var down_joint_label: UiPrompt
var down_give_label: UiPrompt
var down_bar: ProgressBar
var show_help := false
var show_all := false                 # Taste Z gehalten (oder von einem Prüfskript gesetzt)
var gray_amount := 0.0
var wanted := 0
var ui_scale := 1.0
var quiet := false                    # Rad offen oder Schwarzblende: Tastenhinweise schweigen
var _wheel_open := false
var user_scale := 1.0                 # Größe der Anzeigen (Pausenmenü)
var _pulse := 0.0
var _flash := 0.0
var _fade_tween: Tween
var side := 0.0                       # so viel ist rechts gerade vom Handy verdeckt (gleitet)
var _side_goal := 0.0
var _place_fade: HudFade
var _attention_fade: HudFade
var _speed_fade: HudFade
var _hint_age := 0.0
var _hint_text := ""
var _sub_left := 0.0
var _room := BOTTOM_WIDTH
var _attention_seen := 0.0
var _host: Node

static var _money_rx: RegEx
static var _speech_rx: RegEx

const GRAY_SHADER := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, amount * 2.5).rgb;
	float g = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 grey = vec3(g) * vec3(0.62, 0.5, 0.56);
	float v = smoothstep(0.95, 0.25, distance(SCREEN_UV, vec2(0.5)));
	COLOR = vec4(mix(c, grey * mix(0.35, 1.0, v), amount), 1.0);
}
"""


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_host = get_parent()
	if _money_rx == null:
		_money_rx = RegEx.create_from_string("^[+−-]?\\d[\\d.]* €$")
		_speech_rx = RegEx.create_from_string("^([^:„]{2,28}): „(.*)“$")
	fit_scale()
	get_tree().root.size_changed.connect(fit_scale)
	_build_gray()
	_build_left()
	_build_right()
	_build_center()
	_build_tip()
	_build_down()
	_build_fade()
	GameState.changed.connect(refresh)
	GameState.toast.connect(toast)
	Events.on("wanted_level", _on_wanted)
	Events.on("phone_opened", _on_phone_opened)
	Events.on("wheel_opened", _on_wheel.bind(true))
	Events.on("wheel_closed", _on_wheel.bind(false))
	Events.on("phone_closed", _on_phone_closed)
	Controls.add_key("hud_all", KEY_Z, "Z  halten: alle Anzeigen zeigen (Geld, Ware, Ort)")
	refresh()


func _exit_tree() -> void:
	Events.off("wanted_level", _on_wanted)
	Events.off("phone_opened", _on_phone_opened)
	Events.off("wheel_opened", _on_wheel.bind(true))
	Events.off("wheel_closed", _on_wheel.bind(false))
	Events.off("phone_closed", _on_phone_closed)


# --- Größe ---

## Alle Anzeigen sind für 1600 × 900 gezeichnet; das Fenster skaliert sie (Schrift bleibt scharf). Schmale Seite entscheidet, auf
## 21:9 wächst also nur der Abstand in der Mitte.
func fit_scale() -> void:
	var root := get_tree().root
	var px := Vector2(root.size)
	ui_scale = clampf(minf(px.x / BASE.x, px.y / BASE.y), SCALE_MIN, 4.0) * user_scale
	if not is_equal_approx(root.content_scale_factor, ui_scale):
		root.content_scale_factor = ui_scale


func set_user_scale(v: float) -> void:
	user_scale = clampf(v, 0.8, 1.25)
	fit_scale()


# --- Aufbau ---

## Feld an eine Ecke oder Kante heften; wächst vom Rand weg, wenn der Inhalt größer wird.
func _pin(c: Control, preset: int, margin_x: float, margin_y: float) -> void:
	add_child(c)
	c.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	var right := preset in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_CENTER_RIGHT]
	var bottom := preset in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_CENTER_BOTTOM]
	var hcenter := preset in [Control.PRESET_CENTER_TOP, Control.PRESET_CENTER_BOTTOM, Control.PRESET_CENTER]
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH if hcenter else (Control.GROW_DIRECTION_BEGIN if right else Control.GROW_DIRECTION_END)
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN if bottom else (Control.GROW_DIRECTION_BOTH if preset == Control.PRESET_CENTER else Control.GROW_DIRECTION_END)
	var dx := -margin_x if right else margin_x
	var dy := -margin_y if bottom else margin_y
	c.offset_left += dx
	c.offset_right += dx
	c.offset_top += dy
	c.offset_bottom += dy


func _full(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _column(sep: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", sep)
	return v


func _build_gray() -> void:
	gray_rect = ColorRect.new()
	_full(gray_rect)
	var sh := Shader.new()
	sh.code = GRAY_SHADER
	gray_mat = ShaderMaterial.new()
	gray_mat.shader = sh
	gray_rect.material = gray_mat
	gray_rect.visible = false
	add_child(gray_rect)
	flash_rect = ColorRect.new()
	_full(flash_rect)
	flash_rect.color = Color(0.8, 0.05, 0.03, 0.0)
	flash_rect.visible = false
	add_child(flash_rect)


## Unten links, von unten: Gesundheit, Karte, Zeile mit Uhr und Straße, darüber die Mitteilungen (neueste unten).
func _build_left() -> void:
	var v := _column(0)
	v.alignment = BoxContainer.ALIGNMENT_END
	v.custom_minimum_size = Vector2(COLUMN, 0)
	toasts = _column(5)
	toasts.custom_minimum_size = Vector2(COLUMN, 0)
	v.add_child(toasts)
	slot_feed = _column(1)
	slot_feed.custom_minimum_size = Vector2(COLUMN, 0)
	v.add_child(slot_feed)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(gap)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 7)
	clock_label = UiStyle.text("18:40", 23, UiStyle.WHITE, UiStyle.F.NUM)
	weekday_label = UiStyle.text("Freitag", 16, UiStyle.DIM, UiStyle.F.NUM_MEDIUM)
	place_label = UiStyle.text("Chlodwigplatz", 19, UiStyle.WHITE, UiStyle.F.BOLD)
	place_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	place_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	place_label.clip_text = true
	place_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for l in [clock_label, weekday_label, place_label]:
		(l as Label).size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(l)
	v.add_child(row)
	slot_minimap = Control.new()
	slot_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot_minimap.custom_minimum_size = MAP_SIZE
	v.add_child(slot_minimap)
	vitals = HudVitals.new()
	vitals.custom_minimum_size = Vector2(COLUMN, 14)
	health_panel = vitals
	health_bar = vitals
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 5)
	gap2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(gap2)
	v.add_child(vitals)
	_pin(v, Control.PRESET_BOTTOM_LEFT, UiStyle.MARGIN, UiStyle.MARGIN - 6.0)
	_place_fade = HudFade.new(place_label, PLACE_HOLD, true)
	_place_fade.hide_when_gone = false


## Oben rechts, unter den Sternen der Fahndung: Aufmerksamkeit, Geld, Ware, Joints. Unten rechts der Tacho.
func _build_right() -> void:
	right_column = _column(2)
	right_column.custom_minimum_size = Vector2(COLUMN, 0)
	attention_row = HBoxContainer.new()
	attention_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	attention_row.alignment = BoxContainer.ALIGNMENT_END
	attention_row.add_theme_constant_override("separation", 8)
	attention_row.custom_minimum_size = Vector2(0, 30)
	attention_label = UiStyle.text("Aufmerksamkeit", 17, UiStyle.DIM, UiStyle.F.BOLD)
	attention_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	attention_bar = Glass.bar(110, 6, UiStyle.LAW)
	attention_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	attention_row.add_child(attention_label)
	attention_row.add_child(attention_bar)
	money_clean = HudMoney.new(UiStyle.CLEAN, "cash")
	money_dirty = HudMoney.new(UiStyle.DIRTY, "cash_dirty")
	count_goods = HudCount.new(UiStyle.GOODS, "leaf", " g")
	count_joints = HudCount.new(UiStyle.JOINT, "joint")
	slot_top_right = _column(6)
	for c in [attention_row, money_clean, money_dirty, count_goods, count_joints, slot_top_right]:
		right_column.add_child(c)
	_pin(right_column, Control.PRESET_TOP_RIGHT, UiStyle.MARGIN, UiStyle.MARGIN - 8.0)
	# Rohwerte als Text für Prüfungen und andere Systeme; sichtbar sind die Zähler darüber
	clean_label = Label.new()
	dirty_label = Label.new()
	goods_label = Label.new()
	joint_label = Label.new()
	for pair in [[money_clean, clean_label], [money_dirty, dirty_label], [count_goods, goods_label], [count_joints, joint_label]]:
		(pair[1] as Label).visible = false
		(pair[0] as Control).add_child(pair[1])
	_attention_fade = HudFade.new(attention_row, 5.0)
	fps_label = UiStyle.text("", 15, UiStyle.DIM)
	fps_label.custom_minimum_size = Vector2(COLUMN, 60)
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_label.visible = false
	slot_top_right.add_child(fps_label)
	speedo = HudSpeedo.new()
	_pin(speedo, Control.PRESET_BOTTOM_RIGHT, UiStyle.MARGIN, UiStyle.MARGIN - 6.0)
	slot_switches = HudSwitches.new()                     # Blaulicht und Sirene im geklauten Einsatzwagen
	_pin(slot_switches, Control.PRESET_BOTTOM_RIGHT, UiStyle.MARGIN + speedo.custom_minimum_size.x + 26.0, UiStyle.MARGIN - 4.0)
	speed_label = Label.new()
	speed_label.visible = false
	add_child(speed_label)
	_speed_fade = HudFade.new(speedo, 0.0)


func _build_center() -> void:
	crosshair = Control.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(crosshair)
	var dot := Control.new()
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.draw.connect(func() -> void:
		dot.draw_circle(Vector2.ZERO, 3.4, Color(UiStyle.INK, 0.5), true, -1.0, true)
		dot.draw_circle(Vector2.ZERO, 2.1, Color(1, 1, 1, 0.85), true, -1.0, true))
	crosshair.add_child(dot)
	hint_label = Label.new()
	hint_label.visible = false
	crosshair.add_child(hint_label)
	prompt = UiPrompt.new()
	add_child(prompt)
	slot_bottom_center = _column(8)
	slot_bottom_center.alignment = BoxContainer.ALIGNMENT_END
	slot_bottom_center.custom_minimum_size = Vector2(BOTTOM_WIDTH, 0)
	subtitle = rich(22)
	subtitle.visible = false
	slot_bottom_center.add_child(subtitle)
	_pin(slot_bottom_center, Control.PRESET_CENTER_BOTTOM, 0, UiStyle.MARGIN)
	banner = HudBanner.new()
	add_child(banner)


## Mittig gesetzter Text mit farbigen Wörtern (Ziel, Untertitel), Schatten wie bei `UiStyle.text`.
static func rich(size: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.add_theme_font_override("normal_font", UiStyle.font(UiStyle.F.BOLD))
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_color_override("default_color", UiStyle.WHITE)
	r.add_theme_color_override("font_shadow_color", Color(UiStyle.SHADE, 0.5))
	r.add_theme_color_override("font_outline_color", Color(UiStyle.SHADE, 0.72))
	r.add_theme_constant_override("outline_size", 5)
	r.add_theme_constant_override("shadow_offset_x", 1)
	r.add_theme_constant_override("shadow_offset_y", 2)
	r.add_theme_constant_override("shadow_outline_size", 6)
	return r


func _build_tip() -> void:
	slot_top_left = _column(8)
	_pin(slot_top_left, Control.PRESET_TOP_LEFT, UiStyle.MARGIN - 14.0, UiStyle.MARGIN - 8.0)
	tip_panel = PanelContainer.new()
	tip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := UiStyle.scrim("left", 0.72)
	s.content_margin_left = 16
	s.content_margin_right = 60
	s.content_margin_top = 11
	s.content_margin_bottom = 12
	tip_panel.add_theme_stylebox_override("panel", s)
	var v := _column(2)
	tip_count = UiStyle.text("", 15, UiStyle.SECOND, UiStyle.F.NUM_MEDIUM)
	tip_label = UiStyle.text("", 21, UiStyle.WHITE, UiStyle.F.BOLD)
	tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_label.custom_minimum_size = Vector2(360, 0)
	v.add_child(tip_count)
	v.add_child(tip_label)
	v.add_child(UiStyle.text("Ausschalten: Esc › Hinweise", 14, UiStyle.DIM))
	tip_panel.add_child(v)
	tip_panel.visible = false
	slot_top_left.add_child(tip_panel)
	# Tastenhilfe (H): links in der Mitte
	help_panel = PanelContainer.new()
	help_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hs := UiStyle.scrim("left", 0.78)
	hs.content_margin_left = 16
	hs.content_margin_right = 80
	hs.content_margin_top = 12
	hs.content_margin_bottom = 12
	help_panel.add_theme_stylebox_override("panel", hs)
	help_label = UiStyle.text("", 17)
	help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_label.custom_minimum_size = Vector2(560, 0)
	help_panel.add_child(help_label)
	help_panel.visible = false
	slot_top_left.add_child(help_panel)


func _build_down() -> void:
	var v := _column(14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var t := UiStyle.text("AM BODEN", 78, UiStyle.DANGER, UiStyle.F.TITLE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	down_joint_label = UiPrompt.new()
	down_give_label = UiPrompt.new()
	for p in [down_joint_label, down_give_label]:
		var holder := CenterContainer.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.custom_minimum_size = Vector2(420, 32)
		holder.add_child(p)
		v.add_child(holder)
	down_bar = Glass.bar(320, 5, UiStyle.DANGER)
	down_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(down_bar)
	down_panel = v
	_pin(v, Control.PRESET_CENTER, 0, 40)
	v.visible = false


func _build_fade() -> void:
	fade_rect = ColorRect.new()
	_full(fade_rect)
	fade_rect.color = Color(0, 0, 0, 0)
	add_child(fade_rect)
	fade_label = UiStyle.text("", 30, UiStyle.WHITE, UiStyle.F.BOLD)
	fade_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fade_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fade_label.modulate.a = 0.0
	fade_rect.add_child(fade_label)
	fade_banner = HudBanner.new()
	fade_rect.add_child(fade_banner)


# --- Werte ---

func refresh() -> void:
	if clean_label == null:
		return
	clean_label.text = Glass.euro(GameState.clean)
	dirty_label.text = Glass.euro(GameState.dirty)
	goods_label.text = "%d g" % GameState.total_grams()
	joint_label.text = str(GameState.joints)
	money_clean.set_value(GameState.clean)
	money_dirty.set_value(GameState.dirty)
	count_goods.set_value(GameState.total_grams())
	count_joints.set_value(GameState.joints)
	vitals.health = clampf(GameState.health / Balance.HEALTH_MAX, 0.0, 1.0)
	weekday_label.text = GameState.weekday_text()
	var a := GameState.attention
	attention_bar.value = a
	if absf(a - _attention_seen) > 4.0:
		if a > _attention_seen:
			_attention_fade.poke()
		_attention_seen = a
	var col := UiStyle.LAW.lerp(UiStyle.DIRTY, clampf(a / Balance.ATTENTION_ALERT, 0.0, 1.0))
	if a >= Balance.ATTENTION_ALERT:
		col = UiStyle.DANGER
	Glass.set_bar_color(attention_bar, col)


func set_clock(text: String) -> void:
	if clock_label.text != text:
		clock_label.text = text
		if weekday_label.text != GameState.weekday_text():
			weekday_label.text = GameState.weekday_text()
			_fit_place()


func set_hint(text: String) -> void:
	if text != hint_label.text:
		hint_label.text = text
		_hint_age = 0.0


## Tempo als Text („47 km/h“, beim Fahrrad „Gang 3/5   21 km/h“); leer = kein Fahrzeug.
func set_speed(text: String) -> void:
	if text == speed_label.text:
		return
	speed_label.text = text
	if text == "":
		return
	var parts := text.split("   ")
	var num := parts[parts.size() - 1]
	speedo.kmh = int(num)
	var extra := parts[0] if parts.size() > 1 else ""
	speedo.gear = extra.trim_prefix("Gang ") if extra.begins_with("Gang ") else ""
	speedo.battery = float(extra.trim_prefix("Akku ")) / 100.0 if extra.begins_with("Akku ") else -1.0


## Ausdauer 0 bis 1 (Balken neben der Gesundheit).
func set_stamina(frac: float) -> void:
	vitals.stamina = clampf(frac, 0.0, 1.0)


## Straße, in der der Spieler steht; ein neuer Name blendet ein.
func set_place(street: String) -> void:
	if street != "" and street != place_label.text:
		place_label.text = street
		_fit_place()
		_place_fade.poke()


## Auftrag 56: Lange Straßennamen passen in die Zeile über der Karte: erst kleiner, dann ohne Wochentag, zur Not mit Auslassung am Ende.
func _fit_place() -> void:
	var room := MAP_SIZE.x - UiStyle.text_width(clock_label.text, 23, UiStyle.F.NUM) - 10.0
	var with_day := room - UiStyle.text_width(weekday_label.text, 16, UiStyle.F.NUM_MEDIUM) - 7.0
	var px := 19
	while px > 16 and UiStyle.text_width(place_label.text, px, UiStyle.F.BOLD) > with_day:
		px -= 1
	weekday_label.visible = UiStyle.text_width(place_label.text, px, UiStyle.F.BOLD) <= with_day
	if not weekday_label.visible:
		px = 19
		while px > 14 and UiStyle.text_width(place_label.text, px, UiStyle.F.BOLD) > room:
			px -= 1
	place_label.add_theme_font_size_override("font_size", px)


func vehicle_mode() -> String:
	return String(_host.call("player_mode")) if _host != null and _host.has_method("player_mode") else ""


var right_extra := 0.0                   # was gerade noch über dem Tacho steht (Hinterrad-Anzeige, Auftrag 66)


## So hoch liegt über dem unteren Rand, was unten rechts schon belegt ist (die Waffe setzt sich darüber).
func right_lift() -> float:
	return UiStyle.MARGIN + (speedo.size.y + 6.0 if speedo.visible else 0.0) + right_extra


## Mitteilung über der Karte. Reine Geldbeträge zeigt der Geldzähler oben rechts, Gesagtes („Name: „…““) steht als Untertitel.
func toast(text: String, kind: String = "info") -> void:
	if _money_rx.search(text) != null:
		money_dirty.fade.poke()
		return
	var said := _speech_rx.search(text)
	if said != null:
		show_subtitle(said.get_string(1), said.get_string(2))
		return
	for old in toasts.get_children():                   # dieselbe Meldung noch einmal: die alte steht einfach länger
		if old.get_meta("text", "") == text and old.modulate.a > 0.5:
			toasts.move_child(old, -1)
			_toast_life(old as Control)
			return
	var t := HudToast.new(text, kind, COLUMN + 40.0)
	t.set_meta("text", text)
	toasts.add_child(t)
	t.modulate.a = 0.0
	_toast_life(t)
	while toasts.get_child_count() > 4:
		var first := toasts.get_child(0)
		toasts.remove_child(first)
		first.queue_free()


## Nachricht aufs Handy, bei den Mitteilungen: wer schreibt (mit Porträt, `look` aus `PersonLook`), was, und die Taste P.
func message(title: String, text: String, look := {}) -> void:
	for old in toasts.get_children():
		if old is HudToast.Message:                       # eine Nachricht zur Zeit: die neue löst die alte ab
			toasts.remove_child(old)
			old.queue_free()
	var t := HudToast.Message.new(title, text, look, COLUMN)
	toasts.add_child(t)
	t.modulate.a = 0.0
	_toast_life(t, 7.0)


func _on_wheel(_d: Dictionary, on: bool) -> void:
	_wheel_open = on


func _on_phone_opened(d: Dictionary) -> void:
	_side_goal = float(d.get("width", 0.0))


func _on_phone_closed(_d: Dictionary) -> void:
	_side_goal = 0.0


## Das Handy liegt rechts im Bild: Geld rückt daneben, Waffe und Tacho gehen aus, Ziel und Untertitel stehen in der Mitte des Rests.
## Stehen die Schalter des Einsatzwagens neben dem Tacho, wird die Mitte schmaler statt darüber zu laufen (Auftrag 56).
func _slide_side(delta: float) -> void:
	var view := get_viewport().get_visible_rect().size.x
	var room := BOTTOM_WIDTH
	if slot_switches.visible:
		room = clampf((slot_switches.global_position.x - view * 0.5 - 18.0) * 2.0, 280.0, BOTTOM_WIDTH)
	if is_equal_approx(side, _side_goal) and absf(room - _room) < 1.0:
		return
	_room = room
	side = move_toward(side, _side_goal, delta * 2600.0)
	right_column.offset_right = -UiStyle.MARGIN - side
	right_column.offset_left = right_column.offset_right - COLUMN
	var from := UiStyle.MARGIN + maxf(slot_minimap.size.x, COLUMN) + 24.0
	var width := minf(room, view - side - 20.0 - from) if side > 0.0 else room
	var mid := maxf((view - side) * 0.5, from + width * 0.5) if side > 0.0 else view * 0.5
	slot_bottom_center.custom_minimum_size.x = width
	slot_bottom_center.offset_left = mid - view * 0.5 - width * 0.5
	slot_bottom_center.offset_right = mid - view * 0.5 + width * 0.5


func _toast_life(t: Control, hold := 4.2) -> void:
	if t.has_meta("tween"):
		(t.get_meta("tween") as Tween).kill()
	var tw := t.create_tween()
	t.set_meta("tween", tw)
	tw.tween_property(t, "modulate:a", 1.0, 0.18)
	tw.tween_interval(hold)
	tw.tween_property(t, "modulate:a", 0.0, 0.7)
	tw.tween_callback(t.queue_free)


## Untertitel unten in der Mitte: wer spricht (farbig), was gesagt wird.
func show_subtitle(speaker: String, text: String, seconds := 0.0) -> void:
	var name_part := "[color=#%s]%s:[/color] " % [UiStyle.SECOND.to_html(false), speaker.replace("[", "[lb]")] if speaker != "" else ""
	subtitle.text = "[center]%s%s[/center]" % [name_part, text.replace("[", "[lb]")]
	subtitle.visible = true
	subtitle.modulate.a = 1.0
	_sub_left = seconds if seconds > 0.0 else clampf(1.8 + text.length() * 0.055, 2.5, 8.0)


func show_tip(text: String, step: int, total: int) -> void:
	tip_label.text = text
	tip_count.text = "HINWEIS %d VON %d" % [step, total]
	tip_panel.visible = true


func hide_tip() -> void:
	tip_panel.visible = false


func _on_wanted(d: Dictionary) -> void:
	wanted = int(d.get("level", 0))


# --- Überblendung ---

## Schwarzblende auf `alpha` (0 = klar, 1 = schwarz), optional mit Text mittig. Festnahme und Aufgeben bekommen das große Band.
func fade_to(alpha: float, time: float, text := "") -> Tween:
	if _fade_tween:
		_fade_tween.kill()
	var lines := text.split("\n")
	var big := false
	if text != "" and alpha > 0.9:
		if text.begins_with("Festgenommen"):
			fade_banner.play("arrest", "Verhaftet", "   ".join(lines.slice(1)), "", 0.0)
			big = true
		elif text.begins_with("Du wachst"):
			fade_banner.play("death", "Gestorben", lines[0], "" if lines.size() < 2 else lines[1], 0.0)
			big = true
	elif alpha < 0.1:
		fade_banner.close(time * 0.6)
	if text != "":
		fade_label.text = text
	_fade_tween = create_tween()
	_fade_tween.set_parallel(true)
	_fade_tween.tween_property(fade_rect, "color:a", alpha, time)
	_fade_tween.tween_property(fade_label, "modulate:a", 1.0 if (text != "" and alpha > 0.9 and not big) else 0.0, time)
	return _fade_tween


func set_gray(amount: float) -> void:
	gray_amount = amount
	gray_mat.set_shader_parameter("amount", amount)
	gray_rect.visible = amount > 0.01


func damage_flash(strength := 0.35) -> void:
	_flash = strength


func show_down(on: bool, can_joint: bool, joints: int, left: float) -> void:
	down_panel.visible = on
	if not on:
		return
	down_joint_label.text = "J  Joint rauchen (%d)" % joints if can_joint else "J  Joint rauchen (keiner mehr)"
	down_joint_label.modulate.a = 1.0 if can_joint else 0.4
	down_bar.value = clampf(left / Balance.DOWN_TIMEOUT, 0.0, 1.0) * 100.0
	down_give_label.text = "Enter  Aufgeben (6 Stunden später am Büdchen)"


# --- Takt ---

func _process(delta: float) -> void:
	if fps_label.visible:
		fps_label.text = PerfMonitor.text()   # F3: FPS, Draw Calls, Dreiecke (scripts/perf_monitor.gd)
	var all := show_all or (InputMap.has_action("hud_all") and Input.is_action_pressed("hud_all"))
	quiet = _wheel_open or fade_rect.color.a > 0.5
	var mode := vehicle_mode()
	for m in [money_clean, money_dirty]:
		(m as HudMoney).tick(delta, all)
	for c in [count_goods, count_joints]:
		(c as HudCount).tick(delta, all)
	_place_fade.keep = mode != ""
	_place_fade.tick(delta, all)
	_attention_fade.keep = GameState.attention >= Balance.ATTENTION_ALERT * 0.6
	_attention_fade.tick(delta, all)
	if GameState.attention >= Balance.ATTENTION_ALERT:
		_pulse += delta * 6.0
		attention_label.modulate = Color(1, 0.55 + 0.4 * sin(_pulse), 0.5 + 0.4 * sin(_pulse))
	else:
		attention_label.modulate = Color.WHITE
	# Sterne oben rechts: das Geld rückt darunter
	var goal := UiStyle.MARGIN - 8.0 + (46.0 if wanted > 0 else 0.0)
	if not is_equal_approx(right_column.offset_top, goal):
		right_column.offset_top = move_toward(right_column.offset_top, goal, delta * 240.0)
	_slide_side(delta)
	_speed_fade.keep = speed_label.text != "" and side < 1.0
	_speed_fade.tick(delta)
	if speedo.visible:
		_read_vehicle()
	_place_prompt(delta, mode)
	if _sub_left > 0.0:
		_sub_left -= delta
		if _sub_left <= 0.0:
			subtitle.visible = false
		elif _sub_left < 0.4:
			subtitle.modulate.a = _sub_left / 0.4
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 0.9, 0.0)
		flash_rect.color.a = _flash
		flash_rect.visible = _flash > 0.0


## Schaden und Brand für den Tacho, aus dem Fahrzeug, in dem der Spieler sitzt.
func _read_vehicle() -> void:
	var v: Variant = _host.get("current_vehicle") if _host != null else null
	if v == null or not is_instance_valid(v):
		speedo.damage = 0.0
		speedo.burning = false
		speedo.top = 40.0 if speedo.gear != "" else 60.0
		return
	var dmg: Variant = (v as Object).get("damage")
	speedo.damage = clampf(float(dmg) / 100.0, 0.0, 1.0) if dmg != null else 0.0
	speedo.burning = (v as Object).get("burning") == true
	speedo.top = HudSpeedo.TOP_KMH


## Der Tastenhinweis sitzt am Gegenstand, den der Spieler ansieht, und bleibt dabei in der Nähe der Bildmitte.
func _place_prompt(delta: float, mode: String) -> void:
	_hint_age += delta
	var text := hint_label.text
	if quiet or (mode != "" and (_hint_age > CAR_HINT_HOLD or speedo.burning) and not show_all):          # brennt der Wagen, steht die Taste groß oben
		text = ""
	if text != _hint_text:
		_hint_text = text
		prompt.text = text
		prompt.modulate.a = 0.0
	if text == "":
		prompt.visible = false
		return
	prompt.visible = true
	prompt.modulate.a = minf(prompt.modulate.a + delta * 8.0, 1.0)
	var view := get_viewport().get_visible_rect().size
	var c := view * 0.5
	if side > 0.0:
		c.x = minf(c.x, view.x - side - prompt.text_size().x * 0.5 - 190.0)      # links vom Handy bleiben
	var at := c + Vector2(0, 58)
	var player: Variant = _host.get("player") if _host != null and mode == "" else null
	if player != null and is_instance_valid(player):
		var target: Variant = (player as Object).get("focus_target")
		var cam := get_viewport().get_camera_3d()
		if is_instance_valid(target) and target is Node3D and cam != null and (target as Node3D).is_inside_tree():
			var p := (target as Node3D).global_position + Vector3(0, 1.0, 0)
			if not cam.is_position_behind(p):
				var sp := cam.unproject_position(p)
				at = Vector2(clampf(sp.x, c.x - 170.0, c.x + 170.0), clampf(sp.y, c.y + 42.0, c.y + 130.0))
	prompt.position = at if prompt.modulate.a < 0.2 else prompt.position.lerp(at, clampf(delta * 14.0, 0.0, 1.0))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_help"):
		show_help = not show_help
		help_panel.visible = show_help
	if event.is_action_pressed("toggle_fps"):
		fps_label.visible = not fps_label.visible


func set_help_text(t: String) -> void:
	help_label.text = t


## Belegte Flächen aller sichtbaren Anzeigen (Name -> Rechteck), für `tools/check_hud.gd` und `check_together.gd`.
func areas() -> Dictionary:
	var out := {}
	var add := func(key: String, c: Control) -> void:
		if c != null and c.is_visible_in_tree() and c.modulate.a > 0.02 and c.size.x > 0.0:
			out[key] = c.get_global_rect()
	add.call("Uhr", clock_label)
	add.call("Wochentag", weekday_label)
	if place_label.modulate.a > 0.02:
		var pr := place_label.get_global_rect()
		var pw := minf(UiStyle.text_width(place_label.text, 19, UiStyle.F.BOLD), pr.size.x)
		out["Straße"] = Rect2(pr.end.x - pw, pr.position.y, pw, pr.size.y)
	add.call("Karte", slot_minimap)
	add.call("Gesundheit", vitals)
	for i in toasts.get_child_count():
		add.call("Mitteilung %d" % i, toasts.get_child(i))
	for i in slot_feed.get_child_count():
		add.call("Lauf %d" % i, slot_feed.get_child(i))
	add.call("Aufmerksamkeit", attention_row)
	add.call("Geld sauber", money_clean)
	add.call("Geld schwarz", money_dirty)
	add.call("Ware", count_goods)
	add.call("Joints", count_joints)
	add.call("FPS", fps_label)
	add.call("Tacho", speedo)
	add.call("Schalter", slot_switches)
	for n in get_tree().get_nodes_in_group("hud_area"):          # Anzeigen anderer Systeme mit `area()`
		if (n as CanvasItem).is_visible_in_tree():
			out[String(n.get_meta("area_name", n.name))] = n.call("area")
	add.call("Hinweis", tip_panel)
	add.call("Tastenhilfe", help_panel)
	add.call("Untertitel", subtitle)
	add.call("Am Boden", down_panel)
	if prompt.visible and prompt.text != "":
		out["Taste"] = prompt.area()
	if banner.visible:
		out["Band"] = banner.get_global_rect()
	for c in slot_bottom_center.get_children():
		if c != subtitle and c is Control and (c as Control).has_method("area"):
			var r: Rect2 = c.call("area")
			if r.size.x > 0.0:
				out["Ziel"] = r
	return out
