class_name Patrol
extends Node3D
## Streife zu Fuß: zwei Polizisten (dunkelblau, mit Pistolen) laufen eine Runde. Sehen sie einen Verkauf oder eine Schlägerei
## (Abstand, Blickrichtung, Sichtlinie), steigt die Aufmerksamkeit. Ab der Schwelle rufen sie und laufen dem Spieler nach;
## holen sie ihn ein, gibt es die Festnahme (`GameState.arrest`). Außer Sicht sinkt die Aufmerksamkeit.
##
## Auftrag 54 (Teil „Überfälle“): Hat der Spieler geschossen, eine Waffe gezogen, während sie ihn verfolgen, oder läuft ein
## Alarm, sind sie „feindlich“ (`is_hostile`): Sie bleiben in Sichtweite stehen, zielen (rufen zuerst `COP_WARN_TIME` lang) und
## schießen auf den Spieler, mit Trefferchance nach Abstand und Bewegung (`hit_chance`). Fällt ein Beamter oder läuft ein Alarm,
## kommt nach `REINFORCE_DELAY` Verstärkung vom Kartenrand (insgesamt höchstens `REINFORCE_MAX`). Verbrechen meldet `on_crime`
## (Tabelle `CrimeBalance.CRIMES`). Sind sie alle weg oder der Spieler weg, kehrt alles zur Streife zurück (`reset`).

const FigureReserve := preload("res://scripts/wanted/figure_reserve.gd")
const TeamKit := preload("res://scripts/wanted/team_kit.gd")

signal chase_started
signal chase_ended
signal spotted(reason: String)
signal shot_at_player(damage: float, hit: bool, from_pos: Vector3)   # ein Beamter hat geschossen (Treffer: damage > 0)
signal reinforced(count: int)
signal officer_down(officer: Pedestrian)   # tot, bewusstlos oder schwer verletzt (Auftrag 65, einmal je Beamtem)

var officers: Array[Pedestrian] = []
var route: Array[Vector3] = []
var nav_map: RID
var target_fn: Callable                  # liefert den Spieler- oder Fahrzeugort
var chasing := false
var wp_index := 0
var wait_left := 2.0
var follow_timer := 0.0
var eval_timer := 0.0
var chase_timer := 0.0
var enabled := true
var last_seen := false
var arrest_pending := false
var reinforcements: Array[Pedestrian] = []
var player_armed_fn := Callable()         # liefert true, wenn der Spieler eine Waffe gezogen hat (setzt das System `crime`)
var shoot_allowed_fn := Callable()        # liefert false, wenn gerade nicht geschossen werden soll (Blende, Szene)
var audio: CrimeAudio                      # Schussklang (setzt das System `crime`); ohne ihn schießen sie lautlos
var hostile_left := 0.0
var alarm_left := 0.0
var alarm_pos := Vector3.ZERO
var cop_rng := RandomNumberGenerator.new()
var shots_fired := 0
var _clock := 0.0
var _fire_cd := {}                         # Beamter (Instanz-ID) -> Sekunden bis zum nächsten Schuss
var _aim_time := {}                        # Beamter -> Sekunden, die er schon zielt
var _reinforce_at := -1.0
var _reinforce_cool := 0.0
var _reinforce_serial := 0
var _quiet_since := -1.0                   # seit wann die Verfolgung vorbei ist (Verstärkung geht dann)
var _shouted := false
var _last_toast := -99.0
var _replace: Array = []                   # [{slot, at}] gefallene Beamte, die später ersetzt werden
var search_pos := Vector3.ZERO             # Auftrag 55 (System `wanted`): letzter bekannter Ort des Täters, dort sucht die Streife
var search_left := 0.0
var _searching := false
var keep_fn := Callable()                  # Auftrag 55: liefert true, solange die Fahndung läuft (Verstärkung bleibt dann)
var rule_fn := Callable()                  # Auftrag 65: Lagestufe der Fahndung {limit, pause}, leer ohne Fahndung
var fallen: Array = []                     # gefallene Beamte in der Reihenfolge ihres Falls; sie zählen nirgends mehr mit
var _fallen_at := 0.0
var _wanted_serial := 0
var _team_serial := 0
var reserve: FigureReserve                 # Auftrag 56: fertig gebaute Beamte (auch die Fahndung holt ihre Sanitäter hier)
var _order_turn := 0.0                     # Verfolgung: Beamte bekommen ihre Aufträge reihum
var _order_i := 0
var cabin: Node = null                     # `ride_stop.gd` (Fahndung, Auftrag 63): der Spieler sitzt in Bus oder Bahn
static var sight_rays := 0                 # Sichtstrahlen insgesamt (Prüfung `check_perf_police`)
var _follow_last := {}                     # Begleiter (Instanz-ID) -> Lage beim letzten Takt (Fortschritt beim Folgen)
var _follow_stuck := {}                    # Begleiter -> Sekunden ohne Fortschritt
var _follow_hold := {}                     # Begleiter -> Sekunden, in denen er nicht neu geschickt wird (nach dem Aufgeben)
const FOLLOW_STUCK_TIME := 8.0             # so lange darf ein Begleiter im Auftrag „zum Leiter“ auf der Stelle stehen
const FOLLOW_STUCK_MOVE := 0.3             # weniger Weg als das je Takt (0,6 s) zählt als Stillstand


