extends Node
## Messfahrt (Auftrag 67): misst auf dem eigenen Rechner, wie flüssig das Spiel läuft, und schreibt eine kurze Auswertung. Seite „Messfahrt“ im
## Pausenmenü oder `-- --messfahrt` (gleich nach dem Laden). Der Spieler steht am Platz, bei Nacht im Regen, an der Severinstraße und fährt mit
## 100 km/h durch die Karte; danach steht er wieder dort, wo er war, mit Uhrzeit und Wetter von vorher. Bildsynchronisation ist währenddessen
## aus, sonst zeigte jeder Rechner nur die Bildrate des Bildschirms. Ergebnis: Seite, `user://messfahrt.txt`, Zwischenablage. docs/leistung.md

const PAGE := "Messfahrt"
const FILE := "user://messfahrt.txt"
const SETTLE := 3.0                       # Sekunden je Ort, die nicht zählen (Nachladen nach dem Versetzen)
const SPEED := 100.0 / 3.6
## Orte: Name, Stelle, Blick, Uhrzeit, Wetter, Sekunden; mit `to` eine Fahrt über die Straßen (Dauer aus der Strecke)
const STAGES := [
	{"name": "Platz am Tag", "at": Vector2(-4, 31), "look": Vector2(5, -10), "hour": 13.0, "weather": "clear", "sec": 8.0},
	{"name": "Platz, Nacht, Regen", "at": Vector2(-4, 31), "look": Vector2(5, -10), "hour": 23.0, "weather": "storm", "sec": 8.0},
	{"name": "Severinstraße", "at": Vector2(-8, -30), "look": Vector2(-45, -150), "hour": 15.0, "weather": "clear", "sec": 8.0},
	{"name": "Fahrt mit 100 km/h", "at": Vector2(-453, -262), "to": Vector2(521, -205), "hour": 15.0, "weather": "clear"},
]
const LEVELS := [["Hoch", 0], ["Mittel", 1], ["Niedrig", 3]]      # Sprossen wie `GraphicsLevel.FIXED`

var game: Node
var running := false
var results: Array = []                   # je Ort {level, name, mean, low, worst, gpu, cpu, calls, tris, late}
var report := ""
var time_scale := 1.0                     # Prüfskripte: kürzere Orte
var _was := {}
var _abort := false
var _overlay: CanvasLayer
var _label: Label
var _hint: Label


func setup(g: Node) -> void:
	game = g
	name = "System_messfahrt"
	process_mode = Node.PROCESS_MODE_ALWAYS
	if FileAccess.file_exists(FILE):
		report = FileAccess.get_file_as_string(FILE)
	if game.menus != null:
		game.menus.add_pause_page(PAGE, _build_page, 760)
	if game.args.has("messfahrt"):
		Events.on("game_ready", _start_at_ready)


func _exit_tree() -> void:
	Events.off("game_ready", _start_at_ready)


func _start_at_ready(_d: Dictionary) -> void:
	(func() -> void: run(String(game.args["messfahrt"]) == "alle")).call_deferred()


func _input(event: InputEvent) -> void:
	if running and event.is_action_pressed("pause"):
		_abort = true
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------------------------------------ Seite

func _build_page() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var intro := UiStyle.text("Misst an vier Orten, wie flüssig das Spiel auf deinem Rechner läuft. Dauert gut eine Minute, Esc bricht ab. Danach stehst du wieder hier.", 16, UiStyle.DIM)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(intro)
	var why := blocked()
	if why != "":
		box.add_child(UiStyle.text(why, 16, UiStyle.NOTE))
	else:
		box.add_child(game.menus.button("Messfahrt starten", func() -> void: _from_menu(false), 18))
		box.add_child(game.menus.button("Hoch, Mittel und Niedrig vergleichen (4 Minuten)", func() -> void: _from_menu(true), 18))
	if report != "":
		var scroll := ScrollContainer.new()
		var view_h := float(game.get_viewport().get_visible_rect().size.y)
		scroll.custom_minimum_size = Vector2(740, clampf(view_h - 420.0, 120.0, 420.0))
		var out := UiStyle.text(report, 15, UiStyle.WHITE)
		out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(out)
		box.add_child(scroll)
		box.add_child(game.menus.button("Auswertung kopieren", func() -> void: DisplayServer.clipboard_set(report), 16))
	return box


