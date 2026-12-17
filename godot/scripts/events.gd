extends Node
## Autoload "Events": Nachrichten zwischen den Systemen (Auftrag 54). Kein System ruft ein anderes direkt auf: Wer etwas
## meldet, ruft `Events.send(name, data)`, wer zuhört, `Events.on(name, callable)`. So kann jedes System fehlen, ohne dass ein
## anderes bricht. Die Namen und ihre Felder stehen in docs/auftraege/54-godot-leben-und-spiel.md, Abschnitt "Ereignisse".
##
##   Events.on("shop_entered", func(d: Dictionary) -> void: print(d["shop"]))
##   Events.send("shop_entered", {"shop": self})

signal fired(event: StringName, data: Dictionary)

const HISTORY_MAX := 200

var _listeners := {}          # StringName -> Array[Callable]
var history: Array = []       # die letzten Ereignisse als [Name, Daten] (für Prüfskripte und Fehlersuche)
var log_enabled := false      # druckt jedes Ereignis (Fehlersuche)


## Hört auf ein Ereignis. Der Zuhörer wird von selbst entfernt, sobald sein Objekt nicht mehr lebt.
func on(event: StringName, callback: Callable) -> void:
	if not _listeners.has(event):
		_listeners[event] = []
	var list: Array = _listeners[event]
	if not list.has(callback):
		list.append(callback)


func off(event: StringName, callback: Callable) -> void:
	if _listeners.has(event):
		(_listeners[event] as Array).erase(callback)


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
	for cb in list.duplicate():
		var c: Callable = cb
		if c.is_valid():
			c.call(data)
		else:
			list.erase(cb)


## Wie oft das Ereignis seit dem Start (oder dem letzten `clear_history`) gemeldet wurde; für Prüfskripte.
func count(event: StringName) -> int:
	var n := 0
	for h in history:
		if h[0] == event:
			n += 1
	return n


func clear_history() -> void:
	history.clear()
