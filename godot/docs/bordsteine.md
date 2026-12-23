# Bordsteine und Asphalt (Auftrag 66, Session H)

Rückmeldung des Spielers: Bordsteine schnurgerade, ohne Fugen und Schäden, die kleinen Inseln spitz, das Pflaster davor wie aufgeklebt, im Asphalt lange schwarze Risse.

## Aufbau

| Datei | Aufgabe |
|---|---|
| `tools/curbs.py` | als Bibliothek für `build_world.py`: rundet Ecken und Inseln (`round_corners`), legt das 15 cm breite Band für die Steine an den Gehwegrand (`band`), lässt um kleine Inseln die Rinne weg (`mainland`). Als Skript: teilt die Bordsteinwände aus `ground.glb` in einzelne Steine und schreibt `data/curbs.bin` |
| `scripts/curb_stones.gd` | baut aus `curbs.bin` je Zelle von 32 m ein Netz (eigener Faden, ein Zeichenaufruf), nur im Umkreis von 46 m („hoch“) bzw. 34 m („mittel“) |
| `shaders/curb_stone.gdshader` | Stein, Mörtel mit Moos, Rinnsteine und Teerfuge |
| `shaders/ground_edge.gdshader` | die einfache Kante des Bodens; lässt sich im Umkreis der fertigen Steine weg, mit weichem Übergang |

**In der Ferne bleibt alles einfach.** Die glatte Kante in `ground.glb` ist weiter da: für den Blick aus der Ferne, die Kollision, das Wegenetz, `FindsGround` und die Spuren. Fehlt
`curbs.bin`, steht die Grafik auf „niedrig“ oder „alt“ oder läuft das Spiel mit `-- --steine=0`, sieht man überall nur sie.

Was ein Stein bekommt, steht als Regel in `CurbStones.Builder`: Länge um 1 m (in Kurven kürzer), gerundete Kante, bis zu 14 mm Höhenunterschied, 20 % mit ausgebrochener Ecke, 10 % mit Kerbe, kleine Abplatzer überall,
12 % rund gefahren. In moosigen Fugen wächst Gras, in der Rinne liegt Laub (`_growth`). Korn und raue Fläche kommen aus
einem Granitfeld im Sammelbild (`M_GRANIT`, gebaut in `tools/build_materials.py`, `granite`), jeder Stein nimmt einen eigenen Ausschnitt; Schmutzsaum, Spritzer,
Gummistriche, Schrammen, Risse und Flechten malt der Shader darüber. Gewürfelt wird fest aus der Lage, der Stein sieht also immer gleich aus.

**Was sich an der Form des Bodens ändert:** nur der Grundriss an Ecken (Radius 0,5 m, an Inseln nach ihrer Breite bis 1 m). Höhe (0,14 m), Machart der Kollision und Wegenetz bleiben.

Risse im Asphalt (`ground.gdshaderinc`) sind feiner, heller und nur noch in alten Decken.

## Bauen

Nach `build_world.py` (dort laufen Rundung und Band von selbst mit) und vor dem `--import`:

```bash
python3 godot/tools/curbs.py        # wenige Sekunden, braucht scipy; schreibt data/curbs.bin (840 KB)
```

`curbs.bin` gehört immer zu genau einem `ground.glb`. Wer die Welt neu baut, baut auch die Steine neu, sonst stehen sie daneben (`check_curbs` meldet das).

## Prüfen und ansehen

- `tools/check_curbs.gd` (3 s): jeder Stein sitzt an einer Wand, die ganze Kante hat Steine, nie eine Lücke beim Nachladen, Netze ohne Fehler, Stufen und Schalter. Ohne `curbs.bin` sagt es, dass die Steine nicht geprüft sind.
- `tools/shot_curbs_lab.gd` (nur der Boden, Sekunden), `tools/shot_curbs.gd` (ganzes Spiel, `--blick=x,y,z,x,y,z`).

## Grenzen

- **Absenkungen:** Die 130 Rampen aus `build_world.py` liegen bis auf eine Handvoll unsichtbar im Gehweg (ihre Richtung ist nach innen gerechnet), die sichtbaren wirken wie aufgesetzt. Echte abgesenkte
  Stellen hieße, den Gehweg dort abzusenken: Das ändert Kollision und Wegenetz, und die sollten in diesem Auftrag gleich bleiben. Offen.
- Eine Höhe zwischen Steinen und Belag von wenigen Millimetern ist nur gezeichnet, man stolpert nicht darüber.
