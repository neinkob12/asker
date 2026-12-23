class_name HandTake
extends Node
## Etwas wirklich nehmen, was in der Welt liegt oder hingehalten wird (Geld auf der Theke, Scheine und Börse eines Überfallenen): Die freie
## Hand streckt sich dorthin, fasst es, und es wandert mit ihr in die Tasche. Liegt es weiter weg als der Arm lang ist, kommt es das letzte
## Stück entgegen. Reine Bildsache: Gezählt ist das Geld schon, mit beiden Händen an der Waffe verschwindet das Ding einfach zu dir.

const OUT := 0.17                      # s bis zum Zugriff
const BACK := 0.46                     # s bis in die Tasche
const ARM := 0.60                      # so weit vor den Augen fasst die Hand höchstens zu (m)
const PALM := Vector3(0.0, -0.018, -0.115)      # hier liegt das Ding in der Hand

var hands: Hands
var thing: Node3D = null
var side := 0
var t := -1.0
var _from := Transform3D.IDENTITY
var _rel := Transform3D.IDENTITY
var _free := false


func _init(h: Hands) -> void:
	hands = h
	name = "Nehmen"
	process_priority = -5


func busy() -> bool:
	return t >= 0.0


## `what` gehört ab jetzt der Hand und wird am Ende gelöscht.
func take(what: Node3D) -> void:
	if t >= 0.0:
		_end()
	thing = what
	t = 0.0
	_from = what.global_transform.orthonormalized()
	side = 0 if hands.gun_drawn else 1
	_free = not (hands.is_busy() or hands.punch_t >= 0.0 or hands.swing_t >= 0.0 or hands.blocking or hands.carry_key != "" \
			or hands.pins[side] != null or (hands.gun_drawn and not (hands._one_handed() or hands.weapon_hold == "pistol")))
	if hands.motion != null:
		hands.motion.daily.stop()


func _process(delta: float) -> void:
	if t < 0.0:
		return
	if not is_instance_valid(thing) or not thing.is_inside_tree():
		_end()
		return
	t += delta
	var eye := hands.get_parent_node_3d().global_transform.orthonormalized()
	var to := _from.origin - eye.origin
	# Der Ort, an dem Hand und Ding sich treffen: beim Ding, aber höchstens eine Armlänge weit und immer vor den Augen
	var meet := eye * _reachable(eye.affine_inverse() * (eye.origin + to.limit_length(ARM)))
	var dir := (meet - eye.origin).normalized()
	var sg := -1.0 if side == 0 else 1.0
	var pose := {"at": meet, "basis": HandFight.hand_basis((dir + eye.basis.x * -sg * 0.25 - eye.basis.y * 0.15).normalized(), (eye.basis.y * 0.75 + eye.basis.x * sg * 0.6).normalized()),
			"palm": PALM, "j": HandGrip.from_curl(PackedFloat32Array(_curl(clampf((t - OUT * 0.8) / 0.07, 0.0, 1.0))), 0.4)}
	if _free:
		if t < OUT:
			hands.pin(side, pose, smoothstep(0.0, 1.0, t / OUT))
		else:
			var u := clampf((t - OUT) / (BACK - OUT), 0.0, 1.0)
			pose["at"] = eye * (eye.affine_inverse() * meet).lerp(Vector3(sg * 0.20, -0.48, -0.22), smoothstep(0.1, 1.0, u))
			hands.pin(side, pose, 1.0)
	var hold := Transform3D((pose["basis"] as Basis) * Basis(Vector3.UP, 0.25 * sg), pose["at"])
	if t < OUT:
		var far := to.length() > ARM + 0.05
		thing.global_transform = _from.interpolate_with(hold, smoothstep(0.55 if far else 0.85, 1.0, t / OUT))
	else:
		thing.global_transform = hold
		thing.visible = t < BACK - 0.05
	if thing.has_method("gather"):                                  # ein Haufen loser Scheine: zusammenraffen
		thing.call("gather", smoothstep(0.3, 1.0, t / OUT))
	if t >= BACK:
		_end()


static func _reachable(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, -0.34, 0.34), clampf(p.y, -0.34, 0.12), clampf(p.z, -ARM, -0.36))


static func _curl(u: float) -> Array[float]:
	var out: Array[float] = []
	for k: float in [0.62, 0.66, 0.70, 0.74, 0.55]:
		out.append(lerpf(0.10, k, u))
	return out


func _end() -> void:
	if _free and hands.pins[side] != null:
		hands.drop_pin(side)
	if is_instance_valid(thing):
		thing.queue_free()
	thing = null
	t = -1.0
	_free = false


func _exit_tree() -> void:
	if is_instance_valid(thing):
		thing.queue_free()
