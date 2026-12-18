class_name CarjackCase
extends RefCounted
## Ein Fall von Autoraub (Auftrag 55): ein Fahrer (oder Zeuge) und was er gerade tut. Nur Daten; das System `carjack` führt sie.
##
## Phasen: "held" (unter Waffengewalt, Hände hoch, das Auto steht), "approach" (rennt zum Dieb oder zum Auto), "grab"
## (Ringkampf an der Tür), "armed" (zielt und schießt), "frozen" (Hände hoch, wartet), "flee" (rennt weg), "reenter"
## (steigt wieder in sein Auto, nachdem die Waffe weg ist), "reclaim" (hat den Dieb herausgezerrt und holt sich sein Auto),
## "leaving" (fährt davon), "done".

var driver: Pedestrian = null
var type := "scared"
var phase := "new"
var vehicle_id := -1                # Fahrzeug im Verkehr (Kennung), −1 bei geparkten Autos
var body: Node3D = null             # das Auto im Verkehr, solange es dort steht (unter Waffengewalt)
var vehicle: Node3D = null          # das fahrbare Auto des Spielers (nach dem Klau)
var stolen := false                 # der Spieler hat das Auto genommen
var rammed := false                 # der Fahrer ist wegen eines Zusammenstoßes ausgestiegen
var parked := false                 # Zeuge eines geparkten Autos (es gab keinen Fahrer)
var resolved := false               # das Ergebnis (`carjack_resolved`) ist schon gemeldet
var result := ""
var age := 0.0
var lost := 0.0                     # so lange schon außer Sicht (> `SEE_DISTANCE`)
var retarget := 0.0
var fire_cd := 0.0
var warn := 0.0
var hit_cd := 0.0
var flee_t := 0.0
var frozen_t := 0.0
var reclaim_t := 0.0
var leave_t := 0.0
var call_t := -1.0                  # Sekunden bis zum Polizeianruf (−1: keiner)
var calls := false
var grab: CarjackGrab = null
var react := 0.0                   # Sekunden, bis der Angreifer losrennt
var regrab := CarjackBalance.GRAB_START
var door := Vector3.ZERO            # Tür des Fahrers (Weltpunkt) zu Beginn
