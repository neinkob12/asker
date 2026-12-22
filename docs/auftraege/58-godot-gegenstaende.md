# Auftrag 58: Gegenstände-Probe (Godot-Spiel)

Ziel: Pistole, Messer, Bierflasche, Handy und Warentütchen deutlich hochwertiger, aber im Low-Poly-Stil des Spiels. Es ist eine **Probe**: Andere
Gegenstände kommen erst dran, wenn der Spieler zugestimmt hat. Technik und Einbau: `godot/docs/waffen.md`, Abschnitt „Gegenstände-Probe“.

## Was neu ist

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

## Bekannte Grenzen

- Nur an Standbildern beurteilt, niemand hat es in Bewegung gesehen.
- Das Bild auf dem Handy ist fest gemalt (immer 21:47). Das große Handy-Menü des Spiels ist davon unabhängig.
- Flaschen im Getränkekasten und in Ladenregalen sind einfache Regalware und unverändert.
- Der Daumen an der Flasche steckte vorher 18 mm im Glas; der Griff ist dafür neu. Alle anderen Griffe sind unverändert.
