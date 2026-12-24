class_name GlassBalance
extends RefCounted
## Werte der brechenden Scheiben (Auftrag 67, docs/details.md, „Scheiben“).

const MAX := 32                          # so viele kaputte Scheiben gibt es zugleich (gleich BRUCH_MAX in shaders/bruch.gdshaderinc)
const SHOW := 90.0                       # m: weiter weg steht eine kaputte Scheibe nicht im Shader (kostet dort nichts)
## Wie eine Quelle wirkt. `fall`: Chance, dass die Scheibe beim ersten Treffer herausfällt; `next`: bei jedem weiteren.
## Eine neue Quelle ist eine Zeile hier und ein Ereignis `glass_hit {pos, dir, source, player, claimed}`.
const SOURCES := {
	"shot": {"fall": 0.25, "next": 0.6},
	"pellet": {"fall": 0.35, "next": 0.5},
	"throw": {"fall": 0.75, "next": 1.0},
	"melee": {"fall": 0.6, "next": 1.0},
	"stab": {"fall": 0.0, "next": 0.2},
	"car": {"fall": 1.0, "next": 1.0},
	"blast": {"fall": 1.0, "next": 1.0},
}
const THROW_SPEED := 6.0                 # m/s: langsamer Geworfenes prallt ab
const CAR_REACH := 2.1                   # m um den Stoßpunkt eines Autos
const CAR_SEVERITY := 0.22
const BLAST_RADIUS := 17.0               # m bei Wucht 1; bis 55 % davon fallen die Scheiben heraus, darüber reißen sie
const BLAST_MAX := 14                    # so viele Scheiben trifft eine Explosion höchstens
const BLAST_FRONTS := 8                  # davon höchstens so viele an Läden
# Laden und Straftat
const ALARM_SECONDS := 28.0
const ALARM_GAP := 40.0                  # s: derselbe Laden schlägt nicht dauernd neu an
const CRIME := "vandalism"
const SCARE := 9.0                       # m: Leute in der Nähe erschrecken
# Danach
const REPAIR_HOUR := 7.0                 # am nächsten Tag ab dieser Uhrzeit ist die neue Scheibe drin
const BOARD_AFTER := 3.0                 # Spielstunden, bis Platten vor dem Loch hängen
const UNSEEN := 32.0                     # m: Platten und neue Scheiben kommen nur, wenn du nicht danebenstehst
const PIECES := 49                       # fallende Stücke je Scheibe
const LYING := 70                        # liegende Scherben je Scheibe
# Aufteilung der Ladenfronten, wie `layout` und `window` in tools/shop_fronts.py
const WIDE_DOOR := ["supermarkt", "drogerie", "kaufhaus", "haushalt", "bank", "baeckerei"]
const DOOR_W := 1.16
const FRONT_DEPTH := 0.205               # Ebene der Scheibe vor der Hauswand
const PANE_LOW := 0.64
const PANE_MID := 2.28
const PANE_HIGH := 2.72
