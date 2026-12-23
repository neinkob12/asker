extends RefCounted
## Stellwerte für zerschossene, brennende und explodierende Autos (Auftrag 56, Strang `autos`; Beschreibung docs/autobrand.md).
## Dauer von Brand und Vorwarnung, Druckwelle und Lichtgrenze stehen in `physics_balance.gd` (FIRE_*, EXPLODE_*).

const ENABLED := true

# --- Motor ---
## Haltbarkeit des Motors je Karosserie (100 = normales Auto).
const HEALTH := {"van": 125.0, "rettungswagen": 150.0, "suv": 120.0, "minivan": 115.0, "firetruck": 260.0, "bus_solo": 420.0, "coupe": 95.0, "klein": 92.0}
const HEALTH_DEFAULT := 100.0
## Schaden am Motor je Treffer, Schlüssel = Kurzname der Waffe (`WeaponDefs`, Feld "short"). Schrot: je Kugel, neun je Schuss.
## Mitte des Wagens: Pistole etwa 38 Treffer, Revolver 20, MP 63, Schrot 11 Patronen; vorn am Motor knapp die Hälfte.
const WEAPON := {"Pistole": 3.3, "Revolver": 6.2, "MP": 2.0, "Schrot": 1.25}
const WEAPON_DEFAULT := 2.0
const FRONT_FACTOR := 1.5                # Treffer im vorderen Viertel (Motorraum)
const BODY_FACTOR := 0.8                 # überall sonst
const DENT_SHARE := 0.7                  # so viel Beulenschaden macht derselbe Treffer am fahrbaren Auto

# --- Stufen (Anteil der Haltbarkeit, der noch übrig ist) ---
const SMOKE_BELOW := 0.6                 # heller Rauch
const DARK_BELOW := 0.3                  # dunkler Rauch: Insassen steigen aus und rennen weg

# --- Unfälle ---
const CRASH_FROM := 11.0                 # Aufprall (m/s), ab dem der Motor etwas abbekommt
const CRASH_PER_MS := 3.5                # Schaden je m/s darüber
const CRASH_REAR := 0.4                  # Anteil, wenn nicht vorn getroffen

# --- Kettenreaktion ---
const CHAIN_RADIUS := 9.0                # so weit trifft die Explosion andere Motoren
const CHAIN_DAMAGE := 160.0              # am Ort der Explosion, fällt nach außen auf 0 (2,5 m daneben fängt ein heiles Auto Feuer)
const CHAIN_DELAY := 0.5                 # Sekunden bis das nächste Auto reagiert ...
const CHAIN_DELAY_PER_M := 0.15          # ... und je Meter Abstand
const BURNING_MAX := 4                   # brennen schon so viele, wartet das nächste, bis eines explodiert ist

# --- Bus ---
const BUS_PASSENGERS := 4                # so viele rennen aus den Türen
const BUS_SCALE := 1.6                   # Größe von Feuerball und Druckwelle
const BUS_BLAST := 1.35                  # Reichweite der Druckwelle gegenüber einem Auto

# --- Wrack ---
const WRECK_LIFE := 45.0                 # Sekunden nach dem Knall, ab denen das Wrack verschwindet, sobald niemand hinsieht
const WRECK_FAR := 35.0                  # ... oder der Spieler weiter weg ist
const WRECK_MAX := 150.0                 # danach auf jeden Fall (die Straße muss frei werden)
const WRECKS_MAX := 6                    # mehr stehen nie herum, das älteste geht zuerst

# --- Meldungen ---
const CRIME_SEVERITY := 90               # Explosion, die der Spieler verschuldet hat
const HUD_NEAR := 11.0                   # näher als so ist der Spieler zu Fuß in Gefahr und wird gewarnt
