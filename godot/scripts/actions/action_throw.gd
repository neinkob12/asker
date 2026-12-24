class_name ActionThrow
extends Node
## Gegenstände aufheben und werfen (Auftrag 55, `actions`). Flaschen, Dosen, Steine und Ziegel (`Throwable`, Gruppe `throwables`)
## liegen vereinzelt vor Kneipen, Kiosken und Spätis (deterministisch aus `THROW_LOT_SEED`, höchstens `THROW_LOT_MAX`). E hebt auf,
## das Ding sitzt dann in der rechten Hand; die linke Maustaste halten holt aus (Balken), loslassen wirft (Bogen, Wurfkraft nach
## Haltedauer). G legt es wieder hin. Mit gezogener Waffe ist das Ding weggesteckt und die Maustaste schießt.
## Treffer machen Schaden an Figuren und Beulen an Autos, Glas zersplittert (`Throwable`). Ereignisse: `throw_picked {kind}`,
## `thrown {kind, speed, mass}`, `throwable_hit`, `throwable_shattered`.
## Auftrag 56: Das Ding liegt mit richtigem Griff in der Hand (`Hands.start_carry`, Daten `CarryBalance.HELD`), beim Ausholen deuten Punkte die
## Flugbahn an (`ThrowArc`), und alles Größere (Kästen, Stühle, Tonnen …) hebt `ActionCarry` (`carry`) auf; es hat Vorrang vor dem Stapel.
## Fundstücke (`FoundWeapon`): Latten, eine Brechstange und ein Schlagring liegen herum, E nimmt sie; R schlägt eine Flasche ab.

var sys: ActionsSystem
var carried: Array = []           # Arten (Strings), das letzte ist in der Hand
var container: Node3D
var charging := false
var charge_t := 0.0
var cooldown := 0.0
var thrown_total := 0
var picked_total := 0
var lots_spawned := 0
var last_thrown: Throwable = null
var carry: ActionCarry
var arc: ThrowArc
var found_taken: Array = []       # Fundstücke, die schon jemand mitgenommen hat (Spielstand)
var _spin := 1
var _pending := -1.0              # Auftrag 59: Wurf läuft, das Ding fliegt erst im Bild des Loslassens (Wert = Haltedauer, −1 = keiner)
var _from_hand := false
var _looks := {}                  # Art → Aussehen (`variant`) der Dinge im Stapel, das letzte ist oben


func setup(owner_sys: ActionsSystem) -> void:
	sys = owner_sys
	container = Node3D.new()
	container.name = "Wurfdinge"
	sys.game.add_child(container)
	carry = ActionCarry.new()
	carry.name = "Tragen"
	add_child(carry)
	carry.setup(sys)
	arc = ThrowArc.new()
	arc.name = "Flugbahn"
	container.add_child(arc)
	sys.player.hands.strike_contact.connect(_on_strike_contact)


func reset() -> void:
	carry.drop_all()
	carried.clear()
	_looks.clear()
	found_taken.clear()
	stop_charge()
	_refresh_held()
	for n in sys.get_tree().get_nodes_in_group("found_weapons"):
		if not n.is_in_group("thrown_knives"):       # geworfene Messer räumt `KnifeWork` auf (Auftrag 66)
			n.queue_free()
	for n in sys.get_tree().get_nodes_in_group("throwables"):
		n.queue_free()
	lots_spawned = 0


func has_item() -> bool:
	return not carried.is_empty() or carry.holding()


func held_kind() -> String:
	return String(carried[carried.size() - 1]) if not carried.is_empty() else ""


func world_count() -> int:
	return sys.get_tree().get_nodes_in_group("throwables").size()


## Darf das Ding gerade benutzt werden (kein Waffe in der Hand, Hände frei)?
func usable() -> bool:
	var p: Player = sys.player
	return ActionsBalance.THROW_ENABLED and p.active and not p.weapon_drawn and not p.melee_drawn and p.can_act() and not p.hands.is_busy()


# ---------------------------------------------------------------------------------------------------- Aufheben

