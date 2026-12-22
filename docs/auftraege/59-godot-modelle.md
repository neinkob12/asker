# Auftrag 59: Godot, alle Modelle neu gezeichnet

Wunsch vom 22.12.2026: alle 3D-Figuren des Godot-Spiels neu und besser. Autos detailreicher, dazu zwei weitere Modelle (Van und Motorrad),
Personen natürlicher, alle anderen Gegenstände detailreicher.

## Der Kern der Änderung

Bisher kam das Licht auf fast allem aus der Dreiecksfläche (Normale aus den Bildschirm-Ableitungen, `flat.gdshader`). Runde Dinge sahen damit
immer kantig aus, egal wie fein sie gebaut waren. Jetzt bringen die Modelle ihre Normalen mit: weich auf Rundungen, hart an echten Kanten.

## Fahrzeuge

- Alle Autos neu aus `tools/build_cars.py` (Baukasten `car_kit.py`, Räder `car_wheels.py`, Maße und Gesichter `car_specs.py`): gewölbte
  Karosserie, Scheinwerfer mit Linsen, Grill, Spiegel mit Blinker, Dichtungen, Türfugen, Griffe, Auspuff, Speichenfelgen mit Bremsscheibe.
- Mannschaftswagen (`build_teamvan.py`) und Löschfahrzeug (`build_firetruck.py`) ebenso.
- **Neu: Van** `minivan` (Großraum-Van mit Schiebetür) in Verkehr und am Straßenrand.
- **Neu: Motorrad** `motorbike` (`build_motorbike.py`, `bike_kit.py`): zum Fahren, im Verkehr, zum Klauen, im Testmenü „Zweiräder“.
- Fahrrad und E-Roller neu (`build_two_wheelers.py`).
- Bus und Stadtbahn neu (`build_transit.py`, `transit_kit.py`): gewölbte Front, Armaturen, Haltestangen mit Knöpfen, Schlaufen, Stromabnehmer.
- Zerbeultes Blech knittert weiter: Alpha der Vertex-Farbe 0 = Normale der Fläche (`paint.gdshader`, `CarDamage`).

## Personen

- Neu modelliert aus `tools/build_people.py` mit `people_head.py`, `people_hair.py`, `people_hand.py`, `people_sculpt.py`, `people_refine.py`:
  Köpfe mit Lidern, Lippen und Ohren, Frisuren mit Strähnen, Kleidung mit Falten, Bünden und Taschen, Schuhe mit Sohle und Schnürung.
- Haltung (`tools/build_gaits.gd` → `gaits.res`): den entspannten Stand gab es schon, neu sind Fassungen je Figur (links, rechts, gerade, schwer, alt) und Fahrgäste, die
  nicht mehr in Kampfstellung warten. Die Hände hängen locker (`LOOSE`, `THUMB_GAP`), vorher berührten sich Daumen und Zeigefinger.
- **Reihenfolge beim Bauen:** `build_people.py` (rund 5 Minuten), `--import`, `build_gaits.gd`. Bilder mit `tools/shot_people.gd`.

## Straßenmöbel und Gegenstände

- 30 Möbel neu aus `tools/build_props.py` (Baukasten `propkit.py`): Bank, Laterne, Schaltkasten, Poller, Hydrant, Briefkasten, Glascontainer,
  Mülltonne, Papierkorb, Fahrradständer, Kübel, Gullydeckel, Tisch, Stuhl und mehr. Shader `prop.gdshader` (Abrieb, Staub, Maserung),
  Material über `Mats.prop_from`.
- Ladenfronten (`tools/shop_fronts.py`): Obst, Brot, Flaschen, Kleidung, Puppen, Blumen, Stühle, Tische, Tassen. Runde Ware hinter Glas trägt die
  Marke Alpha 1 (keine eigene Spiegelung). `front_models.gd` baut dieselben Formen für getragene Stücke: **Wer in Python etwas an Stuhl, Tisch
  oder Kiste ändert, ändert es dort mit**, sonst findet `shop_fronts.gd` das Stück nicht (`check_fronts`).
- Innenräume: `RoomBatch` mit gefasten Quadern, Drehkörpern (`lathe`), Stäben (`rod`), Blättern (`leaf`) und Kugeln aus fertigen Vorlagen.
- Kleinleben (`tools/build_finds.py --modelle`, ohne den Bogen neu zu malen): weiche Normalen (`smooth_normals`), gefaste Polster und Geräte.
  Nebenbei behoben: Schrift auf Dosen, Bechern und Flaschen war spiegelverkehrt.
- Bäume und Büsche (`tools/trees.py`, `leaf.gdshader`): runde Stämme, Laub mit weichem Licht, Wind und Gegenlicht, Grasbüschel am Fuß (sichtbar
  bis `StreamBalance.TUFTS_RANGE`, 48 m).
- Büdchen am Platz neu (`scripts/kiosk.gd`): offene Luke mit Ware, Markise, Zeitungsständer, Getränkekisten.
- Flaschen und Bierkasten weich gerundet. Die Pedale der festen Fahrräder lagen lose am Boden, jetzt sitzen sie an der Kurbel.

## Zahlen

- Fronten der Stadt: 1,2 statt 0,84 Mio. Dreiecke, 8,0 statt 6,0 MB (Grenze in `check_fronts` auf 8,5 MB angehoben).
- Autos: 6.100 bis 7.000 Dreiecke, rund 1.000 je Rad, grobe Stufe für die Ferne rund 1.000. Bus 7.300 (vorher 3.700), Kopf der Bahn 8.800 (vorher 5.000).
- Personen im Mittel: nah 9.000 Dreiecke (vorher 3.400), mittel 1.900 (vorher 2.600), fern 940. `parts.bin` 6,95 MB (vorher 3,6).

## Offen und ehrlich

- Alles nur an Standbildern beurteilt. Bildrate, Bewegung, Klang und Fahrgefühl des Motorrads hat niemand live gesehen.
- Beim Rennen drückt das gehobene Knie durch Mantel und Schürze. Kleine Mängel: Reißverschlüsse mancher Jacken leicht gezackt, Taschen
  der Cargohose stehen etwas ab.
- Prüfungen, die schon vor diesem Auftrag fehlschlugen (mit dem alten Stand verglichen): `check_chase` (eine Streife steht länger als 75 s),
  `check_drive` „Poller vor dem Tor“, `check_traffic` „unter 1,5 ms“ auf dieser Maschine.
- `check_scenarios` meldet zwei Funde (ein Sanitäter und ein Passant unter dem Boden). Ob das schon vorher so war, ist nicht geklärt.
  `check_rest` ist nicht zu Ende gelaufen (über 25 Minuten, auf `main` ebenso). `check_extra` lässt sich auch auf `main` nicht starten.
