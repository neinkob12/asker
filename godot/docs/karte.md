# Die Karte: Südstadt vom Sachsenring bis zum Rhein (Auftrag 56)

Grundriss aus Overture (echte Straßen, Häuser, Gleise, Grün, Rhein), Ursprung wie im Browser-Spiel: Chlodwigplatz bei (0, 0), x nach Osten,
Godot-z nach Süden (Daten-y nach Norden). **Fläche x −660 … 660, z −440 … 330.** Vorher waren es ±220 m.

| Ort | ungefähr (x, z) |
|---|---|
| Chlodwigplatz, Severinstorburg | (−4, 30), (−8, −8) |
| Severinstraße bis St. Severin | (−45, −150) und weiter nach Norden |
| Bonner Straße nach Süden | (35, 270) |
| Karolingerring, Sachsenring, Ulrepforte | (−100, 65), (−453, −262) |
| Ubierring bis Rheinufer, Bayenturm | (521, −205) |
| Bottmühle | (244, −102) |
| Lutherkirche | (−473, 210) |

## Bauen

`python3 tools/build_world.py`, `build_occluders.py` (Verdeckung, siehe `leistung.md`, Teil F), `build_lanes.py`, `build_tram.py`, `build_map.py`, `build_map_vector.py`, dann `godot --headless --import` und
`tools/build_street_net.py`, `tools/bake_navmesh.gd` (in dieser Reihenfolge; `build_shops.py` danach, wenn sich Türen geändert haben).
**Bordsteine:** `python3 tools/curbs.py` nach `build_world.py` und vor dem `--import` (schreibt `data/curbs.bin`, gehört zu genau diesem Boden, `bordsteine.md`).
**Wiesen:** `python3 tools/build_wiese.py` nach `build_world.py` und vor dem `--import` (schreibt `data/wiese.bin` und `assets/wiese/karte.png`, gehören zu genau diesem Boden, `wiesen.md`).

- `kiez_data.py`: Quelle und `AREA`. Dieselben Grenzen stehen in `scripts/world_area.gd`; `check_map` vergleicht alle Stellen.
- `houses.py`: Aussehen der Häuser nach Straße, `HAND` für einzelne Häuser am Platz, der Severinstraße und der Merowingerstraße nach Fotos.
- `square.py`: Platz, Kreisel, Platanen, U-Bahn-Treppen, Bogenlampen. `greenery.py`: Büsche und Gras.
- `trees.py`: Modelle der Bäume (`assets/props/trees.glb`, von Hand starten, wenn sie sich ändern). Feld `variant` in `placement["trees"]`: 0 Linde,
  1 Säulenpappel (nur Karolingerring Nordseite), 2 und 5 Platane, 3 Ahorn, 4 Birke, 6 junger Baum mit Pfählen, 7 Robinie.
- `skyline.py`: Kulisse in `far.glb`. Die Straßen laufen hinter dem Bauzaun 250 m zwischen Häusern weiter und enden an einer Zeile;
  am anderen Rheinufer Bäume und Häuser, im Norden eine Schrägseil-, im Süden eine Bogenbrücke, dazu ein Frachtschiff, das fährt
  (`WorldBuilder._sail`). Ein Haus hat 14 Dreiecke und den Fassaden-Shader der echten Häuser. Ohne Kollision und Schatten.
- `riverside.py`: Promenade. Bänke, Laternen und Bäume landen in `placement.json`, Poller, Leitern, Treppen und das Ausflugsschiff in `shore.glb`.
- `street_signs.py`: Straßennamen an 100 Kreuzungen (keine zwei Masten näher als 9 m, die eine Straße gemeinsam haben, `CLOSE`), ein Netz je 64-m-Zelle, ein Schriftbild (`street_signs.png`). Sichtweite
  `StreamBalance.STREET_SIGN_RANGE`. Straßennamen sind echt.
- Glas der U-Bahn (`PANE` in `square.py`) bleibt ein durchsichtiges StandardMaterial: `Mats.flat_from` macht jede Fläche deckend.
- `build_world.py` endet mit einer Prüfung der Aufstellung (nichts im Haus, nichts auf der Fahrbahn); sie muss 0 Verstöße melden.
- `shop_slots` in `data/placement.json` beschreibt jede Ladenfront (`x, y` Türmitte, `n` Richtung nach außen, `ln`, `shop`, `kiosk`, `b`, `p`, `q`,
  `seg`, `floors`, `height`, `street`, `front`). Der echte Name aus der Recherche kommt nie in diese Datei.

## Straßen einrichten (Auftrag 65, `tools/street_dress.py`)

