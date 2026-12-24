class_name StreetBalance
extends RefCounted
## Werte für Wasser und Strom am Straßenrand (Auftrag 67, docs/details.md, „Hydrant“ und „Strom“).

# --- Fontäne ---
const FOUNTAINS := 2                     # so viele Hydranten sprudeln zugleich, der älteste versiegt zuerst
const FOUNTAIN_FULL := 70.0              # s voller Druck, dann hat jemand den Schieber zugedreht …
const FOUNTAIN_FADE := 14.0              # … und der Strahl fällt in dieser Zeit zusammen
const FOUNTAIN_HEIGHT := 5.2             # m
const DROPS := 1500                      # Vierecke im Netz (hoch); mittel und niedrig weniger
const DROPS_BY_LEVEL := {1: 1.0, 2: 0.6, 3: 0.35}
const POOL_SIZE := 7.5                   # m Durchmesser der Lache
const POOL_GROW := 26.0                  # s, bis sie ganz da ist
const POOL_DRY := 60.0                   # s, bis sie danach trocken ist
const PUSH_RADIUS := 1.25                # m: hier trifft der Strahl von unten …
const PUSH_CAR := 5.2                    # … und hebt ein Auto (m/s² bei vollem Druck: es wird leichter und wippt, fliegt aber nicht)
const PUSH_LIGHT := 13.0                 # … leichte Dinge fliegen hoch
const WET_RADIUS := 2.6                  # m: wer hier steht, wird nass (Blut geht ab), Feuer geht aus
# --- Strom ---
const LAMP_AIM := 0.30                   # m neben der Lampe trifft ein Schuss sie noch
const LAMP_RANGE := 70.0
const NEIGHBOURS := 5                    # so viele Laternen flackern mit, wenn eine abreißt
const NEIGHBOUR_RADIUS := 75.0
const NEIGHBOUR_TIME := 2.4              # s
const BOX_REACH := 1.7                   # m: Stoß an einen Schaltkasten …
const BOX_SEVERITY := 0.3                # … ab dieser Härte
const BOX_SPARKS := 9.0                  # s lang sprüht er
const BLACKOUT_RADIUS := 85.0            # so weit fällt das Licht aus
const BLACKOUT_MAX := 14
const BLACKOUT_STEP := 0.11              # s: eine Laterne nach der anderen
