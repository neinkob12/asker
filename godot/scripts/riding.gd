class_name Riding
extends Node
## Fahrrad, E-Roller und Motorrad im Spiel: stellt fahrbare Zweiräder in die Welt (ersetzt die festen Fahrräder an Ständern und Wänden, dazu Roller
## und ein paar Motorräder daneben), steuert Auf- und Absteigen (E), Eingabe, Verfolgerkamera, Ton und Stürze. Das Fahrzeug selbst steht in `TwoWheeler`,
## die Haltung des Fahrers in `RidePose`.
##
## Steuerung: W treten bzw. Gas, Umschalt kräftiger treten, S bremsen, A und D lenken, Maus dreht die Kamera um das Fahrzeug,
## E steigt auf und ab. Bei hartem Aufprall (gegen Wand, Auto oder Passant ab `TwoWheeler.CRASH_SPEED`) stürzt der Fahrer:
## kurzes Absteigen ohne Schaden, das Fahrzeug liegt auf der Seite.

signal mounted_changed(wheeler: TwoWheeler)

const BIKES_NEAR_SPAWN := 10         # so viele feste Fahrräder werden fahrbar, die nächsten zuerst (Auftrag 63: alle zehn der Karte)
const SCOOTERS := 4                  # Roller daneben
const MOTORBIKES := 3                # und Motorräder
const MOTOR_PAINTS := [Color(0.55, 0.07, 0.05), Color(0.09, 0.1, 0.12), Color(0.16, 0.3, 0.24)]
const GRAB_SPEED := 2.5               # m/s: langsamer rutscht ein umgefallenes Rad schon zum Aufheben
const MOTOR_GEARS := [11.0, 17.5, 24.0, 32.0]      # m/s, bis zu denen ein Gang reicht (nur Klang)
const MOUNT_RANGE := 2.3
const MOUNT_CONE := 0.3              # cos des halben Winkels, in dem man hinsehen muss (nah dran geht es immer)
const CAM_DIST := 3.4
const CAM_HEIGHT := 1.35
const STAND_UP_TIME := 1.4           # nach einem Sturz so lange keine Eingabe

var main: Node
var player: Node3D
var world: Node
var hud: Node
var wheelers: Array[TwoWheeler] = []
var mounted: TwoWheeler = null
var hint := ""
var parked: Object                       # abgestellte Räder am Straßenrand (`nearest`, `take`), gesetzt vom System `obstacles`
var rider_look: Dictionary = {}
var cam: Camera3D
var show_wheelie: WheelieShow             # Anzeige, Hinweis und Bestleistung auf dem Hinterrad (Auftrag 66)
var _rig: Node3D
var _cam_yaw := 0.0
var _cam_rise := 0.0
var _cam_orbit := Vector2.ZERO
var _orbit_idle := 0.0
var _cam_blend := 1.0
var _blend_from := Vector3.ZERO
var _hum: AudioStreamPlayer
var _hum_kind := ""
var _wheeler_root: Node3D
var lift: BikeLift                       # hebt liegende Zweiräder auf (Auftrag 66)
var _battery_said := 1.0
var skid: SkidFx                         # Bremsspur, Reifenrauch, Quietschen


func setup(main_node: Node, player_node: Node3D, world_node: Node, hud_node: Node) -> void:
	main = main_node
	player = player_node
	world = world_node
	hud = hud_node
	rider_look = PersonLook.roll(4711, "civil")
	_wheeler_root = Node3D.new()
	_wheeler_root.name = "Zweiraeder"
	add_child(_wheeler_root)
	_rig = Node3D.new()
	_rig.top_level = true
	add_child(_rig)
	cam = Camera3D.new()
	cam.fov = 74.0
	cam.near = 0.08
	cam.far = 900.0
	_rig.add_child(cam)
	skid = SkidFx.new()
	skid.name = "Bremsspuren"
	add_child(skid)
	if BikeWheelie.ENABLED:
		show_wheelie = WheelieShow.new()
		add_child(show_wheelie)
		show_wheelie.setup(hud)
		Controls.add_key("wheelie", KEY_CTRL, "Strg halten  Aufs Hinterrad, mit S aufs Vorderrad (Zweirad)")
	lift = BikeLift.new()
	lift.name = "Aufheben"
	add_child(lift)
	lift.done.connect(_take)
	lift.armory = func() -> Variant:
		var crime: Variant = (main.get("systems") as Dictionary).get("crime") if main.get("systems") is Dictionary else null
		return crime.get("armory") if crime is Object and is_instance_valid(crime) else null
	_spawn_from_world()
	# Gänge des Fahrrads (riders2): Mausrad, Bild hoch/runter oder C/X
	if RidersBalance.GEARS_ON:
		Controls.add_key("gear_up", KEY_C, "C / Bild hoch / Mausrad  Gang höher (Fahrrad)")
		Controls.add_key("gear_down", KEY_X, "X / Bild runter / Mausrad  Gang tiefer (Fahrrad)")
	if RidersBalance.BELL_ON:
		Controls.add_key("bike_bell", KEY_B, "B  Klingeln (Fahrrad)", true)


