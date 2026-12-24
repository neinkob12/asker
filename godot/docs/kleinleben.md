# Kleinleben (Auftrag 56, System `finds`)

Straßendreck, abgestelltes Zeug und Kleinkram zum Aufheben. Das System hängt über `SYSTEMS` in `main.gd`, kennt kein anderes System und
darf fehlen (`-- --systems=…` ohne `finds`). Vorlage für die Verteilung waren Fotos vom Platz: viel Zeug an Bordsteinkanten, Laternen,
Hauswänden und Ladentüren, dazwischen saubere Strecken. Alle Schriften, Marken und Plakate sind erfunden.

## Aufbau

```
scripts/finds/
  finds_balance.gd   alle Stellwerte (Dichten, Sichtweiten, Werte der Funde)
  finds_models.gd    lädt assets/finds/finds.glb, Materialien, Schicht je Modell (groß, klein, Auflage)
  finds_ground.gd    woraus die Orte entstehen: Bodennetz, Bordsteine, Hauswände, Türen, Gleise, belegte Stellen
  finds_plan.gd      cell(zelle, tag, wochentag) → was liegt wo, was ist zu finden (fest aus Tag und Ort)
  finds_chunks.gd    Zellen von 32 m: planen und Netze rechnen im Hintergrund, einsetzen, einzelne Dinge ausblenden oder versetzen
  finds_bodies.gd    was reagiert: Säcke, Kartons, Dosen, Flaschen als echte Körper; wehende Tüten, Papier hinter Autos
  finds_pickups.gd   Funde: Glitzern, Greifen mit E, Drüberlaufen
  finds_audio.gd     Töne (assets/audio/finds/)
  finds_system.gd    Hinweis, Pfand, Geldbörse, Stummel, Testmenü, Spielstand (Abschnitt `finds`)
shaders/finds*.gdshader
tools/build_finds.py         baut Atlas und Modelle (150 Stück) in einem Lauf (Blender-Python)
tools/build_finds_audio.py   baut die Töne (numpy)
tools/check_finds.gd         Prüfung; `-- --zahlen=1` druckt die Mengen
```

## Wo was liegt

Kein Ort steht im Code. `finds_ground.gd` liest das Bodennetz, `placement.json`, `lanes.json`, die Fassaden und die Läden; wächst die
Karte, wächst das Kleinleben mit. `finds_plan.gd` legt daraus:

| Anlass | Was |
|---|---|
| Rinne am Bordstein | Laub, Kippen, Becher, Dosen, Zettel, Gullydeckel; in Nestern (`NOISE`), nicht gleichmäßig |
| Hauswand | Tüten, Flaschen, Flecken, Schriftzüge, Plakate, Schaltkästen mit Aufklebern, einzelne Räder, selten Sperrmüll („Zu verschenken“) |
| Bordstein | Reihen großer Müllcontainer, Leihräder, Leihroller (jeder dritte liegt), Motorroller, Absperrgitter |
| Laterne | Knäuel abgestellter Räder, Aufkleber |
| Abfalleimer, Bank, Haltestelle | Becher, Kippen, Kaugummi, Pfandflaschen daneben |
| Kneipe, Bar | gestapelte Klappstühle, zugeklappte Schirme, Kreidetafel, Kronkorken, Kölschflaschen, Kränze |
| Pizzeria, Büdchen, Supermarkt | Pizzakartons, Servietten, Dosen, Kartons, Einkaufswagen |
| überall | Nester (`NESTS`): Essen, Feier, Papier, Kippen, Dosen; je eines im Mittel alle 22 m Wand oder Bordstein |
| freie Plätze | Kaugummi, Flecken, einzelne Zettel (`PLAZA_BITS`) |
| neben Containern und Säcken | was danebenfällt (`_around_big`) |
| Wiese | Flaschen, Dosen, Zeitung, Laub, Kippen um die Bänke |
| vor Häusern (selten) | Kreidebilder, Konfetti, Hundenapf, Handschuh, Schirm |

Die Müllsäcke der Ladenfronten (Bestand, aus Quadern) bekommen beim Start dasselbe Sackmodell (`_dress_shopfront`), ihr Ort und ihre
Physik bleiben.

**Müllabfuhr:** Jeder Bezirk von 96 m hat seinen Wochentag (`collection_day`). Am Abend davor und am Tag selbst stehen volle Tonnen
einzeln oder zu zweit am Bordstein (selten ein Sack daneben), sonst nur ein paar am Hauseingang; welche Sorte, wechselt mit der Woche. Möbel und Graffiti bleiben immer, abgestellte Räder wechseln alle drei Tage, Müll jeden Tag.

**Weniger loser Müll (Auftrag 65):** Rund 41 000 statt 157 000 Dinge je Tag auf der ganzen Karte. `dirt(x, z)` im Plan sagt, wo Müll glaubhaft ist
(um Büdchen, Kneipe, Haltestelle, Container bis `DIRT_NEAR`/`DIRT_FAR` m), überall sonst bleibt `DIRT_BASE` übrig. Münzen und Pfand sind gleich geblieben.
Dafür gibt es Tonnen und Rollcontainer, aus denen Säcke schauen (`bin_full0..2`, `container_full0..1`). Kippen sie oder trifft sie ein Auto, fallen die
Säcke heraus (`FindsBodies.spill`, Tabelle `SPILL`), die Tonne bleibt leer liegen und verschwindet, sobald man weit weg ist.
Sie starten vor der Öffnung und stoßen sofort an die Tonne, sonst fallen sie durch die Wand und stecken in ihr (`check_finds` misst das).

