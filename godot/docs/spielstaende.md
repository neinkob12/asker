# Spielstände, Ladeseite und Hauptmenü (Auftrag 56)

System `saves` (`scripts/saves/`), immer das letzte in `SYSTEMS` von `main.gd`. Spielregeln und Abschnitte der Systeme speichert weiter
`GameState`; hier kommt dazu, was sonst niemand festhält, der Weg auf die Platte, das Laden im laufenden Spiel und die Oberfläche.

| Datei | Aufgabe |
| --- | --- |
| `save_store.gd` (`SaveStore`) | Dateien: Pfade, Schreiben über eine Zwischendatei, Lesen mit Meldungen, Fassung und Umwandlung, Abgleich (`fit`), Kopf (`head`), Bilder, Liste der mitgelieferten Stände |
| `vehicle_state.gd` (`VehicleState`) | ein Auto als Daten und zurück: Modell, Lack, Lage, Schaden, Scheiben, fehlende Teile, platte Reifen, Einsatzwagen mit Blaulicht |
| `saves_system.gd` | Abschnitt `world`, Laden im Spiel (`load_path`, `put_state`), automatisches Speichern, Kopf und Bild |
| `save_panel.gd` (`SavePanel`) | Ladeseite im Pausen- und Hauptmenü |
| `main_menu.gd` (`MainMenu`) | Hauptmenü vor der lebenden Kulisse |

## Dateien

| Datei | Inhalt |
| --- | --- |
| `user://savegame.json` | der eigene Lauf („Automatisch“) |
| `user://savegame_vorher.json` | der Lauf davor: entsteht bei „Neues Spiel“ und beim Laden eines anderen Stands („Vorheriger Stand“). Wer ihn lädt, tauscht die beiden |
| `user://saves/platz_1.json` bis `platz_6.json` | eigene Plätze |
| `user://saves/testlauf.json` | wo ein Testspielstand weiterspeichert („Letzter Testlauf“). **Ein Testspielstand schreibt nie in den eigenen Lauf** (`GameState.test_run`, `active_path()`) |
| `…json.bak`, `….jpg` | die Fassung davor und das kleine Bild (384 × 216) |
| `user://savegame_unlesbar.json` | ein kaputter Stand, bevor ein neues Spiel seinen Platz übernimmt (es wird nie etwas weggeworfen) |

Geschrieben wird in eine `.tmp`-Datei, die erst nach einer Längenprüfung den alten Stand ersetzt; der wird zur `.bak`. Ist eine Datei beim
Laden beschädigt, kommt die `.bak` zum Zug, mit einer Meldung. Leere, halbe, fremde und neuere Dateien ergeben einen Satz und lassen das
laufende Spiel in Ruhe.

**Fassung:** `SaveStore.VERSION` (jetzt 2). Ändert sich das Format, die Zahl erhöhen und in `SaveStore.upgrade` einen Schritt ergänzen.
Felder, die nur dazukommen, brauchen das nicht: `SaveStore.fit` vergleicht jeden Abschnitt vor dem Laden mit dem, was das System heute selbst
speichert. Falsche Typen und unendliche Zahlen fallen weg, das System nimmt dann seinen Standardwert. Deshalb muss `save_cb` eines Systems
jederzeit aufrufbar sein und Felder in ihrem üblichen Typ liefern.

## Was seit Auftrag 56 mitkommt (Abschnitt `world`)

* Fahrzeuge (höchstens die 30 nächsten): Lage, Lack, Schaden vorn und hinten (die Beulen entstehen daraus neu), Risse in den Scheiben,
  abgefallene Teile, platte Reifen, Totalschaden, geklaute Einsatzwagen samt Blaulicht.
* Ob der Spieler im Auto oder auf dem Rad sitzt, dazu alle Fahrräder und Roller (auch umgeworfene).
* Autos vom Straßenrand, die schon genommen sind; Wetter (auch ein im Testmenü erzwungenes); Blickhöhe.
* Laufende Verfolgung; ob die Beschreibung der Polizei noch passt. Die Stufe selbst steht im Abschnitt `wanted`.
* „Erster Tag“ läuft am gespeicherten Schritt weiter (die Mission meldet sich erst nach dem Laden an, `GameSystem._waiting`).

Outfit, Lager, Bestellungen, Aufträge, Waffen und Kleiderschrank standen schon in den Abschnitten `home`, `deal` und `crime`.

**Platz nicht mehr frei:** Nach einem Umbau der Karte kann ein gespeicherter Platz in einer Mauer liegen. Die Physik drückte das Auto dann nach unten
durch den Boden (so geschehen mit dem Vorderhaus der Wohnung). `CarSpot.settle` (`scripts/car_spot.gd`) prüft jedes geladene Auto vor dem ersten Schritt
und stellt es um: vom Grundstück der Wohnung auf einen Stellplatz im Hof (`HomeBalance.YARD_CARS`), sonst auf den nächsten freien Platz an Straße oder
Gehweg, höchstens 30 m weit. Wer selbst Autos aus Daten aufstellt, ruft es ebenfalls auf. Was frei steht, bleibt genau am Platz.

