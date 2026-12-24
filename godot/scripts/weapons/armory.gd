class_name Armory
extends Node
## Die Waffen des Spielers (Auftrag 54, erweitert in Auftrag 55 „arms“): Besitz, Munition je Art, Auswählen, Schießen, Nahkampf.
##
## Bedienung: Q zieht die zuletzt benutzte Waffe oder steckt sie weg, die Tasten 1 bis 9 und 0 wählen die Waffe (`WeaponDefs.ORDER`),
## das Mausrad schaltet durch, die linke Maustaste schießt (Dauerfeuer bei `auto`: gedrückt halten) bzw. schlägt (Schläger: halten
## zum Ausholen, loslassen schlägt zu), die rechte zielt (`Player.aiming`), R lädt nach (Schrot einzeln, Schießen bricht ab).
## Munition liegt je Art in `reserves` (Pistole und Maschinenpistole teilen sich 9 mm), das Magazin je Waffe in `ammo`.
## Die Streuung kommt aus einem eigenen Zufallsgenerator mit festem Samen (`CrimeBalance.WEAPON_SEED`), Prüfskripte können sie
## mit `spread_override` ausschalten. Meldet: `weapon_fired {pos, dir, weapon, by, loudness, silent}` und `crime` (`shot`,
## `shot_loud` je nach Waffe, `kill`; Nahkampf `assault`), bei Nahkampftreffern zusätzlich `melee_hit`.
## Zu den Hands (Strang „hands“): `hands.set_weapon(id)` wenn es die Methode gibt (sonst `set_gun`), `hands.swing(kind)` für Nahkampf.

signal drawn_changed(on: bool)           # eine Fernwaffe wurde gezogen oder weggesteckt
signal weapon_changed(id: String)        # jede Waffe (`fists` = weggesteckt)
signal fired(result: Dictionary)
signal swung(result: Dictionary)
signal reload_finished

var game: Node
var player: Player
var hands: Hands
var gore: Gore
var audio: CrimeAudio
var owned := {}                    # Waffe -> true
var wear := {}                     # Waffe mit begrenzter Haltbarkeit -> Treffer, die sie schon hinter sich hat (Auftrag 56)
var ammo := {}                     # Fernwaffe -> {"mag": int}
var reserves := {}                 # Munitionsart -> Schuss in Reserve
var current := WeaponDefs.FISTS
var last_used := WeaponDefs.PISTOL # Q zieht diese Waffe
var cooldown := 0.0
var reload_left := 0.0
var shots_total := 0
var swings_total := 0
var bloom := 0.0                   # zusätzliche Streuung durch Dauerfeuer (Grad)
var spread_override := -1.0        # ≥ 0: feste Streuung in Grad (Prüfskripte)
var bar_t := 0.0                   # so lange (s) bleibt die Auswahlleiste noch sichtbar
var rng := RandomNumberGenerator.new()
var _reload_total := 1.0
var _melee_state := ""             # "", "charge" (Ausholen), "swing" (Schlag läuft)
var _charge := 0.0
var _strike_left := 0.0
var _strike_charge := 0.0
var _bleeders: Array = []          # {ped, left, dps, drip, dir}
var _later: Array = []             # verzögerte Klänge {t, key, pos}
var _clock := 0.0
var shot_exclude: Array = []       # Auftrag 55 (`actions`): zusätzliche Körper, durch die ein Schuss geht (das eigene Auto beim Schießen aus dem Fenster)
var car_ok_fn := Callable()        # Auftrag 55 (`actions`): `() -> bool`, die Fernwaffe darf im Auto in der Hand bleiben (Schießen aus dem Fenster)
var trigger_override := false      # Prüfskripte: der Abzug bleibt gedrückt (Dauerfeuer, ohne erfasste Maus)
var _event_gate := -10.0           # Dauerfeuer meldet Schüsse nur alle `AUTO_EVENT_INTERVAL` Sekunden
var _shot_clock := -10.0           # Zeitpunkt des letzten Schusses (die Streuung klingt erst danach ab)
var phone_open := false            # Auftrag 56: das Handy ist auf, Ziffern und Q gehören ihm
var knife: KnifeWork                # Auftrag 66: Stechen, Zielen und Werfen mit dem Messer
var _gate_weapon := ""             # …und nur für dieselbe Waffe (ein Wechsel meldet den ersten Schuss sofort)


const AUTO_EVENT_INTERVAL := 0.3


func setup(g: Node, p: Player, h: Hands) -> void:
	game = g
	player = p
	hands = h
	rng.seed = CrimeBalance.WEAPON_SEED
	knife = KnifeWork.new()
	knife.name = "Messer"
	add_child(knife)
	knife.setup(self)


func reset() -> void:
	if armed():
		holster()
	owned.clear()
	wear.clear()
	ammo.clear()
	reserves.clear()
	current = WeaponDefs.FISTS
	last_used = WeaponDefs.PISTOL
	cooldown = 0.0
	reload_left = 0.0
	shots_total = 0
	swings_total = 0
	bloom = 0.0
	bar_t = 0.0
	_melee_state = ""
	_charge = 0.0
	_bleeders.clear()
	_later.clear()
	if knife != null:
		knife.reset()
	_gate_weapon = ""
	rng.seed = CrimeBalance.WEAPON_SEED


# --- Besitz und Munition ---

func has_weapon(id: String) -> bool:
	return bool(owned.get(id, false))


## Waffen im Besitz in der Reihenfolge der Auswahl.
func owned_list() -> Array:
	var out: Array = []
	for id in WeaponDefs.ORDER:
		if has_weapon(String(id)):
			out.append(String(id))
	return out


func _first_owned() -> String:
	var l := owned_list()
	return String(l[0]) if not l.is_empty() else ""


