class_name TrafficHorn
extends Node
## Die Hupe (Auftrag 63): B hupt im eigenen Auto (auf dem Fahrrad klingelt dieselbe Taste). Jede Hupe geht als Ereignis `horn` herum:
## {pos, dir (Vector3), hl, hw (halbe Länge, halbe Breite), speed, who: "player" | "traffic" | "bus", id (Kennung im Verkehr, 0 = keine)}.
## Wer selbst eines sendet, bekommt dieselbe Wirkung: Leute vor dem Wagen erschrecken und gehen zur Seite, wer gerade quert, geht
## schneller, stehende Autos rücken auf, weichen oder setzen zurück (`TrafficSim.hear_horn`). Beamte bleiben stehen; was die Leute
## dazu sagen, steht in `feel/remarks.gd`.

const B := preload("res://scripts/life/traffic/traffic_balance.gd")
const ACT := "car_horn"

var system: Node
var stats := {"player": 0, "aside": 0, "hurry": 0, "startled": 0, "cars": 0}
var _cd := 0.0
var _busy := {}                          # Kennung der Figur -> {"left", "t"}: geht gerade zur Seite (t < 0: gleich)
var _player_sound: AudioStreamPlayer3D
var _rng := RandomNumberGenerator.new()


func setup(sys: Node) -> void:
	system = sys
	name = "Hupe"
	_rng.seed = 6301
	Controls.add_key(ACT, KEY_B, "B  Hupen (Auto, Motorrad, Moped)", true)
	Events.on("horn", _on_horn)
	_player_sound = AudioStreamPlayer3D.new()
	_player_sound.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	_player_sound.unit_size = 12.0
	_player_sound.max_distance = 90.0
	add_child(_player_sound)


func _exit_tree() -> void:
	Events.off("horn", _on_horn)


func _process(delta: float) -> void:
	_cd -= delta
	if _cd <= 0.0 and InputMap.has_action(ACT) and Input.is_action_pressed(ACT):
		honk_player()
	_tick_people(delta)


## Das Fahrzeug, in oder auf dem der Spieler gerade sitzt und das eine Hupe hat (sonst null).
func own_vehicle() -> Node3D:
	var cv: Variant = system.game.get("current_vehicle")
	if cv != null and is_instance_valid(cv):
		return null if bool((cv as Node3D).get("wrecked")) else cv as Node3D
	var riding: Variant = system.game.get("riding")
	if riding != null and riding.get("mounted") != null and String(riding.mounted.get("kind")) in ["motorbike", "moped"]:
		return riding.mounted as Node3D
	return null


## Der Spieler hupt (Taste B, gehalten wiederholt es sich). false = er sitzt in nichts mit Hupe.
func honk_player() -> bool:
	var car := own_vehicle()
	if car == null:
		return false
	_cd = B.HORN_KEY_EVERY
	stats["player"] += 1
	var f := -car.global_transform.basis.z
	f.y = 0.0
	var size: Variant = car.get("size")
	var big: bool = size is Vector3 and (size as Vector3).z > 5.2
	var list: Array = system.horn_streams()
	if not list.is_empty():
		# jedes Modell hat seinen Ton; Transporter und Größeres klingen tiefer
		var tone := absi(String(car.get("model_name")).hash())
		_player_sound.stream = list[2] if big and list.size() > 2 else list[tone % mini(2, list.size())]
		_player_sound.pitch_scale = 0.94 + float(tone % 7) * 0.02
		_player_sound.global_position = car.global_position + Vector3(0, 0.9, 0) + f * 1.5
		if Sfx.enabled:
			_player_sound.play()
	var vel: Variant = car.get("linear_velocity")
	Events.send("horn", {"pos": car.global_position, "dir": f.normalized() if f.length() > 0.01 else Vector3.FORWARD,
			"hl": (size as Vector3).z * 0.5 if size is Vector3 else 1.1, "hw": (size as Vector3).x * 0.5 if size is Vector3 else 0.4,
			"speed": (vel as Vector3).length() if vel is Vector3 else 0.0, "who": "player", "id": 0})
	return true


# ====================================================================================================== Wirkung

