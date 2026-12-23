class_name BrawlSystem
extends Node
## System „Schlägerei“ (Auftrag 63, Thema 11; docs/schlaegerei.md). Wie eine Figur kämpft, steht in `Pedestrian._do_fight`. Hier steht, was
## drumherum passiert: Umstehende mischen sich ein oder gehen aus dem Weg, jemand sucht von selbst Streit (rempelt, pöbelt, schlägt zu),
## Verlierer sagen, dass es reicht. Zusammen gehen nie mehr als `MAX_FIGHTERS` auf den Spieler los.
## Eigener Zufall, keine Abhängigkeit von anderen Systemen: ohne `feel` fehlen nur die Sätze, ohne `wanted` die Sterne.

const B = preload("res://scripts/brawl/brawl_balance.gd")

var game: Node
var enabled := B.ENABLED
var fighters: Array = []                 # Leute, die gerade auf den Spieler losgehen
var joiners: Array = []                  # [{id, left}]: gehen gleich dazwischen
var trouble := {}                        # {id, phase: "come"|"talk", t}: einer, der Streit sucht
var stats := {"fights": 0, "joined": 0, "trouble": 0, "bumps": 0, "attacked": 0, "left": 0, "lost": 0}
var trouble_in := 60.0                   # s bis zum nächsten, der Streit sucht (zählt nur, wenn man draußen zu Fuß ist)
var _rng := RandomNumberGenerator.new()
var _tick := 0.0
var _quiet := 99.0                       # s seit dem letzten Schlag
var _serial := 0
var _alone := 0                          # Schlägereien in Folge, bei denen keiner half


func setup(g: Node) -> void:
	game = g
	_rng.seed = B.SEED
	trouble_in = _rng.randf_range(B.TROUBLE_EVERY[0], B.TROUBLE_EVERY[1])
	Events.on("punch_hit", _on_punch)
	Events.on("fight_lost", _on_lost)
	Events.on("cheats_collect", _on_cheats)


func _exit_tree() -> void:
	Events.off("punch_hit", _on_punch)
	Events.off("fight_lost", _on_lost)
	Events.off("cheats_collect", _on_cheats)


func _physics_process(delta: float) -> void:
	if not enabled or not bool(game.game_ready):
		return
	_quiet += delta
	for j: Dictionary in joiners.duplicate():
		j["left"] = float(j["left"]) - delta
		if float(j["left"]) <= 0.0:
			joiners.erase(j)
			_join(_ped(int(j["id"])))
	if not trouble.is_empty():
		_step_trouble(delta)
	elif B.TROUBLE_ENABLED and _on_foot() and fighters.is_empty():
		trouble_in -= delta
		if trouble_in <= 0.0:
			trouble_in = _rng.randf_range(B.TROUBLE_EVERY[0], B.TROUBLE_EVERY[1]) if start_trouble() else B.TROUBLE_RETRY
	_tick -= delta
	if _tick <= 0.0:
		_tick = B.TICK
		_count_fighters()


## Wer kämpft gerade? Jeder kennt die anderen, damit sie nicht ineinander stehen.
func _count_fighters() -> void:
	var now: Array = []
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped != null and ped.state == Pedestrian.State.FIGHT and not ped.dead:
			now.append(ped)
	if now.is_empty() and fighters.is_empty():
		return
	fighters = now
	for ped: Pedestrian in now:
		ped.brawl_mates = now if now.size() > 1 else []


# ------------------------------------------------------------------------------------------------ Umstehende

func _on_punch(d: Dictionary) -> void:
	if not enabled:
		return
	var ped := d.get("target") as Pedestrian
	if ped == null or not is_instance_valid(ped):
		return
	var fresh := _quiet > B.FIGHT_MEMORY
	_quiet = 0.0
	if not trouble.is_empty() and int(trouble["id"]) == ped.get_instance_id():
		_end_trouble(ped)                        # du hast zuerst zugeschlagen: ab jetzt ist es ein Kampf
	if not fresh:
		return
	stats["fights"] += 1
	if ped.state == Pedestrian.State.FIGHT:
		_say(ped, B.HIT_LINES)
	_watchers(ped)


