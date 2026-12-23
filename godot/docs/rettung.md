# Rettungsdienst und Feuerwehr: ausgespielte Einsätze (Auftrag 66, Session E)

Ein Rettungswagen oder Löschfahrzeug, das ankommt, spielt den Einsatz wirklich aus: Türen auf, Gerät holen, arbeiten, einräumen, Türen zu, abfahren.
Wann ein Wagen losfährt und wie viele zugleich, bestimmt weiter `wanted` (`fahndung.md`, `police_budget()`); alles ab dem Aussteigen steht hier.

## Die Aufgaben

| Aufgabe | Wann | Was man sieht |
| --- | --- | --- |
| `patch` | leicht verletzt, oder die Trage passt nicht hin | Hecktüren auf, Rucksack und Defibrillator holen, hinknien, umdrehen, untersuchen, verbinden, aufstehen lassen, einräumen |
| `transport` | schwer verletzt | wie oben, dann Trage heraus, zu zweit hinschieben, absenken, umlagern, zudecken und anschnallen, hochstellen, zurückschieben, einladen |
| `revive` | wer sonst sterben würde | Elektroden, Druckmassage und Beatmung im Wechsel, danach wie `transport` |
| `cover` | tot | untersuchen, Tuch zu zweit ausbreiten, abfahren |
| `collect` | zugedeckter Toter, nach `EMS_REMOVE_AFTER` ab der Abfahrt | ein zweiter Wagen holt ihn mit der Trage (nur in der Nähe des Spielers, sonst verschwindet er wie bisher) |
| `hose` | Brand über halber Größe (`FireTarget.size()`) | Rollläden auf, Schlauch vom Pumpenabgang ziehen, Absperrkegel, zu zweit löschen, Schlauch einrollen, Rollläden zu |
| `extinguisher` | kleiner Brand | Rollladen auf, Feuerlöscher, Pulver, Kegel, einräumen |

**Alles sind Daten** in `scripts/rescue/rescue_tasks.gd`: `PLANS` (Aufgabe → Phasen), `PHASES` (Phase → Schritte je Rolle), `SPOTS` (Plätze), `GRIPS`
(Griffe), `PLACES` (wohin Gerät kommt). Welche Schrittarten es gibt, steht im Kopf der Datei. Eine neue Aufgabe braucht dort einen Eintrag und in
`tools/check_rescue.gd` eine Zeit in `TEMPO`; `check_rescue --nur=daten` meldet Tippfehler, unbenutzte Phasen und Aufgaben ohne Prüfung.

## Dateien

| Datei | Was |
| --- | --- |
| `rescue_job.gd` | ein Einsatz: Phasen, Dinge (Tür 0 bis 1, Trage, Tuch …), Plätze, Wege, Abbruch, Aufräumen |
| `rescue_actor.gd` | eine Einsatzkraft: Schritte, Gehen, Ausweichen, Fristen. Führt die Figur über `Pedestrian.climber` |
| `rescue_pose.gd` | Haltung: Aufnahme aus `rescue.res`, Hände per Zwei-Knochen-Rechnung am echten Griff (gemessen), Beine in Gehrichtung |
| `rescue_patient.gd`, `stretcher.gd`, `rescue_cloth.gd` | Verletzter, Trage, Tuch und Decke |
| `rescue_car.gd`, `rescue_kit.gd` | Türen und Rollläden der Wagen, Gerät und seine Griffpunkte |
| `rescue_fire.gd`, `fire_target.gd`, `hose.gd`, `water_jet.gd` | Feuerwehr: Stand, Löschen, Schlauch, Strahl |
| `rescue_balance.gd` | alle Werte |

Modelle: `tools/build_rescue.py` (Gerät), `build_ambulance.py` (Wagen `rettungswagen` mit Raum), `build_firetruck.py`; danach `--import`. Bewegungen:
`tools/build_rescue_anims.py` mit der Liste `rescue_specs.py` → `assets/characters/people/rescue.res` (AndyData und 100STYLE, CC BY 4.0, genannt in
`credits.gd` und `assets/LIZENZ.md`). Für Druckmassage und Türöffnen gab es keine freie Aufnahme: Dort rechnet die Haltung selbst.

## Regeln, die man leicht verletzt