func setup(map: RID, waypoints: Array, target_callable: Callable) -> void:
	nav_map = map
	target_fn = target_callable
	route.clear()
	for w in waypoints:
		route.append(w)
	cop_rng.seed = CrimeBalance.COP_SEED
	reserve = FigureReserve.new()
	reserve.name = "Vorrat"
	add_child(reserve)
	reserve.busy_fn = func() -> bool: return chasing or is_hostile() or (keep_fn.is_valid() and bool(keep_fn.call()))
	reserve.add_kind("beamter", self, WantedBalance.OFFICER_RESERVE, "officer", 9200, _equip)
	reserve.add_kind("einsatzzug", self, WantedBalance.TEAM_RESERVE, "officer_team", 9700, _equip_team)
	for i in Balance.COP_COUNT:
		var o := _spawn_officer(9100 + i, route[(i * 2) % route.size()] if not route.is_empty() else Vector3.ZERO, "Streife%d" % (i + 1))
		var slot := i
		o.retired.connect(func() -> void: _replace.append({"slot": slot, "at": _clock + 25.0}))
		officers.append(o)
	wait_left = 1.0


## Ein Beamter an einem Ort, aus dem Vorrat (die beiden der Streife, Seeds 9100 ff., behalten ihr Aussehen und werden eigens gebaut).
func _spawn_officer(seed_value: int, pos: Vector3, node_name: String, kind := "beamter") -> Pedestrian:
	var o: Pedestrian
	if seed_value < 9200:
		o = Pedestrian.new()
		add_child(o)
		o.setup(seed_value, {}, "officer")
		_equip(o)
		o.global_position = pos
	else:
		o = reserve.take(kind, pos)
	o.name = node_name
	o.add_to_group("officers")
	o.stand_still(false)
	return o


## Was zu jedem Beamten gehört: Schrift, Pistole, Gesundheit, Anschluss an `provoked`.
func _equip(o: Pedestrian) -> void:
	o.can_get_up_always = true
	o.health = Balance.PED_HEALTH * CrimeBalance.OFFICER_HEALTH_FACTOR
	o.set_meta("full_health", o.health)
	_dress(o)
	o.build_gun()
	o.provoked.connect(func(_p: Vector3) -> void: _on_provoked())


## Einsatzzug aus dem Mannschaftswagen (Auftrag 56): wie ein Beamter, dazu Helm mit Visier, Weste und Protektoren an den Schultern;
## jeder zweite trägt statt der Pistole einen durchsichtigen Schild (Merkmal `shield`).
func _equip_team(o: Pedestrian) -> void:
	_equip(o)
	o.health *= WantedBalance.TEAM_HEALTH
	o.set_meta("full_health", o.health)
	o.set_meta("team", true)
	for c in o.model.get_children():
		if c is Label3D:
			c.queue_free()                       # die Schrift sitzt auf der Weste
	_team_serial += 1
	TeamKit.dress(o, _team_serial % 2 == 0)
	if _team_serial % 2 == 0:
		o.set_meta("shield", true)


## Schrift „POLIZEI“ vorn und hinten auf dem Oberteil (Uniform und Mütze stecken im Modell). Die Pistole baut `build_gun`.
func _dress(o: Pedestrian) -> void:
	for side in [1.0, -1.0]:
		var l := Label3D.new()
		l.text = "POLIZEI"
		l.font_size = 40
		l.pixel_size = 0.0028
		l.modulate = Color(0.88, 0.92, 1.0)
		l.shaded = false
		l.double_sided = false
		l.position = Vector3(0, 1.30, 0.158 * side)
		l.rotation.y = 0.0 if side > 0 else PI
		l.set_meta(LeuteModell.COVERED, true)          # Auftrag 68: Die Weste der realistischen Leute trägt die Schrift selbst
		o.model.add_child(l)
	LeuteModell.cover(o.model)


## Andere Runde (Auftrag 56): Das System `deal` schickt die Streife an eine Ecke, an der viel verkauft wird. Die Beamten werden
## versetzt; der Aufrufer sorgt dafür, dass es niemand sieht. Gibt false zurück, wenn gerade etwas los ist.
func move_beat(points: Array) -> bool:
	if chasing or is_hostile() or points.is_empty() or not enabled:
		return false
	route.clear()
	for p in points:
		route.append(p)
	wp_index = 0
	wait_left = 1.0
	for i in officers.size():
		if is_instance_valid(officers[i]) and _active(officers[i]):
			officers[i].global_position = route[0] + Vector3(0.9 * i, 0, 0)
			officers[i].velocity = Vector3.ZERO
			officers[i].stand_still(false)
	return true


## Auftrag 56: ablassen, ohne jemanden zu versetzen (Festnahme, solange das Bild noch nicht schwarz ist).
func stand_by() -> void:
	end_chase()
	arrest_pending = false
	hostile_left = 0.0
	alarm_left = 0.0
	search_left = 0.0
	_reinforce_at = -1.0
	_fire_cd.clear()
	_aim_time.clear()


func reset() -> void:
	chasing = false
	arrest_pending = false
	hostile_left = 0.0
	alarm_left = 0.0
	search_left = 0.0
	_searching = false
	_reinforce_at = -1.0
	_reinforce_cool = 0.0
	_quiet_since = -1.0
	_shouted = false
	_fire_cd.clear()
	_aim_time.clear()
	_replace.clear()
	for r in reinforcements:
		reserve.give(r)
	reinforcements.clear()
	for f in fallen:
		if is_instance_valid(f) and not officers.has(f):
			reserve.give(f)
	fallen.clear()
	for i in officers.size():
		var o := officers[i]
		var home := route[(i * 2) % route.size()]
		if not is_instance_valid(o) or o.dead or o.stay_down or o.state == Pedestrian.State.DEAD:
			# gefallen oder weg: ein neuer Beamter an derselben Stelle
			if is_instance_valid(o):
				o.queue_free()
			var n := _spawn_officer(9100 + i, home, "Streife%d" % (i + 1))
			var slot := i
			n.retired.connect(func() -> void: _replace.append({"slot": slot, "at": _clock + 25.0}))
			officers[i] = n
			continue
		o.global_position = home
		o.state = Pedestrian.State.STAND
		o.health = Balance.PED_HEALTH * CrimeBalance.OFFICER_HEALTH_FACTOR
		o.shot_down = false
		o.wounded = false
		o.stand_still(false)
	wp_index = 0
	wait_left = 2.0


