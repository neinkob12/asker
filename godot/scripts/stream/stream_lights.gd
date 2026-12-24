class_name StreamLights
extends Node
## Laternenlichter mit festem Budget (Auftrag 55, Strang `stream`): Es brennen höchstens `StreamBalance.LAMP_BUDGET` echte
## Lichter, die nächsten zur Kamera; alle anderen Laternen zeigen nur ihren Lichtschein (Sprite, `LampGlow`). Wer wechselt,
## blendet über `LAMP_FADE_TIME` Sekunden ein und aus; ein brennendes Licht gilt `LAMP_SWAP_BONUS` Meter näher (kein Hin und Her
## an der Grenze). Tagsüber ist keines sichtbar (nicht nur auf Helligkeit 0: ein sichtbares Licht kostet auch dann).
## `DayNight` ruft `set_night`; fehlt der Streamer (`enabled = false`), brennen alle wie vor Auftrag 55.
## Scheinwerfer fremder Fahrzeuge (SpotLight3D) bekommen den Engine-Abstandsfaden (`watch_headlights`), ohne ihre Logik zu berühren.

var lamps: Array = []                    # {light: OmniLight3D, pos: Vector3, w: float (Anteil 0..1), on: bool (Ziel)}
var night := 0.0                         # Nachtwert 0..1 von DayNight
var level := 0.0                         # Helligkeit der Laternen 0..1 (Mats.lamp_level)
var enabled := true:
	set(v):
		enabled = v
		_retarget(Vector3.ZERO)
		_set_spot_fade(v)
var budget := StreamBalance.LAMP_BUDGET
var gain := 1.0:                        # Auftrag 68: am Vorzeige-Platz strahlen die Laternen kräftiger
	set(v):
		gain = v
		_energy_dirty = true
var last_delta := 0.0                    # Bildzeit des letzten `_process` (Prüfungen rechnen den erlaubten Blendschritt damit)
var _view := Vector3.ZERO
var _tick := 0.0
var _moving: Array = []                  # Indizes, deren Anteil noch auf dem Weg zum Ziel ist
var _energy_dirty := true
var _spots: Array = []                   # beobachtete Scheinwerfer (Abstandsfaden an/aus mit dem Schalter)


func _init() -> void:
	name = "Laternenlichter"


func add_lamp(light: OmniLight3D) -> void:
	# Anfang: aus. Die erste Auswahl schaltet die nächsten ein (blendet über `LAMP_FADE_TIME`); sonst brennen beim Start einer Nacht für
	# einen Moment alle 120 Lichter, bevor das Budget greift.
	lamps.append({"light": light, "pos": light.position, "w": 0.0, "on": false})
	light.light_energy = 0.0
	light.visible = false


func set_night(n: float, lamp_level: float) -> void:
	night = n
	level = lamp_level
	_energy_dirty = true


func active_count() -> int:
	var k := 0
	for l in lamps:
		if float(l["w"]) > 0.01 and level > 0.004:
			k += 1
	return k


func _process(delta: float) -> void:
	last_delta = delta
	_tick -= delta
	if _tick <= 0.0:
		_tick = StreamBalance.LAMP_TICK
		_view = StreamCells.find_view(self, _view)
		_retarget(_view)
		_prune_spots()
	if not _moving.is_empty():
		_advance(delta)
	if _energy_dirty:
		_energy_dirty = false
		for l in lamps:
			_apply(l)


## Wählt neu, welche Lichter brennen (die `budget` nächsten); setzt nur das Ziel, das Blenden macht `_advance`.
func _retarget(p: Vector3, _unused := false) -> void:
	var n := lamps.size()
	if n == 0:
		return
	var want: Array[bool] = []
	want.resize(n)
	if not enabled or budget <= 0:
		for i in n:
			want[i] = true
	else:
		_select(p, want)
	var instant := level < 0.004          # am Tag blendet nichts: die Auswahl steht dann schon, wenn es dunkel wird
	for i in n:
		var l: Dictionary = lamps[i]
		if bool(l["on"]) != want[i]:
			l["on"] = want[i]
			if instant:
				l["w"] = 1.0 if want[i] else 0.0
			elif not _moving.has(i):
				_moving.append(i)


func _select(p: Vector3, want: Array[bool]) -> void:
	var n := lamps.size()
	var scores := PackedFloat32Array()
	scores.resize(n)
	for i in n:
		var l: Dictionary = lamps[i]
		var d := p.distance_to(l["pos"])
		if bool(l["on"]):
			d -= StreamBalance.LAMP_SWAP_BONUS
		scores[i] = d
	var sorted := scores.duplicate()
	sorted.sort()
	var k := mini(budget, n)
	var thr := sorted[k - 1]
	var taken := 0
	for i in n:
		if scores[i] <= thr and taken < k:
			want[i] = true
			taken += 1
		else:
			want[i] = false


func _advance(delta: float) -> void:
	var step := delta / maxf(StreamBalance.LAMP_FADE_TIME, 0.01)
	var still: Array = []
	for i in _moving:
		var l: Dictionary = lamps[i]
		var target := 1.0 if bool(l["on"]) else 0.0
		l["w"] = move_toward(float(l["w"]), target, step)
		_apply(l)
		if not is_equal_approx(float(l["w"]), target):
			still.append(i)
	_moving = still


func _apply(l: Dictionary) -> void:
	var light := l["light"] as OmniLight3D
	if not is_instance_valid(light):
		return
	var w := float(l["w"])
	if w <= 0.0 and not light.visible:
		return
	var e := level * StreamBalance.LAMP_ENERGY * w * gain * float(l.get("gate", 1.0))      # gate: zündet gerade oder flackert (betrieb/lamps.gd)
	light.light_energy = e
	light.visible = e > 0.004


## Scheinwerfer und Spots anderer Systeme: Engine-Abstandsfaden an (keine eigene Logik). Aufruf einmal beim Start.
func watch_headlights(root: Node) -> void:
	_fade_spots(root)
	if not root.get_tree().node_added.is_connected(_on_node_added):
		root.get_tree().node_added.connect(_on_node_added)


func _on_node_added(n: Node) -> void:
	if n is SpotLight3D:
		_fade_spot(n as SpotLight3D)


func _fade_spots(n: Node) -> void:
	if n is SpotLight3D:
		_fade_spot(n as SpotLight3D)
	for c in n.get_children():
		_fade_spots(c)


func _fade_spot(s: SpotLight3D) -> void:
	if s.distance_fade_enabled or not enabled:
		return
	s.distance_fade_enabled = true
	s.distance_fade_begin = StreamBalance.HEADLIGHT_FADE_BEGIN
	s.distance_fade_length = StreamBalance.HEADLIGHT_FADE_LENGTH
	_spots.append(s)


## Scheinwerfer, die es nicht mehr gibt (Fahrzeuge kommen und gehen), aus der Liste nehmen: sie wächst sonst ohne Grenze.
func _prune_spots() -> void:
	if _spots.is_empty():
		return
	_spots = _spots.filter(func(s) -> bool: return is_instance_valid(s))


func _set_spot_fade(on: bool) -> void:
	var keep: Array = []
	for s in _spots:
		if is_instance_valid(s):
			(s as SpotLight3D).distance_fade_enabled = on
			keep.append(s)
	_spots = keep
	if on and is_inside_tree():
		_fade_spots(get_tree().root)
