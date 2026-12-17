class_name Hud
extends CanvasLayer
## Anzeige im Glas-Look: oben Uhr und Wochentag, unten links Geld, Ware und Joints, unten rechts Ort und Aufmerksamkeit,
## Lebensleiste nur unter voller Gesundheit, Fadenkreuz mit Hinweis, Einblendungen, Hinweise der ersten Minute,
## Überblendung (Schwarzblende, Grau am Boden) und die Wahl beim Sterben.

var clock_label: Label
var weekday_label: Label
var hint_label: Label
var speed_label: Label
var help_label: Label
var fps_label: Label
var slot_top_left: VBoxContainer      # oben links: Ziel-Anzeige der Missionen (Gerüst, Auftrag 54)
var slot_top_right: VBoxContainer     # oben rechts: Minikarte, darunter die FPS-Anzeige (F3)
var clean_label: Label
var dirty_label: Label
var goods_label: Label
var joint_label: Label
var place_label: Label
var attention_bar: ProgressBar
var attention_label: Label
var health_panel: PanelContainer
var health_bar: ProgressBar
var crosshair: Control
var toasts: VBoxContainer
var tip_panel: PanelContainer
var tip_label: Label
var tip_count: Label
var fade_rect: ColorRect
var fade_label: Label
var gray_rect: ColorRect
var gray_mat: ShaderMaterial
var flash_rect: ColorRect
var down_panel: PanelContainer
var down_joint_label: Label
var down_give_label: Label
var down_bar: ProgressBar
var show_help := false
var gray_amount := 0.0
var _pulse := 0.0
var _flash := 0.0
var _fade_tween: Tween

