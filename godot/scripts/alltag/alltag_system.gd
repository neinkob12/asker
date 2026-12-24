class_name AlltagSystem
extends Node
## Was Leute und Tiere nebenbei tun (Auftrag 69 H, docs/alltag.md): Dinge in den Händen, Gründe unterwegs zu sein, Reaktionen auf dich, Tiere.
## Jeder Teil ist ein Node aus `AlltagBalance.PARTS` und darf fehlen (setup, tick, clear, cheats, save, load_state wie bei `DetailsSystem`).
## Abschalten: `-- --alltag=0` alles, `-- --alltag=carry,animals` nur diese.
## Ereignisse hinaus: `alltag_dropped {ped, kind, pos, by}` (jemandem fällt etwas herunter), `alltag_helped {ped, count}` (du hast geholfen),
## `alltag_petted {animal}`, `alltag_litter {pos, kind}` (jemand lässt Papier fallen).

const B := preload("res://scripts/alltag/alltag_balance.gd")
const SAVE_ID := "alltag"

var game: Node
var parts := {}
var cost := {}                           # Kurzname -> geglättete Zeit je Bild in µs
var peak := {}
var last := {}                            # µs im letzten Bild
var stats := {}                          # Zähler für Prüfungen und Testmenü
var rng := RandomNumberGenerator.new()
var audio: AlltagAudio
var _ticks: Array = []
var _talk := 0.0
var ready_now := false                   # Modelle, Tiere und Klänge sind geladen (im Hintergrund, sonst stockte das Bild 0,3 s)
var _task := -1
var _keep: Array = []
var clock := 0.0                         # Spielsekunden, seit das System läuft (hält bei Pause an)
var eye := Vector3.ZERO                  # Kamera, einmal je Bild
var ahead := Vector3.FORWARD
var _posers := {}                        # Kennung der Figur -> AlltagPose (ihr Takt läuft hier)


func setup(g: Node) -> void:
	game = g
	name = "Alltag"
	rng.seed = 6969
	var args: Dictionary = g.get("args") if g.get("args") != null else {}
	var want := String(args.get("alltag", "all"))
	if want == "0":
		return
	audio = AlltagAudio.new()
	audio.name = "Klang"
	add_child(audio)
	for key: String in B.PARTS:
		var path := String(B.PARTS[key]["file"])
		if (want != "all" and want != "1" and not want.split(",").has(key)) or not ResourceLoader.exists(path):
			continue
		var node: Node = (load(path) as GDScript).new()
		node.name = key.to_pascal_case()
		add_child(node)
		parts[key] = node
		cost[key] = 0.0
		peak[key] = 0.0
	for key: String in parts:
		parts[key].call("setup", self)
		if parts[key].has_method("tick"):
			_ticks.append([key, parts[key]])
	_keep.append(load("res://assets/characters/people/rescue.res"))      # Knien beim Schuhebinden; im Hilfsfaden bleibt dieses Laden mit echtem Bild hängen
	_task = PoolWait.add(_warm, "Alltag")
	Events.on("cheats_collect", _on_cheats)
	GameState.register_section(SAVE_ID, _save, _load, _reset)


func _exit_tree() -> void:
	Events.off("cheats_collect", _on_cheats)
	if _task >= 0:
		PoolWait.done(_task)
		_task = -1


func _warm() -> void:
	ShopModels.warm()
	AlltagModels.warm_all()
	for f in ResourceLoader.list_directory(AlltagAudio.DIR):
		_keep.append(load(AlltagAudio.DIR + f))
	if parts.has("animals"):
		for k: String in AnimalData.COATS:
			AlltagAnimal.load_kind(k)


static func level() -> int:
	return int(GraphicsLevel.LADDER[GraphicsLevel.current.step]["level"]) if GraphicsLevel.current != null else 1


func part(key: String) -> Node:
	return parts.get(key)


func carry_give(ped: Pedestrian, key: String) -> Dictionary:
	return part("carry").call("give", ped, key) if part("carry") != null else {}


func count(what: String, by := 1) -> void:
	stats[what] = int(stats.get(what, 0)) + by


