class_name FireHarm
extends Node
## Was Feuer und Explosionen Menschen und Dingen antun (Auftrag 66, docs/autobrand.md): Schaden nach Abstand für Spieler und Passanten,
## brennende Kleidung, Abstand halten, Löschen über `fire_douse`, und was die Druckwelle bei anderen Systemen auslöst (geparkte Autos
## daneben, Räder, Straßendinge). Kind des Systems `carfire`; kennt Feuer nur über die Gruppe `fires`.

const B := preload("res://scripts/carfire/fire_balance.gd")

var game: Node
var burning: Array[BurningPerson] = []
var stats := {"people": 0, "player": 0, "doused": 0, "backed": 0}
var player_burn := 0.0                   # > 0: die Kleidung des Spielers brennt noch so lange
var player_dps := 0.0                    # Hitze am Spieler gerade (Anzeige, Prüfung)
var _touch := 0.0
var _heat_ids := {}                      # Instanz-ID -> Sekunden in den Flammen
var _sooty := {}                         # Instanz-ID -> letzter Ort (nach dem Neuauftauchen ist die Person sauber)
var _tick := 0.0
var _slow := 0.0
var _noise := 0.0
var _blocked := {}                       # Feuer-ID -> true, eingetragen bei `WalkBlocks`
var _rect: ColorRect
var _mat: ShaderMaterial
var _shown := 0.0


func setup(g: Node) -> void:
	game = g
	name = "Feuerschaden"
	Events.on("fire_douse", _on_douse)
	Events.on("vehicle_exploded", _on_exploded)
	Events.on("vehicle_blast", _on_exploded)           # weitere Knalle desselben Autos
	Events.on("vehicle_fire_warning", _on_warning)
	GameState.new_game_started.connect(clear)
	var layer := CanvasLayer.new()
	layer.layer = 2
	layer.name = "Flammenrand"
	add_child(layer)
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/fire_screen.gdshader")
	_mat.set_shader_parameter("sheet", preload("res://assets/fire/flamme.png"))
	_rect.material = _mat
	_rect.visible = false
	layer.add_child(_rect)


func _exit_tree() -> void:
	Events.off("fire_douse", _on_douse)
	Events.off("vehicle_exploded", _on_exploded)
	Events.off("vehicle_blast", _on_exploded)
	Events.off("vehicle_fire_warning", _on_warning)
	for id: int in _blocked:
		WalkBlocks.drop(id)


func clear() -> void:
	for b in burning:
		var ped := instance_from_id(b.id) as Pedestrian
		b.release(ped)
		if ped != null:
			BurningPerson.clean(ped)
	burning.clear()
	_heat_ids.clear()
	player_burn = 0.0
	_touch = 0.0


# ------------------------------------------------------------------------------------------------------ Takt

func _physics_process(delta: float) -> void:
	var fires := get_tree().get_nodes_in_group("fires")
	_player_tick(fires, delta)
	for i in range(burning.size() - 1, -1, -1):
		var b := burning[i]
		var ped := instance_from_id(b.id) as Pedestrian
		if ped == null or ped.is_queued_for_deletion() or not ped.is_inside_tree():
			burning.remove_at(i)
			continue
		b.tick(ped, delta)
		if b.done:
			_sooty[b.id] = ped.global_position
			burning.remove_at(i)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.1
	_block(fires)
	if not fires.is_empty():
		_people_tick(fires, 0.1)
	elif not _heat_ids.is_empty():
		_heat_ids.clear()
	_slow -= 0.1
	if _slow <= 0.0:
		_slow = 1.0
		_watch_soot()


## Stärkste Hitze an einem Ort: {dps, fire, inside}. Wer nicht in den Flammen steht, ist hinter einer Wand geschützt.
func heat_at(p: Vector3, fires: Array) -> Dictionary:
	var best := {"dps": 0.0, "fire": null, "inside": false}
	for f: Blaze in fires:
		var d := f.burn_at(p)
		if d <= float(best["dps"]):
			continue
		var inside := f.inside(p)
		if not inside:
			var skip: Array[RID] = []
			if f.owner_node is CollisionObject3D:
				skip.append((f.owner_node as CollisionObject3D).get_rid())
			d *= 1.0 - Blaze.cover(f.get_world_3d(), f.aim_point(), p, skip)
		if d > float(best["dps"]):
			best = {"dps": d, "fire": f, "inside": inside}
	return best