## Gibt eine Waffe samt Munition: `mag_rounds` im Magazin (−1 = voll) und `reserve_rounds` in Reserve (die Reserve gehört der
## Munitionsart und wird nie kleiner, nur auf mindestens diesen Wert gebracht, höchstens bis zur Obergrenze).
func give(id: String, mag_rounds := -1, reserve_rounds := CrimeBalance.AMMO_RESERVE_START) -> void:
	if not WeaponDefs.allowed(id):
		return
	var def := WeaponDefs.get_def(id)
	owned[id] = true
	wear.erase(id)                            # eine neue Latte ist eine neue Latte
	if not WeaponDefs.is_ranged(id):
		return
	var mag_size := int(def.get("mag", 0))
	ammo[id] = {"mag": mag_size if mag_rounds < 0 else mini(mag_rounds, mag_size)}
	var kind := WeaponDefs.ammo_kind_of(id)
	var cap := int(WeaponDefs.kind_info(kind).get("reserve_max", 0))
	reserves[kind] = maxi(int(reserves.get(kind, 0)), mini(reserve_rounds, cap))


## Wird irgendeine Waffe im Besitz mit dieser Munitionsart geladen?
func uses_kind(kind: String) -> bool:
	for id in owned:
		if WeaponDefs.ammo_kind_of(String(id)) == kind:
			return true
	return false


## Munition dazukaufen oder finden. `what` ist eine Waffe (dann ihre Art) oder eine Munitionsart; gibt zurück, wie viel wirklich
## dazukam (die Reserve hat eine Obergrenze; ohne passende Waffe gibt es nichts).
func add_ammo(what: String, rounds: int) -> int:
	var kind := what if WeaponDefs.AMMO_KINDS.has(what) else WeaponDefs.ammo_kind_of(what)
	if kind == "" or not uses_kind(kind):
		return 0
	if not WeaponDefs.AMMO_KINDS.has(what) and not has_weapon(what):
		return 0
	var room := int(WeaponDefs.kind_info(kind).get("reserve_max", 0)) - reserve_of(kind)
	var added := clampi(rounds, 0, maxi(room, 0))
	reserves[kind] = reserve_of(kind) + added
	return added


func reserve_of(kind: String) -> int:
	return int(reserves.get(kind, 0))


## Welche Fernwaffe die Anzeige meint: die gezogene, sonst die erste Fernwaffe im Besitz (damit Magazin und Reserve auch weggesteckt stimmen).
func ammo_id() -> String:
	if WeaponDefs.is_ranged(current):
		return current
	for id in owned_list():
		if WeaponDefs.is_ranged(String(id)):
			return String(id)
	return current


func mag() -> int:
	return int((ammo.get(ammo_id(), {}) as Dictionary).get("mag", 0))


func reserve() -> int:
	return reserve_of(WeaponDefs.ammo_kind_of(ammo_id()))


## Eine Fernwaffe in der Hand (Schießen, Zielen, Überfall).
func drawn() -> bool:
	return WeaponDefs.is_ranged(current)


## Irgendeine Waffe in der Hand (auch Schläger und Messer).
func armed() -> bool:
	return current != WeaponDefs.FISTS


func melee_drawn() -> bool:
	return WeaponDefs.is_melee(current)


func current_def() -> Dictionary:
	return WeaponDefs.get_def(current)


# --- Auswählen, Ziehen und Wegstecken ---

func draw(id := "") -> bool:
	if id == "":
		id = last_used if has_weapon(last_used) else _first_owned()
	if id == "" or not has_weapon(id) or not WeaponDefs.allowed(id):
		return false
	if current == id:
		return true
	var was_ranged := drawn()
	_cancel_actions()
	if WeaponDefs.is_ranged(id) and not ammo.has(id):
		ammo[id] = {"mag": 0}                     # eine Fernwaffe in der Hand hat immer einen Magazin-Eintrag (nie ein Fehlzugriff)
	current = id
	last_used = id
	cooldown = ArmsBalance.SWITCH_COOLDOWN
	var def := current_def()
	player.weapon_drawn = WeaponDefs.is_ranged(id)
	player.melee_drawn = WeaponDefs.is_melee(id)
	player.throw_drawn = id == WeaponDefs.KNIFE and KnifeBalance.THROW_ENABLED
	player.fist_mult = WeaponDefs.fist_mult(id)
	player.aim_fov = float(def.get("aim_fov", Player.BASE_FOV))
	_show_in_hands(id)
	Sfx.play("cloth", -6.0)
	bar_t = ArmsBalance.BAR_SHOW_TIME
	weapon_changed.emit(id)
	if was_ranged != drawn():
		drawn_changed.emit(drawn())
	return true


func holster() -> void:
	if not armed():
		return
	var was_ranged := drawn()
	_cancel_actions()
	current = WeaponDefs.FISTS
	player.weapon_drawn = false
	player.melee_drawn = false
	player.throw_drawn = false
	player.fist_mult = 1.0
	player.aiming = false
	_show_in_hands("")
	hands.set_reload(-1.0)
	hands.set_aim(0.0)
	Sfx.play("cloth", -8.0)
	bar_t = ArmsBalance.BAR_SHOW_TIME
	weapon_changed.emit(WeaponDefs.FISTS)
	if was_ranged:
		drawn_changed.emit(false)


func toggle() -> void:
	if armed():
		holster()
	else:
		draw()


## Taste 1 bis 0: die Waffe ziehen; ist sie schon in der Hand, wegstecken. Gibt false zurück, wenn man sie nicht hat.
func select_slot(n: int) -> bool:
	if n < 1 or n > WeaponDefs.ORDER.size():
		return false
	var id := String(WeaponDefs.ORDER[n - 1])
	if not has_weapon(id):
		bar_t = ArmsBalance.BAR_SHOW_TIME
		return false
	if current == id:
		holster()
	else:
		draw(id)
	return true


## Mausrad: zur nächsten (+1) oder vorigen (−1) Waffe im Besitz; hinter der letzten steckt man weg, davor beginnt es von vorn.
func cycle(step: int) -> void:
	var l := owned_list()
	if l.is_empty():
		return
	var i := l.find(current)
	if i < 0:
		draw(String(l[0]) if step > 0 else String(l[l.size() - 1]))
		return
	var j := i + step
	if j < 0 or j >= l.size():
		holster()
	else:
		draw(String(l[j]))


