class_name RescueStretcher
extends Node3D
## Die Trage: Bett mit Holmen an beiden Enden, Scherenbeine, vier Räder. Ihr Ursprung ist die Mitte am Boden, das Kopfende zeigt nach −Z. `bed` ist
## die Höhe der Liege, `legs` die Beine: Beim Einschieben klappen sie ein, die Liege bleibt auf der Höhe des Ladebodens.

const B := preload("res://scripts/rescue/rescue_balance.gd")
const Kit := preload("res://scripts/rescue/rescue_kit.gd")
const FOLD := 0.115                        # m: Liege über dem Boden bei eingeklappten Beinen (Rad und Laufschiene)
const LEG := 1.3

var bed := B.BED_HIGH
var folded := 0.0                          # 0 Beine am Boden, 1 eingeklappt
var top := 0.09
var _bed: Node3D
var _leg_a: Node3D
var _leg_b: Node3D
var _wheels: Array[Node3D] = []
var _blanket: Node3D
var _straps: Node3D
var _last := Vector3.INF


func _init() -> void:
	name = "Trage"
	_bed = Kit.make("Trage_Bett")
	add_child(_bed)
	_leg_a = Kit.make("Trage_BeinA")
	add_child(_leg_a)
	_leg_b = Kit.make("Trage_BeinB")
	add_child(_leg_b)
	for z in [-1.0, 1.0]:
		for x in [-1.0, 1.0]:
			var w := Kit.make("Trage_Rad")
			w.set_meta("at", Vector3(x * 0.262, 0, z * B.LEG_HALF))
			add_child(w)
			_wheels.append(w)
	_straps = Kit.make("Trage_Gurte")
	_straps.visible = false
	_bed.add_child(_straps)
	pose()


## Gurte, dazu für einen Lebenden (`covered`) die Decke von der Brust bis zu den Füßen
func belt(on: bool, covered: Pedestrian) -> void:
	_straps.visible = on
	if on and covered != null and _blanket == null:
		var c := RescueCloth.new()
		c.half = 0.33
		c.z0 = -0.36
		c.z1 = 0.98
		c.floor_y = top + 0.004
		c.paint(Color(0.55, 0.16, 0.13))
		_bed.add_child(c)
		c.drape(RescueCloth.bones_of(covered, _bed.global_transform))
		c.spread(1.0)
		_blanket = c


## Bett- und Beinhöhe übernehmen
func pose() -> void:
	_bed.position.y = bed
	var open := asin(clampf((bed - FOLD) / LEG, 0.0, 0.95))
	var a := lerpf(open, B.LEG_FOLDED * 0.4, folded)
	var mid := bed - 0.04 - B.LEG_HALF * sin(a)
	_leg_a.position.y = mid
	_leg_b.position.y = mid
	_leg_a.rotation.x = -a
	_leg_b.rotation.x = a
	for w in _wheels:
		var at: Vector3 = w.get_meta("at")
		w.position = Vector3(at.x, mid - B.LEG_HALF * sin(a), at.z * cos(a))


## Räder rollen mit dem zurückgelegten Weg
func roll() -> void:
	if _last != Vector3.INF:
		var way := (global_position - _last).dot(global_basis.z)
		for w in _wheels:
			w.rotation.x += way / 0.075
	_last = global_position


## Liegefläche in der Welt (Hüfte des Patienten, Kopf −Z)
func surface() -> Transform3D:
	return global_transform * Transform3D(Basis.IDENTITY, Vector3(0, bed + top - 0.02, -0.13))
