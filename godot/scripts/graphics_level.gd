class_name GraphicsLevel
extends Node
## Grafikstufen (Auftrag 56, Leistung): „automatisch“, „hoch“, „mittel“ und „niedrig“ im Pausenmenü, gemerkt pro Gerät
## (`user://grafik.cfg`), nicht im Spielstand. „hoch“ ist das Bild, wie es gebaut wurde; die Stufen darunter sparen an Kantenglättung,
## Schattenlagen und Auflösung der Welt (die Anzeigen bleiben scharf), nie an dem, was auf der Straße steht.
##
## „automatisch“ misst: Braucht die Grafikkarte über mehrere Sekunden zu lange, geht es eine Sprosse (`LADDER`) hinunter; hat sie viel Luft,
## wieder hinauf. Eine Sprosse, die schon einmal zu langsam war, wird erst nach `RETRY` Sekunden wieder versucht (kein Hin und Her).
## Ohne Bild und in Prüfskripten (`--script`) bleibt es bei „hoch“, damit Bilder vergleichbar sind; `-- --grafik=niedrig` setzt eine Stufe.

const NAMES := ["automatisch", "hoch", "mittel", "niedrig"]
const PATH := "user://grafik.cfg"
## Je Sprosse: Stufe (Name in der Anzeige), Auflösung der Welt, MSAA, Schattenlagen, Schattenweite, Größe der Schattenkarte, Weichheit, SSAO, Laternen.
## Dazu die Grafikprobe (Auftrag 57): Spiegelung auf nassem Boden (`ssr`), Licht, das von Flächen zurückfällt (`ssil`), Dunst im Raum (`vol`) und
## die Güte der Materialien im Shader (`guete`: 2 alles, 1 ohne Kleinteile, 0 ohne Normalen).
const LADDER := [
	{"level": 1, "scale": 1.0, "msaa": Viewport.MSAA_4X, "splits": 4, "dist": 140.0, "atlas": 4096, "soft": 3, "ssao": true, "lamps": 12, "ssr": 48, "ssil": true, "vol": true, "guete": 2},
	{"level": 2, "scale": 1.0, "msaa": Viewport.MSAA_2X, "splits": 4, "dist": 110.0, "atlas": 4096, "soft": 2, "ssao": false, "lamps": 10, "ssr": 24, "ssil": false, "vol": false, "guete": 1},
	{"level": 2, "scale": 0.85, "msaa": Viewport.MSAA_2X, "splits": 2, "dist": 90.0, "atlas": 3072, "soft": 2, "ssao": false, "lamps": 8, "ssr": 0, "ssil": false, "vol": false, "guete": 1},
	{"level": 3, "scale": 0.7, "msaa": Viewport.MSAA_2X, "splits": 2, "dist": 60.0, "atlas": 2048, "soft": 1, "ssao": false, "lamps": 6, "ssr": 0, "ssil": false, "vol": false, "guete": 0},
	{"level": 3, "scale": 0.55, "msaa": Viewport.MSAA_DISABLED, "splits": 2, "dist": 50.0, "atlas": 2048, "soft": 0, "ssao": false, "lamps": 6, "ssr": 0, "ssil": false, "vol": false, "guete": 0},
]
const FIXED := {1: 0, 2: 1, 3: 3}            # gewählte Stufe -> Sprosse
const SLOW_MS := 15.0                       # so lange darf die Grafikkarte im Mittel je Bild brauchen (60 Bilder je Sekunde sind 16,7 ms)
const FAST_MS := 7.0                        # darunter ist Luft für die nächste Sprosse nach oben
const WINDOW := 2.5                         # Sekunden je Messung
const SLOW_WINDOWS := 2                     # so viele Messungen hintereinander zu langsam: hinunter
const FAST_WINDOWS := 5                     # so viele mit viel Luft: hinauf
const RETRY := 180.0

static var current: GraphicsLevel = null
static var look: Node = null                # Auftrag 68: Licht des Vorzeige-Platzes, setzt nach jeder Stufe seine Werte dazu
static var _recent := PackedFloat32Array()  # Bildzeiten der letzten Sekunden in ms (Ring, für F3)
static var _recent_at := 0

var choice := 0                             # Index in NAMES
var step := 0                               # Sprosse in LADDER
var measuring := false
var main: Node
var gpu_ms := 0.0                           # Mittel der letzten Messung
var _soft := -1                             # eingestellte Weichheit der Schatten
var _atlas := -1                           # zuletzt gesetzte Größe der Sonnenschatten
var _sum := 0.0
var _frames := 0
var _t := 0.0
var _slow := 0
var _fast := 0
var _clock := 0.0
var _failed := {}                           # Sprosse -> Zeit, zu der sie zu langsam war


