class_name CarjackGrab
extends RefCounted
## Der Ringkampf an der Fahrertür als reine Rechnung (kein Szenenbaum, auch ohne Spiel prüfbar): Ein Balken von 0 (der Spieler
## ist draußen) bis 1 (der Fahrer ist abgewehrt). Der Fahrer zieht ihn laufend zurück, der Spieler füllt ihn mit Tastendrücken,
## Faustschlägen und Schüssen. Zahlen: `CarjackBalance`.

var progress := CarjackBalance.GRAB_START
var pull := 1.0                    # Stärke des Fahrers (Faktor auf `GRAB_PULL_RATE`)
var elapsed := 0.0
var result := ""                   # "" läuft, "won" Spieler gewinnt, "lost" Spieler wird herausgezerrt
var presses := 0
var punches := 0
var shots := 0


func _init(driver_pull := 1.0, start := CarjackBalance.GRAB_START) -> void:
	pull = driver_pull
	progress = start


func is_over() -> bool:
	return result != ""


## Ein Druck auf Leertaste oder E.
func press() -> void:
	if is_over():
		return
	presses += 1
	_add(CarjackBalance.GRAB_PRESS)


func punch() -> void:
	if is_over():
		return
	punches += 1
	_add(CarjackBalance.GRAB_PUNCH)


func shoot() -> void:
	if is_over():
		return
	shots += 1
	_add(CarjackBalance.GRAB_SHOT)


## Der Fahrer landet einen Treffer (Kämpfer) und zieht den Balken zusätzlich zurück.
func hurt(amount: float) -> void:
	if is_over():
		return
	_add(-amount)


func _add(amount: float) -> void:
	progress = clampf(progress + amount, 0.0, 1.0)
	_check()


## Zeit vergeht: Der Fahrer zieht, und er zieht mit der Zeit stärker.
func step(delta: float) -> void:
	if is_over():
		return
	elapsed += delta
	var rate := CarjackBalance.GRAB_PULL_RATE * pull * (1.0 + CarjackBalance.GRAB_ESCALATE * elapsed)
	progress = clampf(progress - rate * delta, 0.0, 1.0)
	_check()
	if result == "" and elapsed >= CarjackBalance.GRAB_MAX_TIME:
		result = "lost"


func _check() -> void:
	if progress >= 1.0:
		result = "won"
	elif progress <= 0.0:
		result = "lost"