## Das nächste Wurfding vor dem Spieler in Reichweite (nicht in der Luft), sonst null.
func nearest_pickup() -> Throwable:
	if not ActionsBalance.THROW_ENABLED or not usable():
		return null
	var cam: Camera3D = sys.player.camera
	var fwd := -cam.global_transform.basis.z
	var best: Throwable = null
	var best_score := INF
	for n in sys.get_tree().get_nodes_in_group("throwables"):
		var t := n as Throwable
		if t == null or t.broken or t.is_queued_for_deletion() or (t.thrown and t.linear_velocity.length() > 2.0):
			continue
		var to := t.global_position + Vector3(0, 0.1, 0) - cam.global_position
		var d := to.length()
		if d < ActionsBalance.THROW_PICK_RANGE and (d < 0.9 or fwd.dot(to.normalized()) > 0.45) and _score(to, fwd) < best_score:
			best_score = _score(to, fwd)
			best = t
	return best


## Je kleiner, desto eher ist es gemeint: vor allem nah an der Blicklinie (Abstand davon in m), dann nah am Auge.
static func _score(to: Vector3, fwd: Vector3) -> float:
	var along := maxf(fwd.dot(to), 0.0)
	return (to - fwd * along).length() * 1.5 + to.length() * 0.35


## Was E gerade nimmt: das Wurfding oder Fundstück, das am ehesten gemeint ist. null = nichts davon, dann ist `carry` dran. Auftrag 56: Vorher
## ging jedes Wurfding in der Nähe vor, eine Flasche am Rand verdeckte die Latte oder den Stuhl, auf die man schaut.
func aimed() -> Node3D:
	var t := nearest_pickup()
	var f := nearest_found()
	if t == null and f == null:
		return null
	var cam: Camera3D = sys.player.camera
	var fwd := -cam.global_transform.basis.z
	var to_t := t.global_position + Vector3(0, 0.1, 0) - cam.global_position if t != null else Vector3.INF
	var to_f := f.global_position - cam.global_position if f != null else Vector3.INF
	var best: Node3D = f
	var to := to_f
	if f == null or (t != null and _score(to_t, fwd) <= _score(to_f, fwd)):
		best = t
		to = to_t
	if fwd.dot(to.normalized()) < 0.96 and sys.player.focus == "" and carry.looked_at() != null:
		return null                              # der Blick liegt genau auf etwas Großem
	return best


func hint() -> String:
	var n := aimed()
	if n is Throwable:
		return "E  %s aufheben" % kind_name((n as Throwable).kind)
	if n is FoundWeapon:
		return "E  %s nehmen" % String(WeaponDefs.get_def((n as FoundWeapon).weapon)["name"])
	if not usable() or sys.player.focus != "":
		return ""
	var big := carry.hint()
	if big != "":
		return big
	var near: Variant = _loose_reach()
	if near != null:
		return String(near[1])
	var sheet: Variant = paper_aimed()
	if sheet != null:
		return "E  %s %s" % [String(sheet.data["name"]), "einstecken" if int(sheet.value) > 0 else "aufheben"]
	return ""


static func kind_name(kind: String) -> String:
	return ThrowList.name_of(kind)


## Etwas zum Anfassen ohne eigenen Körper (Plakat an der Wand, Geldregen): Knoten der Gruppe `loose_reach` mit `reach_hint(eye, dir) -> String`
## und `reach() -> bool`. Gibt [Knoten, Hinweis] zurück oder null.
func _loose_reach() -> Variant:
	var cam: Camera3D = sys.player.camera
	for n in sys.get_tree().get_nodes_in_group("loose_reach"):
		var text := String(n.call("reach_hint", cam.global_position, -cam.global_transform.basis.z))
		if text != "":
			return [n, text]
	return null


## Der Bogen Papier genau im Blick (System `loses`), sonst null.
func paper_aimed() -> Variant:
	var papers := sys.get_tree().get_first_node_in_group("loose_papers")
	if papers == null or not usable():
		return null
	var cam: Camera3D = sys.player.camera
	return papers.call("looked_at", cam.global_position, -cam.global_transform.basis.z)


## E auf ein Blatt: Ein Geldschein geht in die Tasche, alles andere wird in der Hand zum Knäuel (R faltet daraus einen Flieger).
func take_paper(sheet: Variant) -> bool:
	var papers := sys.get_tree().get_first_node_in_group("loose_papers")
	var value := int(sheet.value)
	Events.send("paper_taken", {"kind": sheet.kind, "value": value, "pos": sheet.pos, "tag": sheet.tag})
	papers.call("remove", sheet)
	if sys.player.hands.carry_key == "":                # die Hand greift wirklich danach
		var seen := LosesModels.sheet(sheet.kind, sheet.cell)
		sys.add_child(seen)
		seen.global_transform = Transform3D((sheet.basis as Basis).orthonormalized(), sheet.pos)
		sys.player.hands.take_thing(seen)
	if value > 0:
		GameState.add_dirty(value)
		Sfx.play("cloth", -6.0)
		return true
	carried.append("paper")
	_look_stack("paper").append(0)
	picked_total += 1
	if LosesAudio.current != null:
		LosesAudio.current.play_at("crumple", sys.player.camera.global_position)
	_refresh_held()
	return true


