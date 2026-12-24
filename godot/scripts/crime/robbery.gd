class_name Robbery
extends Node
## Laden überfallen (Auftrag 54). Der Verkäufer (Gruppe `clerks`, Meta `shop`) hebt die Hände, sobald die gezogene Waffe auf
## ihn zeigt; hält der Spieler sie `ROBBERY_AIM_HOLD` lang drauf, beginnt der Überfall: ein Balken „Kasse wird geleert“ läuft
## `ROBBERY_TIME` Sekunden, nach `ROBBERY_ALARM_DELAY` löst der Verkäufer den Alarm aus. Am Ende kommt die Beute als Schwarzgeld.
## Kasse: `TillAct` führt den Verkäufer in Panik an die Kasse, er rafft die Beute (300 bis 1000 € je Laden und Tag) auf einmal heraus und
## wirft sie als Haufen auf die Theke; der Spieler steckt sie ein, wenn er nah genug steht (`pile`). Schaut er weg, zögert der Verkäufer; nach
## `ROBBERY_LOOK_AWAY` (Waffe weg oder zu weit: `ROBBERY_GRACE`) ist es vorbei, was schon liegt, bleibt liegen. Danach ist der Laden gesperrt.
## Die Läden kommen aus der Absprache `shops` (Knoten in Gruppe `shops`: shop_id, kind, title, door_pos, counter_pos, clerk,
## is_open()), das System `shops` ist nicht nötig. Ereignisse: robbery_started, robbery_finished, alarm, crime (robbery).

var game: Node
var armory: Armory
var hud_ui: CrimeHud
var audio: CrimeAudio
var active := false
var shop: Node = null
var clerk: Pedestrian = null
var t := 0.0
var loot := 0.0
var alarm_sent := false
var locks := {}                  # shop_id -> Spielstunde (absolut), bis zu der der Laden gesperrt ist
var rng := RandomNumberGenerator.new()
var last_reason := ""            # warum der letzte Versuch nicht zustande kam: "locked", "closed", "kind", "range" …
var _grace := 0.0
var _aim_hold := 0.0
var _aim_clerk: Pedestrian = null
var _counter := Vector3.ZERO     # Kasse (Tresen) selbst, Höhe der Ablage
var act: TillAct = null          # der Verkäufer bei der Arbeit
var _last_t := 0.0
var pile: Node3D = null          # das Geld auf dem Tresen
var pile_amount := 0.0
var _pile_t := 0.0
var _fallen: Array = []          # Scheine auf dem Boden, sie gehören zu `pile`


func setup(g: Node, a: Armory, h: CrimeHud, au: CrimeAudio) -> void:
	game = g
	armory = a
	hud_ui = h
	audio = au
	rng.seed = 31337
	Events.on("weapon_fired", _on_shot)


func _exit_tree() -> void:
	Events.off("weapon_fired", _on_shot)


## Schüsse im Laden: Ein Warnschuss des Spielers macht den Verkäufer schneller, schießt die Polizei, geht er in Deckung und es ist vorbei.
func _on_shot(d: Dictionary) -> void:
	if not active or not is_instance_valid(clerk) or not d.get("pos") is Vector3:
		return
	if clerk.global_position.distance_to(d["pos"]) > CrimeBalance.ROBBERY_SHOT_RANGE:
		return
	if String(d.get("by", "")) == "police":
		clerk.threat_mode = "duck"
		abort()
	elif is_instance_valid(act) and String(d.get("by", "")) == "player":
		act.warn_shot()


func reset() -> void:
	active = false
	shop = null
	clerk = null
	t = 0.0
	alarm_sent = false
	locks.clear()
	_grace = 0.0
	_aim_hold = 0.0
	_drop_act()
	_free_pile()
	if hud_ui != null:
		hud_ui.set_robbery(false)


static func now_hours() -> float:
	return float(GameState.day) * 24.0 + GameState.hour


func is_locked(shop_id: String) -> bool:
	return float(locks.get(shop_id, -1.0)) > now_hours()


