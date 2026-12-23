class_name ActionMelee
extends Node
## Nahkampf-Feinschliff (Auftrag 55, `actions`):
##  * Schwerer Schlag: Linke Maustaste halten statt tippen. Die Kraft steigt bis `HEAVY_MAX_HOLD`, mehr Schaden (`HEAVY_DAMAGE_MULT`),
##    ab halber Kraft wirft der Treffer die Figur um (Ragdoll). Kostet Ausdauer. Ein Tipp schlägt beim Loslassen zu wie bisher.
##    Beim Halten holt die rechte Faust sichtbar aus (`Hands.set_charge`). Ein Tipp kurz vor Ende des Cooldowns geht nicht verloren
##    (`PUNCH_BUFFER`), er kommt, sobald die Faust wieder frei ist (Auftrag 56).
##  * Schlagkombination: Der dritte Tipp-Schlag innerhalb `COMBO_WINDOW` ist stärker (`COMBO_THIRD_MULT`).
##  * Ausweichen: A oder D zweimal antippen oder Alt + Richtung. Kurzer Schritt (`DODGE_DISTANCE`) mit Unverwundbarkeit
##    (`Player.invuln_left`, `DODGE_INVULN`).
##  * Schubsen (F): stößt eine Figur ohne Schaden weg; nur mit Wucht (Sprint) fällt sie hin.
##  * Ausdauer: sinkt beim Sprinten und bei diesen Zügen, wächst von selbst; ohne Rest gibt es keinen schweren Schlag, kein Ausweichen
##    und kein Schubsen.
## Der Schaden kommt über das Ereignis `punch_hit` des Kerns (er hat den normalen Schaden schon verteilt): hier kommt nur der Zuschlag.

var sys: ActionsSystem
var stamina := ActionsBalance.STAMINA_MAX
var holding := false
var hold_t := 0.0
var combo := 0
var combo_t := 0.0
var dodge_left := 0.0
var dodge_dir := Vector3.ZERO
var dodge_cd := 0.0
var shove_cd := 0.0
var pending_power := 0.0
var pending_third := false
var pending_t := 0.0
var counts := {"heavy": 0, "third": 0, "dodge": 0, "shove": 0, "shove_fall": 0, "bonus_damage": 0.0}
var last_shove_force := 0.0
var _queued := 0.0                     # gemerkter Schlag: so lange war die Taste gehalten
var _queue_t := 0.0                    # so lange gilt er noch
var _shove_ped: Pedestrian = null      # wartet auf das Trefferbild des Schubsens
var _used := false
var _tap_left := -1.0
var _tap_right := -1.0
var _clock := 0.0


func setup(owner_sys: ActionsSystem) -> void:
	sys = owner_sys
	Events.on("punch_hit", _on_punch_hit)
	sys.player.hands.strike_contact.connect(_on_strike_contact)


func _exit_tree() -> void:
	Events.off("punch_hit", _on_punch_hit)


func reset() -> void:
	stamina = ActionsBalance.STAMINA_MAX
	holding = false
	hold_t = 0.0
	combo = 0
	combo_t = 0.0
	dodge_left = 0.0
	pending_t = 0.0
	_queue_t = 0.0
	_shove_ped = null
	if sys != null and sys.player != null:
		sys.player.invuln_left = 0.0


func can_spend(cost: float) -> bool:
	return stamina >= maxf(cost, ActionsBalance.STAMINA_EMPTY_BLOCK)


func spend(cost: float) -> void:
	stamina = maxf(stamina - cost, 0.0)
	_used = true


# ---------------------------------------------------------------------------------------------------- Schlag

func punch_ready() -> bool:
	var p: Player = sys.player
	return ActionsBalance.MELEE_ENABLED and p.can_act() and not p.weapon_drawn and not p.melee_drawn and not p.hands.is_busy()


func begin_hold() -> bool:
	if holding or not punch_ready():
		return false
	holding = true
	hold_t = 0.0
	return true


## Maustaste losgelassen: Schlag auslösen. Gibt zurück, ob ein Schlag begann.
func end_hold() -> bool:
	if not holding:
		return false
	holding = false
	sys.hud_ui.set_bar(false)
	if not punch_ready():
		return false
	if sys.player.punch_cooldown > 0.0 and sys.player.punch_cooldown <= ActionsBalance.PUNCH_BUFFER:
		_queued = hold_t
		_queue_t = ActionsBalance.PUNCH_BUFFER + 0.05
		return false
	return punch_after(hold_t)


## Ein Schlag nach `held` Sekunden Halten (Prüfskripte rufen das direkt).
func punch_after(held: float) -> bool:
	var power := ActionRules.heavy_power(held)
	if power > 0.0 and not can_spend(ActionsBalance.STAMINA_HEAVY):
		power = 0.0
	var count := combo + 1 if combo_t > 0.0 else 1               # zählt erst, wenn der Schlag auch ausgeführt wird (nicht im Cooldown)
	var third := power <= 0.0 and count >= 3
	if not sys.player.punch_now(power):
		return false
	if power > 0.0 or third:
		combo = 0
	else:
		combo = count
	if power <= 0.0:
		combo_t = ActionsBalance.COMBO_WINDOW
	pending_power = power
	pending_third = third
	pending_t = 0.6
	if power > 0.0:
		spend(ActionsBalance.STAMINA_HEAVY)
		counts["heavy"] = int(counts["heavy"]) + 1
		sys.player.punch_cooldown = Balance.PUNCH_COOLDOWN * 1.5
	if third:
		counts["third"] = int(counts["third"]) + 1
	return true


