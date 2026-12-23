extends Node
## Die Leute auf der Straße nehmen dich wahr (Auftrag 56): wer nah genug steht und dich sieht, sagt etwas zu dem, was gerade auffällt
## (Texte `FeelLines.REMARKS`), Umstehende filmen Prügeleien und Unfälle, und wer eine gezogene Waffe sieht, läuft weg.
## Übernommen werden nur freie Figuren (`sys.is_free`), danach gehen sie wieder ihrer Wege.

var sys: Node
var game: Node
var filming: Array = []                  # [{ped, left, pos}]
var last_kind := ""
var _next := 12.0
var _tick := 0.0
var _react := {}                         # laufender Anlass: {kind, left, pos}
var _react_cd := 0.0
var _said := {}                          # Figur (Kennung) -> Zeit, ab der sie wieder etwas sagt
var _last_line := {}                     # Anlass -> zuletzt gesagter Satz
var _clock := 0.0
var _rng := RandomNumberGenerator.new()
var _on := {}
var _blood := 0.0                        # Blut an den Händen (Ereignis `player_bloody`), bis man sich wäscht


func setup(s: Node) -> void:
	sys = s
	game = s.game
	_rng.seed = 5601
	_on = {
		"punch_hit": func(d: Dictionary) -> void: _occasion("fight", d.get("pos", Vector3.ZERO), true),
		"melee_hit": func(d: Dictionary) -> void: _occasion("fight", d.get("pos", game.player_pos()), true),
		"vehicle_hit_ped": func(_d: Dictionary) -> void: _occasion("run_over", game.player_pos(), true),
		"vehicle_crashed": func(_d: Dictionary) -> void: _occasion("crash", game.player_pos(), true),
		"horn": func(d: Dictionary) -> void:            # manche schimpfen (Auftrag 63)
			if String(d.get("who", "")) == "player" and _rng.randf() < FeelBalance.HORN_SCOLD:
				_occasion("horn", d.get("pos", Vector3.ZERO), false),
		"player_bloody": func(d: Dictionary) -> void: _blood += float(d.get("amount", 0.2)),
		"player_washed": func(_d: Dictionary) -> void: _blood = 0.0,
		"vehicle_entered": func(d: Dictionary) -> void:
			if String(d.get("source", "own")) != "own":
				_occasion("theft", game.player_pos(), false),
	}
	for ev: String in _on:
		Events.on(ev, _on[ev])


func _exit_tree() -> void:
	for ev: String in _on:
		Events.off(ev, _on[ev])


func _process(delta: float) -> void:
	if not game.game_ready:
		return
	_clock += delta
	_next -= delta
	_react_cd -= delta
	_tick_filming(delta)
	if not _react.is_empty():
		_react["left"] = float(_react["left"]) - delta
		if float(_react["left"]) <= 0.0:
			var kind := String(_react["kind"])
			_react = {}
			if _speak(kind):
				_react_cd = FeelBalance.REACT_COOLDOWN
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 1.0
	if sys.indoors():
		return
	if game.player.weapon_drawn and game.player_mode() == "":
		_scare()
	if _next <= 0.0:
		_next = _rng.randf_range(FeelBalance.REMARK_EVERY[0], FeelBalance.REMARK_EVERY[1])
		if not _speak(occasion_now()):
			_next = 4.0                          # niemand da: bald wieder nachsehen


## Was fällt an der Person auf der Straße gerade am meisten auf? (oben gewinnt)
func occasion_now() -> String:
	var mode: String = game.player_mode()
	if sys.stars() > 0:
		return "wanted"
	if mode == "car":
		var v: Node = game.current_vehicle
		if v.has_meta("emergency_kind"):
			return "car_police"
		if float(v.get("damage")) > 35.0:
			return "wreck"
		return "car_taxi" if String(v.get("model_name")) == "taxi" else "car"
	if mode == "bike":
		return "bike"
	if _blood > 0.3:
		return "blood"
	if game.player.load_speed < 1.0:
		return "carry"
	var roll := _rng.randf()
	if roll < 0.25 and GameState.total_grams() > 60:
		return "smell"
	if roll < 0.5 and GameState.reputation >= 25.0:
		return "famous"
	if sys.rain() > 0.3 and roll < 0.8:
		return "rain"
	var hr := GameState.hour
	if hr >= 22.5 or hr < 5.0:
		return "night"
	if hr >= 17.0 and roll < 0.7:
		return "evening"
	return "morning" if hr < 10.0 else "day"


func _occasion(kind: String, pos: Vector3, film: bool) -> void:
	if not game.game_ready or sys.indoors():
		return
	if _react_cd <= 0.0 and _react.is_empty():
		_react = {"kind": kind, "left": _rng.randf_range(FeelBalance.REACT_DELAY[0], FeelBalance.REACT_DELAY[1])}
	if film:
		_film(pos)