## R mit dem Knäuel in der Hand: glatt streichen und falten.
func fold_paper() -> bool:
	if held_kind() != "paper" or carry.holding() or not usable():
		return false
	stop_charge()
	carried[carried.size() - 1] = "plane"
	if LosesAudio.current != null:
		LosesAudio.current.play_at("paper_big", sys.player.camera.global_position)
	_refresh_held()
	return true


func _look_stack(kind: String) -> Array:
	if not _looks.has(kind):
		_looks[kind] = []
	return _looks[kind]


func _look_of(kind: String) -> int:
	var list := _look_stack(kind)
	return int(list.back()) if not list.is_empty() else 0


func on_interact() -> bool:
	var n := aimed()
	if n is FoundWeapon:
		return take_found(n as FoundWeapon)
	if n == null:
		if carry.on_interact():
			return true
		if sys.player.focus != "" or not usable():
			return false
		var near: Variant = _loose_reach()
		if near != null:
			return bool((near[0] as Node).call("reach"))
		var sheet: Variant = paper_aimed()
		return sheet != null and take_paper(sheet)
	pick_up(n as Throwable)
	return true


func pick_up(t: Throwable) -> void:
	carried.append(t.kind)
	_look_stack(t.kind).append(t.variant)
	picked_total += 1
	Sfx.play("cloth", -6.0)
	Events.send("throw_picked", {"kind": t.kind})
	t.queue_free()
	_refresh_held()


## G: das Ding in der Hand vor die Füße legen.
func drop_held() -> bool:
	stop_charge()
	if carry.holding():
		carry.put_down()
		return true
	if carried.is_empty():
		return false
	var kind := String(carried.pop_back())
	var look: Variant = _look_stack(kind).pop_back()
	var cam: Camera3D = sys.player.camera
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	spawn(kind, sys.player.global_position + fwd.normalized() * 0.6 + Vector3(0, 0.35, 0), Vector3.ZERO, int(look) if look != null else -1)
	_refresh_held()
	return true


# ---------------------------------------------------------------------------------------------------- Werfen

## Linke Maustaste gedrückt: ausholen.
func begin_charge() -> bool:
	if charging or cooldown > 0.0 or not has_item() or not usable():
		return false
	charging = true
	charge_t = 0.0
	return true


## Linke Maustaste losgelassen: werfen. Gibt das geworfene Ding zurück (oder null).
func release() -> RigidBody3D:
	if not charging:
		return null
	var held := charge_t
	stop_charge()
	if not has_item() or not usable():
		return null
	if carry.holding():
		var rb := carry.throw_now(held)
		if rb != null:
			thrown_total += 1
			cooldown = ActionsBalance.THROW_COOLDOWN
		return rb
	if sys.player.hands.motion != null and sys.player.hands.punch(1, "throw") > 0.0:
		_pending = held                       # Die Hand schnellt sofort los, das Ding verlässt sie 0,14 s später
		cooldown = ActionsBalance.THROW_COOLDOWN
		Sfx.play("whoosh", -4.0)
		return null
	charge_t = held
	return throw_now(charge_t)


## Bild des Loslassens: Jetzt verlässt das Ding die Hand, von dort aus, wo es gerade zu sehen ist.
func _on_strike_contact(kind: String, _side: int, _power: float) -> void:
	if kind != "throw" or _pending < 0.0:
		return
	var held := _pending
	_pending = -1.0
	_from_hand = true
	throw_now(held)
	_from_hand = false


