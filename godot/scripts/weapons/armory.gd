class_name Armory
extends Node
## Die Waffen des Spielers (Auftrag 54): Besitz, Munition, Ziehen und Wegstecken (Q), Schießen (linke Maustaste, ein Klick ein
## Schuss), Zielen (rechte Maustaste, `Player.aiming`), Nachladen (R). Werte stehen in `WeaponDefs`, die Streuung kommt aus einem
## eigenen Zufallsgenerator mit festem Samen (`CrimeBalance.WEAPON_SEED`), Prüfskripte können sie mit `spread_override` ausschalten.
## Meldet: Ereignis `weapon_fired {pos, dir, weapon, by}` und `crime {kind: "shot", ...}` (bei einem Toten zusätzlich `kill`).

signal drawn_changed(on: bool)
signal fired(result: Dictionary)
signal reload_finished

var game: Node
var player: Player
var hands: Hands
var gore: Gore
var audio: CrimeAudio
var owned := {}                    # Waffe -> true
var ammo := {}                     # Waffe -> {"mag": int, "reserve": int}
var current := WeaponDefs.FISTS
var cooldown := 0.0
var reload_left := 0.0
var shots_total := 0
var spread_override := -1.0        # ≥ 0: feste Streuung in Grad (Prüfskripte)
var rng := RandomNumberGenerator.new()
var _reload_total := 1.0


func setup(g: Node, p: Player, h: Hands) -> void:
	game = g
	player = p
	hands = h
	rng.seed = CrimeBalance.WEAPON_SEED


func reset() -> void:
	if drawn():
		holster()
	owned.clear()
	ammo.clear()
	current = WeaponDefs.FISTS
	cooldown = 0.0
	reload_left = 0.0
	shots_total = 0
	rng.seed = CrimeBalance.WEAPON_SEED


# --- Besitz und Munition ---

func has_weapon(id: String) -> bool:
	return bool(owned.get(id, false))


## Gibt eine Waffe samt Munition: `mag_rounds` im Magazin (−1 = voll) und `reserve_rounds` in Reserve.
func give(id: String, mag_rounds := -1, reserve_rounds := CrimeBalance.AMMO_RESERVE_START) -> void:
	var def := WeaponDefs.get_def(id)
	owned[id] = true
	var mag_size := int(def.get("mag", 0))
	ammo[id] = {"mag": mag_size if mag_rounds < 0 else mini(mag_rounds, mag_size), "reserve": mini(reserve_rounds, int(def.get("reserve_max", 0)))}


## Munition dazukaufen oder finden; gibt zurück, wie viel wirklich dazukam (die Reserve hat eine Obergrenze).
func add_ammo(id: String, rounds: int) -> int:
	if not ammo.has(id):
		return 0
	var def := WeaponDefs.get_def(id)
	var a: Dictionary = ammo[id]
	var room := int(def.get("reserve_max", 0)) - int(a["reserve"])
	var added := clampi(rounds, 0, maxi(room, 0))
	a["reserve"] = int(a["reserve"]) + added
	return added


## Welche Waffe die Anzeige meint: die gezogene, sonst die erste Fernwaffe im Besitz (damit Magazin und Reserve auch weggesteckt stimmen).
func ammo_id() -> String:
	if WeaponDefs.is_ranged(current):
		return current
	for id in owned:
		if WeaponDefs.is_ranged(String(id)):
			return String(id)
	return current


func mag() -> int:
	return int((ammo.get(ammo_id(), {}) as Dictionary).get("mag", 0))


func reserve() -> int:
	return int((ammo.get(ammo_id(), {}) as Dictionary).get("reserve", 0))


func drawn() -> bool:
	return WeaponDefs.is_ranged(current)


func current_def() -> Dictionary:
	return WeaponDefs.get_def(current)


# --- Ziehen und Wegstecken ---

func draw(id := WeaponDefs.PISTOL) -> bool:
	if not has_weapon(id):
		return false
	if current == id:
		return true
	current = id
	reload_left = 0.0
	cooldown = 0.2
	player.weapon_drawn = true
	player.aim_fov = float(current_def().get("aim_fov", 62.0))
	hands.set_gun(true)
	Sfx.play("cloth", -6.0)
	drawn_changed.emit(true)
	return true


func holster() -> void:
	if not drawn():
		return
	current = WeaponDefs.FISTS
	reload_left = 0.0
	player.weapon_drawn = false
	player.aiming = false
	hands.set_gun(false)
	hands.set_reload(-1.0)
	hands.set_aim(0.0)
	Sfx.play("cloth", -8.0)
	drawn_changed.emit(false)


func toggle() -> void:
	if drawn():
		holster()
	else:
		draw(WeaponDefs.PISTOL)


# --- Schießen und Nachladen ---

func can_fire() -> bool:
	return drawn() and cooldown <= 0.0 and reload_left <= 0.0 and mag() > 0