# --- Aufstellen ---

## Die nächsten Fahrräder am Start (aus placement.json, Modell veh_bike) werden fahrbar: das feste Bild und sein Kollisionskasten
## verschwinden, an derselben Stelle steht ein `TwoWheeler`. Neben einige stellt sich ein Roller.
func _spawn_from_world() -> void:
	var placement: Dictionary = world.placement
	var sp: Dictionary = placement["spawn"]
	var spawn_pos: Vector3 = WorldBuilder.at(sp["x"], sp["y"], 0.0)
	var list: Array = []
	var index := 0
	for p in placement["props"]:
		if p["model"] == "veh_bike":
			list.append({"index": index, "p": p, "d": spawn_pos.distance_to(WorldBuilder.at(p["x"], p["y"], 0.0))})
			index += 1
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["d"] < b["d"])
	var props_root := world.get_node_or_null("Props")
	var mmi := props_root.get_node_or_null("veh_bike") as MultiMeshInstance3D if props_root != null else null
	var colliders := props_root.get_node_or_null("PropColliders") if props_root != null else null
	var count := 0
	for item in list:
		if count >= BIKES_NEAR_SPAWN:
			break
		var p: Dictionary = item["p"]
		var base_h: float = p.get("h", WorldBuilder.CURB)
		var pos := WorldBuilder.at(p["x"], p["y"], base_h + (0.012 if base_h > 0.0 else 0.0))
		var t := Transform3D(Basis(Vector3.UP, float(p["yaw"]) + PI * 0.5), pos)
		world.claimed["veh_bike:%d" % item["index"]] = true
		if mmi != null:
			mmi.multimesh.set_instance_transform(item["index"], Transform3D(Basis.from_scale(Vector3.ZERO), pos))
			_disable_collider(colliders, t, mmi.multimesh.mesh.get_aabb())
		var bike := _make_wheeler("bike", t)
		count += 1
		if count <= SCOOTERS:
			_place_scooter_next_to(bike)
	_spawn_motorbikes()


## Motorräder in der Nähe der Räder am Start, wo Platz ist.
func _spawn_motorbikes() -> void:
	var made := 0
	for bike: TwoWheeler in wheelers.duplicate():
		if made >= MOTORBIKES:
			return
		if bike.kind != "bike":
			continue
		for off: float in [1.9, -1.9, 2.8, -2.8, 3.8, -3.8]:
			var t := bike.global_transform
			t.origin += t.basis.x * off
			if not _free_for(t, Vector3(0.95, 0.9, 2.3)):
				continue
			_make_wheeler("motorbike", t, MOTOR_PAINTS[made % MOTOR_PAINTS.size()])
			made += 1
			break


func _disable_collider(colliders: Node, t: Transform3D, aabb: AABB) -> void:
	if colliders == null:
		return
	var want := t * (aabb.position + aabb.size * 0.5)
	for ch in colliders.find_children("*", "CollisionShape3D", true, false):       # Auftrag 56: je Zelle ein Körper
		var cs := ch as CollisionShape3D
		if cs != null and cs.position.distance_to(want) < 0.03:
			cs.disabled = true
			return


## Nimmt ein Rad auf, das aus dem Verkehr kam und nach einem Abwurf liegengeblieben ist (Auftrag 55, `riders`): ab jetzt kann man
## es aufsteigen wie jedes andere. `side` ≠ 0: es liegt auf dieser Seite (wie `TwoWheeler.lay_down`), 0: es steht.
func adopt(w: TwoWheeler, t: Transform3D, side: float) -> void:
	if w.get_parent() != null:
		w.get_parent().remove_child(w)
	_wheeler_root.add_child(w)
	w.global_transform = t
	w.clear_rider()
	w.collision_layer = 4
	w.collision_mask = TwoWheeler.MASK
	w.add_to_group("twowheelers")
	w.process_mode = Node.PROCESS_MODE_INHERIT
	w.set_physics_process(true)
	w.set_process(true)
	w.mounted = false
	w.speed = 0.0
	w.velocity = Vector3.ZERO
	w.model.rotation = Vector3.ZERO
	w.model.position = Vector3.ZERO
	w.fallen = 0.0
	if side != 0.0:
		w.lay_down(side)
	if not w.crashed.is_connected(_on_crashed):
		w.crashed.connect(_on_crashed.bind(w))
	wheelers.append(w)


## Nimmt ein Rad wieder weg (aufgeräumt, weit weg): nie das, auf dem der Spieler gerade sitzt.
func release(w: TwoWheeler) -> void:
	if w == mounted:
		return
	wheelers.erase(w)
	if is_instance_valid(w):
		w.queue_free()


