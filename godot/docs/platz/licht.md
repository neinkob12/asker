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
  beim Laufen nichts nach. Ein feines Netz liegt am Platz (250 m, Felder von 0,5 m), ein grobes über der Karte, damit keine Kante entsteht.
  Zum Vergleich auf echter Hardware: `-- --licht_gi=sdfgi` oder `aus`.
- **Nur die Sonne rechnet im VoxelGI mit.** Laternen und Scheinwerfer sind ausgenommen, sonst müsste das Netz jedes Bild neu beleuchtet werden.
- **Kanten: MSAA 4× und SMAA.** TAA macht das Bild weicher und zieht an Fußgängern Schlieren. FSR 2 passte hier nicht in den Speicher und
  ist ungeprüft (`-- --licht_kante=taa|fsr`).
- **Kontaktschatten** gehen in Godot nur als Projektschalter beim Start. Sie sind an, aber `licht.gd` verbietet sie jedem Licht außer der Sonne
  des neuen Bildes. `multi_bounce_occlusion` ist nur im Ganzen schaltbar und würde auch das alte Bild ändern, darum bleibt es aus.
- **Bewegungsunschärfe** gibt es nicht: Godot bringt keine mit, und ein eigener Nachlauf ließ sich hier nicht in Bewegung beurteilen.
- `ambient_light_energy` wirkt am Platz nicht, bleibt aber auf dem alten Wert, weil die Läden daran Tag und Nacht ablesen.

