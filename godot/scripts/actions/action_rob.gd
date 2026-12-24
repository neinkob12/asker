class_name ActionRob
extends Node
## Passanten ausrauben (Auftrag 55, `actions`): Hat die gezogene Fernwaffe eine Figur zum Handheben gebracht (Zustand `THREAT`, das
## erledigt die Bedrohung des Systems `crime`), erscheint „E  Ausrauben“. Ein Balken läuft `ROB_TIME` Sekunden, dann gibt die Figur
## ihre Geldbörse her (Beute fest aus ihrem Samen, `ActionRules.rob_loot`), ein Anteil wehrt sich (`rob_resists`) und geht auf den
## Spieler los, statt zu zahlen. Danach rennt sie weg und ruft um Hilfe; Zeugen mit Sichtlinie rennen mit. Pro Figur gibt es eine
## Sperre in Spielstunden. Nie bei Verkäufern, Polizisten, Hein oder dem Waffenhändler, Toten und Liegenden.
## Ereignisse: `robbery_ped {ped, loot, success, resisted}`, `crime {kind: "robbery_ped"}`, `ped_cry {pos}`.

var sys: ActionsSystem
var active := false
var ped: Pedestrian = null
var t := 0.0
var locks := {}                  # Samen der Figur -> Spielstunde (absolut), bis zu der sie gesperrt ist
var attempts := {}               # Samen -> Zahl der Versuche (für den festen Wurf)
var count_ok := 0
var count_resisted := 0
var count_aborted := 0
var last_loot := 0
var last_reason := ""
var purse: PurseAct = null       # was das Opfer gerade tut (Geldbörse heraus, hinhalten)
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


static func now_hours() -> float:
	return float(GameState.day) * 24.0 + GameState.hour


func is_locked(p: Pedestrian) -> bool:
	return float(locks.get(ActionRules.seed_of(p), -1.0)) > now_hours()


## Warum man diese Figur nicht ausrauben kann, oder "" wenn es geht.
func why_not(p: Pedestrian) -> String:
	if p == null or not is_instance_valid(p):
		return "none"
	if p.dead or p.state == Pedestrian.State.DEAD:
		return "dead"
	if p.role != "civil" or p.is_in_group("clerks") or p.is_protected():
		return "role"
	if is_locked(p):
		return "locked"
	if p.state != Pedestrian.State.THREAT:
		return "not_threatened"
	return ""


## Die Figur unter dem Fadenkreuz in Reichweite, die jetzt ausgeraubt werden kann, sonst null.
func target() -> Pedestrian:
	if not ActionsBalance.ROB_ENABLED or not sys.player.weapon_drawn or not sys.player.can_act():
		return null
	var hit: Dictionary = sys.look_ray(1 | 8, ActionsBalance.ROB_RANGE + 1.0)
	if hit.is_empty():
		return null
	var p := ActionRules.ped_of(hit["collider"] as Node)
	if p == null or why_not(p) != "":
		last_reason = why_not(p) if p != null else "none"
		return null
	if sys.flat_dist(p.global_position, sys.player.global_position) > ActionsBalance.ROB_RANGE:
		last_reason = "range"
		return null
	return p


func hint() -> String:
	if active:
		return ""
	return "E  Ausrauben" if target() != null else ""


func on_interact() -> bool:
	var p := target()
	if p == null:
		return false
	return begin(p)


func begin(p: Pedestrian) -> bool:
	if active or why_not(p) != "":
		return false
	ped = p
	t = 0.0
	_grace = 0.0
	active = true
	var s := ActionRules.seed_of(p)
	purse = PurseAct.new()           # Geldbörse herausholen, öffnen, hinhalten
	purse.begin(p, ActionRules.rob_resists(s, p.temper == "fight", int(attempts.get(s, 0))), ActionsBalance.ROB_TIME)
	purse.pulled.connect(func(_what: String) -> void: Sfx.play("cloth", -8.0))
	Sfx.play("cloth", -4.0)
	return true


func tick(delta: float) -> void:
	_tick_ground(delta)
	if not active:
		return
	if not is_instance_valid(ped) or ped.dead or ped.state != Pedestrian.State.THREAT or GameState.down \
			or not sys.player.weapon_drawn or sys.flat_dist(ped.global_position, sys.player.global_position) > ActionsBalance.ROB_RANGE + 1.5:
		_grace += delta
		if _grace > 0.2:
			abort()
			return
	else:
		_grace = 0.0
	t += delta
	if not is_instance_valid(purse) or not purse.on:
		abort()
		return
	purse.set_rate(1.0 if _watching() else ActionsBalance.ROB_HESITATE)
	sys.hud_ui.set_bar(true, "Ausrauben …", purse.progress(), "Zielen halten · bleib nah dran", Glass.MONEY_DIRTY)
	if purse.done:
		finish()


## Siehst du ihn an? Sonst zögert er.
func _watching() -> bool:
	var cam: Camera3D = sys.player.camera
	var to := ped.global_position + Vector3(0, 1.2, 0) - cam.global_position
	return rad_to_deg((-cam.global_transform.basis.z).angle_to(to)) < ActionsBalance.ROB_LOOK_ANGLE


