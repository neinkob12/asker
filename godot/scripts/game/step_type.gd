class_name StepType
extends RefCounted
## Basis aller Arten von Zielen (Auftrag 54, Gerüst). Eine neue Art ist eine Unterklasse, die nur überschreibt, was sie braucht,
## und mit `StepTypes.register("name", MeineArt.new())` angemeldet wird (Beispiel und Felder: godot/docs/missionen.md).
##
## `sys` ist das Gerüst-System (`game_system.gd`): `sys.player_pos()`, `sys.player_mode()`, `sys.resolve(step)`, `sys.place_name(id)`,
## `sys.stat(name)`, `sys.contacts`, `sys.runner` ... `step` sind die Daten aus der Missionsbeschreibung (nur lesen!), `st` ist
## der Laufzeit-Zustand dieses Schritts (leeres Dictionary beim Start, frei beschreibbar, nur Zahlen und Texte).


## Pflichtfelder im Schritt (die Prüfung vor dem Start meldet fehlende).
func required() -> Array:
	return []


## Weitere Prüfung der Felder; gibt eine Fehlermeldung zurück oder "".
func validate(_sys: Node, _step: Dictionary) -> String:
	return ""


## Ereignisse aus `Events`, auf die dieser Schritt wartet (hängt von den Feldern ab).
func events_for(_step: Dictionary) -> Array:
	return []


## Der Schritt beginnt (auch nach dem Laden eines Spielstands).
func start(_sys: Node, _step: Dictionary, _st: Dictionary) -> void:
	pass


## Jedes Bild, solange der Schritt läuft und das Spiel nicht angehalten ist. true = erledigt.
func tick(_sys: Node, _step: Dictionary, _st: Dictionary, _dt: float) -> bool:
	return false


## Ein Ereignis aus `events_for` kam. true = erledigt.
func on_event(_sys: Node, _step: Dictionary, _st: Dictionary, _event: StringName, _data: Dictionary) -> bool:
	return false


## Der Satz oben links. Standard: das Feld `text`.
func text(_sys: Node, step: Dictionary, _st: Dictionary) -> String:
	return String(step.get("text", ""))


## Zähler oder Rest daneben ("2 von 3", "1:42"); leer = keiner.
func counter(_sys: Node, _step: Dictionary, _st: Dictionary) -> String:
	return ""


## Wo der Marker steht: ein Vector3, ein Node3D (der Marker folgt ihm) oder null (kein Marker).
func target(_sys: Node, _step: Dictionary, _st: Dictionary) -> Variant:
	return null


## Der Schritt endet (erledigt, gescheitert oder abgebrochen): aufräumen.
func finish(_sys: Node, _step: Dictionary, _st: Dictionary) -> void:
	pass


## true, wenn die Art die Zeitgrenze `time` selbst verwaltet (sonst zählt der Schritt ab seinem Beginn).
func handles_time() -> bool:
	return false


## Auftrag 56: true, wenn sich der Schritt schon erledigt hat, bevor er beginnt (er wird still übersprungen).
func skip(_sys: Node, _step: Dictionary) -> bool:
	return false
