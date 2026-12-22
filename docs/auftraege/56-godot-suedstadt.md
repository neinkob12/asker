# Auftrag 56: Godot, die Südstadt wächst (Start 21.12.2026)

Rückmeldung des Spielers nach dem Probespielen, verteilt auf acht Stränge.
Stil bleibt **Low Poly**. Was der Spieler sagt, steht in „…“.

| Strang | Aufgabe | gehört ihm (nur er ändert es) |
| --- | --- | --- |
| `karte` | Karte größer: mehr Südstadt aus echten Straßendaten | `tools/build_world.py`, `build_lanes.py`, `build_map.py` und Helfer, `data/` (außer Läden), `assets/world/`, `world_builder.gd`, `world_bounds.gd`, `map_math.gd`, `scripts/life/traffic/traffic_net.gd`, `scripts/stream/stream_balance.gd` |
| `autos` | Autos sportlicher, kein Wackeln beim Einsteigen | Auto-Modelle in `assets/vehicles/` (nicht Bahn, Bus), `vehicle.gd`, `car_*.gd`, `physics_balance.gd` |
| `haende` | Hände kleiner, Kampf dynamisch | `hand*.gd`, `data/hand_arm.json`, `scripts/actions/action_melee.gd`, Schlagen in `player.gd` |
| `kvb` | Bahn und Bus: Optik, Türen, Einsteigen, Mitfahren | `scripts/life/tram/`, `traffic_bus*.gd`, Modelle Bahn und Bus, `tools/build_tram.py` |
| `tempo` | Ruckeln bei viel Polizei, Regen billiger | `scripts/wanted/`, `rain_fx.gd`, `weather_model.gd`, `stream_warmup.gd`, `scripts/stream/` (außer `stream_balance.gd`), Figurenbau |
| `kleinleben` | Müll, Kleinkram, Münzen und Scheine zum Aufheben | neues System `scripts/finds/`, `litter.gd` |
| `laeden` | Läden wie in echt | `tools/fetch_places.py`, `build_shops.py`, `shopfront.py`, `data/shops.json`, `shop_kinds.json`, `scripts/shops/`, `docs/recherche/laeden-*` |
| `verfolgung` | Polizei steckt nicht mehr im Stau, geklaute Streifenwagen, Mannschaftswagen, Sirenen im Takt (Rückmeldung vom 21.12. abends) | `traffic_sim.gd`, `traffic_emergency.gd`, `scripts/carjack/`, Verhalten in `scripts/wanted/` (Vorrat und Tempo: `tempo`) |
| `handel` | Dealen, Handy, Verhandeln, Sorten, Lieferanten, Aufträge (Wunsch vom 21.12. abends) | neues System `scripts/deal/`, `trade_session.gd`, `customers.gd`, `kiosk.gd`, `shop.gd`, `spots_data.gd`, Handel in `balance.gd` und `game_state.gd` |
| `figuren` | Menschen mit richtigem Körper, Rennen und Flucht | `person_*.gd`, `ped_anim.gd`, `pose_*.gd`, `scripts/figures/`, `tools/build_people.py` |
| `wohnung` | Eigene Wohnung mit Hof in der Elsaßstraße (nach `karte`) | neues System `scripts/home/` |
| `hud` | Bildschirm-Anzeigen neu, im Geist von GTA (Minimap, Sterne, Meldungen, Geld, Waffen) | `hud.gd`, `*_hud.gd` (nur Darstellung), `minimap.gd`, `big_map.gd`, `map_draw.gd`, `mission_banner.gd`, `objective_panel.gd`, `markers.gd`, neues `scripts/ui/` |
| `gefuehl` | „Wie GTA 6, nur in Köln, im Untergrund“: offene Welt aus einem Guss (nach dem Zusammenführen, vor `leistung2`) | siehe Abschnitt „Letzte Welle: Gefühl“ |
| `leistung2` | Leistung im Ganzen, nachdem alles zusammengeführt ist | alles, letzte Welle |
| `staende` | Spielstände zu verschiedenen Zeitpunkten (zweite Welle) | `data/saves/`, Ladeseite in `menus.gd` |

