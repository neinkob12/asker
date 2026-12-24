class_name PhysProps
extends Node3D
## Bewegliche Gegenstände auf der Straße: Mülltonnen, Abfalleimer, Stühle, Tische, Fahrräder, Pflanzkübel (aus den Möbeln
## der Welt) und dazu Getränkekästen, Flaschen, Pylonen und Aufsteller (im Code erzeugt).
##
## Jeder Gegenstand ist ein `RigidBody3D` mit Masse, Reibung und eigener Form, der schläft, bis ihn etwas berührt. Damit die Zahl
## der Körper (und der Draw Calls) klein bleibt, gibt es sie nur im Umkreis des Spielers (`Balance.PROP_ACTIVATE_RADIUS`):
## weiter weg steht das Möbel als Instanz im MultiMesh der Welt (Möbel) oder als Datensatz (erzeugte Dinge). Wer weit weg
## liegt und schläft, wird wieder zur Instanz an seiner neuen Stelle, so bleibt Umgeworfenes liegen.
##
## Ebenen: Gegenstände liegen auf 32, sehen Welt (1), Fahrzeuge (4), Ragdoll-Knochen (16) und einander (32).
## Der Spieler (Ebene 2) schiebt sie über `push`, die Fäuste über `kick`; Fahrzeuge schieben sie von selbst.

const LAYER := 32
const MASK := 1 | 4 | 16 | 32
## Frei stehende Dinge. Der Abfalleimer („litter“) sitzt auf einem Pfosten im Boden und ist deshalb fest (kippte sonst als Ganzes um).
const FROM_WORLD := ["bin240", "chair", "table", "veh_bike", "planter", "planter2"]
## Glasfarben (hell genug, dass Flaschen abends keine schwarze Silhouette werden) und Etikett
const BOTTLE_COLORS: Array[Color] = ItemLook.BOTTLE_COLORS
const BOTTLE_LABEL := Color(0.86, 0.8, 0.62)
const MAX_ACTIVATIONS_PER_TICK := 10
const TICK := 0.25

static var _meshes: Dictionary = {}
static var _bottle_mats: Array = []
static var _sound_budget := 0
static var _sound_second := 0

var world: WorldBuilder
var focus_fn: Callable
var speed_fn: Callable                # Tempo des Spielers (m/s), gesetzt von `main`; fehlt es, gilt 0
var entries: Array = []
var active_count := 0
var fronts: ShopFronts                # Ladenfronten mit Stühlen, Tischen, Obstkisten (Auftrag 56); null ohne die Datei
var front_entries: Array = []         # ihre Stühle und Tische einzeln, dieselben Einträge je Tisch in `_front_sets`
var _front_sets: Array = []
var _clock := 0.0
var _last_speed := 0.0
var _shape_cache: Dictionary = {}
var _phys_mats: Dictionary = {}
var _jolts: Array = []                # parkende Autos, die gerade ruckeln (Auftrag 55)


## Ein Körper mit Aufprall-Messung (für Ton und Prüfskripte).
class PropBody:
	extends RigidBody3D
	var kind := ""
	var com := Vector3.ZERO           # Schwerpunkt im Körperraum
	var height := 0.5                 # Höhe der Form (niedrige Dinge kippen beim Anrempeln nicht)
	var last_impact := 0.0            # größte Geschwindigkeitsänderung durch einen Stoß seit dem letzten Zurücksetzen
	var last_sound_ms := 0
	var rest_time := 0.0              # Sekunden, die der Körper schon (fast) still liegt
	var _prev_v := Vector3.ZERO

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		var v := state.linear_velocity
		# Auftrag 55: nie ins Unendliche (Geschwindigkeitsgrenze) und Schlaf nach kurzer Ruhe (spart Leistung)
		if v.length() > PhysicsBalance.PROP_MAX_SPEED:
			v = v.limit_length(PhysicsBalance.PROP_MAX_SPEED)
			state.linear_velocity = v
		if PhysicsBalance.PROP_SLEEP_ENABLED:
			if v.length() < PhysicsBalance.PROP_REST_SPEED and state.angular_velocity.length() < PhysicsBalance.PROP_REST_SPIN and state.get_contact_count() > 0:
				rest_time += state.step
				if rest_time >= PhysicsBalance.PROP_REST_TIME:
					state.linear_velocity = Vector3.ZERO
					state.angular_velocity = Vector3.ZERO
					state.sleeping = true
			else:
				rest_time = 0.0
		if state.get_contact_count() > 0:
			var dv := (v - _prev_v).length()
			if dv > last_impact:
				last_impact = dv
			if dv > Balance.PROP_SOUND_MIN_IMPACT:
				PhysProps.play_impact(self, dv)
		_prev_v = v


static func is_physical(model: String) -> bool:
	return FROM_WORLD.has(model)