func _show_in_hands(id: String) -> void:
	if hands.has_method("set_weapon"):
		hands.call("set_weapon", id)
	else:
		hands.set_gun(WeaponDefs.is_ranged(id))


func _cancel_actions() -> void:
	if knife != null:
		knife.cancel()
	reload_left = 0.0
	bloom = 0.0
	_abort_charge()
	_melee_state = ""
	if hands != null:
		hands.set_reload(-1.0)


## Das Ausholen bricht ab (Menü, Blende, Maus nicht erfasst, Waffenwechsel): kein Schlag, die Hand fällt zurück.
func _abort_charge() -> void:
	var was := _melee_state == "charge" or _charge > 0.0
	if _melee_state == "charge":
		_melee_state = ""
	_charge = 0.0
	if was and hands != null and hands.has_method("set_windup"):
		hands.call("set_windup", 0.0)


# --- Schießen ---

func can_fire() -> bool:
	return drawn() and cooldown <= 0.0 and reload_left <= 0.0 and mag() > 0


## Ein Schuss in Blickrichtung (mit Streuung; Schrot mit mehreren Strahlen). Gibt das Trefferergebnis zurück (leer, wenn nicht
## geschossen wurde): {kind, pos, ped, zone, killed, damage, pellets, hits, peds}. `dir_override` (nicht null-Vektor) ersetzt die
## Blickrichtung samt Streuung (Prüfskripte).
func try_fire(dir_override := Vector3.ZERO) -> Dictionary:
	if not drawn() or cooldown > 0.0:
		return {}
	var def := current_def()
	if reload_left > 0.0:
		if String(def.get("reload_mode", "mag")) == "single" and int((ammo[current] as Dictionary)["mag"]) > 0:
			reload_left = 0.0                         # Schrot: der Schuss bricht das Nachladen ab
			hands.set_reload(-1.0)
		else:
			return {}
	var a: Dictionary = ammo[current]
	var from := player.camera.global_position
	if int(a["mag"]) <= 0:
		cooldown = 0.3
		if audio != null:
			audio.dry(from)
		hands.dry_fire()
		if reserve() > 0:
			start_reload()
		return {}
	a["mag"] = int(a["mag"]) - 1
	cooldown = float(def.get("fire_interval", 0.3)) + minf(cooldown, 0.0)      # Überhang des letzten Bildes gutschreiben
	shots_total += 1
	var base_dir := dir_override if dir_override != Vector3.ZERO else _aim_dir(def)
	var pellets := int(def.get("pellets", 1)) if ArmsBalance.PELLETS_ENABLED else 1
	var space := player.get_world_3d().direct_space_state
	var shooter := player.global_position
	var out := {"kind": "none", "pos": Vector3.ZERO, "ped": null, "zone": "", "killed": false, "damage": 0.0, "pellets": pellets, "hits": 0, "peds": [], "surface": "stone"}
	var killed_peds: Array = []
	var struck := {}                                  # Schrot: Kennung der Figur -> [Zahl der Kugeln, Summe der Treffpunkte]
	for i in pellets:
		var dir := base_dir if pellets == 1 else _pellet_dir(base_dir, def)
		var hit := Shot.cast(space, from, dir, float(def.get("range", 60.0)), [player.get_rid()] + shot_exclude)
		if player.ride != null and i == 0:
			Shot.leave_cabin(get_tree(), from, dir, hit, gore)
		var dist := from.distance_to(hit["position"]) if not hit.is_empty() else float(def.get("range", 60.0))
		var fx: Gore = gore if (pellets == 1 or i % 3 == 0) else null          # Blut und Löcher: nicht für jede Kugel
		var r := Shot.apply(hit, dir, def, shooter, fx, WeaponDefs.falloff_scale(def, dist))
		_merge_hit(out, r, killed_peds)
		if pellets > 1 and r["ped"] is Pedestrian and float(r["damage"]) > 0.0:
			var id := (r["ped"] as Node).get_instance_id()
			var sum: Array = struck.get(id, [0, Vector3.ZERO])
			struck[id] = [int(sum[0]) + 1, (sum[1] as Vector3) + (r["pos"] as Vector3)]
	for id in struck:
		if gore != null:
			gore.blast((struck[id][1] as Vector3) / float(struck[id][0]), base_dir, float(struck[id][0]) / float(pellets))
	if ArmsBalance.KNOCKBACK_ENABLED and float(def.get("knockback", 0.0)) > 0.0:
		for hit_ped in out["peds"]:
			_knock_back(hit_ped as Pedestrian, base_dir, from, def)
	# Wirkung am Spieler: Rückstoß, Mündungsfeuer, Knall
	hands.fire_kick(float(def.get("recoil_kick", 0.05)))
	player.gun_recoil.fire(current, player.aiming)
	if def.has("spread_gain"):
		bloom = minf(bloom + float(def.get("spread_gain", 0.0)), float(def.get("spread_gain_max", 0.0)))
		_shot_clock = _clock
	if audio != null:
		audio.shot(String(def.get("sound", "pistol")), from)
		if String(out["kind"]) in ["world", "prop", "vehicle"]:
			audio.impact(String((GunFx.LOOK.get(out["surface"], GunFx.LOOK["stone"]) as Dictionary)["sound"]), out["pos"])
		if def.has("pump_time"):
			_play_later(float(def["pump_time"]), "pump", from)
		if def.has("cock_time"):
			_play_later(float(def["cock_time"]), "hammer", from)
	_report_shot(def, from, base_dir, shooter, killed_peds)
	fired.emit(out)
	return out


