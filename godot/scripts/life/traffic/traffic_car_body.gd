class_name TrafficCarBody
extends TrafficBody
## Ein Auto des Verkehrs. Wer es ansieht, kann es nehmen („E  Auto nehmen“): `hijack()` gibt Modell, Lack, Lage und Tempo
## zurück, nimmt das Auto aus dem Verkehr und lässt den Fahrer aussteigen (siehe `TrafficSystem.take_over`).
##
## Für den Autoraub (Auftrag 55, System `carjack`, nur über `has_method`/`call` angesprochen): `hold()` hält das Auto an
## (jemand zielt auf den Fahrer), `exit_driver()` lässt ihn aussteigen, `release()` lässt es weiterfahren, `driver_seed()` ist
## der feste Samen, aus dem der Fahrer-Typ gewürfelt wird.

var held := false                         # steht gerade unter Waffengewalt (Hände hoch)


func hijack() -> Dictionary:
	if system == null or veh == null:
		return {}
	held = false
	return system.call("take_over", self)


## Einsatzwagen: "police", "ambulance" oder "fire", sonst leer (Auftrag 56). Der Autoraub hält sie nicht an wie ein gewöhnliches Auto,
## sondern ruft `crew_alarm`.
func emergency_kind() -> String:
	return veh.kind if veh != null and veh.is_emergency() else ""


func crew_alarm() -> bool:
	return system != null and bool(system.call("crew_alarm", self))


## Fester Samen des Fahrers (aus dem Fahrzeug); gleiche Zahl, gleicher Fahrer-Typ.
func driver_seed() -> int:
	return veh.seed_value if veh != null else 0


func vehicle_id() -> int:
	return veh.id if veh != null else -1


## Das Auto hält an. Gibt false zurück, wenn es sich nicht anhalten lässt (Fahrzeug weg).
func hold() -> bool:
	if system == null or veh == null or held:
		return held
	held = bool(system.call("hold_vehicle", self))
	return held


## Hält die Rechnung davon ab, das stehende Auto wegzuräumen; vom Autoraub regelmäßig gerufen.
func keep_held() -> void:
	if held and system != null:
		system.call("keep_held", self)


## Das Auto darf weiterfahren.
func release() -> void:
	if system != null and veh != null:
		system.call("release_vehicle", self)
	held = false


## Der Fahrer steigt aus (ohne Diebstahl); gibt den Passanten zurück oder null. Bewusst ohne Typ `Pedestrian`: Die Klasse zieht
## Autoloads nach sich, und Prüfskripte, die `TrafficCarBody` nennen, würden sonst nicht mehr kompilieren.
func exit_driver() -> Node:
	if system == null or veh == null:
		return null
	return system.call("exit_driver", self) as Node


## Der Fahrer ist wieder eingestiegen: sein Passant gehört nicht mehr zu diesem Auto.
func driver_back() -> void:
	if system != null:
		system.call("take_back_driver", self)