func _from_menu(all_levels: bool) -> void:
	game.menus.close()
	run.call_deferred(all_levels)


## Warum es gerade nicht geht ("" = geht): Versetzt wird nur zu Fuß, draußen und ohne Polizei im Nacken.
func blocked() -> String:
	if running:
		return "Die Messfahrt läuft schon."
	if not game.game_ready or game.player_mode() != "" or game.busy_scene or GameState.down or not game.player.is_on_floor():
		return "Geht nur zu Fuß."
	var at: Vector3 = game.player.global_position
	var shops: Node = game.systems.get("shops")
	var home: Node = game.systems.get("home")
	if at.y < -3.0 or absf(at.x) > 700.0 or absf(at.z) > 500.0 or shops != null and shops.call("current_shop") != null or home != null and bool(home.get("inside")):
		return "Geh erst nach draußen auf die Straße."
	if game.patrol != null and GameState.attention > 40.0:
		return "Erst wenn die Polizei dich in Ruhe lässt."
	return ""


# ------------------------------------------------------------------------------------------------ Ablauf

func run(all_levels := false) -> bool:
	if blocked() != "":
		return false
	running = true
	_abort = false
	results.clear()
	_remember()
	_show_overlay()
	var g := GraphicsLevel.current
	var levels: Array = LEVELS if all_levels and g != null else [[g.label() if g != null else "", -1]]
	for l: Array in levels:
		if int(l[1]) >= 0:
			g.apply(int(l[1]))
		for st: Dictionary in STAGES:
			await _stage(String(l[0]), st)
			if _abort:
				break
		if _abort:
			break
	var done := not _abort
	_restore()
	running = false
	if done:
		report = write_report()
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		if f != null:
			f.store_string(report)
		if game.menus != null and game.menus.kind == "":
			game.menus.open_pause()
			for pg: Dictionary in game.menus.pause_pages:
				if String(pg["label"]) == PAGE:
					game.menus._open_pause_page(pg)
	return done


func _remember() -> void:
	var dn: Node = game.day_night
	var life: Node = game.systems.get("life")
	var pl: Node3D = game.player
	_was = {"at": pl.global_transform, "pitch": pl.pitch, "running": dn.running, "hour": dn.hour, "autosave": GameState.autosave_enabled,
		"safe": GameState.invulnerable, "vsync": DisplayServer.window_get_vsync_mode(), "fps": Engine.max_fps}
	if life != null and life.model != null:
		var m: Object = life.model
		_was["weather"] = [m.forced, m.state, (m.values as Dictionary).duplicate(), m.wet, m.puddle]
	GameState.autosave_enabled = false
	GameState.invulnerable = true
	game.busy_scene = true
	pl.input_enabled = false
	pl.set_physics_process(false)
	dn.running = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var g := GraphicsLevel.current
	if g != null:
		g.measuring = false


func _restore() -> void:
	var dn: Node = game.day_night
	var life: Node = game.systems.get("life")
	var pl: Node3D = game.player
	pl.global_transform = _was["at"]
	pl.pitch = _was["pitch"]
	pl._place_head()
	pl.velocity = Vector3.ZERO
	pl.set_physics_process(true)
	pl.input_enabled = not game.menus.is_open()
	game.busy_scene = false
	_hour(float(_was["hour"]))
	dn.running = _was["running"]
	if _was.has("weather"):
		var w: Array = _was["weather"]
		life.set_weather(String(w[1]))
		life.model.force(String(w[0]))
		life.model.values = w[2]
		life.model.wet = w[3]
		life.model.puddle = w[4]
	GameState.autosave_enabled = _was["autosave"]
	GameState.invulnerable = _was["safe"]
	DisplayServer.window_set_vsync_mode(_was["vsync"])
	Engine.max_fps = _was["fps"]
	if GraphicsLevel.current != null:
		GraphicsLevel.current.choose(GraphicsLevel.current.choice)
	if _overlay != null:
		_overlay.queue_free()
		_overlay = null


