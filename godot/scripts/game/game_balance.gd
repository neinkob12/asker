class_name GameBalance
extends RefCounted
## Stellwerte des Gerüsts (Auftrag 54): Karte, Marker, Probe-Mission. Eigene Datei, nicht `balance.gd`.

# Minikarte
const MINIMAP_SIZE := 190.0                # Kantenlänge in Pixeln
const MINIMAP_VIEW_FOOT := 70.0            # so viele Meter zeigt die Karte (Kantenlänge) zu Fuß
const MINIMAP_VIEW_CAR := 130.0            # im Fahrzeug etwas weiter
const MINIMAP_ZOOM_SPEED := 4.0            # Weichheit des Wechsels
const MINIMAP_REFRESH := 0.05              # Neuzeichnen höchstens so oft (Sekunden)

# Große Karte
const BIGMAP_MAX := 700.0                  # größte Kantenlänge in Pixeln

# Marker in der Welt und am Bildrand
const BEAM_HEIGHT := 60.0
const BEAM_RADIUS := 0.35
const EDGE_MARGIN := 46.0                  # Abstand der Pfeile vom Bildrand
const MARKER_MIN_DISTANCE := 5.0           # näher als das blendet die Entfernung aus
const WORLD_MARKER_KINDS := ["mission"]    # nur diese Arten bekommen Lichtsäule und Bildrand-Pfeil

# Farben der Marker (Art -> Farbe)
const COLORS := {
	"mission": Color(1.0, 0.82, 0.25),
	"shop": Color(0.58, 0.88, 0.64),
	"police": Color(0.95, 0.36, 0.3),
	"info": Color(0.52, 0.72, 1.0),
}
const PLAYER_COLOR := Color(1, 1, 1)

# Ziele
const GOTO_RADIUS := 4.0
const TALK_RANGE := 3.5
const PARCEL_RANGE := 3.5

# Probe-Mission
const DEMO_REWARD_DIRTY := 150.0
const DEMO_REWARD_RELATION := 10
const DEMO_DELIVER_SECONDS := 150.0
const DEMO_SALES := 2
const DEMO_ENABLED := true                 # false schaltet die Probe-Mission (und ihre Figuren) ab; Argument --nodemo ebenso