func _make_wheeler(kind: String, t: Transform3D, color: Color = Color(0, 0, 0, 0), look := "") -> TwoWheeler:
	var w := TwoWheeler.new()
	_wheeler_root.add_child(w)
	w.setup(kind, color, look)
	w.global_transform = t
	w.crashed.connect(_on_crashed.bind(w))
	wheelers.append(w)
	return w


## Roller neben dem Fahrrad auf der freien Seite (Prüfung mit einer Form; sonst keiner).
func _place_scooter_next_to(bike: TwoWheeler) -> void:
	for side in [1.0, -1.0]:
		var t := bike.global_transform
		t.origin += t.basis.x * 0.95 * side
		if _free_for_scooter(t):
			_make_wheeler("scooter", t)
			return


func _free_for_scooter(t: Transform3D) -> bool:
	return _free_for(t, Vector3(0.7, 0.9, 1.5))


func _free_for(t: Transform3D, size: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = size
	q.shape = box
	q.transform = Transform3D(t.basis, t.origin + Vector3(0, 0.6, 0.1))
	q.collision_mask = TwoWheeler.MASK
	if not space.intersect_shape(q, 1).is_empty():
		return false
	# fester Boden darunter (Bordstein, Gehweg), kein Loch und keine Gleise
	var ray := PhysicsRayQueryParameters3D.create(t.origin + Vector3(0, 0.5, 0), t.origin + Vector3(0, -0.5, 0), 1)
	return not space.intersect_ray(ray).is_empty()


# --- Eingabe ---

func _unhandled_input(event: InputEvent) -> void:
	if main == null or not main.game_ready or main.menus.is_open() or main.busy_scene:
		return
	if mounted != null:
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_cam_orbit.x -= event.screen_relative.x * 0.004
			_cam_orbit.y = clampf(_cam_orbit.y + event.screen_relative.y * 0.003, -0.4, 0.7)
			_orbit_idle = 0.0
		if event.is_action_pressed("interact"):
			dismount()
		elif RidersBalance.BELL_ON and event.is_action_pressed("bike_bell"):
			ring_bell()
		elif RidersBalance.GEARS_ON and mounted.has_gears():
			var d := 0
			if event.is_action_pressed("gear_up") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_PAGEUP):
				d = 1
			elif event.is_action_pressed("gear_down") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_PAGEDOWN):
				d = -1
			elif event is InputEventMouseButton and event.pressed:
				if event.button_index == MOUSE_BUTTON_WHEEL_UP:
					d = 1
				elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
					d = -1
			if d != 0:
				shift_gear(d)
		return
	if event.is_action_pressed("interact") and hint != "" and player.active and player.can_act():
		use(reachable())


## Was E zu Fuß gerade nehmen würde (Auftrag 63): ein fahrbares Rad, ein abgestelltes am Straßenrand (`parked`, System `obstacles`), ein
## gerade umgefallenes oder ein Fahrer, der vorbeifährt. {"what", "node" oder "parked", "hint"}, leer = nichts in Reichweite.
func reachable() -> Dictionary:
	if player == null or not player.active:
		return {}
	var out := {}
	var best := INF
	var w := nearest_mountable()
	if w != null:
		best = _flat_dist(w.global_position)
		out = {"what": "wheeler", "node": w, "hint": _hint_for(w)}
	if parked != null and is_instance_valid(parked):
		var p: Dictionary = parked.nearest(player, MOUNT_RANGE, MOUNT_CONE)
		if not p.is_empty() and float(p["d"]) < best:
			best = float(p["d"])
			out = {"what": "parked", "parked": p, "hint": "E  %s klauen" % TwoWheeler.SPECS[p["kind"]]["title"]}
	for n in get_tree().get_nodes_in_group("fallen_bikes"):
		var b := n as FallenBike
		if b == null or b.is_settled or b.parked or b.linear_velocity.length() > GRAB_SPEED or b.age < 0.35 or not in_reach(b.global_position):
			continue
		if _flat_dist(b.global_position) < best:
			best = _flat_dist(b.global_position)
			out = {"what": "fallen", "node": b, "hint": "E  %s aufheben" % TwoWheeler.SPECS[b.kind]["title"]}
	if out.is_empty():
		var h := get_tree().get_first_node_in_group("riders_handler")
		if h != null and h.has_method("rider_in_reach"):
			var body: Node = h.call("rider_in_reach", player)
			if body != null:
				return {"what": "rider", "node": body, "handler": h, "hint": String(h.call("hint_for", body, player))}
	return out


func _hint_for(w: TwoWheeler) -> String:
	if w.fallen > 0.0:
		return "E  %s aufheben" % w.spec["title"]
	return "E  Aufsteigen" if w.has_meta("own") else "E  %s klauen" % w.spec["title"]


func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()


func in_reach(p: Vector3) -> bool:
	var to := p - player.global_position
	if absf(to.y) > 1.5:
		return false
	to.y = 0.0
	var d := to.length()
	var fwd := -player.global_transform.basis.z
	return d <= MOUNT_RANGE and (d <= 1.1 or Vector3(fwd.x, 0, fwd.z).normalized().dot(to / d) >= MOUNT_CONE)


