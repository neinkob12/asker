# Anzeige, Karte und Auswahlrad (Auftrag 56, Strang hud)

Alles, was über dem Spielbild liegt. Drei Regeln:

1. **Keine Kästen.** Schrift und Symbole stehen frei auf dem Bild, lesbar durch dunklen Rand und Schatten. Flächen gibt es nur bei Fenstern
   (Pause, Karte, Laden) und beim Band für Ereignisse.
2. **Wenig dauerhaft.** Immer zu sehen sind nur Karte, Gesundheit, Ausdauer und Uhr. Alles andere kommt bei einer Änderung und blendet aus.
   **Z halten** zeigt alles.
3. **Farbe hat Bedeutung.** Grün ist sauberes Geld und Gesundheit, Gelb Schwarzgeld und Auftrag, Blau die Polizei, Rot Gefahr. Der
   Akzent der Farbwelt (Abschnitt „Farbwelten“) ist nur Schmuck und Auswahl: gewählte Waffe, Tacho, Rad, Wegpunkt, Linie am Fensterrand.

Grafik, Symbole und Formen sind eigene Arbeit, die Schrift ist Barlow (OFL, `assets/LIZENZ.md`). Vorbild war die Aufteilung großer
Gangsterspiele (Karte mit Balken unten links, Sterne und Geld oben rechts, Waffe rechts, Auftragszeile unten), keine ihrer Grafiken. Über
die Anzeige von GTA 6 ist Stand Dezember 2026 nichts offiziell bestätigt; wir richten uns nach dem, was man aus Teil 5 kennt.

## Was steht wo

| Ort | Anzeige | Wann | Datei |
|---|---|---|---|
| unten links | Karte mit Uhr, Straße, Gesundheit, Ausdauer | immer; Straße 6 s nach dem Wechsel und im Fahrzeug | `scripts/game/minimap.gd`, `scripts/ui/hud_vitals.gd` |
| darüber | Mitteilungen, höchstens vier; Nachrichten aufs Handy mit Porträt | wenige Sekunden | `scripts/ui/hud_toast.gd` |
| über der Uhr | abgemachte Bestellungen mit Menge, Restzeit, Entfernung | solange sie laufen | `scripts/deal/order_strip.gd` |
| rechts | das Handy (P); Sterne und Geld rücken daneben, Waffe und Tacho gehen aus | solange es offen ist | `scripts/deal/deal_phone.gd` |
| oben rechts | Sterne, darunter Geld mit +/−, Ware, Joints, Aufmerksamkeit | bei Fahndung bzw. Änderung | `scripts/wanted/wanted_hud.gd`, `hud_money.gd`, `hud_count.gd` |
| unten rechts | Waffe mit Munition (die alte Leiste entfällt, solange `WheelBalance.ENABLED` gilt) | 6 s nach Ziehen, Schuss, Nachladen; beim Zielen | `scripts/crime/crime_hud.gd` |
| unten rechts | Tacho mit Gang und Motorwarnung (gelb: beschädigt, rot blinkend: brennt) | im Fahrzeug, die Waffe rückt darüber | `scripts/ui/hud_speedo.gd` |
| unten Mitte | Ziel des Auftrags mit farbigen Wörtern, Zähler, Untertitel | neues Ziel 9 s, Zähler bleibt | `scripts/game/objective_panel.gd` |
| Mitte | Taste am Gegenstand, Balken (Kasse, Ausrauben), Fadenkreuz | nach Bedarf | `scripts/ui/ui_prompt.gd`, `ui_progress.gd` |
| Mitte | roter Bogen: aus dieser Richtung kam der Treffer | 1,6 s | `CrimeHud.hurt_from` |
| oben | Band: Auftrag beginnt, erledigt, gescheitert, verhaftet, gestorben | Ereignis | `scripts/ui/hud_banner.gd` |
| oben Mitte | Warnung „Motor brennt“ mit Sekunden und Taste (`HudAlert.warn`) | solange der Wagen brennt | `scripts/ui/hud_alert.gd` |
| links neben dem Tacho | Schalter L Blaulicht, K Sirene, leuchten in Blau (`hud.slot_switches`) | im geklauten Einsatzwagen | `scripts/ui/hud_switches.gd` |
| in der Welt | Zeichen über Zielen (siehe unten) | Auftrag, Kunde, Ablage | `scripts/game/markers.gd` |
| oben links | Hinweise für neue Spieler | wie bisher | `scripts/hud.gd` |