# ------------------------------------------------------------------------------------------------------ Spieler

func _exposed() -> bool:
	return String(game.player_mode()) in ["", "bike"]


func _player_tick(fires: Array, delta: float) -> void:
	player_dps = 0.0
	if GameState.down:
		player_burn = 0.0
		_touch = 0.0
	elif _exposed():
		var h := heat_at(game.player_pos(), fires) if not fires.is_empty() else {"dps": 0.0, "inside": false}
		player_dps = h["dps"]
		_touch = _touch + delta if h["inside"] else maxf(_touch - delta * 1.5, 0.0)
		if _touch >= B.CATCH_PLAYER:
			if player_burn <= 0.0:
				stats["player"] += 1
			player_burn = B.BURN_PLAYER_TIME
		player_burn = maxf(player_burn - delta, 0.0)
		var dps := maxf(player_dps, B.BURN_PLAYER_DPS if player_burn > 0.0 else 0.0)
		if dps > 0.0:
			GameState.hurt(dps * delta)
			_noise -= delta
			if _noise <= 0.0 and dps > 3.0:
				_noise = 0.75
				Sfx.play("effort", 1.0)
				var pl: Node = game.get("player")
				if pl != null and pl.get("damage_shake") != null:
					pl.set("damage_shake", 0.55)
	else:
		player_burn = 0.0
		_touch = 0.0
	var want := clampf(player_dps / B.FLAME_DPS, 0.0, 1.0) * 0.7
	if player_burn > 0.0:
		want = maxf(want, clampf(player_burn / 1.5, 0.35, 1.0))
	_shown = move_toward(_shown, want, delta * 2.2)
	_rect.visible = _shown > 0.01
	if _rect.visible:
		_mat.set_shader_parameter("amount", _shown)


## Für die Warnung im HUD: "burn" Kleidung brennt, "heat" steht im Feuer, "" nichts.
func player_state() -> String:
	return "burn" if player_burn > 0.0 else ("heat" if player_dps > 4.0 else "")


# ------------------------------------------------------------------------------------------------------ Passanten

func _people_tick(fires: Array, step: float) -> void:
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or ped.is_queued_for_deletion() or not ped.is_inside_tree() or ped.has_meta("burning"):
			continue
		var near: Blaze = null
		var gap := B.FEAR
		for f: Blaze in fires:
			if absf(f.global_position.x - ped.global_position.x) + absf(f.global_position.z - ped.global_position.z) > 26.0:
				continue
			var g := f.gap(ped.global_position) if f.state == "burning" else INF
			if g < gap:
				gap = g
				near = f
		if near == null:
			continue
		var id := ped.get_instance_id()
		var crew := ped.has_meta("crew")
		if ped.is_protected() or ped.dead and _heat_ids.get(id, 0.0) > 3.0:
			continue
		if gap <= B.TOUCH and near.power > 0.1 and not crew:
			var t: float = float(_heat_ids.get(id, 0.0)) + step
			_heat_ids[id] = t
			if t >= B.CATCH_PERSON * (4.0 if ped.dead or not ped.on_feet() else 1.0) and not _sooty.has(id):
				set_alight(ped, near.aim_point())
			continue
		_heat_ids.erase(id)
		if gap < B.HEAT_REACH and not ped.dead:
			var dps := near.burn_at(ped.global_position) * (B.CREW_FACTOR if crew else 1.0)
			if dps > 0.5:
				ped.health = maxf(ped.health - dps * step, 1.0)      # Hitze treibt weg, sie tötet nicht
		if not crew and not ped.dead:
			ped.panic(near.aim_point())                              # wer frei ist, rennt; Streife und Verkäufer entscheidet `panic`


## Zündet die Kleidung einer Person an. Gibt false zurück, wenn sie geschützt ist oder schon zu viele brennen.
func set_alight(ped: Pedestrian, from: Vector3) -> bool:
	if ped == null or ped.has_meta("burning") or ped.has_meta("crew") or ped.is_protected() or burning.size() >= B.PEOPLE_MAX:
		return false
	burning.append(BurningPerson.ignite(ped, from))
	stats["people"] += 1
	Events.send("person_burning", {"ped": ped, "pos": ped.global_position})
	return true