func _player_pos() -> Vector3:
	return target_fn.call() as Vector3


func _facing(o: Pedestrian) -> Vector3:
	return Vector3(sin(o.look_yaw), 0.0, cos(o.look_yaw))


func _active(o: Pedestrian) -> bool:
	return is_instance_valid(o) and not o.dead and o.state not in [Pedestrian.State.RAGDOLL, Pedestrian.State.KO, Pedestrian.State.GETUP, Pedestrian.State.STAGGER, Pedestrian.State.DEAD]


## Gefallen: tot, bewusstlos oder so schwer verletzt, dass er liegen bleibt. Wer nur stolpert, zählt weiter.
static func is_fallen(o: Pedestrian) -> bool:
	return o.dead or o.stay_down or o.shot_down or o.knocked_out or o.state == Pedestrian.State.DEAD


## Alle Beamten (Streife und Verstärkung) im Dienst. Gefallene gehören seit Auftrag 65 nicht mehr dazu: Sie belegten vorher die Plätze
## der Verstärkung, deshalb hörte der Nachschub nach einem Dutzend Toten auf.
func all_cops() -> Array[Pedestrian]:
	var out: Array[Pedestrian] = []
	for o in officers:
		if is_instance_valid(o) and not is_fallen(o):
			out.append(o)
	for o in reinforcements:
		if is_instance_valid(o) and not is_fallen(o):
			out.append(o)
	return out


## Beamte, die noch auf den Beinen sind (Verstärkung zählt dazu).
func active_count() -> int:
	var n := 0
	for o in all_cops():
		if _active(o):
			n += 1
	return n


## Sieht dieser Polizist den Punkt? Abstand, Blickrichtung (Kegel) und freie Sichtlinie.
func sees(o: Pedestrian, point: Vector3) -> bool:
	if not _active(o):
		return false
	var eye := o.global_position + Vector3(0, Balance.COP_EYE_HEIGHT, 0)
	var to := point - eye
	var flat := Vector3(to.x, 0, to.z)
	var dist := flat.length()
	if dist > Balance.COP_VIEW_DISTANCE:
		return false
	if dist > 1.5:
		var ang := rad_to_deg(acos(clampf(_facing(o).dot(flat.normalized()), -1.0, 1.0)))
		if ang > Balance.COP_VIEW_ANGLE:
			return false
	var q := PhysicsRayQueryParameters3D.create(eye, point, 1 | 4)
	sight_rays += 1
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty()


func seen_by_any(point: Vector3) -> Pedestrian:
	for o in all_cops():
		if sees(o, point + Vector3(0, 1.4, 0)):
			return o
	return null


func nearest_distance(point: Vector3) -> float:
	var best := 9999.0
	for o in all_cops():
		if is_instance_valid(o):
			best = minf(best, Vector2(o.global_position.x - point.x, o.global_position.z - point.z).length())
	return best


var mercy := false                       # Auftrag 56: beim allerersten Deal („Erster Tag“) bleibt es bei einer Ansage

## Verkauf an dieser Stelle: sieht ihn eine Streife, steigt die Aufmerksamkeit.
func on_sale(where: Vector3) -> bool:
	if mercy and enabled and seen_by_any(where) != null:
		GameState.set_attention(maxf(GameState.attention, 20.0))
		GameState.toast.emit("Streife: „Hab ich gesehen. Beim nächsten Mal kommst du mit.“", "warn")
		return true
	return _witness(where, Balance.SALE_SEEN_ATTENTION, true, "Eine Streife hat den Verkauf gesehen.")


func on_fight(where: Vector3) -> bool:
	return _witness(where, Balance.FIGHT_SEEN_ATTENTION, false, "Eine Streife hat die Schlägerei gesehen.")


func _witness(where: Vector3, amount: float, close_bonus: bool, text: String) -> bool:
	if not enabled:
		return false
	var o := seen_by_any(where)
	if o == null:
		return false
	var add := amount
	if close_bonus and nearest_distance(where) < Balance.CLOSE_DISTANCE:
		add += Balance.SALE_SEEN_CLOSE_BONUS
	GameState.add_attention(add)
	GameState.toast.emit(text, "warn")
	spotted.emit(text)
	if GameState.attention >= Balance.ATTENTION_ALERT:
		start_chase()
	return true


func _on_provoked() -> void:
	GameState.set_attention(100.0)
	start_chase()


func start_chase() -> void:
	if chasing:
		return
	chasing = true
	chase_timer = 0.0
	follow_timer = 0.0
	Sfx.play("alert")
	GameState.toast.emit("Halt! Stehen bleiben!", "warn")
	chase_started.emit()
	_chase_orders()


func end_chase() -> void:
	if not chasing:
		return
	chasing = false
	wait_left = 3.0
	chase_ended.emit()
	_quiet_since = _clock
	for o in all_cops():
		if _active(o) and not o.has_meta("line"):          # die Linie des Einsatzzugs stellt sich trotzdem fertig auf (`hold_line`)
			o.stand_still(false)