`toast()` sortiert selbst: Reine Geldbeträge („+45 €“) zeigt der Geldzähler, `Name: „…“` wird Untertitel, alles andere eine Mitteilung.

Unter der Schwarzblende und bei offenem Rad schweigen die Tastenhinweise (`Hud.quiet`), Sterne und Streifen-Pfeil liegen nie über Schwarz.
Eine Anzeige eines anderen Systems, die `area()` hat und in der Gruppe `hud_area` steht, prüft `check_hud` mit.

## Ziele in der Welt

Kein Leuchtstrahl: ein kleines Zeichen in fester Bildschirmgröße (17 Punkte nah, 27 weit weg) über dem Ziel, darüber die Entfernung; der Name
steht nur, wenn man ungefähr hinsieht. Orte haben einen feinen Strich zum Boden, Leute nicht. Am Boden liegt ein dünner Ring (ein
Zeichenaufruf, ab 30 m weg), der die Straße nicht einfärbt. Näher als 1,6 m ist alles weg, dort steht der Tastenhinweis. Nicht im Bild: ein
Pfeil am Rand mit der Entfernung.

## Menüs

Pausenmenü, Tasten, Klangprobe, Testmenü, Rückfrage und Missionen stehen frei auf einem Schatten vom linken Rand, Verhandeln und Einkauf
rechts. Knöpfe (`Glass.button`) sind Schrift mit einer feinen Linie und werden beim Zeigen hell. `add_pause_toggle` landet in der Spalte
„Einstellungen“, `add_pause_page` bei den großen Einträgen. Hauptmenü und Ladeseite: `docs/spielstaende.md`.

## Karte

- Gezeichnet, kein Foto: `tools/build_map_vector.py` macht aus den Kiez-Daten Flächen (`data/map_view.bin`) und das Wegenetz
  (`data/map_net.json`). **Nach jeder Änderung an der Stadt neu laufen lassen** (`python3 godot/tools/build_map_vector.py`, 3 s).
- Die Minikarte dreht sich mit dem Blick und zeigt im Fahrzeug mehr. Bei Fahndung pulsiert sie blau und rot, Polizisten haben Sichtkegel.
- **M** öffnet die große Karte: Mausrad zoomt, Ziehen verschiebt, Klick setzt einen Wegpunkt, Rechtsklick löscht ihn. Der Weg läuft über
  Straßen (`MapNet.route`, `Navigator`), auch zum Ziel eines Auftrags. Einbahnstraßen beachtet er nicht.
- Andere Systeme setzen Wegpunkte mit `Events.send("waypoint_set", {"pos": Vector3})` und löschen sie mit `waypoint_clear`.
- Ein Marker nimmt mit `icon` ein eigenes Symbol (Namen in `data/hud_icons.json`):
  `Events.send("marker_add", {"id": …, "pos": …, "label": …, "kind": "shop", "icon": "coffee"})`.

## Farbwelten

**Probe, der Spieler entscheidet:** Standard ist bis dahin das bisherige Aussehen. Umschalten im laufenden Spiel im Pausenmenü mit „Farbe“
und „Rad-Form“ (gemerkt je Gerät in `user://aussehen.cfg`) oder beim Start mit `-- --farbe=B --form=2`.

| | Name | Akzent | Zweitton | Dunkelton | Warum |
|---|---|---|---|---|---|
| 0 | bisher | Pink | Orange | Violett | der Stand seit Auftrag 56 |
| A | Laterne | Orange `ff8420` | helles Pfirsich `ffcdb0` | Blaugrau `0c1016` | Natriumlicht auf nassem Asphalt |
| B | Rhein | Petrol `127f7c` | Messing `cfb285` | Tiefgrün `071416` | der Fluss, die Kacheln der Kneipe, der Zapfhahn |
| C | Kupferdach | Kupfer `d8976a` | Patina `a3cfc6` | Schiefer `0c1312` | die alten Dächer |
| D | Ziegel | Backstein `a94431` | Kreide `eadccb` | Ruß `130d0b` | Altbau und Kneipentafel |
| E | Emaille | Creme `f1e9da` | Stahl `a9b8c2` | Schwarz `0d0f12` | altes Schild an der Hauswand; bunt ist nur, was etwas bedeutet |