func setup(w: WorldBuilder, kiosk: Node3D, focus: Callable) -> void:
	world = w
	focus_fn = focus
	for src in w.phys_sources:
		var mesh: Mesh = src["mesh"]
		var aabb: AABB = src["aabb"]
		_meshes[src["model"]] = {"mesh": mesh, "aabb": aabb}
		var xfs: Array = src["xfs"]
		for i in xfs.size():
			# Fahrräder am Start gehören den Zweirädern (`Riding`): ein Körper am selben Ort würde im Kollisionskasten des Fahrrads
			# entstehen und hochgeschleudert (Fehlerrunde)
			var claimed: bool = w.claimed.has("%s:%d" % [src["model"], i])
			entries.append({"kind": src["model"], "xf": xfs[i], "mm": src["mm"], "idx": i, "body": null, "gen": false, "dead": claimed})
	# Auftrag 56: Stuhl und Tisch hängen nicht mehr an der Karte, sie stehen vor den Lokalen (`ShopFronts`)
	for model in ["chair", "table", "fruitcrate"]:
		if not _meshes.has(model):
			var m := FrontModels.mesh(model)
			_meshes[model] = {"mesh": m, "aabb": m.get_aabb(), "front": true}
	_add_front_pieces()
	_register_furniture("cone")
	_register_furniture("aframe")
	_scatter_generated(kiosk)
	set_physics_process(true)
	Events.on("parked_car_hit", _on_parked_hit)


# --- Stühle, Tische und Obstkisten vor den Lokalen (Auftrag 56) ---
#
# Sie stecken im zusammengefassten Netz der Ladenfronten. Erst in Reichweite (`FRONT_REACH`, im Auto weiter) macht der Takt
# daraus Körper und blendet die Stelle im Netz aus. Was unberührt blieb, wird gleich wieder zum Bild, was verrückt wurde, bleibt als
# schlichtes Bild ohne Körper liegen, bis wieder jemand kommt. Wo jemand sitzt, bleibt alles fest.

func _add_front_pieces() -> void:
	fronts = get_tree().get_first_node_in_group(ShopFronts.GROUP) as ShopFronts
	if fronts == null:
		return
	for p in fronts.pieces:
		if int(p["seat"]) < 0:
			_front_sets.append({"at": (p["xf"] as Transform3D).origin, "entries": [], "busy": false})       # der Tisch kommt vor seinen Stühlen
		var e := {"kind": p["kind"], "xf": p["xf"], "body": null, "front": p, "still": null}
		(_front_sets[-1]["entries"] as Array).append(e)
		front_entries.append(e)


func _tick_front(e: Dictionary, f: Vector3, reach: float, rush := false) -> bool:
	var p: Dictionary = e["front"]
	if e.has("gone"):
		return false
	var raw: Variant = e["body"]
	if raw != null and not is_instance_valid(raw):
		e["body"] = null                         # jemand anderes hat den Körper weggeräumt: Der Platz bleibt leer
		e["gone"] = true
		active_count -= 1
		return false
	var body: PropBody = raw
	if body == null:
		if _flat_d2(f, (e["xf"] as Transform3D).origin) > reach * reach or (active_count >= Balance.PROP_MAX_ACTIVE and not rush) or not fronts.piece_ready(p):
			return false
		if not bool(p["hidden"]) and fronts.piece_occupied(p):
			return false
		if not bool(p["hidden"]) and _front_blocked(e):
			return false
		var xf: Transform3D = e["xf"]
		body = make_body(e["kind"], xf, int(p["variant"]))
		body.sleeping = true
		body.collision_mask = _front_mask()
		if e["kind"] == "table" and not bool(p["hidden"]):
			body.collision_layer = 1 | LAYER         # am alten Platz hält der Tisch Passanten auf wie sein Kasten im festen Bild
		e["body"] = body
		if e["still"] != null:
			(e["still"] as Node).queue_free()
			e["still"] = null
		else:
			fronts.hide_piece(p, true)
		active_count += 1
		PhysBudget.props = active_count
		return true
	if body.has_meta("carried"):
		return false
	if body.global_position.y < PhysicsBalance.PROP_KILL_Y:
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.global_transform = e["xf"]              # durch den Boden gefallen
		body.sleeping = true
		return false
	var home: Transform3D = p["xf"]
	var at_home := body.global_position.distance_to(home.origin) < 0.04 and body.global_basis.y.y > 0.995 and body.global_basis.z.dot(home.basis.z) > 0.995
	if not body.has_node("Wurftreffer"):        # im Flug bestimmt `ThrowHit` die Maske (Passanten zählen dann)
		body.collision_mask = _front_mask()
	body.collision_layer = 1 | LAYER if at_home and e["kind"] == "table" else LAYER
	if at_home and fronts.piece_occupied(p):
		_front_home(e)                           # jemand hat sich gesetzt, während er schon Körper war: wieder fest
		return true
	var far := reach + 1.5 if at_home else maxf(reach + 1.5, Balance.FRONT_KEEP)
	if _flat_d2(f, body.global_position) < far * far or not (body.sleeping or at_home):
		return false
	if at_home:
		_front_home(e)
		return true
	e["xf"] = body.global_transform
	var still := MeshInstance3D.new()
	still.mesh = _mesh_for(e["kind"], int(p["variant"]))
	still.visibility_range_end = 70.0
	add_child(still)
	still.global_transform = body.global_transform
	e["still"] = still
	_free_front_body(e)
	return true


