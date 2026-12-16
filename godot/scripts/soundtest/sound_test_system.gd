extends Node
## Klangprobe (Auftrag 54, Feinschliff): Eine Seite im Pausenmenü, auf der man jeden Ton des Spiels einzeln anhören kann.
## Beschreibung und Zahlen: docs/klangprobe.md. Das System liest nur den Ordner `res://assets/audio` und die Seitenschnittstelle
## des Kerns (`game.menus.add_pause_page`); es ändert nichts am Spiel. Startangabe `--soundtest` öffnet das Pausenmenü gleich
## mit dieser Seite.
##
## Die Töne stehen nach Ordner in Gruppen (Grundtöne, Bahn, Waffen und Überfälle, Verkehr, sonst der Ordnername). Töne, die sich nur
## durch eine Endziffer unterscheiden (`punch_0` bis `punch_5`), sind eine Zeile mit „Variante 2 von 6“; jeder Klick auf „Abspielen“
## nimmt die nächste. Die Zahlen (Länge, Spitze, Mittelwert) kommen aus den Sample-Daten der WAV-Dateien und werden im Hintergrund
## nachgerechnet, ein Ton pro Bild (bei OGG-Dateien gibt es nur die Länge).

const AUDIO_DIR := "res://assets/audio"
const BUS := "Effects"
const PAUSE_BETWEEN := 0.4          # Pause zwischen zwei Tönen bei „Alle der Reihe nach“
const LOOP_SECONDS := 4.0           # Schleifen spielen so lange
const LOOP_LENGTH := 6.0            # ab dieser Länge gilt ein Ton ohne Eintrag in LOOPS als Schleife
const LOOPS := ["roll", "ambience_day", "ambience_night", "engine", "alarm"]
const GROUP_NAMES := {"": "Grundtöne", "tram": "Bahn", "crime": "Waffen und Überfälle", "traffic": "Verkehr"}
const GROUP_ORDER := ["", "tram", "crime", "traffic"]

var game: Node
var player: AudioStreamPlayer
var items: Array = []                 # je Zeile: {key, group, name, paths: Array[String], index: int, row_i: int}
var rows: Array = []                  # die gebauten Zeilen der geöffneten Seite: {item, button, label_name, label_stats}
var sequence_running := false
var status_label: Label
var _seq_id := 0
var _stats := {}                      # Pfad -> {len, peak_db, rms_db, has_data}
var _pending: Array = []              # Pfade, deren Zahlen noch fehlen
var _stop_at := -1.0                  # Schleife: Zeit (Sekunden seit Start), zu der sie endet


func setup(g: Node) -> void:
	game = g
	name = "System_soundtest"
	process_mode = Node.PROCESS_MODE_ALWAYS          # das Pausenmenü hält den Baum an, die Probe soll trotzdem laufen
	player = AudioStreamPlayer.new()
	player.name = "Probe"
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	player.bus = BUS if AudioServer.get_bus_index(BUS) >= 0 else "Master"
	add_child(player)
	_scan()
	if game.menus != null:
		game.menus.add_pause_page("Klangprobe", _build_page, 680)
	if game.args.has("soundtest"):
		Events.on("game_ready", _open_at_start)


func _exit_tree() -> void:
	Events.off("game_ready", _open_at_start)


func _open_at_start(_d: Dictionary) -> void:
	game.menus.open_pause()
	for pg in game.menus.pause_pages:
		if String(pg["label"]) == "Klangprobe":
			game.menus._open_pause_page(pg)
			return


# ------------------------------------------------------------------------------------------------ Töne finden