func _process(delta: float) -> void:
	if not ready_now:
		if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
			return
		PoolWait.done(_task)
		_task = -1
		ready_now = true
	if not bool(game.get("game_ready")):
		return
	_talk = maxf(_talk - delta, 0.0)
	clock += delta
	for id: int in _posers.keys():
		var p: Variant = _posers[id]
		if not is_instance_valid(p):
			_posers.erase(id)
		else:
			(p as AlltagPose).time += delta
	_look_who(delta)
	var lv := level()
	for t: Array in _ticks:
		if lv > int(B.PARTS[t[0]]["level"]):
			continue
		var t0 := Time.get_ticks_usec()
		(t[1] as Node).call("tick", delta)
		var us := float(Time.get_ticks_usec() - t0)
		cost[t[0]] = lerpf(float(cost[t[0]]), us, 0.02)
		last[t[0]] = us
		peak[t[0]] = maxf(float(peak[t[0]]), us)


## Wer hinter der Kamera geht, braucht keine gerechneten Hände: jedes Bild ein Sechstel der Leute
func _look_who(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	eye = cam.global_position
	ahead = -cam.global_basis.z
	var n := Engine.get_process_frames() % 6
	var i := 0
	for id: int in _posers:
		i += 1
		if i % 6 == n:
			var ap: AlltagPose = _posers[id]
			var on := seen(ap.ped.global_position) if is_instance_valid(ap.ped) else false
			if ap.active != on:
				ap.active = on


## Grob im Blick, mit Rand (rund 65 Grad um die Blickrichtung) oder ganz nah: billiger als `in_view`, für Dinge, die sich sonst schlafen legen
func seen(p: Vector3) -> bool:
	var to := p - eye
	var d := to.length()
	return d < 3.0 or to.dot(ahead) > d * 0.42


# ------------------------------------------------------------------------------------------------ Gemeinsames der Teile

func player_pos() -> Vector3:
	return game.player_pos()


func on_foot() -> bool:
	return game.player_mode() == "" and not GameState.down and not bool(game.busy_scene)


## Drinnen oder unter der Erde: Dort ruht der Alltag der Straße.
func indoors() -> bool:
	if WorldDepth.is_below(player_pos()):
		return true
	var shops: Variant = game.systems.get("shops")
	if shops != null and shops.current_shop() != null:
		return true
	var home: Variant = game.systems.get("home")
	return home != null and bool(home.get("inside"))


func rain() -> float:
	var l: Variant = game.systems.get("life")
	return float(l.call("rain_amount")) if l != null and l.has_method("rain_amount") else 0.0


func hour() -> float:
	return GameState.hour


func map() -> RID:
	return game.get_world_3d().navigation_map


## Gebaute, lebendige Figuren im Umkreis, nächste zuerst: [[Abstand, Figur], …]
func near(pos: Vector3, reach: float) -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or ped.dead or ped.is_queued_for_deletion() or ped.skeleton == null:
			continue
		var d := ped.global_position.distance_to(pos)
		if d < reach:
			out.append([d, ped])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


func alive(v: Variant) -> bool:
	return is_instance_valid(v) and v is Pedestrian and (v as Pedestrian).is_inside_tree() and not (v as Pedestrian).is_queued_for_deletion() and not (v as Pedestrian).dead


## Freie Figur (Besitzregel, docs/zusammenspiel.md): schlendert, wartet oder steht herum und gehört gerade niemandem.
## Wer aus dem gemeinsamen Vorrat kommt (Marke `reserve`: Busgäste, Fahrgäste, Straßenmenschen), gehört dem System, das ihn geholt hat: Sonst schickt
## es ihn an die Haltestelle zurück, während er hier in der Schlange stehen soll, und er läuft minutenlang hin und her.
func is_free(ped: Pedestrian) -> bool:
	return ped.role == "civil" and not ped.dead and ped.detail < 2 and ped.climber == null and not ped.is_protected() and not ped.wounded and not ped.bleeding \
			and not ped.has_meta("crew") and not ped.has_meta("feel") and not ped.has_meta("alltag") and not ped.has_meta("interactable") and not ped.has_meta("keep_live") \
			and not ped.is_in_group("customers") and not ped.is_in_group("clerks") and not ped.is_in_group("life_people") \
			and not ped.has_meta("reserve") \
			and not String(ped.name).begins_with("Fahrgast") and not String(ped.name).begins_with("Busgast") and not String(ped.name).begins_with("Wart") \
			and ped.cross.is_empty() and ped.state in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE, Pedestrian.State.STAND]