## Jeder Passant trägt ruhende Knochen-Körper (Ebene 16) mit sich, die jedes Hindernis wegschieben: Ein Vorbeigehender schob so die halbe
## Terrasse zwei Meter weit. Deshalb zählen sie nur, solange wirklich jemand stürzt.
static func _front_mask() -> int:
	return MASK if PhysBudget.ragdolls > 0 else MASK & ~16


## Der Körper steht noch an seinem Platz: wieder Teil des festen Bilds.
func _front_home(e: Dictionary) -> void:
	e["xf"] = e["front"]["xf"]
	fronts.hide_piece(e["front"], false)
	_free_front_body(e)


func _free_front_body(e: Dictionary) -> void:
	(e["body"] as Node).queue_free()
	e["body"] = null
	active_count -= 1
	PhysBudget.props = active_count


## Steckt das Möbel in etwas (Schirmständer, Hauswand, Mast)? Dann spränge ein Körper heraus: Steht das andere fest, bleibt das Möbel immer Bild.
func _front_blocked(e: Dictionary) -> bool:
	var p: Dictionary = e["front"]
	var info := _shape_info(e["kind"])
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = info["shape"]
	q.transform = (e["xf"] as Transform3D) * Transform3D(Basis.IDENTITY, (info["center"] as Vector3) + Vector3(0, 0.03, 0))
	q.collision_mask = 1 | 4 | LAYER
	var node := p["cell"]["node"] as Node3D
	var solids: Node = node.get_child(0) if node.get_child_count() > 0 else null
	var own := -1                                    # der Kasten des eigenen Tischs zählt nicht
	for i in p["cell"]["pieces"]:
		if fronts.pieces[i]["table"] == p["table"] and int(fronts.pieces[i]["solid"]) >= 0:
			own = int(fronts.pieces[i]["solid"])
	var blocked := false
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 8):
		if hit["collider"] == solids and int(hit["shape"]) == own or (hit["collider"] as Node).is_in_group("front_loose"):
			continue                                 # Auftrag 66: Schirmfuß und Stuhl dürfen sich berühren (`FrontThings` nimmt sie aus)
		blocked = true
		if hit["collider"] is StaticBody3D:
			e["gone"] = true
	return blocked


## Die Obstkiste, auf die der Blickstrahl `hit` an einer Auslage trifft: {"goods", "crate"}, sonst leer.
func fruit_crate_at(hit: Dictionary) -> Dictionary:
	if fronts == null or hit.is_empty() or not (hit["collider"] as Node).has_meta("front_goods"):
		return {}
	var goods := (hit["collider"] as Node).get_parent() as MeshInstance3D
	var gone: Array = goods.get_meta("taken", [])
	var at := goods.global_transform.affine_inverse() * (hit["position"] as Vector3)
	var best := {}
	var best_d := 0.45
	var list := fronts.crates_of(String((hit["collider"] as Node).get_meta("front_goods")))
	for i in list.size():
		var d := ((list[i]["xf"] as Transform3D).origin + Vector3(0, 0.08, 0)).distance_to(at)
		if d < best_d and not gone.has(i):
			best_d = d
			best = {"goods": goods, "crate": list[i], "index": i}
	return best


## Nimmt diese Kiste aus der Auslage und macht einen Körper daraus. Weit weg verschwindet er, die Auslage ist beim nächsten Aufbau wieder voll.
func take_fruit_crate(found: Dictionary) -> PropBody:
	var goods: MeshInstance3D = found["goods"]
	var crate: Dictionary = found["crate"]
	ShopFronts.take_crate(goods, crate)
	goods.set_meta("taken", (goods.get_meta("taken", []) as Array) + [found["index"]])
	var xf := goods.global_transform * (crate["xf"] as Transform3D)
	var body := make_body("fruitcrate", xf, int(crate["variant"]))
	for b in goods.get_children():
		if b is StaticBody3D:
			body.add_collision_exception_with(b)     # steht noch in der festen Auslage
	entries.append({"kind": "fruitcrate", "xf": xf, "mm": null, "idx": -1, "body": body, "gen": true, "dead": false, "once": true})
	active_count += 1
	PhysBudget.props = active_count
	return body


func _register_furniture(model: String) -> void:
	if _meshes.has(model):
		return
	var node := world._furniture_nodes().get_node_or_null(model) as MeshInstance3D
	if node == null:
		return
	var mesh := world._fix_prop_materials(node.mesh as ArrayMesh, true)
	_meshes[model] = {"mesh": mesh, "aabb": mesh.get_aabb()}