## Schuss in der Nähe: Wer gerade ausgeraubt wird, beeilt sich.
func on_shot(d: Dictionary) -> void:
	if active and is_instance_valid(purse) and String(d.get("by", "")) == "player":
		purse.warn_shot()


## Die freie Hand nimmt, was hingehalten wird; eine hingeworfene Börse hebst du auf, sobald sie liegt.
func _take_it() -> void:
	if not is_instance_valid(purse):
		return
	var v := purse.hand_over()
	purse = null
	if v == null:
		return
	if not v is RigidBody3D:
		sys.player.hands.take_thing(v)
		return
	var vid := v.get_instance_id()
	sys.get_tree().create_timer(0.75).timeout.connect(func() -> void:
		var q := instance_from_id(vid) as Node3D
		if q != null and q.is_inside_tree() and sys.flat_dist(q.global_position, sys.player.global_position) < 2.6:
			sys.player.hands.take_thing(q))


func abort() -> void:
	if not active:
		return
	active = false
	count_aborted += 1
	sys.hud_ui.set_bar(false)
	var fell := false
	if is_instance_valid(purse):
		purse.cancel()
		if is_instance_valid(ped) and ped.dead and not purse.dropped.is_empty():
			fell = true
			var s := ActionRules.seed_of(ped)
			_ground.append({"items": purse.dropped, "loot": ActionRules.rob_loot(s, int(attempts.get(s, 0))), "t": 0.0})
			attempts[s] = int(attempts.get(s, 0)) + 1
	purse = null
	ped = null
	GameState.toast.emit("Die Geldbörse liegt am Boden." if fell else "Ausrauben abgebrochen.", "warn")


var _ground: Array = []              # Börsen von Leuten, die mitten im Ausrauben starben (Auftrag 67): {items, loot, t}


func _tick_ground(delta: float) -> void:
	for i in range(_ground.size() - 1, -1, -1):
		var g: Dictionary = _ground[i]
		g["t"] = float(g["t"]) + delta
		var items: Array = (g["items"] as Array).filter(func(n: Variant) -> bool: return is_instance_valid(n) and (n as Node).is_inside_tree())
		if items.is_empty():
			_ground.remove_at(i)
			continue
		var at := (items[0] as Node3D).global_position
		if float(g["t"]) < 0.8 or active or at.distance_to(sys.player.global_position) > 1.5:
			continue
		_ground.remove_at(i)
		last_loot = int(g["loot"])
		GameState.add_dirty(float(g["loot"]))
		Sfx.play("cash")
		GameState.toast.emit("Geldbörse aufgehoben: %s" % ShopWare.euro(float(g["loot"])), "gain")
		sys.player.hands.take_thing(items[0])
		for k in range(1, items.size()):
			(items[k] as Node).queue_free()


## Fertig: Beute oder Gegenwehr, dann rennt die Figur weg, Zeugen auch.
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
	locks[s] = now_hours() + ActionsBalance.ROB_LOCK_HOURS
	var pl: Vector3 = sys.player.global_position
	_take_it()
	p.set_meta("rob_free_until", Time.get_ticks_msec() * 0.001 + ActionsBalance.ROB_FREE_SECONDS)     # `crime` bedroht die Figur nicht gleich wieder
	var resists := ActionRules.rob_resists(s, p.temper == "fight", n)
	Events.send("crime", {"kind": "robbery_ped", "pos": p.global_position, "severity": ActionsBalance.ROB_SEVERITY})
	p.release_threat()
	if resists:
		count_resisted += 1
		last_loot = 0
		p.confront(pl, true)
		GameState.toast.emit("Er wehrt sich!", "warn")
		Events.send("robbery_ped", {"ped": p, "loot": 0, "success": false, "resisted": true})
		return
	var loot := ActionRules.rob_loot(s, n)
	last_loot = loot
	count_ok += 1
	GameState.add_dirty(float(loot))
	Sfx.play("cash")
	p.panic(pl)
	if ActionsBalance.ROB_CRY:
		Events.send("ped_cry", {"pos": p.global_position})
		Sfx.play_at("alert", p.global_position + Vector3(0, 1.4, 0), -10.0)
	_scare_witnesses(p, pl)
	Events.send("robbery_ped", {"ped": p, "loot": loot, "success": true, "resisted": false})


## Wer die Tat sieht (Radius, Sichtlinie), rennt weg.
func _scare_witnesses(victim: Pedestrian, from: Vector3) -> void:
	for n in sys.get_tree().get_nodes_in_group("pedestrians"):
		var w := n as Pedestrian
		if w == null or w == victim or w.dead:
			continue
		if sys.flat_dist(w.global_position, victim.global_position) > ActionsBalance.ROB_WITNESS_RADIUS:
			continue
		if not sys.los(w.global_position + Vector3(0, 1.5, 0), victim.global_position + Vector3(0, 1.5, 0)):
			continue
		w.panic(from)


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
