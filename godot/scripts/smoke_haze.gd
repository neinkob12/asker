class_name SmokeHaze
extends CanvasLayer
## Leichte Wirkung nach einem Joint (Auftrag 66): Das Bild atmet kaum merklich, Farben werden etwas satter, die Ränder dunkler.
## Klingt von selbst ab. Pausenmenü „Rausch im Bild“ schaltet sie aus.

const PATH := "user://rauchen.cfg"
const FADE := 22.0                       # s: volle Wirkung bis null
const RISE := 0.5                        # je Sekunde
const CODE := "shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float amount = 0.0;
void fragment() {
	vec2 c = SCREEN_UV - 0.5;
	vec2 uv = 0.5 + c * (1.0 - 0.012 * amount * (0.5 + 0.5 * sin(TIME * 1.1)));
	uv += vec2(sin(uv.y * 7.0 + TIME * 0.9), cos(uv.x * 6.0 + TIME * 0.7)) * 0.0016 * amount;
	vec3 col = texture(screen, uv).rgb;
	float grey = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(vec3(grey), col, 1.0 + 0.22 * amount);
	col *= mix(vec3(1.0), vec3(1.03, 1.01, 0.95), amount);
	col *= 1.0 - 0.32 * amount * smoothstep(0.3, 0.78, length(c));
	COLOR = vec4(col, 1.0);
}"

static var current: SmokeHaze
static var enabled := true

var level := 0.0                         # Ziel 0..1
var shown := 0.0
var _rect: ColorRect


static func setup(main: Node) -> void:
	var tool_run := main.get_tree().get_script() != null
	var cfg := ConfigFile.new()
	if not tool_run and cfg.load(PATH) == OK:
		enabled = bool(cfg.get_value("bild", "rausch", true))
	main.add_child(SmokeHaze.new())
	main.menus.add_pause_toggle("Rausch im Bild", func() -> int: return 1 if enabled else 0, func(v: int) -> void:
		enabled = v > 0
		if not tool_run:
			cfg.set_value("bild", "rausch", enabled)
			cfg.save(PATH), ["aus", "an"])


func _ready() -> void:
	name = "Rausch"
	current = self
	layer = -1                           # unter jeder Anzeige
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = CODE
	var m := ShaderMaterial.new()
	m.shader = sh
	_rect.material = m
	_rect.visible = false                # kostet nichts, solange nichts wirkt
	add_child(_rect)


func _exit_tree() -> void:
	if current == self:
		current = null


func add(share: float) -> void:
	level = minf(level + share, 1.0)


func clear() -> void:
	level = 0.0
	shown = 0.0


func _process(delta: float) -> void:
	level = maxf(level - delta / FADE, 0.0)
	shown = move_toward(shown, level if enabled else 0.0, delta * RISE)
	_rect.visible = shown > 0.004
	if _rect.visible:
		(_rect.material as ShaderMaterial).set_shader_parameter("amount", shown)