## Alle Töne unter `assets/audio`: aus den `*.wav.import` und `*.ogg.import` (so findet man sie auch in einem Export), ohne `.import`.
func _scan() -> void:
	var paths: Array = []
	_collect(AUDIO_DIR, paths)
	paths.sort()
	var families := {}
	for path in paths:
		var rel: String = String(path).trim_prefix(AUDIO_DIR + "/")
		var dir := rel.get_base_dir() if rel.contains("/") else ""
		var base := rel.get_file().get_basename()
		var key := base
		while key.length() > 1 and key[key.length() - 1] >= "0" and key[key.length() - 1] <= "9":
			key = key.left(key.length() - 1)
		key = key.rstrip("_")
		var fam := "%s|%s" % [dir, key]
		if not families.has(fam):
			var item := {"key": key, "group": dir, "name": key, "paths": [], "index": 0}
			families[fam] = item
			items.append(item)
		(families[fam]["paths"] as Array).append(path)
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ga := GROUP_ORDER.find(a["group"])
		var gb := GROUP_ORDER.find(b["group"])
		if ga < 0:
			ga = GROUP_ORDER.size()
		if gb < 0:
			gb = GROUP_ORDER.size()
		if ga != gb:
			return ga < gb
		if a["group"] != b["group"]:
			return String(a["group"]) < String(b["group"])
		return String(a["name"]) < String(b["name"]))
	for item in items:
		(item["paths"] as Array).sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)


func _collect(dir_path: String, out: Array) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	for sub in d.get_directories():
		_collect(dir_path + "/" + sub, out)
	for f in d.get_files():
		if f.ends_with(".wav.import") or f.ends_with(".ogg.import"):
			out.append(dir_path + "/" + f.trim_suffix(".import"))
		elif (f.ends_with(".wav") or f.ends_with(".ogg")) and not d.file_exists(f + ".import"):
			out.append(dir_path + "/" + f)           # nicht importiert (etwa im Prüflauf): trotzdem aufnehmen, Ladefehler zeigt die Seite


func is_loop(path: String) -> bool:
	var base := path.get_file().get_basename()
	if LOOPS.has(base):
		return true
	var st: Dictionary = _stats.get(path, {})
	return float(st.get("len", 0.0)) >= LOOP_LENGTH


# ------------------------------------------------------------------------------------------------ Zahlen aus den Daten

## Länge, Spitze und Mittelwert (dBFS) eines Tons. OGG-Dateien haben nur die Länge.
func measure(path: String) -> Dictionary:
	if _stats.has(path):
		return _stats[path]
	var res := {"len": 0.0, "peak_db": 0.0, "rms_db": 0.0, "has_data": false, "ok": false}
	var stream := load(path) as AudioStream
	if stream == null:
		_stats[path] = res
		return res
	res["ok"] = true
	res["len"] = stream.get_length()
	var pcm := _pcm16(path)
	if pcm.is_empty():
		var wav := stream as AudioStreamWAV
		if wav != null and wav.format == AudioStreamWAV.FORMAT_16_BITS:
			pcm = wav.data
	if pcm.size() >= 2:
		var n := pcm.size() >> 1
		var peak := 0
		var sum_sq := 0.0
		var i := 0
		while i + 1 < pcm.size():
			var v := pcm.decode_s16(i)
			var a := absi(v)
			if a > peak:
				peak = a
			sum_sq += float(v) * float(v)
			i += 2
		res["has_data"] = true
		res["peak_db"] = 20.0 * log(maxf(float(peak) / 32768.0, 1e-9)) / log(10.0)
		res["rms_db"] = 10.0 * log(maxf(sum_sq / float(n) / (32768.0 * 32768.0), 1e-18)) / log(10.0)
	_stats[path] = res
	return res