## Fasst die Ergebnisse der einzelnen Strahlen eines Schusses zusammen (Schrot: bis zu neun).
func _merge_hit(out: Dictionary, r: Dictionary, killed_peds: Array) -> void:
	var rank := {"none": 0, "world": 1, "prop": 2, "vehicle": 3, "ped": 4}
	var kind := String(r["kind"])
	if kind == "none":
		return
	out["hits"] = int(out["hits"]) + 1
	if int(rank[kind]) > int(rank[String(out["kind"])]):
		out["kind"] = kind
		out["pos"] = r["pos"]
		out["surface"] = r.get("surface", "stone")
	if kind == "ped":
		out["damage"] = float(out["damage"]) + float(r["damage"])
		if out["ped"] == null:
			out["ped"] = r["ped"]
			out["zone"] = r["zone"]
		if not (out["peds"] as Array).has(r["ped"]):
			(out["peds"] as Array).append(r["ped"])
		if bool(r["killed"]):
			out["killed"] = true
			if r["ped"] != null and not killed_peds.has(r["ped"]):
				killed_peds.append(r["ped"])


## Meldungen eines Schusses: Knall (Panik, Hörweite) und Verbrechen (Polizei). Dauerfeuer meldet nur alle `AUTO_EVENT_INTERVAL`
## Sekunden, damit nicht hundert Ereignisse je Sekunde laufen; Tote melden sich immer.
func _report_shot(def: Dictionary, from: Vector3, dir: Vector3, shooter: Vector3, killed_peds: Array) -> void:
	if not (WeaponDefs.is_auto(current) and ArmsBalance.AUTO_FIRE_ENABLED and _gate_weapon == current and _clock - _event_gate < AUTO_EVENT_INTERVAL):
		_event_gate = _clock
		_gate_weapon = current
		var loud := float(def.get("loudness", 60.0))
		Events.send("weapon_fired", {"pos": from, "dir": dir, "weapon": current, "by": "player", "loudness": loud, "silent": WeaponDefs.is_silent(current)})
		Events.send("crime", {"kind": String(def.get("crime", "shot")), "pos": shooter, "severity": 40})
	for ped in killed_peds:
		if ped == null or not is_instance_valid(ped):
			continue
		Events.send("crime", {"kind": "kill", "pos": (ped as Node3D).global_position, "severity": 100})


## Stoß eines kräftigen Schusses: Wer taumelt (getroffen und gefallen oder tot), wird mit `knockback` m/s zurückgeworfen,
## weit weg schwächer. Liegende und Fliehende bleiben unberührt (das Taumeln gibt der Pedestrian vor).
func _knock_back(ped: Pedestrian, dir: Vector3, from: Vector3, def: Dictionary) -> void:
	if ped == null or not is_instance_valid(ped) or ped.state != Pedestrian.State.STAGGER:
		return
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length() < 0.1:
		return
	var v := flat.normalized() * float(def.get("knockback", 0.0)) * WeaponDefs.falloff_scale(def, from.distance_to(ped.global_position))
	if v.length() > ped.stagger_vel.length():
		ped.stagger_vel = v
		ped.velocity = v


func _pellet_dir(center: Vector3, def: Dictionary) -> Vector3:
	var up := Vector3.UP if absf(center.y) < 0.99 else Vector3.RIGHT
	var right := center.cross(up).normalized()
	var upv := right.cross(center).normalized()
	var ang := deg_to_rad(float(def.get("pellet_spread_deg", 3.0))) * sqrt(rng.randf())
	var rot := rng.randf() * TAU
	return (center + (right * cos(rot) + upv * sin(rot)) * tan(ang)).normalized()


func _aim_dir(def: Dictionary) -> Vector3:
	var b := player.camera.global_transform.basis
	var spread := _spread_deg(def)
	if spread <= 0.0:
		return -b.z
	var ang := deg_to_rad(spread) * sqrt(rng.randf())
	var rot := rng.randf() * TAU
	return (-b.z + (b.x * cos(rot) + b.y * sin(rot)) * tan(ang)).normalized()


func _spread_deg(def: Dictionary) -> float:
	if spread_override >= 0.0:
		return spread_override
	var spread := float(def.get("spread_deg", 1.0))
	if player.aiming:
		spread *= float(def.get("aim_spread_mult", 0.4))
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	spread *= 1.0 + float(def.get("move_spread", 1.5)) * clampf(speed / Player.SPRINT_SPEED, 0.0, 1.0)
	return spread + bloom * (0.6 if player.aiming else 1.0)


## Aktuelle Streuung in Grad (für das Fadenkreuz; bei Schrot der Streukegel der Kugeln).
func current_spread() -> float:
	if not drawn():
		return 0.0
	var def := current_def()
	var s := _spread_deg(def) if spread_override < 0.0 else spread_override
	if def.has("pellets") and ArmsBalance.PELLETS_ENABLED:
		s += float(def.get("pellet_spread_deg", 0.0))
	return s


## Nachladen aus der Reserve. Gibt false zurück, wenn es nichts zu tun gibt.
func start_reload() -> bool:
	if not drawn() or reload_left > 0.0:
		return false
	var def := current_def()
	var a: Dictionary = ammo[current]
	if int(a["mag"]) >= int(def["mag"]) or reserve() <= 0:
		return false
	_reload_total = float(def.get("reload_time", 1.5))
	reload_left = _reload_total
	bloom = 0.0
	if audio != null:
		audio.reload(player.camera.global_position, String(def.get("reload_sound", "reload")))
	return true


func _finish_reload() -> void:
	var def := current_def()
	var a: Dictionary = ammo[current]
	var kind := WeaponDefs.ammo_kind_of(current)
	var need := int(def["mag"]) - int(a["mag"])
	if String(def.get("reload_mode", "mag")) == "single":
		var one := mini(1, mini(need, reserve_of(kind)))
		a["mag"] = int(a["mag"]) + one
		reserves[kind] = reserve_of(kind) - one
		if int(a["mag"]) < int(def["mag"]) and reserve_of(kind) > 0:
			reload_left = _reload_total               # die nächste Patrone
			if audio != null:
				audio.reload(player.camera.global_position, String(def.get("reload_sound", "reload")))
			return
	else:
		var take := mini(need, reserve_of(kind))
		a["mag"] = int(a["mag"]) + take
		reserves[kind] = reserve_of(kind) - take
	reload_left = 0.0
	hands.set_reload(-1.0)
	reload_finished.emit()


# --- Nahkampf (Schläger, Messer) ---