Der Platz und die Severinstraße waren voll eingerichtet, die anderen Straßen fast leer: kaum Bügel, Bänke und Schilder, auf den Ringen und in
der Merowingerstraße kein geparktes Auto. Jetzt richtet ein Regelwerk alle benannten Straßen ein. **Das ist kein Abbild der Wirklichkeit:** Lage und
Breite der Straßen sind echt (Overture), was darauf steht, folgt Regeln. Werte je Straßentyp stehen in `PROFILES` (`laden`, `ring`, `wohn`, `ufer`,
`gasse`), welche Straße welches Profil hat, in `PROFILE_OF`. Severinstraße, Platz und Kreisel bleiben, wie sie sind
  (`at_plaza`): Am engen Kreisel wichen Leute neuen Möbeln bis an die Bordsteinkante aus und wurden angefahren.

- **Parkbuchten** (`parking_bays`): Wo am Fahrbahnrand niemand parkt und der Gehweg breit genug ist, schneidet das Skript 2,1 m tiefe Buchten in
  Großpflaster hinein (zwei bis drei Autos, dann eine Insel mit Baum oder Laterne). Dahinter bleiben 2,9 m Gehweg. Frei bleiben Einmündungen,
  Zebrastreifen, Haltestellen, Platz und Kirchplatz. Autos dort tragen in `placement.json` die Marke `bay`.
- **Durchgang** (`tools/passage.py`, Auftrag 66): Neben jedem Ding bleibt auf dem Gehweg eine Gasse von 0,9 m. Ganz am Ende nimmt `build_world.py` weg, was sie
  schließt (auf der ganzen Karte acht Dinge, zuerst Deko), `check_streets.py` prüft dasselbe an der fertigen Welt. Schmale Pfosten (Laternen, Schilder, Poller) bleiben stehen,
  Tische und Stühle vor den Läden zählen nicht mit.
- **Möbel** (`dress`): Bügelreihen, Bänke, Pflanzkästen, Automaten, Litfaßsäulen, Briefkästen, Poller an Ecken, Schilder (P, Halteverbot, Vorfahrt
  gewähren). Alles hält Türen und 1,6 m Gehweg frei. An gut der Hälfte der Bügel lehnt ein Rad (`BIKES_RACK` in `finds_balance.gd`).
- **Markierungen** (`marks`): Querstriche der Parkplätze, Wartelinien vor Hauptstraßen, „30“ in Einfahrten.
- **Bäume** auch in Seitenstraßen (`STREET_TREES`). Müllhaufen an Hauswänden: jedes 25. statt jedes fünfte Haus ohne Laden.

- **Rheinufer** (`tools/verges.py`): Grasstreifen am Bordstein, grüner Mittelstreifen und Bäume alle 7,5 bis 8 m, dahinter der Weg und eine zweite
  Reihe. Vorlage waren neun freie Straßenfotos (Panoramax, CC BY-SA 4.0), nur angesehen: nichts davon ist im Repo oder als Textur im Spiel.
- **Wegenetz**: Poller schneiden das Netz der Leute nur am Platz (`BOLLARDS_NEAR` in `build_street_net.py`), sonst weicht `WalkBlocks` aus. Mit 900
  kleinen Löchern mehr war das Netz beim Start zu spät fertig, und niemand fand in den ersten Sekunden einen Weg. Größe im Blick behalten: rund
  16.000 Flächen sind in Ordnung, 20.000 waren zu viel.

`python3 tools/measure_streets.py` zählt je Straße und 100 m, was dasteht. `python3 tools/check_streets.py` prüft die Mindestwerte der wichtigen
Straßen und dass nichts in einer Bucht oder auf der Fahrbahn steht. Beide lesen nur.

## Prüfen

`tools/check_map.gd`: Grenzen überall gleich, Boden ohne Löcher (Raster 7 m), sichtbarer Boden trägt, Kapseln fallen nirgends durch, jede Spur
führt weiter, an jeder Straße liegt begehbarer Gehweg, an elf neuen Orten fahren Autos und gehen Leute. Dazu `check_bounds` (Fallen).

## Grenzen

Passanten queren keine Fahrbahnen, das Netz besteht aus Häuserblöcken. Dinge, die ein System erst im Spiel aufstellt (Container und Räder von
`finds`), sind im gebackenen Netz nicht ausgespart. Treppen und Schiff am Rhein sind Kulisse, das Geländer hält den Spieler an Land.

## Prüfung: Fassadenteile und Hof (`tools/check_world.gd`)

Jedes Fenster, jede Tür, Gaube, jeder Balkon, Schornstein, jedes Fallrohr, jede Klingel und Hausnummer muss an einem gezeichneten Haus
sitzen: Ein Strahl von draußen (bei Gauben und Schornsteinen von oben) muss dort die Vorderseite einer Hausfläche treffen. Dazu: im Hof der
Wohnung und in der Einfahrt steht kein Baum, Schild oder Möbel. Endet mit Fehlercode, wenn etwas schwebt.

