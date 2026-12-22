class_name TrafficSirens
extends Node3D
## Die Sirenen aller Einsatzwagen (Auftrag 56, Rückmeldung des Spielers: „völlig ungetaktet, unglaublich anstrengend“). Vorher heulte
## jeder Wagen für sich, jeder an einer anderen Stelle der Schleife. Jetzt gibt es wenige Stimmen (`VOICES`), die alle im selben
## Augenblick losgehen und nie einzeln neu starten: Sie laufen für immer im selben Takt, ein Rudel klingt wie eine Sirene von mehreren
## Seiten. Die Stimmen bekommen die nächsten Wagen (`_choose`), wechseln weich (`FADE_*`), jede weitere ist leiser (`RANK_DB`). Wer am
## Einsatzort steht, hat nach `SCENE_OFF` Sekunden nur noch Blaulicht; wer im Verkehr steht, gibt nur alle `STAND_EVERY` Takte ein
## kurzes Tatütata. Quellen: die Einsatzfahrzeuge der Verkehrsrechnung und der geklaute Einsatzwagen des Spielers (`add_source`).

const VOICES := 3                        # so viele Sirenen hört man höchstens zugleich
const RANK_DB := [0.0, -8.0, -13.0]      # die nächste voll, die zweite und dritte deutlich leiser: das Rudel wird kaum lauter als eine
const FADE_IN := 2.2                     # Anteil je Sekunde (0 = stumm, 1 = voll): rund eine halbe Sekunde
const FADE_OUT := 3.2
const HOLD_BONUS := 18.0                 # m: wer schon klingt, gilt als so viel näher (kein Hin und Her zwischen zwei gleich weiten Wagen)
const CHOOSE_EVERY := 0.25               # s
const SCENE_OFF := 2.5                   # s nach der Ankunft: nur noch Blaulicht
const STAND_SPEED := 0.6                 # m/s: langsamer zählt als „steht“
const STAND_AFTER := 1.6                 # s
const STAND_EVERY := 3                   # im Stand klingt nur jeder dritte Takt

var traffic: Node
var voices: Array = []                   # [{player, id, gain}]
var beat := 0                            # Zähler der Takte (ein Takt = ein Tatütata)
var extra: Dictionary = {}               # Kennung -> {node: Node3D, veh: TrafficVeh}: Einsatzwagen außerhalb der Verkehrsrechnung
var _still: Dictionary = {}              # Kennung -> Sekunden im Stand
var _scene: Dictionary = {}              # Kennung -> Sekunden am Einsatzort
var _want: Array = []                    # Kennungen in der Reihenfolge des Abstands
var _src: Dictionary = {}                # Kennung -> {pos, silent}
var _t := 0.0
var _last_pos := 0.0
var _cabin := false
var _running := false


func setup(sys: Node) -> void:
	traffic = sys
	name = "Sirenen"
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.stream = TrafficEmergency.siren_stream()
		p.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
		p.unit_size = TrafficEmergency.SIREN_UNIT
		p.max_distance = TrafficEmergency.SIREN_RANGE
		p.volume_db = -80.0
		# Kein Doppler: Er verstimmt und verschiebt jede Stimme für sich, nach wenigen Sekunden wäre der gemeinsame Takt weg
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		p.attenuation_filter_cutoff_hz = TrafficEmergency.SIREN_CUTOFF_OPEN
		add_child(p)
		voices.append({"player": p, "id": 0, "gain": 0.0})


## Ein Einsatzwagen, den die Verkehrsrechnung nicht kennt (vom Spieler geklaut). `veh.siren` und `veh.horn` schalten ihn.
func add_source(veh: TrafficVeh, node: Node3D) -> void:
	extra[veh.id] = {"veh": veh, "node": node}


func remove_source(veh: TrafficVeh) -> void:
	extra.erase(veh.id)


## Heult dieser Wagen gerade (abgesehen von Abstand und Zahl der Stimmen)?
static func sounding(v: TrafficVeh, scene_time: float) -> bool:
	return v.siren and v.horn and v.state != "wreck" and v.leave_run <= 0.0 and not (v.arrived and scene_time > SCENE_OFF)


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = CHOOSE_EVERY
		_choose(CHOOSE_EVERY)
		_update_cabin()
	if _want.is_empty() and not _running:
		return
	if not _running:
		_running = true
		_last_pos = 0.0
		for v in voices:                          # alle zugleich, auch die noch stummen: ab hier teilen sie sich den Takt
			(v["player"] as AudioStreamPlayer3D).play()
	var at := (voices[0]["player"] as AudioStreamPlayer3D).get_playback_position()
	if at < _last_pos - 0.3:
		beat += 1
	_last_pos = at
	_mix(delta)


