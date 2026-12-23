extends Node
## System „Überfälle“ (Auftrag 54): Schusswaffen, Blut, Ladenüberfälle, Autodiebstahl, Waffenhändler und die Verdrahtung der
## zurückschießenden Streife. `main.gd` lädt es über `SYSTEMS` und ruft `setup(game)`. Alles Weitere steht in docs/ueberfaelle.md.
##
## Bestandteile (alle als Kinder): `audio` (CrimeAudio), `gore` (Gore: Blut, Einschüsse, Funken), `armory` (Waffen des Spielers),
## `hud_ui` (CrimeHud), `robbery` (Robbery), `panic` (Panic), `dealer` (ArmsDealer).
## Hört auf `crime` (→ Streife), `alarm` (→ Streife), `vehicle_entered` (Autodiebstahl) und die Spielstand-Signale.

var game: Node
var audio: CrimeAudio
var gore: Gore
var armory: Armory
var hud_ui: CrimeHud
var robbery: Robbery
var panic: Panic
var dealer: ArmsDealer
var blood_on := true
var aimed: Pedestrian = null              # auf wen der Spieler gerade zielt
var thefts := 0                           # gemeldete Autodiebstähle (Prüfskripte)
var _owner_rng := RandomNumberGenerator.new()
var _watch_t := 0.0
var _threatened: Dictionary = {}          # Instanz-ID -> Pedestrian, die gerade bedroht werden
var _no_threat_for := {}                  # Instanz-ID -> Sekunden seit dem letzten Zielen


func setup(g: Node) -> void:
	game = g
	_owner_rng.seed = CrimeBalance.OWNER_SEED
	audio = CrimeAudio.new()
	audio.name = "Klang"
	add_child(audio)
	gore = Gore.new()
	gore.name = "Blut"
	add_child(gore)
	var fx := GunFx.new()
	fx.name = "Schussbild"
	add_child(fx)
	ShotSurface.prepare()
	armory = Armory.new()
	armory.name = "Waffen"
	add_child(armory)
	armory.setup(game, game.player, game.player.hands)
	armory.gore = gore
	armory.audio = audio
	hud_ui = CrimeHud.new()
	hud_ui.name = "Anzeige"
	add_child(hud_ui)
	hud_ui.setup(game.hud)
	robbery = Robbery.new()
	robbery.name = "Ueberfall"
	add_child(robbery)
	robbery.setup(game, armory, hud_ui, audio)
	panic = Panic.new()
	panic.name = "Panik"
	add_child(panic)
	dealer = ArmsDealer.new()
	dealer.name = "Waffenhaendler"
	add_child(dealer)
	dealer.setup(game, armory)
	_apply_blood()
	_wire_patrol()
	_wire_input()
	_wire_events()
	armory.fired.connect(_on_armory_hit)
	game.player.hands.shell_landed.connect(audio.casing)
	armory.swung.connect(_on_armory_hit)
	GameState.register_section("crime", _save, _load, _reset)
	if game.args.has("pistol"):
		armory.give(WeaponDefs.PISTOL)
		if String(game.args["pistol"]) == "draw":
			Events.on("game_ready", func(_d: Dictionary) -> void: armory.draw())
	if game.args.has("waffe"):
		# Entwicklungshilfe: `--waffe=revolver,bat` oder `--waffe=all` gibt die Waffen voll geladen und zieht die erste
		var ids := WeaponDefs.parse_arg(String(game.args["waffe"]))
		for id in ids:
			armory.give(String(id))
		if not ids.is_empty():
			Events.on("game_ready", func(_d: Dictionary) -> void: armory.draw(String(ids[0])))
	if game.args.has("crimeshot"):
		Events.on("game_ready", func(_d: Dictionary) -> void: _dev_scene(String(game.args["crimeshot"])))


## Entwicklungshilfe für Bilder (`--pistol=draw` zieht die Pistole, `--crimeshot=ped|cop` stellt eine Szene): `ped` erschießt einen
## Passanten fünf Meter vor dem Spieler, `cop` lässt einen Beamten auf den bewaffneten Spieler zielen.
func _dev_scene(kind: String) -> void:
	for i in 6:
		await get_tree().physics_frame
	var pl: Player = game.player
	armory.give(WeaponDefs.PISTOL)
	armory.spread_override = 0.0
	armory.draw()
	armory.cooldown = 0.0
	var fwd := -pl.global_transform.basis.z
	if kind == "ped":
		var ped: Pedestrian = game.peds.peds[1]
		ped.global_position = pl.global_position + fwd * 5.0
		ped.stand_still(false)
		await get_tree().physics_frame
		await get_tree().physics_frame
		for k in 2:
			armory.cooldown = 0.0
			armory.try_fire((ped.global_position + Vector3(0, 1.0, 0) - pl.camera.global_position).normalized())
			await get_tree().create_timer(0.35).timeout
	elif kind == "cop":
		var cop: Pedestrian = game.patrol.officers[0]
		cop.global_position = pl.global_position + fwd * 7.0
		cop.look_yaw = atan2(pl.global_position.x - cop.global_position.x, pl.global_position.z - cop.global_position.z)
		game.patrol.wait_left = 99.0
		GameState.set_attention(90.0)
		game.patrol.hostile_left = CrimeBalance.HOSTILE_HOLD
		game.patrol.start_chase()


