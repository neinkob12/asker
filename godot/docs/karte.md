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

`python3 tools/build_world.py`, `build_lanes.py`, `build_tram.py`, `build_map.py`, dann `godot --headless --import` und
`tools/bake_navmesh.gd` (in dieser Reihenfolge; `build_shops.py` danach, wenn sich Türen geändert haben).

- `kiez_data.py`: Quelle und `AREA`. Dieselben Grenzen stehen in `scripts/world_area.gd`; `check_map` vergleicht alle Stellen.
- `houses.py`: Aussehen der Häuser nach Straße, `HAND` für einzelne Häuser am Platz, der Severinstraße und der Merowingerstraße nach Fotos.
- `square.py`: Platz, Kreisel, Platanen, U-Bahn-Treppen, Bogenlampen. `greenery.py`: Büsche und Gras.
- `build_world.py` endet mit einer Prüfung der Aufstellung (nichts im Haus, nichts auf der Fahrbahn); sie muss 0 Verstöße melden.
- `shop_slots` in `data/placement.json` beschreibt jede Ladenfront (`x, y` Türmitte, `n` Richtung nach außen, `ln`, `shop`, `kiosk`, `b`, `p`, `q`,
  `seg`, `floors`, `height`, `street`, `front`). Der echte Name aus der Recherche kommt nie in diese Datei.

## Prüfen

`tools/check_map.gd`: Grenzen überall gleich, Boden ohne Löcher (Raster 7 m), sichtbarer Boden trägt, Kapseln fallen nirgends durch, jede Spur
führt weiter, an jeder Straße liegt begehbarer Gehweg, an elf neuen Orten fahren Autos und gehen Leute. Dazu `check_bounds` (Fallen).

## Grenzen

Passanten queren keine Fahrbahnen, das Netz besteht aus Häuserblöcken. Dinge, die ein System erst im Spiel aufstellt (Container und Räder von
`finds`), sind im gebackenen Netz nicht ausgespart.