## Quellen einsammeln, nach Abstand ordnen, die nächsten bekommen eine Stimme.
func _choose(dt: float) -> void:
	_src.clear()
	var me := _listener()
	var order: Array = []
	var holding := {}
	for v in voices:
		if int(v["id"]) != 0:
			holding[int(v["id"])] = true
	var list: Array = []
	if traffic != null and traffic.get("sim") != null:
		for v: TrafficVeh in traffic.sim.vehicles:
			if v.siren:
				list.append([v, Vector3(v.pos.x, 1.6, v.pos.y)])
	for id in extra.keys():
		var e: Dictionary = extra[id]
		if not is_instance_valid(e["node"]):
			extra.erase(id)
			continue
		list.append([e["veh"], (e["node"] as Node3D).global_position + Vector3(0, 1.6, 0)])
	var alive := {}
	for it in list:
		var v: TrafficVeh = it[0]
		alive[v.id] = true
		_still[v.id] = float(_still.get(v.id, 0.0)) + dt if absf(v.speed) < STAND_SPEED else 0.0
		_scene[v.id] = float(_scene.get(v.id, 0.0)) + dt if v.arrived else 0.0
		if not sounding(v, float(_scene[v.id])):
			continue
		var d := me.distance_to(it[1])
		if d > TrafficEmergency.SIREN_RANGE:
			continue
		_src[v.id] = {"pos": it[1], "stand": float(_still[v.id]) > STAND_AFTER}
		order.append([d - (HOLD_BONUS if holding.has(v.id) else 0.0), v.id])
	for m: Dictionary in [_still, _scene]:
		for id in m.keys():
			if not alive.has(id):
				m.erase(id)
	order.sort_custom(func(a, b): return a[0] < b[0])
	_want.clear()
	for i in mini(order.size(), VOICES):
		_want.append(order[i][1])
	# frei gewordene Stimmen neu vergeben (erst, wenn sie ausgeblendet sind)
	for v in voices:
		if int(v["id"]) != 0 and not _want.has(int(v["id"])) and float(v["gain"]) <= 0.01:
			v["id"] = 0
	for id in _want:
		var has := false
		for v in voices:
			if int(v["id"]) == int(id):
				has = true
		if has:
			continue
		for v in voices:
			if int(v["id"]) == 0:
				v["id"] = id
				v["gain"] = 0.0
				break


func _mix(delta: float) -> void:
	var loud := false
	for v in voices:
		var id := int(v["id"])
		var p: AudioStreamPlayer3D = v["player"]
		var rank := _want.find(id) if id != 0 else -1
		var target := 1.0 if rank >= 0 and _src.has(id) else 0.0
		if target > 0.0 and bool(_src[id]["stand"]) and beat % STAND_EVERY != 0:
			target = 0.0
		var g := move_toward(float(v["gain"]), target, delta * (FADE_IN if target > float(v["gain"]) else FADE_OUT))
		v["gain"] = g
		if _src.has(id):
			p.global_position = _position_of(id)
		if g > 0.001:
			loud = true
		p.volume_db = -80.0 if g <= 0.001 else linear_to_db(g) + float(RANK_DB[maxi(rank, 0)]) \
				+ (TrafficEmergency.SIREN_DB_CABIN if _cabin else TrafficEmergency.SIREN_DB)
	if not loud and _want.is_empty():
		for v in voices:
			(v["player"] as AudioStreamPlayer3D).stop()
			v["id"] = 0
		_running = false


func _position_of(id: int) -> Vector3:
	if extra.has(id) and is_instance_valid(extra[id]["node"]):
		return (extra[id]["node"] as Node3D).global_position + Vector3(0, 1.6, 0)
	var body: Variant = traffic.get("bodies").get(id) if traffic != null and traffic.get("bodies") != null else null
	if body != null and is_instance_valid(body):
		return (body as Node3D).global_position + Vector3(0, 1.6, 0)
	return _src[id]["pos"]


func _listener() -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam != null else Vector3.ZERO


## Sitzt der Spieler in einem Auto, klingt alles leiser und dumpfer (Scheiben zu).
func _update_cabin() -> void:
	var pl: Node = get_tree().get_first_node_in_group("player")   # ohne Typ Player: sonst hängt dieses Skript an player.gd (GameState)
	var cabin: bool = pl != null and "active" in pl and not bool(pl.get("active"))
	if cabin == _cabin:
		return
	_cabin = cabin
	for v in voices:
		(v["player"] as AudioStreamPlayer3D).attenuation_filter_cutoff_hz = TrafficEmergency.SIREN_CUTOFF_CABIN if cabin else TrafficEmergency.SIREN_CUTOFF_OPEN


## Für Prüfungen: Kennungen der Wagen, die gerade zu hören sind.
func audible() -> Array:
	var out: Array = []
	for v in voices:
		if int(v["id"]) != 0 and float(v["gain"]) > 0.05:
			out.append(int(v["id"]))
	return out