## Wer verkohlt liegen blieb, taucht später als neue Person anderswo auf: dann ohne Ruß.
func _watch_soot() -> void:
	for id: int in _sooty.keys():
		var ped := instance_from_id(id) as Pedestrian
		if ped == null or not ped.is_inside_tree():
			_sooty.erase(id)
			continue
		var was: Vector3 = _sooty[id]
		_sooty[id] = ped.global_position
		if ped.global_position.distance_to(was) > 25.0:
			BurningPerson.clean(ped)
			_sooty.erase(id)


## Um ein Feuer führt der Weg herum.
func _block(fires: Array) -> void:
	var here := {}
	for f: Blaze in fires:
		var id := f.get_instance_id()
		here[id] = true
		if not _blocked.has(id) and f.state == "burning":
			_blocked[id] = true
			var e := WalkBlocks.from_box(f._base(), AABB(f._mid - f._half, f._half * 2.0))
			e[4] += 1.3
			WalkBlocks.put(id, [e])
	for id: int in _blocked.keys():
		if not here.has(id):
			WalkBlocks.drop(id)
			_blocked.erase(id)


## Drei Sekunden vor dem Knall: alle weg, auch Beamte.
func _on_warning(d: Dictionary) -> void:
	var node := d.get("vehicle") as Node3D
	if node == null:
		return
	var reach := B.BLAST_THROW + 4.5
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or ped.dead or ped.has_meta("burning") or ped.is_protected() or ped.global_position.distance_to(node.global_position) > reach:
			continue
		if ped.role == "officer" or ped.has_meta("crew"):
			BackOff.send(ped, node.global_position)
			stats["backed"] += 1
		else:
			ped.panic(node.global_position)


# ------------------------------------------------------------------------------------------------------ Löschen

func _on_douse(d: Dictionary) -> void:
	var pos: Vector3 = d.get("pos", Vector3.INF)
	var amount := float(d.get("amount", 0.0))
	if not pos.is_finite() or not is_finite(amount) or amount <= 0.0:
		return
	var reach := float(d.get("radius", 1.0))
	var kind := String(d.get("kind", "water"))
	var by := d.get("by") as Node
	var hits := 0
	var used := 0.0
	for f: Blaze in get_tree().get_nodes_in_group("fires"):
		if f.gap(pos) <= reach:
			hits += 1
			used += f.douse(amount - used, kind, by)
	for b in burning:
		var ped := instance_from_id(b.id) as Pedestrian
		if ped != null and ped._hips_world().distance_to(pos) <= reach + 0.8 and b.phase != "out":
			b.douse(ped)
			hits += 1
	if player_burn > 0.0 and _exposed() and (game.player_pos() as Vector3).distance_to(pos) <= reach + 1.0:
		player_burn = 0.0
		_touch = 0.0
		hits += 1
	if hits > 0:
		stats["doused"] += 1
	d["hits"] = hits
	d["used"] = used


# ------------------------------------------------------------------------------------------------------ Explosion

func _on_exploded(d: Dictionary) -> void:
	var src := d.get("vehicle") as Node3D
	if src == null or not d.has("box"):
		return
	var box: AABB = d["box"]
	var pos: Vector3 = d["pos"]
	var k := float(d.get("blast", 1.0))
	_hurt_player(src, box, pos, k)
	for n in get_tree().get_nodes_in_group("pedestrians"):          # wer direkt daneben stand, brennt
		var ped := n as Pedestrian
		if ped != null and ped.is_inside_tree() and Blast.gap(src, box, ped.global_position) < B.BLAST_DEAD * k * 0.9 and _open(src, pos, ped.global_position):
			set_alight(ped, pos)
	_shake_things(src, box, pos, k)


func _open(src: Node3D, pos: Vector3, p: Vector3) -> bool:
	var skip := Blast.rids(src)
	return Blaze.cover(src.get_world_3d(), pos, p, skip) < 0.6


