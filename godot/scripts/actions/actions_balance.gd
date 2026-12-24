class_name ActionsBalance
extends RefCounted
## Stellwerte für das System „Aktionen“ (Auftrag 55, Strang `actions`): Passanten ausrauben, Taschendiebstahl, Schießen aus dem
## Auto, Werfen und Nahkampf-Feinschliff. Jede Fähigkeit hat einen eigenen Schalter; aus = die Taste tut nichts und nichts davon
## wird gebaut. Zeiten in Sekunden (echte Zeit), Spielzeit in Stunden, Strecken in Metern, Geld in €.

const ENABLED := true                    # Hauptschalter (`-- --actions=0` schaltet das System ebenfalls ab)
const ROB_ENABLED := true                # 1. Passanten ausrauben (Waffe auf eine Figur, E)
const PICK_ENABLED := true               # 2. Taschendiebstahl (von hinten, E halten)
const DRIVEBY_ENABLED := true            # 3. Schießen aus dem Auto
const THROW_ENABLED := true              # 4. Gegenstände aufheben und werfen
const MELEE_ENABLED := true              # 5. Ausweichen, schwerer Schlag, Schubsen, Ausdauer

# --- 1. Ausrauben ---
const ROB_RANGE := 4.5                   # so nah muss man sein, um E zu drücken (die Figur hat die Hände schon oben)
const ROB_TIME := 1.9                    # so lange braucht das Opfer in Panik, bis es dir das Geld hinhält (länger = leichter zu unterbrechen)
const ROB_HESITATE := 0.25               # Tempo des Opfers, solange du nicht hinsiehst
const ROB_LOOK_ANGLE := 30.0             # so weit darf der Blick neben ihm liegen (Grad)
const ROB_MIN := 5.0                     # Beute je Figur (€ Schwarzgeld) von … (größer = reichere Opfer)
const ROB_MAX := 120.0                   # … bis; die Verteilung ist schief (viele kleine, wenige große Beträge)
const ROB_SKEW := 1.7                    # Exponent der Schiefe: größer = mehr kleine Beträge
const ROB_RESIST_BASE := 0.07            # Anteil der Opfer, die sich wehren (Rest gibt nach)
const ROB_RESIST_FIGHT_BONUS := 0.38     # zusätzlich für Figuren mit Charakter „fight“ (ein Viertel aller Passanten)
const ROB_LOCK_HOURS := 3.0              # Spielstunden Sperre je Figur (nicht noch einmal ausrauben)
const ROB_WITNESS_RADIUS := 22.0         # Passanten in dieser Nähe mit Sichtlinie sehen es und rennen weg
const ROB_SEVERITY := 55.0               # Schwere des Verbrechens `robbery_ped` (die Polizei liest `CRIMES`)
const ROB_FREE_SECONDS := 8.0            # so lange bedroht das Zielen die ausgeraubte Figur nicht noch einmal (sie rennt, statt die Hände zu heben)
const ROB_CRY := true                    # die Figur ruft beim Weglaufen um Hilfe (Ton, Warnruf an Umstehende)
const ROB_AIM_HOLD := 0.0                # (reserviert) so lange muss gezielt werden, bis E gilt

# --- 2. Taschendiebstahl ---
const PICK_RANGE := 1.05                 # so nah an den Rücken (m)
const PICK_BACK_ANGLE := 60.0            # Grad: so weit darf man neben der Rückenlinie stehen
const PICK_TIME := 0.8                   # E so lange halten (Balken)
const PICK_BASE_CHANCE := 0.68           # Erfolg bei stehender Figur und schleichendem Spieler
const PICK_LUCK_SPREAD := 0.28           # ± je Figur (fest aus dem Samen: manche merken nichts, manche alles)
const PICK_MOVE_PENALTY := 0.16          # Abzug, wenn die Figur geht
const PICK_SPRINT_PENALTY := 0.22        # Abzug, wenn der Spieler schneller als Gehen läuft
const PICK_MIN := 10.0                   # Beute (€)
const PICK_MAX := 60.0
const PICK_LOCK_HOURS := 4.0             # je Figur nur einmal in dieser Zeit
const PICK_HOLD_GRACE := 0.25            # so lange darf man die Bedingung verlieren, ehe es abbricht
const PICK_NOTICED_SEVERITY := 20.0      # kleine Schwere, wenn die Figur es merkt und schreit
const PICK_NOTICED_FIGHT := 0.4          # Anteil der Bemerkenden, die zurückschlagen (sonst weglaufen)

# --- 3. Schießen aus dem Auto ---
const DRIVEBY_SPREAD := 2.6              # Grad Streuung zusätzlich im Auto (größer = ungenauer)
const DRIVEBY_SPEED_SPREAD := 0.12       # Grad je m/s Fahrtempo dazu
const DRIVEBY_JOLT := {"pistol": 0.14, "revolver": 0.3, "smg": 0.085}      # so sehr rüttelt ein Schuss an der Kamera (`Vehicle.shake`)
const DRIVEBY_MAX_SPREAD := 9.0          # Obergrenze der Streuung
const DRIVEBY_ALLOWED := ["pistol", "revolver", "smg"]   # Schrotflinte und Nahkampfwaffen gehen im Auto nicht
const DRIVEBY_ORIGIN := Vector3(-0.55, 1.15, -0.2)       # Mündungsort im Auto (links, Fensterhöhe; Koordinaten des Wagens)
const DRIVEBY_CASING := true             # Hülse fällt klingelnd neben den Wagen

