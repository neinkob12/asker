class_name TrafficVeh
extends RefCounted
## Ein Fahrzeug der Verkehrssimulation (nur Daten). Es fährt auf einem Weg aus Spuren und Bögen (`route`); `rs` ist die Lage
## seiner Mitte auf diesem Weg in Metern ab Wegbeginn, `lane`/`s` dieselbe Stelle als Spur und Bogenlänge.

var id := 0
var kind := "car"                  # "car", "bus", "bike", "scooter", "motorbike", "police", "ambulance", "fire" (Einsatzfahrzeuge, Auftrag 55)
var model := "klein"
var paint := Color.GRAY
var hail := ""                      # Fahrdienst („rueber“, „flitz“, Auftrag 66), leer = keiner
var hail_stop := -1.0              # hier hält er am Rand (Front, im Wegmaß), -1 = kein Halt (setzt `ride_hail.gd`)
var hail_lat := INF                          # so weit rechts darf er dort höchstens stehen (m, gemessen von `RideHail`)
var service := ""                   # Dienstwagen (Auftrag 69: Müllabfuhr, Paketbote …), leer = keiner; Halt über `hail_stop`, gesteuert von `scripts/betrieb/service.gd`
var service_dwell := 60.0           # so lange steht er höchstens an einem Halt (s)
var track := {}                     # Lenkspur beim Ein- und Ausparken (`ParkTrack`): solange sie da ist, folgt er nur ihr
var track_u := 0.0                  # so viele Meter davon sind gefahren
var track_v := 1.7                  # höchstens so schnell
var turn_signal := 0                     # Blinker beim Parken: -1 links, 1 rechts, 0 aus
var service_cap := INF              # Höchsttempo bei der Arbeit (Kehrmaschine, m/s)
var seed_value := 0
var gear := 0                       # Gang des Radfahrers im Verkehr (2 bis 4), 0 = keiner (Auftrag 55, riders3)
var hl := 2.0                      # halbe Länge, halbe Breite der Standfläche
var hw := 0.95
var arm := 1.16                     # Hinterachse so weit hinter der Mitte (Auftrag 63): ihr rollt die Richtung nach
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
# Was das Bild zeigt (Auftrag 56): die Lagen am Anfang und Ende des letzten fertigen Schritts; `pos` kann schon einen Schritt weiter sein
var show_from := Vector2.ZERO
var show_to := Vector2.ZERO
var show_dir_from := Vector2.RIGHT
var show_dir_to := Vector2.RIGHT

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
var halt := 0.0                    # > 0: Vollbremsung nach einem Treffer mit so viel m/s² (Auftrag 66), danach wartet es `halt_hold` Sekunden
var halt_hold := 0.0
var dwell := 0.0
var dwell_total := 0.0             # Standzeit an dieser Haltestelle insgesamt (Türen: Auftrag 56)
var pax_aboard := 0                # Fahrgäste an Bord (Auftrag 56)
var pax_wait := -1                 # Haltestelle, für die schon Wartende hingestellt wurden
var pax_hold := false              # jemand geht noch zur Tür: der Bus wartet (Frist `BUS_HOLD_MAX`)
var ride_hold := false             # der Spieler steht in der Tür oder will gerade hinein (setzt `transit_ride.gd`)
var ride_lock := false             # der Spieler fährt mit: nie als festgefahren aufräumen (Auftrag 56)
var kerbs: Array = []              # Bus: je Halt {c, pull, in, out}: Seitenversatz zum Bordstein (Verweis auf net.buses, Auftrag 56)
var stop_order := false            # Auftrag 63: die Polizei hält den Bus an, er bleibt an der nächsten geraden Stelle stehen (setzt `ride_stop.gd`)
var alarm := false                  # Auftrag 67: Gefahr an Bord, im Stand sind alle Türen auf, auch auf der Strecke (setzt `TrafficSystem.bus_alarm`)
var no_driver := false              # niemand sitzt mehr am Steuer (tot oder geflohen): steht er, bleibt er stehen
var extra_stop := false            # er steht gerade deshalb, nicht an einer Haltestelle
var pax_extra := 0.0               # so lange hat er schon zusätzlich gewartet (s)
var pax_done := false              # Fahrgäste dieses Halts sind schon angestoßen
var stops: Array[float] = []       # Bus: Haltepunkte im Wegmaß (Front)
var next_stop := 0
var line_id := ""
var block_kind := ""               # was es gerade bremst: "vehicle", "line", "rail", "player", "ped", "stop"
var squeeze := 0.0                 # so lange (s) rollt es noch knapp an jemandem am Rand vorbei
var block_at := Vector2.INF         # wo der Mensch steht, vor dem es zuletzt gehalten hat
var block_time := 0.0              # so lange hält ein Spieler es auf
var honk_cd := 0.0
var horn_wait := -1.0              # angehupt (Auftrag 63): so lange dauert es noch, bis er reagiert (< 0: nichts)
var horn_left := 0.0               # so lange beeilt er sich, rückt auf und hält sich rechts
var horn_back := 0.0               # so weit soll er zurücksetzen (er steht dem Hupenden entgegen)
var distance := 0.0
var lead_gap := INF
var refuse := ""                   # warum die Kreuzung zuletzt nicht frei gegeben wurde (zum Prüfen)
var blocked_by := 0               # Kennung des Fahrzeugs, dessen Standfläche den Schritt verhindert hat
# --- Leute im Wagen (Auftrag 67, `car_people.gd`): beides gehört dem Fahrzeug und bleibt, wenn der Körper in der Ferne verschwindet
var people: CarPeople = null       # wer darin sitzt, null = noch nicht ausgewürfelt (oder Bus, Zweirad)
var glass: CarGlass = null         # Zustand der Scheiben
var vacant := false                # alle, die noch leben, sind ausgestiegen
var limp := false                  # der Fahrer ist tot: Der Wagen rollt aus und bleibt liegen
var limp_t := 0.0
var node: Node3D = null            # Darstellung (gehört dem System, nicht der Simulation)
# --- Einsatzfahrzeuge (Auftrag 55, System `wanted`): Sonderrecht, Ziel, Warten am Einsatzort
var siren := false                 # Blaulicht und Sirene an: andere weichen aus, Vorfahrt wird genommen
var horn := true                   # das Martinshorn läuft mit dem Blaulicht (der Spieler schaltet es einzeln, Auftrag 56)
var door_open := false             # Schiebetür des Mannschaftswagens (Auftrag 56)
var crew := 0                      # so viele Einsatzkräfte sitzen noch drin (0 = leer: wer es nimmt, trifft niemanden)
var target_rs := -1.0              # Wegmaß der Fahrzeugmitte, bei dem es hält (-1 = fährt nur durch)
var arrived := false               # steht am Ziel (wartet auf `TrafficSim.release_emergency`)
var job := 0                       # Kennung des Einsatzes beim Besteller (nur durchgereicht)
var em_yield := false              # weicht gerade einem Einsatzfahrzeug hinter sich aus
var em_pass := false               # ein Einsatzfahrzeug fährt gerade an einem Ausweichenden vorbei (versetzt nach links)
var em_gap := INF                  # Abstand des Einsatzfahrzeugs hinter mir, solange ich ausweiche
var em_crept := 0.0                # so lange schleiche ich schon vor ihm her, ohne dass er vorbeikommt (s)
var on_foot := false               # angekommen, weil es nicht weiterging: die Beamten laufen den Rest (Auftrag 56)
var by_player := false             # der Spieler sitzt am Steuer (nur bei dem Stellvertreter seines Wagens, Auftrag 56)
# --- Seitenplan und Entklemmen (`TrafficPursuit`, Auftrag 56)
var lat_goal := 0.0                # dorthin rückt es seitlich (m aus der Spurmitte, rechts positiv)
var lat_vel := 0.0                 # so schnell rückt es gerade (m/s), für die Schräglage im Bild
var passing := false               # ein ziviles Fahrzeug fährt gerade an einem Hindernis vorbei
var plan_left := 0.0               # Sekunden bis zum nächsten Seitenplan
var plan_free := INF               # so weit ist der geplante Versatz frei
var plan_blocker: Variant = null
var goal := Vector2.INF                    # Einsatzwagen: der bestellte Ort (der Halteplatz liegt daneben auf der Straße)
var jam_rounds := 0                        # so oft hat der Wächter schon alles versucht
var leave_run := 0.0                      # > 0: Einsatzwagen auf dem Heimweg, Blaulicht noch so viele Meter an
var lead: TrafficVeh = null                 # Vordermann im letzten Schritt
var side_hold := false                    # Seite an Seite mit einem anderen: Versatz halten, bis er vorbei ist
var held_up := 0.0                 # so lange steht es schon hinter etwas, das nicht wegfährt
var jam := 0.0                     # Wächter: Sekunden fast ohne Fahrt (Einsatzfahrzeug)
var jam_stage := 0                 # 0 nichts, 1 zurückgesetzt, 2 neuer Weg, 3 ausgestiegen
var rev_left := 0.0                # so viele Meter setzt es noch zurück
var turn_t := -1.0                 # Wendeschleife 0..1 (-1: wendet nicht)
var turn_wait := 0.0
var turn_from: Array = []
var turn_to: Array = []
var turn_route: Array[int] = []
var turn_s := 0.0
var turn_goal := -1.0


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
	if alarm:
		return 1.0 if speed < 0.05 and (state == "wreck" or (state == "dwell" and dwell >= DOOR_CLOSE_LEAD)) else 0.0
	if kind != "bus" or state != "dwell":
		return 0.0
	if dwell_total - dwell < DOOR_OPEN_DELAY or dwell < DOOR_CLOSE_LEAD:
		return 0.0
	return 1.0


const DOOR_OPEN_DELAY := 0.8
const DOOR_CLOSE_LEAD := 2.2


## Neu hingestellt oder versetzt: nichts überblenden.
func snap_pose() -> void:
	prev_pos = pos
	prev_dir = dir
	show_from = pos
	show_to = pos
	show_dir_from = dir
	show_dir_to = dir


## Der Schritt ist fertig: Das Bild blendet jetzt von der vorigen zur neuen Lage.
func publish_pose() -> void:
	show_from = show_to
	show_dir_from = show_dir_to
	show_to = pos
	show_dir_to = dir