## Die 16-Bit-Daten aus der Quelldatei (WAV im Ordner, nicht aus dem Import: dort sind sie je nach Einstellung komprimiert). Leer, wenn
## die Datei fehlt oder kein 16-Bit-PCM ist.
func _pcm16(path: String) -> PackedByteArray:
	if not path.ends_with(".wav") or not FileAccess.file_exists(path):
		return PackedByteArray()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return PackedByteArray()
	var bytes := f.get_buffer(f.get_length())
	if bytes.size() < 44 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF":
		return PackedByteArray()
	var pos := 12
	var bits := 0
	var fmt_tag := 0
	while pos + 8 <= bytes.size():
		var id := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var size := int(bytes.decode_u32(pos + 4))
		if id == "fmt ":
			fmt_tag = bytes.decode_u16(pos + 8)
			bits = bytes.decode_u16(pos + 22)
		elif id == "data":
			if fmt_tag == 1 and bits == 16:
				return bytes.slice(pos + 8, mini(pos + 8 + size, bytes.size()))
			return PackedByteArray()
		pos += 8 + size + (size & 1)
	return PackedByteArray()


func _process(_delta: float) -> void:
	if _pending.size() > 0:
		var path: String = _pending.pop_front()
		measure(path)
		_refresh_stats(path)
	if _stop_at >= 0.0 and player.playing and player.get_playback_position() >= _stop_at:
		player.stop()
		_stop_at = -1.0


# ------------------------------------------------------------------------------------------------ Seite