## Zuschlag, wenn der Kern den normalen Treffer verteilt hat (Ereignis `punch_hit`).
func _on_punch_hit(d: Dictionary) -> void:
	if pending_t <= 0.0:
		return
	var ped := d.get("target") as Pedestrian
	if ped == null or not is_instance_valid(ped) or ped.dead:
		return
	var dir: Vector3 = d.get("dir", Vector3.FORWARD)
	var mult := ActionRules.punch_damage(1.0, pending_power, pending_third)
	var extra := Balance.PUNCH_DAMAGE * sys.player.fist_mult * (mult - 1.0)
	if extra > 0.0 and not ped.is_protected():
		extra *= ped.fist_share()                    # wer sich wehrt, steckt mehr weg (Auftrag 63)
		counts["bonus_damage"] = float(counts["bonus_damage"]) + extra
		ped.health -= extra
		if ped.health <= 0.0 and ped.state != Pedestrian.State.RAGDOLL and ped.state != Pedestrian.State.STAGGER:
			ped.take_hit(dir, 0.0, sys.player.global_position)
	if pending_power >= 0.5 and not ped.dead and not ped.is_protected():
		ped.start_ragdoll(dir * ActionsBalance.HEAVY_THROW * pending_power + Vector3(0, 2.0, 0))
		Sfx.play_at("hit", ped.global_position + Vector3(0, 1.2, 0), 0.0)
	pending_t = 0.0


# ---------------------------------------------------------------------------------------------------- Ausweichen

## Ein Schritt zur Seite (`dir` in Weltkoordinaten, waagerecht). Gibt false zurück, wenn es gerade nicht geht.
func dodge(dir: Vector3) -> bool:
	if not ActionsBalance.MELEE_ENABLED or dodge_cd > 0.0 or dodge_left > 0.0 or not sys.player.can_act() or not can_spend(ActionsBalance.STAMINA_DODGE):
		return false
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() < 0.1:
		return false
	dodge_dir = d.normalized()
	dodge_left = ActionsBalance.DODGE_TIME
	dodge_cd = ActionsBalance.DODGE_COOLDOWN
	sys.player.invuln_left = ActionsBalance.DODGE_INVULN
	spend(ActionsBalance.STAMINA_DODGE)
	counts["dodge"] = int(counts["dodge"]) + 1
	Sfx.play("whoosh", -7.0)
	sys.player.hands.lean(dodge_dir.dot(sys.player.global_transform.basis.x), ActionsBalance.DODGE_TIME)
	return true


func _dodge_input() -> void:
	var p: Player = sys.player
	var b := p.global_transform.basis
	var dirs := {"move_left": -b.x, "move_right": b.x, "move_forward": -b.z, "move_back": b.z}
	if Input.is_action_pressed("dodge"):
		for a in dirs:
			if Input.is_action_just_pressed(a):
				dodge(dirs[a])
				return
	if Input.is_action_just_pressed("move_left"):
		if _tap_left > 0.0 and _clock - _tap_left <= ActionsBalance.DODGE_DOUBLE_TAP:
			dodge(-b.x)
			_tap_left = -1.0
		else:
			_tap_left = _clock
	if Input.is_action_just_pressed("move_right"):
		if _tap_right > 0.0 and _clock - _tap_right <= ActionsBalance.DODGE_DOUBLE_TAP:
			dodge(b.x)
			_tap_right = -1.0
		else:
			_tap_right = _clock


# ---------------------------------------------------------------------------------------------------- Schubsen

## Die Figur, die man jetzt schubsen könnte (vor dem Spieler, in Reichweite), sonst null.
func shove_target() -> Pedestrian:
	var hit: Dictionary = sys.look_ray(8, ActionsBalance.SHOVE_RANGE)
	if not hit.is_empty():
		var p := ActionRules.ped_of(hit["collider"] as Node)
		if p != null and not p.dead:
			return p
	return null


## Taste F: Beide Hände stoßen vor, geschubst wird im Trefferbild (`_on_strike_contact`).
func begin_shove(ped: Pedestrian) -> bool:
	if sys.throwing.carry.two_handed():
		return false                                   # beide Hände sind voll
	if not shove_ok(ped) or sys.player.hands.is_busy() or sys.player.weapon_drawn or sys.player.melee_drawn:
		return shove(ped) > 0.0                        # mit einer Waffe in der Hand wie bisher sofort
	_shove_ped = ped
	sys.player.hands.shove()
	return true