## Zustand 1 (neu) bis 0 (zerbricht gleich); ohne begrenzte Haltbarkeit immer 1.
func condition(id: String) -> float:
	var d := WeaponDefs.durability(id)
	return 1.0 if d <= 0 else clampf(1.0 - float(int(wear.get(id, 0))) / float(d), 0.0, 1.0)


## Ein Treffer nutzt die Waffe ab; am Ende zerbricht sie in der Hand und ist weg (Ereignis `weapon_broken`). Gibt true zurück, wenn sie brach.
func wear_down(id: String) -> bool:
	var d := WeaponDefs.durability(id)
	if d <= 0 or not has_weapon(id):
		return false
	wear[id] = int(wear.get(id, 0)) + 1
	if int(wear[id]) < d:
		return false
	var pos := player.camera.global_position - player.camera.global_transform.basis.z * 0.6
	if current == id:
		holster()
	owned.erase(id)
	wear.erase(id)
	if last_used == id:
		last_used = _first_owned() if _first_owned() != "" else WeaponDefs.PISTOL
	Sfx.play_at("thud" if id == WeaponDefs.PLANK else "click", pos, 0.0)
	Events.send("weapon_broken", {"weapon": id, "pos": pos})
	return true


## Die Waffe ist weg (geworfen). Die leere Hand schwingt noch aus, danach ruft `KnifeWork` `holster`.
func lose(id: String) -> void:
	owned.erase(id)
	wear.erase(id)
	if last_used == id:
		last_used = _first_owned() if _first_owned() != "" else WeaponDefs.PISTOL


func melee_state() -> String:
	return _melee_state


## Wie weit ausgeholt ist (0..1), für die Anzeige.
func charge_fraction() -> float:
	if _melee_state != "charge" or not melee_drawn():
		return 0.0
	return clampf(_charge / maxf(float(current_def()["melee"].get("charge_max", 0.5)), 0.01), 0.0, 1.0)


## Schlag beginnen: mit Ausholen (Schläger: `charge_max` > 0) wartet er auf das Loslassen der Taste, sonst beginnt er sofort.
## Mit `instant` trifft er gleich und gibt das Ergebnis zurück (Prüfskripte); sonst ist es leer.
func try_melee(charge := 0.0, instant := false, dir_override := Vector3.ZERO) -> Dictionary:
	if not melee_drawn() or cooldown > 0.0 or _melee_state == "swing" or not ArmsBalance.MELEE_ENABLED:
		return {}
	var m: Dictionary = current_def()["melee"]
	_strike_charge = charge
	_melee_state = "swing"
	_strike_left = float(m.get("windup", 0.2))
	cooldown = float(m.get("cooldown", 0.6))
	if not instant and current == WeaponDefs.KNIFE and knife.begin_stab():
		_strike_left = HandStab.HIT                 # nah genug an jemandem: ein Stich in die Stelle, auf die man schaut
		cooldown = HandStab.AGAIN + 0.02
		return {}
	_swing_effects(m)
	if instant:
		_melee_state = ""
		return resolve_melee(charge, dir_override)
	return {}


func _swing_effects(m: Dictionary) -> void:
	var kind := String(m.get("swing_kind", "bat"))
	if hands.has_method("swing"):
		hands.call("swing", kind)
	else:
		hands.punch(1 if swings_total % 2 == 0 else 0)
	if audio != null:
		audio.swing(String(current_def().get("sound", "bat")), player.camera.global_position)


## Ausholen beginnen (Taste gedrückt).
func begin_charge() -> bool:
	if not melee_drawn() or cooldown > 0.0 or _melee_state != "" or not ArmsBalance.MELEE_ENABLED:
		return false
	var m: Dictionary = current_def()["melee"]
	if float(m.get("charge_max", 0.0)) <= 0.0:
		try_melee(0.0)
		return true
	_melee_state = "charge"
	_charge = 0.0
	return true


## Der Treffer eines Schlags: Passanten im Kegel (Schaden nach Zone und Kraft, Stoß, Betäubung, Blutung), sonst Auto,
## Gegenstand, Wand. Gibt {kind, pos, ped, zone, killed, damage, power, stunned, bleeding} zurück.
func resolve_melee(charge := 0.0, dir_override := Vector3.ZERO) -> Dictionary:
	var def := current_def()
	var m: Dictionary = def["melee"]
	var from := player.camera.global_position
	var fwd := dir_override.normalized() if dir_override != Vector3.ZERO else -player.camera.global_transform.basis.z
	var cmax := float(m.get("charge_max", 0.0))
	var frac := clampf(charge / cmax, 0.0, 1.0) if cmax > 0.0 else 0.0
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	var power := lerpf(1.0, float(m.get("charge_mult", 1.0)), frac) * (1.0 + float(m.get("speed_mult", 0.0)) * clampf(speed / Player.SPRINT_SPEED, 0.0, 1.0))
	swings_total += 1
	player.kick_recoil(float(m.get("camera_kick", 0.0)))
	var space := player.get_world_3d().direct_space_state
	var tgt := Shot.melee_target(get_tree(), space, from, fwd, float(m.get("reach", 2.0)), float(m.get("arc_deg", 35.0)), [player.get_rid()])
	var out := {"kind": "none", "pos": tgt["pos"], "ped": null, "zone": "", "killed": false, "damage": 0.0, "power": power, "weapon": current, "stunned": false, "bleeding": false}
	# Wer in Bahn, Bus oder Auto sitzt (Auftrag 67)
	var sat := Shot.seated_target(get_tree(), space, from, fwd, float(m.get("reach", 2.0)), [player.get_rid()])
	if not sat.is_empty() and (String(tgt["kind"]) != "ped" or float(sat["t"]) < float(tgt["dist"])):
		_melee_seated(out, sat, def, m, power, fwd)
		swung.emit(out)
		return out
	match String(tgt["kind"]):
		"ped":
			_melee_ped(out, tgt, def, m, power, fwd)
		"env":
			var hit: Dictionary = tgt["hit"]
			var col := hit["collider"] as Node
			if col != null and col.has_method("take_punch"):
				# Fahrer auf Rad oder Roller (Strang `riders`): ein Hieb holt ihn mit etwas Glück vom Rad
				col.call("take_punch", fwd, float(def.get("damage", 10.0)) * power * ArmsBalance.MELEE_RIDER_DAMAGE_SCALE, player.global_position)
				out["kind"] = "rider"
				if audio != null:
					audio.melee_hit("body", hit["position"])
				swung.emit(out)
				return out
			var w := Shot.apply_world(hit, fwd, def, gore, power, false)
			out["kind"] = w["kind"]
			if audio != null:
				audio.melee_hit("world" if String(w["kind"]) != "vehicle" else "metal", hit["position"])
			if String(w["kind"]) == "prop":
				var rb := hit["collider"] as RigidBody3D
				if rb != null:
					rb.apply_impulse(fwd * ArmsBalance.MELEE_PROP_SPEED * power * 0.1, hit["position"] - rb.global_position)
	swung.emit(out)
	return out