func lock_hours_left(shop_id: String) -> float:
	return maxf(float(locks.get(shop_id, 0.0)) - now_hours(), 0.0)


## Der Laden, zu dem dieser Verkäufer gehört (Meta `shop`, das System `shops` oder die Gruppe `shops`), sonst null.
func shop_of(ped: Node) -> Node:
	if ped.has_meta("shop"):
		var m: Variant = ped.get_meta("shop")
		if typeof(m) == TYPE_OBJECT and is_instance_valid(m) and m is Node:
			return m as Node
		for n in get_tree().get_nodes_in_group("shops"):
			if String(m) == String(n.get("shop_id")):
				return n
	var sys: Variant = game.systems.get("shops") if game != null else null
	if sys != null and sys.has_method("current_shop"):
		var cur: Variant = sys.call("current_shop")
		if cur != null and cur.get("clerk") == ped:
			return cur as Node
	for n in get_tree().get_nodes_in_group("shops"):
		if n.get("clerk") == ped:
			return n
	return null


## Warum ein Überfall hier nicht geht, oder "" wenn er geht.
func why_not(shop_node: Node, ped: Node) -> String:
	if shop_node == null:
		return "noshop"
	var id := String(shop_node.get("shop_id"))
	var kind := String(shop_node.get("kind")).to_lower()
	if ped.is_in_group("dealer") or id in CrimeBalance.NOT_ROBBABLE_IDS:
		return "hein"
	if kind in CrimeBalance.NOT_ROBBABLE:
		return "kind"
	if shop_node.has_method("is_open") and not bool(shop_node.call("is_open")):
		return "closed"
	if is_locked(id):
		return "locked"
	return ""


## Kassenbestand dieses Ladens an diesem Tag: fest aus Laden und Tag gewürfelt (nicht aus dem globalen Zufall).
func loot_for(shop_id: String, kind: String) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%s|kasse|%d" % [shop_id, GameState.day])
	var range_v: Array = CrimeBalance.LOOT.get(kind.to_lower(), CrimeBalance.LOOT["default"])
	return roundf(lerpf(float(range_v[0]), float(range_v[1]), r.randf()))


## Beginnt den Überfall am Verkäufer `ped`. Gibt true zurück, wenn er läuft.
func begin(ped: Pedestrian) -> bool:
	if active or ped == null or ped.dead:
		return false
	var s := shop_of(ped)
	last_reason = why_not(s, ped)
	if last_reason == "" and shop_from_outside(s):
		last_reason = "outside"
	if last_reason != "":
		return false
	clerk = ped
	shop = s
	t = 0.0
	alarm_sent = false
	_grace = 0.0
	loot = loot_for(String(s.get("shop_id")), String(s.get("kind")))
	active = true
	_last_t = 0.0
	var cp: Variant = s.get("counter_pos")
	_counter = cp if cp is Vector3 else clerk.global_position
	clerk.threaten(_player_pos())
	_free_pile()
	_start_act()
	Events.send("robbery_started", {"shop": shop})
	Events.send("crime", {"kind": "robbery", "pos": _door(), "severity": 60})
	Sfx.play("alert", -8.0)
	GameState.toast.emit("Überfall: %s" % String(s.get("title")), "warn")
	return true