func _build_page() -> Control:
	rows.clear()
	_pending.clear()
	for item in items:
		item.erase("row_i")
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.add_child(game.menus.button("Alle der Reihe nach", play_all, 15))
	top.add_child(game.menus.button("Stopp", stop_all, 15))
	top.add_child(game.menus.button("Liste kopieren", copy_list, 15))
	box.add_child(top)
	status_label = Glass.label("%d Töne in %d Zeilen" % [_count_paths(), items.size()], 14, Glass.DIM)
	box.add_child(status_label)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(660, 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	box.add_child(scroll)
	var last_group := "?"
	for item in items:
		if String(item["group"]) != last_group:
			last_group = String(item["group"])
			var head := Glass.label(String(GROUP_NAMES.get(last_group, last_group)), 16, Glass.ACCENT)
			list.add_child(head)
		list.add_child(_row(item))
	for item in items:
		for p in item["paths"]:
			if not _stats.has(p):
				_pending.append(p)
	return box


func _count_paths() -> int:
	var n := 0
	for item in items:
		n += (item["paths"] as Array).size()
	return n


func _row(item: Dictionary) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var paths: Array = item["paths"]
	var name_label := Glass.label(_row_title(item), 14)
	name_label.custom_minimum_size = Vector2(250, 0)
	h.add_child(name_label)
	var stats_label := Glass.label("…", 13, Glass.DIM)
	stats_label.custom_minimum_size = Vector2(250, 0)
	stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(stats_label)
	var btn: Button = game.menus.button("Abspielen", func() -> void: play_item(item), 14)
	h.add_child(btn)
	var row := {"item": item, "button": btn, "label_name": name_label, "label_stats": stats_label}
	rows.append(row)
	item["row_i"] = rows.size() - 1
	_refresh_stats(String(paths[int(item["index"])]))
	return h


func _row_title(item: Dictionary) -> String:
	var paths: Array = item["paths"]
	if paths.size() > 1:
		return "%s · Variante %d von %d" % [item["name"], int(item["index"]) + 1, paths.size()]
	return String(item["name"])


func _stats_text(path: String) -> String:
	var st: Dictionary = _stats.get(path, {})
	if st.is_empty():
		return "…"
	if not bool(st["ok"]):
		return "nicht ladbar"
	var text := "%.2f s" % float(st["len"])
	if bool(st["has_data"]):
		text += "   Spitze %.1f dB   Mittel %.1f dB" % [float(st["peak_db"]), float(st["rms_db"])]
	if is_loop(path):
		text += "   Schleife"
	return text


func _refresh_stats(path: String) -> void:
	for row in rows:
		var item: Dictionary = row["item"]
		var paths: Array = item["paths"]
		if paths[int(item["index"])] == path and is_instance_valid(row["label_stats"]):
			(row["label_stats"] as Label).text = _stats_text(path)


# ------------------------------------------------------------------------------------------------ Abspielen

## Spielt die gewählte Variante der Zeile und stellt die nächste ein (so hört man bei jedem Klick eine andere).
func play_item(item: Dictionary) -> void:
	_seq_id += 1            # ein Klick unterbricht „Alle der Reihe nach“
	sequence_running = false
	var paths: Array = item["paths"]
	var idx: int = int(item["index"]) % paths.size()
	var path: String = paths[idx]
	measure(path)
	_refresh_stats(path)
	var ri: int = int(item.get("row_i", -1))
	var row: Dictionary = rows[ri] if ri >= 0 and ri < rows.size() else {}
	_play(path)
	if is_instance_valid(status_label):
		status_label.text = "Spielt: %s" % _row_title_at(item, idx)
	item["index"] = (idx + 1) % paths.size()
	if not row.is_empty() and is_instance_valid(row["label_name"]):
		(row["label_name"] as Label).text = _row_title_at(item, idx)


func _row_title_at(item: Dictionary, idx: int) -> String:
	var paths: Array = item["paths"]
	if paths.size() > 1:
		return "%s · Variante %d von %d" % [item["name"], idx + 1, paths.size()]
	return String(item["name"])


func _play(path: String) -> void:
	var stream := load(path) as AudioStream
	if stream == null:
		return
	player.stop()
	_stop_at = -1.0
	if is_loop(path):
		var wav := stream as AudioStreamWAV
		if wav != null:
			stream = wav.duplicate() as AudioStream
			var w2 := stream as AudioStreamWAV
			w2.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w2.loop_begin = 0
			w2.loop_end = int(w2.get_length() * float(w2.mix_rate))
		_stop_at = LOOP_SECONDS
	player.stream = stream
	player.play()


## Alle Töne der Reihe nach (eine Variante je Zeile, alle Varianten einzeln), mit Pause dazwischen.
func play_all() -> void:
	_seq_id += 1
	var my_id := _seq_id
	sequence_running = true
	var all: Array = []
	for item in items:
		for p in item["paths"]:
			all.append(p)
	var n := all.size()
	for i in n:
		if my_id != _seq_id:
			return
		var path: String = all[i]
		measure(path)
		_play(path)
		if is_instance_valid(status_label):
			status_label.text = "%d von %d: %s" % [i + 1, n, path.trim_prefix(AUDIO_DIR + "/")]
		var length := LOOP_SECONDS if is_loop(path) else float(_stats[path]["len"])
		await get_tree().create_timer(length + PAUSE_BETWEEN, true).timeout
		if not is_inside_tree():
			return
	if my_id == _seq_id:
		sequence_running = false
		if is_instance_valid(status_label):
			status_label.text = "Fertig: %d Töne gespielt" % n


func stop_all() -> void:
	_seq_id += 1
	sequence_running = false
	_stop_at = -1.0
	player.stop()
	if is_instance_valid(status_label):
		status_label.text = "Gestoppt"


## Die ganze Liste als Text (Pfad, Länge, Spitze, Mittel) in die Zwischenablage; gibt den Text zurück.
func copy_list() -> String:
	var lines: PackedStringArray = ["Pfad\tLänge s\tSpitze dBFS\tMittel dBFS"]
	for item in items:
		for p in item["paths"]:
			var st := measure(p)
			var rel: String = String(p).trim_prefix(AUDIO_DIR + "/")
			if bool(st["has_data"]):
				lines.append("%s\t%.2f\t%.1f\t%.1f" % [rel, float(st["len"]), float(st["peak_db"]), float(st["rms_db"])])
			else:
				lines.append("%s\t%.2f\t\t" % [rel, float(st["len"])])
	var text := "\n".join(lines)
	DisplayServer.clipboard_set(text)
	if is_instance_valid(status_label):
		status_label.text = "Liste kopiert (%d Töne)" % (lines.size() - 1)
	return text