## Dinge, die nicht in der Welt-Datei stehen: Kästen und Flaschen am Büdchen, Flaschen an Bänken und Abfalleimern,
## Pylonen am Startplatz, Aufsteller vor Läden. Alles fest aus dem Welt-Seed gewürfelt.
func _scatter_generated(kiosk: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = Balance.WORLD_SEED + 71
	if kiosk != null:
		var kx := kiosk.global_transform
		var yaw := kiosk.rotation.y
		_add_generated("crate", Transform3D(Basis(Vector3.UP, yaw + 0.05), kx * Vector3(1.95, 0, -0.35)), 0.0)
		_add_generated("crate", Transform3D(Basis(Vector3.UP, yaw - 0.12), kx * Vector3(1.95, 0, -0.35)), 0.3)
		_add_generated("crate", Transform3D(Basis(Vector3.UP, yaw + 0.5), kx * Vector3(1.95, 0, 0.45)), 0.0)
		for i in 7:
			var a := rng.randf() * TAU
			var r := rng.randf_range(1.9, 3.2)
			var p := kx * Vector3(cos(a) * r, 0, sin(a) * r)
			_add_generated("bottle", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p), 0.0, rng.randi() % 3)
	var spawn: Dictionary = world.placement["spawn"]
	var sp := WorldBuilder.at(spawn["x"], spawn["y"], 0.0)
	for i in 5:
		var a := -0.5 + i * 0.3
		_add_generated("cone", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), sp + Vector3(sin(a) * 4.0 + 1.5, 0, cos(a) * 4.0 - 6.0)), 0.0)
	for p in world.placement["props"]:
		var model: String = p["model"]
		var base := WorldBuilder.at(p["x"], p["y"], 0.0)
		var phi: float = p["yaw"] + PI * 0.5
		if model.begins_with("bench") and rng.randf() < 0.5:
			var off := Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(0.55, 1.0) * (1.0 if rng.randf() < 0.5 else -1.0))
			_add_generated("bottle", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), base + Basis(Vector3.UP, phi) * off), 0.0, rng.randi() % 3)
		elif model.begins_with("litter") and rng.randf() < 0.3:
			# neben dem Eimer, nie dahinter oder davor: Er steht am Bordstein, dort parken Autos
			var off := Vector3(0.62 if rng.randf() < 0.5 else -0.62, 0, 0)
			_add_generated("bottle", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), base + Basis(Vector3.UP, phi) * off), 0.0, rng.randi() % 3)
	var shops: Array = world.placement.get("shop_slots", [])
	for i in range(0, shops.size(), 9):
		var sh: Dictionary = shops[i]
		# Ein Aufsteller neben der Tür, 0,9 m vor der Front (c = Mitte der Front, n = Richtung nach draußen, w = Breite)
		var normal := Vector3(sh["n"][0], 0, -float(sh["n"][1]))
		var tangent := Vector3(-normal.z, 0, normal.x)
		var side := -1.0 if WorldBuilder.at(sh["x"], sh["y"]).distance_to(WorldBuilder.at(sh["c"][0], sh["c"][1]) + tangent) < float(sh["w"]) * 0.25 + 1.0 else 1.0
		var pos := WorldBuilder.at(sh["x"], sh["y"]) + normal * 0.9 + tangent * side * 1.3
		_add_generated("aframe", Transform3D(Basis(Vector3.UP, atan2(normal.x, normal.z)), pos), 0.0)


func _add_generated(kind: String, xf: Transform3D, lift: float, variant := 0) -> void:
	entries.append({"kind": kind, "xf": xf, "mm": null, "idx": -1, "body": null, "gen": true, "dead": false, "lift": lift, "variant": variant})