## Der Verkäufer geht an die Arbeit. Läden ohne Angaben zur Kasse (Prüfungen, fremde Systeme): Er hebt nur die Hände, das Geld liegt danach da.
func _start_act() -> void:
	act = null
	if clerk.state != Pedestrian.State.THREAT or clerk.skeleton == null:
		return
	if clerk.holdup != null:
		clerk.holdup.cancel()
	var spot: Dictionary = clerk.get_meta("till", {})
	var room := clerk.get_parent() as Node3D
	var grid: Variant = clerk.get_meta("grid") if clerk.has_meta("grid") else null
	act = TillAct.new()
	act.begin(clerk, spot, room, grid as ShopGrid if grid is ShopGrid else null, clampi(11 + int(loot / 75.0), 12, 24))
	if act.has_till:
		pile = act.pile
		pile_amount = 0.0
	act.placed.connect(func(n: int, total: int) -> void:
		pile_amount = roundf(loot * float(n) / float(total))
		_noise("note", act.pile.global_position))
	act.opened.connect(func() -> void:
		_noise("till", act.till.origin)
		GameState.toast.emit("Die Kasse ist offen: Hol dir das Geld vom Tresen.", "info"))
	act.knob.connect(_silent_alarm)
	_speak({"timid": "Bitte nicht schießen! Bitte!", "calm": "Okay, okay! Nimm alles, nur nicht schießen!", "stubborn": "Oh Gott … oh Gott …",
			"alarm": "Ja! Ja, ich mach schon!"}[act.temper])


func _speak(text: String) -> void:
	var feel: Variant = game.systems.get("feel") if game != null else null
	if feel != null and (feel as Object).has_method("say"):
		feel.call("say", "Verkäufer", text, clerk)


func _noise(what: String, at: Vector3) -> void:
	if audio != null:
		audio.robbery(what, at)


## Der Griff unter die Theke: Die Polizei weiß Bescheid, im Laden hört man nichts.
func _silent_alarm() -> void:
	if alarm_sent:
		return
	alarm_sent = true
	Events.send("alarm", {"pos": _door(), "shop": shop, "silent": true})


## `end`: der Überfall ist aus. Wer fertig ist, bleibt noch in seiner Angst stehen, bis `release_threat` kommt.
func _drop_act(end := false) -> void:
	if is_instance_valid(act):
		if not (end and act.done):
			act.cancel()
		if is_instance_valid(act.drawer):
			var did := act.drawer.get_instance_id()
			get_tree().create_timer(CrimeBalance.TILL_PILE_LIFETIME).timeout.connect(func() -> void:
				var q := instance_from_id(did) as Node
				if q != null:
					q.queue_free())
	act = null


func _door() -> Vector3:
	var d: Variant = shop.get("door_pos") if shop != null else null
	return d as Vector3 if d is Vector3 else _player_pos()


func _player_pos() -> Vector3:
	return game.player_pos() if game != null else Vector3.ZERO


func progress() -> float:
	if is_instance_valid(act) and act.has_till:      # der Balken zeigt, wie weit die Kasse geleert ist
		return 0.12 + 0.88 * act.progress() if act.now >= TillAct.Step.TILL else clampf(t * 0.04, 0.0, 0.12)
	return clampf(t / CrimeBalance.ROBBERY_TIME, 0.0, 1.0)


## Zielt der Spieler noch auf den Verkäufer? Waffe gezogen, Verkäufer lebt und steht in Reichweite, Blick im Winkel.
func _still_aiming() -> bool:
	if not _in_reach():
		return false
	var cam: Camera3D = game.player.camera
	var head := clerk.global_position + Vector3(0, 1.3, 0)
	var to := head - cam.global_position
	var ang := rad_to_deg((-cam.global_transform.basis.z).angle_to(to))
	# Der Verkäufer ist unterwegs und beugt sich über die Kasse: etwas mehr Spielraum
	return ang <= CrimeBalance.ROBBERY_AIM_ANGLE + CrimeBalance.ROBBERY_AIM_MOVING


## Waffe in der Hand und nah genug: dann lohnt es sich für den Verkäufer nicht, wegzulaufen, auch wenn der Spieler kurz wegsieht.
func _in_reach() -> bool:
	return armory.drawn() and is_instance_valid(clerk) and not clerk.dead \
			and (clerk.global_position + Vector3(0, 1.3, 0)).distance_to(game.player.camera.global_position) <= CrimeBalance.ROBBERY_RANGE


## Durch Tür oder Fenster gezielt (Auftrag 62): Ein Überfall beginnt erst drinnen.
func shop_from_outside(s: Node) -> bool:
	var sys: Variant = game.systems.get("shops") if game != null else null
	return sys != null and (sys as Object).has_method("has_house") and bool(sys.call("has_house", s)) and sys.call("current_shop") != s