func _wire_input() -> void:
	Controls.add_key("weapon_toggle", KEY_Q, "Q  Waffe ziehen / wegstecken (die zuletzt benutzte)")
	Controls.add_key("reload", KEY_R, "R  Nachladen")
	var keys := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]
	for i in keys.size():
		Controls.add_key("weapon_%d" % (i + 1), keys[i])
	Controls.add_help("1 bis 9 und 0  Waffe wählen (Pistole, Revolver, Schrot, MP, Schläger, Messer, Brechstange, Schlagring, Latte, Scherbe) · Mausrad schaltet durch")
	Controls.add_help("Schusswaffe: Linke Maustaste schießen (MP: halten) · Rechte Maustaste zielen · auf einen Verkäufer zielen = Überfall")
	Controls.add_help("Schläger, Brechstange, Latte: Linke Maustaste halten holt aus, loslassen schlägt zu, rechte Maustaste deckt")
	Controls.add_help("Messer: Linke Maustaste sticht in die Stelle, auf die du schaust · Rechte Maustaste halten zielt, dann links = werfen · mit E wieder aufheben")
	game.menus.add_pause_toggle("Blut", func() -> int: return gore.level, func(v: int) -> void: set_blood_level(v), GoreBalance.LEVEL_NAMES)


func _wire_patrol() -> void:
	var p: Patrol = game.patrol
	if p == null:
		return
	p.player_armed_fn = func() -> bool: return armory.drawn()
	p.shoot_allowed_fn = func() -> bool: return not game.busy_scene and not GameState.down
	p.audio = audio
	p.shot_at_player.connect(_on_cop_shot)


func _wire_events() -> void:
	Events.on("crime", _on_crime)
	Events.on("alarm", _on_alarm)
	Events.on("vehicle_entered", _on_vehicle_entered)
	Events.on("cheats_collect", _on_cheats_collect)
	Events.on("weapon_found", _on_weapon_found)
	Events.on("phone_opened", _on_phone.bind(true))          # Auftrag 56: Ziffern wählen dann Apps, keine Waffen
	Events.on("phone_closed", _on_phone.bind(false))
	Events.on("blood_burst", _on_blood_burst)
	GameState.died.connect(_on_player_down)
	GameState.gave_up.connect(func(_l: float, _h: float) -> void: _clear_pursuit())
	GameState.arrested.connect(func(_g: int, _m: float) -> void: _clear_pursuit(true))


func _exit_tree() -> void:
	Events.off("crime", _on_crime)
	Events.off("alarm", _on_alarm)
	Events.off("vehicle_entered", _on_vehicle_entered)
	Events.off("cheats_collect", _on_cheats_collect)
	Events.off("weapon_found", _on_weapon_found)
	Events.off("phone_opened", _on_phone.bind(true))
	Events.off("phone_closed", _on_phone.bind(false))
	Events.off("blood_burst", _on_blood_burst)


func _on_phone(_d: Dictionary, on: bool) -> void:
	armory.phone_open = on


## Eine Waffe von der Straße (Auftrag 56, Ereignis `weapon_found {weapon, draw}`): Latte, Brechstange, Schlagring oder die selbst
## abgeschlagene Flasche. Wer meldet, muss `crime` nicht kennen; ohne dieses System passiert nichts.
func _on_weapon_found(d: Dictionary) -> void:
	var id := String(d.get("weapon", ""))
	if armory == null or not WeaponDefs.allowed(id):
		return
	armory.give(id)
	if bool(d.get("draw", false)) and not GameState.down:
		armory.draw(id)
	d["taken"] = true