## Wohin die Verfolgung läuft: zum Spieler; ist er nicht auf der Karte (im Laden, weit außerhalb der Navigationsfläche) und
## läuft ein Alarm, zur Ladentür.
func _chase_point() -> Vector3:
	var p := _player_pos()
	if cabin != null and cabin.active():
		return cabin.chase_point()
	if alarm_left > 0.0:
		var near := NavPoints.closest_any(nav_map, p)
		if near.distance_to(p) > 25.0:
			return alarm_pos
	return p


## Aufträge an alle auf einmal (Beginn der Verfolgung, Alarm).
func _chase_orders() -> void:
	var p := _chase_point()
	var hostile := is_hostile()
	for o in all_cops():
		_order_one(o, p, hostile)


## Während der Verfolgung reihum: Jeder Beamte bekommt weiter alle `ORDER_PERIOD` Sekunden seinen Auftrag, aber nicht mehr alle im selben
## Bild (Auftrag 56: vierzehn Sichtstrahlen und Wege auf einmal kosteten bis zu 8 ms).
func _chase_orders_by_turn(delta: float) -> void:
	var cops := all_cops()
	if cops.is_empty():
		return
	_order_turn += float(cops.size()) * delta / WantedBalance.ORDER_PERIOD
	if _order_turn < 1.0:
		return
	var p := _chase_point()
	var hostile := is_hostile()
	while _order_turn >= 1.0:
		_order_turn -= 1.0
		_order_i = (_order_i + 1) % cops.size()
		_order_one(cops[_order_i], p, hostile)


func _order_one(o: Pedestrian, p: Vector3, hostile: bool) -> void:
	if not _active(o):
		return
	if cabin != null and cabin.active():
		if not o.has_meta("block"):
			cabin.order(o)                    # Auftrag 63: Er sitzt in Bus oder Bahn, niemand stellt sich davor
		return
	if o.has_meta("line"):
		hold_line(o, p, hostile)
		return
	if o.has_meta("shield"):
		# Schildträger schießen nicht: Sie rücken vor und stellen den Täter
		o.go_to(NavPoints.closest_any(nav_map, p), Balance.COP_CHASE_SPEED * 0.85)
		return
	if hostile and _can_shoot(o, p):
		o.aim_at(p)
		return
	if o.has_meta("block"):
		return                                # Beamte an einer Straßensperre bleiben bei ihrem Wagen
	if hostile and WantedBalance.KEEP_DISTANCE_ENABLED:
		# police5: ein feindlicher Beamter läuft nicht auf die Füße des Spielers, sondern hält Abstand und zielt
		var keep := _keep_point(o, p)
		if keep == Vector3.INF:
			o.aim_at(p)
		else:
			o.go_to(keep, Balance.COP_CHASE_SPEED)
		return
	o.go_to(NavPoints.closest_any(nav_map, p), Balance.COP_CHASE_SPEED)


## Linie des Einsatzzugs (Auftrag 56): Jeder geht an seinen Platz, dreht sich zum Täter und bleibt dort, bis `wanted` die Linie auflöst.
## Ohne Verfolgung ruft `wanted` das auf: Sie suchen ihn noch, also bleibt auch die Linie stehen.
func hold_line(o: Pedestrian, p: Vector3, hostile: bool) -> void:
	if not _active(o) or o.has_meta("line_via"):
		return                                # unterwegs um den Wagen herum, das führt `wanted`
	var at: Vector3 = o.get_meta("line")
	var off := Vector2(o.global_position.x - at.x, o.global_position.z - at.z).length()
	if off > 0.7 and not (o.state == Pedestrian.State.STAND and off < 1.0):
		if o.state != Pedestrian.State.ORDER or o.order_target.distance_to(at) > 0.5:
			o.go_to(at, WantedBalance.TEAM_LINE_SPEED)
		if off < 3.0 and o.speed_now < 0.2:
			_clear_place(o, at)
		return
	if hostile and not o.has_meta("shield") and _can_shoot(o, p):
		o.aim_at(p)
		return
	if o.state != Pedestrian.State.STAND:
		o.stand_still(false)
	o.look_yaw = o.yaw_to(p)
	o.stand_yaw = o.look_yaw


## Auftrag 63: Auf seinem Platz steht jemand (Passant, der gaffte oder sich duckte), der Beamte wartete daneben und die Linie blieb
## krumm. Er schickt ihn weg und drückt sich an ihm vorbei.
func _clear_place(o: Pedestrian, at: Vector3) -> void:
	var tries := int(o.get_meta("line_tries", 0)) + 1
	o.set_meta("line_tries", tries)
	if tries > 5 and Vector2(o.global_position.x - at.x, o.global_position.z - at.z).length() < 2.5:
		o.set_meta("line", o.global_position)       # etwas Festes steht im Weg (Auslage, Tisch): dann hält er dort, wo er steht
		return
	o.no_avoid_left = 1.0
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var q := n as Pedestrian
		if q == null or q == o or q.role == "officer" or q.role == "customer" or q.has_meta("keep_live") or not q.on_feet():
			continue
		if Vector2(q.global_position.x - at.x, q.global_position.z - at.z).length() > 1.0 or q.state == Pedestrian.State.ORDER:
			continue
		var away := at - o.global_position
		away.y = 0.0
		away = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
		q.go_to(NavPoints.closest_any(nav_map, at + away.rotated(Vector3.UP, 0.7) * 5.0), 2.4)


## Der nächste Punkt im Abstand `KEEP_DISTANCE` vom Spieler, auf der Seite, auf der der Beamte steht (flach gemessen). Gibt
## `Vector3.INF` zurück, wenn er schon in diesem Abstand steht.
func _keep_point(o: Pedestrian, p: Vector3) -> Vector3:
	var from := Vector3(o.global_position.x - p.x, 0.0, o.global_position.z - p.z)
	var keep := WantedBalance.KEEP_DISTANCE
	if from.length() <= keep:
		return Vector3.INF
	var goal := p + from.normalized() * keep
	return NavPoints.closest_any(nav_map, goal)


