# Auftrag 68 (Godot): Vorzeige-Platz, vier Sessions (24.12.2026)

*„Mach mal die Grafik in Godot in der Nähe vom Chlodwigplatz … so gut, wie du es kannst, mit allem, was du vorgeschlagen hast.“*
Der Spieler sieht sich das Ergebnis am PC an (RTX 5070) und entscheidet danach, ob das Spiel in Godot bleibt oder nach Unreal umzieht. Maßstab ist GTA 6.
**Der Low-Poly-Look ist hier ausdrücklich aufgehoben:** Am Platz soll es echt aussehen. Halb echt ist schlechter als weniger, aber fertig.

Ausgangslage (Bilder vom 24.12.): Boden, Pflaster und Fassaden sind stark. Schwach sind, in dieser Reihenfolge: Figuren (glatte Haut, Haare wie Helme,
Kleidung ohne Falten), Bäume (Kugeln mit großen Blättern), Licht (flach, Abend unter rosa Schleier, Regen als dicke Striche), Schaufenster
(einfarbige Klötze), Lack und Felgen wie Plastik. Fast nichts hat eigene Texturen.

## Fundament (steht schon auf dem Zweig `claude/dazzling-clarke-irk87b`)

- `scripts/platz/platz_look.gd` (`PlatzLook.on()`, `mask(p)`, `quality`): Schalter und Grenze, 95 m um die Platzmitte, dann 25 m Übergang.
- `shaders/platz.gdshaderinc`: `platz_maske(weltpunkt)` für Shader.
- System `platz` (`scripts/platz/platz_system.gd`): lädt vier Teile, je Session **eine** Datei: `licht.gd`, `figuren.gd`, `natur.gd`, `strasse.gd`, mit
  `setup(sys)`, `apply(on)`, `tick(delta)`, `check() -> Array[String]`. Weitere eigene Dateien unter `scripts/platz/<teil>/`, `assets/platz/<teil>/`, `shaders/platz/`.
- Pausenmenü „Vorzeige-Platz: an | aus“, `-- --platz=0` oder `-- --platz=licht,figuren`. Aus muss **genau** das alte Bild sein, hin und her ohne Neustart.
- Feste Vergleichsblicke `p1` bis `p6` in `tools/shot_grafik.gd` (nicht verschieben), Prüfung `tools/check_platz.gd`.

## Wem was gehört

| Session | Zweig | Inhalt | Darf im Bestand ändern |
|---|---|---|---|
| A „Licht“ | `claude/f68-licht` | Licht, Himmel, Farbkurve, Kanten, Regen, Spiegelung | `day_night.gd`, `graphics_level.gd`, `main.gd` nur `_make_environment`, `project.godot`, `rain*.gdshader`, `himmel.gdshader`, `lichtkegel`, `lampglow` |
| B „Figuren“ | `claude/f68-figuren` | realistische Leute | `person_model.gd`, `person.gdshader`, `scripts/figures/`, `scripts/stream/actor_*` klein, `tools/build_people*.py` |
| C „Natur und Fahrzeuge“ | `claude/f68-natur` | Bäume, Hecken, Autos, Zweiräder, Bahn | `greenery.gd`, `leaf.gdshader`, `paint/felge/autoglas/autoplastik.gdshader`, `car_models.gd`, `tools/trees.py`, `build_cars.py`, im `world_builder.gd` nur die Bäume |
| D „Straße und Häuser“ | `claude/f68-strasse` | Boden, Häuser, Fenster, Schaufenster, Möbel, Torburg, Kleinkram | `ground*`, `fassade*`, `shop_front`, `shop_glass`, `prop`, `stone`, `material.gdshaderinc`, `mats.gd`, `scripts/shops/` nur Fronten, `world_builder.gd` außer Bäumen |

Andere Dateien nur, wenn es nicht anders geht, dann klein und im PR genannt. `CLAUDE.md`, dieser Plan, `platz_look.gd`, `platz_system.gd` und die Tabellen gehören
der Hauptsession. Alles neu Gebaute liegt **neben** dem alten Bestand, erzeugte Weltdateien (`placement.json`, `assets/world/`) baut niemand neu.

## A „Licht“
1. Licht, das zurückfällt: SDFGI wurde kurz probiert (5 Kaskaden, Zelle 0,2, `ambient_light_energy` × 0,6, AgX): Schatten fast schwarz, Ursache ungeklärt (Himmelslicht?
   einseitige Wände? eigene Shader? zu wenige Bilder zum Einschwingen?). Ursache finden, dann entscheiden: SDFGI, oder SSIL mit guten Reflexionssonden und Himmelslicht.
   Nichts lassen, was beim Laufen sichtbar nachzieht oder flimmert.
2. Neu in 4.8 und ungenutzt: Kontaktschatten (`rendering/lights_and_shadows/contact_shadow/*`, `Light3D.shadow_contact_shadows_allow`), `multi_bounce_occlusion`, `specular_occlusion`.
3. Farbkurve (AgX), Belichtung je Tageszeit, echter Himmel mit Wolken (Poly-Haven-HDRIs, CC0, je Tageszeit, oder besserer Himmel im Shader), Abend ohne rosa Schleier, Nacht mit Tiefe.
4. Kanten: TAA oder FSR 2 statt nur MSAA. Bewegungsvektoren der eigenen Shader prüfen (Halme, Leute, Autos): Schlieren sind schlimmer als Treppen.
5. Regen: feine, unscharfe, vom Licht erhellte Tropfen; Spritzer; nasse Flächen spiegeln die echte Umgebung (Sonden am Platz). Bewegungsunschärfe nur leicht und abschaltbar.