- **Eine Quelle:** `scripts/ui/ui_palettes.gd` (`UiPalettes`, reine Daten). `UiStyle.apply_palette(id)` legt eine Farbwelt an; alle Anzeigen,
  `Glass`, Karten, Handy und Menüs lesen aus `UiStyle`. **Nie eine neue Farbe in eine Anzeige schreiben**, sondern eine Rolle nehmen
  (`ACCENT`, `SECOND`, `INFO`, `INK`, `FILL`, `ROUTE`, `RAMP`, `MAP`, `APPS`, `MARKERS` und die Bedeutungsfarben). Schrift auf einer Fläche
  wählt `UiStyle.on(flaeche)`.
- **Bedeutung geht vor:** Kommt ein Akzent einer Bedeutungsfarbe zu nahe, weicht die Farbwelt aus. Bei A ist Gelb heller und Rot kühler, bei
  C das Kupfer heller und Rot reiner, bei D ist das Rot der Gefahr heller als der Ziegel, bei E sind die Grüntöne satter.
- **Live umschalten:** `UiLook.switch_palette` geht durch alle Anzeigen und tauscht alte Farben gegen neue. Wer in `_draw` aus `UiStyle` liest,
  muss nichts tun; wer Farben beim Bauen mischt oder Bilder behält, bekommt eine Funktion `look_changed()` (in einer 3D-Szene dazu die
  Gruppe `ui_look`).

## Auswahlrad

**Tab halten** öffnet das Rad, das Spiel läuft mit 15 % Tempo. Die Maus wählt das Fach, das Mausrad blättert, Loslassen nimmt. **Tab kurz**
wechselt zur letzten Waffe. Drei Formen stehen zur Wahl: **1 Torturm** (von oben, mit
Zinnen; Standard), **2 Kölschkranz** (rundes Tablett, jedes Fach eine Mulde mit Glas) und **3 Gullydeckel** (Rahmen und Noppenreihen am
Rand). Eine Form ist eine Datei in `scripts/ui/wheel_forms/` und liefert nur Umrisse und Zierlinien, bedient wird überall gleich. Sieben Fächer: Pistolen, Schrotflinte, Maschinenpistole,
Verbrauch, Hände, Werfen, Nahkampf. Im Auto gehen nur die Waffen, die man aus dem Fenster schießen kann, auf Rad und Roller bleibt es zu.

Waffen kommen von selbst aus `WeaponDefs` (Fach aus `pellets`, `auto`, `melee`), die Silhouette aus dem 3D-Modell. Alles andere hängt ein
System beim Öffnen an:

```gdscript
Events.on("wheel_collect", func(d: Dictionary) -> void:
	if verbaende > 0:
		d["items"].append({"id": "verband", "group": "consume", "name": "Verband", "icon": "bandage",
				"count": "×%d" % verbaende, "text": "Heilt 50 Gesundheit", "use": verbinden}))
```

Felder: `id`, `group` (`handgun`, `shotgun`, `smg`, `consume`, `fists`, `throw`, `melee`), `name`, `use`; dazu wahlweise `count`, `icon`,
`weapon` (Silhouette einer Waffe), `shape` (`HudIcons.shape_of(modell)`), `text`, `stats` (`[["Schaden", 0.4], …]`), `active`, `ok` und `why`
(ausgegraut mit Grund). `d["in_car"]` sagt, ob der Spieler im Auto sitzt. Beim Öffnen und Schließen kommen `wheel_opened` und
`wheel_closed`, nach dem Rauchen `joint_smoked`. Neue Fächer und alle Zahlen stehen in `scripts/ui/wheel_balance.gd`.

Mit offenem Handy geht das Rad nicht auf (`phone_opened {width}`, `phone_closed`). Der Schlagring liegt bei den Nahkampfwaffen
(`WeaponDefs.is_fist`), was man trägt, im Fach Werfen.

## Handel und Handy

Verhandeln, Einkauf und Lager stehen frei auf einem Schatten vom rechten Rand (`Menus`, Ausrichtung „right“). Wer mit dir redet, hat ein
**Porträt**: `HudPortrait.customer(cid)` und `HudPortrait.supplier(id)` liefern dasselbe Aussehen wie die Figur auf der Straße
(`Clients.look_seed`, `Suppliers.look_seed`, beide gehen durch `PersonLook.roll`), `PortraitPaint` malt es mit fünf Stimmungen, Blinzeln und
bewegtem Mund. Alle Frisuren und Hüte auf einen Blick: `tools/shot_faces.gd -- --all`. Das Handy ist ein Gerät mit Rahmen, Kamera-Loch und
Statuszeile (`PhoneDevice`), seine Karte dieselbe wie unten links. `Hud.message(titel, text, look)` zeigt eine Nachricht.

## Bausteine für andere Systeme (`scripts/ui/`)