- **Wege:** `RescueJob.route()` fragt das Netz mit `NAV_ALL` (Gehweg und Fahrbahn) und wirft Punkte weg, die im oder dicht am eigenen Wagen liegen: Das
  Netz kennt den Wagen nicht, und wer auf so einen Punkt zugeht, steht für immer vor der Karosserie.
- **Passt es?** Vor dem Start prüfen `_can_pass()` und `_reachable()`. Reicht der Platz nicht, wird aus der Trage ein `patch`, sonst übernimmt der
  kurze Ablauf aus Auftrag 55 (hinlaufen, behandeln, fertig). Der gilt auch weiter als 80 m vom Wagen und weit weg vom Spieler.
- **Volle Terrassen:** Um Tische und Stühle lenkt `WalkBlocks.steer`. Kommt jemand trotzdem 2,5 s nicht näher (`NO_PROGRESS`), geht er geradeaus durch;
  abgebrochen wird erst nach `STUCK_FAR`. Der Bordsteinhilfe immer das gewollte Tempo geben: Nach einem Anstoß ist das echte null, und dann hilft sie nie.
- **Gesten aus dem Figurenvorrat** (kratzen, telefonieren) räumt `RescueActor.drive` ab, sonst hebt der Sanitäter beim Tragen den Arm ans Ohr.
- **Der Verletzte gehört dem Einsatz** (`RescuePatient`, `ped.climber`), solange er läuft. Am Ende muss `release()` laufen, auch bei `finish()`:
  Sonst hält ihn niemand mehr für frei, und das Abholen fällt aus.
- **Feuer** nur über die Schnittstelle in `autobrand.md` (Gruppe `fires`, Ereignis `fire_douse`). Steht der Wagen im Bereich eines Knalls, der noch
  kommt, bleibt die Mannschaft sitzen, bis er vorbei ist (`WAIT_BLAST`, `AFTER_BLAST`).
- **Fristen** zählen ab der Eigendauer eines Schritts, sonst springt die Trage auf langen Wegen ans Ziel.
- **Takt:** `RescueJob.tick` läuft in der Physik. Bei weniger als 60 Bildern laufen mehrere Schritte je Bild.

## Abbruch

`job.abort(grund)`: Schüsse oder Schläge gegen die Mannschaft (`mannschaft`), Wagen geklaut oder zerstört (`wagen`), Verletzter weg oder gestorben
(`verletzter`), nicht hinzukommen (`weg`), zu lange (`zeit`). Alle sind sofort frei, der Verletzte liegt auf dem Boden, Gerät bleibt eine Weile liegen, der Wagen
schließt sich. Danach kommt höchstens `TRIES_MAX`-mal ein neuer Wagen; so lange bleibt der Verletzte liegen.

## Prüfen und ansehen

- `tools/check_rescue.gd` (mit `--fixed-fps 60`): ohne Angabe alles ohne Stadt; `--nur=daten|ablauf|feuer|abbruch|enge|weit`, in der Stadt
  `--nur=stadt|stadtfeuer|stadttot` (`--auto`: ein echtes Auto brennt und geht hoch), `--plan=`, `--genau`. Grenzen: Griff 3 cm, Rutschen 14 % des Wegs,
  kein Aussetzer, kein Gerät bleibt liegen.
- `tools/check_rescue_anims.gd` (Aufnahmen), `tools/film_rescue.gd` (Bildfolge ohne Stadt), `tools/shot_rescue_live.gd` (in der Stadt),
  `tools/shot_rescue_models.gd` (Modelle).
- Rechenzeit, headless gemessen: 45 bis 65 µs im Mittel je Einsatz und Physikschritt, einzelne Spitzen von 2 bis 3 ms (Wegsuche, neue Geräte).

## Offen

- Bewegung nur als Bildfolge gesehen, keine Bildrate, Klang nicht gehört.
- Bei 45 Bildern je Sekunde rutschen die Füße 14 bis 16 % statt unter 14 %. Dieselbe Ursache trifft alle Leute (`check_steps` mit `--fixed-fps 45`
  meldet 24 Fehler bei normalen Passanten): Die Figur rückt in Physikschritten vor, die Haltung im Bildtakt.
- Verletzte auf einem Bahnsteig oder hinter Zäunen bekommen nur den kurzen Ablauf.