## Blut von anderen Systemen (Auftrag 55, `impact`): `pos`, `dir` (Spritzrichtung), `amount` (0 bis 1,5; 1 = ein Treffer),
## `stain` (Standard true: auch ein Fleck am Boden). Aus (`blood_on = false`) bleibt alles ohne Rot, Gore prüft das selbst.
func _on_blood_burst(d: Dictionary) -> void:
	if gore == null:
		return
	var pos: Vector3 = d.get("pos", Vector3.ZERO)
	var amount := float(d.get("amount", 1.0))
	gore.spurt(pos, d.get("dir", Vector3.UP), amount)
	if bool(d.get("stain", true)):
		gore.stain_at(Vector3(pos.x, pos.y, pos.z), 0.45 + amount * 0.6)


## Treffermarke in der Bildmitte: weiß bei einem Treffer auf einen Passanten, rot bei einem Toten.
func _on_armory_hit(result: Dictionary) -> void:
	if String(result.get("kind", "")) == "ped":
		hud_ui.hit_marker(bool(result.get("killed", false)))
	hud_ui.kick_reticle(float({"smg": 0.35, "revolver": 1.8, "shotgun": 2.0}.get(armory.current, 1.0)))


## Testmenü (scripts/cheats): jede Waffe samt Munition als Knopf (eine Reihe je Munitionsart), dazu der Weg zum
## Händler. Eine neue Waffe in `WeaponDefs.DEFS` steht damit von selbst im Testmenü.
func _on_cheats_collect(d: Dictionary) -> void:
	var add: Callable = d.get("add", Callable())
	if add.is_valid():
		for id in WeaponDefs.ORDER:                 # auch die, die der Händler nicht führt (Latte, Scherbe)
			if not WeaponDefs.allowed(String(id)):
				continue
			var weapon: String = id
			var def := WeaponDefs.get_def(weapon)
			var cap := int(WeaponDefs.kind_info(WeaponDefs.ammo_kind_of(weapon)).get("reserve_max", 0))
			var how := "Q zieht sie, R lädt nach." if WeaponDefs.is_ranged(weapon) else "Q zieht sie, linke Maustaste schlägt."
			add.call("Waffen", String(def["name"]), func() -> String:
				if not armory.has_weapon(weapon):
					armory.give(weapon, -1, cap)
					return "%s geholt. %s" % [String(def["name"]), how]
				armory.give(weapon, -1, cap)
				return "%s: Magazin und Reserve voll" % String(def["name"]), true)
		for kind in WeaponDefs.AMMO_ORDER:
			var k: String = kind
			var info := WeaponDefs.kind_info(k)
			add.call("Waffen", "Munition %s" % String(info["name"]), func() -> String:
				if not armory.uses_kind(k):
					return "Erst die Waffe holen"
				var added := armory.add_ammo(k, int(info["pack"]) * 4)
				return "+%d Schuss" % added if added > 0 else "Mehr kannst du nicht tragen")
	var place: Callable = d.get("place", Callable())
	if place.is_valid() and dealer != null and is_instance_valid(dealer.ped):
		place.call("Zum Waffenhändler", dealer.ped)
	# Blut und Verletzungen (Auftrag 55, Strang „gore“)
	if add.is_valid():
		for lv in GoreBalance.LEVEL_NAMES.size():
			var level: int = lv
			add.call("Blut", "Blut: %s" % GoreBalance.LEVEL_NAMES[level], func() -> String:
				set_blood_level(level)
				return "Blut: %s" % GoreBalance.LEVEL_NAMES[level])
		for part in ["leg", "arm", "chest"]:
			var which: String = part
			var label: String = {"leg": "Bein", "arm": "Arm", "chest": "Rumpf"}[which]
			add.call("Blut", "Passant anschießen (%s)" % label, func() -> String:
				var ped := shoot_test_ped(which)
				return "Passant getroffen (%s), Gesundheit %d" % [label, int(ped.health)] if ped != null else "Kein Platz vor dir")
		add.call("Blut", "Verletzte versorgen", func() -> String:
			var n := 0
			for node in get_tree().get_nodes_in_group("pedestrians"):
				var ped := node as Pedestrian
				if ped != null and ped.bleeding:
					ped.treat()
					n += 1
			return "%d Verletzte versorgt" % n)


