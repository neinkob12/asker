class_name ActionsSystem
extends Node
## System „Aktionen“ (Auftrag 55, Strang `actions`): mehr Möglichkeiten für den Spieler. `main.gd` lädt es über `SYSTEMS`.
## Aufbau, Bedienung und Stellwerte: docs/aktionen.md, Zahlen in `ActionsBalance`; jede Fähigkeit hat einen eigenen Schalter.
##
##  * Passanten ausrauben (`ActionRob`): Fernwaffe auf eine Figur, die die Hände hebt, dann E.
##  * Taschendiebstahl (`ActionPick`): von hinten, E halten.
##  * Schießen aus dem Auto (`ActionDriveBy`): Pistole, Revolver, Maschinenpistole bleiben im Auto in der Hand.
##  * Gegenstände aufheben und werfen (`ActionThrow`, `Throwable`): Flaschen, Dosen, Steine, Ziegel.
##  * Nahkampf (`ActionMelee`): schwerer Schlag, Dreier-Kombination, Ausweichen, Schubsen, Ausdauer.
## Kennt andere Systeme nur über Ereignisse und `has_method`: `crime` (die Waffen: `armory`), `shops` (Türen für die Flaschen),
## `cheats_collect` (Testmenü). Fehlt eines, läuft der Rest. Neue Tasten: Alt (Ausweichen), F (Schubsen), G (Ding ablegen).
## Sendet `carry_started`, `carry_ended`, `carry_failed`, `carry_blocked`, `weapon_found`, `robbery_ped`, `pickpocket`, `driveby_shot`, `thrown`, `throw_picked`, `throwable_hit`, `throwable_shattered`, `shoved`.

const SAVE_ID := "actions"

var game: Node
var player: Player
var hud_ui: ActionsHud
var rob: ActionRob
var pick: ActionPick
var driveby: ActionDriveBy
var throwing: ActionThrow
var melee: ActionMelee
var enabled := true
var test_hold := false                # Prüfhaken: gilt als „E gehalten“
var test_attack := false              # Prüfhaken: gilt als „linke Maustaste gedrückt“
var test_captured := false            # Prüfhaken: gilt als „Maus erfasst“ (ohne Fenster kann man sie nicht erfassen)
var last_hint := ""
var _lots_done := false
var _hint_t := 0.0


func setup(g: Node) -> void:
	game = g
	name = "System_actions"
	player = g.get("player") as Player
	enabled = ActionsBalance.ENABLED and String((g.get("args") as Dictionary).get("actions", "1")) != "0" and player != null
	hud_ui = ActionsHud.new()
	hud_ui.name = "Anzeige"
	add_child(hud_ui)
	hud_ui.hud = game.hud                             # Auftrag 56: Ausdauer sitzt an der Karte
	hud_ui.setup()
	rob = ActionRob.new()
	rob.name = "Ausrauben"
	pick = ActionPick.new()
	pick.name = "Taschendiebstahl"
	driveby = ActionDriveBy.new()
	driveby.name = "AusDemAuto"
	throwing = ActionThrow.new()
	throwing.name = "Werfen"
	melee = ActionMelee.new()
	melee.name = "Nahkampf"
	for n in [rob, pick, driveby, throwing, melee]:
		add_child(n)
	rob.setup(self)
	pick.setup(self)
	throwing.setup(self)
	melee.setup(self)
	driveby.setup(self, _armory())
	if enabled:
		player.attack_hooked = ActionsBalance.MELEE_ENABLED or ActionsBalance.THROW_ENABLED
		Controls.add_key("dodge", KEY_ALT, "Alt + A/D/W/S  Ausweichen (A oder D doppelt tippen geht auch)")
		Controls.add_key("shove", KEY_F, "F  Schubsen (aus dem Lauf wirft es um)")
		Controls.add_key("drop_item", KEY_G, "G  Ding in der Hand ablegen")
		Controls.add_help("E  lose Dinge hochheben (Kasten, Stuhl, Tonne …): Schweres schleppen · linke Maustaste halten: werfen · rechte: als Deckung heben")
		Controls.add_help("R mit einer Flasche in der Hand  Boden abschlagen · mit Papier in der Hand: Flieger falten")
		Controls.add_help("Linke Maustaste halten  schwerer Schlag · mit Flasche in der Hand: werfen")
		Controls.add_help("E bei gezogener Waffe vor einer Figur mit erhobenen Händen  Ausrauben · E halten im Rücken einer Figur  Taschendiebstahl")
		Controls.add_help("Q im Auto  Waffe ziehen, linke Maustaste schießt aus dem Fenster")
		for a in ["dodge", "shove", "drop_item"]:
			if not InputMap.has_action(a):
				InputMap.add_action(a)              # Taste schon vergeben: die Aktion bleibt ohne Taste, das Abfragen wirft nichts
	else:
		player.attack_hooked = false
	Events.on("cheats_collect", _on_cheats_collect)
	Events.on("game_ready", _on_game_ready)
	Events.on("weapon_fired", rob.on_shot)
	Events.on("wheel_collect", _on_wheel_collect)
	GameState.register_section(SAVE_ID, Callable(self, "_save_section"), Callable(self, "_load_section"), Callable(self, "_reset_section"))
	GameState.new_game_started.connect(_reset_section)
	GameState.died.connect(_cancel_all)
	GameState.arrested.connect(_on_arrested)
	print("Aktionen: %s" % ("an" if enabled else "aus"))