func _physics_process(delta: float) -> void:
	if not _jolts.is_empty():
		_tick_jolts(delta)
	_clock -= delta
	# echtes Tempo, nicht aus dem Ort gerechnet: Ein Sprung (Respawn, Testmenü) sah sonst aus wie rasende Fahrt
	var speed: float = speed_fn.call() if speed_fn.is_valid() else 0.0
	if speed > _last_speed + 4.0:
		_clock = 0.0                             # plötzlich schnell: Bis zum nächsten Takt stünde der erste Tisch noch wie eine Mauer da (Auftrag 66)
	if _clock > 0.0 or not focus_fn.is_valid():
		return
	_clock = TICK
	_last_speed = speed
	var f: Vector3 = focus_fn.call()
	var act2 := Balance.PROP_ACTIVATE_RADIUS * Balance.PROP_ACTIVATE_RADIUS
	var deact2 := Balance.PROP_DEACTIVATE_RADIUS * Balance.PROP_DEACTIVATE_RADIUS
	var started := 0
	var rush := speed > 3.0                      # wer angefahren kommt, darf nie an einem Bild hängen bleiben: dann gilt die Obergrenze nicht
	var reach := Balance.FRONT_REACH + minf(speed, 25.0) * Balance.FRONT_LOOKAHEAD
	for s in _front_sets:
		if not bool(s["busy"]) and _flat_d2(f, s["at"]) > (reach + 1.0) * (reach + 1.0):
			continue                                 # Tisch und Stühle unberührt und weit weg: ein Vergleich für alle drei
		var busy := false
		for e in s["entries"]:
			if (e["body"] != null or (started < MAX_ACTIVATIONS_PER_TICK and (rush or not PhysBudget.over_budget()))) and _tick_front(e, f, reach, rush):
				started += 1
			busy = busy or e["body"] != null or e["still"] != null
		s["busy"] = busy
	var fresh: Array = []   # Orte der Aufsteller, die in diesem Takt neu entstehen (der Physikserver sieht sie erst im nächsten Schritt)
	for e in entries:
		if e["dead"]:
			continue
		var raw: Variant = e["body"]
		if raw != null and not is_instance_valid(raw):
			e["body"] = null                     # jemand anderes hat den Körper weggeräumt
			e["dead"] = true
			active_count -= 1
			continue
		var body: PropBody = e["body"]
		if body == null:
			var d2 := _flat_d2(f, (e["xf"] as Transform3D).origin)
			if d2 < act2 and started < MAX_ACTIVATIONS_PER_TICK and active_count < Balance.PROP_MAX_ACTIVE and not PhysBudget.over_budget():
				var o: Vector3 = (e["xf"] as Transform3D).origin
				var near_fresh := false
				for fp in fresh:
					if _flat_d2(fp, o) < 1.5 * 1.5:
						near_fresh = true
						break
				if near_fresh:
					continue
				_activate(e)
				started += 1
				fresh.append(o)
		else:
			if body.global_position.y < PhysicsBalance.PROP_KILL_Y:
				# durch den Boden gefallen: zurück an den Platz, an dem es zuletzt ruhte
				body.linear_velocity = Vector3.ZERO
				body.angular_velocity = Vector3.ZERO
				body.global_transform = e["xf"]
				body.sleeping = true
				continue
			var d2 := _flat_d2(f, body.global_position)
			if body.has_meta("carried"):
				continue                         # jemand trägt es (Auftrag 56)
			if d2 > deact2 and (body.sleeping or d2 > deact2 * 2.0):
				_deactivate(e)


static func _flat_d2(a: Vector3, b: Vector3) -> float:
	var dx := a.x - b.x
	var dz := a.z - b.z
	return dx * dx + dz * dz


func _activate(e: Dictionary) -> void:
	var xf: Transform3D = e["xf"]
	if e["gen"]:
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(xf.origin + Vector3(0, 3.0, 0), xf.origin + Vector3(0, -3.0, 0), 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit["position"] as Vector3).y > 0.8:
			e["dead"] = true
			return
		xf.origin.y = (hit["position"] as Vector3).y + 0.012 + float(e.get("lift", 0.0))
		if not _is_free(e["kind"], xf):
			var found := false
			for off in [Vector3(0.4, 0, 0), Vector3(-0.4, 0, 0), Vector3(0, 0, 0.4), Vector3(0, 0, -0.4)]:
				var t2 := xf
				t2.origin += off
				if _is_free(e["kind"], t2):
					xf = t2
					found = true
					break
			if not found:
				e["dead"] = true
				return
	var body := make_body(e["kind"], xf, int(e.get("variant", 0)))
	e["body"] = body
	active_count += 1
	PhysBudget.props = active_count
	if e["mm"] != null:
		(e["mm"] as MultiMesh).set_instance_transform(e["idx"], Transform3D(Basis.from_scale(Vector3.ZERO), xf.origin))
		e["hidden"] = true
	body.sleeping = true


func _deactivate(e: Dictionary) -> void:
	var body: PropBody = e["body"]
	var xf := body.global_transform
	e["xf"] = xf
	if e["mm"] != null:
		(e["mm"] as MultiMesh).set_instance_transform(e["idx"], xf)
		e["hidden"] = false
	body.queue_free()
	e["body"] = null
	e["dead"] = e.has("once")
	active_count -= 1
	PhysBudget.props = active_count


