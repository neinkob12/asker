class_name TrafficVeh
extends RefCounted
## Ein Fahrzeug der Verkehrssimulation (nur Daten). Es fährt auf einem Weg aus Spuren und Bögen (`route`); `rs` ist die Lage
## seiner Mitte auf diesem Weg in Metern ab Wegbeginn, `lane`/`s` dieselbe Stelle als Spur und Bogenlänge.

var id := 0
var kind := "car"                  # "car", "bus", "bike", "scooter", "police", "ambulance", "fire" (Einsatzfahrzeuge, Auftrag 55)
var model := "klein"
var paint := Color.GRAY
var seed_value := 0
var gear := 0                       # Gang des Radfahrers im Verkehr (2 bis 4), 0 = keiner (Auftrag 55, riders3)
var hl := 2.0                      # halbe Länge, halbe Breite der Standfläche
var hw := 0.95
var accel := 2.2
var comfort := 3.2
var brake := 7.5                   # größte Verzögerung dieses Fahrzeugs (m/s²)
var react := 0.5                   # Reaktionszeit des Fahrers (s), fest aus dem Seed
var react_left := 0.0              # läuft, seit ein Hindernis plötzlich auftauchte
var obs_seen := false              # ein Hindernis im Korridor ist schon bemerkt
var pace := 1.0                    # persönliches Tempo als Anteil des Spurtempos

var route: Array[int] = []
var rstart: Array[float] = []      # Beginn jedes Wegstücks im Wegmaß
var ri := 0
var rs := 0.0
var lane := 0
var s := 0.0
var speed := 0.0
var lat := 0.0                     # seitlich in der Spur, rechts positiv (Räder fahren rechts)
var pos := Vector2.ZERO            # Godot-Koordinaten (x, z) der Mitte und Fahrtrichtung
var dir := Vector2.RIGHT
var prev_pos := Vector2.ZERO
var prev_dir := Vector2.RIGHT

var state := "drive"               # "drive", "dwell" (Bus an der Haltestelle), "wreck" (liegengeblieben nach einem Stoß)
var hazard := false                # Warnblinker
var braking := false
var granted: Array[int] = []       # Wegstücke (Bögen), die dieses Fahrzeug reserviert hat
var next_j := -1                   # erster noch nicht reservierter Bogen auf dem Weg und der Abstand der Front zur Haltelinie
var next_df := INF
var wait := 0.0                    # so lange steht es an der Haltelinie
var still := 0.0                   # so lange fast ohne Tempo
var stuck := 0.0                   # so lange fast ohne Tempo, obwohl es fahren dürfte
var max_stuck := 0.0
var rail_still := 0.0              # so lange steht es in einer Gleiszone
var max_rail_still := 0.0
var in_zone := false
var age := 0.0
var wreck_age := 0.0
var from_edge := false             # kam am Kartenrand herein (zählt beim Verlassen als „durchquert“)
var dwell := 0.0
var dwell_total := 0.0             # Standzeit an dieser Haltestelle insgesamt (Türen: Auftrag 56)
var pax_aboard := 0                # Fahrgäste an Bord (Auftrag 56)
var pax_wait := -1                 # Haltestelle, für die schon Wartende hingestellt wurden
var pax_hold := false              # jemand geht noch zur Tür: der Bus wartet (Frist `BUS_HOLD_MAX`)
var ride_hold := false             # der Spieler steht in der Tür oder will gerade hinein (setzt `transit_ride.gd`)
var ride_lock := false             # der Spieler fährt mit: nie als festgefahren aufräumen (Auftrag 56)
var kerbs: Array = []              # Bus: je Halt {c, pull, in, out}: Seitenversatz zum Bordstein (Verweis auf net.buses, Auftrag 56)
var pax_extra := 0.0               # so lange hat er schon zusätzlich gewartet (s)
var pax_done := false              # Fahrgäste dieses Halts sind schon angestoßen
var stops: Array[float] = []       # Bus: Haltepunkte im Wegmaß (Front)
var next_stop := 0
var line_id := ""
var block_kind := ""               # was es gerade bremst: "vehicle", "line", "rail", "player", "ped", "stop"
var block_time := 0.0              # so lange hält ein Spieler es auf
var honk_cd := 0.0
var distance := 0.0
var lead_gap := INF
var refuse := ""                   # warum die Kreuzung zuletzt nicht frei gegeben wurde (zum Prüfen)
var blocked_by := 0               # Kennung des Fahrzeugs, dessen Standfläche den Schritt verhindert hat
var node: Node3D = null            # Darstellung (gehört dem System, nicht der Simulation)
# --- Einsatzfahrzeuge (Auftrag 55, System `wanted`): Sonderrecht, Ziel, Warten am Einsatzort
var siren := false                 # Blaulicht und Sirene an: andere weichen aus, Vorfahrt wird genommen
var target_rs := -1.0              # Wegmaß der Fahrzeugmitte, bei dem es hält (-1 = fährt nur durch)
var arrived := false               # steht am Ziel (wartet auf `TrafficSim.release_emergency`)
var job := 0                       # Kennung des Einsatzes beim Besteller (nur durchgereicht)
var em_yield := false              # weicht gerade einem Einsatzfahrzeug hinter sich aus
var em_pass := false               # ein Einsatzfahrzeug fährt gerade an einem Ausweichenden vorbei (versetzt nach links)
var em_gap := INF                  # Abstand des Einsatzfahrzeugs hinter mir, solange ich ausweiche


## Ein Einsatzfahrzeug (Streifenwagen, Rettungswagen, Feuerwehr).
func is_emergency() -> bool:
	return kind == "police" or kind == "ambulance" or kind == "fire"


func front() -> float:
	return rs + hl


func rear() -> float:
	return rs - hl


## Bremsweg aus dem aktuellen Tempo bei bequemer Verzögerung, plus der Weg während der Reaktionszeit.
func stopping_distance() -> float:
	return speed * speed / (2.0 * comfort) + speed * react


func lane_at_route_end() -> bool:
	return ri >= route.size() - 1


## Sollwert der Türen eines Busses: auf, solange er an der Haltestelle steht (kurz nach dem Halt bis kurz vor der Abfahrt).
func door_target() -> float:
	if kind != "bus" or state != "dwell":
		return 0.0
	if dwell_total - dwell < DOOR_OPEN_DELAY or dwell < DOOR_CLOSE_LEAD:
		return 0.0
	return 1.0


const DOOR_OPEN_DELAY := 0.8
const DOOR_CLOSE_LEAD := 2.2
