extends Node3D
## Spielgefühl (Auftrag 56, Strang `gefuehl`, Kurzname `feel`): verbindet, was es gibt, zu einer Stadt, die mitspielt. Beschreibung:
## docs/gefuehl.md, Zahlen `FeelBalance`, Texte `FeelLines`. Teile (jeder mit Schalter, `-- --feel=0` ohne alle, `--feel=remarks,sound`):
##   first_day    die Mission „Erster Tag“ im neuen Spiel (Daten in `MissionDefs`), Sprüche und Nachrichten der Schritte
##   remarks      Leute kommentieren Auto, Waffe, Prügelei, Ruf; Umstehende filmen; wer eine Waffe sieht, läuft
##   happenings   Zufallsereignisse mit Eingriff (Daten in `HappenDefs`)
##   touch        Dinge zum Anfassen (Automat, Bank, Klingel, Tonne, Kölsch, Radio, Taxi)
##   camera       weiche Kamera beim Ein- und Aussteigen, Nähe beim Verhandeln
##   company      nie allein: ferne Passanten kommen um die Ecke, Nachbarschaft im Hof
##   sound        Klangbett je Ort, Glocke, Musik bei Fahndung, Herzschlag, Radio-Moderationen
## Ereignisse hinaus: `feel_remark {kind, ped, text}`, `feel_filmed {ped, pos}`, `happening_started/ended {id, pos, outcome}`,
## `feel_used {what}` (ein Ding benutzt).

const PARTS := {
	"first_day": ["res://scripts/feel/first_day.gd", FeelBalance.FIRST_DAY],
	"remarks": ["res://scripts/feel/remarks.gd", FeelBalance.REMARKS],
	"happenings": ["res://scripts/feel/happenings.gd", FeelBalance.HAPPENINGS],
	"touch": ["res://scripts/feel/touch.gd", FeelBalance.TOUCH],
	"camera": ["res://scripts/feel/feel_camera.gd", FeelBalance.CAMERA],
	"company": ["res://scripts/feel/company.gd", FeelBalance.COMPANY],
	"sound": ["res://scripts/feel/soundbed.gd", FeelBalance.SOUND],
}

var game: Node
var parts := {}
var stats := {"remarks": 0, "filmed": 0, "scared": 0, "happenings": 0, "used": 0}
var _voices: Array[AudioStreamPlayer3D] = []
var _streams := {}
var _talk_left := 0.0
var _rng := RandomNumberGenerator.new()


func setup(g: Node) -> void:
	game = g
	name = "Gefuehl"
	_rng.seed = 5656
	for i in 3:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Effects"
		p.max_distance = FeelBalance.TALK_DISTANCE
		p.unit_size = 3.5
		p.volume_db = FeelBalance.TALK_VOLUME
		add_child(p)
		_voices.append(p)
	var wanted := String(game.args.get("feel", "all"))
	for key: String in PARTS:
		if not bool(PARTS[key][1]) or wanted == "0" or (wanted != "all" and wanted != "1" and not wanted.split(",").has(key)):
			continue
		if not ResourceLoader.exists(String(PARTS[key][0])):
			continue
		var node: Node = (load(String(PARTS[key][0])) as GDScript).new()
		node.name = key.to_pascal_case()
		add_child(node)
		parts[key] = node
		node.call("setup", self)
	GameState.register_section("feel", _save, _load, _reset)
	Events.on("cheats_collect", _on_cheats)


func _exit_tree() -> void:
	Events.off("cheats_collect", _on_cheats)


func _process(delta: float) -> void:
	_talk_left = maxf(_talk_left - delta, 0.0)


# ------------------------------------------------------------------------------------------------ Gemeinsames der Teile

## Kann gerade jemand etwas sagen, ohne einem anderen Untertitel ins Wort zu fallen?
func quiet() -> bool:
	return _talk_left <= 0.0 and float(game.hud.get("_sub_left")) <= 0.0 and not game.menus.is_open() and not game.busy_scene and not GameState.down