func _melee_ped(out: Dictionary, tgt: Dictionary, def: Dictionary, m: Dictionary, power: float, fwd: Vector3, quiet := false) -> void:
	var ped: Pedestrian = tgt["ped"]
	var pos: Vector3 = tgt["pos"]
	var zone := ped.zone_of(pos)
	var dir := Vector3(fwd.x, 0.15, fwd.z).normalized()
	var shooter := player.global_position
	var alive_before := not ped.dead
	var lay := Shot.is_downed(ped)
	var impulse := float(m.get("impulse", 3.0)) * power
	out["kind"] = "ped"
	out["ped"] = ped
	out["zone"] = zone
	var bleeds := float(m.get("bleed_dps", 0.0)) > 0.0 and ArmsBalance.BLEED_ENABLED
	if bleeds:
		# Stich: wie ein Schuss (tötet, wirft Verwundete um), dazu eine Blutung
		ped.blade_hit = true
		var r := ped.take_shot(dir, float(def.get("damage", 10.0)) * power, shooter, pos, def.get("zones", {}))
		out["damage"] = r["damage"]
		out["killed"] = bool(r["killed"]) and alive_before
		if float(r["damage"]) > 0.0 and not ped.dead:
			_start_bleeding(ped, m, dir)
			out["bleeding"] = true
	else:
		var dmg := float(def.get("damage", 10.0)) * float((def.get("zones", {}) as Dictionary).get(zone, 1.0)) * power
		out["damage"] = dmg
		var knocks_out: bool = bool(m.get("stun", false)) and ped.health - dmg <= 0.0 and ped.role != "officer"
		if knocks_out:
			ped.stay_down = true                   # bewusstlos statt aufstehen: bleibt liegen, bis das K.O. endet
			out["stunned"] = true
		ped.touch_point = pos
		ped.take_hit(dir, dmg, shooter)
		if impulse > 0.0:
			if ped.state == Pedestrian.State.STAGGER:
				ped.stagger_vel = Vector3(dir.x, 0.0, dir.z) * impulse
			elif ped.state == Pedestrian.State.RAGDOLL and not lay:
				Ragdoll.push(ped.ragdoll, dir, impulse)
	if gore != null and (float(out["damage"]) > 0.0 or lay):
		var n := Vector3(-fwd.x, 0.1, -fwd.z).normalized()
		if bool(out.get("stab", false)):
			knife.bleed(ped, pos, n, bool(out["killed"]))          # die Klinge steckt: wenig, es läuft herunter statt zu spritzen
		else:
			Shot.bleed_on_hit(gore, ped, pos, dir, n, float(out["damage"]), bool(out["killed"]))
	if audio != null:
		audio.melee_hit("stab" if bleeds else "body", pos)
	var stab := bleeds
	if not alive_before:                          # ein Toter: keine zweite Meldung, niemand erschrickt noch einmal (Auftrag 65)
		Events.send("melee_hit", {"target": ped, "weapon": current, "pos": pos, "damage": 0.0, "zone": zone, "killed": false, "stunned": false})
		return
	Events.send("crime", {"kind": String(def.get("crime", "assault")), "pos": shooter, "severity": ArmsBalance.MELEE_SEVERITY_STAB if stab else ArmsBalance.MELEE_SEVERITY})
	if bool(out["killed"]):
		Events.send("crime", {"kind": "kill", "pos": ped.global_position, "severity": 100})
	Events.send("melee_hit", {"target": ped, "weapon": current, "pos": pos, "damage": out["damage"], "zone": zone, "killed": out["killed"], "stunned": out["stunned"]})
	if ArmsBalance.MELEE_PANIC_ENABLED:
		if quiet:
			knife.scare_quiet(ped, shooter)
		else:
			_scare_witnesses(ped, shooter, float(m.get("witness_radius", 0.0)))


## Hieb oder Stich gegen jemanden, der in einem Fahrzeug sitzt: derselbe Weg wie ein Schuss, ohne Scheibe und ohne Fall.
func _melee_seated(out: Dictionary, hit: Dictionary, def: Dictionary, m: Dictionary, power: float, fwd: Vector3) -> void:
	var stab := float(m.get("bleed_dps", 0.0)) > 0.0
	var alive: bool = not (hit["collider"] as Node).dead()
	hit.erase("entry")
	var r := Shot.apply(hit, fwd, def, player.global_position, gore, power)
	for key: String in ["kind", "ped", "zone", "damage", "killed", "pos"]:
		out[key] = r[key]
	if audio != null:
		audio.melee_hit("stab" if stab else "body", hit["position"])
	if alive:
		Events.send("crime", {"kind": String(def.get("crime", "assault")), "pos": player.global_position, "severity": ArmsBalance.MELEE_SEVERITY_STAB if stab else ArmsBalance.MELEE_SEVERITY})
		if bool(out["killed"]):
			Events.send("crime", {"kind": "kill", "pos": hit["position"], "severity": 100})
		if ArmsBalance.MELEE_PANIC_ENABLED:
			_scare_witnesses(null, player.global_position, float(m.get("witness_radius", 0.0)))
	Events.send("melee_hit", {"target": r["ped"], "weapon": current, "pos": hit["position"], "damage": out["damage"], "zone": out["zone"], "killed": out["killed"], "stunned": false})