func _is_free(kind: String, xf: Transform3D) -> bool:
	var info := _shape_info(kind)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = info["shape"]
	q.transform = xf * Transform3D(Basis.IDENTITY, info["center"])
	q.collision_mask = 1 | LAYER
	q.margin = 0.0
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Form und Schwerpunkt-Versatz eines Gegenstands (aus dem Modell, bzw. fest für Kästen und Flaschen).
func _shape_info(kind: String) -> Dictionary:
	if _shape_cache.has(kind):
		return _shape_cache[kind]
	var spec: Dictionary = Balance.PROP_SPECS[kind]
	var shrink: Vector3 = spec["shrink"]
	var info := {}
	match kind:
		"bottle":
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.036
			cyl.height = 0.26
			info = {"shape": cyl, "center": Vector3(0, 0.13, 0), "height": 0.26}
		"crate":
			var box := BoxShape3D.new()
			box.size = Vector3(0.4, 0.3, 0.3)
			info = {"shape": box, "center": Vector3(0, 0.15, 0), "height": 0.3}
		_:
			var aabb: AABB = (_model(kind) as Dictionary)["aabb"]
			var box := BoxShape3D.new()
			box.size = aabb.size * shrink
			info = {"shape": box, "center": aabb.position + aabb.size * 0.5, "height": aabb.size.y}
	_shape_cache[kind] = info
	return info


func _mesh_for(kind: String, variant: int) -> Mesh:
	match kind:
		"bottle":
			return bottle_mesh(variant)
		"crate":
			return crate_mesh()
	var m := _model(kind)
	return FrontModels.mesh(kind, variant) if m.has("front") else m["mesh"]


## Gibt es für diese Art ein Modell (die Karte liefert nicht mehr jede)?
func has_model(kind: String) -> bool:
	return kind == "bottle" or kind == "crate" or _meshes.has(kind)


## Modell und Maße einer Art. Liefert die Karte sie nicht, ein schlichter Klotz statt eines Absturzes.
func _model(kind: String) -> Dictionary:
	if not _meshes.has(kind):
		push_warning("Gegenstand „%s“: kein Modell in der Karte" % kind)
		var box := BoxMesh.new()
		box.size = Vector3(0.5, 0.5, 0.5)
		_meshes[kind] = {"mesh": box, "aabb": AABB(Vector3(-0.25, 0.0, -0.25), box.size)}
	return _meshes[kind]


## Legt einen Körper an (aktiv, nicht schlafend). Für Streaming und Prüfskripte.
func make_body(kind: String, xf: Transform3D, variant := 0) -> PropBody:
	var spec: Dictionary = Balance.PROP_SPECS[kind]
	var info := _shape_info(kind)
	var b := PropBody.new()
	b.kind = kind
	b.name = kind
	b.mass = spec["mass"]
	b.collision_layer = LAYER
	b.collision_mask = MASK
	b.can_sleep = true
	b.contact_monitor = true
	b.max_contacts_reported = 4
	b.linear_damp = 0.4 if kind == "bottle" else 0.12
	b.angular_damp = 0.3 if kind == "bottle" else 0.5
	b.continuous_cd = kind == "bottle" or kind == "cone"
	b.com = info["center"]
	b.height = float(info.get("height", 0.5))
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	b.center_of_mass = info["center"]
	if not _phys_mats.has(kind):
		var pm := PhysicsMaterial.new()
		pm.friction = spec["friction"]
		pm.bounce = spec["bounce"]
		_phys_mats[kind] = pm
	b.physics_material_override = _phys_mats[kind]
	var cs := CollisionShape3D.new()
	cs.shape = info["shape"]
	cs.position = info["center"]
	b.add_child(cs)
	var mi: MeshInstance3D
	match kind:
		"bottle":
			mi = BottleView.create(variant)
		"crate":
			mi = ItemView.create("kasten", crate_mesh(), null, true)          # Auftrag 58
		_:
			mi = MeshInstance3D.new()
			mi.mesh = _mesh_for(kind, variant)
	b.add_child(mi)
	b.add_to_group("physprops")
	add_child(b)
	b.global_transform = xf
	return b


# --- Parkende Autos ruckeln (Auftrag 55) ---

## Ein Fahrzeug hat ein parkendes Auto gerammt (Ereignis `parked_car_hit`): Das Bild des geparkten Autos (Instanz im MultiMesh)
## schwingt kurz in Stoßrichtung und dreht sich ein wenig, dann steht es wieder genau da. Die Kollisionsform bleibt fest.
func _on_parked_hit(d: Dictionary) -> void:
	if not PhysicsBalance.PARKED_JOLT_ENABLED:
		return
	var raw: Variant = d.get("body")
	if raw == null or not is_instance_valid(raw):
		return                   # freigegebene Körper nie mit `as` umwandeln (das ist ein Skriptfehler)
	var body := raw as Node
	if body == null or not body.has_meta("parked_car"):
		return
	var amp := minf(float(d.get("impact", 0.0)) * PhysicsBalance.PARKED_JOLT_SHIFT, PhysicsBalance.PARKED_JOLT_MAX)
	for j in _jolts:
		if j["body"] == body:
			j["amp"] = maxf(float(j["amp"]), amp)
			j["t"] = 0.0
			return
	if _jolts.size() >= 8:
		return
	var info: Dictionary = body.get_meta("parked_car")
	var mmis: Array = info.get("mmis", [])
	if mmis.is_empty():
		return
	var idx := int(info["mm_index"])
	var mm := (mmis[0] as MultiMeshInstance3D).multimesh
	var dir: Vector3 = d.get("dir", Vector3.FORWARD)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	_jolts.append({"body": body, "mmis": mmis, "idx": idx, "base": mm.get_instance_transform(idx), "t": 0.0, "amp": amp, "dir": dir})


