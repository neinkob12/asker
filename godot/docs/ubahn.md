# U-Bahn: Station „Chlodwigplatz“ (Auftrag 62, Teil A, Schritt 1)

Am Chlodwigplatz geht man die Treppe hinunter und steht in der U-Bahn: ohne Taste, ohne Ladebild. Halle unter dem Kreisel (−5,2 m), darunter ein
Mittelbahnsteig von 98 m zwischen zwei Röhren (−14,6 m), zwei Rolltreppenblöcke mit fester Treppe, ein Aufzug. Züge fahren noch nicht.
Das System heißt `underground` (`scripts/underground/`). Die Haltestellen heißen wie in echt, Werbung ist erfunden, es gibt kein echtes Logo.

## Aufbau

| Datei | Aufgabe |
| --- | --- |
| `tools/underground_suedtor.py` | **die Station als Daten**: Grundriss, Höhen, Einbauten, Lampen → `assets/underground/suedtor.glb`, `data/underground/suedtor.json` |
| `tools/underground_kit.py` | Baukasten: Flächen, Wände, Drehkörper, feste Körper und die Lichtrechnung (Lampen, zwei bis drei Abpraller) → `suedtor_licht.png` |
| `tools/underground_signs.py` | Schilder, Pläne, Werbung als ein Bild → `schilder.png` |
| `tools/underground_nav.gd` | Wegenetz unten → `data/underground/suedtor_nav.res` |
| `tools/build_underground_audio.py` | Klänge → `assets/audio/underground/*.wav` |
| `scripts/underground/underground_system.gd` | hängt alles ein, regelt den Übergang (Licht, Klang, was gezeichnet wird) |
| `underground_station.gd`, `underground_look.gd` | Netze und feste Körper, ein Material für alles Feste, Bildstimmung |
| `underground_moves.gd` | Rolltreppen (fester Körper mit Bandtempo 0,65 m/s) und Aufzug (kommt und fährt von selbst) |
| `underground_people.gd` | Wartende, Kommende, Gehende, Kiosk; eigene Wege über Treppen und Rolltreppen |
| `underground_sound.gd`, `underground_texts.gd` | Lüftung, Rollen in der Ferne, Gong, Luftzug, Hall; Texte der Anzeigen |
| `world_depth.gd` | **„unten“ als Ort** für alle anderen Systeme |
| `underground_cover.gd` | Bauplatten über den Öffnungen, wenn das System nicht mitlädt |

## Neu bauen

```
python3 tools/underground_suedtor.py              # rund 9 Minuten; --schnell grobes Licht (2 min), --nur-daten nur Körper und Wege (Sekunden)
godot --headless --path . --import
godot --headless --path . --script tools/underground_nav.gd
```

Nach jeder Änderung an festen Körpern auch das Wegenetz bauen. `suedtor_licht.png.import` muss `compress_to=0` und `fix_alpha_border=false` behalten.

## Unten als Ort (`WorldDepth`)

`is_below(p)`: tiefer als −1,2 m und im Grundriss einer Station. `apart(a, b)`: einer oben, einer unten. `fall_limit(p)`: wie tief man sein darf
(oben −3 m, in der Station −17,5 m). Wer flach misst (x, z), muss das fragen, sonst trifft er durch die Decke. Eingebaut ist es in:

- Fallnetz und Spieler, Wegenetz (`NavPoints` sucht unten im eigenen Netz), Übergänge
- Aufprall: Autos treffen niemanden unter der Straße; Schreck (`Pedestrian.panic`) geht nicht durch die Decke
- Fahndung: Zeugen, Funk und Verstecken rechnen zwischen oben und unten 25 m dazu; Verstärkung kommt immer oben an und läuft herunter
- Auftragsziele, Marker („unten · 40 m“), Minikarte und große Karte („UNTEN“)
- Regen, Schirme, Klang der Straße, Schrittgeräusch, Licht (Sonne und Mond aus)

Das Wegenetz unten hängt über zwei Verbindungen an der Straße, nur auf Ebene 2: Wer ein Ziel hat, jagt oder flieht, kommt herunter, Spaziergänger nicht.

## Licht

Das Licht ist vorausberechnet, unten brennt keine Lampe mit Schatten. Jede Deckenleuchte schickt einen Teil ihres Lichts zurück an die Decke
(`halo` im Baukasten), sonst stünde die Decke schwarz über dem hellen Boden. Der Hallenboden spiegelt Lampen, Leuchtwände und Stützen gerechnet
(`halle_spiegel` im Shader, aus bei Grafik „niedrig“). Figuren bekommen ein weiches Deckenlicht.

## Leistung

Steht die Kamera unten, wird die Stadt nicht gezeichnet; oben ist die Station aus und schaltet sich rund um die Eingänge ein, bevor man etwas sieht.
Auf den Treppen sind beide da. Zahlen: Auftragsblatt 62.

## Prüfen und ansehen

- `tools/check_underground.gd [-- --nur=wege|rollen|aufzug|leute|polizei|rest]`
- `tools/shot_underground.gd`: nur die Station, schnell. `tools/shot_underground_way.gd`: der Weg im echten Spiel, Bilder oder Film
- Startangaben: `--unten=treppe|halle|bahnsteig`, `--passengers=0`; Testmenü, Orte: „U-Bahn“

## Maße für den Zug (Schritt 2)

Gleisachse ±(Bahnsteigkante + 1,62 m), Schienenoberkante 0,555 m unter dem Bahnsteig (seit Auftrag 63, passend zum
höheren Wagenboden der Stadtbahn, `docs/bahn.md`), Fahrdraht liegt, Tunnel gehen
hinter den Mündern 40 m weiter. Alle Lagen stehen in `data/underground/suedtor.json` (`frame`, `levels`, `nodes`).
