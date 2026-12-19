class_name ActionPick
extends Node
## Taschendiebstahl (Auftrag 55, `actions`): Von hinten an eine gehende oder stehende Figur herangehen (höchstens `PICK_RANGE`, im
## Rücken innerhalb `PICK_BACK_ANGLE`), E halten (`PICK_TIME`). Die Chance hängt vom Glück der Figur (fest aus dem Samen), davon,
## ob sie geht, und vom Tempo des Spielers ab (`ActionRules.pick_chance`). Gelingt es, gibt es 10 bis 60 € Schwarzgeld und keiner
## merkt etwas; sonst dreht sich die Figur um, ruft und schlägt zu oder rennt weg, die Polizei kann es sehen (`crime`/`pickpocket`).
## Keine Waffe nötig; mit gezogener Waffe oder Ding in der Hand geht es nicht.
## Ereignisse: `pickpocket {ped, loot, success}`, `crime {kind: "pickpocket"}`.

var sys: ActionsSystem
var active := false
var ped: Pedestrian = null
var t := 0.0
var locks := {}
var attempts := {}
var count_ok := 0
var count_fail := 0
var count_aborted := 0
var last_loot := 0
var last_chance := 0.0
var _grace := 0.0


func setup(owner_sys: ActionsSystem) -> void:
	sys = owner_sys


func reset() -> void:
	active = false
	ped = null
	t = 0.0
	locks.clear()
	attempts.clear()
	_grace = 0.0
	if sys != null and sys.hud_ui != null:
		sys.hud_ui.set_bar(false)


func is_locked(p: Pedestrian) -> bool:
	return float(locks.get(ActionRules.seed_of(p), -1.0)) > ActionRob.now_hours()


## Kann man bei dieser Figur gerade zugreifen (ohne Blick und Taste, nur Lage und Zustand)?
func can_pick(p: Pedestrian) -> bool:
	if p == null or not is_instance_valid(p) or p.dead or p.role != "civil" or p.is_in_group("clerks") or p.is_protected():
		return false
	if not (p.state in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE, Pedestrian.State.STAND, Pedestrian.State.ORDER]):
		return false
	if is_locked(p):
		return false
	var rel := sys.player.global_position - p.global_position
	if sys.flat_dist(sys.player.global_position, p.global_position) > ActionsBalance.PICK_RANGE + 0.3:
		return false
	return ActionRules.is_behind(p.look_yaw, rel, ActionsBalance.PICK_BACK_ANGLE)


func target() -> Pedestrian:
	if not ActionsBalance.PICK_ENABLED or sys.player.weapon_drawn or sys.player.melee_drawn or not sys.player.can_act() \
			or sys.throwing.has_item() or sys.player.hands.is_busy():
		return null
	var hit: Dictionary = sys.look_ray(8, ActionsBalance.PICK_RANGE + 0.7)
	if hit.is_empty():
		return null
	var p := ActionRules.ped_of(hit["collider"] as Node)
	return p if can_pick(p) else null


func hint() -> String:
	if active:
		return ""
	return "E halten  Taschen durchsuchen" if target() != null else ""


func on_interact() -> bool:
	var p := target()
	if p == null:
		return false
	begin(p)
	return true


func begin(p: Pedestrian) -> void:
	ped = p
	t = 0.0
	_grace = 0.0
	active = true


func _player_speed() -> float:
	return Vector2(sys.player.velocity.x, sys.player.velocity.z).length()


func tick(delta: float) -> void:
	if not active:
		return
	var holding := Input.is_action_pressed("interact") or sys.test_hold
	var ok := holding and is_instance_valid(ped) and can_pick(ped) and sys.player.can_act() and not sys.player.weapon_drawn
	if not ok:
		_grace += delta
		if _grace > ActionsBalance.PICK_HOLD_GRACE:
			abort()
			return
	else:
		_grace = 0.0
		t += delta
	sys.hud_ui.set_bar(true, "Taschen durchsuchen …", t / ActionsBalance.PICK_TIME, "E halten · ruhig bleiben", Glass.GOODS)
	if t >= ActionsBalance.PICK_TIME:
		finish()


func abort() -> void:
	if not active:
		return
	active = false
	count_aborted += 1
	ped = null
	sys.hud_ui.set_bar(false)


func finish() -> void:
	if not active:
		return
	var p := ped
	active = false
	ped = null
	sys.hud_ui.set_bar(false)
	if not is_instance_valid(p):
		return
	var s := ActionRules.seed_of(p)
	var n := int(attempts.get(s, 0))
	attempts[s] = n + 1
	locks[s] = ActionRob.now_hours() + ActionsBalance.PICK_LOCK_HOURS
	var pspeed := _player_speed()
	last_chance = ActionRules.pick_chance(s, p.speed_now, pspeed)
	if ActionRules.pick_succeeds(s, p.speed_now, pspeed, n):
		var loot := ActionRules.pick_loot(s, n)
		last_loot = loot
		count_ok += 1
		GameState.add_dirty(float(loot))
		Sfx.play("cloth", -6.0)
		if sys.player.hands.has_method("start_handover"):
			sys.player.hands.start_handover(0.5, false)            # die Hand nimmt das Bargeld
		Events.send("pickpocket", {"ped": p, "loot": loot, "success": true})
		return
	count_fail += 1
	last_loot = 0
	_noticed(p, s, n)
	Events.send("pickpocket", {"ped": p, "loot": 0, "success": false})


## Die Figur hat es gemerkt: umdrehen, rufen, dann schlagen oder weglaufen; Zeugen und Polizei möglich.
func _noticed(p: Pedestrian, s: int, n: int) -> void:
	var pl: Vector3 = sys.player.global_position
	p.look_yaw = p.yaw_to(pl)
	Events.send("ped_cry", {"pos": p.global_position})
	Sfx.play_at("alert", p.global_position + Vector3(0, 1.4, 0), -12.0)
	Events.send("crime", {"kind": "pickpocket", "pos": p.global_position, "severity": ActionsBalance.PICK_NOTICED_SEVERITY})
	var fight := ActionRules.keyed(s, "pick_fight", n) < ActionsBalance.PICK_NOTICED_FIGHT or p.temper == "fight"
	p.confront(pl, fight)
	GameState.toast.emit("Erwischt! Die Person hat es gemerkt.", "warn")


func save() -> Dictionary:
	var l := {}
	for k in locks:
		l[str(k)] = locks[k]
	return {"locks": l}


func load_data(d: Dictionary) -> void:
	locks.clear()
	var l: Variant = d.get("locks", {})
	if l is Dictionary:
		for k in l:
			locks[int(str(k))] = float(l[k])
