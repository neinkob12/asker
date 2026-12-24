class_name RoomProps2
extends RefCounted
## Möbel und Kleinteile für die neuen Räume (Auftrag 55, Strang shops2): Regale mit Warenfach, Aufsteller, Kleiderstange,
## Friseurstuhl, Fahrrad, Blumeneimer, Geldautomat und mehr. Wie RoomProps alles in ein RoomBatch.
##
## **Warenfächer (`stations`)**: Ein Regal, das man abgreifen kann, meldet sich mit `station()` an. Die Liste kommt im Ergebnis des
## Raums als "stations" zurück; das ShopSystem baut daraus die ansprechbaren Fächer (E nimmt die Ware). Ein Fach ist
## {"pos": Mitte der Vorderseite (lokal), "yaw": Blickrichtung der Vorderseite, "size": Vector2(Breite, Höhe), "ware": Nummer}.
## Die Nummer wählt die Ware der Art (`wares` in shop_kinds.json, modulo Anzahl); -1 = Fach ohne Ware (nur Auslage).
## **Standplätze (`spots`)**: Wo Kunden im Raum stehen oder sitzen können: {"pos", "yaw" (Blickrichtung), "act": "browse"|"sit"|"chair"|"queue"}.

const STEEL := RoomProps.STEEL
const DARK := RoomProps.DARK
const WHITE := RoomProps.WHITE
const WOOD := RoomProps.WOOD


## Vorwärtsrichtung (lokal +Z gedreht um yaw) in Raumkoordinaten.
static func fwd(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))


## Meldet ein Warenfach an. `pos` = Mitte des Bodens des Möbels, `front` = Abstand der Vorderseite von der Mitte, `mid` = Höhe.
static func station(list: Array, pos: Vector3, yaw: float, front: float, width: float, height: float, ware: int, mid := 1.0) -> void:
	var p := pos + fwd(yaw) * front + Vector3(0.0, mid, 0.0)
	list.append({"pos": p, "yaw": yaw, "size": Vector2(width, height), "ware": ware})


## Kunden-Standplatz vor einem Möbel: `dist` m vor der Vorderseite, schaut zum Möbel.
static func spot(list: Array, pos: Vector3, yaw: float, front: float, dist: float, act := "browse") -> void:
	var p := pos + fwd(yaw) * (front + dist)
	list.append({"pos": Vector3(p.x, 0.0, p.z), "yaw": yaw + PI, "act": act})