## Ein Passant 6 m vor dem Spieler wird an `part` ("leg", "arm", "chest", "head") mit einem Pistolenschuss getroffen
## (Testmenü und Prüfskripte). Gibt den Passanten zurück, null ohne Platz.
func shoot_test_ped(part: String, dist := 6.0) -> Pedestrian:
	var peds_node := game.get("peds") as Node
	var pl := game.get("player") as Node3D
	if peds_node == null or pl == null:
		return null
	var ped := Pedestrian.new()
	peds_node.add_child(ped)
	ped.setup(56000 + int(Time.get_ticks_msec() % 1000), {}, "civil")
	var fwd := -pl.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	ped.global_position = pl.global_position + fwd * dist
	ped.stand_still(false)
	var dir := fwd
	var height := {"leg": 0.5, "arm": 1.25, "chest": 1.2, "head": 1.65}[part] as float
	var lateral := 0.22 if part == "arm" else 0.0
	var side := pl.global_transform.basis.x
	var hit_pos := ped.global_position + Vector3(0, height, 0) - dir * 0.2 + side * lateral
	var hit := {"collider": ped, "position": hit_pos, "normal": -dir}
	Shot.apply(hit, dir, WeaponDefs.get_def("pistol"), pl.global_position, gore)
	return ped


# --- Blut ---

func set_blood(on: bool) -> void:
	set_blood_level(GoreBalance.LEVEL_DEFAULT if on else GoreBalance.LEVEL_OFF)


## Stufe des Bluts: 0 aus, 1 wenig, 2 viel (`GoreBalance.LEVEL_NAMES`). Im Spielstand gemerkt.
func set_blood_level(level: int) -> void:
	gore.level = level
	blood_on = gore.blood_on
	_apply_blood()


func _apply_blood() -> void:
	blood_on = gore.blood_on
	hud_ui.blood_on = blood_on


# --- Polizei und Verbrechen ---

func _on_crime(d: Dictionary) -> void:
	if game.patrol != null:
		game.patrol.on_crime(String(d.get("kind", "")), d.get("pos", Vector3.ZERO), float(d.get("severity", 0.0)))


func _on_alarm(d: Dictionary) -> void:
	if game.patrol != null:
		game.patrol.on_alarm(d.get("pos", Vector3.ZERO))


## Der Schaden selbst kommt schon aus `Patrol._cop_fire` (über `Player.take_damage`); hier nur der rote Bildrand.
func _on_cop_shot(damage: float, hit: bool, from: Vector3) -> void:
	if not hit or damage <= 0.0:
		return
	hud_ui.hurt_edge(clampf(damage / 20.0, 0.3, 1.0))
	hud_ui.hurt_from(from, damage / 20.0)             # Auftrag 56: Bogen in Richtung des Schützen


func _on_player_down() -> void:
	armory.holster()
	if robbery.active:
		robbery.abort()


## `in_view` (Auftrag 56): Bei der Festnahme steht der Beamte noch vor dir. Er lässt nur ab; zurückgesetzt wird unter der Blende (`main.gd`).
func _clear_pursuit(in_view := false) -> void:
	armory.holster()
	if robbery.active:
		robbery.abort()
	if game.patrol != null:
		if in_view:
			game.patrol.stand_by()
		else:
			game.patrol.reset()


# --- Autodiebstahl ---

func _on_vehicle_entered(d: Dictionary) -> void:
	var source := String(d.get("source", ""))
	if not bool(d.get("first_time", false)) or (source != "parked" and source != "traffic"):
		return
	var v: Node3D = d.get("vehicle") as Node3D
	var pos: Vector3 = v.global_position if v != null else game.player_pos()
	thefts += 1
	Events.send("crime", {"kind": "car_theft", "pos": pos, "severity": 45})
	# Mit dem System „Autoraub“ regeln Fahrer und Zeugen das selbst (Auftrag 55); sonst der Besitzer von früher
	var systems: Dictionary = game.get("systems") if game.get("systems") != null else {}
	var carjack: Node = systems.get("carjack")
	var carjack_on := carjack != null and bool(carjack.get("enabled"))
	if not carjack_on and _owner_rng.randf() < CrimeBalance.OWNER_CHANCE:
		_send_owner(pos)


## Ein wütender Besitzer: der nächste Passant im Umkreis rennt auf den Spieler zu.
func _send_owner(pos: Vector3) -> void:
	var best: Pedestrian = null
	var best_d := CrimeBalance.OWNER_RADIUS
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or ped.dead or ped.role != "civil":
			continue
		var dist := ped.global_position.distance_to(pos)
		if dist < best_d:
			best_d = dist
			best = ped
	if best != null:
		best.confront(game.player_pos(), true)


# --- Bedrohung und Überfall (jeder Physik-Schritt, Wächter mit ~6 Hz) ---

func _physics_process(delta: float) -> void:
	if armory == null:
		return
	_update_hud()
	_watch_t -= delta
	if _watch_t <= 0.0:
		_watch_t = 0.16
		_watch_aim(0.16)
	# Der Verkäufer verschwindet mit dem Innenraum, sobald der Spieler den Laden verlässt
	if not is_instance_valid(aimed):
		aimed = null
	robbery.tick(delta, aimed)


