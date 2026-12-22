class_name DealBalance
extends RefCounted
## Stellwerte des Handels (Auftrag 56, Strang `handel`): Verhandeln, Markt, Bestellungen, Lieferanten, Ablagen, Aufträge.
## Preise in Euro, Mengen in Gramm, Zeiten in Spielstunden (1 Spielstunde = 80 Sekunden), wenn nichts anderes dabeisteht.
## Die Spielschleife und die Kurve dazu: godot/docs/handel.md, Werkzeug `tools/sim_deal.gd`.

# --- Verhandeln ---
const MOOD_START := 0.55             # Laune am Anfang (0 bis 1), dazu Kundentyp und Vertrauen
const MOOD_PER_TRUST := 0.03
const MOOD_LIMIT := 0.14             # so viel verschiebt die Laune die Schmerzgrenze (von ganz schlecht bis ganz gut)
const LIMIT_SPREAD := 0.07           # Streuung der Schmerzgrenze von Kunde zu Kunde
const CONCEDE := 0.4                 # Anteil der Lücke, um den ein Kunde je Runde nachgibt
const TOO_MUCH := 0.25               # so weit über der Schmerzgrenze ist das Gespräch sofort vorbei
const BULK_DISCOUNT := 0.10          # doppelte Menge: so viel weniger zahlt er je Gramm
const LESS_PRICE := 0.03             # deutlich weniger als gewünscht: so viel weniger zahlt er je Gramm (es lohnt sich kaum)
const SAMPLE_MOOD := 0.16
const SAMPLE_PER_QUALITY := 0.022    # Probe: je Punkt Güte über 1 steigt die Schmerzgrenze um diesen Anteil
const FIRM_MOOD := 0.14              # hart bleiben kostet Laune, wenn es nicht klappt
const WALK_BACK := 0.62              # Weggehen: Grundchance, dass er dich zurückruft (mal Laune)
const CHECK_MOOD := 0.05             # Scheine prüfen (bei Stammkunden doppelt so übel)
const WISH_SWITCH_MOOD := 0.05       # andere Sorte als gewünscht
const LIKE_REFUSE := 0.5             # Beliebtheit darunter: die Sorte nimmt er gar nicht
const TWIST_FROM_SALES := 8          # erst nach so vielen Verkäufen kommt so etwas vor
const TWIST_CHANCE := {"fake": 0.035, "short": 0.05, "ripoff": 0.025}     # je fremdem Kunden: Falschgeld, zu wenig Geld, Abzieher
const TWIST_MAX_TRUST := 2           # wer einem mehr vertraut, macht so etwas nicht
const FAKE_REAL_SHARE := 0.15        # so viel vom Falschgeld ist doch echt

# --- Ruf (0 bis 100) ---
const REP_SALE := 0.3
const REP_FAIR := 0.2
const REP_GREEDY := -0.6
const REP_ORDER := 1.2
const REP_PUNCTUAL := 0.8
const REP_MISSED := -2.5
const REP_JOB := 2.0
const REP_JOB_FAILED := -1.5

# --- Markt (Ecken) ---
const MARKET_SWING := 0.14           # Tageslaune einer Ecke (±)
const MARKET_SATURATION := 0.009    # je verkauftem Gramm sinkt der Preis an der Ecke
const MARKET_SATURATION_MAX := 0.38
const MARKET_RECOVER := 3.0          # so viele Gramm verdaut eine Ecke je Spielstunde
const HEAT_PER_SALE := 7.0           # Ecken-Hitze je Verkauf
const HEAT_PER_GRAM := 0.35
const HEAT_COOL := 4.5               # je Spielstunde
const HEAT_PATROL := 45.0            # ab hier verlegt die Streife ihre Runde an die Ecke
const RUMOR_BONUS := 0.22            # Gerücht: Aufschlag an der Ecke, solange es gilt
const RUMOR_HOURS := 7.0
const RUMOR_EVERY := [9.0, 15.0]

# --- Geruch: Beamte in der Nähe riechen starke Ware ---
const SMELL_RANGE := 7.0             # Meter
const SMELL_FREE := 60.0             # Gramm mal Geruch bis hier fällt nichts auf
const SMELL_FULL := 700.0
const SMELL_GAIN := 7.0              # Aufmerksamkeit je Sekunde bei vollem Geruch