func _on_horn(d: Dictionary) -> void:
	var pos: Vector3 = d.get("pos", Vector3.ZERO)
	var dir: Vector3 = d.get("dir", Vector3.FORWARD)
	var hl := float(d.get("hl", 2.2))
	var hw := float(d.get("hw", 1.0))
	var speed := float(d.get("speed", 0.0))
	var mine := String(d.get("who", "")) == "player"
	stats["cars"] += int(system.sim.hear_horn(Vector2(pos.x, pos.z), Vector2(dir.x, dir.z).normalized(), hl, hw, int(d.get("id", 0))))
	var reach := hl + clampf(B.HORN_REACH + speed * B.HORN_REACH_TIME, 0.0, B.HORN_REACH_MAX)
	var side := dir.cross(Vector3.UP).normalized()
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or not ped.visible or WorldDepth.apart(ped.global_position, pos) or ped.global_position.y > pos.y + B.HORN_LEVEL:
			continue
		var rel := ped.global_position - pos
		var ahead := rel.dot(dir)
		if ahead < hl * 0.5 or ahead > reach or not _hears(ped):
			continue
		if absf(rel.dot(side)) < hw + B.HORN_SIDE:
			_make_way(ped, pos, dir, hw, clampf((ahead - hl) / maxf(speed, 1.0), 0.0, 9.0))
		elif mine and ahead < B.HORN_STARTLE and absf(rel.dot(side)) < hw + B.HORN_STARTLE_SIDE and _rng.randf() < 0.5:
			_startle(ped, pos)


## Auf die Hupe hört, wer auf den Beinen ist und kein Beamter und kein Händler (die bleiben, wo sie sind), kein Verkäufer hinter dem Tresen.
func _hears(ped: Pedestrian) -> bool:
	return ped.role in ["civil", "customer"] and not ped.dead and ped.detail < 2 and not ped.has_meta("crew") and not ped.is_in_group("clerks") \
			and not ped.is_protected()


func _startle(ped: Pedestrian, from: Vector3) -> void:
	if ped.figure_life != null and ped.figure_life.has_method("startle_now"):
		ped.figure_life.call("startle_now", from)
		stats["startled"] += 1


func _make_way(ped: Pedestrian, pos: Vector3, dir: Vector3, hw: float, time_left: float) -> void:
	var id := ped.get_instance_id()
	if _busy.has(id):
		return                                    # ist schon dabei
	_startle(ped, pos)
	# Reaktion: nicht alle im selben Augenblick; kommt der Wagen schnell näher, sofort
	_busy[id] = {"wait": minf(_rng.randf_range(0.12, 0.5), time_left * 0.3), "left": 12.0, "pos": pos, "dir": dir, "hw": hw,
			"speed": B.HORN_RUN if time_left < 2.0 else B.HORN_WALK, "way": ""}


func _tick_people(delta: float) -> void:
	for id: int in _busy.keys():
		var ped := instance_from_id(id) as Pedestrian
		if ped == null or not ped.is_inside_tree():
			_busy.erase(id)
			continue
		var e: Dictionary = _busy[id]
		if float(e["wait"]) > 0.0:
			e["wait"] = float(e["wait"]) - delta
			if float(e["wait"]) <= 0.0:
				e["way"] = ped.make_way(e["pos"], e["dir"], float(e["hw"]) + B.HORN_CLEAR, float(e["speed"]))
				if String(e["way"]) == "":
					_busy.erase(id)
				else:
					stats[e["way"]] += 1
			continue
		e["left"] = float(e["left"]) - delta
		if String(e["way"]) == "aside" and ped.state == Pedestrian.State.ORDER and float(e["left"]) > 0.0:
			continue
		if String(e["way"]) == "aside" and ped.state in [Pedestrian.State.STAND, Pedestrian.State.ORDER] and ped.role == "civil" and not ped.is_in_group("life_people"):
			ped.state = Pedestrian.State.PAUSE         # drüben: weiter seiner Wege, nicht dort stehen bleiben
			ped.pause_time = _rng.randf_range(0.6, 1.8)
		if String(e["way"]) == "aside" or float(e["left"]) < 10.5:
			_busy.erase(id)