func _exit_tree() -> void:
	Events.off("cheats_collect", _on_cheats_collect)
	Events.off("game_ready", _on_game_ready)
	Events.off("weapon_fired", rob.on_shot)
	Events.off("wheel_collect", _on_wheel_collect)
	if GameState.new_game_started.is_connected(_reset_section):
		GameState.new_game_started.disconnect(_reset_section)
	if GameState.died.is_connected(_cancel_all):
		GameState.died.disconnect(_cancel_all)
	if GameState.arrested.is_connected(_on_arrested):
		GameState.arrested.disconnect(_on_arrested)
	if player != null and is_instance_valid(player):
		player.attack_hooked = false
		player.invuln_left = 0.0
	if driveby != null and driveby.armory != null and is_instance_valid(driveby.armory):
		driveby.armory.set("car_ok_fn", Callable())


# ====================================================================================================== Hilfen

## Die Waffen des Spielers (System `crime`), untypisiert; null, wenn es das System nicht gibt.
func _armory() -> Variant:
	var systems: Variant = game.get("systems")
	if systems == null:
		return null
	var crime: Variant = (systems as Dictionary).get("crime")
	return crime.get("armory") if crime != null else null


## Strahl vom Blick des Spielers nach vorn über die Ebenen `mask`. Leer, wenn nichts getroffen wird.
func look_ray(mask: int, dist: float) -> Dictionary:
	var cam: Camera3D = player.camera
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_transform.basis.z * dist, mask)
	q.exclude = [player.get_rid()]
	return game.get_world_3d().direct_space_state.intersect_ray(q)


func flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Sichtlinie über die Welt (Ebene 1).
func los(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return game.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Steht der Spieler zu Fuß und kann handeln (nicht im Menü, nicht in einer Blende, nicht am Boden)?
func _aboard() -> bool:
	return player != null and player.active and not GameState.down and String(game.call("player_mode")) == "ride" and not bool(player.ride.get("driving")) \
			and not bool(game.get("busy_scene")) and not game.menus.is_open()


func on_foot() -> bool:
	if player == null or not player.active or GameState.down:
		return false
	if game.get("current_vehicle") != null or String(game.call("player_mode")) != "":
		return false
	var menus: Variant = game.get("menus")
	if menus != null and bool((menus as Object).call("is_open")):
		return false
	return not bool(game.get("busy_scene"))


func _on_game_ready(_d: Dictionary) -> void:
	_spawn_lots_once()


func _spawn_lots_once() -> void:
	if _lots_done or not enabled or not ActionsBalance.THROW_ENABLED:
		return
	_lots_done = true
	throwing.spawn_lots()


func _on_arrested(_grams: int, _money: float) -> void:
	_cancel_all()


## Ein Menü hält das Spiel an: Wer gerade ausholt (Schlag, Wurf), holt danach nicht weiter aus. Die Maustaste wurde im Menü losgelassen,
## sonst schlüge oder würfe die Figur nach dem Schließen von selbst zu (wie bei `Armory`).
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and melee != null and throwing != null and hud_ui != null:
		melee.holding = false
		throwing.stop_charge()
		hud_ui.set_bar(false)


func _cancel_all() -> void:
	rob.abort()
	pick.abort()
	melee.holding = false
	throwing.stop_charge()
	throwing.carry.drop_all()                           # tot oder festgenommen: Was in den Händen war, liegt da
	hud_ui.set_bar(false)


# ====================================================================================================== Takt und Eingabe

func _physics_process(delta: float) -> void:
	if not enabled or game == null or not bool(game.get("game_ready")):
		return
	_spawn_lots_once()
	driveby.tick(delta)
	var foot := on_foot()
	if foot:
		rob.tick(delta)
		pick.tick(delta)
		throwing.tick(delta)
		_attack_input()
	else:
		if rob.active:
			rob.abort()
		if pick.active:
			pick.abort()
		var aboard := _aboard()
		if aboard:                                          # Fahrgast in Bahn oder Bus: Faust und Wurf gehen auch dort (Auftrag 67)
			throwing.tick(delta)
			_attack_input()
		elif throwing.charging:
			throwing.stop_charge()
		if throwing.carry.body != null:
			if game.get("current_vehicle") != null or String(game.call("player_mode")) != "" or GameState.down:
				throwing.carry.drop_all()               # ins Auto passt nur, was in die Tasche passt
			else:
				throwing.carry.tick(delta)              # Gespräch oder Blende: Das Ding bleibt in den Händen
		if melee.holding and not aboard:
			melee.holding = false
			hud_ui.set_bar(false)                       # sonst bliebe der Balken „Schwerer Schlag“ nach dem Einsteigen stehen
		if not aboard:
			hud_ui.set_held(driveby.hint())             # im Auto: Hinweis zum Schießen aus dem Fenster
	melee.tick(delta)
	if foot and Input.is_action_just_pressed("drop_item"):
		throwing.drop_held()
	if foot and InputMap.has_action("reload") and Input.is_action_just_pressed("reload"):
		if not throwing.break_bottle():
			throwing.fold_paper()
	_update_hint(delta, foot)


## Die linke Maustaste: mit Ding in der Hand ausholen und werfen, sonst Faust (Tippen oder Halten).
func _attack_input() -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or test_captured
	var down := Input.is_action_pressed("attack") or test_attack
	var pressed := Input.is_action_just_pressed("attack") and captured
	if throwing.charging or (pressed and ActionsBalance.THROW_ENABLED and throwing.has_item() and throwing.usable()):
		if pressed:
			throwing.begin_charge()
		if throwing.charging and (not down or not captured):
			throwing.release()
		return
	if throwing.carry.body != null and throwing.carry.two:
		return                                         # beide Hände sind voll
	if not ActionsBalance.MELEE_ENABLED:
		if pressed:
			player.punch_now()                     # Faust wie sonst: ohne Nahkampf-Feinschliff schlägt der Tipp sofort zu (der Haken sitzt wegen des Werfens)
		return
	if melee.holding or pressed:
		if pressed:
			melee.begin_hold()
		if melee.holding and not down:
			melee.end_hold()


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or not event.is_action_pressed("interact") or not on_foot():
		return
	if rob.on_interact() or pick.on_interact() or throwing.on_interact():
		get_viewport().set_input_as_handled()


func _update_hint(delta: float, foot: bool) -> void:
	_hint_t -= delta
	if _hint_t > 0.0:
		return
	_hint_t = 0.08                 # Strahlen nur etwa zwölfmal je Sekunde
	var text := ""
	if foot and player.focus == "" and not rob.active and not pick.active:
		text = rob.hint()
		if text == "":
			text = pick.hint()
		if text == "":
			text = throwing.hint()
	if text != last_hint:
		last_hint = text
		hud_ui.set_hint(text)


# ====================================================================================================== Testmenü

func _on_cheats_collect(d: Dictionary) -> void:
	var add: Callable = d.get("add", Callable())
	if not add.is_valid() or not enabled:
		return
	if ActionsBalance.THROW_ENABLED:
		add.call("Aktionen", "Wurfflaschen erhalten", func() -> String:
			for i in ActionsBalance.THROW_GIVE_COUNT:
				throwing.carried.append("bottle")
			throwing._refresh_held()
			return "%d Flaschen in der Hand (Linke Maustaste halten und loslassen wirft)" % ActionsBalance.THROW_GIVE_COUNT)
		add.call("Aktionen", "Ziegel, Stein und Dose erhalten", func() -> String:
			for k in ["brick", "stone", "can"]:
				throwing.carried.append(k)
			throwing._refresh_held()
			return "Ziegel, Stein und Dose in der Hand")
		add.call("Aktionen", "Dinge zum Hochheben (Reihe vor dir)", func() -> String: return place_things())
		add.call("Aktionen", "Fundstücke vor dir (Latte, Brechstange, Schlagring)", func() -> String:
			var fwd := -player.global_transform.basis.z
			var i := 0
			for id in [WeaponDefs.PLANK, WeaponDefs.CROWBAR, WeaponDefs.KNUCKLES]:
				throwing.put_found(id, player.global_position + fwd * 1.5 + player.global_transform.basis.x * (0.5 * i - 0.5), player.rotation.y)
				i += 1
			return "Latte, Brechstange und Schlagring liegen vor dir (E)")
	if ActionsBalance.ROB_ENABLED or ActionsBalance.PICK_ENABLED:
		add.call("Aktionen", "Passanten-Szene (Opfer vor dir)", func() -> String: return place_victim())
	add.call("Aktionen", "Ausdauer füllen", func() -> String:
		melee.stamina = ActionsBalance.STAMINA_MAX
		return "Ausdauer voll")


## Einträge für das Auswahlrad (System `wheel`): das große Ding in den Händen. Waffen und den Stapel kleiner Dinge liest das Rad selbst.
func _on_wheel_collect(d: Dictionary) -> void:
	if not enabled or not throwing.carry.holding() or bool(d.get("in_car", false)) or not (d.get("items") is Array):
		return
	var c := throwing.carry
	(d["items"] as Array).append({"id": "carry", "group": "throw", "name": CarryBalance.name_of(c.kind), "count": "%s kg" % _kg(c.mass), "icon": "throw",
		"text": "In beiden Händen. Wer etwas anderes nimmt, lässt es fallen." if c.two else "In der Hand.", "active": true, "ok": true, "why": "", "use": func() -> void: pass})


static func _kg(m: float) -> String:
	return str(roundi(m)) if m >= 1.0 else ("%.1f" % m).replace(".", ",")


## Stellt je ein Ding jeder Masseklasse in eine Reihe vor den Spieler (Testmenü, Bilder).
func place_things() -> String:
	var props: Variant = game.get("physprops")
	if props == null:
		return "Hier gibt es keine losen Dinge"
	var b := player.global_transform.basis
	var kinds := ["cone", "chair", "crate", "table", "bin240", "planter", "fruitcrate"].filter(func(k: String) -> bool: return bool((props as Object).call("has_model", k)))
	for i in kinds.size():
		var at := player.global_position - b.z * 2.4 + b.x * (1.1 * (i - (kinds.size() - 1) * 0.5)) + Vector3(0, 0.05, 0)
		(props as Object).call("make_body", kinds[i], Transform3D(Basis(Vector3.UP, player.rotation.y), at))
	return "Hütchen, Stuhl, Kasten, Tisch, Tonne, Pflanzkübel und Obstkiste stehen vor dir (E hebt an)"


## Setzt die nächste Zivilfigur drei Meter vor den Spieler, mit dem Rücken zu ihm (Taschendiebstahl: ranschleichen und E halten;
## Ausrauben: Fernwaffe ziehen und auf sie zielen). Gibt den Satz für das Testmenü zurück.
func place_victim() -> String:
	var best: Pedestrian = null
	var best_d := 1.0e9
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var p := n as Pedestrian
		if p == null or p.dead or p.role != "civil" or p.is_in_group("clerks") or p.is_protected():
			continue
		var d := flat_dist(p.global_position, player.global_position)
		if d < best_d:
			best_d = d
			best = p
	if best == null:
		return "Keine Figur in der Nähe"
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var pos := player.global_position + fwd * 3.0
	best.global_position = Vector3(pos.x, player.global_position.y, pos.z)
	best.stand_still(false)
	best.stand_timer = 30.0                              # bleibt eine Weile stehen (sonst geht er nach ein paar Sekunden weiter)
	best.look_yaw = atan2(fwd.x, fwd.z)                  # blickt vom Spieler weg
	best.stand_yaw = best.look_yaw
	best.look_yaw_cur = best.look_yaw
	best.rotation.y = best.look_yaw
	return "Figur vor dir (Rücken zu dir): E halten = Taschen durchsuchen, mit gezogener Waffe zielen = Hände hoch, dann E"


# ====================================================================================================== Speichern

func _save_section() -> Dictionary:
	return {
		"rob": rob.save(),
		"pick": pick.save(),
		"stamina": melee.stamina,
		"stats": stats(),
		"found": throwing.found_taken.duplicate(),
	}


func _load_section(d: Dictionary) -> void:
	if d.get("rob") is Dictionary:
		rob.load_data(d["rob"])
	if d.get("pick") is Dictionary:
		pick.load_data(d["pick"])
	throwing.found_taken = []
	if d.get("found") is Array:
		for spot in d["found"]:
			throwing.found_taken.append(String(spot))
		for n in get_tree().get_nodes_in_group("found_weapons"):
			if throwing.found_taken.has((n as FoundWeapon).spot):
				n.queue_free()
	melee.stamina = clampf(float(d.get("stamina", ActionsBalance.STAMINA_MAX)), 0.0, ActionsBalance.STAMINA_MAX)


func _reset_section() -> void:
	if rob == null:
		return
	rob.reset()
	pick.reset()
	melee.reset()
	throwing.reset()
	_lots_done = false
	last_hint = ""
	hud_ui.set_hint("")


## Zähler für Prüfskripte und Anzeige.
func stats() -> Dictionary:
	return {
		"robbed": rob.count_ok, "rob_resisted": rob.count_resisted, "picked": pick.count_ok, "pick_caught": pick.count_fail,
		"driveby_shots": driveby.shots, "thrown": throwing.thrown_total, "heavy": int(melee.counts["heavy"]),
		"dodges": int(melee.counts["dodge"]), "shoves": int(melee.counts["shove"]),
	}
