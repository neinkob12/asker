extends Node
## Autoload "Events": Nachrichten zwischen den Systemen (Auftrag 54). Kein System ruft ein anderes direkt auf: Wer etwas
## meldet, ruft `Events.send(name, data)`, wer zuhört, `Events.on(name, callable)`. So kann jedes System fehlen, ohne dass ein
## anderes bricht. Die Namen und ihre Felder stehen in docs/auftraege/54-godot-leben-und-spiel.md, Abschnitt "Ereignisse".
##
##   Events.on("shop_entered", func(d: Dictionary) -> void: print(d["shop"]))
##   Events.send("shop_entered", {"shop": self})

signal fired(event: StringName, data: Dictionary)

const HISTORY_MAX := 200

var _listeners := {}          # StringName -> Array von [Callable, Kennung des Besitzers]
var history: Array = []       # die letzten Ereignisse als [Name, Daten] (für Prüfskripte und Fehlersuche)
var log_enabled := false      # druckt jedes Ereignis (Fehlersuche)


## Hört auf ein Ereignis. Der Zuhörer wird von selbst entfernt, sobald sein Objekt nicht mehr lebt. Die Kennung des Besitzers
## wird hier gemerkt: Bei einer Lambda mit freigegebenem Besitzer ist auf `is_valid()` kein Verlass (es liest das gelöschte
## Objekt und sagt je nach Speicherinhalt ja), der Aufruf endete dann mit Signal 11 beim zweiten Laden der Szene.
func on(event: StringName, callback: Callable) -> void:
	if not _listeners.has(event):
		_listeners[event] = []
	var list: Array = _listeners[event]
	for e: Array in list:
		if e[0] == callback:
			return
	list.append([callback, callback.get_object_id()])


func off(event: StringName, callback: Callable) -> void:
	if not _listeners.has(event):
		return
	var list: Array = _listeners[event]
	for i in range(list.size() - 1, -1, -1):
		if list[i][0] == callback:
			list.remove_at(i)


## Meldet ein Ereignis an alle Zuhörer. Die Daten sind ein Dictionary mit den Feldern aus dem Auftragsdokument.
func send(event: StringName, data: Dictionary = {}) -> void:
	if log_enabled:
		print("[Ereignis] ", event, " ", data)
	history.append([event, data])
	if history.size() > HISTORY_MAX:
		history.pop_front()
	fired.emit(event, data)
	if not _listeners.has(event):
		return
	var list: Array = _listeners[event]
	for e: Array in list.duplicate():
		if is_instance_id_valid(e[1]):
			(e[0] as Callable).call(data)
		else:
			_drop(list, e)


func _drop(list: Array, entry: Array) -> void:
	for i in list.size():
		if is_same(list[i], entry):
			list.remove_at(i)
			return


## Wie oft das Ereignis seit dem Start (oder dem letzten `clear_history`) gemeldet wurde; für Prüfskripte.
func count(event: StringName) -> int:
	var n := 0
	for h in history:
		if h[0] == event:
			n += 1
	return n


func clear_history() -> void:
	history.clear()
