class_name TrafficCarBody
extends TrafficBody
## Ein Auto des Verkehrs. Wer es ansieht, kann es nehmen („E  Auto nehmen“): `hijack()` gibt Modell, Lack, Lage und Tempo
## zurück, nimmt das Auto aus dem Verkehr und lässt den Fahrer aussteigen (siehe `TrafficSystem.take_over`).
##
## Für den Autoraub (Auftrag 55, System `carjack`, nur über `has_method`/`call` angesprochen): `hold()` hält das Auto an
## (jemand zielt auf den Fahrer), `exit_driver()` lässt ihn aussteigen, `release()` lässt es weiterfahren, `driver_seed()` ist
## der feste Samen, aus dem der Fahrer-Typ gewürfelt wird.

## Leute im Wagen (Auftrag 67, docs/verkehr.md): Jeder besetzte Platz hat einen treffbaren Knoten (`CarOccupant`), in der nahen Stufe sieht man
## die Insassen durch die Scheiben. `glass_hit` bekommt die Einschüsse, `take_punch` die Hiebe durch eine offene Scheibe.

const SEE := 0.72                         # so gut sieht man durch heiles Glas hinein
const SYNC_EVERY := 0.3                   # so oft wird nachgesehen, wer noch drin sitzt (s)
const GLASS_FROM := 0.35                  # der Körper steht ein wenig vor dem Glas: so weit sucht der Einschuss dahinter
const GLASS_IN := 1.5                     # ... und so weit durch ihn hindurch (hinten liegt er wie ein Keil über dem Kofferraum)
const PUNCH_IN := 1.9                     # so weit reicht ein Hieb durchs Fenster (ab der Kamera)

var held := false                         # steht gerade unter Waffengewalt (Hände hoch)
var _seats: Array[CarOccupant] = []
var _sync_t := 0.0
var _shown_blood := false
var _dressed := false


func build(v: TrafficVeh, owner_system: Node) -> void:
	super.build(v, owner_system)
	sync_people()


## Sitzt noch, wer hier sitzen soll? Legt die Knoten der Plätze an und räumt leere weg.
func sync_people() -> void:
	if veh == null or veh.id < 0:                   # Vorlagen beim Laden: niemand drin
		return
	var crew := CarPeople.of(veh)
	if crew == null:
		return
	crew.sync(veh, veh.hail != "" and system != null and system.has_method("guest_aboard") and bool(system.call("guest_aboard", veh)))
	for o: CarOccupant in _seats.duplicate():
		if crew.in_seat(o.seat) == null:
			_seats.erase(o)
			o.queue_free()
	for p in crew.list:
		if not _seats.any(func(o: CarOccupant) -> bool: return o.seat == p.seat):
			_seats.append(CarOccupant.add(self, crew, p.seat))


func update_visual(delta: float, blink_on: bool) -> void:
	super.update_visual(delta, blink_on)
	if veh.people == null:
		return
	_sync_t -= delta
	if _sync_t <= 0.0:
		_sync_t = SYNC_EVERY
		sync_people()
	veh.people.tick(delta)
	if lod == 0:
		_show_people()


## Gibt dem Glas der nahen Karosserie sein eigenes Material und zeigt darin, wer im Wagen sitzt.
func _show_people() -> void:
	var blood: bool = system == null or not system.has_method("blood_shown") or bool(system.call("blood_shown"))
	if _dressed and not veh.people.dirty and blood == _shown_blood:
		return
	var glass := CarPeople.glass_of(veh)
	if not _dressed:
		if veh.people.list.is_empty() and not glass.damaged():
			veh.people.dirty = false
			return                                   # leer und heil: das gewöhnliche Glas genügt
		_dress(glass)
	_shown_blood = blood
	var mat := glass.dress()
	mat.set_shader_parameter("spat_count", glass.spats.size() if blood else 0)
	veh.people.push(mat, blood)


func _dress(glass: CarGlass) -> void:
	var mat := glass.dress()
	mat.set_shader_parameter("see", SEE)
	_body_mi.set_meta("scheibe", mat)
	var rig := _body_mi.get_node_or_null("Klappen") as PanelRig
	if rig != null:
		rig.redress()
	for s in _body_mi.mesh.get_surface_count():
		if (_body_mi.mesh as ArrayMesh).surface_get_name(s) == "glass":
			_body_mi.set_surface_override_material(s, mat)
	_dressed = true


## Eine Kugel (oder ein Wurf) trifft bei `pos` die Außenhaut: Loch in der Scheibe und true, oder false, wenn dort Blech ist.
func glass_hit(pos: Vector3, dir: Vector3) -> bool:
	var h := _pane_at(pos, dir)
	if h.is_empty():
		return false
	var glass := veh.glass
	var p: int = h["pane"]
	glass.hit(p, h["point"], 0.26, true)
	if not glass.laminated(p) and glass.shots_in(p) >= PhysicsBalance.GLASS_SHOTS_OPEN and glass.open(p):
		_crumble(p, 0, Vector3.INF)
	else:
		_crumble(p, 5, h["point"])
	if veh.people != null:
		veh.people.dirty = true
	return true


## Ist dort Glas? Ändert nichts (geworfenes Messer: Durch Glas geht es hindurch, am Blech prallt es ab).
func glass_at(pos: Vector3, dir: Vector3) -> bool:
	return not _pane_at(pos, dir).is_empty()