func use(t: Dictionary) -> void:
	match String(t.get("what", "")):
		"wheeler":
			_take(t["node"])
		"parked":
			var w: TwoWheeler = parked.take(t["parked"])
			if w != null:
				_take(w)
		"fallen":
			var b: FallenBike = t["node"]
			var two := b.two
			b.is_settled = true
			b.settled.emit(b)
			if two != null and wheelers.has(two):
				_take(two)
		"rider":
			(t["handler"] as Node).call("pull_rider", t["node"], player)


## Aufsteigen. Ein fremdes Rad ist Diebstahl: Wer es sieht, meldet es (Ereignis `crime` `bike_theft`), danach gehört es dir.
func _take(w: TwoWheeler) -> void:
	if w.fallen > 0.0 and lift.start(w, player):
		return                                                   # erst aufheben, dann meldet sich `BikeLift.done` hier wieder
	var stolen := not w.has_meta("own")
	mount(w)
	if mounted != w:
		return
	w.set_meta("own", true)
	if stolen:
		Events.send("bike_stolen", {"bike": w, "kind": w.kind, "pos": w.global_position})
		Events.send("crime", {"kind": "bike_theft", "pos": w.global_position, "severity": 20})


func nearest_mountable() -> TwoWheeler:
	if player == null or not player.active:
		return null
	var best: TwoWheeler = null
	var best_d := MOUNT_RANGE
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	for w in wheelers:
		if not is_instance_valid(w):
			continue
		var to := w.global_position - player.global_position
		to.y = 0.0
		var d := to.length()
		if d > best_d:
			continue
		if d > 1.1 and fwd.dot(to / d) < MOUNT_CONE:
			continue
		best = w
		best_d = d
	return best


func mount(w: TwoWheeler) -> void:
	if mounted != null:
		return
	if w.get_parent() is FallenBike:                  # rutscht noch als Starrkörper: erst wieder ein Rad daraus machen
		var b := w.get_parent() as FallenBike
		b.is_settled = true
		b.settled.emit(b)
	if w.rider == null:
		w.set_rider(rider_look)
	if w.fallen > 0.0:
		w.stand_up()
	mounted = w
	w.set_mounted(true)
	w.auto_gear = w.has_gears()
	w.battery()
	_battery_said = w.charge if w.has_battery() else 1.0
	player.set_active(false)
	player.global_position = w.global_position
	_blend_from = player.camera.global_position
	_cam_blend = 0.0
	_cam_yaw = w.rotation.y
	_cam_orbit = Vector2.ZERO
	_place_camera(1.0)
	cam.make_current()
	Sfx.play("cloth", -4.0)
	_start_hum(w)
	hint = ""
	if show_wheelie != null:
		show_wheelie.mounted()
	mounted_changed.emit(w)


## Absteigen auf freiem Boden neben dem Fahrzeug. Gibt zurück, wo der Spieler steht.
func dismount(stand_up_time := 0.0) -> Vector3:
	if mounted == null:
		return Vector3.INF
	var w := mounted
	mounted = null
	w.input_throttle = 0.0
	w.input_steer = 0.0
	w.set_mounted(false)
	w.settle()
	var spot := find_free_spot(w)
	player.global_position = spot + Vector3(0, 0.1, 0)
	player.rotation.y = w.rotation.y
	player.pitch = 0.15
	player.head.rotation.x = player.pitch
	player.set_active(true)
	if stand_up_time > 0.0:
		player.begin_stand_up(stand_up_time)
	_stop_hum()
	Sfx.play("cloth", -6.0)
	if show_wheelie != null:
		show_wheelie.gone()
	mounted_changed.emit(null)
	return spot


## Ein Platz neben dem Fahrzeug, an dem die Spielerkapsel frei steht und Boden darunter ist.
func find_free_spot(w: TwoWheeler) -> Vector3:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.76
	# Auftrag 55 (riders3): zwölf Richtungen (Seiten zuerst, dann vorn und hinten), fünf Abstände bis 3,8 m: Ein Mast, Pfosten,
	# Baum oder Auto neben dem Rad nimmt nie alle Plätze weg.
	var candidates: Array[Vector3] = []
	var dirs: Array[Vector3] = []
	for a in [90, 270, 60, 300, 120, 240, 0, 180, 30, 330, 150, 210]:
		dirs.append(Vector3(sin(deg_to_rad(a)), 0.0, cos(deg_to_rad(a))))
	for r in [0.95, 1.4, 2.0, 2.8, 3.8]:
		for d in dirs:
			candidates.append(w.global_transform * (d * r))
	for pos in candidates:
		var ray := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 1.0, 0), pos + Vector3(0, -1.0, 0), 1)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			continue
		var ground: Vector3 = hit["position"]
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cap
		q.transform = Transform3D(Basis.IDENTITY, ground + Vector3(0, 0.95, 0))
		q.collision_mask = TwoWheeler.MASK
		q.exclude = [w.get_rid(), player.get_rid()]
		if space.intersect_shape(q, 1).is_empty():
			return ground
	return w.global_position + Vector3(0, 0.3, 0)