**A liefert zuerst** (innerhalb der ersten Stunde) einen groben, brauchbaren Lichtstand und pusht ihn, denn B, C und D stimmen ihre Farben darauf ab.

## B „Figuren“
Ziel: Aus 1,5 m Abstand sieht man einen Menschen, keine Spielfigur. Körper z. B. aus den Human Base Meshes von Blender
(`download.blender.org/demo/asset-bundles/human-base-meshes/`) oder MakeHuman (`files.makehumancommunity.org`); **Lizenz jeder Datei prüfen**. Haut mit Farbe, Normale, Rauheit und Streulicht
unter der Haut (`SSS_STRENGTH`), echte Augen mit Hornhaut, Haare als Strähnen-Karten, Kleidung mit gebackenen Falten und Stofftextur.
Mindestens sechs Menschen (drei Frauen, drei Männer, verschiedenes Alter und Hautfarbe), daraus durch Kleidung, Haare und Farben eine glaubhafte Straße. Alle erfunden, keine echten Personen.
Skelett, Bewegungen, Ragdoll, Trefferhüllen (`tools/build_hit_hulls.gd`), Wunden, Nässe und die Stufen nach Abstand müssen weiter gehen. Neue Netze an dasselbe Skelett
(`DEF-…`) binden. Rollen ohne neues Aussehen (Polizei, Rettung) zuerst mitziehen, wenn Zeit bleibt; nicht vermischen, wenn es unheimlich wirkt.

## C „Natur und Fahrzeuge“
Bäume am Platz (Platanen) neu: echte Rinde, Äste, viele kleine Blätter als Karten mit Durchlicht, runde Normalen, Wind, Stufen nach Abstand bis zum Bild; Bäume von Poly Haven (CC0) sind erlaubt, wenn das Budget passt.
Autos: Lack mit Klarlack (`CLEARCOAT`), Metallflocken, richtige Rundungen und Fugen, Felgen und Reifen mit Textur, Scheinwerfer mit Tiefe, Glas mit Innenraum. Form ohne Marke. Schäden, Scheiben,
Räder und Umrisse (`build_outlines.gd`, `check_car_looks`, `check_contacts`) bleiben heil. Mindestens drei Automodelle ganz fertig, die am Platz stehen; danach Fahrräder und die Bahn.

## D „Straße und Häuser“
Materialien in höherer Auflösung und mit Höhe (Parallaxe oder echte Tiefe nah am Blick), Asphalt mit Rissen und Reifenspuren, Pflaster mit Fugen, Kanten der Häuser nicht messerscharf, Fenster mit Gardinen und Spiegelung,
Torburg als echter Stein. Schaufenster am Platz und am Anfang der Severinstraße mit echten Dingen (Modelle und Fotos von Poly Haven, CC0; `ShopModels` im Bestand) statt Farbklötzen. Schilder als echte
Leuchtkästen und Buchstaben mit Tiefe. Straßenmöbel, Kabel, Aufkleber, Laub, Schmutz in den Ecken.

## Regeln für alle

- **Zuerst lesen:** `CLAUDE.md` (Godot-Teile), `godot/docs/grafik.md`, `leistung.md`, die Beschreibung des eigenen Bereichs und diesen Plan.
- **Mit den Augen arbeiten.** Nach jedem Schritt rendern, das Bild ansehen und ehrlich mit einem Foto vergleichen: Was verrät, dass es ein Spiel ist? Genau das kommt als Nächstes dran.
- **Leistung:** Zielrechner RTX 5070, 1440p, „hoch“, 60 Bilder je Sekunde. Keine Karte zum Messen hier: Dreiecke, Zeichenaufrufe (`census.gd`) und Texturspeicher vorher und nachher nennen, nie eine
  Bildrate behaupten. Budget am Platz zusammen: höchstens 5 Mio. Dreiecke, 2 GB Texturen; je Teil rund ein Viertel. „mittel“ darf weniger zeigen, „niedrig“ zeigt das alte Bild. Nichts darf beim Laufen
  sichtbar aufspringen, Laden im Hintergrund nur über `PoolWait.add`.
- **Repo:** je Teil höchstens 80 MB neue Dateien, keine Datei über 40 MB. Texturen als WebP oder JPG, höchstens 2K (4K nur begründet), Import mit VRAM-Kompression und Mipmaps.
- **Lizenz:** nur CC0 oder CC BY, jede Quelle in `assets/LIZENZ.md` und `scripts/credits.gd` (eigene Zeilen am Ende). Straßenfotos sind nur Vorlage. Namen, Marken und Personen erfunden.
- **Rendern:** Godot 4.8 von `github.com/godotengine/godot/releases`, einmal `--import` (rund 6 Minuten), dann Kopf von `tools/shot_grafik.gd`. Auf dem Software-Treiber kostet ein Bild der Stadt 5 bis 15 s:
  immer nur **ein** Lauf zugleich (sonst reicht der Speicher nicht), 960x540, wenige Blicke. Einzelnes zuerst ohne Stadt (`shot_people.gd`, `shot_cars.gd`, `shot_props.gd`). Lange Läufe im Hintergrund.
- **Prüfungen:** `load_all -d`, `check_platz`, `check_graphics`, `check_systems`, `check_together` und die des eigenen Bereichs. Höchstens zwei Subagents.
- **Sichern:** mindestens nach jedem fertigen Stück committen und pushen, damit nichts verloren geht.
- **Fertig:** Beschreibung `godot/docs/platz/<teil>.md` mit Vorher-nachher-Bildern (JPG, klein), Draft-PR gegen `claude/dazzling-clarke-irk87b` und Meldung an die Hauptsession: was besser ist,
  was noch nach Spiel aussieht, was nur im Standbild gesehen wurde. **Nicht selbst mergen.** Die Hauptsession führt zusammen.
