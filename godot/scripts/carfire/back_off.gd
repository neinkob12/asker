class_name BackOff
extends RefCounted
## Abstand vor einem Knall (Auftrag 66): führt eine Figur, die sonst Befehlen folgt (Streife, Kunde), ein paar Sekunden vom Feuer weg.

var from: Vector3
var left := 3.6
var _aim := 0.0


static func send(ped: Pedestrian, pos: Vector3) -> void:
	if ped.climber != null or not ped.on_feet():
		return
	var b := BackOff.new()
	b.from = pos
	ped.climber = b


func drive(ped: Pedestrian, delta: float) -> bool:
	left -= delta
	if left <= 0.0 or ped.dead or not ped.on_feet():
		ped.climber = null
		ped.velocity = Vector3(0, ped.velocity.y, 0)
		return false
	_aim -= delta
	if _aim <= 0.0:                                # der Befehl der Streife setzt das Ziel immer wieder zurück
		_aim = 0.3
		var away := ped.global_position - from
		away.y = 0.0
		away = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
		ped.agent.navigation_layers = Pedestrian.NAV_ALL
		ped.agent.target_position = NavPoints.closest_any(ped.get_world_3d().navigation_map, ped.global_position + away * 9.0)
	var was := ped.state
	ped._do_move(delta, 4.4)
	ped.state = was                                # angekommen heißt hier nicht Pause: der Befehl gilt danach weiter
	return true