## Ohne Sturz absteigen (Tod, Festnahme, Menüs).
func force_dismount() -> void:
	if mounted != null:
		dismount()


## Der Spieler sitzt plötzlich nicht mehr drauf (Auftrag 66, `ImpactSystem`): kein Absteigen, sein Körper fliegt schon.
func eject() -> TwoWheeler:
	var w := mounted
	if w == null:
		return null
	mounted = null
	w.input_throttle = 0.0
	w.input_steer = 0.0
	w.set_mounted(false)
	w.speed = 0.0
	w.lean = 0.0
	_stop_hum()
	if show_wheelie != null:
		show_wheelie.gone()
	mounted_changed.emit(null)
	return w


## Gibt ein Rad ab, das als Starrkörper weiterfliegt (`RidersSystem.drop_bike`); `adopt` nimmt es wieder auf.
func lend(w: TwoWheeler) -> void:
	wheelers.erase(w)
	if w.get_parent() != null:
		w.get_parent().remove_child(w)


func _on_crashed(impact: float, collider: Object, w: TwoWheeler) -> void:
	if mounted != w:
		return
	var why := w.wheelie.failed
	if show_wheelie != null:
		show_wheelie.crashed(w)
	# Auftrag 66: Jemanden anfahren und selbst stürzen rechnet `ImpactSystem`, gleich für alle
	var hits := get_tree().get_first_node_in_group("impact_player")
	if hits != null and collider is Pedestrian and hits.bike_meets(collider, w):
		return
	if hits != null and hits.can_throw_player():
		var lost := -1.0
		if collider is Node3D and not collider is Pedestrian:
			lost = hits.bike_hits(collider, w, impact)
		if lost >= 0.0 and lost <= ImpactBalance.BIKE_UPRIGHT[w.kind]:
			w.speed = maxf(w.speed - lost, 0.0)               # die schwere Maschine schluckt es und wackelt nur
			w.lean += 0.2 if randf() < 0.5 else -0.2
			return
		# Weggerutscht oder überschlagen (nichts im Weg) ist milder als ein Aufprall mit demselben Tempo
		var hard := (impact if lost < 0.0 else lost + 2.0) if collider != null else minf(3.0 + impact * 0.35, 12.0)
		var run := w.hit_velocity if collider != null else w.travel_dir() * w.speed * (0.7 if why == "loop" else 1.0)
		if hits.player_crashes(run, hard, collider if lost < 0.0 else null, w.hit_normal if collider != null else Vector3.ZERO, why):
			if hud != null and not GameState.down:
				hud.toast({"loop": "Nach hinten übergeschlagen.", "nose": "Über den Lenker."}.get(why, "Gestürzt."), "warn")
			return
	if hits == null and collider is Node and (collider as Node).is_in_group("pedestrians") and collider.has_method("take_hit"):
		var dir := w.travel_dir()
		dir.y = 0.2
		collider.take_hit(dir.normalized(), clampf(w.speed * 1.8, 6.0, 45.0) if w.kind == "motorbike" else 6.0, w.global_position)
	var side := 1.0 if w.lean >= 0.0 else -1.0
	var slip := w.travel_dir() * w.speed * 0.6          # das Rad rutscht noch ein Stück (Auftrag 55)
	dismount(STAND_UP_TIME)
	w.tip_over(side)
	w.skid(slip)
	player.damage_shake = 1.0
	Sfx.play("hit", -4.0)
	Sfx.play("land", -2.0)
	if hud != null:
		hud.toast("Gestürzt.", "warn")


## Ein Fahrzeug hat den Spieler auf dem Rad getroffen (Auftrag 55, vom Verkehr gerufen): Er fliegt vom Rad, das Rad rutscht in
## Stoßrichtung weiter und bleibt liegen, der Spieler braucht einen Moment zum Aufstehen. `vel`: Tempo des Fahrzeugs (m/s).
func throw_rider(vel: Vector3, _damage := 0.0) -> void:
	if mounted == null or not RidersBalance.ENABLED or not RidersBalance.PLAYER_THROWN_ON:
		return
	# Ohne das System `riders` (Schalter `--systems=`, `riders=0`) bleibt der Verkehr, wie er war: kein Abwurf
	if not is_inside_tree() or get_tree().get_first_node_in_group("riders_handler") == null:
		return
	var dir := Vector3(vel.x, 0.0, vel.z)
	if dir.length() < RidersBalance.THROWN_MIN_SPEED:
		return
	var w := mounted
	var side := 1.0 if dir.dot(w.global_transform.basis.x) < 0.0 else -1.0
	dismount(RidersBalance.THROWN_STAND_UP)
	w.tip_over(side)
	w.skid(dir * 0.8)
	player.velocity = dir * RidersBalance.THROWN_PUSH + Vector3(0, RidersBalance.THROWN_UP, 0)
	player.damage_shake = 1.0
	Sfx.play("hit", -2.0)
	Sfx.play("land", -2.0)
	if hud != null:
		hud.toast("Vom Motorrad gerissen." if w.kind == "motorbike" else "Vom Rad gerissen.", "warn")
	Events.send("player_thrown_from_bike", {"pos": w.global_position, "speed": dir.length()})


