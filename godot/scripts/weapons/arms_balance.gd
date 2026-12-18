class_name ArmsBalance
extends RefCounted
## Stellwerte und Schalter des Strangs „arms“ (Auftrag 55): neue Waffen, Nahkampf, Waffenhändler-Sortiment. Die Werte einer
## Waffe selbst stehen in `WeaponDefs`, Blut, Panik und Polizei in `CrimeBalance`. Zeiten in Sekunden (echte Zeit).

# --- Schalter (false = die Neuerung ist aus, das Spiel verhält sich wie vor Auftrag 55) ---
const ENABLED := true                    # alles aus: nur noch die Pistole, wie vorher
const MELEE_ENABLED := true              # Schläger und Messer (Nahkampfwaffen)
const MELEE_PANIC_ENABLED := true        # Passanten in der Nähe eines Treffers rennen weg (sonst bleibt es bei der Schlägerei allein)
const AUTO_FIRE_ENABLED := true          # Dauerfeuer der Maschinenpistole
const KNOCKBACK_ENABLED := true          # Revolver und Schrot stoßen Getroffene zurück (`knockback` der Waffe)
const PELLETS_ENABLED := true            # Streukegel der Schrotflinte (aus: ein Strahl)
const BLEED_ENABLED := true              # Blutung nach einem Messerstich
const WHEEL_ENABLED := true              # Mausrad wechselt die Waffe
const DEALER_ROTATION_ENABLED := true    # nicht jeden Tag steht alles beim Händler im Angebot

# --- Auswahl ---
const SWITCH_COOLDOWN := 0.25            # Sekunden Pause nach dem Wechsel, ehe geschossen oder geschlagen wird
const BAR_SHOW_TIME := 2.6               # so lange bleibt die Auswahlleiste nach einem Wechsel sichtbar (weggesteckt)

const BLOOM_HOLD_FACTOR := 1.6           # Streuung des Dauerfeuers klingt erst ab, wenn so viele Schussabstände nichts fiel

# --- Nahkampf ---
const MELEE_TARGET_HEIGHT := 1.05        # Höhe über dem Boden, auf die ein Ziel im Kegel gezählt wird (Brust)
const MELEE_BODY_RADIUS := 0.32          # Körperbreite eines Passanten (Abstand wird um diesen Wert verkürzt)
const MELEE_LOS_HEIGHT := 1.2            # Höhe, auf der die Sicht zum Ziel geprüft wird (Wände zählen)
const MELEE_SEVERITY := 40.0             # Schwere des Verbrechens `assault` (Schlag)
const MELEE_SEVERITY_STAB := 55.0        # ... bei einem Stich
const MELEE_PROP_SPEED := 6.0            # Stoß auf leichte Gegenstände (m/s), mal Kraft
const MELEE_PANIC_DELAY_MAX := 0.7       # Reaktionszeit der Zeugen: bis so viele Sekunden, je nach Abstand
const MELEE_RIDER_DAMAGE_SCALE := 0.35   # Hieb auf einen Fahrer im Verkehr: Anteil des Waffenschadens, den `take_punch` bekommt
const MELEE_HIT_MARK_TIME := 0.18        # Trefferanzeige in der Bildmitte

# --- Blutung (Messer) ---
const BLEED_DRIP_INTERVAL := 1.1         # Sekunden zwischen zwei Tropfen (Fleck am Boden)
const BLEED_DRIP_SIZE := 0.28            # Größe eines Tropfens (m)
const BLEED_MAX_TRACKED := 12            # so viele Blutende werden gleichzeitig verfolgt

# --- Waffenhändler ---
const DEALER_STOCK_CHANCE := 0.62        # Chance je Waffe (außer Pistole), heute im Angebot zu sein
const DEALER_MIN_EXTRA := 2              # mindestens so viele Waffen außer der Pistole stehen im Angebot
const DEALER_STOCK_SEED := 90417         # fester Samen (mit dem Spieltag gemischt)
const DEALER_CHROME := 330.0             # Höhe von Überschrift, Text, Meldung und „Tschüss“ über und unter der Liste (Fensterhöhe minus das)
const DEALER_LIST_MAX := 540.0           # so hoch wird die Liste höchstens, danach scrollt sie
const DEALER_PISTOL_ALWAYS := true       # die Pistole gibt es immer (sonst steckt man ohne Waffe fest)
