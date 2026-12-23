class_name Blaze
extends Node3D
## Ein Feuer (Auftrag 66, docs/autobrand.md): eigene Gefahr mit Ort, Größe, Stärke und Restwärme. Es hängt am brennenden Ding (Auto, Bus, Wrack …),
## steht in der Gruppe `fires` und zeichnet Flammen, Funken, Rauch, Dampf, Licht und Klang. Was es Menschen antut, rechnet `FireHarm`;
## gelöscht wird über das Ereignis `fire_douse` oder `douse`. Es kennt keine Autos: `owner_node` ist irgendein `Node3D`.

const B := preload("res://scripts/carfire/fire_balance.gd")

var owner_node: Node3D
var power := B.START_POWER               # Flammenstärke 0..1
var heat := 1.0                          # Restwärme 0..1
var state := "burning"                   # burning, smoldering, out
var size := 1.0
var radius: float:                       # so weit reichen die Flammen waagerecht (m)
	get:
		return Vector2(_half.x, _half.z).length()
var burn_time := INF                     # so lange brennt es noch von selbst
var fuse := Callable()                   # gibt die Sekunden bis zum Knall (INF = keiner)
var last_by: Node
var light: OmniLight3D

var _mid := Vector3.ZERO                 # Gefahrenzone im Raum des Dings: Mitte und halbe Maße
var _half := Vector3(0.6, 0.6, 0.6)
var _zone_set := false
var _spots: Array = []                   # {pos, node, on, zone, after, …}
var _embers: CPUParticles3D
var _smoke: CPUParticles3D
var _smoke_pos := Vector3.ZERO
var _steam: CPUParticles3D
var _haze: MeshInstance3D
var _sound: AudioStreamPlayer3D
var _t := 0.0
var _tick := 0.0
var _dry := 99.0                         # Sekunden seit dem letzten Wasser
var _boost := 1.0
var _gone := -1.0
var _pick := randf() * 9.0               # nur fürs Flackern im Bild


## Zündet `node` an. `spots`: Brandherde [{pos, extent, size, after, zone}] im Raum des Dings; `after` Sekunden später fängt der Herd an, und
## seine `zone` (AABB) gehört dann zum Bereich, in dem man verbrennt. `smoke_at`: Rauchsäule.
static func start(node: Node3D, spots: Array, smoke_at: Vector3, how_big := 1.0) -> Blaze:
	var b := Blaze.new()
	b.name = "Feuer"
	b.owner_node = node
	b.size = how_big
	b._smoke_pos = smoke_at
	b.top_level = true
	node.add_child(b)
	b.add_to_group("fires")
	for s: Dictionary in spots:
		b.add_spot(s)
	b._smoke = CarFx.make_smoke(b, Vector3.ZERO)
	CarFx.smoke_stage(b._smoke, 3)
	b._embers = CarFx.make_embers(b, how_big)
	b._sound = CarFx.make_fire_sound(b, Vector3.ZERO)
	b.light = CarFx.make_fire_light(b, Vector3(0, 1.2, 0))
	b._place()
	b._show_power()
	Events.send("fire_started", {"fire": b, "pos": b.aim_point(), "size": how_big, "node": node, "relit": false})
	return b


func flames() -> CPUParticles3D:
	return _spots[0]["node"] if not _spots.is_empty() else null


## Die Zündschnur steht, solange jemand das Feuer unter die halbe Stärke drückt oder nur noch Glut da ist.
func fuse_runs() -> bool:
	return state == "burning" and (power >= B.FUSE_STOPS or _dry > B.RELIGHT_AFTER * 2.0)


## Nach dem Knall brennt alles auf einmal, noch `left` Sekunden.
func after_blast(left: float) -> void:
	if state == "smoldering":
		_relight()
	power = 1.0
	heat = 1.0
	_boost = 1.0
	burn_time = left
	for s in _spots:
		s["after"] = 0.0
	_wake_spots()
	_show_power()