## Bewaffnet in Alarmbereitschaft: hat geschossen, Alarm läuft, oder verfolgt einen Spieler mit gezogener Waffe.
func is_hostile() -> bool:
	return hostile_left > 0.0 or alarm_left > 0.0


func player_armed() -> bool:
	return player_armed_fn.is_valid() and bool(player_armed_fn.call())


## Kann dieser Beamte von hier auf den Punkt schießen (Reichweite und freie Sicht)?
func _can_shoot(o: Pedestrian, p: Vector3) -> bool:
	var flat := Vector2(o.global_position.x - p.x, o.global_position.z - p.z).length()
	if flat > CrimeBalance.COP_FIRE_RANGE or absf(o.global_position.y - p.y) > 6.0:
		return false
	return sees(o, p + Vector3(0, 1.4, 0))


## Trefferchance eines Beamten auf den Spieler in `dist` Metern (flach). Nah ist es oft ein Treffer, in der Ferne selten;
## Rennen, Gehen, Deckung (rechte Maustaste) und Fahrzeuge drücken sie.
func hit_chance(dist: float, pl: Node3D) -> float:
	var t := clampf((dist - CrimeBalance.COP_HIT_NEAR_DIST) / maxf(CrimeBalance.COP_FIRE_RANGE - CrimeBalance.COP_HIT_NEAR_DIST, 1.0), 0.0, 1.0)
	var chance := lerpf(CrimeBalance.COP_HIT_NEAR, CrimeBalance.COP_HIT_FAR, t)
	var speed := 0.0
	if pl is CharacterBody3D:
		speed = Vector2((pl as CharacterBody3D).velocity.x, (pl as CharacterBody3D).velocity.z).length()
	var in_vehicle := false
	var tree := get_tree()
	if tree != null and pl is Player and not (pl as Player).active:
		in_vehicle = true                     # im Auto oder auf dem Rad ist der Spieler selbst abgeschaltet
	if in_vehicle:
		chance *= CrimeBalance.COP_HIT_VEHICLE
	elif speed > 5.5:
		chance *= CrimeBalance.COP_HIT_SPRINT
	elif speed > 0.6:
		chance *= CrimeBalance.COP_HIT_MOVE
	if pl is Player and (pl as Player).blocking:
		chance *= CrimeBalance.COP_HIT_COVER
	return clampf(chance, 0.0, 0.95)


## Ein Schuss eines Beamten auf den Spieler. Gibt true zurück, wenn er trifft.
func _cop_fire(o: Pedestrian, p: Vector3) -> bool:
	_fire_cd[o.get_instance_id()] = CrimeBalance.COP_FIRE_INTERVAL * cop_rng.randf_range(0.85, 1.2)
	shots_fired += 1
	o.flash_gun()
	var from := o.global_position + Vector3(0, 1.45, 0)
	if audio != null:
		audio.shot("pistol", from)
	Events.send("weapon_fired", {"pos": from, "dir": (p + Vector3(0, 1.2, 0) - from).normalized(), "weapon": "pistol", "by": "police"})
	var pl := get_tree().get_first_node_in_group("player") as Player
	var flat := Vector2(o.global_position.x - p.x, o.global_position.z - p.z).length()
	var hit := pl != null and cop_rng.randf() < hit_chance(flat, pl)
	if hit:
		pl.take_damage(CrimeBalance.COP_DAMAGE, o.global_position)
		shot_at_player.emit(CrimeBalance.COP_DAMAGE, true, from)
	else:
		shot_at_player.emit(0.0, false, from)
		if audio != null:
			audio.impact("world", p + Vector3(cop_rng.randf_range(-1.5, 1.5), 0.2, cop_rng.randf_range(-1.5, 1.5)))
	return hit


## Zielende Beamte schießen, wenn die Warnzeit um ist.
func _tick_fire(delta: float, p: Vector3) -> void:
	var allowed := not GameState.down and (not shoot_allowed_fn.is_valid() or bool(shoot_allowed_fn.call()))
	for o in all_cops():
		var id := o.get_instance_id()
		if _fire_cd.has(id):
			_fire_cd[id] = float(_fire_cd[id]) - delta
		if not _active(o) or not o.is_aiming():
			_aim_time[id] = 0.0
			continue
		_aim_time[id] = float(_aim_time.get(id, 0.0)) + delta
		if not _shouted:
			_shouted = true
			GameState.toast.emit("Waffe runter! Stehen bleiben!", "warn")
			Sfx.play("alert", -3.0)
		if allowed and float(_aim_time[id]) >= CrimeBalance.COP_WARN_TIME and float(_fire_cd.get(id, 0.0)) <= 0.0 \
				and _can_shoot(o, p):
			_cop_fire(o, p)


func _physics_process(delta: float) -> void:
	if not enabled or officers.is_empty() or route.is_empty():
		return
	_clock += delta
	hostile_left = maxf(hostile_left - delta, 0.0)
	alarm_left = maxf(alarm_left - delta, 0.0)
	search_left = maxf(search_left - delta, 0.0)
	if is_hostile() == false:
		_shouted = false
	_tick_reinforcements()
	if chasing:
		_tick_chase(delta)
	else:
		_tick_patrol(delta)
	eval_timer -= delta
	if eval_timer <= 0.0:
		eval_timer = 0.25
		_evaluate(0.25)


