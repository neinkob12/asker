# Läden nach Grundriss (Auftrag 67)

Jeder Laden hat die Form, die sein Haus zulässt: Rechteck, Schlauch, L, Nische, schräge Ecke, zwei Räume mit Durchgang, Hinterzimmer, Säule.
`tools/build_shop_rooms.py` schneidet sie aus dem Hausumriss (`data/shop_rooms.json`, Feld `poly`), und eine Raumart beschreibt nur noch, **was** sie
hat. **Wo** es steht, rechnet `RoomLayout` (`scripts/shops/interiors/room_layout.gd`).

## Eine Raumart schreiben

Vorbilder: `kinds/kiosk.gd` (klein, voll) und `kinds/kleidung.gd` (groß, frei stehende Möbel). Reihenfolge ist wichtig, das Wichtigste zuerst:

```gdscript
var L := RoomLayout.new(root, rng, 0.5, Vector3(6.0, 6.5, 3.1))   # 0,5 = Gebrauchsspuren; das Maß gilt nur ohne Haus
var v := L.style                                                   # 0, 1, 2 …: der wievielte Laden seiner Art. Wählt Farben, Boden, Theke, Lampen
L.shell({"floor": {…}, "wall": {…}, "ceil": {…}, "trim": Farbe, "accent": {…}})   # accent = eine Wand in anderer Farbe (darf fehlen)
var c := L.counter({"len": Vector2(1.5, 3.0), "back": 0.4, "where": {"hinten": 3, "seite": 2, "schraeg": 1, "quer": 1}, …})
L.sign(title, Farbe)                                               # Name des Ladens, sucht sich seinen Platz
if c != null: c.items([…]); c.back([…]); c.lamps("lampe_kugel")    # auf der Theke, dahinter an der Wand, darüber
L.walls_with([…]); L.islands([…], {"n": …}); L.window([…]); L.hang([…]); L.lamps({…})
return L.finish()
```

- **Möbel** sind Dictionaries. `L.piece("modell", {…})` macht aus einem Modell ein Möbel mit dem Rücken zur Wand, `L.mod(breite, tiefe, funktion, {…})` ein
  selbst gezeichnetes. Gezeichnet wird in Möbelkoordinaten: Mitte der Rückseite am Boden, **+z in den Raum**, +x nach rechts; `L.m.put(…)`, `L.b.box(…)`,
  `L.station(ware, breite, tiefe, höhe, mitte)`, `L.spot(tiefe, abstand)`, `L.seat(pos, blick)` und `L.text(…)` rechnen selbst um. `breite` darf `Vector2(von, bis)` sein.
- Angaben: `h` Oberkante, `y` Unterkante (hängt), `front` freier Platz davor (0,75), `w` Gewicht, `max`, `run: Vector2i(1, 3)` mehrere nebeneinander, `must` muss da sein,
  `tags` nur an diesen Wänden (`hinten`, `seite`, `schraeg`, `quer`), `near`/`far` ein Punkt, `name` für Meldungen. Bei `piece` dazu `turn`, `scale`, `tint`, `at` (Höhe an
  der Wand), `rows` (Ware für `RoomSupermarkt.stocked`), `rack` (für `RetailProps.rack`), `ware`, `look` (Kundenplatz), `more` (Funktion danach).
- `L.islands`: frei im Raum, `aisle` = Gang ringsum, `yaws` = erlaubte Richtungen. Tischgruppen sind ein Möbel (Tisch samt Stühlen) mit `L.seat` je Stuhl.
- `c.items` legt der Reihe nach auf die freien Stücke der Platte; vor dem Mitarbeiter und um die Kasse bleibt frei. `cases` in `L.counter` sind Vitrinen statt Platte.
- `extra`: weitere Felder der Raumbeschreibung (etwa `L.extra["atm"]`). Modelle mit Maßen listet `python3 tools/list_shop_models.py [Teil des Namens]`.
- Nie feste Raumkoordinaten, nie `RoomKit.width` oder `from_back`. Braucht ein Raum etwas, das fehlt, kommt es in `RoomLayout`, nicht als Sonderfall in die Art.
- **Zwei Läden derselben Art dürfen nicht gleich aussehen:** mindestens sechs Farbwelten, verschiedene Böden, Thekenfronten, Lampen, Möbel und Schwerpunkte über `L.style`
  (etwa: bei jedem dritten eine Sitzecke statt Regalen), der Rest über `L.rng`.
- **Stil:** benutzt, aber geputzt. Wände gefüllt (leere Wand ab 1,5 m bekommt Regal, Bild, Tafel), Mitte nicht leer, Laufwege nie unter 80 cm.

## Ausprobieren

```bash
python3 tools/plan_shops.py --nur=kiosk --pruefen     # baut alle Läden der Art, meldet jeden Mangel in Sekunden; ohne --pruefen trägt es Wurf und Weg ein
tools/shot_shops_all.sh <Ordner> kiosk tuer,kasse,oben 2 && python3 tools/shot_sheets.py <Ordner> <Ordner>/bogen 3 420 6
```

Blicke: `tuer`, `kasse`, `hinten` (vom Mitarbeiter zur Tür), `oben` (ohne Decke), `front` (von der Straße). **Zahlen reichen nicht: jeden Laden ansehen.**

## Gemessen

Aus `check_shop_models -- --alle` (24.12.2026, alle 378 Räume, ohne Bild, vier Prüfungen zugleich auf vier CPU-Kernen; allein gemessen dauert ein Raum im Mittel 65 bis 70 ms). Gebaut wird im Hilfsfaden. Eine Bildrate hat niemand gemessen.

| | Mittel | höchstens |
|---|---|---|
| Netze je Raum | 18 | 33 |
| Dreiecke | 101.000 | 260.000 (Grenze der Prüfung) |
| Lampen | 5 | 8 |
| Bauzeit | 69 ms | 174 ms |

Die Formen: 109 Läden in L-Form, 71 mit Nische, 69 mit schräger Wand, 46 Rechtecke, 27 mit Hinterzimmer, 23 breit, 18 mit Trennwand, 8 mit Lager, 7 Schläuche; 13 bis 103 m². Galerien, Stufen und Podeste gibt es nicht.

Im Vergleich mit dem Stand davor (`perf_stress.gd`, reine Rechenzeit je Bild ohne Grafikkarte, beide Läufe zugleich auf demselben Rechner): beim Bummeln 10,7 statt 9,2 ms, beim Vorbeifahren 11,8 statt 10,2 ms, der längste Ausreißer
20,0 statt 19,3 und 23,7 statt 20,1 ms. Es stehen dreimal so viele Läden offen. Im Skript-Profil liegen beide Stände gleichauf (19,9 zu 19,8 ms). Danach wurden die Karten-Marker gespart (die Minikarte fragt nur noch Läden in ihrer Nähe ab).

## Läden am Kartenrand

Einige Häuser stehen auf dem Rand der Karte. Die unsichtbare Randwand (`WorldBounds.build_edge`) lässt Ladenräume frei (`room_cuts`) und weicht vor Türen, die an oder hinter ihr liegen, bis zum Ende des Bodens zurück (`door_bays`). Räume, die über den Rand ragen, haben dort immer Boden und Wände (`_close_rooms`), auch solange sie noch nicht gebaut sind: Sonst fiele man durch die offene Tür von der Karte.
Prüfung `check_bounds`.
Der Planer rechnet dieselben Wege wie das Spiel (`ShopGrid`), mit Wänden, Fächern und etwas mehr Körperbreite.
