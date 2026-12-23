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