## Ein Schuss in Blickrichtung (mit Streuung). Gibt das Trefferergebnis zurück (leer, wenn nicht geschossen wurde).
## `dir_override` (nicht null-Vektor) ersetzt die Blickrichtung samt Streuung (Prüfskripte).
func try_fire(dir_override := Vector3.ZERO) -> Dictionary:
	if not drawn() or cooldown > 0.0 or reload_left > 0.0:
		return {}
	var def := current_def()
	var a: Dictionary = ammo[current]
	var from := player.camera.global_position
	if int(a["mag"]) <= 0:
		cooldown = 0.3
		if audio != null:
			audio.dry(from)
		if int(a["reserve"]) > 0:
			start_reload()
		return {}
	a["mag"] = int(a["mag"]) - 1
	cooldown = float(def.get("fire_interval", 0.3))
	shots_total += 1
	var dir := dir_override if dir_override != Vector3.ZERO else _aim_dir(def)
	var space := player.get_world_3d().direct_space_state
	var hit := Shot.cast(space, from, dir, float(def.get("range", 60.0)), [player.get_rid()])
	var shooter := player.global_position
	var out := Shot.apply(hit, dir, def, shooter, gore)
	# Wirkung am Spieler: Rückstoß, Mündungsfeuer, Knall
	hands.fire_kick(float(def.get("recoil_kick", 0.05)))
	player.kick_recoil(float(def.get("recoil_pitch_deg", 1.5)) * (0.7 if player.aiming else 1.0))
	if audio != null:
		audio.shot(String(def.get("sound", "pistol")), from)
		match String(out["kind"]):
			"world", "prop":
				audio.impact("world", out["pos"])
			"vehicle":
				audio.impact("metal", out["pos"])
	var loud := float(def.get("loudness", 60.0))
	Events.send("weapon_fired", {"pos": from, "dir": dir, "weapon": current, "by": "player", "loudness": loud})
	Events.send("crime", {"kind": "shot", "pos": shooter, "severity": 40})
	if out["kind"] == "ped" and out["killed"]:
		Events.send("crime", {"kind": "kill", "pos": (out["ped"] as Node3D).global_position, "severity": 100})
	fired.emit(out)
	return out


func _aim_dir(def: Dictionary) -> Vector3:
	var b := player.camera.global_transform.basis
	var spread := float(def.get("spread_deg", 1.0))
	if spread_override >= 0.0:
		spread = spread_override
	else:
		if player.aiming:
			spread *= float(def.get("aim_spread_mult", 0.4))
		var speed := Vector2(player.velocity.x, player.velocity.z).length()
		spread *= 1.0 + float(def.get("move_spread", 1.5)) * clampf(speed / Player.SPRINT_SPEED, 0.0, 1.0)
	if spread <= 0.0:
		return -b.z
	var ang := deg_to_rad(spread) * sqrt(rng.randf())
	var rot := rng.randf() * TAU
	return (-b.z + (b.x * cos(rot) + b.y * sin(rot)) * tan(ang)).normalized()


## Aktuelle Streuung in Grad (für das Fadenkreuz).
func current_spread() -> float:
	var def := current_def()
	if not WeaponDefs.is_ranged(current):
		return 0.0
	var spread := float(def.get("spread_deg", 1.0))
	if player.aiming:
		spread *= float(def.get("aim_spread_mult", 0.4))
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	return spread * (1.0 + float(def.get("move_spread", 1.5)) * clampf(speed / Player.SPRINT_SPEED, 0.0, 1.0))


## Nachladen aus der Reserve. Gibt false zurück, wenn es nichts zu tun gibt.
func start_reload() -> bool:
	if not drawn() or reload_left > 0.0:
		return false
	var def := current_def()
	var a: Dictionary = ammo[current]
	if int(a["mag"]) >= int(def["mag"]) or int(a["reserve"]) <= 0:
		return false
	_reload_total = float(def.get("reload_time", 1.5))
	reload_left = _reload_total
	if audio != null:
		audio.reload(player.camera.global_position)
	return true


func _finish_reload() -> void:
	var def := current_def()
	var a: Dictionary = ammo[current]
	var need := int(def["mag"]) - int(a["mag"])
	var take := mini(need, int(a["reserve"]))
	a["mag"] = int(a["mag"]) + take
	a["reserve"] = int(a["reserve"]) - take
	reload_left = 0.0
	hands.set_reload(-1.0)
	reload_finished.emit()


func _physics_process(delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	if reload_left > 0.0:
		reload_left -= delta
		hands.set_reload(1.0 - clampf(reload_left / _reload_total, 0.0, 1.0))
		if reload_left <= 0.0:
			_finish_reload()
	if player == null or not is_instance_valid(player):
		return
	# Im Auto, auf dem Rad oder am Boden steckt die Waffe weg
	if drawn() and (game.player_mode() != "" or GameState.down):
		holster()
		return
	# In einer Blende (Ladentür) bleibt die Waffe in der Hand, geschossen wird solange nicht. Festnahme und Aufgeben
	# stecken sie über das CrimeSystem weg.
	if game.busy_scene:
		return
	if not player.can_act() or game.menus.is_open():
		return
	if Input.is_action_just_pressed("weapon_toggle") and game.player_mode() == "" and not hands.is_busy():
		toggle()
	if not drawn():
		return
	if Input.is_action_just_pressed("reload"):
		start_reload()
	if Input.is_action_just_pressed("attack") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		try_fire()


# --- Spielstand ---

func save() -> Dictionary:
	var a := {}
	for id in ammo:
		a[id] = {"mag": int(ammo[id]["mag"]), "reserve": int(ammo[id]["reserve"])}
	return {"owned": owned.keys(), "ammo": a}


func load_data(d: Dictionary) -> void:
	owned.clear()
	ammo.clear()
	for id in d.get("owned", []):
		owned[String(id)] = true
	var a: Dictionary = d.get("ammo", {})
	for id in a:
		var e: Dictionary = a[id]
		ammo[String(id)] = {"mag": int(e.get("mag", 0)), "reserve": int(e.get("reserve", 0))}
	for id in owned:
		if not ammo.has(id):
			give(String(id))
