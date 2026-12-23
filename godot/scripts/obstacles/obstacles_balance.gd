class_name ObstaclesBalance
extends RefCounted
## Stellwerte für „nichts ist mehr Luft“ (Auftrag 63, docs/hindernisse.md). Meter, Sekunden, m/s, kg.

const ENABLED := true

# --- Räder, Container und Gitter vor dem Auto ---
const LOOSE_LEAD := 0.45                 # s: so früh vor dem Aufprall wird aus dem Bild ein Körper
const LOOSE_NEAR := 1.2                  # m rundum, auch wenn das Auto fast steht (Einparken)
const LOOSE_SIDE := 0.7                  # m neben dem Wagen
const LOOSE_BACK := 9.0                  # m: blieb es unberührt und ist das Auto so weit weg, wird es wieder Bild
const LOOSE_MAX := 24                    # so viele wartende Körper zugleich

# --- Masten, die abbrechen ---
## `speed`: ab diesem Tempo bricht er, darunter hält er das Auto auf. `mass`: Gewicht des Stücks. `keep`: Anteil des Tempos, der bleibt.
## `r`: Radius des Fußes, `hurt`: gerechneter Aufprall für den Schaden als Anteil des Tempos.
const BREAK := {
	"lantern": {"speed": 9.0, "mass": 85.0, "keep": 0.72, "r": 0.12, "hurt": 0.6},
	"litter": {"speed": 5.5, "mass": 14.0, "keep": 0.93, "r": 0.24, "hurt": 0.3},
	"mailbox": {"speed": 8.0, "mass": 45.0, "keep": 0.82, "r": 0.3, "hurt": 0.5},
	"sign": {"speed": 5.0, "mass": 12.0, "keep": 0.94, "r": 0.08, "hurt": 0.3},
	"sign_round": {"speed": 5.0, "mass": 11.0, "keep": 0.94, "r": 0.08, "hurt": 0.3},      # Auftrag 65: Verkehrsschilder
	"sign_square": {"speed": 5.0, "mass": 11.0, "keep": 0.94, "r": 0.08, "hurt": 0.3},
	"sign_triangle": {"speed": 5.0, "mass": 11.0, "keep": 0.94, "r": 0.08, "hurt": 0.3},
}
## Hält immer: Poller, Hydrant, Bank, Fahrradbügel, Schaltkasten, Glascontainer, Baum.
const BREAK_FRAMES := 2.6                # so viele Physikschritte vor der Berührung bricht er (sonst stünde das Auto schon)
const BREAK_PUSH := 0.75                 # Anteil des Autotempos, den der Fuß mitbekommt
const BREAK_MAX := 10                    # so viele abgebrochene Masten zugleich; der älteste steht dann wieder, wenn er weit weg ist
const MEND_DIST := 150.0                 # erst so weit weg vom Spieler …
const MEND_AFTER := 150.0                # … und nach so vielen Sekunden steht er wieder

const SIGN_REACH := 1.0                  # m: so weit vom Pfosten gehören Ecken im Netz der Schilder noch zu ihm

# --- Leute gehen außen herum ---
const WALK_TICK := 0.2                   # so oft werden bewegte Dinge neu eingetragen
const WALK_RANGE := 90.0
const WALK_FRONT := 45.0                 # Tische und Stühle vor den Lokalen: nur in der Nähe
const WALK_MIN_HEIGHT := 0.45            # Niedrigeres (Dosen, Tüten) übersteigt jeder
