extends RefCounted
## Baustellen des Stadtbetriebs (Auftrag 69). Ein neues Ding ist eine Zeile in `PIECES`; was beim Anfahren wegfliegt, steht in `LOOSE`.

const SITES := 3                         # so viele zugleich auf der ganzen Karte
const DAYS := 4                          # nach so vielen Tagen zieht jede weiter
const CARS := 3                          # Parkplätze je Baustelle
const HALF := 8.2                        # m: halbe Länge
const HOURS := Vector2(7.0, 16.5)
const LUNCH := Vector2(12.0, 12.6)
const PEOPLE := 85.0                     # m: näher arbeitet wirklich jemand
const DROP := 130.0
const FLED := 90.0                       # s nach einem Schreck kommt niemand zurück

## Teil, Ort (+X zum Gehweg, −Z in Fahrtrichtung der Autos), Drehung in Grad
const PIECES := [
	["Bake", Vector3(-0.75, 0, -8.2), 0.0], ["Bake", Vector3(0.45, 0, -8.2), 0.0], ["Bake", Vector3(-0.75, 0, 8.2), 180.0], ["Bake", Vector3(0.45, 0, 8.2), 180.0],
	["Bake", Vector3(-1.02, 0, -5.0), 0.0], ["Bake", Vector3(-1.02, 0, -1.7), 0.0], ["Bake", Vector3(-1.02, 0, 1.7), 0.0], ["Bake", Vector3(-1.02, 0, 5.0), 0.0],
	["Bauzaun", Vector3(1.05, 0, -5.28), 90.0], ["Bauzaun", Vector3(1.05, 0, -1.76), 90.0], ["Bauzaun", Vector3(1.05, 0, 1.76), 90.0], ["Bauzaun", Vector3(1.05, 0, 5.28), 90.0],
	["Grube", Vector3(-0.1, 0, 0.2), 90.0], ["Sandhaufen", Vector3(0.1, 0, 3.4), 20.0], ["Pflasterstapel", Vector3(0.2, 0, -6.6), 90.0], ["Rohr_Stapel", Vector3(-0.2, 0, 6.2), 90.0],
]
const LOOSE := {
	"Bake": {"kind": "bake", "mass": 11.0},
	"Bauzaun": {"kind": "fence", "mass": 20.0},
}
const DIGGER := Vector3(-0.1, 0, -3.4)
const SHOVEL_AT := Vector3(0.45, 0, 2.05)
const HEAP := Vector3(0.1, 0, 3.4)
const OUT := Vector3(0.55, 0, -5.0)
const SHOVEL_TIME := 3.4

## Ablauf des Baggers: Zeit, Ausleger, Stiel, Löffel (Grad), Drehung des Oberwagens
const DIG_TIME := 15.0
const DIG := [[0.0, 42.0, -100.0, -40.0, 0.0], [2.2, 6.0, -62.0, 5.0, 0.0], [4.2, 3.0, -100.0, -45.0, 0.0], [5.6, 6.0, -118.0, -95.0, 0.0], [7.6, 46.0, -112.0, -95.0, 0.0],
		[9.8, 46.0, -105.0, -92.0, 34.0], [11.2, 40.0, -78.0, 8.0, 34.0], [12.2, 44.0, -85.0, 0.0, 34.0], [14.2, 44.0, -100.0, -30.0, 4.0]]
const REST := [28.0, -118.0, -70.0]
const SHOUTS := ["Ey, hier ist Baustelle! Raus da!", "Lebensmüde? Da ist ’ne Grube!", "Absperrung ist kein Vorschlag, Kollege!", "Helm? Nee? Dann raus."]