func _watchers(victim: Pedestrian) -> void:
	var armed: bool = game.player.weapon_drawn or game.player.melee_drawn
	var near: Array = []
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or ped == victim or not _free(ped):
			continue
		var dist := ped.global_position.distance_to(victim.global_position)
		if dist < B.JOIN_RANGE and _sees(ped, victim.global_position):
			near.append([dist, ped])
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var want := 0
	if B.JOIN_ENABLED and not armed and near.any(func(e: Array) -> bool: return e[1].temper == "fight"):
		if _rng.randf() < B.JOIN_CHANCE or _alone >= B.JOIN_AFTER:       # keine langen Strecken, in denen nie jemand hilft
			want = 2 if _rng.randf() < B.JOIN_SECOND else 1
			_alone = 0
		else:
			_alone += 1
	for e: Array in near:
		var ped: Pedestrian = e[1]
		if want > 0 and ped.temper == "fight" and _count() < B.MAX_FIGHTERS:
			want -= 1
			joiners.append({"id": ped.get_instance_id(), "left": _rng.randf_range(B.JOIN_DELAY[0], B.JOIN_DELAY[1])})
			ped.stand_still(false)
			ped.stand_yaw = ped.yaw_to(victim.global_position)
		elif float(e[0]) < B.BACK_OFF and ped.temper == "flee":
			ped.confront(victim.global_position, false)


func _count() -> int:
	return fighters.size() + joiners.size()


func _join(ped: Pedestrian) -> void:
	if ped == null or not _free(ped) or GameState.down or not _on_foot() or game.player.weapon_drawn or fighters.size() >= B.MAX_FIGHTERS:
		return
	ped.confront(game.player_pos(), true)
	stats["joined"] += 1
	_say(ped, B.JOIN_LINES)
	Events.send("brawl_joined", {"ped": ped})


func _on_lost(d: Dictionary) -> void:
	var ped := d.get("ped") as Pedestrian
	if ped == null or not is_instance_valid(ped):
		return
	stats["lost"] += 1
	if ped.has_meta("started_it"):
		ped.remove_meta("started_it")            # ab jetzt wehrt er sich nicht mehr: weiterprügeln ist deine Sache
	_say(ped, B.LOST_LINES)


# ------------------------------------------------------------------------------------------------ Streit suchen

## Jemand in der Nähe kommt her und sucht Streit. `who` gibt eine bestimmte Figur vor (Testmenü, Prüfung). false = gerade niemand da.
func start_trouble(who: Pedestrian = null) -> bool:
	if not trouble.is_empty() or GameState.down:
		return false
	if who == null:
		if _stars() > 0 or game.player.weapon_drawn or game.player.melee_drawn:
			return false
		var best := 1.0e9
		for n in get_tree().get_nodes_in_group("pedestrians"):
			var ped := n as Pedestrian
			if ped == null or ped.temper != "fight" or ped.beaten or not _free(ped):
				continue
			var dist := ped.global_position.distance_to(game.player_pos())
			if dist < B.TROUBLE_RANGE[0] or dist > B.TROUBLE_RANGE[1] or dist > best or not _sees(ped, game.player_pos()):
				continue
			best = dist
			who = ped
	if who == null:
		return false
	trouble = {"id": who.get_instance_id(), "phase": "come", "t": 0.0}
	who.set_meta("keep_live", true)
	who.go_to(game.player_pos(), B.TROUBLE_WALK)
	stats["trouble"] += 1
	return true


func _step_trouble(delta: float) -> void:
	var ped := _ped(int(trouble["id"]))
	if ped == null or ped.dead or not ped.on_feet() or ped.state in [Pedestrian.State.FLEE, Pedestrian.State.THREAT, Pedestrian.State.FIGHT]:
		_end_trouble(ped)
		return
	var t := float(trouble["t"]) + delta
	trouble["t"] = t
	var pp: Vector3 = game.player_pos()
	var dist := Vector2(ped.global_position.x - pp.x, ped.global_position.z - pp.z).length()
	if not _on_foot() or WorldDepth.apart(ped.global_position, pp):
		_walk_off(ped)
		return
	if String(trouble["phase"]) == "come":
		if dist < B.TROUBLE_BUMP:
			_bump(ped, pp)
		elif t > B.TROUBLE_GIVE_UP:
			_walk_off(ped)
		elif fmod(t, 0.4) < delta:
			ped.go_to(pp, B.TROUBLE_WALK)
			if ped.state == Pedestrian.State.ORDER and dist < 1.3:
				ped.velocity += (pp - ped.global_position).normalized() * 0.5       # die letzten Schritte endet der Weg vor den Füßen
		if String(trouble.get("phase", "")) == "come" and dist < 1.35 and ped.state == Pedestrian.State.STAND:
			_bump(ped, pp)
		return
	ped.stand_yaw = ped.yaw_to(pp)
	if dist > B.TROUBLE_LEAVE:
		_say(ped, B.LEAVE_LINES)
		_walk_off(ped)
	elif t > B.TROUBLE_WAIT:
		if _rng.randf() < B.TROUBLE_FIGHT:
			_attack(ped)
		else:
			_say(ped, B.COOL_LINES)
			_walk_off(ped)