const GRAY_SHADER := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, amount * 2.5).rgb;
	float g = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 grey = vec3(g) * 0.55;
	float v = smoothstep(0.95, 0.25, distance(SCREEN_UV, vec2(0.5)));
	COLOR = vec4(mix(c, grey * mix(0.45, 1.0, v), amount), 1.0);
}
"""


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_gray()
	_build_slots()
	_build_clock()
	_build_status()
	_build_place()
	_build_health()
	_build_center()
	_build_tip()
	_build_down()
	_build_fade()
	# Die Hilfe sitzt links in der Mitte, unterhalb der Ziel-Anzeige (oben links)
	help_label = Glass.label("", 15)
	help_label.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	help_label.position = Vector2(24, 250)
	help_label.visible = false
	add_child(help_label)
	# Die FPS-Anzeige hängt unter der Minikarte (oben rechts)
	fps_label = Glass.label("", 14, Glass.DIM)
	fps_label.custom_minimum_size = Vector2(320, 60)
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_label.visible = false
	slot_top_right.add_child(fps_label)
	GameState.changed.connect(refresh)
	GameState.toast.connect(toast)
	refresh()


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


func _build_gray() -> void:
	gray_rect = ColorRect.new()
	gray_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	gray_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = GRAY_SHADER
	gray_mat = ShaderMaterial.new()
	gray_mat.shader = sh
	gray_rect.material = gray_mat
	gray_rect.visible = false
	add_child(gray_rect)
	flash_rect = ColorRect.new()
	flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.color = Color(0.8, 0.05, 0.03, 0.0)
	add_child(flash_rect)


## Plätze für das Gerüst (Auftrag 54): oben links die Ziel-Anzeige, oben rechts die Minikarte. Die Spalten wachsen nach unten.
func _build_slots() -> void:
	slot_top_left = VBoxContainer.new()
	slot_top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot_top_left.add_theme_constant_override("separation", 8)
	_pin(slot_top_left, Control.PRESET_TOP_LEFT, 20, 20)
	slot_top_right = VBoxContainer.new()
	slot_top_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot_top_right.add_theme_constant_override("separation", 6)
	slot_top_right.alignment = BoxContainer.ALIGNMENT_BEGIN
	_pin(slot_top_right, Control.PRESET_TOP_RIGHT, 20, 20)


func _build_clock() -> void:
	var p := Glass.panel(Glass.BG, 14, 16)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -2)
	clock_label = Glass.label("18:40", 30)
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	weekday_label = Glass.label("Freitag", 14, Glass.DIM)
	weekday_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(clock_label)
	box.add_child(weekday_label)
	p.add_child(box)
	p.custom_minimum_size = Vector2(130, 0)
	_pin(p, Control.PRESET_CENTER_TOP, 0, 14)


func _stat(caption: String, color: Color) -> Array:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -3)
	var c := Glass.label(caption, 12, Glass.DIM)
	var l := Glass.label("", 21, color)
	v.add_child(c)
	v.add_child(l)
	return [v, l]


func _build_status() -> void:
	var p := Glass.panel(Glass.BG, 14, 16)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	var a := _stat("SAUBER", Glass.MONEY_CLEAN)
	var b := _stat("SCHWARZ", Glass.MONEY_DIRTY)
	var c := _stat("WARE", Glass.GOODS)
	var d := _stat("JOINTS", Glass.JOINT)
	clean_label = a[1]
	dirty_label = b[1]
	goods_label = c[1]
	joint_label = d[1]
	for s in [a, b, c, d]:
		h.add_child(s[0])
	p.add_child(h)
	_pin(p, Control.PRESET_BOTTOM_LEFT, 20, 20)


func _build_place() -> void:
	var p := Glass.panel(Glass.BG, 14, 16)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	place_label = Glass.label("Chlodwigplatz · Südstadt", 16)
	place_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	attention_label = Glass.label("AUFMERKSAMKEIT", 12, Glass.DIM)
	attention_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	attention_bar = Glass.bar(230, 9, Glass.ACCENT)
	speed_label = Glass.label("", 26)
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(speed_label)
	v.add_child(place_label)
	v.add_child(attention_label)
	v.add_child(attention_bar)
	p.add_child(v)
	_pin(p, Control.PRESET_BOTTOM_RIGHT, 20, 20)


func _build_health() -> void:
	health_panel = Glass.panel(Glass.BG, 12, 12)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.add_child(Glass.label("GESUNDHEIT", 12, Glass.DIM))
	health_bar = Glass.bar(190, 10, Glass.DANGER)
	health_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(health_bar)
	health_panel.add_child(h)
	_pin(health_panel, Control.PRESET_BOTTOM_LEFT, 20, 92)      # über den Werten unten links (oben links gehört den Missionen)
	health_panel.visible = false


func _build_center() -> void:
	crosshair = Control.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(crosshair)
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.7)
	dot.size = Vector2(4, 4)
	dot.position = Vector2(-2, -2)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.add_child(dot)
	hint_label = Glass.label("", 20)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.custom_minimum_size = Vector2(360, 0)
	hint_label.position = Vector2(-180, 20)
	crosshair.add_child(hint_label)
	toasts = VBoxContainer.new()
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.add_theme_constant_override("separation", 4)
	toasts.custom_minimum_size = Vector2(220, 0)
	toasts.position = Vector2(46, -78)
	crosshair.add_child(toasts)


func _build_tip() -> void:
	tip_panel = Glass.panel(Glass.BG_STRONG, 14, 16)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	tip_count = Glass.label("", 12, Glass.ACCENT)
	tip_label = Glass.label("", 19)
	tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_label.custom_minimum_size = Vector2(420, 0)
	var off := Glass.label("Hinweise ausschalten: Esc › Hinweise", 12, Glass.DIM)
	v.add_child(tip_count)
	v.add_child(tip_label)
	v.add_child(off)
	tip_panel.add_child(v)
	_pin(tip_panel, Control.PRESET_CENTER_TOP, 0, 92)
	tip_panel.visible = false


func _build_down() -> void:
	down_panel = Glass.panel(Glass.BG_STRONG, 16, 22)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var t := Glass.label("Du liegst am Boden.", 26)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	down_joint_label = Glass.label("J   Joint rauchen", 19)
	down_give_label = Glass.label("Enter   Aufgeben", 19)
	down_bar = Glass.bar(300, 5, Glass.DIM)
	v.add_child(t)
	v.add_child(down_joint_label)
	v.add_child(down_give_label)
	v.add_child(down_bar)
	down_panel.add_child(v)
	_pin(down_panel, Control.PRESET_CENTER, 0, 90)
	down_panel.visible = false


func _build_fade() -> void:
	fade_rect = ColorRect.new()
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.color = Color(0, 0, 0, 0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade_rect)
	fade_label = Glass.label("", 28)
	fade_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fade_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fade_label.modulate.a = 0.0
	fade_rect.add_child(fade_label)


# --- Werte ---

func refresh() -> void:
	if clean_label == null:
		return
	clean_label.text = Glass.euro(GameState.clean)
	dirty_label.text = Glass.euro(GameState.dirty)
	goods_label.text = "%d g" % GameState.total_grams()
	joint_label.text = str(GameState.joints)
	health_panel.visible = GameState.health < Balance.HEALTH_MAX - 0.5 and not GameState.down
	health_bar.value = GameState.health
	weekday_label.text = GameState.weekday_text()
	var a := GameState.attention
	attention_bar.value = a
	var col := Glass.ACCENT.lerp(Color(1.0, 0.75, 0.3), clampf(a / Balance.ATTENTION_ALERT, 0.0, 1.0))
	if a >= Balance.ATTENTION_ALERT:
		col = Glass.DANGER
	Glass.set_bar_color(attention_bar, col)


func set_clock(text: String) -> void:
	clock_label.text = text
	weekday_label.text = GameState.weekday_text()


func set_hint(text: String) -> void:
	hint_label.text = text


func set_speed(text: String) -> void:
	speed_label.text = text
	speed_label.visible = text != ""


func toast(text: String, kind: String = "info") -> void:
	var l := Glass.label(text, 24)
	match kind:
		"gain":
			l.add_theme_color_override("font_color", Glass.MONEY_CLEAN)
		"loss":
			l.add_theme_color_override("font_color", Glass.DANGER)
		"warn":
			l.add_theme_color_override("font_color", Glass.MONEY_DIRTY)
	toasts.add_child(l)
	toasts.move_child(l, 0)
	var tw := create_tween()
	tw.tween_interval(2.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.7)
	tw.tween_callback(l.queue_free)
	while toasts.get_child_count() > 5:
		toasts.get_child(toasts.get_child_count() - 1).queue_free()
		break


func show_tip(text: String, step: int, total: int) -> void:
	tip_label.text = text
	tip_count.text = "HINWEIS %d VON %d" % [step, total]
	tip_panel.visible = true


func hide_tip() -> void:
	tip_panel.visible = false


# --- Überblendung ---

## Schwarzblende auf `alpha` (0 = klar, 1 = schwarz), optional mit Text mittig.
func fade_to(alpha: float, time: float, text := "") -> Tween:
	if _fade_tween:
		_fade_tween.kill()
	if text != "":
		fade_label.text = text
	_fade_tween = create_tween()
	_fade_tween.set_parallel(true)
	_fade_tween.tween_property(fade_rect, "color:a", alpha, time)
	_fade_tween.tween_property(fade_label, "modulate:a", 1.0 if (text != "" and alpha > 0.9) else 0.0, time)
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
	down_joint_label.text = "J   Joint rauchen (%d)" % joints if can_joint else "J   Joint rauchen (keiner mehr)"
	down_joint_label.modulate.a = 1.0 if can_joint else 0.35
	down_bar.value = clampf(left / Balance.DOWN_TIMEOUT, 0.0, 1.0) * 100.0
	down_give_label.text = "Enter   Aufgeben (6 Stunden später am Büdchen)"


func _process(delta: float) -> void:
	if fps_label.visible:
		fps_label.text = PerfMonitor.text()   # F3: FPS, Draw Calls, Dreiecke (scripts/perf_monitor.gd)
	if GameState.attention >= Balance.ATTENTION_ALERT:
		_pulse += delta * 6.0
		attention_label.modulate = Color(1, 0.55 + 0.4 * sin(_pulse), 0.5 + 0.4 * sin(_pulse))
	else:
		attention_label.modulate = Color.WHITE
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 0.9, 0.0)
	flash_rect.color.a = _flash


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_help"):
		show_help = not show_help
		help_label.visible = show_help
	if event.is_action_pressed("toggle_fps"):
		fps_label.visible = not fps_label.visible


func set_help_text(t: String) -> void:
	help_label.text = t