func _tick_patrol(delta: float) -> void:
	var leader := officers[0]
	if search_left > 0.0:
		# Fahndung (Auftrag 55): die Streife geht zum letzten bekannten Ort und bleibt dort eine Weile
		if not _searching and is_instance_valid(leader) and _active(leader):
			_searching = true
			leader.go_to(NavPoints.closest_any(nav_map, search_pos), Balance.COP_PATROL_SPEED * 2.4)
		wait_left = 1.0
	elif _searching:
		_searching = false
		wait_left = 2.0
	if search_left <= 0.0 and is_instance_valid(leader) and _active(leader) and leader.state != Pedestrian.State.ORDER:
		wait_left -= delta
		if wait_left <= 0.0:
			wp_index = (wp_index + 1) % route.size()
			leader.go_to(route[wp_index], Balance.COP_PATROL_SPEED)
			wait_left = GameState.rng.randf_range(2.0, 5.0)
	follow_timer -= delta
	if follow_timer <= 0.0:
		follow_timer = 0.6
		for i in range(1, officers.size()):
			var f := officers[i]
			if not is_instance_valid(f) or not _active(f) or not is_instance_valid(leader):
				continue
			var d := Vector2(f.global_position.x - leader.global_position.x, f.global_position.z - leader.global_position.z).length()
			var fid := f.get_instance_id()
			if _follow_hold.has(fid):
				_follow_hold[fid] = float(_follow_hold[fid]) - 0.6
				if float(_follow_hold[fid]) > 0.0:
					continue
				_follow_hold.erase(fid)
			if d > 2.8:
				var behind := leader.global_position - _facing(leader) * 1.7 + Vector3(1.1 * i, 0, 0).rotated(Vector3.UP, leader.look_yaw)
				var snap := NavPoints.closest(nav_map, behind)
				if _follow_blocked(f, fid, snap):
					continue
				f.go_to(snap, Balance.COP_PATROL_SPEED * (1.0 + minf(d / 8.0, 1.2)))
			elif f.state == Pedestrian.State.ORDER and d < 2.0:
				f.stand_still(false)
				f.look_yaw = leader.look_yaw


## Ein Begleiter, der zum Leiter will und auf der Stelle steht (Mauer, Mast, Kante): sein Auftrag wurde alle 0,6 s neu gegeben, seine
## 30 Sekunden liefen nie ab, er stand für immer im Zustand ORDER (Fund des Zufallslaufs, Auftrag 55). Nach `FOLLOW_STUCK_TIME` Sekunden
## ohne Fortschritt wird er hinter den Leiter gesetzt (außer Sicht) oder gibt auf und bleibt einige Sekunden stehen. Gibt true zurück,
## wenn er in diesem Takt nicht neu geschickt werden soll.
func _follow_blocked(f: Pedestrian, fid: int, snap: Vector3) -> bool:
	var pos := f.global_position
	var moved := Vector2(pos.x - (_follow_last.get(fid, pos) as Vector3).x, pos.z - (_follow_last.get(fid, pos) as Vector3).z).length()
	_follow_last[fid] = pos
	if f.state == Pedestrian.State.ORDER and moved < FOLLOW_STUCK_MOVE:
		_follow_stuck[fid] = float(_follow_stuck.get(fid, 0.0)) + 0.6
	else:
		_follow_stuck[fid] = 0.0
	if float(_follow_stuck[fid]) < FOLLOW_STUCK_TIME:
		return false
	_follow_stuck[fid] = 0.0
	var cam := get_viewport().get_camera_3d()
	var seen := cam != null and cam.global_position.distance_to(pos) < 60.0 and cam.is_position_in_frustum(pos + Vector3(0, 1.0, 0))
	if not seen:
		f.global_position = snap
		f.velocity = Vector3.ZERO
		f.stand_still(false)
	else:
		f.stand_still(false)
		_follow_hold[fid] = 6.0
	return true


func _tick_chase(delta: float) -> void:
	chase_timer += delta
	_chase_orders_by_turn(delta)
	# Festnahme: nah genug, flach gemessen
	var p := _player_pos()
	if cabin != null and cabin.active():
		return                                # durch die Wagenwand wird niemand festgenommen und nicht geschossen (Auftrag 63)
	if is_hostile():
		_tick_fire(delta, p)
	for o in all_cops():
		if not _active(o):
			continue
		var flat := Vector2(o.global_position.x - p.x, o.global_position.z - p.z).length()
		if flat < Balance.ARREST_DISTANCE and absf(o.global_position.y - p.y) < 2.0 and not arrest_pending:
			arrest_pending = true
			chasing = false
			for oo in all_cops():
				oo.stand_still(false)
			GameState.arrest()
			return


func _evaluate(dt: float) -> void:
	var p := _player_pos()
	var seen: bool = cabin.seen() if cabin != null and cabin.active() else seen_by_any(p) != null
	last_seen = seen
	var armed := player_armed()
	if chasing and armed:
		hostile_left = maxf(hostile_left, CrimeBalance.HOSTILE_HOLD)
	_check_fallen()
	if not chasing and seen and armed and enabled:
		# Eine gezogene Waffe vor den Augen der Streife: die Aufmerksamkeit steigt schnell
		GameState.add_attention(CrimeBalance.DRAWN_SEEN_PER_SECOND * dt)
		_toast_once("Eine Streife hat deine Waffe gesehen.")
	if chasing:
		if seen:
			if GameState.attention < Balance.ATTENTION_SEEN_CHASE:
				GameState.set_attention(Balance.ATTENTION_SEEN_CHASE)
		else:
			GameState.add_attention(-Balance.ATTENTION_DECAY_CHASE * dt)
		if GameState.attention <= Balance.ATTENTION_CHASE_END:
			end_chase()
	else:
		if GameState.attention >= Balance.ATTENTION_ALERT:
			start_chase()
		elif GameState.attention > 0.0 and not seen:
			GameState.add_attention(-Balance.ATTENTION_DECAY * dt)