func _hurt_player(src: Node3D, box: AABB, pos: Vector3, k: float) -> void:
	if GameState.down or not _exposed():
		return
	var at: Vector3 = game.player_pos()
	var s := Blast.gap(src, box, at)
	if s > B.BLAST_THROW * k:
		return
	var skip := Blast.rids(src)
	var mount: Variant = game.riding.mounted if game.get("riding") != null else null
	if mount is CollisionObject3D:
		skip.append((mount as CollisionObject3D).get_rid())
	var cov := Blaze.cover(src.get_world_3d(), pos, at, skip)
	var dmg := Blast.damage_at(s, cov, k, B.BLAST_PLAYER)
	GameState.hurt(minf(dmg, 1000.0))
	var share := clampf(1.0 - s / (B.BLAST_THROW * k), 0.0, 1.0) * (1.0 - cov)
	var pl := game.get("player") as CharacterBody3D
	if pl == null:
		return
	pl.set("damage_shake", 0.6 + share)
	var dir := at - src.global_position
	dir.y = 0.0
	if String(game.player_mode()) == "":
		pl.velocity += dir.normalized() * share * 13.0 + Vector3(0, share * 4.0, 0)
	if share > 0.25:
		CarFx.tunnel_vision(self, 1.2 + share * 2.0)


## Geparkte Autos direkt daneben werden echte Autos (Beulen, Scheiben, Schub), Räder und Kleinkram fallen um, Radfahrer stürzen.
func _shake_things(src: Node3D, box: AABB, pos: Vector3, k: float) -> void:
	var world: Object = game.get("world")
	if world != null and game.has_method("spawn_vehicle") and world.get("parked") != null:
		var close: Array = []
		for n in world.get("parked"):
			if is_instance_valid(n) and n is Node3D and (n as Node).has_meta("parked_car"):
				var s := Blast.gap(src, box, (n as Node3D).global_position)
				if s < B.NEIGHBOUR_REACH * k:
					close.append([s, n])
		close.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for e: Array in close.slice(0, B.NEIGHBOURS_MAX):
			var n: Node3D = e[1]
			if not _open(src, pos, n.global_position):
				pass                                                     # das Auto selbst steht im Strahl: zählt nicht als Deckung
			var gone: Array[RID] = [(n as CollisionObject3D).get_rid()]
			var info: Dictionary = world.call("take_parked", n)
			var v: Vehicle = game.spawn_vehicle(info["model"], info["paint"], info["transform"], Vector3.ZERO, gone)
			var near := clampf(1.0 - float(e[0]) / (B.GLASS_REACH * k), 0.0, 1.0)
			var to := v.to_local(pos)
			v.apply_damage(28.0 * near, to.limit_length(v.size.z * 0.45))
			Blast.break_glass(v, near)
			var dir := (v.global_position - pos).normalized()
			v.apply_central_impulse((dir + Vector3(0, 0.35, 0)).normalized() * v.mass * 2.4 * near)
	var systems: Dictionary = game.get("systems") if game.get("systems") is Dictionary else {}
	var things: Node = systems.get("obstacles")
	if things != null and things.has_method("_loosen"):
		things.call("_loosen", src.global_position, -src.global_basis.z, B.LOOSEN + box.size.z * 0.5, B.LOOSEN + box.size.z * 0.5, B.LOOSEN + box.size.x * 0.5)
	var riders: Node = systems.get("riders")
	if riders != null and riders.has_method("knock_off"):
		for body in get_tree().get_nodes_in_group("traffic_vehicles"):
			if is_instance_valid(body) and body.has_method("has_rider") and body.call("has_rider"):
				var at: Vector3 = (body as Node3D).global_position
				var s := Blast.gap(src, box, at)
				if s < B.BLAST_THROW * k and _open(src, pos, at):
					var out := (at - src.global_position)
					out.y = 0.0
					riders.call("knock_off", body, {"impulse": out.normalized() * lerpf(B.THROW_SPEED, 2.5, s / (B.BLAST_THROW * k)), "cause": "blast",
							"damage": minf(Blast.damage_at(s, 0.0, k, B.BLAST_PERSON), 200.0), "from": pos, "kill": s < B.BLAST_DEAD * k})