# --- Takt ---

func _physics_process(delta: float) -> void:
	if main == null:
		return
	if mounted != null:
		var blocked: bool = main.menus.is_open() or main.busy_scene or GameState.down
		var w := mounted
		w.input_throttle = 0.0 if blocked else Input.get_axis("move_back", "move_forward")
		w.input_steer = 0.0 if blocked else Input.get_axis("move_right", "move_left")
		w.input_boost = (not blocked) and Input.is_action_pressed("sprint")
		w.input_hand = (not blocked) and Input.is_action_pressed("jump")
		w.input_wheelie = (not blocked) and show_wheelie != null and Input.is_action_pressed("wheelie")
		w.step(delta)
		if skid != null:
			skid.follow(w if mounted == w else null, delta, Sfx.enabled)
		if mounted == w and show_wheelie != null:
			show_wheelie.follow(w, delta)
		if mounted == w:
			player.global_position = w.global_position        # Spielstand, Streife und Kunden sehen den Spieler am Fahrzeug
			player.rotation.y = w.rotation.y
			_place_camera(delta)
			_update_hum(w)
			_watch_battery(w)
			_update_squeal(w, delta)
		hint = ""
		return
	if skid != null:
		skid.follow(null, delta, Sfx.enabled)
	# zu Fuß: in der Nähe eines Zweirads den Hinweis zeigen (nur, wenn nichts anderes anvisiert ist)
	hint = ""
	if player != null and player.active and player.can_act() and player.focus_target == null and not main.menus.is_open():
		hint = String(reachable().get("hint", ""))


## Sagt einmal, wenn der Akku schwach wird, und einmal, wenn er leer ist.
func _watch_battery(w: TwoWheeler) -> void:
	if not w.has_battery() or hud == null:
		return
	for step: Array in [[TwoWheeler.BATTERY_WEAK, "Akku fast leer."], [0.0, "Akku leer. Weiter geht es nur noch mit dem Fuß."]]:
		if _battery_said > float(step[0]) and w.charge <= float(step[0]):
			hud.toast(step[1], "warn")
	_battery_said = w.charge


## Schaltet das Rad des Spielers um d Gänge (±1). Gibt den neuen Gang zurück, 0 ohne Fahrrad.
func shift_gear(d: int) -> int:
	if mounted == null or not mounted.has_gears():
		return 0
	var before := mounted.gear
	var g := mounted.shift_gear(d)
	if g != before:
		Sfx.play("cloth", -14.0)
	return g


## Fahrradklingel (B): ein heller Doppelton; Passanten vor dir im Kegel zucken zusammen und sehen her. Gibt zurück, wie viele es gehört
## haben. Der Roller hat keine Klingel.
func ring_bell() -> int:
	if mounted == null or mounted.kind != "bike" or not RidersBalance.BELL_ON:
		return -1
	var now := Time.get_ticks_msec()
	if now - _bell_ms < int(RidersBalance.BELL_COOLDOWN * 1000.0):
		return -1
	_bell_ms = now
	var pl := AudioStreamPlayer3D.new()
	pl.stream = _bell_stream()
	pl.unit_size = 14.0
	pl.max_distance = 60.0
	pl.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	mounted.add_child(pl)
	pl.position = Vector3(0, 1.0, -0.5)
	pl.finished.connect(pl.queue_free)
	if Sfx.enabled:
		pl.play()
	else:
		pl.queue_free()          # ohne Ton kommt nie `finished`: sonst bliebe der Player am Rad hängen
	var heard := 0
	var fwd := -mounted.global_transform.basis.z
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Node3D
		if ped == null or ped.global_position.distance_to(mounted.global_position) > RidersBalance.BELL_RANGE:
			continue
		var to := ped.global_position - mounted.global_position
		to.y = 0.0
		if to.length() > 1.0 and fwd.dot(to.normalized()) < RidersBalance.BELL_CONE:
			continue
		var fl: Object = ped.get("figure_life")
		if fl != null and fl.has_method("startle_now"):
			fl.call("startle_now")
		heard += 1
	Events.send("bike_bell", {"pos": mounted.global_position, "heard": heard})
	return heard


## Bremsquietschen (riders3): nur Fahrrad, nur beim Bremsen aus hohem Tempo, leise und mit Pause; Lautstärke wächst mit dem Tempo.
var _squeal_cd := 0.0
static var _squeal_wav: AudioStreamWAV