func _left_shop() -> bool:
	var sys: Variant = game.systems.get("shops")
	if sys != null and sys.has_method("current_shop"):
		return sys.call("current_shop") != shop
	return false


## Jede Physik-Schritt: `aimed` ist der Passant, auf den gerade gezielt wird (oder null).
func tick(delta: float, aimed: Pedestrian) -> void:
	_pile_tick(delta)
	if not active:
		_tick_start(delta, aimed)
		return
	t += delta
	if GameState.down or _left_shop() or not is_instance_valid(clerk) or clerk.dead:
		abort()
		return
	var looking := _still_aiming()
	if looking:
		_grace = 0.0
	else:
		_grace += delta
		if _grace > (CrimeBalance.ROBBERY_LOOK_AWAY if _in_reach() else CrimeBalance.ROBBERY_GRACE):
			abort()
			return
	clerk.threaten(_player_pos())
	var real := is_instance_valid(act) and act.has_till
	if is_instance_valid(act):
		# Wer `t` bremst (Tresor mit Zeitschloss), bremst auch die Hände; wer wegsieht, lässt ihn zögern
		var rate := clampf((t - _last_t) / maxf(delta, 0.0001), 0.2, 1.5)
		act.set_rate(rate * (1.0 if looking or _grace < 0.25 else CrimeBalance.ROBBERY_HESITATE))
	_last_t = t
	if real and not act.on:                      # umgestoßen, getroffen, geflohen
		abort()
		return
	if not alarm_sent and t >= CrimeBalance.ROBBERY_ALARM_DELAY:
		_send_alarm()
	hud_ui.set_robbery(true, progress())
	if real:
		if act.done:
			finish()
	elif t >= CrimeBalance.ROBBERY_TIME:
		_spawn_pile(loot)
		Sfx.play("cash", -4.0)
		finish()


func _spawn_pile(amount: float) -> void:
	_free_pile()
	var box := BoxMesh.new()
	box.size = Vector3(0.34, 0.06, 0.16)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.52, 0.34)      # Geldscheine, neutrales Grün
	var m := ItemView.create("geldstapel", box, mat)      # Auftrag 58: Bündel und lose Scheine
	var root: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	root.add_child(m)
	m.global_position = _counter + Vector3(0, 0.03, 0)
	pile = m
	pile_amount = amount
	_pile_t = 0.0


func _free_pile() -> void:
	if pile != null and is_instance_valid(pile):
		pile.queue_free()
	pile = null
	pile_amount = 0.0
	_pile_t = 0.0
	_drop_fallen()


func _drop_fallen() -> void:
	for n: Variant in _fallen:
		if is_instance_valid(n):
			(n as Node).queue_free()
	_fallen = []


## Das Geld auf dem Tresen: verfällt nach einer Weile, steckt der Spieler es ein, sobald er nah genug steht.
func _pile_tick(delta: float) -> void:
	if pile == null or active:
		return
	if not is_instance_valid(pile):
		pile = null
		pile_amount = 0.0
		return
	if pile_amount <= 0.0:
		_free_pile()
		return
	_pile_t += delta
	if _pile_t > CrimeBalance.TILL_PILE_LIFETIME:
		_free_pile()
		return
	if game == null or pile.global_position.distance_to(_player_pos()) > CrimeBalance.TILL_PICK_RANGE:
		return
	var amount := pile_amount
	GameState.add_dirty(amount)
	Sfx.play("cash")
	GameState.toast.emit("Geld eingesteckt: %s" % ShopWare.euro(amount), "gain")
	_grab_pile()


## Die Bündel wandern in deine Hand, statt zu verschwinden.
func _grab_pile() -> void:
	var p := pile
	pile = null
	pile_amount = 0.0
	_pile_t = 0.0
	_drop_fallen()
	var hands: Variant = game.player.get("hands") if game.player != null else null
	if hands is Hands and (hands as Hands).is_inside_tree():
		(hands as Hands).take_thing(p)
	else:
		p.queue_free()