func _wake_spots() -> void:
	for s in _spots:
		if s["on"] or _t < float(s["after"]):
			continue
		s["on"] = true
		(s["node"] as CPUParticles3D).emitting = state == "burning"
		var zone: AABB = s["zone"]
		if _zone_set:
			zone = zone.merge(AABB(_mid - _half, _half * 2.0))
		_zone_set = true
		_mid = zone.get_center()
		_half = zone.size * 0.5


## Weiterer Brandherd.
func add_spot(s: Dictionary) -> void:
	var f := CarFx.make_flames(self, Vector3.ZERO, s["extent"], float(s.get("size", 1.0)))
	f.emitting = false
	_spots.append({"pos": s["pos"], "node": f, "on": false, "zone": s["zone"], "after": _t + float(s.get("after", 0.0)), "min": f.scale_amount_min, "max": f.scale_amount_max,
			"vmin": f.initial_velocity_min, "vmax": f.initial_velocity_max})
	_wake_spots()


# ------------------------------------------------------------------------------------------------------ Fragen

## Hierhin zielt ein Strahl: Mitte der Flammen.
func aim_point() -> Vector3:
	return _base() * _mid


func explodes_in() -> float:
	return float(fuse.call()) if fuse.is_valid() and state == "burning" else INF


func safe_distance() -> float:
	return radius + B.HEAT_REACH + 0.4


func danger_distance() -> float:
	return radius + B.BLAST_THROW + 1.0


## Lage des Dings, bei der oben immer oben ist (ein Wrack kann auf dem Dach liegen).
func _base() -> Transform3D:
	if owner_node == null or not is_instance_valid(owner_node) or not owner_node.is_inside_tree():
		return global_transform
	return owner_node.global_transform


## Waagerechter Abstand eines Punktes zum Rand der Flammen (0 = darin); INF, wenn er weit darüber oder darunter liegt.
func gap(p: Vector3) -> float:
	var xf := _base()
	var up := p.y - xf.origin.y
	if up > _mid.y + _half.y + B.HEIGHT or up < -2.2:
		return INF
	return box_gap(xf, _mid, _half, p)


static func box_gap(xf: Transform3D, mid: Vector3, half: Vector3, p: Vector3) -> float:
	var fwd := Vector2(xf.basis.z.x, xf.basis.z.z)
	fwd = fwd.normalized() if fwd.length() > 0.2 else Vector2(0, 1)
	var c := xf * mid
	var to := Vector2(p.x - c.x, p.z - c.z)
	var a := absf(to.dot(fwd)) - half.z
	var b := absf(to.dot(Vector2(fwd.y, -fwd.x))) - half.x
	return Vector2(maxf(a, 0.0), maxf(b, 0.0)).length()


## Schaden je Sekunde an einem Punkt (Füße der Person), ohne Deckung.
func burn_at(p: Vector3) -> float:
	if power <= 0.02 or state != "burning":
		return 0.0
	var g := gap(p)
	if g <= B.TOUCH:
		return B.FLAME_DPS * lerpf(0.45, 1.0, power)
	if g >= B.HEAT_REACH:
		return 0.0
	return B.HEAT_DPS * power * pow(1.0 - (g - B.TOUCH) / (B.HEAT_REACH - B.TOUCH), 1.5)


## Steht der Punkt mitten in den Flammen?
func inside(p: Vector3) -> bool:
	return state == "burning" and power > 0.1 and gap(p) <= B.TOUCH


# ------------------------------------------------------------------------------------------------------ Löschen

## `amount` Punkte Löschkraft. Gibt zurück, wie viel davon gewirkt hat.
func douse(amount: float, kind := "water", by: Node = null) -> float:
	if state == "out" or amount <= 0.0 or not is_finite(amount):
		return 0.0
	_dry = 0.0
	if by != null:
		last_by = by
	var dry_agent := kind == "foam" or kind == "powder"
	var used := 0.0
	var left := amount
	if power > 0.0:
		var need := power * B.DOUSE_FLAMES * size / (B.SMOTHER if dry_agent else 1.0)
		var take := minf(left, need)
		power = maxf(power - take / maxf(need, 0.0001) * power, 0.0)
		used += take
		left -= take
		if power <= 0.001:
			power = 0.0
			_flames_out()
	if power <= 0.0 and left > 0.0:
		var cool := B.SMOTHER_COOL if dry_agent else 1.0
		var take2 := minf(left, heat * B.DOUSE_HEAT * size / cool)
		heat = maxf(heat - take2 * cool / (B.DOUSE_HEAT * size), 0.0)
		used += take2
		if heat <= 0.001:
			_end(by)
	if kind == "water" or state == "smoldering":
		_puff_steam()
	_show_power()
	return used


