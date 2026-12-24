class_name KnifeBalance
extends Object
## Werte für Stechen und Werfen mit dem Messer (Auftrag 66, docs/waffen.md „Messer“).

const STAB_ENABLED := true
const THROW_ENABLED := true

# --- Stich ---
const REACH := 1.6                        # m vom Auge bis zur Haut: So nah muss man sein
const GROW := 0.05                        # m: so viel daneben darf der Blick gehen und trifft noch genau dort
const ARM := 0.76                         # m: Ohne Schritt reicht der Arm so weit
const LUNGE := 0.75                       # m: so weit geht der Körper höchstens mit in den Stich
const MAKE_ROOM := 0.2                    # m: so weit nimmt er höchstens Abstand, wenn er zu dicht steht
const LUNGE_TIME := 0.15                  # s
const SLIP := 0.55                        # m: Ist das Ziel im Trefferbild weiter als so viel außer Reichweite, geht der Stich ins Leere
const DEPTH := {"head": 0.05, "chest": 0.1, "belly": 0.125, "arm": 0.06, "leg": 0.075}      # m: so tief geht die Klinge
const PUSH := 0.35                        # m/s: so schnell wird der Getroffene höchstens weggeschoben
const BLOOD := 0.4                        # Menge am Einstich (1 = Schuss)
const POWER := 1.25                       # Ein gezielter Stich macht mehr als ein Schnitt

# --- Leise von hinten ---
const BACK_ANGLE := 60.0                  # Grad um den Rücken
const BACK_POWER := 2.7                   # fällt einen gesunden Passanten bei Rumpf und Kopf sofort
const QUIET_RADIUS := 7.0                 # m: nur wer so nah ist UND es sieht, erschrickt
const QUIET_FOV := 120.0                  # Grad
const QUIET_CRY := 6.0                    # s: so lange ruft der Getroffene nicht

# --- Wurf ---
const SPEED := 17.0                       # m/s
const AIM_FAR := 14.0                     # m: Entfernung, auf die gezielt wird, wenn nichts im Blick ist
const AIM_MAX := 26.0
const TURN := 3.4                         # m Flug je Umdrehung
const DAMAGE := 40.0
const FLAT_DAMAGE := 0.3                  # Anteil, wenn es mit dem Griff voran trifft
const POINT_DEG := 75.0                   # Grad: so schräg darf die Spitze stehen und es bleibt stecken
const TIP := 0.335                        # m: Spitze vor dem Griff
const THROUGH_GLASS := 2.2                # m: so weit hinter einer Autoscheibe trifft es noch jemanden (Auftrag 67)
const STICK := {"wood": 0.045, "earth": 0.07, "plastic": 0.04, "tyre": 0.05, "body": 0.11}
const TYRE_GROW := 0.05                   # m
const FLIGHT_MAX := 5.0                   # s
const FALL_OUT := Vector2(9.0, 15.0)      # s: steckt es in jemandem, der weiterläuft, fällt es nach so langer Zeit heraus
const MAX_KNIVES := 6                     # so viele liegen höchstens herum