## Jemand sagt etwas: Untertitel und Stimme (Gemurmel, keine Wörter) am Kopf der Figur. `ped` darf fehlen (Lautsprecher bei `at`).
func say(who: String, text: String, ped: Pedestrian = null, at := Vector3.INF, hold := 0.0) -> void:
	var seconds := hold if hold > 0.0 else clampf(1.6 + text.length() * 0.05, 2.2, 6.5)
	game.hud.show_subtitle(who, text, seconds)
	_talk_left = seconds + 0.4
	if ped != null:
		ped.set_meta(&"redet_bis", Time.get_ticks_msec() / 1000.0 + minf(seconds, 0.6 + text.length() * 0.06))      # Mund bewegt sich (LeuteMimik)
	var pos := ped.global_position + Vector3(0, 1.55, 0) if ped != null else at
	if pos == Vector3.INF:
		return
	var female := ped != null and String(ped.look.get("sex", "m")) == "f"
	var size := clampi(int(text.length() / 22.0), 0, 2)
	voice_at("voice_%s_%d" % ["f" if female else "m", [_rng.randi() % 2 * 3, 1, 2][size]], pos, 1.0 + _rng.randf_range(-0.08, 0.08))
	if ped != null and ped.state == Pedestrian.State.STAND:
		ped.idle_var_target = 1.0
		ped.idle_var_timer = seconds


func voice_at(sound: String, pos: Vector3, pitch := 1.0) -> void:
	for p in _voices:
		if not p.playing:
			p.stream = stream(sound)
			p.global_position = pos
			p.pitch_scale = pitch
			p.play()
			return


## Klang aus assets/audio/feel/ (null, wenn es die Datei nicht gibt).
func stream(sound: String, loop := false) -> AudioStream:
	var key := sound + ("*" if loop else "")
	if _streams.has(key):
		return _streams[key]
	var path := "res://assets/audio/feel/%s.wav" % sound
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	if loop and s is AudioStreamWAV:
		var w := (s as AudioStreamWAV).duplicate() as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
		s = w
	_streams[key] = s
	return s


## Kurzer Klang ohne Ort (Hand, Auto von innen).
func sound_here(sound: String, db := -4.0) -> void:
	var s := stream(sound)
	if s == null or not Sfx.enabled:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = "Effects"
	p.volume_db = db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func name_of(ped: Pedestrian) -> String:
	return String(FeelLines.NAMES["f" if String(ped.look.get("sex", "m")) == "f" else "m"])


## Freie Figur (Besitzregel, docs/zusammenspiel.md): läuft, wartet oder steht herum und gehört gerade niemandem.
func is_free(ped: Pedestrian) -> bool:
	return is_instance_valid(ped) and ped.is_inside_tree() and ped.role == "civil" and not ped.dead and ped.detail < 2 and not ped.is_protected() \
			and not ped.has_meta("crew") and not ped.is_in_group("customers") and not ped.is_in_group("clerks") \
			and ped.state in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE, Pedestrian.State.STAND]


## Frei und auch nicht Teil einer gestellten Szene (Gruppe vor der Kneipe, Wartende am Bahnsteig, eigenes Ereignis): nur die dürfen wir übernehmen.
func can_take(ped: Pedestrian) -> bool:
	return is_free(ped) and not ped.is_in_group("life_people") and not ped.has_meta("feel") and not ped.has_meta("interactable") \
			and not String(ped.name).begins_with("Fahrgast") and not String(ped.name).begins_with("Wart")


func can_see(ped: Pedestrian, point: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(ped.global_position + Vector3(0, 1.55, 0), point, 1)
	return game.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func in_view(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(p)


## Drinnen (Laden, Wohnung, Bahn)? Dort schweigt die Straße.
func indoors() -> bool:
	if WorldDepth.is_below(game.player_pos()):
		return true                             # U-Bahn (Auftrag 62)
	var shops: Variant = game.systems.get("shops")
	if shops != null and shops.current_shop() != null:
		return true
	var home: Variant = game.systems.get("home")
	return (home != null and bool(home.get("inside"))) or game.player_mode() == "ride"


func stars() -> int:
	var w: Variant = game.systems.get("wanted")
	return int(w.get("level")) if w != null else 0


func rain() -> float:
	var l: Variant = game.systems.get("life")
	return float(l.call("rain_amount")) if l != null else 0.0


func used(what: String) -> void:
	stats["used"] += 1
	Events.send("feel_used", {"what": what})


# ------------------------------------------------------------------------------------------------ Testmenü, Spielstand

func _on_cheats(d: Dictionary) -> void:
	for key: String in parts:
		if parts[key].has_method("collect"):
			parts[key].call("collect", d["add"])


func _save() -> Dictionary:
	var out := {}
	for key: String in parts:
		if parts[key].has_method("save_state"):
			out[key] = parts[key].call("save_state")
	return out


func _load(d: Dictionary) -> void:
	for key: String in parts:
		if parts[key].has_method("load_state"):
			var v: Variant = d.get(key, {})
			parts[key].call("load_state", v if v is Dictionary else {})


func _reset() -> void:
	for key: String in parts:
		if parts[key].has_method("reset_state"):
			parts[key].call("reset_state")