## Zeugen eines Nahkampftreffers (kein Knall, aber man sieht es): Passanten im Umkreis rennen weg, je weiter, desto später.
## Die Regeln, wer überhaupt flieht (Beamte, Verkäufer, Liegende), stehen in `Pedestrian.panic`.
func _scare_witnesses(victim: Pedestrian, from: Vector3, radius: float) -> void:
	if radius <= 0.0:
		return
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var p := n as Pedestrian
		if p == null or p == victim or p.dead:
			continue
		var dist := p.global_position.distance_to(from)
		if dist > radius:
			continue
		var delay := clampf(dist / radius, 0.0, 1.0) * ArmsBalance.MELEE_PANIC_DELAY_MAX
		if delay < 0.05:
			p.panic(from)
		else:
			var pid := p.get_instance_id()
			get_tree().create_timer(delay).timeout.connect(func() -> void:
				var q := instance_from_id(pid) as Pedestrian         # über die Kennung, ein freigegebener Passant ist dann null
				if q != null:
					q.panic(from))


# --- Blutung (Messerstich) ---

func _start_bleeding(ped: Pedestrian, m: Dictionary, dir: Vector3) -> void:
	for b in _bleeders:
		if b["ped"] == ped:
			b["left"] = float(m["bleed_time"])
			return
	if _bleeders.size() >= ArmsBalance.BLEED_MAX_TRACKED:
		_bleeders.pop_front()
	_bleeders.append({"ped": ped, "left": float(m["bleed_time"]), "dps": float(m["bleed_dps"]), "drip": ArmsBalance.BLEED_DRIP_INTERVAL * 0.5, "dir": dir, "kills": bool(m.get("bleed_kills", false))})


func _tick_bleeding(delta: float) -> void:
	var i := _bleeders.size() - 1
	while i >= 0:
		var b: Dictionary = _bleeders[i]
		if not is_instance_valid(b["ped"]):              # schon freigegeben: nicht einmal casten (sonst Fehler in jedem Bild)
			_bleeders.remove_at(i)
			i -= 1
			continue
		var ped := b["ped"] as Pedestrian
		if ped == null or ped.dead or not ped.is_inside_tree() or float(b["left"]) <= 0.0:
			_bleeders.remove_at(i)
			i -= 1
			continue
		b["left"] = float(b["left"]) - delta
		ped.health -= float(b["dps"]) * delta
		if ped.health <= 0.0 and bool(b["kills"]):
			ped.die(b["dir"])
			Events.send("crime", {"kind": "kill", "pos": ped.global_position, "severity": 100})
			Events.send("bled_out", {"target": ped, "pos": ped.global_position})
		else:
			b["drip"] = float(b["drip"]) - delta
			if float(b["drip"]) <= 0.0:
				b["drip"] = ArmsBalance.BLEED_DRIP_INTERVAL
				if gore != null and gore.is_inside_tree():
					gore.stain_at(ped.global_position + Vector3(0, 0.02, 0), ArmsBalance.BLEED_DRIP_SIZE)
		i -= 1


func bleeding_count() -> int:
	return _bleeders.size()


# --- Takt ---

## Ein Menü hält das Spiel an (der Baum pausiert, `_physics_process` läuft nicht): Wer gerade ausholt, holt danach nicht weiter aus
## und schlägt auch nicht auf einen Schlag los (die Maustaste wurde im Menü losgelassen).
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_abort_charge()


func _play_later(seconds: float, key: String, pos: Vector3) -> void:
	_later.append({"t": _clock + seconds, "key": key, "pos": pos})


func _physics_process(delta: float) -> void:
	_clock += delta
	cooldown = maxf(cooldown - delta, -delta)
	bar_t = maxf(bar_t - delta, 0.0)
	if bloom > 0.0 and _clock - _shot_clock > float(current_def().get("fire_interval", 0.1)) * ArmsBalance.BLOOM_HOLD_FACTOR:
		bloom = maxf(bloom - float(current_def().get("spread_recover", 6.0)) * delta, 0.0)
	var i := 0
	while i < _later.size():
		if _clock >= float(_later[i]["t"]):
			if audio != null:
				audio.play(String(_later[i]["key"]), _later[i]["pos"], -3.0, 6.0)
			_later.remove_at(i)
		else:
			i += 1
	_tick_bleeding(delta)
	if reload_left > 0.0:
		reload_left -= delta
		hands.set_reload(1.0 - clampf(reload_left / _reload_total, 0.0, 1.0))
		if reload_left <= 0.0:
			_finish_reload()
	if player == null or not is_instance_valid(player):
		return
	# Der Schlag läuft weiter (Treffer nach dem Ausholen), auch wenn gerade etwas anderes los ist
	if _melee_state == "swing":
		_strike_left -= delta
		if _strike_left <= 0.0:
			_melee_state = ""
			if melee_drawn():
				var out := resolve_melee(_strike_charge) if not knife.stabbing else knife.resolve_stab()
				if knife.stabbing:
					knife.stabbing = false
				elif String(out.get("kind", "none")) != "none":
					if hands.has_method("swing_landed"):
						hands.call("swing_landed", float(out.get("power", 1.0)))      # Auftrag 56: Halt und Rückprall im Trefferbild
					wear_down(current)
	# Im Auto, auf dem Rad oder am Boden steckt die Waffe weg
	# An Bord von Bahn und Bus bleibt sie in der Hand (Auftrag 67), nur nicht am Steuer
	if armed() and (not hands_free() or GameState.down):
		if GameState.down or game.player_mode() != "car" or not car_ok_fn.is_valid() or not bool(car_ok_fn.call()):
			holster()
		return                # im Auto schießt und lädt `ActionDriveBy` (System `actions`), hier nichts doppelt
	# In einer Blende (Ladentür) bleibt die Waffe in der Hand, geschossen wird solange nicht. Festnahme und Aufgeben
	# stecken sie über das CrimeSystem weg.
	if game.busy_scene or not player.can_act() or game.menus.is_open():
		_abort_charge()
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if hands_free() and not hands.is_busy() and not phone_open:
		if Input.is_action_just_pressed("weapon_toggle"):
			toggle()
		for n in range(1, WeaponDefs.ORDER.size() + 1):
			if InputMap.has_action("weapon_%d" % n) and Input.is_action_just_pressed("weapon_%d" % n):
				select_slot(n)
	if melee_drawn():
		_melee_input(delta, captured)
		return
	if not drawn():
		return
	if Input.is_action_just_pressed("reload"):
		start_reload()
	if WeaponDefs.is_auto(current) and ArmsBalance.AUTO_FIRE_ENABLED:
		if trigger_override or (captured and Input.is_action_pressed("attack")):
			try_fire()
	elif captured and Input.is_action_just_pressed("attack"):
		try_fire()


