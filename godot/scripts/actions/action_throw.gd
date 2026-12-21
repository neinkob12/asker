class_name ActionThrow
extends Node
## Gegenstände aufheben und werfen (Auftrag 55, `actions`). Flaschen, Dosen, Steine und Ziegel (`Throwable`, Gruppe `throwables`)
## liegen vereinzelt vor Kneipen, Kiosken und Spätis (deterministisch aus `THROW_LOT_SEED`, höchstens `THROW_LOT_MAX`). E hebt auf,
## das Ding sitzt dann in der rechten Hand; die linke Maustaste halten holt aus (Balken), loslassen wirft (Bogen, Wurfkraft nach
## Haltedauer). G legt es wieder hin. Mit gezogener Waffe ist das Ding weggesteckt und die Maustaste schießt.
## Treffer machen Schaden an Figuren und Beulen an Autos, Glas zersplittert (`Throwable`). Ereignisse: `throw_picked {kind}`,
## `thrown {kind, speed}`, `throwable_hit`, `throwable_shattered`.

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
var _held_node: MeshInstance3D = null
var _held_kind := ""
var _spin := 1


func setup(owner_sys: ActionsSystem) -> void:
	sys = owner_sys
	container = Node3D.new()
	container.name = "Wurfdinge"
	sys.game.add_child(container)


func reset() -> void:
	carried.clear()
	charging = false
	charge_t = 0.0
	_refresh_held()
	for n in sys.get_tree().get_nodes_in_group("throwables"):
		n.queue_free()
	lots_spawned = 0


func has_item() -> bool:
	return not carried.is_empty()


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
	var best_d := ActionsBalance.THROW_PICK_RANGE
	for n in sys.get_tree().get_nodes_in_group("throwables"):
		var t := n as Throwable
		if t == null or t.broken or t.is_queued_for_deletion() or (t.thrown and t.linear_velocity.length() > 2.0):
			continue
		var to := t.global_position + Vector3(0, 0.1, 0) - cam.global_position
		var d := to.length()
		if d < best_d and (d < 0.9 or fwd.dot(to.normalized()) > 0.45):
			best_d = d
			best = t
	return best


func hint() -> String:
	var t := nearest_pickup()
	if t == null:
		return ""
	return "E  %s aufheben" % kind_name(t.kind)


static func kind_name(kind: String) -> String:
	match kind:
		"bottle":
			return "Flasche"
		"stone":
			return "Stein"
		"can":
			return "Dose"
		"brick":
			return "Ziegel"
	return "Ding"


func on_interact() -> bool:
	var t := nearest_pickup()
	if t == null:
		return false
	pick_up(t)
	return true


func pick_up(t: Throwable) -> void:
	carried.append(t.kind)
	picked_total += 1
	Sfx.play("cloth", -6.0)
	Events.send("throw_picked", {"kind": t.kind})
	t.queue_free()
	_refresh_held()


## G: das Ding in der Hand vor die Füße legen.
func drop_held() -> bool:
	if carried.is_empty():
		return false
	var kind := String(carried.pop_back())
	var cam: Camera3D = sys.player.camera
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	spawn(kind, sys.player.global_position + fwd.normalized() * 0.6 + Vector3(0, 0.6, 0), Vector3.ZERO)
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
func release() -> Throwable:
	if not charging:
		return null
	charging = false
	sys.hud_ui.set_bar(false)
	if not has_item() or not usable():
		return null
	return throw_now(charge_t)


## Wirft das Ding in der Hand nach `held` Sekunden Ausholen (Prüfskripte rufen das direkt).
func throw_now(held: float) -> Throwable:
	if carried.is_empty():
		return null
	var kind := String(carried.pop_back())
	var cam: Camera3D = sys.player.camera
	var basis := cam.global_transform.basis
	var fwd := -basis.z
	var speed := ActionRules.throw_speed(held)
	var origin := cam.global_position + fwd * 0.4 + basis.x * 0.16 - basis.y * 0.1
	if not sys.los(cam.global_position, origin):
		origin = cam.global_position + fwd * 0.12
	var vel := fwd * speed + Vector3.UP * speed * ActionsBalance.THROW_ARC + Vector3(sys.player.velocity.x, 0.0, sys.player.velocity.z) * 0.6
	var t := spawn(kind, origin, vel)
	if t != null:
		_spin += 1
		t.launch(vel, sys.player.global_position, _spin * 7919)
		last_thrown = t
	thrown_total += 1
	cooldown = ActionsBalance.THROW_COOLDOWN
	sys.player.hands.punch(1, "throw")                # Auftrag 56: Wurfbewegung statt Faustschlag
	Sfx.play("whoosh", -4.0)
	Events.send("thrown", {"kind": kind, "speed": speed})
	_refresh_held()
	return t


## Legt ein Ding in die Welt (mit Deckel: ist die Welt voll, verschwindet das älteste).
func spawn(kind: String, pos: Vector3, vel: Vector3, variant := -1) -> Throwable:
	if variant < 0:
		variant = int(ActionRules.keyed(int(pos.x * 100.0) ^ int(pos.z * 100.0), "variant") * 3.0)
	var list := sys.get_tree().get_nodes_in_group("throwables")
	if list.size() >= ActionsBalance.THROW_MAX_ITEMS:
		var oldest: Throwable = null
		for n in list:
			var q := n as Throwable
			if q != null and not q.is_queued_for_deletion() and (oldest == null or q.age > oldest.age):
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
	_show_held(has_item() and usable())
	if charging:
		if not has_item() or not usable():
			charging = false
			sys.hud_ui.set_bar(false)
		else:
			charge_t = minf(charge_t + delta, ActionsBalance.THROW_CHARGE)
			sys.hud_ui.set_bar(true, "Wurf: %s" % kind_name(held_kind()), charge_t / ActionsBalance.THROW_CHARGE, "Loslassen wirft · G weglegen", Glass.ACCENT)
	if has_item():
		var n := carried.size()
		sys.hud_ui.set_held("%s%s · Linke Maustaste halten und loslassen wirft · G legt es hin" % [kind_name(held_kind()), (" ×%d" % n) if n > 1 else ""])
	else:
		sys.hud_ui.set_held("")


func _refresh_held() -> void:
	var kind := held_kind()
	if kind == _held_kind and (_held_node != null or kind == ""):
		return
	_held_kind = kind
	if _held_node != null and is_instance_valid(_held_node):
		_held_node.queue_free()
	_held_node = null
	var hands: Node = sys.player.hands
	var arms: Array = hands.get("arms") if hands.get("arms") != null else []
	if kind == "" or arms.size() < 2:
		return
	_held_node = MeshInstance3D.new()
	_held_node.name = "WurfdingInHand"
	_held_node.mesh = Throwable.mesh_for(kind, 0)
	_held_node.position = Vector3(0.0, -0.075, -0.1)
	_held_node.rotation = Vector3(0.0, 0.0, 0.0)
	_held_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(arms[1] as Node3D).add_child(_held_node)
	_held_node.visible = false


func _show_held(on: bool) -> void:
	if _held_node != null and is_instance_valid(_held_node):
		_held_node.visible = on


# ---------------------------------------------------------------------------------------------------- Verteilung

## Legt wenige Flaschen und Dosen vor passende Türen (Kneipe, Kiosk, Späti …). Deterministisch; ohne das System `shops` bleibt es leer.
func spawn_lots() -> int:
	var shops: Variant = sys.game.systems.get("shops") if sys.game.get("systems") != null else null
	if shops == null or not shops.has_method("all_shops"):
		return 0
	var made := 0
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