# --- Verbrechen, Alarm, Verstärkung (Auftrag 54) ---

func _toast_once(text: String) -> void:
	if _clock - _last_toast < 3.0:
		return
	_last_toast = _clock
	GameState.toast.emit(text, "warn")


## Ein Verbrechen an `pos` (Art aus `CrimeBalance.CRIMES`): sieht oder hört es eine Streife, steigt die Aufmerksamkeit
## (Schuss in Hörweite: sofort Verfolgung). Gibt true zurück, wenn es jemand mitbekommen hat.
func on_crime(kind: String, pos: Vector3, _severity := 0.0) -> bool:
	if not enabled:
		return false
	var rule: Dictionary = CrimeBalance.CRIMES.get(kind, {})
	if rule.is_empty():
		return false
	var add := 0.0
	if seen_by_any(pos) != null:
		add = float(rule["seen"])
	elif float(rule["heard"]) > 0.0 and nearest_distance(pos) <= float(rule["radius"]):
		add = float(rule["heard"])
	if add <= 0.0:
		return false
	GameState.add_attention(add)
	if bool(rule["hostile"]):
		hostile_left = maxf(hostile_left, CrimeBalance.HOSTILE_HOLD)
	_toast_once(String(rule["text"]))
	spotted.emit(String(rule["text"]))
	if GameState.attention >= Balance.ATTENTION_ALERT:
		start_chase()
	return true


## Alarm an einer Ladentür: die Streife kommt (auch wenn der Spieler im Laden steht), bewaffnet.
func on_alarm(door_pos: Vector3) -> void:
	if not enabled:
		return
	alarm_pos = NavPoints.closest(nav_map, door_pos)
	alarm_left = CrimeBalance.ALARM_HOLD
	hostile_left = maxf(hostile_left, CrimeBalance.HOSTILE_HOLD)
	GameState.set_attention(100.0)
	_toast_once("Alarm! Die Polizei kommt.")
	if chasing:
		_chase_orders()
	else:
		start_chase()
	request_reinforcements()


## Beamte, die durch einen Schuss gefallen sind, rufen Verstärkung (einmal je Beamtem).
func _check_fallen() -> void:
	for o: Variant in Array(officers) + Array(reinforcements):
		if not is_instance_valid(o) or not is_fallen(o) or o.has_meta("reported"):
			continue
		o.set_meta("reported", true)
		reinforcements.erase(o)
		fallen.append(o)
		officer_down.emit(o)
		if not o.shot_down:
			continue
		GameState.set_attention(100.0)
		hostile_left = maxf(hostile_left, CrimeBalance.HOSTILE_HOLD)
		request_reinforcements()
		if not chasing:
			start_chase()
	if _clock >= _fallen_at:
		_fallen_at = _clock + 1.0
		_tick_fallen()


## Wer wieder aufsteht (Rettungsdienst, nur bewusstlos), ist wieder im Dienst. Mehr als `FALLEN_MAX` bleiben nicht liegen: Die ältesten
## verschwinden, wenn sie weit genug weg und außer Sicht sind.
func _tick_fallen() -> void:
	fallen = fallen.filter(func(f: Variant) -> bool: return is_instance_valid(f) and not (f as Node).is_queued_for_deletion())
	for f: Pedestrian in fallen.duplicate():
		if not is_fallen(f):
			fallen.erase(f)
			f.remove_meta("reported")
			if not officers.has(f):
				reinforcements.append(f)
	var over := fallen.size() - WantedBalance.FALLEN_MAX
	var cam := get_viewport().get_camera_3d()
	for f: Pedestrian in fallen.duplicate():
		if over <= 0:
			return
		var at := f.global_position + Vector3(0, 0.4, 0)
		if at.distance_to(_player_pos()) < WantedBalance.FALLEN_FAR or (cam != null and cam.is_position_in_frustum(at)):
			continue
		over -= 1
		fallen.erase(f)
		f._fade_and_respawn()


## Verstärkung anfordern: nach `REINFORCE_DELAY` kommen bis zu `REINFORCE_BATCH` Beamte vom Kartenrand, insgesamt aber nie
## mehr als `REINFORCE_MAX` auf den Beinen. Gibt false zurück, wenn gerade schon welche unterwegs sind oder Pause ist.
func request_reinforcements(immediate := false) -> bool:
	if _reinforce_at >= 0.0 or (_clock < _reinforce_cool and not immediate):
		return false
	_reinforce_at = _clock if immediate else _clock + CrimeBalance.REINFORCE_DELAY
	return true


func _tick_reinforcements() -> void:
	# Gefallene Streife wird nach einer Weile ersetzt
	for r in _replace.duplicate():
		if _clock >= float(r["at"]):
			_replace.erase(r)
			var i: int = r["slot"]
			if i < officers.size() and not is_instance_valid(officers[i]) and not route.is_empty():
				var n := _spawn_officer(9100 + i, route[(i * 2) % route.size()], "Streife%d" % (i + 1))
				var slot := i
				n.retired.connect(func() -> void: _replace.append({"slot": slot, "at": _clock + 25.0}))
				officers[i] = n
	if _reinforce_at >= 0.0 and _clock >= _reinforce_at:
		_reinforce_at = -1.0
		_reinforce_cool = _clock + maxf(CrimeBalance.REINFORCE_COOLDOWN, float(_rule().get("pause", 0.0)))
		spawn_reinforcements()
	# Ist es vorbei, gehen sie zurück an den Rand und verschwinden
	if not reinforcements.is_empty() and not chasing and not is_hostile() and not (keep_fn.is_valid() and bool(keep_fn.call())):
		if _quiet_since >= 0.0 and _clock - _quiet_since >= CrimeBalance.REINFORCE_RETURN:
			dismiss_reinforcements()