func _update_squeal(w: TwoWheeler, delta: float) -> void:
	_squeal_cd = maxf(_squeal_cd - delta, 0.0)
	if not RidersBalance.SQUEAL_ON or w.kind != "bike" or _squeal_cd > 0.0:
		return
	if w.input_throttle >= -0.5 or w.speed < RidersBalance.SQUEAL_MIN_SPEED:
		return
	_squeal_cd = RidersBalance.SQUEAL_COOLDOWN
	if not Sfx.enabled:
		return
	var pl := AudioStreamPlayer3D.new()
	pl.stream = _squeal_stream()
	pl.unit_size = 8.0
	pl.max_distance = 40.0
	pl.volume_db = -14.0 + clampf((w.speed - RidersBalance.SQUEAL_MIN_SPEED) * 1.2, 0.0, 6.0)
	pl.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	w.add_child(pl)
	pl.position = Vector3(0, 0.5, -0.4)
	pl.finished.connect(pl.queue_free)
	pl.play()


static func _squeal_stream() -> AudioStreamWAV:
	if _squeal_wav != null:
		return _squeal_wav
	var rate := 22050
	var n := int(rate * 0.42)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5521
	var phase := 0.0
	for i in n:
		var t := float(i) / float(rate)
		# Reifenpfeifen: ein hoher Ton mit leichtem Wackeln, dazu ein wenig Rauschen, sanft ein- und ausgeblendet
		var f := 3100.0 + 260.0 * sin(TAU * 11.0 * t) - 380.0 * t
		phase += TAU * f / float(rate)
		var env := minf(t / 0.05, 1.0) * clampf((0.42 - t) / 0.16, 0.0, 1.0)
		var v := (sin(phase) * 0.55 + sin(phase * 2.01) * 0.12 + rng.randf_range(-1.0, 1.0) * 0.18) * env
		var sm := int(clampf(v * 0.5, -1.0, 1.0) * 12000.0)
		data[i * 2] = sm & 0xFF
		data[i * 2 + 1] = (sm >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	_squeal_wav = wav
	return wav


var _bell_ms := -100000
static var _bell_wav: AudioStreamWAV


static func _bell_stream() -> AudioStreamWAV:
	if _bell_wav != null:
		return _bell_wav
	var rate := 22050
	var n := int(rate * 0.55)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		# zwei Schläge der Glocke (0 und 0,17 s), je mit schnellem Abklingen und zwei Obertönen
		var v := 0.0
		for hit in [0.0, 0.17]:
			if t >= hit:
				var u: float = t - hit
				var env := exp(-u * 9.0)
				v += env * (sin(TAU * 2350.0 * u) * 0.6 + sin(TAU * 3900.0 * u) * 0.25 + sin(TAU * 5600.0 * u) * 0.1)
		var sm := int(clampf(v * 0.5, -1.0, 1.0) * 14000.0)
		data[i * 2] = sm & 0xFF
		data[i * 2 + 1] = (sm >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	_bell_wav = wav
	return wav


func speed_text() -> String:
	if mounted == null:
		return ""
	var kmh := int(round(mounted.speed * 3.6))
	if mounted.has_gears():
		return "Gang %d/%d   %d km/h" % [mounted.gear, TwoWheeler.GEARS.size(), kmh]
	if mounted.has_battery():
		return "Akku %d   %d km/h" % [ceili(mounted.battery() * 100.0), kmh]
	return "%d km/h" % kmh


func _place_camera(delta: float) -> void:
	var w := mounted
	if w == null:
		return
	_orbit_idle += delta
	if _orbit_idle > 1.5:
		_cam_orbit = _cam_orbit.lerp(Vector2.ZERO, clampf(delta * 2.5, 0.0, 1.0))
	# Im Drift sieht die Kamera eher dorthin, wohin es geht: Man sieht die Maschine quer stehen und weiß trotzdem, wo man landet
	_cam_yaw = lerp_angle(_cam_yaw, w.rotation.y - w.drift.angle * 0.65, clampf(delta * (4.0 if w.speed > 0.5 else 1.2), 0.0, 1.0))
	var yaw := _cam_yaw + _cam_orbit.x
	var pitch := 0.2 + _cam_orbit.y
	var rise := w.wheelie.share() * HandMotion.amount()             # auf dem Hinterrad: etwas tiefer und weiter weg, damit man den Winkel sieht
	_cam_rise = lerpf(_cam_rise, rise, clampf(delta * 4.0, 0.0, 1.0))
	pitch -= 0.09 * _cam_rise
	yaw += 0.42 * _cam_rise                              # und etwas von der Seite: von hinten ist der Winkel nicht zu sehen
	var target := w.global_position + Vector3(0, CAM_HEIGHT + 0.18 * _cam_rise, 0)
	var dir := Vector3(sin(yaw), 0, cos(yaw))
	var dist := CAM_DIST + (0.6 + w.speed * 0.02 if w.kind == "motorbike" else 0.0) + 0.6 * _cam_rise
	var want := target + dir * dist * cos(pitch) + Vector3(0, dist * sin(pitch) + 0.3, 0)
	var space: PhysicsDirectSpaceState3D = w.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(target, want, 1)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		want = (hit["position"] as Vector3).lerp(target, 0.08)
	if _cam_blend < 1.0:
		_cam_blend = minf(_cam_blend + delta / 0.45, 1.0)
		var k := smoothstep(0.0, 1.0, _cam_blend)
		want = _blend_from.lerp(want, k)
	_rig.global_position = want
	_rig.look_at(target + Vector3(0, 0.15, 0), Vector3.UP)
	cam.fov = lerpf(cam.fov, 74.0 + clampf(w.speed * 0.9, 0.0, 8.0), clampf(delta * 3.0, 0.0, 1.0))


# --- Ton: leises Surren (Roller) und Reifenrauschen, gerechnet als kurze Schleife ---

func _start_hum(w: TwoWheeler) -> void:
	_stop_hum()
	_hum = AudioStreamPlayer.new()
	_hum.stream = _motor_loop() if w.kind in ["motorbike", "moped"] else _make_loop(w.kind)
	_hum.volume_db = -60.0
	_hum.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	add_child(_hum)
	_hum.play()
	_hum_kind = w.kind


func _stop_hum() -> void:
	if _hum != null:
		_hum.queue_free()
		_hum = null


func _update_hum(w: TwoWheeler) -> void:
	if _hum == null:
		return
	var k := clampf(w.speed / float(w.spec["max_speed"]), 0.0, 1.0)
	if not Sfx.enabled:
		_hum.volume_db = -80.0
		return
	if w.kind == "moped":
		# Automatik: gleich hoch, dann fast gleichbleibend, dünner und höher als das Motorrad
		_hum.pitch_scale = lerpf(_hum.pitch_scale, 1.35 + 0.75 * maxf(w.input_throttle, 0.0) * minf(w.speed / 3.0, 1.0) + 0.45 * k, 0.12)
		_hum.volume_db = lerpf(_hum.volume_db, -24.0 + 5.0 * maxf(w.input_throttle, 0.0), 0.25)
	elif w.kind == "motorbike":
		# Drehzahl aus gedachten Gängen: steigt im Gang, fällt beim Hochschalten
		var low := 0.0
		var rpm := 1.0
		for top: float in MOTOR_GEARS:
			if w.speed <= top:
				rpm = (w.speed - low * 0.55) / (top - low * 0.55)
				break
			low = top
		_hum.pitch_scale = lerpf(_hum.pitch_scale, 0.95 + clampf(rpm, 0.0, 1.0) * 1.55, 0.18)
		_hum.volume_db = lerpf(_hum.volume_db, -21.0 + 5.0 * maxf(w.input_throttle, 0.0) + 3.0 * clampf(rpm, 0.0, 1.0), 0.25)
		if w.drift.spin > 5.0:                 # durchdrehendes Rad: der Motor dreht hoch
			_hum.pitch_scale = lerpf(_hum.pitch_scale, 2.5, 0.15)
	elif w.kind == "scooter":
		_hum.volume_db = lerpf(-46.0, -24.0, k) if w.speed > 0.05 else -60.0
		_hum.pitch_scale = 0.7 + k * 1.1
	else:
		_hum.volume_db = lerpf(-52.0, -30.0, k) if w.speed > 0.2 else -60.0
		_hum.pitch_scale = 0.9 + k * 0.4


static var _loops: Dictionary = {}


## Motorton: die Schleife der Autos, höher gespielt. Fehlt sie, das Surren des Rollers.
static func _motor_loop() -> AudioStreamWAV:
	if _loops.has("motorbike"):
		return _loops["motorbike"]
	var path := "res://assets/audio/traffic/engine.wav"
	if not ResourceLoader.exists(path):
		return _make_loop("scooter")
	var s := (load(path) as AudioStreamWAV).duplicate() as AudioStreamWAV
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.data.size() / 2.0)
	_loops["motorbike"] = s
	return s


## Eine Sekunde, ganze Schwingungen: Roller = tiefer Ton mit Obertönen, Rad = gefiltertes Rauschen.
static func _make_loop(kind: String) -> AudioStreamWAV:
	if _loops.has(kind):
		return _loops[kind]
	var rate := 22050
	var n := rate
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var low := 0.0
	for i in n:
		var t := float(i) / float(rate)
		var v := 0.0
		if kind == "scooter":
			v = 0.6 * sin(TAU * 96.0 * t) + 0.25 * sin(TAU * 192.0 * t) + 0.12 * sin(TAU * 288.0 * t) + 0.06 * sin(TAU * 480.0 * t)
		else:
			low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.12)
			v = low * 1.8
		var s := int(clampf(v, -1.0, 1.0) * 9000.0)
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	_loops[kind] = wav
	return wav