func _on_strike_contact(kind: String, _side: int, _power: float) -> void:
	if kind != "shove" or _shove_ped == null:
		return
	var ped := _shove_ped if is_instance_valid(_shove_ped) else null
	_shove_ped = null
	if ped != null and sys.flat_dist(ped.global_position, sys.player.global_position) <= ActionsBalance.SHOVE_RANGE + 0.4 and shove(ped, false) > 0.0:
		sys.player.hands.strike_landed(1.0)


func shove_ok(ped: Pedestrian) -> bool:
	if not ActionsBalance.MELEE_ENABLED or ped == null or not is_instance_valid(ped) or ped.dead or ped.is_protected():
		return false
	if shove_cd > 0.0 or not can_spend(ActionsBalance.STAMINA_SHOVE) or not sys.player.can_act():
		return false
	return not (ped.state in [Pedestrian.State.RAGDOLL, Pedestrian.State.KO, Pedestrian.State.GETUP, Pedestrian.State.DEAD])


## Schubst `ped` sofort (Wucht aus dem Tempo des Spielers). Gibt die Wucht zurück (0 = nichts passiert).
func shove(ped: Pedestrian, animate := true) -> float:
	if not shove_ok(ped):
		return 0.0
	var pl: Vector3 = sys.player.global_position
	var dir := ped.global_position - pl
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.05 else -sys.player.global_transform.basis.z
	var run := Vector2(sys.player.velocity.x, sys.player.velocity.z).length()
	var force := ActionsBalance.SHOVE_SPEED + run
	last_shove_force = force
	shove_cd = ActionsBalance.SHOVE_COOLDOWN
	spend(ActionsBalance.STAMINA_SHOVE)
	counts["shove"] = int(counts["shove"]) + 1
	if animate:
		sys.player.hands.shove()
	Sfx.play("whoosh", -5.0)
	if force >= ActionsBalance.SHOVE_RAGDOLL_FROM:
		counts["shove_fall"] = int(counts["shove_fall"]) + 1
		ped.start_ragdoll(dir * force * 0.8 + Vector3(0, 1.5, 0))
	else:
		ped.take_hit(dir, 0.0, pl)                    # zuckt und reagiert nach Charakter, ohne Schaden
		ped.move_and_collide(dir * 0.3)               # nicht in eine Wand setzen
	Events.send("shoved", {"ped": ped, "force": force})
	Events.send("crime", {"kind": "assault", "pos": pl, "severity": 15})
	return force


# ---------------------------------------------------------------------------------------------------- Takt

func tick(delta: float) -> void:
	_clock += delta
	var p: Player = sys.player
	pending_t = maxf(pending_t - delta, 0.0)
	combo_t = maxf(combo_t - delta, 0.0)
	dodge_cd = maxf(dodge_cd - delta, 0.0)
	shove_cd = maxf(shove_cd - delta, 0.0)
	p.invuln_left = maxf(p.invuln_left - delta, 0.0)
	if p.active and p.can_act() and ActionsBalance.MELEE_ENABLED:
		var run := Vector2(p.velocity.x, p.velocity.z).length()
		if Input.is_action_pressed("sprint") and p.load_sprint and run > Player.WALK_SPEED + 0.6:
			spend(ActionsBalance.STAMINA_SPRINT * delta)
		elif not sys.throwing.carry.straining():             # wer schleppt, erholt sich nicht (Auftrag 56)
			stamina = minf(stamina + ActionsBalance.STAMINA_REGEN * delta, ActionsBalance.STAMINA_MAX)
		_dodge_input()
		if Input.is_action_just_pressed("shove"):
			begin_shove(shove_target())
	else:
		stamina = minf(stamina + ActionsBalance.STAMINA_REGEN * delta, ActionsBalance.STAMINA_MAX)
	if dodge_left > 0.0:
		var step := minf(delta, dodge_left)
		p.move_and_collide(dodge_dir * (ActionsBalance.DODGE_DISTANCE / ActionsBalance.DODGE_TIME) * step)
		dodge_left -= delta
	if _queue_t > 0.0:
		_queue_t -= delta
		if punch_ready() and p.punch_cooldown <= 0.0:
			_queue_t = 0.0
			punch_after(_queued)
	var wind := 0.0
	if holding:
		if not punch_ready():
			holding = false
			sys.hud_ui.set_bar(false)
		else:
			hold_t = minf(hold_t + delta, ActionsBalance.HEAVY_MAX_HOLD + 0.2)
			if can_spend(ActionsBalance.STAMINA_HEAVY):
				wind = clampf((hold_t - ActionsBalance.HEAVY_SHOW_HOLD) / (ActionsBalance.HEAVY_MAX_HOLD - ActionsBalance.HEAVY_SHOW_HOLD), 0.0, 1.0)
			if hold_t >= ActionsBalance.HEAVY_MIN_HOLD and can_spend(ActionsBalance.STAMINA_HEAVY):
				sys.hud_ui.set_bar(true, "Schwerer Schlag", ActionRules.heavy_power(hold_t), "Loslassen schlägt zu", Glass.DANGER)
	p.hands.set_charge(wind)
	sys.hud_ui.set_stamina(stamina / ActionsBalance.STAMINA_MAX, _used, delta)
	_used = false
