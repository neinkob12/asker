class_name MainMenu
extends Node
## Hauptmenü beim Start (Auftrag 56): links die Einträge auf Schatten, dahinter der lebende Platz mit einer langsamen Kamera. Das Spiel
## läuft dabei weiter, nur der Spieler ist noch nicht da. Es gibt keinen geladenen Stand; „Weiterspielen“ und „Laden“ gehen denselben
## Weg wie das Laden im Spiel (`SavesSystem.load_path`).

const HOUR := 19.35                               # Kölner Abend: die Lampen sind an, der Himmel hat noch Farbe
const WIDTH := 520.0
## Kamerafahrten: [von, nach, Blick von, Blick nach] in Metern; jede dauert `LEG` Sekunden, dazwischen eine kurze Blende
const LEGS := [
	[Vector3(-10.0, 2.2, 31.0), Vector3(-6.0, 2.9, 28.5), Vector3(-5.0, 6.0, -3.0), Vector3(-4.0, 6.5, -3.0)],
	[Vector3(-13.0, 1.9, 13.0), Vector3(-7.0, 2.1, 15.0), Vector3(-6.0, 2.2, 3.0), Vector3(-5.0, 2.4, 3.0)],
	[Vector3(-10.8, 17.5, 39.0), Vector3(-8.6, 16.2, 36.0), Vector3(-4.0, 4.0, 0.0), Vector3(-6.0, 4.0, -6.0)],
]
const LEG := 26.0

var sys: Node
var game: Node
var cam: Camera3D
var _t := 0.0
var _leg := 0
var _was := {}
var _shade: ColorRect


func _init(s: Node) -> void:
	sys = s
	game = s.game
	name = "Hauptmenue"
	process_mode = Node.PROCESS_MODE_ALWAYS


func open() -> void:
	sys.in_menu = true
	GameState.hold_saves = true
	_was = {"running": game.day_night.running, "invulnerable": GameState.invulnerable}
	GameState.invulnerable = true
	game.tip_step = -1
	game.day_night.hour = HOUR
	game.day_night.target_hour = HOUR
	game.day_night.running = false
	game.day_night.apply()
	game.player.set_active(false)
	game.hud.visible = false
	cam = Camera3D.new()
	cam.fov = 58.0
	cam.far = 900.0
	add_child(cam)
	cam.make_current()
	_place()
	game.menus.live = true
	game.menus.home_fn = show_root
	show_root()


func show_root() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.add_child(UiStyle.text("KÖLN TYCOON", 84, UiStyle.WHITE, UiStyle.F.TITLE))
	v.add_child(UiStyle.text("Südstadt", 24, UiStyle.ORANGE, UiStyle.F.NUM_MEDIUM))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 30)
	v.add_child(gap)
	var m: Menus = game.menus
	var note := UiStyle.text("", 18, UiStyle.DIRTY)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(WIDTH - 40.0, 0)
	note.visible = false
	if GameState.has_save():
		var h := SaveStore.head(GameState.save_path)
		v.add_child(m._entry("Weiterspielen", func() -> void:
			var err: String = sys.load_path(GameState.save_path)
			if err != "":
				note.text = err
				note.visible = true))
		var line := UiStyle.text(SavePanel.line_of(h) if h["ok"] else String(h["error"]), 17, UiStyle.DIM if h["ok"] else UiStyle.DIRTY)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size = Vector2(WIDTH - 40.0, 0)
		v.add_child(line)
		var small := Control.new()
		small.custom_minimum_size = Vector2(0, 12)
		v.add_child(small)
	v.add_child(m._entry("Neues Spiel", func() -> void:
		if GameState.has_save():
			m.open_confirm_new()
		else:
			new_game()))
	v.add_child(m._entry("Laden", func() -> void: m._open_pause_page(m.pause_pages[0])))
	v.add_child(m._entry("Einstellungen", m.open_settings))
	v.add_child(m._entry("Mitwirkende", func() -> void: m._open_pause_page(Credits.page())))
	v.add_child(m._entry("Beenden", func() -> void: get_tree().quit()))
	v.add_child(note)
	if m.build_stamp != "":
		v.add_child(gap.duplicate())
		v.add_child(UiStyle.text("Stand %s" % m.build_stamp, 14, UiStyle.DIM))
	m.kind = ""
	m.open_custom("main", v, WIDTH, "left")


## Wird von `Menus` gerufen, wenn „Neues Spiel“ bestätigt ist (das Fenster ist dann schon zu), sonst direkt.
func new_game() -> void:
	if not sys.in_menu:
		return
	leave()
	GameState.new_game()


## Räumt die Kulisse ab und gibt dem Spieler die Steuerung zurück.
func leave() -> void:
	if not sys.in_menu:
		return
	sys.in_menu = false
	var m: Menus = game.menus
	m.live = false
	m.home_fn = Callable()
	if m.is_open():
		m.close()
	GameState.hold_saves = false
	GameState.invulnerable = bool(_was["invulnerable"])
	game.day_night.running = bool(_was["running"])
	game.hud.visible = true
	game.player.set_active(true)
	cam.queue_free()
	if _shade != null:
		_shade.queue_free()
		_shade = null


func _process(delta: float) -> void:
	if not sys.in_menu:
		return
	_t += delta
	if _t >= LEG:
		_t = 0.0
		_leg = (_leg + 1) % LEGS.size()
	if not cam.current:
		cam.make_current()
	_place()


func _place() -> void:
	var l: Array = LEGS[_leg]
	var k := smoothstep(0.0, 1.0, _t / LEG)
	cam.global_position = (l[0] as Vector3).lerp(l[1], k)
	cam.look_at((l[2] as Vector3).lerp(l[3], k), Vector3.UP)
	# kurz dunkel beim Wechsel der Einstellung
	var dark := maxf(1.0 - _t / 0.9, 1.0 - (LEG - _t) / 0.9)
	if _shade == null:
		_shade = ColorRect.new()
		_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
		_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var layer := CanvasLayer.new()
		layer.layer = 15
		add_child(layer)
		layer.add_child(_shade)
	_shade.color = Color(0.02, 0.012, 0.03, clampf(dark, 0.0, 1.0))
