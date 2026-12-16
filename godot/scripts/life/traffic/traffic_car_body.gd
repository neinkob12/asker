class_name TrafficCarBody
extends TrafficBody
## Ein Auto des Verkehrs. Wer es ansieht, kann es nehmen („E  Auto nehmen“): `hijack()` gibt Modell, Lack, Lage und Tempo
## zurück, nimmt das Auto aus dem Verkehr und lässt den Fahrer aussteigen (siehe `TrafficSystem.take_over`).


func hijack() -> Dictionary:
	if system == null or veh == null:
		return {}
	return system.call("take_over", self)
