extends Node3D
## Kleine Attrappe von `main` für Bilder und Prüfungen ohne Stadt: ebener Boden, ein gedachter Spieler, keine anderen Systeme.

class FakePlayer:
	extends Node3D
	var velocity := Vector3.ZERO
	var weapon_drawn := false
	var damage_shake := 0.0
	var load_speed := 1.0

var args := {}
var systems := {}
var game_ready := true
var busy_scene := false
var current_vehicle: Node = null
var vehicles: Node3D
var player: FakePlayer
var world: Variant = null
var peds: Variant = null
var menus: Variant = null


func setup() -> void:
	name = "Main"
	player = FakePlayer.new()
	add_child(player)
	vehicles = Node3D.new()
	add_child(vehicles)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(80, 1, 80)
	cs.shape = b
	cs.position.y = -0.5
	floor_body.add_child(cs)
	add_child(floor_body)


func player_pos() -> Vector3:
	return player.global_position


func player_mode() -> String:
	return ""


static func person(parent: Node, seed_value: int, pos: Vector3, yaw := 0.0) -> Pedestrian:
	var p := Pedestrian.new()
	parent.add_child(p)
	p.setup(seed_value)
	p.global_position = pos
	p.look_yaw = yaw
	p.rotation.y = yaw
	p.curious = false
	return p