**Nicht gespeichert:** Beamte und Streifenwagen (sie kommen nach dem Laden neu), Passanten, Verkehr, Leichen und Blut, brennende und
ausgebrannte Wracks, Pfützen nach dem Regen. Wer in einem Laden speichert, steht danach vor der Tür, wer in Bahn oder Bus speichert, an der
Haltestelle. Beulen sitzen an derselben Seite, aber nicht Punkt für Punkt gleich. Lädt man mitten im Spiel, fehlen auch die Autos vom Straßenrand,
die im Lauf davor genommen wurden (bis zum nächsten Start).

## Automatisch speichern

Alle `Balance.AUTOSAVE_SECONDS`, nach dem Schlafen und nach einer Mission. Aber nur an einer sicheren Stelle (`unsafe()` nennt den Grund, wenn
nicht): nicht in der Fahndung, am Boden, schwer verletzt, in schneller Fahrt, in der Luft, in einer Szene oder bei offenem Menü; dann versucht es
das alle 1,5 Sekunden wieder. Der Hauptfaden sammelt nur die Daten ein (gemessen 2 bis 5 ms ohne Grafik), JSON, Datei und Bild
entstehen im Hintergrund, das Bild holt die Grafikkarte ohne Warten.

## Ladeseite und Hauptmenü

Ladeseite: Pausenmenü › **Spielstände**. Gezeigt wird immer nur der nächste freie Platz. Überschreiben und Löschen fragen in der Zeile nach. Das Bild eines Platzes stammt von dem Moment vor dem
Pausenmenü.

Hauptmenü: nur beim normalen Start. Startangaben (`-- --new` …) und Prüfskripte überspringen es; `-- --menu=1` erzwingt es, `-- --menu=0` schaltet
es aus. Solange es offen ist, gilt `GameState.hold_saves`: Es gibt keinen Lauf, nichts wird geschrieben. Es pausiert den Baum nicht (`Menus.live`).

Ereignisse: `game_saved {auto}`, `game_loaded {test}`.

## Mitgelieferte Testspielstände

In `data/saves/`: je Stand eine JSON-Datei und ein Bild, dazu `index.json` mit Titel und Satz. Nie von Hand ändern, sondern neu bauen:

```bash
godot --headless --path godot --script res://tools/build_saves.gd                 # alle, etwa eine halbe Minute; --nur=boss für einen
VK_ICD_FILENAMES=… xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan --resolution 960x540 \
    --script res://tools/build_saves.gd -- --bilder [--gross=/abs/ordner]         # danach die Bilder
godot --headless --path godot --import                                            # neue Bilder anmelden
```

`tools/saves_builder.gd` lässt den Bot aus `deal_bot.gd` nach den echten Regeln handeln, bis Uhrzeit, Wetter, Ruf und Geschäft passen, stellt den Stand
in der Welt auf und speichert ihn auf dem normalen Weg. Ein neuer Stand: Zeile in `DEFS`, Funktion `_make_<id>`, dazu
`_moment_<id>` in `tools/saves_checks.gd`.

| Stand | Moment |
| --- | --- |
| Aufwachen | erster Morgen im Bett |
| Der erste Deal | mittags am Büdchen, Schritt „Kölsch“ aus „Erster Tag“ |
| An der Haltestelle | Ubierring, Schritt „Bahn oder Bus“ |
| Kleiner Dealer | früher Abend am Chlodwigplatz, Stammkunden, eine Bestellung |
| Mehrere Lieferanten | Severinstraße, offene Bestellungen, Anfragen, Aufträge |
| Gut bewaffnet | im Hof neben dem Coupé, Waffen, Lager |
| Mitten in der Verfolgung | drei Sterne, beschädigte Limousine, die Jagd läuft |
| Im geklauten Streifenwagen | zwei Sterne, Blaulicht an |
| Nachts im Regen | gelbe Regenjacke, nasse Straßen |
| Am Rheinufer | auf dem Fahrrad |
| Reich mit allem | zu Hause, alle Lieferanten, Sorten und Waffen, drei Autos im Hof (Geld, Ruf und Vertrauen gesetzt, nicht erspielt) |

## Prüfen

```bash
godot --headless --path godot --fixed-fps 60 --script res://tools/check_saves.gd      # vier Teile, --only=dateien,laeufe,stande,seite
godot --headless --path godot --fixed-fps 60 --script res://tools/check_car_spot.gd   # geladene Autos, deren Platz zugebaut ist
```

Kaputte und alte Dateien, verdrehte Abschnitte, Testlauf gegen eigenen Lauf, sichere Stellen; je Stand Moment, Rundlauf, 20 Sekunden ohne Fehler.
Klicks und Tasten auf Ladeseite und Hauptmenü: `tools/check_ui_input.gd -- --only=stande` (braucht ein Fenster).