func _rule() -> Dictionary:
	return rule_fn.call() if rule_fn.is_valid() else {}


## Setzt jetzt Verstärkung an den Kartenrand und schickt sie los. Gibt zurück, wie viele gekommen sind.
func spawn_reinforcements() -> int:
	var room := mini(CrimeBalance.REINFORCE_MAX, int(_rule().get("limit", 99))) - all_cops().size()
	var count := mini(CrimeBalance.REINFORCE_BATCH, room)
	var made := 0
	for k in count:
		var pos := _edge_point()
		_reinforce_serial += 1
		var o := _spawn_officer(9200 + _reinforce_serial, pos, "Verstaerkung%d" % _reinforce_serial)
		reinforcements.append(o)
		o.go_to(NavPoints.closest_any(nav_map, _chase_point()), Balance.COP_CHASE_SPEED)
		made += 1
	if made > 0:
		reinforced.emit(made)
		GameState.toast.emit("Verstärkung ist unterwegs.", "warn")
	return made


## Ein Einstiegspunkt der Verstärkung, `REINFORCE_EDGE` um den Spieler herum (Auftrag 56: die Karte ist zu groß für den Rand).
func _edge_point() -> Vector3:
	var p := _player_pos()
	p.y = maxf(p.y, 0.15)                  # steht der Spieler in der U-Bahn, kommt die Verstärkung oben an (Auftrag 62)
	var best := Vector3.ZERO
	var best_d := -1.0
	var start := cop_rng.randf() * TAU
	for k in 8:
		var a := start + TAU * float(k) / 8.0
		var q := NavPoints.closest(nav_map, WorldArea.clamped(p + Vector3(cos(a), 0.0, sin(a)) * CrimeBalance.REINFORCE_EDGE, 6.0))
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d > best_d and d > 30.0:
			best_d = d
			best = q
	if best_d < 0.0:
		best = NavPoints.closest(nav_map, WorldArea.clamped(p + Vector3(CrimeBalance.REINFORCE_EDGE, 0.0, 0.0), 6.0))
	return best


## Fahndung (Auftrag 55, System `wanted`): Die Streife geht zu `pos` und sucht dort `seconds` Sekunden lang.
func begin_search(pos: Vector3, seconds: float) -> void:
	search_pos = pos
	search_left = maxf(search_left, seconds)
	_searching = false


## Fahndung: ein Beamter steigt an `pos` aus einem Streifenwagen. Er gehört zur Verstärkung (geht nach dem Einsatz zurück und
## verschwindet), zählt für `all_cops` und die Verfolgung; mit `hold` bleibt er bei seinem Wagen (Straßensperre). Gibt null
## zurück, wenn ohne Navigationsnetz oder ohne Platz (`limit` Beamte insgesamt).
func add_officer_at(pos: Vector3, hold := false, limit := 99, kind := "beamter") -> Pedestrian:
	if nav_map == RID() or all_cops().size() >= limit:
		return null
	_wanted_serial += 1
	pos.y = maxf(pos.y, 0.15)              # auch wenn der Spieler in der U-Bahn steht (Auftrag 62)
	var p := NavPoints.closest(nav_map, pos)
	var o := _spawn_officer(9300 + _wanted_serial, p, "Wache%d" % _wanted_serial, kind)
	reinforcements.append(o)
	if hold:
		o.set_meta("block", true)
	elif chasing:
		o.go_to(NavPoints.closest_any(nav_map, _chase_point()), Balance.COP_CHASE_SPEED)
	return o


## Fahndung (Auftrag 56): Dieser Beamte steigt wieder in seinen Wagen; ab hier gibt ihm die Streife keine Aufträge mehr.
func let_go(o: Pedestrian) -> void:
	reinforcements.erase(o)
	for m in ["block", "line", "line_tries", "line_via"]:
		if o.has_meta(m):
			o.remove_meta(m)


## Das Einsteigen ist abgebrochen (der Täter ist wieder da): Er gehört wieder dazu.
func take_back(o: Pedestrian) -> void:
	if is_instance_valid(o) and not reinforcements.has(o):
		reinforcements.append(o)


## Der Spieler hat Beamte angegriffen, bedroht oder ihren Wagen genommen (Auftrag 56): Sie sind sofort bewaffnet und auf der Jagd, und
## sie rufen Verstärkung.
func attack_on_crew(seconds: float) -> void:
	hostile_left = maxf(hostile_left, seconds)
	_on_provoked()
	_chase_orders()
	request_reinforcements()


## Verstärkung geht zurück an den Rand und ist weg.
func dismiss_reinforcements() -> void:
	var list := reinforcements.duplicate()
	reinforcements.clear()
	for o in list:
		if not is_instance_valid(o):
			continue
		if _active(o):
			o.go_to(_edge_point(), Balance.COP_PATROL_SPEED * 3.0)
		var cop: Pedestrian = o
		var tour := int(o.get_meta("tour", 0))        # nur diesen Einsatz beenden: vielleicht ist er bis dahin schon im nächsten
		get_tree().create_timer(16.0).timeout.connect(func() -> void:
			if is_instance_valid(cop) and int(cop.get_meta("tour", 0)) == tour and cop.visible:
				reserve.give(cop))
