# Auftrag 66: Wheelies, Anfahren und Räder mit Korb (Godot, Runde 4, Session C, 23.12.2026)

**Anlass (Spieler):** Wheelies mit Strg auf E-Scooter, Rad und Moped. Wer angefahren wird, soll fliegen, fallen und Schaden nehmen wie jeder andere, egal ob auf dem Zweirad
oder zu Fuß. Nachtrag: Geklaute Räder mit rotem Korb wurden beim Fahren zu normalen Rädern.

**Gebaut**

- *Angefahren werden:* ein Ablauf für Spieler und Passanten, zu Fuß und auf jedem Zweirad (`scripts/impact/`, `player_fall.gd`). Tabelle vorher und nachher: `godot/docs/impact.md`,
  „Der Spieler fliegt“. Der Wagen bremst mit 8,5 m/s² statt im selben Bild zu stehen.
- *Wheelies:* Strg halten, Gas dosieren, A und D; Stoppie mit Strg und S, Hüpfer mit dem Fahrrad, Bestwert im Spielstand (`godot/docs/zweiraeder.md`).
- *Räder mit Korb:* fünf Arten abgestellter Räder haben jetzt fahrbare Gegenstücke, auch im Verkehr und im Spielstand (`TwoWheeler.LOOKS`, `tools/shot_bikes.gd`).

**Neue Prüfungen:** `check_player_hit`, `check_wheelie`. Dazu `measure_hits`, `film_hits`, `film_wheelie`, Prüfstand `hit_lab`.

**Geänderte Prüfung:** `check_impact_edge` verlangte, dass der Wagen im selben Bild steht. Das widerspricht dem Auftrag („glaubhaft statt sofort auf 0“). Jetzt muss er sofort die
Warnblinker setzen, innerhalb von 2 s stehen und darf nie stärker als 10 m/s² bremsen. `check_obstacles` prüft zusätzlich, dass ein geklautes Rad sein Aussehen behält. `qa_audit` kennt den
Sturz des Spielers (höchstens 20 s, danach gilt er weiter als Hänger).

**Fremde Dateien, klein:** `life/traffic/` (Bremsen, Übergabe), `obstacles_system.gd`, `run_over.gd`, `finds_chunks.gd`, `saves_system.gd`, `hud.gd` (Platz über dem Tacho).

**Gesehen** (nur Bildfolgen im Prüfstand ohne Stadt): Treffer mit 50 km/h zu Fuß und auf dem Rad, Wheelies mit Rad, E-Roller, Motorrad, Sturz mit dem Moped, Anzeige, alle Räder.
**Nur gemessen:** Bus, Bahn, Einsatzwagen, Wand, Festnahme im Flug, Stoppie, Hüpfer, alles in der echten Stadt. Klang hat niemand gehört, eine Bildrate gibt es nicht.

## Zweiter Teil: Tempo, Akku, Stürze, Aufheben

**Anlass (Spieler):** Fahrrad 25 km/h, E-Scooter 21 km/h und mit Akku, der leer geht. Liegende Zweiräder erst mit Animation aufheben. Nach einem Crash mit dem Mofa soll man fliegen und
weiterpurzeln statt einfach abzusteigen. Mit dem Mofa soll man Leute überfahren können.

**Ursachen und Lösung**

- *Tempo:* Das Rad blieb im dritten Gang bei 19 km/h. Es schaltet jetzt selbst, bis man selbst schaltet. Gemessen 25,0 und 21,0 km/h, auch bei 5 % Steigung.
- *Akku:* feste Startladung je Roller, Anzeige, langsamer unter 15 %, ausrollen, Fußbetrieb, Spielstand.
- *Sturz:* Gerechnet wurde mit dem Tempo **nach** dem Aufprall, also fast null. Jetzt zählt das davor; der Körper fliegt und dreht sich als Ganzes, die Maschine fällt um.
- *Leute:* Ein Zweirad traf nur, wenn sich die Körper berührten. Jetzt läuft dieselbe Prüfung wie beim Auto, in jedem Schritt und über die ganze Lenkerbreite.
- *Aufheben:* `BikeLift`, für alle vier Arten und jede Herkunft der Maschine. Man sieht dabei nur die eigenen Arme: Die Bewegung ist gerechnet, keine Aufnahme; die Hände liegen an Lenker und Sitz.
  Nach der Rückmeldung des Spielers neu für den E-Roller: eine Hand am hochstehenden Griff, er dreht sich beim Hochziehen mit. Ein Video als Vorlage war nicht erreichbar, die Bewegung folgt aus der Lage des Rollers.

Einzelheiten: `godot/docs/zweiraeder.md` („Tempo und Akku“, „Aufheben“), `godot/docs/impact.md` („Eigener Sturz und Leute umfahren“).

**Neu:** `check_bikes`, `measure_bikes`, `film_crash`, `film_lift`. **Geänderte Prüfung:** `check_impact` wartet jetzt, bis der überfahrene Körper still liegt (verlangt weiter „tot“). Je nach Zufall fiel sie
auch auf dem alten Stand durch. `check_obstacles` erwartet bei einem umgefallenen Zweirad jetzt „aufheben“ statt „Aufsteigen“ und dass er danach sitzt; so lange stehen Verkehr und Fahrer still.

**Für andere:** `ImpactBalance.BIKE_UPRIGHT` ist jetzt ein Wörterbuch je Art. **Fremde Dateien, klein:** `player.gd` (Haken `lifting`), `hud.gd`, `hud_speedo.gd`, `saves_system.gd`.

**Gesehen** (nur Bildfolgen im Prüfstand ohne Stadt): Aufheben aller vier Arten, Sturz mit Moped und Motorrad gegen Wand, Auto und Stufe, Sturz mit dem Fahrrad gegen ein Auto, Moped überfährt eine Person,
Akku-Anzeige. **Nur gemessen:** alles andere, auch die Stadt. Klang hat niemand gehört, eine Bildrate gibt es nicht.