Braucht ein Strang eine Änderung in einer fremden Datei: klein halten, mit Kommentar „Auftrag 56“, im Bericht nennen.

## Regeln für jeden Strang

* **Nur im eigenen Worktree arbeiten** (`ws/<strang>`), nie in `/home/user/asker`, nie pushen, keine fremden Zweige.
* Zuerst lesen: `CLAUDE.md` (Abschnitte zum Godot-Spiel), `godot/README.md`, das passende `godot/docs/*.md`.
* `export XDG_DATA_HOME=/tmp/godot-xdg-<strang>`; einmal und nach neuen `class_name`: `godot --headless --path godot --import`.
  Prüfungen: `timeout 280 godot --headless --path godot --script res://tools/check_game.gd`. Python mit `bpy`, `shapely`,
  `mapbox_earcut`, `pyarrow`, `numpy`, `pillow` ist installiert.
* Bilder: `VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver
  vulkan --resolution 960x540 …` mit den Skripten `tools/shot_*.gd` (ohne ganze Stadt, Sekunden) oder das Spiel mit `-- --new --shot=…`
  (Minuten). **Bei allem Sichtbaren gilt: im Bild ansehen und nachbessern**, Zahlen allein haben hier schon oft getäuscht.
  Es laufen mehrere Stränge auf vier Kernen: nie mehr als ein Godot gleichzeitig je Strang, Zeitprüfungen im Zweifel wiederholen.
* Systeme kennen einander nicht direkt (Autoload `Events`, Gruppen, `GameState.register_section`). Stellwerte ins Balance-File mit Kommentar.
* Skripte in Fahrzeugen und Verkehr zitieren nie den Typ `Player` (sonst kompilieren Prüfskripte nicht).
* Läden, Linien, Marken und Personen heißen erfunden (HEIKEL).
* Die Karte wird gerade größer (Strang `karte`): keine festen ±220 m, Orte aus `placement.json` lesen; der Ursprung bleibt derselbe.
* Liefern: Code, das zugehörige `godot/docs/*.md` nachgezogen, eine Prüfung `godot/tools/check_<name>.gd`, `load_all.gd -d` ohne neue Warnungen,
  `check_game`, `check_systems`, `check_together` und die eigenen Bereichsprüfungen grün. `CLAUDE.md` und dieses Blatt ändert nur der Zusammenführer.
* Oft und klein committen (genaue Pfade, auch `.gd.uid` und `.import`, nie `.godot/`), Nachricht Deutsch, am Ende:
  `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>` und
  `Claude-Session: https://claude.ai/code/session_01AJXXnHWJBXfWhsU7ZJwTQb`
* Bericht am Ende: was gebaut ist, Messwerte vorher und nachher, Prüfungen mit Zahlen, Pfade der Bilder, was nicht geprüft oder offen ist. Ehrlich.

## Letzte Welle: Gefühl (Strang `gefuehl`)

Wunsch des Spielers: „Am Ende nochmal mehr fühlen lassen wie GTA 6. Dass man wirklich das Gefühl hat, man ist in einem Open-World-Game, kann alles machen,
in Köln gespielt, im Untergrund.“ Startet erst auf dem zusammengeführten Stand und **verbindet**, was da ist, statt neue Einzelsysteme zu stapeln:

