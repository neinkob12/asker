class_name HudFade
extends RefCounted
## Einblenden bei Bedarf (Auftrag 56, Strang hud): Eine Anzeige meldet `poke()`, steht eine Weile und blendet weich aus.
## `node.visible` geht erst aus, wenn sie ganz verschwunden ist (dann rückt in einer Spalte alles nach).

var node: CanvasItem
var hold := 5.0                    # so lange steht sie nach dem letzten `poke`
var left := 0.0
var keep := false                  # bleibt, solange wahr (etwa: Taste „alles zeigen“, Wert kritisch)
var hide_when_gone := true
var speed_in := 9.0
var speed_out := 2.2


func _init(n: CanvasItem, hold_seconds := 5.0, start_visible := false) -> void:
	node = n
	hold = hold_seconds
	left = hold if start_visible else 0.0
	node.modulate.a = 1.0 if start_visible else 0.0
	if hide_when_gone:
		node.visible = start_visible


func poke(seconds := -1.0) -> void:
	left = maxf(left, hold if seconds < 0.0 else seconds)


func off() -> void:
	left = 0.0


func shown() -> bool:
	return keep or left > 0.0


func tick(delta: float, force := false) -> void:
	left = maxf(left - delta, 0.0)
	var on := keep or force or left > 0.0
	var a := node.modulate.a
	a = move_toward(a, 1.0 if on else 0.0, delta * (speed_in if on else speed_out))
	if a != node.modulate.a:
		node.modulate.a = a
	if hide_when_gone and node.visible != (a > 0.004):
		node.visible = a > 0.004