| Klasse | Wofür |
|---|---|
| `UiPalettes`, `UiLook` | Farbwelten als Daten; Umschalten und Merken |
| `WheelForm` | Form des Auswahlrads (Umriss, Zier, Rahmen) |
| `UiStyle` | Farben (Rollen), Schriften, `text()`, `draw_text()`, `draw_bar()`, `colorize()` |
| `HudIcons` | Symbole und Silhouetten: `draw(self, "leaf", mitte, 32, farbe)` |
| `HudFade` | einblenden mit `poke()`, von selbst ausblenden |
| `UiPrompt` | „E  Ansprechen“ mit gezeichneter Taste |
| `UiProgress` | Balken mit Titel und Tastenzeile |
| `HudPortrait` | gemaltes Gesicht einer Person, eckig oder rund, still oder lebendig |
| `DealUi` | Regler, Knopf mit Tastenkappe, Hauptknopf, Trennlinie, Sterne |
| `KeyList` | Tastenliste in zwei Spalten |
| `Glass` | Fenster, Knöpfe und Beschriftungen in Menüs (Name von früher, Aussehen neu) |

Plätze am `Hud`: `slot_top_left`, `slot_top_right`, `slot_feed` (über der Uhr), `slot_bottom_center`, `slot_minimap`. Wer unten rechts
etwas anzeigt, hält mit `right_lift()` Abstand zum Tacho.

## Größe

Alles ist für 1600 × 900 gezeichnet und wächst mit dem Fenster (`Hud.fit_scale`, Faktor 0,7 bis 4). Im Pausenmenü stellt „Anzeige“ die
Größe auf 85, 100 oder 115 %. Weil das Fenster skaliert, rechnen Kameras mit `event.screen_relative`, nie mit `event.relative`.

## Prüfen und Bilder

- `tools/check_hud.gd`: in 35 Zuständen und sieben Auflösungen (960 × 540 bis 3840 × 2160, auch 21:9) überlappt nichts und nichts ragt aus
  dem Bild; dazu Wege, Wegpunkt, Mitteilungen, Geldzähler und Rad. Dauert Sekunden, ohne die Stadt.
- `tools/check_look.gd`: Farbwelten (Kontrast, Abstand des Akzents zu den Bedeutungsfarben, auch farbfehlsichtig), Rad-Formen (Fläche je Fach,
  Symbol frei im Fach, passt ins Fenster) und ob nach dem Umschalten im Spiel keine alte Farbe stehen bleibt. Dauert Sekunden.
- `tools/check_ui_input.gd`: drückt im laufenden Spiel echte Tasten und Maustasten (Rad, Handy, Karte, Menüs, Handel, im Auto, im
  Einsatzwagen, beim Sterben) und prüft danach Mausfang, Zeit und Blick. Braucht ein Fenster (`xvfb-run`), rund acht Minuten auf
  Software-Grafik; mit `--out=` entstehen dabei die Bilder `spiel_*.jpg`.
- `tools/shot_hud.gd`: dieselben Zustände als Bilder über einem Spielbild (`--bg`). Ein neuer Zustand kommt in `tools/hud_fixture.gd`.
- `tools/shot_look.gd`: dieselbe Szene aus dem Spiel in jeder Farbwelt und Form, bei Tag, Nacht und Regen.
- `tools/perf_hud.gd`: Zeichenaufrufe und Zeit. Vorher und nachher auf demselben Rechner (Software-Grafik, 1080p):

  | Lage | Zeichenaufrufe | Dreiecke | Zeichnen auf der CPU |
  |---|---|---|---|
  | steht | 42 → 42 | 2416 → 955 | 0,32 → 0,28 ms |
  | läuft | 42 → 40 | 2412 → 867 | 0,31 → 0,25 ms |
  | alles eingeblendet | 98 → 100 | 6843 → 942 | 0,37 → 0,33 ms |

  Offenes Rad (1600 × 900, `auswahl`): 158 Zeichenaufrufe vor den Formen, danach Torturm 144, Kölschkranz 120, Gullydeckel 116; die beiden neuen
  haben dafür mehr kleine Dreiecke (rund 11.000 statt 4.400), nur solange das Rad offen ist.
  Dazu die Karte, 31 Zeichenaufrufe je Neuzeichnung, nur wenn sie sich bewegt. Auf einer echten Grafikkarte nicht gemessen.
- Bilder: `docs/bilder/hud/`; `spiel_*.jpg` sind aus dem laufenden Spiel, die übrigen aus `shot_hud.gd` und `shot_deal.gd`.