1. **Selbst spielen und eine Mängelliste führen:** drei Wege von je etwa 20 Spielminuten (dealen, Ärger mit der Polizei, nur herumstreunen), jede Stelle notieren, an der die Welt leer, stumm oder unlogisch ist.
2. **Welt reagiert:** Leute kommentieren Auto, Waffe, Prügelei und Ruf; Zeugen filmen; Streit, Straßenmusik, Taschendieb, Panne, Unfall, Razzia bei anderen, Deal in der Gasse als kleine Zufallsereignisse, in die man eingreifen kann; höchstens eins gleichzeitig in der Nähe.
3. **Alles anfassbar:** die nächsten zehn Dinge, die man im Vorbeigehen versucht (Automat, Bank, Kippe, Klingel, Mülltonne, Büdchen-Kölsch, Radio, Taxi, Bahn, Rad), tun etwas Sinnvolles.
4. **Übergänge ohne Bruch:** Einsteigen, Türen, Handy, Verhandlung, Verhaftung, Tod, Aufwachen in der Wohnung; Kamera und Ton gehen mit.
5. **Klang und Licht:** Stadtbett je Ort und Uhrzeit, Radiosender mit erfundenen Moderationen, Musik zieht bei Fahndung an; Stimmung je Tageszeit (goldene Stunde, nasse Nacht mit Neon).
6. **Anfang:** Aufwachen in der Wohnung, ein Auftrag, der in zehn Minuten durch alles führt (Hof, Büdchen, erster Deal, Bahn, erstes Auto, erster Ärger).
7. **Köln:** Ton, Sprüche, Orte, Büdchen, Kölsch, Bahn; alles erfunden benannt.

Regeln: erst Fehler und Brüche, dann Neues; keine schlechtere Bildzeit; eigene Grafik, Musik und Texte, nichts von Rockstar übernehmen.

**Reihenfolge am Ende:** zusammenführen, `wohnung`, `gefuehl`, `leistung2`, `staende`, Schlussprüfung.

## Leistung als Bedingung (Spieler, 21.12.2026: „Das alles muss natürlich auch performance-technisch passen“)

* **Vor und nach jedem Zusammenführen** misst der Zusammenführer dieselben Lagen allein auf dem Rechner (`tools/perf_stress.gd`: ruhig, menge, schuesse,
  crash, stau, Polizei, Regen; Mittel, 99 %, schlimmstes Bild) und `tools/census.gd` (Knoten, Draw Calls, Dreiecke, Lichter, Ladezeit). Bezug ist der Stand 2a34c057.
* **Grenze:** Ein Strang darf das Mittel einer Lage um höchstens 0,3 ms und das schlimmste Bild um höchstens 2 ms verschlechtern (Cloud-CPU). Mehr geht zurück an den Strang.
* **Ziel am Ende (`leistung2`):** trotz fünffacher Kartenfläche in keiner Lage langsamer als der Bezug; bei Polizei und Regen deutlich schneller; keine Ruckler beim Erscheinen.
* Grafikstufen (niedrig, mittel, hoch) im Pausenmenü als Sicherheitsnetz, nicht als Ersatz fürs Optimieren.
* Echte Bildraten gibt es nur auf dem Rechner des Spielers (F3).

### So machen es große Spiele, so machen wir es (`leistung2`)

Stand im Projekt geprüft am 21.12.2026: Laden nach Bedarf, MultiMesh und Sichtweiten gibt es; **Verdeckung, Hochskalieren und Laden im Hintergrund-Thread fehlen**
(kein `OccluderInstance3D`, kein `use_occlusion_culling`, kein `scaling_3d_mode`), dazu 4-fach-MSAA und vier Schattenstufen mit 4096 fest an.