# --- Bestellungen übers Handy ---
const ORDER_FIRST_SECONDS := 25.0    # nach dem ersten Verkauf schreibt der erste Kunde
const ORDER_EVERY := [1.1, 2.1]      # Abstand zwischen zwei Anfragen, wird mit Ruf kürzer
const ORDER_REP_FASTER := 0.45       # bei Ruf 100 so viel kürzer
const ORDER_OPEN_BASE := 2
const ORDER_OPEN_PER_REP := 25.0     # je so viel Ruf eine offene Bestellung mehr
const ORDER_ANSWER := 1.6            # so lange wartet er auf eine Antwort
const ORDER_LEAD := [0.8, 2.2]       # Vorlauf bis zum Zeitfenster
const ORDER_WINDOW := [1.8, 3.0]     # Länge des Zeitfensters
const ORDER_AMOUNT := [1.8, 3.4]     # Menge gegenüber dem Kauf an der Ecke
const ORDER_PER_REP := 0.012         # je Punkt Ruf größere Mengen
const ORDER_AWAY_BONUS := 0.05       # Aufschlag je 100 m Weg vom Chlodwigplatz (Obergrenze unten)
const ORDER_AWAY_MAX := 0.30
const ORDER_PUNCTUAL_SHARE := 0.45   # wer in diesem Anteil des Fensters kommt, ist pünktlich
const ORDER_TIP := 0.08              # Trinkgeld für Pünktliche
const BATTERY_PER_HOUR := 1.6        # Akku des Handys in Prozent; zählt erst, wenn jemand eine Ladestelle anmeldet (Wohnung)
const BATTERY_OPEN := 9.0            # Faktor, solange es offen ist
const BATTERY_CHARGE := 45.0         # Prozent je Spielstunde an der Ladestelle
const ORDER_SMALL_RAISE := 1.06      # bis zu diesem Aufschlag sagt er am Handy sofort ja (wenn seine Grenze es hergibt)
const ORDER_LATE_SHARE := 0.8        # danach gilt der Spieler als spät (Laune sinkt)
const ORDER_REPLY := [1.6, 3.8]      # Sekunden, bis die Antwort kommt
const ORDER_SPAWN_LEAD := 0.35       # so lange vor dem Fenster steht der Kunde schon da
const ORDER_KEEP := 40               # so viele Nachrichten je Gespräch bleiben

# --- Lieferanten ---
const SUPPLIER_SWING := 0.12         # Tagespreis (±)
const SUPPLIER_TRUST_MAX := 10
const SUPPLIER_TRUST_EURO := 260.0   # je so viel Umsatz ein Punkt Vertrauen
const SUPPLIER_TRUST_PRICE := 0.008  # je Punkt Vertrauen so viel billiger
const SUPPLIER_TIERS := [[0, 0.0], [50, 0.04], [100, 0.08], [200, 0.12], [400, 0.16]]    # Mengenstaffel: ab Gramm, Rabatt
const HAGGLE_FLOOR := [0.05, 0.12]   # so viel Nachlass gibt er höchstens (fest je Tag), dazu Vertrauen
const HAGGLE_FLOOR_TRUST := 0.005
const HAGGLE_TRIES := 3
const DROP_FEE := 0.04               # Aufschlag für die Ablage
const DROP_HOURS := [1.0, 2.6]       # bis die Ware in der Ablage liegt
const DROP_KEEP := 14.0              # danach kann sie weg sein
const DROP_STOLEN := 0.5
const TIP_CHANCE := 0.22             # nach einem fairen Geschäft: Chance auf einen Tipp

# --- Aufträge ---
const JOBS_ON_BOARD := 3
const JOB_REFRESH := 8.0             # so oft wechselt ein Angebot
const JOB_BASE := 28.0
const JOB_PER_100M := 13.0
const JOB_REP := 0.008               # je Punkt Ruf so viel mehr Lohn
const JOB_RUN_SPEED := 3.6           # m/s, mit denen die Zeitgrenze rechnet (Luftlinie; Rad und Auto sind schneller)
const JOB_SPARE := 45.0              # Sekunden Luft
const JOB_SNEAK_LIMIT := 55.0        # Aufmerksamkeit, ab der die Kontrolle zugreift
const DEBT_AFTER := 14.0             # so lange lässt sich einer Zeit, bevor es ein Auftrag wird
const DEBT_SELF_PAY := 0.55          # Chance, dass er von selbst zahlt