func setup(m: Node) -> void:
	main = m
	current = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	_recent.resize(300)
	_recent.fill(0.0)
	var tool_run := get_tree().get_script() != null
	var wish := NAMES.find(String(m.args.get("grafik", "")))
	if wish >= 0:
		choice = wish
	elif tool_run:
		choice = 1
	else:
		var cfg := ConfigFile.new()
		if cfg.load(PATH) == OK:
			choice = clampi(int(cfg.get_value("grafik", "stufe", 0)), 0, NAMES.size() - 1)
			step = clampi(int(cfg.get_value("grafik", "sprosse", 0)), 0, LADDER.size() - 1)       # automatisch: dort weiter, wo es zuletzt gut lief
	m.menus.add_pause_toggle("Grafik", func() -> int: return choice, choose, NAMES)
	_enter()


func _exit_tree() -> void:
	if current == self:
		current = null


func choose(v: int) -> void:
	choice = clampi(v, 0, NAMES.size() - 1)
	_failed.clear()
	_enter()
	_save()


func _enter() -> void:
	measuring = choice == 0 and DisplayServer.get_name() != "headless"
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), measuring)
	_reset()
	apply(step if choice == 0 else int(FIXED[choice]))


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("grafik", "stufe", choice)
	cfg.set_value("grafik", "sprosse", step)
	cfg.save(PATH)


## Stellt eine Sprosse ein. „hoch“ setzt genau die Werte aus project.godot und `main.gd`.
func apply(i: int) -> void:
	step = i
	PoolWait.quiet()
	var l: Dictionary = LADDER[i]
	var vp := get_viewport()
	vp.msaa_3d = l["msaa"]
	vp.use_taa = false
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if float(l["scale"]) >= 1.0 else Viewport.SCALING_3D_MODE_FSR
	vp.scaling_3d_scale = l["scale"]
	if _atlas != int(l["atlas"]):
		_atlas = l["atlas"]
		RenderingServer.directional_shadow_atlas_set_size(_atlas, true)
	# Die Weichheit steckt in jedem Shader: Ein Wechsel baut alle neu, und das hakt. Wählt der Spieler eine Stufe, darf es das; die Automatik
	# behält mitten im Spiel, womit sie angefangen hat (Auftrag 67).
	# Auch derselbe Wert noch einmal gesetzt baut sie neu (gemessen beim Umschalten von „Vorzeige-Platz“, Auftrag 68).
	if _soft < 0 or (choice != 0 and _soft != int(l["soft"])):
		_soft = l["soft"]
		RenderingServer.directional_soft_shadow_filter_set_quality(_soft)
	var sun: DirectionalLight3D = main.sun
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if int(l["splits"]) == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = l["dist"]
	var env := (main.env_node as WorldEnvironment).environment
	env.ssao_enabled = l["ssao"]
	env.ssr_enabled = GrafikProbe.on and int(l["ssr"]) > 0
	if env.ssr_enabled:
		env.ssr_max_steps = l["ssr"]
	env.ssil_enabled = GrafikProbe.on and bool(l["ssil"])
	env.volumetric_fog_enabled = GrafikProbe.on and bool(l["vol"])
	RenderingServer.global_shader_parameter_set("probe_guete", int(l["guete"]))
	ItemLook.level_changed(int(l["guete"]))
	if main.world != null and main.world.lamp_budget != null:
		main.world.lamp_budget.budget = l["lamps"]
	if look != null:
		look.level(l, vp)


func _process(delta: float) -> void:
	_recent[_recent_at] = delta * 1000.0
	_recent_at = (_recent_at + 1) % _recent.size()
	_clock += delta
	if not measuring or not main.game_ready or get_tree().paused:
		return
	var rid := get_viewport().get_viewport_rid()
	_sum += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	_frames += 1
	_t += delta
	if _t >= WINDOW:
		judge(_sum / _frames)
		_sum = 0.0
		_frames = 0
		_t = 0.0


## Eine Messung ist fertig: `ms` je Bild auf der Grafikkarte (0 = die Karte liefert keine Zeiten, dann bleibt es, wie es ist).
func judge(ms: float) -> void:
	gpu_ms = ms
	_slow = _slow + 1 if ms > SLOW_MS else 0
	_fast = _fast + 1 if ms > 0.0 and ms < FAST_MS else 0
	if _slow >= SLOW_WINDOWS and step < LADDER.size() - 1:
		_failed[step] = _clock
		_move(step + 1)
	elif _fast >= FAST_WINDOWS and step > 0 and _clock - float(_failed.get(step - 1, -RETRY)) >= RETRY:
		_move(step - 1)


func _move(to: int) -> void:
	_reset()
	apply(to)
	_save()


func _reset() -> void:
	_slow = 0
	_fast = 0
	_sum = 0.0
	_frames = 0
	_t = 0.0


func label() -> String:
	var l: Dictionary = LADDER[step]
	var t: String = NAMES[int(l["level"])]
	if float(l["scale"]) < 1.0:
		t += " (%d %%)" % roundi(float(l["scale"]) * 100.0)
	return "automatisch, jetzt %s" % t if choice == 0 else t


## Längstes Bild der letzten Sekunden in ms (F3).
static func worst_ms() -> float:
	var w := 0.0
	for v in _recent:
		w = maxf(w, v)
	return w
