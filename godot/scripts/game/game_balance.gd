class_name GameBalance
extends RefCounted
## Stellwerte des Gerüsts (Auftrag 54): Karte, Marker, Probe-Mission. Eigene Datei, nicht `balance.gd`.

# Minikarte
const MINIMAP_SIZE := Vector2(300, 186)    # Größe in Pixeln bei 1600 × 900 (Auftrag 56: breit, unten links)
const MINIMAP_VIEW_FOOT := 125.0           # so viele Meter zeigt die Karte in der Breite zu Fuß
const MINIMAP_VIEW_CAR := 210.0            # im Fahrzeug weiter
const MINIMAP_ZOOM_SPEED := 4.0            # Weichheit des Wechsels
const MINIMAP_REFRESH := 0.033             # Neuzeichnen höchstens so oft (Sekunden), nur nach Bewegung

# Große Karte
const BIGMAP_ZOOM_MAX := 7.0                # so weit lässt sich die Karte heranholen (Vielfaches der ganzen Karte)
const BIGMAP_LABEL_PX := 1.15              # ab so vielen Bildpunkten je Meter stehen auch Namen der Läden da

# Marker in der Welt und am Bildrand
const BEAM_HEIGHT := 60.0
const BEAM_RADIUS := 0.35
const EDGE_MARGIN := 46.0                  # Abstand der Pfeile vom Bildrand
const MARKER_MIN_DISTANCE := 5.0           # näher als das blendet die Entfernung aus
const WORLD_MARKER_KINDS := ["mission", "customer", "drop"]    # nur diese Arten bekommen Lichtsäule und Bildrand-Pfeil

# Farben der Marker (Art -> Farbe)
const COLORS := {
	"mission": UiStyle.MISSION,
	"shop": Color(0.95, 0.9, 1.0),
	"police": UiStyle.LAW,
	"info": Color(0.75, 0.62, 1.0),
	"waypoint": UiStyle.PINK,
	"customer": Color(0.98, 0.6, 0.32),      # Auftrag 56: Bestellung, Lieferant, Ablage
	"supplier": Color(0.78, 0.62, 1.0),
	"drop": Color(0.4, 0.85, 0.88),
	"home": Color(1.0, 0.98, 0.92),          # Auftrag 56: eigene Wohnung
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