| Reihenfolge | Große Spiele | Bei uns in Godot |
| --- | --- | --- |
| 1 | Nichts zeichnen, was hinter Häusern liegt | Verdeckungskörper aus den Hausgrundrissen (einfache Kästen je Block, in build_world.py erzeugt), `use_occlusion_culling`; in engen Straßen vermutlich der größte Gewinn |
| 2 | Intern kleiner rechnen, hochskalieren, Auflösung nach Bildzeit | FSR (`scaling_3d_mode`) mit Stufen, Auflösung dynamisch nach gemessener Bildzeit; MSAA je Grafikstufe |
| 3 | Schatten teilen und seltener rechnen | zwei bis drei Schattenstufen, kürzere Reichweite, Kleinkram und Fernes ohne Schatten, wenige Schattenlichter nachts |
| 4 | Ferne Blöcke als ein einziges grobes Netz (HLOD) | je Kachel ein zusammengefasstes Fernnetz statt vieler Einzelteile |
| 5 | Ferne Menschen und Autos sind nur Daten | außer Sicht nur Punkt auf einer Route, Körper, Skelett und Wegsuche erst in der Nähe; ferne Figuren gebacken animiert im MultiMesh |
| 6 | Festes Zeitbudget je Bild für jede Aufgabe | gemeinsamer Verteiler für KI, Sichtstrahlen, Wegsuche und Bauen mit Budget in Mikrosekunden, Dringendes zuerst |
| 7 | Laden im Hintergrund, alles aus Vorräten | `load_threaded_request`, `WorkerThreadPool`, Vorräte für Figuren, Autos, Effekte |
| 8 | Shader vorher übersetzen | Aufwärmbild beim Laden für alle Materialien, Ladebalken statt Ruckler |

Erst messen, dann in dieser Reihenfolge; jede Maßnahme einzeln mit Zahl vorher und nachher, und das Bild muss gleich gut aussehen.

## Ergebnis (22.12.2026)

Alle Stränge sind zusammengeführt. Beschreibungen liegen je Thema in `godot/docs/`, die Liste der Systeme in `godot/README.md`.

**Leistung** (Rechenzeit des Hauptfadens in der Cloud, Mittel / längstes Bild in ms; Bezug ist der Stand vor dem Ausbau, 2a34c057):

| Lage | Bezug | jetzt |
| --- | --- | --- |
| ruhig | 8,3 / 45 | 7,2 / 17 |
| Menge | 15,4 / 125 | 12,1 / 26 |
| Schüsse | 15,8 / 55 | 11,1 / 26 |
| Stau | 14,8 / 43 | 10,1 / 18 |
| Fahndung Stern 5 | 13,9 / 53 | 12,2 / 30 |
| Regen | 12,5 / 67 | 12,4 / 41 |
| Nacht | 10,9 / 28 | 11,3 / 23 |
| Fahrt | 8,8 / 116 | 10,3 / 25 |
| Laden des Spiels | 3,8 s | 4,9 bis 5,9 s |

Das Ziel „in keiner Lage langsamer“ ist bei Nacht und Autofahrten nicht erreicht, die langen Bilder sind überall kürzer.

**Offen und ehrlich**

- Niemand hat das Spiel live gespielt: Bildrate, Klang und Bewegung sind nur durch Zahlen und Standbilder belegt.
- `check_chase`: Streifen kommen in 148 von 163 Fällen an, aber einzelne stehen bis zu 93 s, wenn der Spieler auf der Fahrspur steht (Grenze der Prüfung: 75 s).
- Alle übrigen Prüfungen sind auf diesem Stand grün, dazu Szenarien, Zufallslauf und Dauerlauf (`check_long`).
- `check_crossing` schwankt: Je nach Lauf geben 1 bis 19 von etwa 60 Leuten das Warten am Bordstein auf; selten bleibt ein Beamter an einem Hindernis hängen.
- Je einmal gesehen und nicht wiederholbar: Absturz im Ton-Faden von Godot (Signal 11), Sanitäter unter dem Boden.
- Die Übergänge liegen dort, wo Fußwege die Straße queren, nicht immer auf den gemalten Zebrastreifen. Kunden erscheinen nur, wo sie ohne Querung hinkommen.
- Foto-Nachträge (`docs/recherche/chlodwigplatz-fotos.md`), Zinnen am Severinstor und die Kartenlinie zu Fuß sind noch nicht umgesetzt.