func _tick_jolts(delta: float) -> void:
	var i := _jolts.size() - 1
	while i >= 0:
		var j: Dictionary = _jolts[i]
		var raw: Variant = j["body"]
		var gone: bool = raw == null or not is_instance_valid(raw) or (raw as Node).is_queued_for_deletion()
		j["t"] = float(j["t"]) + delta
		var k := float(j["t"]) / PhysicsBalance.PARKED_JOLT_TIME
		var xf: Transform3D = j["base"]
		var done := gone or k >= 1.0
		if not done:
			var swing := exp(-4.0 * k) * sin(k * 3.0 * TAU)
			var dir: Vector3 = j["dir"]
			xf.origin += dir * float(j["amp"]) * swing
			xf.basis = Basis(Vector3.UP, float(j["amp"]) * 0.35 * swing) * xf.basis
		if not gone:
			for m in j["mmis"]:
				if is_instance_valid(m):
					(m as MultiMeshInstance3D).multimesh.set_instance_transform(int(j["idx"]), xf)
		if done:
			_jolts.remove_at(i)
		i -= 1


# --- Schieben und Schlagen ---

## Der Spieler (oder wer sonst zu Fuß geht) rempelt `rb` am Punkt `point` an; `normal` zeigt vom Gegenstand zum Spieler.
static func push(rb: RigidBody3D, point: Vector3, normal: Vector3, mover_velocity: Vector3) -> void:
	var n := Vector3(-normal.x, 0.0, -normal.z)
	if n.length() < 0.05:
		return
	n = n.normalized()
	var rel := (mover_velocity - rb.linear_velocity).dot(n)
	if rel <= 0.05:
		return
	var heavy := 1.0 / (1.0 + rb.mass / Balance.PUSH_HEAVY_MASS)
	var dv := minf(rel * Balance.PUSH_SHARE * heavy, Balance.PUSH_MAX_DV * clampf(rel / 4.2, 1.0, 2.0))
	# Der Körper des Läufers trifft hohe Dinge oben (Hüfte), nicht am Fuß der Kapsel, wo die Berührung gemeldet wird. Die alte
	# Physik schob mit der Kapsel selbst mit; mit Jolt (Leistung, 20.12.2026) wirkt nur dieser Stoß, darum greift er dort an.
	var at := point
	if rb is PropBody:
		var pb := rb as PropBody
		var hip_y := rb.global_position.y + minf(pb.height * Balance.PUSH_HIT_HEIGHT, Balance.PUSH_HIP_Y)
		# nur wer rennt, trifft mit Wucht oben; Gehen schiebt weiter nur
		at.y = lerpf(at.y, maxf(at.y, hip_y), smoothstep(Balance.PUSH_TIP_SPEED[0], Balance.PUSH_TIP_SPEED[1], rel))
	_apply_at(rb, n * dv * rb.mass, at, Balance.PUSH_TORQUE * clampf(rel / 4.2, 0.4, 2.2))


## Schlag: gibt dem Gegenstand einen Stoß in `direction` (und einen kleinen Hub), kippt Hohes um.
static func kick(rb: RigidBody3D, point: Vector3, direction: Vector3) -> void:
	var d := Vector3(direction.x, 0.0, direction.z)
	if d.length() < 0.01:
		return
	d = (d.normalized() + Vector3(0, 0.18, 0)).normalized()
	var heavy := 1.0 / (1.0 + rb.mass / (Balance.PUSH_HEAVY_MASS * 1.5))
	_apply_at(rb, d * Balance.PUNCH_PROP_SPEED * heavy * rb.mass, point, 1.0)


static func _apply_at(rb: RigidBody3D, impulse: Vector3, point: Vector3, torque_share: float) -> void:
	rb.sleeping = false
	var com_local := Vector3.ZERO
	if rb is PropBody:
		com_local = (rb as PropBody).com
	var com_world := rb.global_transform * com_local
	# apply_impulse erwartet den Versatz zum Ursprung des Körpers; der Hebel läuft vom Schwerpunkt zum Berührpunkt
	var tall := 1.0
	if rb is PropBody:
		tall = smoothstep(0.35, 0.8, (rb as PropBody).height)
	var lever := (point - com_world) * torque_share * tall
	rb.apply_impulse(impulse, (com_world - rb.global_position) + lever)