Schwebende Fensterrahmen in einem Bild heißen meist: Die Kamera steht **in** einem Haus. Wände werden nur von außen gezeichnet, die Rahmen
von beiden Seiten. `tools/shoot.gd` meldet das mit „ACHTUNG Bild …: Die Kamera steht in einem Haus“.

## Wege für Leute (Auftrag 56, Runde 4)

Früher waren die Gehwege Inseln: Beamte, Schläger und Sanitäter blieben am Bordstein stehen, niemand ging hinüber. Jetzt gibt es ein
vollständiges Netz auf **einer** Navigationskarte mit vier Regionen (`tools/build_street_net.py` → `data/street_net.json` →
`bake_navmesh.gd` → `navmesh*.res`), die Kante an Kante aneinandergrenzen:

| Region | Ebene | Kosten je Meter (`ActorBalance`) |
| --- | --- | --- |
| `walk` Gehweg | 1 (`Pedestrian.NAV_WALK`) | 1 |
| `cross` Übergang | 2 (`NAV_STREET`) | `CROSS_COST` 1 |
| `road` Fahrbahn | 2 | `ROAD_COST` 2,5 |
| `rail` Gleise | 2 | `RAIL_COST` 4 |

- **Schlendern** sucht nur auf Ebene 1. **Wer ein Ziel hat** (`go_to`, Kampf, Flucht) sucht auf beiden (`NAV_ALL`); alles, was über `go_to` läuft
  (Beamte, Einsatzzug, Rettungsdienst, Begleiter), kann es von selbst. Bahnsteige gehören seit Auftrag 63 zur Region `cross`
  (mit Rampen und Stufen, nie über die Kante, `docs/bahn.md`); die Lücken zwischen parkenden Autos sind nicht im Netz.
- `NavPoints.closest` = nächster Punkt auf dem **Gehweg** (Erscheinen, Schlendern), `NavPoints.closest_any` = auch auf der Fahrbahn (Ziele),
  `NavPoints.on_walk` = liegt der Punkt auf dem Gehweg? `map_get_closest_point` nie direkt: Es kennt keine Ebenen und liefert auch Fahrbahn.
- **Übergänge** (`data/crossings.json`, `scripts/crossings.gd`): wo Fußwege der Karte Fahrbahn oder Gleise queren, dazu alle 45 m einer. Nach einer
  Pause geht ein Passant mit `CROSS_SHARE` (30 %) zu einem in der Nähe, schaut nach links und rechts und geht zügig hinüber. `may_go` fragt den
  Verkehr (`TrafficSystem.can_cross`) und die Bahn (`TramSystem.blocked_in`, sie hat Vorrang) für die ganze Zeit voraus. Nach `CROSS_WISH` Sekunden
  halten die Autos, die noch bequem können (`wish`); wer schon steht, für den gehen alle Wartenden zusammen. Danach hat der Verkehr `CROSS_REST`
  Sekunden Ruhe. Nach `CROSS_GIVE_UP` gibt er auf. Die Strecke steht als Hindernis in der Gruppe `road_obstacles`.
- Gehende mit Ziel schauen auch am Bordstein (bis `STROLL_MAX`), Rennende nicht; vor dem Gleis wartet jeder, wenn binnen `RAIL_AHEAD` Sekunden
  eine Bahn kommt.
- Der Verkehr hat keine Ampeln, deshalb gibt es auch für Fußgänger keine.
- **Wer schlendert, bleibt oben** (Auftrag 66): Würde ihn das Ausweichen auf die Fahrbahn drängen, dreht er ab oder bleibt stehen (`Pedestrian._stay_on_walk`), vor einer kommenden Bahn auch auf
  dem Gehweg. Steht er doch auf der Straße (Schreck, Flucht, Gedränge), geht er als Erstes zurück (`_go_home`). Beides gilt für alle Straßen und Gleise, gefragt wird `NavPoints.on_road`.
- **Etwas im Weg, das dem Netz fehlt** (Bank, Kasten, Aufsteller): Wer nicht vorankommt, geht daran entlang, erst zur Zielseite, dann zur anderen; nach 5 s sucht er ein neues Ziel (`Pedestrian._along_wall`, Werte `WALL_*` in `actor_balance.gd`).
- **Bitte am Übergang** (`Crossings.wish`): Autos halten höchstens `WISH_TIME` (7 s) für einen Wartenden und gar nicht, solange ihn ohnehin die Bahn aufhält. Vorher warteten Auto und Mensch aufeinander, bis das
  Auto verschwand. Über Gleise wartet man länger, bevor man es lässt (`CROSS_RAIL_PATIENCE`).
- **Rennende bremsen vor engen Ecken** (`Pedestrian._corner_pace`), sonst schossen Beamte darüber hinaus und blieben am Fahrkartenautomaten hängen.
- Prüfung: `tools/check_crossing.gd` (Erreichbarkeit, Beamter über die Straße, vier Minuten Querungen); Bild: `tools/shot_crossing.gd`.