Frei bleiben Fahrbahn, Gleise (2,1 m), Türen (0,75 m, große Dinge 1,6 m), Hausgrundrisse und alles, was schon als Möbel dasteht.

## Aufheben

| Fund | Wert | Wie |
|---|---|---|
| Münzen | 1 ct bis 2 € | drüberlaufen oder E |
| Scheine | 5, 10, 20, selten 50 € | E |
| Pfand | 8 oder 25 ct | E; abgeben über „Pfand abgeben“ im Angebot von Büdchen und Supermarkt |
| Joint-Stummel, Feuerzeug | drei Stummel (mit Feuerzeug zwei) ergeben einen Joint | E |
| Geldbörse | 20 bis 65 € | E, dann behalten (Aufmerksamkeit steigt) oder beim Verkäufer oder der Streife abgeben (Finderlohn, Aufmerksamkeit sinkt) |

Auf der ganzen Karte liegen je Spieltag im Mittel 40 bis 45 €. Funde sind fest aus Tag und Ort; Eingesammeltes steht im Spielstand und
kommt am selben Tag nicht wieder. Geld ist Schwarzgeld. Ereignisse: `find_picked {kind, cent}`, `find_wallet {returned, where}`, `finds_pfand {cent}`.

## Was reagiert

Kommt der Spieler (zu Fuß 3,2 m, im Auto 5 m) nah heran, wird aus einem Sack, Karton, einer Dose oder Flasche im Netz ein Körper
(`PhysProps.PropBody`), höchstens 14 zugleich und nur im Budget von `PhysBudget`. Dosen und Flaschen tritt man im Laufen weg, Säcke
platzen bei harten Stößen. Weit weg und ruhig wandert das Ding an seiner neuen Stelle zurück ins Netz. Container, Räder und Kästen
sind fest: ein `StaticBody3D` je Zelle auf den Ebenen 32 und 128 (Liste `standing` der Zelle). Vor dem Auto des Spielers werden sie zu Körpern, Räder,
E-Roller und Mopeds kann man klauen, Leute gehen außen herum: `docs/hindernisse.md` (Auftrag 63).

**Tüte im Wind (Auftrag 66):** höchstens eine, als dünne Folie mit zwei Henkeln, die der Wind aufbläst und flattern lässt (`wind_bag.gd`, `wind_bag.gdshader`). `WindBag.Turn` entscheidet, wann: erst ab
Wind 0,28 und trocken, 25 bis 45 s unterwegs, danach 2,5 bis 7 Minuten Pause (bei Sturm kürzer). Bei klarem Wetter und bei Regen fliegt keine. Bilder: `tools/film_bag.gd`.

## Leistung

Je Zelle höchstens drei Netze (Großes mit Schatten, Kleines, Auflagen) mit einem gemeinsamen Atlas, also höchstens drei Draw Calls je
Zelle und Sichtweite je Schicht (72, 36 und 46 m). Planen und Rechnen laufen im `WorkerThreadPool`, der Hauptthread setzt nur ein.

Gemessen (20.12.2026, Software-Grafik 960×540, acht Blicke auf Augenhöhe, jeweils mit und ohne `finds`; der Rechner war stark belegt):

| | ohne | mit | dazu |
|---|---|---|---|
| Draw Calls | 761 bis 1390 | 794 bis 1413 | 23 bis 68 |
| Dreiecke | 236 000 bis 582 000 | 334 000 bis 685 000 | 26 000 bis 139 000 |
| Knoten | | | rund 265 (32 Zellen) |
| Skriptzeit je Bild beim Rennen (7 m/s) | | | 0,22 ms (`_process`) + 0,20 ms (Körper) im Mittel, p95 je unter 0,5 ms |

Eine Zelle zu planen kostet rund 20 ms im Hintergrund; ihre drei Netze kommen in drei Bildern nacheinander.

Das System hängt nicht im Zellenstrom der Welt (`scripts/stream/`): Der schaltet fertige Knoten sichtbar, hier entstehen die Netze erst
bei Bedarf und wechseln mit dem Spieltag.

## Grenzen

- Auf der Wiese liegt der Boden der Physik 16 cm unter dem sichtbaren Gras (`WorldBounds.DECAL_BANDS`, zweites Band, nimmt die Wiese mit
  aus der Kollision). Dinge auf der Wiese liegen richtig im Bild, werden dort aber nicht zu Körpern (`_carried`).
- Passanten laufen durch abgestellte Räder und Container hindurch, falls ihr Weg dort entlangführt.
- Modelle nennt man in Prüfskripten nur zur Laufzeit (`load`), `--script` kennt beim Übersetzen keine Autoloads.
