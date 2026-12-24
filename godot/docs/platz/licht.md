# Vorzeige-Platz: Licht (Auftrag 68, Teil A)

Himmel, Sonne, zurückfallendes Licht, Nacht, Regen und Kanten am Vorzeige-Platz. Alles hängt am Schalter „Vorzeige-Platz“; bei Aus (und auf Stufe
„niedrig“) gilt wieder das alte Licht, ohne Neustart.

![Vorher und nachher](bilder/licht.jpg)

## Dateien

| Datei | Aufgabe |
|---|---|
| `scripts/platz/licht.gd` | Schaltet um. `MOODS`: Sonne, Belichtung, Dunst und Farbe je Sonnenhöhe. **Hier stellt man die Stimmung ein.** |
| `scripts/platz/licht/himmel.gd`, `shaders/platz/himmel_sky.gdshader` | Vier HDR-Himmel (Tag, Abend, blaue Stunde, Nacht), dazu die Wolkendecke bei Regen |
| `scripts/platz/licht/rueck.gd` | Zurückfallendes Licht (zwei VoxelGI-Netze) und drei Reflexionssonden |
| `scripts/platz/licht/laeden.gd` | Licht aus offenen Läden auf Gehweg und Straße, höchstens 16 Lichter ohne Schatten |
| `scripts/platz/licht/regen.gd`, `shaders/platz/regen.gdshader`, `spritzer.gdshader` | Feiner Regen, vom Himmel und den Laternen erhellt, Spritzer am Boden |
| `tools/build_himmel.py`, `build_himmel.gd` | Packt die Himmel (BC6H, 4096×1024) |
| `tools/build_licht.gd` | Backt die VoxelGI-Netze. **Nach jedem Neubau der Welt laufen lassen** (braucht eine Grafikkarte oder lavapipe, headless kommt nichts heraus) |
| `tools/lab_licht.gd` | Lichtlabor: lädt die Stadt einmal und rechnet dann einen Versuch nach dem anderen |

`DayNight.apply()` rechnet erst das alte Licht und ruft danach `look.mood()`; `GraphicsLevel.apply()` ruft am Ende `look.level()`.

## Entscheidungen

- **VoxelGI statt SDFGI.** SDFGI liefert auf dem Software-Treiber dieser Umgebung Schwarz, auch in einer Szene aus zwei Kästen. Die schwarzen
  Schatten von früher lagen also nicht an der Stadt. Es ließ sich hier aber nicht beurteilen. VoxelGI steht fest in der Welt und zieht
  beim Laufen nichts nach. Ein feines Netz liegt am Platz (250 m, Felder von 2 m), ein grobes rundherum (640 m, 10 m), damit am Platz keine Kante entsteht.
  Zum Vergleich auf echter Hardware: `-- --licht_gi=sdfgi` oder `aus`.
- **Nur die Sonne rechnet im VoxelGI mit.** Laternen und Scheinwerfer sind ausgenommen, sonst müsste das Netz jedes Bild neu beleuchtet werden.
- **Kanten: MSAA 4× und SMAA.** TAA macht das Bild weicher und zieht an Fußgängern Schlieren. FSR 2 passte hier nicht in den Speicher und
  ist ungeprüft (`-- --licht_kante=taa|fsr`).
- **Kontaktschatten** gehen in Godot nur als Projektschalter beim Start. Sie sind an, aber `licht.gd` verbietet sie jedem Licht außer der Sonne
  des neuen Bildes. `multi_bounce_occlusion` ist nur im Ganzen schaltbar und würde auch das alte Bild ändern, darum bleibt es aus.
- **Bewegungsunschärfe** gibt es nicht: Godot bringt keine mit, und ein eigener Nachlauf ließ sich hier nicht in Bewegung beurteilen.
- `ambient_light_energy` wirkt am Platz nicht, bleibt aber auf dem alten Wert, weil die Läden daran Tag und Nacht ablesen.

- **Drinnen** (Laden, Wohnung, U-Bahn) gilt eine feste Belichtung (`INDOOR`), die in rund einer Sekunde aufgeht.
- **VoxelGI kostet Speicher nach der Feinheit, nicht nach der Datei:** 512 Felder je Kante sind 2 GB, 256 sind 0,5 GB, 128 sind 0,12 GB. Darum
  entstehen die Netze erst beim ersten Einschalten. Der Sonden-Atlas hat 12 statt 64 Plätze (die Wohnung braucht 5, der Platz 3).

## Alle Stimmungen

![Tag, Abend, blaue Stunde, Nacht, Regen](bilder/licht-alle.jpg)

## Zahlen

Gemessen im Labor (960×540, Stufe hoch, nur diese Systeme: `life,shops,finds,platz`), vorher `--platz=0`:

| Blick | Dreiecke vorher → nachher | Zeichenaufrufe | Texturspeicher |
|---|---|---|---|
| p1 Tag | 1,06 → 1,11 Mio. | 1819 → 1821 | 398 → 662 MB |
| p1 Nacht | 0,48 → 0,47 Mio. | 888 → 877 | 398 → 662 MB |

Der Zuwachs von 264 MB kommt vor allem von VoxelGI (155 MB) und den Sonden (rund 95 MB). Die Himmel sind BC6H und zusammen unter 30 MB groß.
Kleine Unterschiede bei den Dreiecken sind Fußgänger. Mit doppelt so feinen Netzen waren es 1134 MB, an p1, p3 und p5 ohne sichtbaren Gewinn.
Neue Dateien: rund 23 MB.

## Prüfen

`check_platz` (vergleicht nach dem Zurückschalten alle Werte von Umgebung, Sonne, Mond und Laterne), `check_stream` (auch mit `-- --platz=0`),
`check_graphics`, `check_life`, `check_systems`, `check_together`. „Aus“ wurde zusätzlich als Bild gegen den Stand vor Auftrag 68 gehalten
(p1 Tag, p3 Nacht): Unterschiede nur bei Leuten, losem Müll, Bordsteinfugen und wehenden Blättern.

## Offen

- **Keine Bildrate und keine Bewegung gesehen**, nur Standbilder auf einem Software-Treiber. Auf der RTX 5070 zuerst prüfen: Bildrate auf „hoch“,
  Regen in Bewegung, Wechsel der Sonden beim Übergang vom Tag zum Abend, der Ruck beim ersten Einschalten.
- FSR 2 und SDFGI sind ungeprüft (siehe oben).
- Am Tag ist der Schritt am kleinsten: Dort bremsen jetzt Kronen, Rinde und Boden, nicht mehr das Licht.
- Fehlt das System `platz` ganz (`--systems=` ohne `platz`), werfen alle Lichter mit Schatten auch Kontaktschatten.