## Zu Fuß oder als Fahrgast an Bord (nicht am Steuer der Bahn): Dann ist Platz für Waffe, Faust und Wurf.
func hands_free() -> bool:
	return game.player_mode() == "" or game.player_mode() == "ride" and not bool(player.ride.get("driving"))


func _melee_input(delta: float, captured: bool) -> void:
	if knife.input(captured):
		return
	if not captured:
		_abort_charge()
		return
	if _melee_state == "":
		if Input.is_action_just_pressed("attack"):
			begin_charge()
	elif _melee_state == "charge":
		var cmax := float(current_def()["melee"].get("charge_max", 0.5))
		_charge = minf(_charge + delta, cmax)
		if hands.has_method("set_windup"):
			hands.call("set_windup", _charge / maxf(cmax, 0.01))
		if not Input.is_action_pressed("attack"):
			var c := _charge
			_melee_state = ""
			try_melee(c)
			if hands.has_method("set_windup"):
				hands.call("set_windup", 0.0)


## Das Mausrad schaltet durch die Waffen (nur bei erfasster Maus, ohne Menü).
func _unhandled_input(event: InputEvent) -> void:
	if not ArmsBalance.WHEEL_ENABLED or player == null or not is_instance_valid(player):
		return
	if not (event is InputEventMouseButton) or not (event as InputEventMouseButton).pressed:
		return
	var b := (event as InputEventMouseButton).button_index
	if b != MOUSE_BUTTON_WHEEL_UP and b != MOUSE_BUTTON_WHEEL_DOWN:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not player.can_act() or game.menus.is_open() or game.busy_scene \
			or not hands_free() or hands.is_busy():
		return
	cycle(1 if b == MOUSE_BUTTON_WHEEL_UP else -1)
	get_viewport().set_input_as_handled()


# --- Spielstand ---

## Neues Format: `ammo` = {Waffe: {mag}}, `reserves` = {Art: Schuss}, `last` = zuletzt benutzte Waffe. Alte Stände
## (`ammo` mit `reserve` je Waffe) laden weiter: die Reserve einer Waffe geht in die Reserve ihrer Munitionsart.
func save() -> Dictionary:
	var a := {}
	for id in ammo:
		a[id] = {"mag": int(ammo[id]["mag"])}
	return {"owned": owned.keys(), "ammo": a, "reserves": reserves.duplicate(), "last": last_used, "wear": wear.duplicate(), "knives": knife.save()}


func load_data(d: Dictionary) -> void:
	knife.load_data(d.get("knives", []))
	owned.clear()
	ammo.clear()
	reserves.clear()
	var ids: Variant = d.get("owned", [])
	if ids is Array:
		for id in ids:
			if WeaponDefs.exists(str(id)):
				owned[str(id)] = true
	wear.clear()
	var worn: Variant = d.get("wear", {})
	if worn is Dictionary:
		for id in worn:
			if owned.has(String(id)) and WeaponDefs.durability(String(id)) > 0:
				wear[String(id)] = clampi(int(worn[id]), 0, WeaponDefs.durability(String(id)) - 1)
	var a: Variant = d.get("ammo", {})
	if a is Dictionary:
		for id in a:
			if not owned.has(String(id)) or not WeaponDefs.is_ranged(String(id)) or not (a[id] is Dictionary):
				continue
			var e: Dictionary = a[id]
			var mag_size := int(WeaponDefs.get_def(String(id)).get("mag", 0))
			ammo[String(id)] = {"mag": clampi(int(e.get("mag", 0)), 0, mag_size)}
			if e.has("reserve"):                          # alter Spielstand: Reserve je Waffe
				var kind := WeaponDefs.ammo_kind_of(String(id))
				reserves[kind] = maxi(int(reserves.get(kind, 0)), int(e["reserve"]))
	var r: Variant = d.get("reserves", {})
	if r is Dictionary:
		for kind in r:
			if WeaponDefs.AMMO_KINDS.has(String(kind)):
				reserves[String(kind)] = clampi(int(r[kind]), 0, int(WeaponDefs.kind_info(String(kind)).get("reserve_max", 0)))
	for kind in reserves.keys():                       # alte Reserve je Waffe: auf die Obergrenze der Art kürzen
		reserves[kind] = clampi(int(reserves[kind]), 0, int(WeaponDefs.kind_info(String(kind)).get("reserve_max", 0)))
	for id in owned.keys():
		if WeaponDefs.is_ranged(String(id)) and not ammo.has(id):
			give(String(id))
	last_used = str(d.get("last", WeaponDefs.PISTOL))
	if not owned.has(last_used):
		last_used = _first_owned() if _first_owned() != "" else WeaponDefs.PISTOL
	# Wer beim Laden eine Waffe in der Hand hat, die der geladene Stand nicht kennt (oder nicht mehr erlaubt), steckt sie weg;
	# sonst bleibt sie gezogen, aber ohne halbes Nachladen oder Ausholen.
	if armed():
		if not has_weapon(current) or not WeaponDefs.allowed(current):
			holster()
		else:
			_cancel_actions()
