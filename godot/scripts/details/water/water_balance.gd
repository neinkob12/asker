class_name WaterBalance
extends RefCounted
## Werte für Rhein und Pfützen (Auftrag 67, docs/wasser.md). Neue Arten sind Zeilen in `FLOAT` bzw. `EXITS`.

# --- Fluss ---
const LEVEL := WorldBounds.WATER_LEVEL          # −2,4
const FLOW := 0.85                              # m/s, längs des Ufers nach Norden (−Z)
const FLOW_BANK := 0.3                          # Anteil direkt an der Kaimauer …
const FLOW_FULL := 14.0                         # … ab so viel Abstand (m) strömt es voll
const RIM_FROM := 26.0                          # so weit vor dem Kartenrand lässt die Strömung nach …
const RIM_STOP := 9.0                           # … und hier drückt eine Gegenströmung zurück
const RIM_PUSH := 2.6                           # m/s: stärker als ein Schwimmer
const QUAY_TOP := 0.1                           # Oberkante der Kaimauer als Körper (knapp unter dem Gehweg)
const QUAY_DEEP := 9.0

# --- Geländer ---
const RAIL_OFF := 0.35                          # so weit landeinwärts steht es (wie `WorldBounds._add_shore`)
const RAIL_TOP := 1.145
const RAIL_LEN := 2.4
const RAIL_BREAK := 4.0                         # m/s quer durchs Geländer, ab da bricht ein Auto durch
const RAIL_KEEP := 0.86                         # so viel Tempo bleibt
const RAIL_HURT := 0.4                          # Wucht fürs Auto (Anteil des Tempos)
const RAIL_PIECES := 10                         # höchstens so viele abgerissene Stücke
const RAIL_MEND := 140.0                        # so weit weg vom Spieler steht es wieder

# --- Treppen (tools/riverside.py: STAIRS_AT, STAIR_LEN; gemessen vom Südende des Ufers) ---
const STAIRS_AT := [52.0, 176.0, 300.0, 424.0]
const STAIR_MID := 3.5
const STAIR_V := -0.95
const STAIR_W := 1.7
const FIX_EVERY := 11.0                         # Leitern und Reifen: alle 11 m, jede dritte Stelle eine Leiter
const FIX_FROM := 6.0

## Wo man aus dem Wasser kommt. `reach` so nah muss man sein, `time` so lange klettert man, `text` der Hinweis.
const EXITS := {
	"stairs": {"reach": 1.9, "time": 0.9, "text": "E  An Land gehen"},
	"ladder": {"reach": 1.7, "time": 3.0, "text": "E  Leiter hochklettern"},
	"tyre": {"reach": 1.5, "time": 2.7, "text": "E  An der Kaimauer hochziehen"},

}

# --- Schwimmen ---
const SWIM_SPEED := 1.25
const SWIM_SPRINT := 1.95
const SWIM_ACCEL := 2.6
const EYE_OVER := 0.2                           # Augen über dem Wasserspiegel
const STROKE := 1.75                            # s je Schwimmzug
const TIRED_FROM := 70.0                        # s im Wasser, ab da wird man langsamer …
const TIRED_FULL := 160.0
const TIRED_SPEED := 0.62                       # … bis auf diesen Anteil. Ertrinken gibt es nicht
const START_DEPTH := 1.05                       # so tief müssen die Füße im Wasser sein

# --- Personen ---
const PED_FLOAT := 1.3                          # s treibt jemand nach dem Sturz, bevor er schwimmt
const PED_SPEED := 1.05
const PED_MAX := 6                              # so viele schwimmen höchstens, die übrigen verschwinden ungesehen
const DEAD_FLOAT := 45.0                        # s bis ein Toter ungesehen verschwindet
const DEAD_MAX := 5

# --- Schwimmende und sinkende Dinge ---
## `lift`: Auftrieb durch Gewicht, wenn es ganz untertaucht (über 1 schwimmt es, unter 1 sinkt es). `flood`: s bis es vollgelaufen ist,
## `lift_end` danach. `front`: so viel schneller läuft es vorn voll. `drag`: Bremsen durchs Wasser je s. Die Art steht in `kind`, sonst zählt `default`.
const FLOAT := {
	"default": {"lift": 1.25, "drag": 1.6},
	"car": {"lift": 2.1, "flood": 13.0, "lift_end": 0.62, "front": 0.45, "drag": 1.5},
	"bus": {"lift": 2.0, "flood": 22.0, "lift_end": 0.62, "front": 0.4, "drag": 1.4},
	"wheeler": {"lift": 0.35, "drag": 2.2},
	"bin": {"lift": 2.4, "flood": 60.0, "lift_end": 1.15, "drag": 1.5},
	"bin120": {"lift": 2.6, "flood": 60.0, "lift_end": 1.15, "drag": 1.5},
	"bin240": {"lift": 2.6, "flood": 70.0, "lift_end": 1.15, "drag": 1.5},
	"crate": {"lift": 2.8, "drag": 1.6},
	"box": {"lift": 3.0, "flood": 40.0, "lift_end": 1.05, "drag": 1.8},
	"bag": {"lift": 1.9, "drag": 2.0},
	"cone": {"lift": 1.6, "drag": 2.0},
	"ball": {"lift": 7.0, "drag": 1.4},
	"bottle": {"lift": 1.5, "drag": 2.4},
	"beer": {"lift": 1.5, "drag": 2.4},
	"can": {"lift": 1.8, "drag": 2.4},
	"chair": {"lift": 1.12, "drag": 2.0},
	"table": {"lift": 1.2, "drag": 1.9},
	"parasol": {"lift": 1.2, "drag": 2.2},
	"rail": {"lift": 0.0, "drag": 1.4},
	"metal": {"lift": 0.0, "drag": 1.4},
}
const CAR_OUT := 0.62                           # so weit vollgelaufen: Der Spieler muss raus
const CAR_ENGINE := 0.45                        # so tief (Anteil der Höhe) steht das Wasser, dann geht der Motor aus
const GONE_DEPTH := 2.6                         # so weit unter Wasser ist nichts mehr zu sehen: weg damit
const BODIES_MAX := 24

# --- Spritzer ---
const SPLASH_MIN := 1.2                         # m/s, darunter nur Ringe
const RINGS_MAX := 40
const RING_EVERY := 0.55                        # s zwischen zwei Ringen um etwas, das treibt
const FAR := 90.0                               # weiter weg wird nichts gezeichnet

# --- Pfützen ---
const PUDDLE_FAR := 32.0                        # m um den Spieler
const PUDDLE_MIN := 2.2                         # m/s, darunter spritzt nichts
const PUDDLE_WHEELS := 40                       # Räder je Bild
const WET_REACH := 2.6                          # m seitlich vom Rad
const WET_SPEED := 5.0                          # m/s, ab da wird man nass
const WET_TIME := 55.0                          # s bis die Kleidung wieder trocken ist
const TRACK_LEN := 13.0                         # m nasse Spur nach einer Pfütze
const TRACK_TIME := 14.0                        # s bis sie getrocknet ist (im Regen kürzer sichtbar, weil alles nass ist)
const TRACKS_MAX := 220
