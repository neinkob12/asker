extends Node
## Türen, Haube und Klappe springen nach einem Unfall auf und klappern (Auftrag 67, docs/details-autos.md). Hier steht nur, welcher Stoß was öffnet
## oder abreißt; Fugen, Räume dahinter und die Bewegung liegen in `scripts/panels/`.

## Stöße in m/s (wie `Vehicle.take_hit`). `at`: Lage des Treffers im Wagen, x und z als Anteil der halben Breite und Länge (z −1 vorn, 1 hinten).
##   spring: ab hier springt das Teil auf. tear: ab hier reißt es ab, wenn es schon lose ist (`tear_new`: auch aus dem Schloss heraus)
const RULES := [
	{"kind": "hood", "z": Vector2(-1.0, -0.35), "x": Vector2(-1.0, 1.0), "spring": 6.5, "tear": 9.0, "tear_new": 17.0},
	{"kind": "trunk", "z": Vector2(0.4, 1.0), "x": Vector2(-1.0, 1.0), "spring": 6.0, "tear": 9.5, "tear_new": 18.0},
	{"kind": "back_l", "z": Vector2(0.5, 1.0), "x": Vector2(-1.0, 1.0), "spring": 6.0, "tear": 10.0, "tear_new": 18.0},
	{"kind": "back_r", "z": Vector2(0.5, 1.0), "x": Vector2(-1.0, 1.0), "spring": 7.0, "tear": 10.0, "tear_new": 18.0},
	{"kind": "door_l", "z": Vector2(-0.55, 0.12), "x": Vector2(-1.0, -0.55), "spring": 6.0, "tear": 8.0, "tear_new": 12.0},
	{"kind": "door_r", "z": Vector2(-0.55, 0.12), "x": Vector2(0.55, 1.0), "spring": 6.0, "tear": 8.0, "tear_new": 12.0},
	{"kind": "door_rl", "z": Vector2(0.12, 0.6), "x": Vector2(-1.0, -0.55), "spring": 6.0, "tear": 8.0, "tear_new": 13.0},
	{"kind": "door_rr", "z": Vector2(0.12, 0.6), "x": Vector2(0.55, 1.0), "spring": 6.0, "tear": 8.0, "tear_new": 13.0},
]
const SHOCK := 11.0                      # m/s: so ein Stoß lässt auch woanders ein Schloss aufgehen ...
const SHOCK_CHANCE := 0.4                # ... mit dieser Aussicht je Tür
const HOOD_FLY := 24.0                   # m/s: Steht die lose Haube bei dem Tempo offen, reißt der Wind sie nach
const HOOD_FLY_TIME := 1.6               # Sekunden ab

var sys: Node
var stats := {"sprung": 0, "torn": 0}
var _wind := {}                          # Kennung des Autos -> Sekunden mit offener Haube im Fahrtwind
var _rng := RandomNumberGenerator.new()


func setup(s: Node) -> void:
	sys = s
	_rng.randomize()
	PanelCut.warm()
	Events.on("vehicle_crashed", _on_crash)


func _exit_tree() -> void:
	Events.off("vehicle_crashed", _on_crash)


func _on_crash(d: Dictionary) -> void:
	var v := d.get("vehicle") as Vehicle
	if v == null or v.has_exploded:
		return
	var p := v.to_local(d["pos"])
	hit(v, float(d["impact"]), Vector2(p.x / (v.size.x * 0.5), p.z / (v.size.z * 0.5)))


func hit(v: Vehicle, impact: float, at: Vector2) -> void:
	var rig := PanelRig.of(v, impact >= 6.0)
	if rig == null:
		return
	for r: Dictionary in RULES:
		var kind := String(r["kind"])
		if not rig.has(kind):
			continue
		var x: Vector2 = r["x"]
		var z: Vector2 = r["z"]
		var here := at.x >= x.x and at.x <= x.y and at.y >= z.x and at.y <= z.y
		var loose := rig.panels.has(kind) and bool(rig.panels[kind]["loose"])
		if here and impact >= float(r["tear" if loose else "tear_new"]):
			stats["torn"] += 1
			CarFx.drop_part(v, kind, impact)
		elif here and impact >= float(r["spring"]) or impact >= SHOCK and not loose and _rng.randf() < SHOCK_CHANCE:
			if not loose:
				stats["sprung"] += 1
			rig.spring(kind, clampf(impact * 0.22, 1.2, 4.5))


func tick(delta: float) -> void:
	for v: Node in sys.game.vehicles.get_children():
		if not v is Vehicle or (v as Vehicle).linear_velocity.length_squared() < HOOD_FLY * HOOD_FLY:
			continue
		var rig := PanelRig.of(v, false)
		var id := v.get_instance_id()
		if rig == null or not rig.panels.has("hood") or float(rig.panels["hood"]["open"]) < 0.5:
			_wind.erase(id)
			continue
		_wind[id] = float(_wind.get(id, 0.0)) + delta
		if float(_wind[id]) > HOOD_FLY_TIME:
			_wind.erase(id)
			CarFx.drop_part(v, "hood", 9.0)


func clear() -> void:
	_wind.clear()


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Details", "Türen, Haube und Klappe am nächsten Auto lösen", func() -> String:
		var best: Vehicle = null
		var at: Vector3 = sys.player_pos()
		for v: Node in sys.game.vehicles.get_children():
			if v is Vehicle and (best == null or (v as Vehicle).global_position.distance_to(at) < best.global_position.distance_to(at)):
				best = v
		var rig := PanelRig.of(best) if best != null else null
		if rig == null:
			return "Kein fahrbares Auto in der Nähe"
		for kind: String in rig.cut.kinds:
			rig.spring(kind, 3.0)
		return "Alles lose")