# --- 4. Gegenstände werfen ---
const THROW_MAX_ITEMS := 40              # so viele Wurfdinge gleichzeitig in der Welt (Deckel)
const THROW_PICK_RANGE := 2.2            # so nah muss ein Ding sein, um E zu bekommen
const THROW_SPEED_MIN := 7.0             # m/s bei sofortigem Loslassen
const THROW_SPEED_MAX := 17.0            # m/s bei vollem Ausholen
const THROW_CHARGE := 0.7                # so lange Halten für vollen Wurf (s)
const THROW_ARC := 0.10                  # Wurfwinkel nach oben (Anteil der Geschwindigkeit, 0 = flach; trifft auf etwa 6 m genau das Fadenkreuz)
const THROW_COOLDOWN := 0.45
const THROW_DAMAGE := 9.0                # Schaden an Passanten (bei vollem Wurf; Betäubung kommt dazu)
const THROW_STUN := 0.5                  # so lange taumelt ein Getroffener (s), ab dieser Stärke
const THROW_SHATTER_SPEED := 4.5         # Glas zerbricht über dieser Aufprallgeschwindigkeit (m/s)
const THROW_LIFETIME := 600.0            # Sekunden, dann verschwindet ein geworfenes Ding (Auftrag 69: Was liegen bleibt, bleibt eine Weile liegen)
const THROW_KINDS := {                   # die vier ersten Arten; alle anderen stehen in `ThrowList.ITEMS`
	"bottle": {"mass": 0.4, "glass": true, "damage": 1.0},
	"stone": {"mass": 0.6, "glass": false, "damage": 1.3},
	"can": {"mass": 0.18, "glass": false, "damage": 0.4},
	"brick": {"mass": 1.4, "glass": false, "damage": 1.8},
}
const THROW_LOT_SEED := 9114             # fester Samen für die Platzierung vor Kneipen und Läden
const THROW_LOT_KINDS := ["kneipe", "kiosk", "spaeti", "bar", "buedchen", "imbiss", "doener"]
const THROW_LOT_PER_SHOP := 2            # so viele Flaschen vor einer passenden Tür
const THROW_LOT_MAX := 8                 # insgesamt (deterministisch, wenige)
const THROW_GIVE_COUNT := 5              # Testmenü „Wurfflaschen erhalten“

# --- 5. Nahkampf ---
const STAMINA_MAX := 100.0
const STAMINA_REGEN := 22.0              # je Sekunde, wenn nichts verbraucht wird
const STAMINA_SPRINT := 9.0              # je Sekunde Sprint (Ausdauer sinkt nur beim Sprinten mit Schlag-Absicht: klein halten)
const STAMINA_HEAVY := 28.0              # je schwerem Schlag
const STAMINA_DODGE := 18.0
const STAMINA_SHOVE := 12.0
const STAMINA_EMPTY_BLOCK := 15.0        # unter diesem Wert gibt es keinen schweren Schlag und kein Ausweichen
const DODGE_DOUBLE_TAP := 0.28           # Doppeltippen A/D innerhalb dieser Zeit (s)
const DODGE_DISTANCE := 2.1              # Schrittweite (m), kurz und schnell
const DODGE_TIME := 0.22                 # Dauer des Schritts
const DODGE_INVULN := 0.25               # Unverwundbarkeit (s) ab Beginn des Ausweichens
const DODGE_COOLDOWN := 0.8
const HEAVY_MIN_HOLD := 0.3              # ab so langem Halten wird der Schlag „schwer“ (kürzer = normaler Schlag)
const HEAVY_SHOW_HOLD := 0.1             # ab hier sieht man die Faust ausholen (Auftrag 56)
const PUNCH_BUFFER := 0.25               # ein Schlag so kurz (s) vor Ende des Cooldowns wird gemerkt und kommt gleich danach
const HEAVY_MAX_HOLD := 0.8              # Kraft steigt bis zu dieser Zeit
const HEAVY_DAMAGE_MULT := 2.4           # Schaden bei voller Kraft (mal `Balance.PUNCH_DAMAGE`)
const HEAVY_THROW := 7.5                 # m/s Wucht (Ragdoll), bei voller Kraft
const COMBO_WINDOW := 1.1                # drei Schläge in dieser Zeit je Schlag = der dritte ist stärker
const COMBO_THIRD_MULT := 1.7
const SHOVE_RANGE := 1.7
const SHOVE_SPEED := 5.0                 # m/s, mit dem die Figur wegtaumelt (kein Schaden)
const SHOVE_COOLDOWN := 0.9
const SHOVE_RAGDOLL_FROM := 8.5          # erst ab dieser Wucht fällt die Figur (Schubsen im Sprint)

# --- Anzeige ---
const BAR_FADE := 2.0                    # Ausdauerbalken blendet aus, wenn voll und so lange ungenutzt (s)