## Wirft das Ding in der Hand nach `held` Sekunden Ausholen (Prüfskripte rufen das direkt).
func throw_now(held: float) -> Throwable:
	if carried.is_empty():
		return null
	var kind := String(carried.pop_back())
	var look: Variant = _look_stack(kind).pop_back()
	var cam: Camera3D = sys.player.camera
	var basis := cam.global_transform.basis
	var fwd := -basis.z
	var speed := ActionRules.throw_speed(held) * _light_factor(kind)
	var origin := cam.global_position + fwd * 0.4 + basis.x * 0.16 - basis.y * 0.1
	if not sys.los(cam.global_position, origin):
		origin = cam.global_position + fwd * 0.12
	var node: Node3D = sys.player.hands.carry_node
	var seen := _from_hand and node != null and is_instance_valid(node) and node.is_inside_tree() and sys.los(cam.global_position, node.global_position)
	if seen:
		origin = node.global_position
	var vel := fwd * speed + Vector3.UP * speed * ActionsBalance.THROW_ARC + Vector3(sys.player.velocity.x, 0.0, sys.player.velocity.z) * 0.6
	var cabin := Shot.cabin_at(sys.get_tree(), origin)
	if cabin != null:
		vel += cabin.frame_at(4.0, cabin.phys).basis * Vector3(0.0, 0.0, -cabin.speed)      # der Wagen nimmt das Ding mit
	var t := spawn(kind, origin, vel, int(look) if look != null else -1)
	if t != null:
		if seen:
			t.global_basis = node.global_basis.orthonormalized()
		_spin += 1
		t.launch(vel, sys.player.global_position, _spin * 7919)
		last_thrown = t
	thrown_total += 1
	cooldown = ActionsBalance.THROW_COOLDOWN
	if not _from_hand:
		sys.player.hands.punch(1, "throw")                # Auftrag 56: Wurfbewegung statt Faustschlag
		Sfx.play("whoosh", -4.0)
	Events.send("thrown", {"kind": kind, "speed": speed, "mass": float(ThrowList.item(kind)["mass"]), "body": t})
	_refresh_held()
	return t


## Papier und leere Becher fliegen nicht weit, die Luft bremst sie.
static func _light_factor(kind: String) -> float:
	return clampf(0.42 + float(ThrowList.item(kind)["mass"]) * 9.0, 0.42, 1.0)


## Legt ein Ding in die Welt (mit Deckel: ist die Welt voll, verschwindet das älteste).
func spawn(kind: String, pos: Vector3, vel: Vector3, variant := -1) -> Throwable:
	if variant < 0:
		variant = int(ActionRules.keyed(int(pos.x * 100.0) ^ int(pos.z * 100.0), "variant") * 3.0)
	var list := sys.get_tree().get_nodes_in_group("throwables")
	if list.size() >= ActionsBalance.THROW_MAX_ITEMS:
		var oldest: Throwable = null
		for n in list:
			var q := n as Throwable
			if q != null and not q.stays and not q.is_queued_for_deletion() and (oldest == null or q.age > oldest.age):
				oldest = q
		if oldest != null:
			oldest.queue_free()
	var t := Throwable.create(kind, variant)
	container.add_child(t)
	t.add_collision_exception_with(sys.player)       # der Spieler stolpert nicht über Flaschen (er schiebt nur `physprops` weg, Stufen nimmt er bei Körpern nicht)
	t.global_position = pos
	t.linear_velocity = vel
	return t


# ---------------------------------------------------------------------------------------------------- Takt