## Jemand in der Nähe sagt den Satz. Gibt false zurück, wenn niemand passt.
func _speak(kind: String) -> bool:
	if not sys.quiet():
		return false
	var ped := _speaker(FeelBalance.REMARK_CAR_RANGE if game.player_mode() == "car" else FeelBalance.REMARK_RANGE)
	if ped == null:
		return false
	var text := _line(kind)
	last_kind = kind
	_said[ped.get_instance_id()] = _clock + FeelBalance.REMARK_PERSON_COOLDOWN
	sys.stats["remarks"] += 1
	sys.say(sys.name_of(ped), text, ped)
	Events.send("feel_remark", {"kind": kind, "ped": ped, "text": text})
	return true


func _line(kind: String) -> String:
	var list: Array = FeelLines.REMARKS.get(kind, FeelLines.REMARKS["day"])
	var text := String(list[_rng.randi() % list.size()])
	if text == _last_line.get(kind, ""):
		text = String(list[(list.find(text) + 1) % list.size()])
	_last_line[kind] = text
	var car: Variant = game.current_vehicle
	return text.replace("{auto}", String(car.get("model_name")).capitalize() if car != null else "Wagen")


## Wer etwas sagt: die nächste freie Figur, die im Bild und in Sicht ist und nicht gerade erst geredet hat.
func _speaker(reach: float) -> Pedestrian:
	var p: Vector3 = game.player_pos()
	var best: Pedestrian = null
	var best_d := reach
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null:
			continue
		var d := ped.global_position.distance_to(p)
		if d >= best_d or d < FeelBalance.REMARK_NEAR or float(_said.get(ped.get_instance_id(), 0.0)) > _clock:
			continue
		if not _may_talk(ped) or not sys.in_view(ped.global_position + Vector3(0, 1.4, 0)) or not sys.can_see(ped, p + Vector3(0, 1.4, 0)):
			continue
		best = ped
		best_d = d
	return best


## Auch wer flieht oder gafft, darf etwas rufen; nur eingreifen darf man bei ihm nicht.
func _may_talk(ped: Pedestrian) -> bool:
	return sys.is_free(ped) or (ped.role == "civil" and not ped.dead and ped.state == Pedestrian.State.FLEE)


# ------------------------------------------------------------------------------------------------ Waffe gesehen

## Wer eine gezogene Waffe aus der Nähe sieht, läuft. Einer je Sekunde: erst schaut einer, dann rennen alle.
func _scare() -> void:
	var p: Vector3 = game.player_pos()
	var best: Pedestrian = null
	var best_d := FeelBalance.GUN_SCARE_RANGE
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or not sys.is_free(ped):
			continue
		var d := ped.global_position.distance_to(p)
		if d < best_d and sys.can_see(ped, p + Vector3(0, 1.3, 0)):
			best = ped
			best_d = d
	if best == null:
		return
	if sys.quiet() and _react_cd <= 0.0:
		_react_cd = FeelBalance.REACT_COOLDOWN
		last_kind = "gun"
		sys.stats["remarks"] += 1
		sys.say(sys.name_of(best), _line("gun"), best)
	best.panic(p)
	sys.stats["scared"] += 1


# ------------------------------------------------------------------------------------------------ Filmen

func _film(pos: Vector3) -> void:
	if filming.size() >= FeelBalance.FILM_MAX or sys.stars() > 2:
		return
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or not sys.can_take(ped) or ped.temper == "flee":
			continue
		var d := ped.global_position.distance_to(pos)
		if d < FeelBalance.FILM_RANGE[0] or d > FeelBalance.FILM_RANGE[1] or not sys.can_see(ped, pos + Vector3(0, 1.2, 0)):
			continue
		if filming.any(func(f: Dictionary) -> bool: return f["ped"] == ped):
			continue
		ped.stand_still(true)
		ped.act_time = 1.0e9
		filming.append({"ped": ped, "left": _rng.randf_range(FeelBalance.FILM_SECONDS[0], FeelBalance.FILM_SECONDS[1]), "said": false})
		sys.stats["filmed"] += 1
		sys.voice_at("phone_photo", ped.global_position + Vector3(0, 1.4, 0))
		Events.send("feel_filmed", {"ped": ped, "pos": pos})
		return


func _tick_filming(delta: float) -> void:
	for f: Dictionary in filming.duplicate():
		var v: Variant = f["ped"]
		if not is_instance_valid(v) or (v as Pedestrian).state != Pedestrian.State.STAND:
			filming.erase(f)                     # flieht, liegt oder gehört jetzt jemand anderem
			continue
		var ped := v as Pedestrian
		ped.stand_yaw = ped.yaw_to(game.player_pos())
		f["left"] = float(f["left"]) - delta
		if not bool(f["said"]) and _react.is_empty() and sys.quiet() and ped.global_position.distance_to(game.player_pos()) < 14.0:
			f["said"] = true
			sys.say(sys.name_of(ped), String(FeelLines.FILM[_rng.randi() % FeelLines.FILM.size()]), ped)
		if float(f["left"]) <= 0.0:
			filming.erase(f)
			ped.stand_still(false)
			ped.act_time = 0.5                   # gleich geht es weiter


func reset_state() -> void:
	filming.clear()
	_react = {}
	_blood = 0.0
	_said.clear()
	_next = 12.0


func collect(add: Callable) -> void:
	add.call("Gefühl", "Jemand sagt etwas", func() -> String:
		return "Gesagt." if _speak(occasion_now()) else "Niemand in der Nähe.")
