class_name WieseBalance
extends RefCounted
## Stellwerte der Wiesen (Auftrag 67, docs/wiesen.md).

const HERBST := 0.45                       # Jahreszeit der Karte: 0 Sommer, 1 Winter. Die Bäume tragen grünes Laub, also milder Herbst
const WIND_DIR := Vector2(0.93, 0.37)      # wie der schräge Regen (RainFx)
const CALM := 0.12                         # Wind ohne das System `life` („klar“)
## Je Güte der Grafikstufe: Umkreis der Halme (m), Büschel je Quadratmeter, Kacheln, die zugleich rechnen. Fehlt die Güte (niedrig), stehen keine.
const LEVELS := {2: {"range": 27.0, "per_m2": 32.0}, 1: {"range": 17.0, "per_m2": 24.0}}
const LIGHT_FROM := 5.0                    # ab diesem Abstand (m) hat ein Halm nur noch ein Dreieck
const JOBS := 3
const SHOWS_PER_FRAME := 1                 # so viele fertige Kacheln kommen je Bild ins Bild
const KEEP := 12.0                          # so viel weiter weg wird eine Kachel vergessen
const MAX_HEIGHT := 14.0                    # höher über der Wiese (Übersicht, Dach) braucht es keine Halme
const FLOWER_SHARE := 0.05                 # Blümchen je Büschel in einem Kleefleck
## Tritte: Stärke 0 bis 1 (hoch = bleibt länger liegen), Halbmesser in m
const FOOT := [0.62, 0.2]
const TYRE := [0.95, 0.19]
const BIKE := [0.8, 0.1]
const BODY := [0.9, 0.3]
const PRESS_EVERY := 0.05                  # s zwischen zwei Runden
const PRESS_RANGE := 14.0