func tick(delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	carry.tick(delta)
	var hands: Hands = sys.player.hands
	if _pending >= 0.0 and hands.punch_t < 0.0:
		_pending = -1.0                       # unterbrochen (Waffe gezogen, Handy): Das Ding bleibt in der Tasche
	if not carry.holding() and carry.step == ActionCarry.Step.NONE:
		_refresh_held()
		if hands.motion == null:
			hands.carry_grab = move_toward(hands.carry_grab, 1.0, delta / 0.18)
		elif hands.punch_t < 0.0:
			hands.carry_grab = move_toward(hands.carry_grab, 1.0, delta / 0.4)
	if charging:
		if not has_item() or not usable():
			stop_charge()
		else:
			var full := charge_full()
			charge_t = minf(charge_t + delta, full)
			var big := carry.holding()
			var tip := big and carry.weight_class == "heavy"
			var label := CarryBalance.name_of(carry.kind) if big else kind_name(held_kind())
			sys.hud_ui.set_bar(true, "%s: %s" % ["Umstoßen" if tip else "Wurf", label], charge_t / full, "Loslassen %s · G ablegen" % ("stößt um" if tip else "wirft"), Glass.ACCENT)
			hands.carry_charge = clampf(charge_t / full, 0.0, 1.0) * (0.4 if tip else 1.0)
			if not tip:
				_show_arc()
	if carry.holding():
		var label2 := CarryBalance.name_of(carry.kind)
		if carry.weight_class == "heavy":
			sys.hud_ui.set_held("%s, %d kg · Linke Maustaste: umstoßen · G: loslassen" % [label2, roundi(carry.mass)])
		else:
			sys.hud_ui.set_held("%s · Linke Maustaste: werfen%s · G: abstellen" % [label2, " · Rechte: Deckung" if carry.two else ""])
	elif has_item():
		var n := carried.size()
		sys.hud_ui.set_held("%s%s · Linke Maustaste: werfen · G: ablegen%s" % [kind_name(held_kind()), (" ×%d" % n) if n > 1 else "", " · R: abschlagen" if held_kind() == "bottle" and can_break() else (" · R: Flieger falten" if held_kind() == "paper" else "")])
	else:
		sys.hud_ui.set_held("")


func charge_full() -> float:
	return CarryBalance.charge_time(carry.mass) if carry.holding() else ActionsBalance.THROW_CHARGE


func stop_charge() -> void:
	charging = false
	charge_t = 0.0
	arc.hide_path()
	if sys.player.hands != null:
		sys.player.hands.carry_charge = 0.0
	if sys.hud_ui != null:
		sys.hud_ui.set_bar(false)


## Punkte der Flugbahn, wie das Ding jetzt flöge.
func _show_arc() -> void:
	var from: Vector3
	var vel: Vector3
	var skip: Array[RID] = [sys.player.get_rid()]
	if carry.holding():
		from = carry.launch_origin()
		vel = carry.launch_velocity(charge_t)
		skip.append(carry.body.get_rid())
	else:
		var basis: Basis = sys.player.camera.global_transform.basis
		var speed := ActionRules.throw_speed(charge_t) * _light_factor(held_kind())
		from = sys.player.camera.global_position - basis.z * 0.4 + basis.x * 0.16 - basis.y * 0.1
		vel = -basis.z * speed + Vector3.UP * speed * ActionsBalance.THROW_ARC + Vector3(sys.player.velocity.x, 0.0, sys.player.velocity.z) * 0.6
	arc.show_path(from, vel, sys.game.get_world_3d().direct_space_state, skip)


## Gleicht das Ding in der rechten Hand mit dem Stapel ab (das große Ding in `carry` hat Vorrang).
func _refresh_held() -> void:
	var hands: Hands = sys.player.hands
	if hands == null or carry.step != ActionCarry.Step.NONE:
		return
	var kind := held_kind()
	if hands.carry_key == kind:
		return
	if kind == "":
		hands.stop_carry()
		return
	var node := Node3D.new()
	node.name = "Wurfding"
	node.add_child(Throwable.view_of(kind, _look_of(kind)))
	hands.carry_mass = float(ThrowList.item(kind)["mass"])
	if not hands.start_carry(kind, node, CarryBalance.raw_shapes(ThrowList.grip_shapes(kind)), {"r": ThrowList.grip(kind)}, ThrowList.held(kind)):
		node.free()                             # Übergabe oder Handy läuft: gleich noch einmal


# ---------------------------------------------------------------------------------------------------- Fundstücke

func nearest_found() -> FoundWeapon:
	if not usable() or sys._armory() == null:
		return null
	var cam: Camera3D = sys.player.camera
	var fwd := -cam.global_transform.basis.z
	var best: FoundWeapon = null
	var best_score := INF
	for n in sys.get_tree().get_nodes_in_group("found_weapons"):
		var f := n as FoundWeapon
		if f == null or f.is_queued_for_deletion():
			continue
		var to := f.global_position - cam.global_position
		var d := to.length()
		if d < ActionsBalance.THROW_PICK_RANGE and (d < 0.9 or fwd.dot(to.normalized()) > 0.45) and _score(to, fwd) < best_score:
			best_score = _score(to, fwd)
			best = f
	return best


func take_found(f: FoundWeapon) -> bool:
	carry.drop_all()
	stop_charge()
	var d := {"weapon": f.weapon, "draw": true}
	Events.send("weapon_found", d)
	if not bool(d.get("taken", false)):
		return false
	Sfx.play("cloth", -5.0)
	if f.spot != "":
		found_taken.append(f.spot)            # ein geworfenes Messer (Auftrag 66) hat keine Fundstelle
	if f.has_method("pull_out"):
		f.call("pull_out")
	f.queue_free()
	return true


## Kann die Flasche in der Hand jetzt abgeschlagen werden?
func can_break() -> bool:
	return held_kind() == "bottle" and not carry.holding() and usable() and sys._armory() != null


## R: Die Flasche am Boden abschlagen; der Hals bleibt als Waffe in der Hand.
func break_bottle() -> bool:
	if not can_break():
		return false
	stop_charge()
	carried.pop_back()
	_refresh_held()
	var cam: Camera3D = sys.player.camera
	var at := cam.global_position - cam.global_transform.basis.z * 0.5 - cam.global_transform.basis.y * 0.3
	Throwable.burst(container, at)
	Sfx.play("hit", -7.0)
	Events.send("throwable_shattered", {"pos": at, "kind": "bottle"})
	Events.send("weapon_found", {"weapon": WeaponDefs.BROKEN_BOTTLE, "draw": true})
	return true


# ---------------------------------------------------------------------------------------------------- Verteilung

## Legt wenige Flaschen und Dosen vor passende Türen (Kneipe, Kiosk, Späti …). Deterministisch; ohne das System `shops` bleibt es leer.
func spawn_lots() -> int:
	var shops: Variant = sys.game.systems.get("shops") if sys.game.get("systems") != null else null
	if shops == null or not shops.has_method("all_shops"):
		return 0
	var made := 0
	_spawn_found(shops.call("all_shops"))
	for s in shops.call("all_shops"):
		if lots_spawned >= ActionsBalance.THROW_LOT_MAX:
			break
		var kind := String(s.get("kind")).to_lower()
		if not ActionsBalance.THROW_LOT_KINDS.has(kind):
			continue
		var door: Variant = s.get("door_pos")
		if not (door is Vector3):
			continue
		var key := hash(String(s.get("shop_id")))
		for i in ActionsBalance.THROW_LOT_PER_SHOP:
			if lots_spawned >= ActionsBalance.THROW_LOT_MAX:
				break
			var ang := ActionRules.keyed(key, "lot_ang", i) * TAU
			var off := Vector3(cos(ang), 0.0, sin(ang)) * (1.0 + ActionRules.keyed(key, "lot_r", i) * 1.4)
			var p := (door as Vector3) + off
			var space: PhysicsDirectSpaceState3D = sys.game.get_world_3d().direct_space_state
			var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 2.5, 0), p + Vector3(0, -3.0, 0), 1)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				continue
			var item := "bottle" if ActionRules.keyed(key, "lot_kind", i) < 0.72 else "can"
			spawn(item, (hit["position"] as Vector3) + Vector3(0, 0.03, 0), Vector3.ZERO, i)
			lots_spawned += 1
			made += 1
	return made