## Sofort aus (Reparatur, Testmenü, alte Feuerwehr).
func kill(by: Node = null) -> void:
	if state == "out":
		return
	power = 0.0
	if state == "burning":
		_flames_out()
	_end(by)


func _flames_out() -> void:
	state = "smoldering"
	for s in _spots:
		(s["node"] as CPUParticles3D).emitting = false
	if light != null:
		light.visible = false
	if _embers != null:
		_embers.emitting = false
	if _smoke != null:
		CarFx.smoke_stage(_smoke, 2)
	Events.send("fire_flames_out", {"fire": self, "pos": aim_point(), "node": owner_node, "by": last_by})


func _relight() -> void:
	state = "burning"
	power = 0.15
	for s in _spots:
		if s["on"]:
			(s["node"] as CPUParticles3D).emitting = true
	if light != null:
		light.visible = true
	_embers.emitting = true
	CarFx.smoke_stage(_smoke, 3)
	Events.send("fire_started", {"fire": self, "pos": aim_point(), "size": size, "node": owner_node, "relit": true})


func _end(by: Node) -> void:
	state = "out"
	heat = 0.0
	remove_from_group("fires")
	if _sound != null:
		_sound.stop()
	if light != null:
		light.visible = false
	for p: CPUParticles3D in find_children("*", "CPUParticles3D", false, false):
		p.emitting = false
	_gone = 5.0
	Events.send("fire_out", {"fire": self, "pos": aim_point(), "node": owner_node, "by": by})


func _puff_steam() -> void:
	if _steam == null:
		_steam = CarFx.make_steam(self, _half)
		_steam.position = Vector3(0, _mid.y + 0.2, 0)
	_steam.emitting = true


# ------------------------------------------------------------------------------------------------------ Verlauf und Bild

## Kurz vor dem Knall schlagen die Flammen hoch.
func flare(k := 1.6) -> void:
	_boost = k
	_show_power()


func _physics_process(delta: float) -> void:
	_t += delta
	_dry += delta
	if _gone >= 0.0:
		_gone -= delta
		if _gone < 0.0:
			queue_free()
		return
	burn_time -= delta
	match state:
		"burning":
			if burn_time < B.FADE_TIME:                    # der Brennstoff geht aus
				power = minf(power, maxf(burn_time / B.FADE_TIME, 0.0))
				if burn_time <= 0.0:
					power = 0.0
					_flames_out()
					_end(null)
					return
			elif _dry > 0.6:
				power = minf(power + delta / B.GROW_TIME, 1.0)
				heat = minf(heat + delta * 0.05, 1.0)
		"smoldering":
			if burn_time <= 0.0:
				_end(last_by)
				return
			if _dry > B.RELIGHT_AFTER:
				if heat > B.RELIGHT_HEAT:
					_relight()
				else:
					heat -= delta * 0.06                    # kühlt von selbst aus
					if heat <= 0.0:
						_end(last_by)
						return
	if _steam != null and _dry > 0.35:
		_steam.emitting = false
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.15
		_wake_spots()
		_show_power()


func _process(_delta: float) -> void:
	_place()
	if light != null and light.visible:
		var k := sin(_t * 17.0 + _pick) * 0.22 + sin(_t * 9.3 + _pick * 2.0) * 0.18 + sin(_t * 31.0) * 0.08
		light.light_energy = (2.6 + k * 2.2) * power * minf(_boost, 1.4) * sqrt(size)
		light.position = _light_at() + Vector3(sin(_t * 7.0) * 0.12, k * 0.2, cos(_t * 5.0) * 0.12)