func _update_hud() -> void:
	var held := armory.armed()
	var drawn := armory.drawn()
	var melee := armory.melee_drawn()
	var text := ""
	if armory.reload_left > 0.0:
		text = "Nachladen …"
	elif drawn and armory.mag() == 0:
		text = "Leer – R"
	elif melee and armory.melee_state() == "charge":
		text = "Ausholen …"
	elif WeaponDefs.durability(armory.current) > 0:
		text = "Zustand %d %%" % roundi(armory.condition(armory.current) * 100.0)
	var def := armory.current_def()
	var kind := WeaponDefs.ammo_kind_of(armory.current)
	hud_ui.set_ammo(held, String(def.get("name", "")), armory.mag(), armory.reserve(), text, WeaponDefs.kind_name(kind) if kind != "" else "", not drawn)
	hud_ui.set_charge(armory.charge_fraction())
	hud_ui.set_weapon_bar(armory.owned_list(), armory.current, held or armory.bar_t > 0.0)
	if melee:
		hud_ui.set_reticle(true, 0.0, "dot")
	elif def.has("pellets") and ArmsBalance.PELLETS_ENABLED:
		hud_ui.set_reticle(drawn, clampf(armory.current_spread() / 9.0, 0.0, 1.0), "ring")
	else:
		hud_ui.set_reticle(drawn, clampf(armory.current_spread() / 4.0, 0.0, 1.0))


## Wer wird gerade bedroht? Strahl aus der Kamera auf Passanten und Wände; wer bedroht wurde und nicht mehr anvisiert wird,
## beruhigt sich nach `THREAT_RELEASE` Sekunden (Verkäufer sofort nach dem Wegstecken).
func _watch_aim(step: float) -> void:
	aimed = null
	var cam: Camera3D = game.player.camera
	if armory.drawn() and game.player_mode() == "" and not GameState.down:
		var from := cam.global_position
		var dir := -cam.global_transform.basis.z
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * CrimeBalance.THREAT_RANGE_CLERK, 1 | 8)
		q.exclude = [game.player.get_rid()]
		var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var ped := Shot.ped_of(hit["collider"] as Node)
			if ped != null and not ped.dead and ped.role != "officer" and float(ped.get_meta("rob_free_until", 0.0)) < Time.get_ticks_msec() * 0.001:
				var reach := CrimeBalance.THREAT_RANGE_CLERK if ped.is_in_group("clerks") else CrimeBalance.THREAT_RANGE
				if from.distance_to(ped.global_position) <= reach:
					aimed = ped
	if aimed != null:
		aimed.threaten(game.player_pos())
		_threatened[aimed.get_instance_id()] = aimed
		_no_threat_for[aimed.get_instance_id()] = 0.0
	for id in _threatened.keys():
		var entry: Variant = _threatened[id]
		if not is_instance_valid(entry) or (entry as Pedestrian).dead:
			_threatened.erase(id)
			_no_threat_for.erase(id)
			continue
		var p: Pedestrian = entry
		if p == aimed:
			continue
		_no_threat_for[id] = float(_no_threat_for.get(id, 0.0)) + step
		var wait := 0.0 if not armory.drawn() else CrimeBalance.THREAT_RELEASE
		if float(_no_threat_for[id]) >= wait and p.is_in_group("clerks") and not (robbery.active and robbery.clerk == p):
			p.release_threat()
			_threatened.erase(id)
			_no_threat_for.erase(id)


# --- Spielstand ---

func _save() -> Dictionary:
	var d := armory.save()
	d["blood"] = blood_on
	d["blood_level"] = gore.level
	d["locks"] = robbery.save()["locks"]
	return d


func _load(d: Dictionary) -> void:
	armory.load_data(d)
	# Alte Stände kennen nur an/aus (`blood`), neue die Stufe
	var level := int(d["blood_level"]) if d.has("blood_level") else (GoreBalance.LEVEL_DEFAULT if bool(d.get("blood", true)) else GoreBalance.LEVEL_OFF)
	gore.level = level
	_apply_blood()
	robbery.load_data(d)


func _reset() -> void:
	armory.reset()
	gore.clear_all()
	robbery.reset()
	hud_ui.set_ammo(false, "", 0, 0, "")
	hud_ui.set_weapon_bar([], "", false)
	hud_ui.set_charge(0.0)
	hud_ui.set_reticle(false)
	_threatened.clear()
	_no_threat_for.clear()
	aimed = null
	gore.level = GoreBalance.LEVEL_DEFAULT
	_apply_blood()
	if game.patrol != null:
		game.patrol.reset()