func _bump(ped: Pedestrian, pp: Vector3) -> void:
	trouble["phase"] = "talk"
	trouble["t"] = 0.0
	stats["bumps"] += 1
	ped.stand_still(false)
	ped.act_time = 30.0
	ped.stand_yaw = ped.yaw_to(pp)
	var push := pp - ped.global_position
	push.y = 0.0
	game.player.velocity += push.normalized() * B.TROUBLE_PUSH
	game.player.damage_shake = maxf(game.player.damage_shake, 0.35)
	ped.play_action(&"Interact")
	Sfx.play_at("cloth", ped.global_position + Vector3(0, 1.2, 0), -2.0)
	_say(ped, B.BUMP_LINES)
	Events.send("brawl_bump", {"ped": ped})


func _attack(ped: Pedestrian) -> void:
	stats["attacked"] += 1
	ped.set_meta("started_it", true)
	_end_trouble(ped)
	ped.confront(game.player_pos(), true)


func _walk_off(ped: Pedestrian) -> void:
	stats["left"] += 1
	_end_trouble(ped)
	if ped != null:
		ped.stand_still(false)
		ped.act_time = 0.4                       # gleich geht er seiner Wege


func _end_trouble(ped: Pedestrian) -> void:
	trouble = {}
	if ped != null:
		ped.remove_meta("keep_live")


# ------------------------------------------------------------------------------------------------ Hilfen

func _ped(id: int) -> Pedestrian:
	return instance_from_id(id) as Pedestrian if is_instance_id_valid(id) else null


## Gehört die Figur gerade niemandem (Besitzregel, docs/zusammenspiel.md)?
func _free(ped: Pedestrian) -> bool:
	if not is_instance_valid(ped) or not ped.is_inside_tree() or ped.role != "civil" or ped.dead or ped.detail >= 2 or ped.is_protected():
		return false
	if ped.has_meta("crew") or ped.has_meta("feel") or ped.has_meta("interactable") or ped.has_meta("keep_live"):
		return false
	if ped.is_in_group("customers") or ped.is_in_group("clerks") or ped.is_in_group("life_people") or String(ped.name).begins_with("Fahrgast") or String(ped.name).begins_with("Wart"):
		return false
	return ped.state in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE, Pedestrian.State.STAND]


func _sees(ped: Pedestrian, p: Vector3) -> bool:
	if WorldDepth.apart(ped.global_position, p):
		return false
	var q := PhysicsRayQueryParameters3D.create(ped.global_position + Vector3(0, 1.55, 0), p + Vector3(0, 1.3, 0), 1)
	return ped.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Draußen zu Fuß und ansprechbar? Nur dann sucht jemand Streit.
func _on_foot() -> bool:
	if game.player_mode() != "" or game.busy_scene or GameState.down or not game.player.can_act() or game.menus.is_open():
		return false
	var f: Variant = game.systems.get("feel")
	return f == null or not f.indoors()


func _stars() -> int:
	var w: Variant = game.systems.get("wanted")
	return int(w.get("level")) if w != null else 0


func _say(ped: Pedestrian, lines: Array) -> void:
	var f: Variant = game.systems.get("feel")
	if f == null or ped == null:
		return
	f.say(f.name_of(ped), String(lines[_rng.randi() % lines.size()]), ped)


func _on_cheats(d: Dictionary) -> void:
	var add: Callable = d.get("add", Callable())
	if not add.is_valid():
		return
	add.call("Schlägerei", "Jemand sucht Streit", func() -> String:
		var ped := spawn_ahead(6.0, 0.0)
		ped.temper = "fight"
		return "Da kommt einer" if start_trouble(ped) else "Es ist schon einer da")
	add.call("Schlägerei", "Zwei gehen auf dich los", func() -> String:
		for k in 2:
			var ped := spawn_ahead(6.0, k * 1.6 - 0.8)
			ped.set_meta("started_it", true)
			ped.confront(game.player_pos(), true)
		return "Zwei Leute greifen an")


## Eine neue Figur `dist` Meter vor dem Spieler, um `side` quer verschoben.
func spawn_ahead(dist: float, side: float) -> Pedestrian:
	_serial += 1
	var ped := Pedestrian.new()
	game.peds.add_child(ped)
	ped.setup(63000 + _serial, {}, "civil")
	var b: Basis = game.player.global_transform.basis
	var want: Vector3 = game.player_pos() - b.z * dist + b.x * side
	ped.global_position = NavPoints.closest_any(ped.get_world_3d().navigation_map, want) + Vector3(0, 0.1, 0)
	ped.look_yaw = ped.yaw_to(game.player_pos())
	ped.rotation.y = ped.look_yaw
	return ped