## Eine Figur für eine Handlung nehmen und wieder hergeben. `feel` lässt andere Systeme die Finger von ihr.
func take(ped: Pedestrian, why: String) -> void:
	ped.set_meta("alltag", why)
	ped.set_meta("feel", "alltag")
	ped.set_meta("keep_live", true)
	hold_still(ped)


## Steht und tut nichts anderes (`_do_stand` würde sonst gleich einen Zeitvertreib anfangen)
func hold_still(ped: Pedestrian) -> void:
	ped.stand_still(false)
	ped._clear_act()
	ped.act = "alltag"
	ped.act_time = 1.0e9
	ped.stand_timer = 1.0e9
	ped.stand_yaw = ped.look_yaw


func let_go(ped: Variant) -> void:
	if not is_instance_valid(ped):
		return
	var p := ped as Pedestrian
	for m in ["alltag", "feel", "keep_live", "schlange"]:
		if p.has_meta(m):
			p.remove_meta(m)
	var ap := poser(p, false)
	if ap != null:
		ap.rest()
	if p.state == Pedestrian.State.STAND and p.act == "alltag":
		p.act_time = 0.2
		p.stand_timer = 2.0


## Haltungsschicht einer Figur (wird angelegt, wenn `make`)
func poser(ped: Pedestrian, make := true) -> AlltagPose:
	var p: Variant = _posers.get(ped.get_instance_id())
	if p != null and is_instance_valid(p):
		return p
	if not make or ped.skeleton == null:
		return null
	var ap := AlltagPose.new()
	ap.name = "AlltagPose"
	ap.ped = ped
	ped.skeleton.add_child(ap)
	if ped.foot_lock != null:
		ped.skeleton.move_child(ped.foot_lock, -1)          # die Füße setzt weiter `PedFeet` zuletzt
	_posers[ped.get_instance_id()] = ap
	return ap


func drop_poser(ped: Pedestrian) -> void:
	var p := poser(ped, false)
	if p != null:
		_posers.erase(ped.get_instance_id())
		p.queue_free()


## Jemand sagt etwas (Untertitel und Stimme laufen über `feel`, damit nie zwei zugleich reden). false = gerade redet schon jemand.
func say(ped: Pedestrian, lines: Array, reach := 11.0, force := false) -> bool:
	var feel: Variant = game.systems.get("feel")
	if feel == null or lines.is_empty() or _talk > 0.0 or ped.global_position.distance_to(player_pos()) > reach:
		return false
	if not feel.call("quiet") and not force:
		return false
	_talk = 2.5
	feel.call("say", feel.call("name_of", ped), String(lines[rng.randi() % lines.size()]), ped)
	return true


func in_view(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(p)


## Höhe der Straße unter einem Punkt (NAN, wenn dort nichts ist)
func ground(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.8, 0), p - Vector3(0, 2.5, 0), 1)
	var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else NAN


func sound(key: String, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	if audio != null:
		audio.play(key, pos, db, pitch)


# ------------------------------------------------------------------------------------------------ Testmenü, Spielstand

func _on_cheats(d: Dictionary) -> void:
	if not ready_now:
		return
	for key: String in parts:
		if parts[key].has_method("cheats"):
			parts[key].call("cheats", d["add"], d["place"])


func _save() -> Dictionary:
	var out := {}
	for key: String in parts:
		if parts[key].has_method("save"):
			out[key] = parts[key].call("save")
	return out


func _load(d: Dictionary) -> void:
	_reset()
	for key: String in parts:
		if parts[key].has_method("load_state"):
			parts[key].call("load_state", d.get(key, {}))


func _reset() -> void:
	for key: String in parts:
		if parts[key].has_method("clear"):
			parts[key].call("clear")
