extends RefCounted
## Alle Zahlen und Sätze der Schlägereien (Auftrag 63, docs/schlaegerei.md). Was eine einzelne Figur im Kampf tut, steht in `Balance.FIGHT_*`.

const ENABLED := true
const SEED := 6311
const TICK := 0.2                        # s zwischen zwei Blicken auf die Lage
const MAX_FIGHTERS := 3                  # mehr gehen nie zugleich auf den Spieler los

# --- Umstehende mischen sich ein ---
const JOIN_ENABLED := true
const JOIN_RANGE := 11.0                 # m um die Schlägerei
const JOIN_CHANCE := 0.45                # je Schlägerei: überhaupt jemand
const JOIN_AFTER := 2                    # nach so vielen Schlägereien ohne Hilfe kommt sicher jemand
const JOIN_SECOND := 0.3                 # … und davon noch ein Zweiter
const JOIN_DELAY := [0.9, 2.2]           # s, bis er losgeht
const FIGHT_MEMORY := 20.0               # s ohne Schlag, dann beginnt eine neue Schlägerei
const BACK_OFF := 4.5                    # m: wer so nah steht und nicht mitmacht, geht aus dem Weg

# --- Streit suchen ---
const TROUBLE_ENABLED := true
const TROUBLE_EVERY := [150.0, 330.0]    # s zu Fuß unterwegs, bis wieder jemand Streit sucht
const TROUBLE_RETRY := 6.0
const TROUBLE_RANGE := [4.0, 13.0]       # m Abstand, aus dem er kommt
const TROUBLE_WALK := 1.75               # m/s
const TROUBLE_BUMP := 0.95               # m: so nah rempelt er
const TROUBLE_GIVE_UP := 9.0             # s: so lange läuft er dir dafür nach
const TROUBLE_PUSH := 1.6                # m/s Stoß für den Spieler
const TROUBLE_WAIT := 2.6                # s nach dem Spruch: dann entscheidet sich, ob er zuschlägt
const TROUBLE_FIGHT := 0.55              # Anteil, der zuschlägt, wenn du stehen bleibst
const TROUBLE_LEAVE := 4.5               # m: gehst du so weit weg, lässt er es gut sein

const JOIN_LINES := ["Lass meinen Kumpel in Ruhe!", "Ey, such dir einen in deiner Größe!", "Zwei gegen einen? Mir egal.", "Jetzt reicht dat aber!"]
const HIT_LINES := ["Willste Ärger? Kannste haben!", "Dat war dein letzter Fehler!", "Komm her, du!", "Haste sie noch alle?"]
const LOST_LINES := ["Is ja gut! Is ja gut!", "Hör auf, ich hab genug!", "Schon gut, du hast gewonnen."]
const BUMP_LINES := ["Kannste nicht gucken, wo du läufst?", "Haste en Problem, oder wat?", "Wat stehste hier so blöd rum?", "Mach Platz, du Vogel!"]
const LEAVE_LINES := ["Ja, hau bloß ab!", "Dacht ich mir. Nix dahinter.", "Schönen Tag noch, du Held."]
const COOL_LINES := ["Lohnt sich nicht mit dir.", "Ach, lass stecken."]