static func play_impact(body: PropBody, dv: float) -> void:
	var now := Time.get_ticks_msec()
	if now - body.last_sound_ms < 250:
		return
	var second := floori(now / 1000.0)
	if second != _sound_second:
		_sound_second = second
		_sound_budget = 0
	if _sound_budget >= 6:
		return
	_sound_budget += 1
	body.last_sound_ms = now
	var vol := clampf(-14.0 + dv * 1.4, -14.0, -2.0)
	if LosesAudio.current != null and ThrowList.sound_of(body.kind) != "":              # Auftrag 69: jedes Ding hat seinen Klang
		LosesAudio.current.impact(ThrowList.sound_of(body.kind), body.global_position, dv * 1.4, "earth" if Sfx.surface_at(body.global_position) == "grass" else "")
		return
	if body.kind == "bottle":
		Sfx.play_at("click", body.global_position, vol + 4.0)
	else:
		Sfx.play_at("thud", body.global_position, vol - 3.0)


# --- Modelle aus dem Code ---

static func bottle_material(variant: int) -> StandardMaterial3D:
	if _bottle_mats.is_empty():
		for c in BOTTLE_COLORS:
			var m := StandardMaterial3D.new()
			m.albedo_color = c
			m.roughness = 0.3
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = 0.22       # schwacher Eigenschein: nie schwarz, auch im Schatten
			_bottle_mats.append(m)
	return _bottle_mats[variant % _bottle_mats.size()]


static var _bottle_label: StandardMaterial3D
static func bottle_label_material() -> StandardMaterial3D:
	if _bottle_label == null:
		_bottle_label = StandardMaterial3D.new()
		_bottle_label.albedo_color = BOTTLE_LABEL
		_bottle_label.roughness = 0.8
		_bottle_label.emission_enabled = true
		_bottle_label.emission = BOTTLE_LABEL
		_bottle_label.emission_energy_multiplier = 0.2
	return _bottle_label



## Flasche: weich gerundeter Drehkörper (Boden, Bauch, Schulter, Hals, Wulst), Etikett am Bauch und Bändchen am Hals.
static func bottle_mesh(variant := 0) -> ArrayMesh:
	var key := "_bottle%d" % (variant % BOTTLE_COLORS.size())
	if _meshes.has(key):
		return _meshes[key]
	var body: Array[Vector2] = [Vector2(0.0, 0.004), Vector2(0.026, 0.0), Vector2(0.033, 0.003), Vector2(0.036, 0.012), Vector2(0.036, 0.142), Vector2(0.0345, 0.156), Vector2(0.029, 0.172), Vector2(0.021, 0.188),
			Vector2(0.0155, 0.204), Vector2(0.013, 0.222), Vector2(0.0126, 0.244), Vector2(0.0148, 0.246), Vector2(0.0152, 0.252), Vector2(0.0142, 0.258), Vector2(0.011, 0.26), Vector2(0.009, 0.25), Vector2(0.0, 0.24)]
	var label: Array[Vector2] = [Vector2(0.036, 0.034), Vector2(0.0367, 0.0345), Vector2(0.0367, 0.122), Vector2(0.036, 0.1225)]
	var collar: Array[Vector2] = [Vector2(0.0205, 0.19), Vector2(0.0142, 0.217), Vector2(0.0128, 0.2175)]
	var mesh := ArrayMesh.new()
	_lathe(mesh, [body], 18)
	_lathe(mesh, [label, collar], 18)
	mesh.surface_set_material(0, bottle_material(variant))
	mesh.surface_set_material(1, bottle_label_material())
	_meshes[key] = mesh
	return mesh


## Drehkörper aus Profilen (Radius, Höhe) als eine Fläche des Netzes; Normalen gemittelt, außer an scharfen Knicken.
static func _lathe(mesh: ArrayMesh, profiles: Array, seg: int) -> void:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	for prof: Array[Vector2] in profiles:
		var face: Array[Vector2] = []
		for i in prof.size() - 1:
			var d := prof[i + 1] - prof[i]
			face.append(Vector2(d.y, -d.x).normalized())
		for i in face.size():
			var n0 := face[i]
			var n1 := face[i]
			if i > 0 and face[i - 1].dot(face[i]) > 0.7:
				n0 = (face[i - 1] + face[i]).normalized()
			if i < face.size() - 1 and face[i + 1].dot(face[i]) > 0.7:
				n1 = (face[i + 1] + face[i]).normalized()
			var base := v.size()
			for k in seg + 1:
				var a := TAU * k / seg
				var c := cos(a)
				var s := -sin(a)
				v.append_array([Vector3(c * prof[i].x, prof[i].y, s * prof[i].x), Vector3(c * prof[i + 1].x, prof[i + 1].y, s * prof[i + 1].x)])
				n.append_array([Vector3(c * n0.x, n0.y, s * n0.x), Vector3(c * n1.x, n1.y, s * n1.x)])
			for k in seg:
				var q := base + k * 2
				idx.append_array([q, q + 3, q + 2, q, q + 1, q + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


## Getränkekasten mit Griffmulden, Flaschen und Etikett (Auftrag 56).
static func crate_mesh() -> ArrayMesh:
	return BeerCrate.mesh()