func _hour(h: float) -> void:
	var dn: Node = game.day_night
	dn.hour = h
	dn.target_hour = h
	dn.apply()


func _stage(level: String, st: Dictionary) -> void:
	_label.text = String(st["name"])
	_hint.text = "%s  ·  Esc bricht ab" % level
	_hour(float(st["hour"]))
	var life: Node = game.systems.get("life")
	if life != null and life.model != null:
		life.set_weather(String(st["weather"]))
		life.model.wet = 1.0 if st["weather"] == "storm" else 0.0
		life.model.puddle = life.model.wet
	var line := PackedVector2Array()
	var length := float(st.get("sec", 0.0)) * time_scale
	if st.has("to"):
		line = MapNet.shared().route(st["at"], st["to"], true)
		if line.size() < 2:
			return
		length = MapNet.length_of(line) / SPEED * time_scale
		_drive(line, 0.0)
	else:
		_stand(st["at"], st["look"])
	var t := 0.0
	while t < SETTLE * time_scale and not _halt():
		await get_tree().process_frame
		t += get_process_delta_time()
	var times := PackedFloat32Array()
	var sum := {"gpu": 0.0, "cpu": 0.0, "calls": 0.0, "tris": 0.0}
	var vp := get_viewport().get_viewport_rid()
	var late0 := Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
	var start := Time.get_ticks_usec()
	var last := start
	while not _halt():
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		sum["gpu"] += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		sum["cpu"] += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		sum["calls"] += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		sum["tris"] += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		var run_for := (now - start) / 1.0e6
		if run_for >= length:
			break
		if not line.is_empty():
			_drive(line, run_for * SPEED)
	if _abort or times.is_empty():
		return
	var r := summary(times)
	for k: String in sum:
		r[k] = float(sum[k]) / times.size()
	r["late"] = int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) - late0)
	r["level"] = level
	r["name"] = st["name"]
	results.append(r)


## Pausenmenü (das Fenster verlor den Fokus) oder Esc: abbrechen.
func _halt() -> bool:
	if game.menus != null and game.menus.is_open():
		_abort = true
	return _abort


func _stand(at: Vector2, look: Vector2) -> void:
	_place(at, look - at)


func _drive(line: PackedVector2Array, way: float) -> void:
	var left := way
	for i in line.size() - 1:
		var seg := line[i + 1] - line[i]
		var l := seg.length()
		if left <= l and l > 0.01:
			var dir := seg / l
			var old := Vector2(-sin(game.player.rotation.y), -cos(game.player.rotation.y))
			_place(line[i] + dir * left, old.lerp(dir, 0.12) if way > 0.0 else dir)      # in Kurven weich herum
			return
		left -= l


func _place(at: Vector2, dir: Vector2) -> void:
	var pl: Node3D = game.player
	pl.global_position = Vector3(at.x, 0.1, at.y)
	if dir.length() > 0.01:
		pl.rotation = Vector3(0.0, atan2(-dir.x, -dir.y), 0.0)
	pl.pitch = 0.0
	pl._place_head()


func _show_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 60
	add_child(_overlay)
	var v := VBoxContainer.new()
	v.position = Vector2(UiStyle.MARGIN, UiStyle.MARGIN)
	_overlay.add_child(v)
	v.add_child(UiStyle.text("MESSFAHRT", 17, UiStyle.SECOND, UiStyle.F.NUM_MEDIUM))
	_label = UiStyle.text("", 34, UiStyle.WHITE, UiStyle.F.TITLE)
	v.add_child(_label)
	_hint = UiStyle.text("", 16, UiStyle.DIM)
	v.add_child(_hint)