func _tick_start(delta: float, aimed: Pedestrian) -> void:
	if aimed == null or not aimed.is_in_group("clerks") or not armory.drawn():
		_aim_hold = 0.0
		_aim_clerk = null
		return
	if aimed != _aim_clerk:
		_aim_clerk = aimed
		_aim_hold = 0.0
	if aimed.global_position.distance_to(game.player.global_position) > CrimeBalance.ROBBERY_RANGE:
		return
	_aim_hold += delta
	if _aim_hold >= CrimeBalance.ROBBERY_AIM_HOLD:
		_aim_hold = 0.0
		begin(aimed)


func _send_alarm() -> void:
	alarm_sent = true
	var pos := _door()
	Events.send("alarm", {"pos": pos, "shop": shop})
	if audio != null:
		audio.alarm(pos + Vector3(0, 2.2, 0))
	GameState.toast.emit("Der Verkäufer hat Alarm ausgelöst!", "warn")


## Fertig: die Beute ist Schwarzgeld.
func finish() -> void:
	if not active:
		return
	var s := shop
	var id := String(s.get("shop_id"))
	# Die Beute liegt auf dem Tresen (`pile`) und wird eingesteckt, sobald der Spieler nah genug steht.
	locks[id] = now_hours() + CrimeBalance.LOCKOUT_HOURS
	_end()
	Events.send("robbery_finished", {"shop": s, "loot": loot, "success": true})


## Abbruch: nur ein Teil der Beute (oder nichts), der Laden ist trotzdem eine Weile gesperrt.
func abort() -> void:
	if not active:
		return
	var s := shop
	var id := String(s.get("shop_id"))
	# Vor dem Öffnen der Kasse gibt es kein Geld; liegt es schon auf dem Tresen, bleibt es dort liegen.
	if is_instance_valid(clerk) and clerk.dead:
		_leave_money()
	var on_counter := pile != null and is_instance_valid(pile) and pile_amount > 0.0
	locks[id] = now_hours() + CrimeBalance.LOCKOUT_ABORT_HOURS
	_end()
	Events.send("robbery_finished", {"shop": s, "loot": 0.0, "success": false})
	GameState.toast.emit("Überfall abgebrochen, das Geld liegt noch auf dem Tresen." if on_counter else "Überfall abgebrochen.", "warn")


## Der Verkäufer stirbt mitten im Überfall (Auftrag 67): Das Geld ist trotzdem da, in der offenen Lade oder dort, wo es ihm aus den Händen fiel.
func _leave_money() -> void:
	if not is_instance_valid(act) or not act.has_till or pile == null or not is_instance_valid(pile):
		if not is_instance_valid(pile):
			_spawn_pile(loot)                          # er kam gar nicht erst dazu (taumelte, lag schon): Das Geld liegt trotzdem da
		return
	act.cancel()
	_fallen = act.fallen
	if is_instance_valid(act.drawer) and act.drawer.open_t < 0.0:
		act.drawer.open()
		_noise("till", act.till.origin)
	pile_amount = loot


func _end() -> void:
	active = false
	_drop_act(true)
	_pile_t = 0.0
	hud_ui.set_robbery(false)
	var c := clerk
	clerk = null
	shop = null
	if is_instance_valid(c):
		var cid := c.get_instance_id()        # über die Kennung: Wer den Laden bis dahin verlässt, räumt die Kassenkraft weg
		get_tree().create_timer(CrimeBalance.CLERK_RELEASE).timeout.connect(func() -> void:
			var q := instance_from_id(cid) as Pedestrian
			if q != null and not q.dead:
				q.release_threat())


func save() -> Dictionary:
	return {"locks": locks.duplicate()}


func load_data(d: Dictionary) -> void:
	locks.clear()
	var l: Dictionary = d.get("locks", {})
	for k in l:
		locks[String(k)] = float(l[k])
