# Mitarbeiter in den Läden (Auftrag 64)

Jeder der 22 Innenräume (`Rooms.ROOMS`) hat Leute in passender Arbeitskleidung, die hinter der Theke etwas tun. Aussehen und Handgriffe stehen
in eigenen Dateien; `shop_system.gd` (`make_clerk`) schließt sie nur mit drei Zeilen an.

| Was | Wo |
|---|---|
| Aussehen je Raum (rein, ohne Autoloads) | `scripts/shops/clerk_look.gd` (`ClerkLook.outfit`, `ROOMS`) |
| Handgriffe, Blick, Nicken | `scripts/shops/clerk_work.gd` (`ClerkWork.attach`, `ACTS`, `ROOMS`) |
| Dinge in der Hand und auf der Theke | `scripts/shops/clerk_props.gd` (`mesh`, `hold`) |
| Arbeitskleidung bauen | `tools/people_work.py`, Aufruf `tools/build_people.py --arbeit` |
| Bilder | `tools/shot_clerks.gd` (Theke ohne Stadt, `--ort=laden` in den echten Räumen) |
| Prüfung | `tools/check_clerks.gd` (mit `--fixed-fps 60`, `-- --nur=haende` nur die Hände) |

## Kleidung

- Neue Teile: Polo, Hemd mit aufgekrempelten Ärmeln, Kochjacke, Kittel, Blazer, Latzschürze, Halbschürze, Arbeitsschürze mit Werkzeug, Krawatte,
  Maßband, Geschirrtuch, Scheren-Holster, Kochmütze, Haube, Bandana. Dazu ein Namensschild mit erfundenem Vornamen (Schrift bis 4 m).
- Wer es ist, steht fest in der Kennung des Ladens: Alter, Geschlecht, Körperbau, Haare, Farben und Beiwerk.
- **Gebrauchsspuren maßvoll:** Flecken und Wischer kommen aus `stain` und `dust` je Raum, `WEAR` dämpft sie überall gemeinsam. Benutzt, aber
  gewaschen; die Prüfung lässt höchstens 0,45 Deckkraft zu. Bank, Optiker, Drogerie und Kleidung haben keine Flecken.
- **Passanten bleiben, wie sie waren:** `PersonLook.roll` würfelt für alle bisherigen Rollen dasselbe. Neu sind nur die Farbplätze `tag` und
  `tag2` am Ende. In `parts.bin` stehen die alten Teile unverändert vorn, die neuen dahinter. `check_clerks` vergleicht beides mit
  Prüfsummen. Wer die *alten* Teile oder den Wurf absichtlich ändert, muss diese Summen neu nehmen.

Ein neuer Raum braucht je einen Eintrag in `ClerkLook.ROOMS` und `ClerkWork.ROOMS`; ein neues Kleidungsstück kommt in `people_work.py` dazu, danach
`build_people.py --arbeit` (rund 40 s) und `--import`. Das Skelett ändert sich dabei nicht, `build_gaits.gd` ist also nicht nötig.

## Handgriffe

Wischen, aufstützen, Arme verschränken, schneiden, Glas polieren, Brille putzen, kassieren, Geld zählen, schreiben, blättern, falten, Blumen binden,
schrauben, frisieren, scannen und einräumen (nur, wenn die Person sich wegdreht). Jeder Raum hat seine Auswahl mit Gewichten.

- `ClerkWork` ist ein Skelett-Modifier nach Haltung und Atmung, vor dem Blick und vor „Hände hoch“. Ablauf: ruhen, heben, arbeiten, senken.
- Die Arme gehen per IK zum Ziel (höchstens 1,5 m/s). Flache Hände sinken, bis eine Fingerspitze anliegt; **keine Fingerspitze kommt in die
  Platte**, sonst hebt sich die ganze Hand (`_sunk`). Kleine Leute verschränken die Arme nicht, sie lägen auf Plattenhöhe.
- An der Theke bleibt die „redende“ Standanimation der Passanten aus (`idle_var`): Sie schwänge die Hände durch die Kante.
- Der Mitarbeiter steht höchstens 0,75 m hinter der Thekenmitte, sonst reichen die Arme nicht. `info["clerk"]` zieht mit.
- **Sofort aus** (0,12 s, Dinge weg) bei allem außer ruhigem Stehen am Platz: Bedrohung, Weg zur Kasse, Verfolgung, Schlag, Sturz, K. o., Tod.
- Der Kopf wechselt zwischen Arbeit, Kunden und Spieler. Kommt der Spieler herein, nickt die Person einmal.
- Aufwand: jenseits von 12 m nichts, darunter rund 0,05 ms je Bild. Draw Calls: höchstens zwei Dinge in der Hand und ein Gegenstand auf der
  Theke, dazu das Namensschild unter 4 m.

## Offen

Bewegungen sind nur an Standbildern und Zahlen beurteilt. Buchseiten blättern nicht wirklich um, Blumen, Schere und Messer verändern nichts am
Gegenstand auf der Theke. Kugelschreiber und Schraubenschlüssel sitzen von ganz nah betrachtet lose zwischen den Fingern.
