# Auftrag 58: Neue Gegenstände (Godot-Spiel)

Ziel: Pistole, Messer, Bierflasche, Handy und Warentütchen deutlich hochwertiger, aber im Low-Poly-Stil des Spiels. Das war die
**Probe**; der Spieler hat am 22.12.2026 zugestimmt, seitdem gilt der Stil für alle Gegenstände. Technik: `godot/docs/waffen.md`, Abschnitt „Neue Gegenstände“.

## Probe: die ersten fünf

- **Pistole:** abgerundete Form, brünierter Stahl mit blanken Kanten und Kratzern, Griffschalen mit Struktur. Beamte tragen dieselbe (einfache Fassung).
- **Messer:** Klinge mit Hohlschliff und heller Schneide, Griff aus Nussholz mit drei Nieten.
- **Bierflasche:** braunes Glas, Bier mit Spiegel und Schaumrand (bleibt beim Kippen waagerecht), Etiketten „Büdchenbräu Kölsch“ (erfunden), Kronkorken.
- **Handy:** Metallrahmen, Glas, drei Kameras, Fingerabdrücke; der Bildschirm leuchtet selbst. Passanten haben eine einfache Fassung.
- **Tütchen:** durchsichtige Knitterfolie mit Druckverschluss; Blüten je Sorte gefärbt, Platanenharz als Platte, Veedelsmische als Krümel.
- Bei Regen Tropfen und Glanz, nachts Laternenlicht in der Spiegelung.

Schalter: Pausenmenü „Neue Gegenstände“ oder `-- --gegenstaende=0`.

## Zahlen (gestellte Szene, 1280 × 720, vorher → nachher)

| Gegenstand allein | Zeichenaufrufe | Dreiecke | Stufe niedrig |
|---|---|---|---|
| Pistole | 3 → 3 | 844 → 2960 | gleich viele, einfacher Shader |
| Messer | 1 → 1 | 252 → 864 | gleich viele, einfacher Shader |
| Bierflasche | 2 → 2 | 96 → 1056 | 1 Aufruf, 160 Dreiecke, nichts Durchsichtiges |
| Handy | 2 → 2 | 90 → 1092 | gleich viele, einfacher Shader |
| Tütchen | 3 → 3 | 36 → 724 bis 1444 | gleich viele, Folie ohne Falten und Spiegelung |

Alle fünf auf einem Tisch: 12 → 12 Aufrufe, 1330 → 7428 Dreiecke. Texturspeicher: +8 MB (ein gemeinsames Sammelbild, zwei Karten zu 2048²).
Bildrate: **nicht gemessen**, hier gibt es keine echte Grafikkarte.

## Zweite Runde: alle übrigen

- **Schusswaffen:** Revolver (Trommel mit Bohrungen und Patronen, Nussholzgriff), Schrotflinte (Holzschaft mit Fischhaut, Lauf mit Schiene, gerillter
  Vorderschaft), MP (gelochter Laufmantel, gebogenes Magazin, das jetzt wirklich im Gehäuse steckt). Dazu Patronenhülsen.
- **Schlagwaffen:** Schläger mit Griffband, Brechstange mit gespaltener Klaue, verwitterte Latte mit rostigen Nägeln, abgebrochene Bierflasche aus braunem Glas,
  Schlagring aus einem Stück.
- **Welt:** Dose „Büdchen-Limo“ (erfunden), Stein, Lochziegel, Getränkekasten, Sporttasche der Lieferanten, Geldbündel („Spielgeld“), Geldbörse, Joint, Zigarette.
  Das fallende Handy eines Passanten ist jetzt dasselbe wie in seiner Hand.

| Gegenstand allein | Zeichenaufrufe | Dreiecke nah | ab 7 m und auf „niedrig“ |
|---|---|---|---|
| Revolver | 3 → 3 | 1056 → 3352 | gleich viele, einfacher Shader |
| Schrotflinte | 3 → 3 | 828 → 4076 | gleich viele, einfacher Shader |
| MP | 3 → 3 | 1476 → 4178 | gleich viele, einfacher Shader |
| Schläger, Brechstange, Latte | 1 → 1 | 432 → 1176, 308 → 884, 328 → 862 | gleich viele, einfacher Shader |
| Abgebrochene Flasche | 1 → 2 | 135 → 828 | „niedrig“: undurchsichtig |
| Schlagring | 1 → 1 | 1584 → 2620 | gleich viele, einfacher Shader |
| Getränkekasten | 1 → 1 | 2130 → 3504 | 100 |
| Sporttasche | 3 → 1 | 504 → 2424 | 108 |
| Beute, Bündel in der Hand | 1 → 1, 3 → 1 | 12 → 264, 36 → 32 | gleich |
| Geldbörse, Dose, Stein, Ziegel | 1 → 1 | 12 → 1228, 96 → 604, 80 → 320, 12 → 1158 | 28, 80, 20, 12 |

Tisch mit allen Waffen: 15 → 16 Aufrufe, 6159 → 17988 Dreiecke; Tisch mit dem Rest: 10 → 8 Aufrufe, 2858 → 9514. Texturspeicher aller Gegenstände zusammen
gegenüber dem alten Stand: +12 MB (103,8 → 115,8; davon 8 MB aus der Probe). Griffformen, Marker und bewegliche Teile sind unverändert (`check_items` vergleicht jede Waffe).

Nicht dabei: Möbel, Müll und Fundsachen am Boden, Ladenware, Automaten, Schutzausrüstung der Polizei.

## Bekannte Grenzen

- Nur an Standbildern beurteilt, niemand hat es in Bewegung gesehen.
- Das Bild auf dem Handy ist fest gemalt (immer 21:47). Das große Handy-Menü des Spiels ist davon unabhängig.
- Flaschen in Ladenregalen sind einfache Regalware und unverändert.
- Der Daumen an der Flasche steckte vorher 18 mm im Glas; der Griff ist dafür neu. Alle anderen Griffe sind unverändert.