## Fundstücke an festen Stellen: neben Ladentüren, fest aus dem Schlüssel des Ladens (`CarryBalance.FOUND`).
func _spawn_found(list: Array) -> void:
	if sys._armory() == null:
		return
	var order: Array = []
	for s in list:
		if s.get("door_pos") is Vector3:
			order.append([ActionRules.keyed(hash(String(s.get("shop_id"))), "found"), s])
	order.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var i := 0
	for weapon in CarryBalance.FOUND:
		if i >= order.size():
			return
		var s: Variant = (order[i] as Array)[1]
		i += 1
		var spot := String(s.get("shop_id"))
		if found_taken.has(spot):
			continue
		var key := hash(spot)
		var door: Vector3 = s.get("door_pos")
		for step in 8:                                # die erste freie Stelle rund um die Tür
			var ang := (ActionRules.keyed(key, "found_ang") + step / 8.0) * TAU
			var p := door + Vector3(cos(ang), 0.0, sin(ang)) * 1.5
			if not sys.los(door + Vector3(0, 1.0, 0), p + Vector3(0, 1.0, 0)):
				continue
			var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.5, 0), p + Vector3(0, -2.0, 0), 1)
			var hit: Dictionary = sys.game.get_world_3d().direct_space_state.intersect_ray(q)
			if hit.is_empty():
				continue
			put_found(String(weapon), hit["position"], ang * 3.0, spot)
			break


func put_found(weapon: String, pos: Vector3, yaw: float, spot := "") -> FoundWeapon:
	var f := FoundWeapon.create(weapon, spot)
	container.add_child(f)
	f.global_position = pos + Vector3(0, 0.03, 0)
	f.rotation.y = yaw
	return f