func _pane_at(pos: Vector3, dir: Vector3) -> Dictionary:
	if veh == null or _body_mi == null:
		return {}
	var inv := global_transform.affine_inverse()
	var at := inv * pos
	var d := (inv.basis * dir).normalized()
	var h := CarPeople.glass_of(veh).ray(at - d * GLASS_FROM, d, 1)
	return h if not h.is_empty() and (h["point"] as Vector3).distance_to(at) <= GLASS_IN else {}


func _crumble(p: int, amount: int, at: Vector3) -> void:
	if system != null and system.has_method("glass_crumbs"):
		system.call("glass_crumbs", self, veh.glass, p, amount, at)


## Blut spritzt von `local` in Schussrichtung innen an die nächste Scheibe.
func blood_on_glass(local: Vector3, dir: Vector3, size: float) -> void:
	var glass := CarPeople.glass_of(veh)
	var h := glass.ray(local, dir, -1)
	if h.is_empty() or (h["point"] as Vector3).distance_to(local) > 1.3:
		return
	glass.splash(h["pane"], h["point"], size)
	veh.people.dirty = true


## Ein Insasse wurde getroffen; was der Wagen daraufhin tut, entscheidet der Verkehr.
func person_struck(p: CarPeople.Person, local_dir: Vector3, from: Vector3) -> void:
	if system != null and system.has_method("person_struck"):
		system.call("person_struck", self, p, local_dir, from)


## Faust oder Klinge vor dem Auto: Durch eine offene Scheibe trifft der Hieb den, der dahinter sitzt. Gesprungenes Glas fällt erst heraus.
func take_punch(direction: Vector3, damage: float, from_pos: Vector3) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or veh == null or _body_mi == null:
		return
	sync_people()
	var inv := global_transform.affine_inverse()
	var a := inv * cam.global_position
	var d := (inv.basis * -cam.global_transform.basis.z).normalized()
	var glass := CarPeople.glass_of(veh)
	var h := glass.ray(a, d, 1)
	if h.is_empty() or (h["point"] as Vector3).distance_to(a) > PUNCH_IN:
		return
	var p: int = h["pane"]
	if glass.state[p] == CarGlass.CRAZED:
		if glass.open(p):
			_crumble(p, 0, Vector3.INF)
			veh.people.dirty = true
		return
	if glass.state[p] != CarGlass.OPEN:
		return
	var best: CarOccupant = null
	var best_t := INF
	for o in _seats:
		var r := veh.people.ray(o.person(), a, a + d * PUNCH_IN, 0.10) if o.person() != null else {}
		if not r.is_empty() and float(r["t"]) < best_t:
			best_t = r["t"]
			best = o
	if best != null:
		var was := best.dead()
		var r := best.take_punch(direction, damage, from_pos)
		if not was and system != null and system.has_method("hit_through_window"):
			system.call("hit_through_window", global_transform * (a + d * best_t), direction, bool(r["killed"]))


func hijack() -> Dictionary:
	if system == null or veh == null or not enterable():
		return {}
	held = false
	return system.call("take_over", self)


## Dienstwagen ohne Fahrmodell (Müllwagen, Kehrmaschine, Auftrag 69) lassen sich nicht nehmen.
func enterable() -> bool:
	return veh != null and (veh.service == "" or CarModels.SPECS.has(veh.model))


## Einsatzwagen: "police", "ambulance" oder "fire", sonst leer (Auftrag 56). Der Autoraub hält sie nicht an wie ein gewöhnliches Auto,
## sondern ruft `crew_alarm`.
func emergency_kind() -> String:
	return veh.kind if veh != null and veh.is_emergency() else ""


func crew_alarm() -> bool:
	return system != null and bool(system.call("crew_alarm", self))


## Fester Samen des Fahrers (aus dem Fahrzeug); gleiche Zahl, gleicher Fahrer-Typ.
func driver_seed() -> int:
	return veh.seed_value if veh != null else 0


func vehicle_id() -> int:
	return veh.id if veh != null else -1


## Das Auto hält an. Gibt false zurück, wenn es sich nicht anhalten lässt (Fahrzeug weg).
func hold() -> bool:
	if system == null or veh == null or held:
		return held
	if not system.call("driver_alive", veh):        # Auftrag 67: tot oder schon draußen, da hebt niemand die Hände
		return false
	held = bool(system.call("hold_vehicle", self))
	return held


## Hält die Rechnung davon ab, das stehende Auto wegzuräumen; vom Autoraub regelmäßig gerufen.
func keep_held() -> void:
	if held and system != null:
		system.call("keep_held", self)


## Das Auto darf weiterfahren.
func release() -> void:
	if system != null and veh != null:
		system.call("release_vehicle", self)
	held = false


## Der Fahrer steigt aus (ohne Diebstahl); gibt den Passanten zurück oder null. Bewusst ohne Typ `Pedestrian`: Die Klasse zieht
## Autoloads nach sich, und Prüfskripte, die `TrafficCarBody` nennen, würden sonst nicht mehr kompilieren.
func exit_driver() -> Node:
	if system == null or veh == null:
		return null
	return system.call("exit_driver", self) as Node


## Der Fahrer ist wieder eingestiegen: sein Passant gehört nicht mehr zu diesem Auto.
func driver_back() -> void:
	if system != null:
		system.call("take_back_driver", self)