# ------------------------------------------------------------------------------------------------ Auswertung

## Aus den Bildzeiten (ms): Mittel, das langsamste Prozent, längstes Bild und wie viele Bilder sichtbar hakten (über 33 ms und mehr als das
## Doppelte des Mittels).
static func summary(times: PackedFloat32Array) -> Dictionary:
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for t in times:
		total += t
	var mean := total / times.size()
	var n := maxi(int(times.size() * 0.01), 1)
	var slow := 0.0
	for i in n:
		slow += sorted[sorted.size() - 1 - i]
	var hitches := 0
	for t in times:
		if t > 33.0 and t > mean * 2.0:
			hitches += 1
	return {"mean": mean, "low": slow / n, "worst": sorted[sorted.size() - 1], "hitches": hitches, "frames": times.size()}


## Was bremst an diesem Ort? Braucht die Grafikkarte fast das ganze Bild, sie; sonst der Prozessor.
static func brake(r: Dictionary) -> String:
	if float(r["gpu"]) <= 0.0:
		return "nicht messbar"
	return "Grafikkarte" if float(r["gpu"]) > float(r["mean"]) * 0.8 else "Prozessor"


static func verdict(rows: Array) -> String:
	if rows.is_empty():
		return ""
	var worst := 0.0
	var hitches := 0
	var card := 0
	for r: Dictionary in rows:
		worst = maxf(worst, float(r["mean"]))
		hitches += int(r["hitches"])
		card += 1 if brake(r) == "Grafikkarte" else 0
	var out := "Läuft flüssig." if worst < 16.9 else "Läuft ordentlich, aber nicht überall mit 60 Bildern." if worst < 25.0 else "Läuft zäh."
	if worst >= 16.9:
		out += " Es bremst vor allem die Grafikkarte: eine niedrigere Grafikstufe hilft." if card * 2 > rows.size() else " Es bremst vor allem der Prozessor: eine niedrigere Grafikstufe hilft kaum."
	if hitches > 0:
		out += " Sichtbare Ruckler: %d." % hitches
	return out


func write_report() -> String:
	var size := get_viewport().get_visible_rect().size
	var lines: Array[String] = []
	lines.append("Messfahrt vom %s" % Time.get_datetime_string_from_system(false, true).left(16))
	var card := RenderingServer.get_video_adapter_name()
	lines.append("%s, %s" % [card if card != "" else "ohne Bild", OS.get_processor_name()])
	var ram := int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)      # zählt nur im Editor und in Testfassungen, sonst 0
	lines.append("%d × %d, %sGrafikspeicher %d MB" % [int(size.x), int(size.y), "Speicher %d MB, " % ram if ram > 0 else "",
			int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)])
	var by := {}
	for r: Dictionary in results:
		if not by.has(r["level"]):
			by[r["level"]] = []
		(by[r["level"]] as Array).append(r)
	for level: String in by:
		lines.append("")
		lines.append("Grafik %s: %s" % [level, verdict(by[level])])
		for r: Dictionary in by[level]:
			lines.append("%s: %d Bilder je Sekunde (langsamste %d), längstes Bild %d ms, %d Ruckler" % [r["name"], roundi(1000.0 / float(r["mean"])),
					roundi(1000.0 / float(r["low"])), roundi(float(r["worst"])), r["hitches"]])
			lines.append("    Grafikkarte %.1f ms, Zeichnen vorbereiten %.1f ms, %d Zeichenaufrufe, %.1f Mio Dreiecke, bremst: %s%s" % [r["gpu"], r["cpu"], int(r["calls"]),
					float(r["tris"]) / 1.0e6, brake(r), ", %d Shader zu spät" % r["late"] if int(r["late"]) > 0 else ""])
	return "\n".join(lines) + "\n"