func _light_at() -> Vector3:
	return global_transform.affine_inverse() * (aim_point() + Vector3(0, _half.y + 0.7, 0))


## Aufrecht über dem Ding: Flammen steigen, auch wenn das Wrack auf der Seite liegt.
func _place() -> void:
	if owner_node == null or not is_instance_valid(owner_node) or not owner_node.is_inside_tree() or not is_inside_tree():
		return
	var xf := owner_node.global_transform
	var z := Vector3(xf.basis.z.x, 0.0, xf.basis.z.z)
	z = z.normalized() if z.length() > 0.2 else Vector3.BACK
	global_transform = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), xf.origin)
	var inv := global_transform.affine_inverse()
	for s in _spots:
		var p := inv * (xf * (s["pos"] as Vector3))
		p.y = maxf(p.y, 0.25)
		(s["node"] as Node3D).position = p
	if _smoke != null:
		var sp := inv * (xf * _smoke_pos)
		_smoke.position = Vector3(sp.x, maxf(sp.y, 0.9), sp.z)
	if _embers != null:
		var m := inv * (xf * _mid)
		_embers.position = Vector3(m.x, maxf(m.y, 0.6), m.z)


## Stärke ins Bild: Flammen werden kleiner und seltener sichtbar, Rauch und Klang folgen.
func _show_power() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var far := cam.global_position.distance_to(global_position) if cam != null else 0.0
	visible = far < B.DRAW_DIST
	var k := (0.35 + 0.65 * power) * _boost
	for s in _spots:
		var f := s["node"] as CPUParticles3D
		f.scale_amount_min = float(s["min"]) * k
		f.scale_amount_max = float(s["max"]) * k
		f.initial_velocity_min = float(s["vmin"]) * k
		f.initial_velocity_max = float(s["vmax"]) * k
		f.color = Color(1, 1, 1, clampf(power * 2.0, 0.0, 1.0))
	if _smoke != null:
		_smoke.color = Color(1, 1, 1, 1.0 if state == "burning" else clampf(heat * 1.4, 0.0, 1.0))
		if state == "smoldering" and heat < 0.12:
			_smoke.emitting = false
	if _sound != null:
		_sound.volume_db = linear_to_db(clampf(power if state == "burning" else 0.0, 0.0001, 1.0)) + (2.0 if size > 1.2 else 0.0)
	var near := cam != null and far < B.HAZE_DIST and far > 2.5 and state == "burning" and power > 0.3 and _nearest(cam)
	if near and _haze == null:
		_haze = CarFx.make_haze(self, maxf(_half.x, _half.z))
	if _haze != null:
		_haze.visible = near
		_haze.position = _light_at() + Vector3(0, 0.9, 0)


## Flimmern kostet eine Kopie des Bildes: nur beim nächsten Feuer.
func _nearest(cam: Camera3D) -> bool:
	var mine := cam.global_position.distance_squared_to(global_position)
	for f in get_tree().get_nodes_in_group("fires"):
		if f != self and cam.global_position.distance_squared_to((f as Node3D).global_position) < mine:
			return false
	return true


## Wie viel steht zwischen Feuer (oder Knall) und Person? 0 = nichts, 1 = eine Wand davor. Ein Auto dazwischen zählt `COVER_CAR`.
static func cover(world: World3D, from: Vector3, feet: Vector3, skip: Array[RID] = []) -> float:
	if world == null:
		return 0.0
	var blocked := 0.0
	for h: float in [0.35, 0.95, 1.55]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(from.x, maxf(from.y, feet.y + 0.8), from.z), feet + Vector3(0, h, 0), 1 | 4)
		q.exclude = skip
		q.hit_from_inside = false
		var hit := world.direct_space_state.intersect_ray(q)
		if not hit.is_empty() and (hit["position"] as Vector3).distance_to(feet + Vector3(0, h, 0)) > 0.12:
			blocked += 1.0 if (hit["collider"] as CollisionObject3D).collision_layer & 1 else B.COVER_CAR
	return blocked / 3.0
