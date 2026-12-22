# Auftrag 59: Animation neu (Godot-Spiel)

Stand: Schritt 0 „Fundament“ gebaut (22.12.2026), wartet auf das Ja des Spielers; Schritte „Körper“ und „Ego“ noch nicht begonnen. Auftrag 58 ist die Gegenstände-Probe (eigene Session).

## Wunsch des Spielers

„Wie wir die Waffen halten, Sachen werfen, Rennen von den Personen, also alle Animationen, die mit der Person an sich zu tun haben,
müssen komplett überarbeitet werden.“ Vorbild sind große Spiele (GTA 6).

## Was heute falsch ist

1. **Bewegung aus Formeln.** `tools/build_gaits.gd` rechnet Gehen, Joggen, Rennen und Flucht aus Zahlen. Die Füße stimmen, aber Gewicht,
   Hüfte, Schultern und die kleinen Unregelmäßigkeiten eines Menschen fehlen. Auf `godot/docs/bilder/figuren/nachher_gang.jpg` bleibt
   der Rumpf fast starr, und jede Fluchtart hat dieselben Beine.
2. **Es fehlen die Bewegungen dazwischen:** Anlaufen, Abbremsen, Umdrehen im Stand, Ecken laufen, Schritt zur Seite.
3. **Wenig Auswahl:** wenige Gangarten für alle Leute, Handlungen meist nur als Oberkörper-Ebene über den Beinen.
4. **Ego-Hände** (`scripts/hands.gd`): Lage und Schwung sind gesetzte Zahlen und nur an Standbildern beurteilt.
5. **Geprüft wurden Zahlen und Einzelbilder, nie Bewegung.** Das ist der Hauptgrund, warum frühere Runden nicht gereicht haben.

## Wie große Spiele es machen

- **Aufnahmen echter Menschen** sind die Grundlage. Rockstar mischt nach Presseberichten tausende Aufnahmen mit Physik und passt sie
  im Spiel an verschiedene Körper an.
- **Passende Aufnahme zum Moment:** The Last of Us 2 und For Honor suchen laufend die beste Stelle in einer Datenbank („Motion Matching“).
- **Darüber gerechnete Ebenen:** Füße kleben am Boden, Blick folgt, Treffer federn nach.
- **Ego-Sicht:** kurze Handanimationen plus Federn für Rückstoß, Trägheit und Schwanken (Crysis, Overwatch).

## Woher die Bewegungen kommen

| Quelle | Lizenz | Urteil |
|---|---|---|
| Quaternius UAL 1 (schon drin) und UAL 2 Standard | CC0 | **nehmen.** UAL 2 hat 43 Clips, u. a. `OverhandThrow`, `Melee_Hook`, `Hit_Knockback`, `LayToIdle`, `Idle_TalkingPhone_Loop`, `Walk_Carry_Loop`, `Idle_FoldArms_Loop`. Von Hand animiert. Download über OpenGameArt geht. Andere Knochennamen als UAL 1 |
| 100STYLE (Ian Mason, 100 Gangstile, 60 Bilder/s, BVH) | CC BY 4.0 laut Projektseite | **nehmen** für Gehen, Rennen und Stehen. Lizenz bei Zenodo geprüft, `zenodo.org` ist freigegeben. Namensnennung in `LIZENZ.md` und im Abspann. `100STYLE.zip` hat 1,5 GB: nie ins Repo, nur einzelne Dateien daraus holen (zenodo.org/records/8127870) |
| CMU Mocap (über 2.500 Aufnahmen) | frei, auch in verkauften Spielen; die Daten selbst nicht weiterverkaufen (nur aus zweiter Hand gelesen, vor Nutzung auf `mocap.cs.cmu.edu` prüfen) | **nur wenn nötig** für Werfen, Kampf, Stürze; verrauscht. Die Seite war am 22.12. aus der Cloud nicht erreichbar, der Plan darf nicht davon abhängen |
| Bandai Namco, Ubisoft LAFAN1 | nur nicht kommerziell | **verboten** |
| BONES-SEED | eigene Lizenz, keine öffentlichen Kopien | **nicht**, das Repo ist öffentlich |
| Mixamo | Rohdateien nicht weitergeben | **nicht**, das Repo ist öffentlich |

## Was wir nicht brauchen

- **Blender-MCP:** steuert ein offenes Blender auf dem Rechner des Spielers. Die Sessions haben Blender als Python-Paket (`bpy`), das reicht.
- **KI, die Bewegung aus Text erzeugt** (NVIDIA Kimodo braucht rund 17 GB Grafikspeicher): höchstens später für einzelne Lücken.
- **Motion Matching als Erweiterung:** Die verfügbare (MIT) nennt Godot 4.4, wir haben 4.8, und bei vielen Passanten ist die Last unklar.
  Zuerst gute Aufnahmen mit sauberen Übergängen; erst wenn das nicht reicht, ein Versuch nur für nahe Figuren.

## Ablauf

### Wann was anfangen darf

| Schritt | wartet auf |
|---|---|
| 0 Fundament | nichts: nur neue Dateien; Probe-Filme nach dem Merge der Modelle mit den neuen Personen wiederholen |
| Session B „Ego“ | Auftrag 58, Gegenstände (`claude/gegenstaende-probe`, PR 173) auf main |
| Session A „Körper“ | Auftrag 60, 3D-Modelle (`claude/keen-mccarthy-4wps3r`) auf main; dort entstehen neue Körper und Hände, auch `build_gaits.gd` und `ped_motion.gd` ändern sich |

### Schritt 0: Fundament (eine Session, zuerst, klein)

1. `tools/build_mocap.py`: BVH/GLB lesen, auf unser Skelett (`DEF-…`) übertragen, Schleifen schließen, Füße am Boden halten, als Clip
   mit Schrittlänge schreiben (gleiche Regeln wie `gaits.res`: ein Doppelschritt je Sekunde, linker Fuß zuerst). Nur gebrauchte Clips ins Repo.
2. `tools/film_anim.gd`: nimmt eine Bewegung als **Film** auf (Seite, vorn, Ego; 30 Bilder/s, mp4) und legt alt und neu nebeneinander.
3. Probe: Gehen und Rennen einer Person, dazu die Pistole ziehen und schießen. **Der Spieler sieht die Filme und sagt Ja oder Nein**,
   bevor es weitergeht.

### Danach zwei Sessions gleichzeitig

**Session A „Körper“: Leute auf der Straße.** Besitzt `pedestrian.gd` (nur Animationsteil), `ped_anim.gd`, `figures/ped_motion.gd`,
`act_layers.gd`, `pose_*.gd`, `person_pose.gd`, `person_style.gd`, `idle_acts.gd`, `ragdoll.gd`, `tools/build_gaits.gd`.

1. Gehen, Joggen, Rennen in 8 bis 12 Arten (jung, alt, eilig, müde, betrunken, breitbeinig …)
2. Anlaufen, Bremsen, Umdrehen, Ecken; Oberkörper lehnt in die Kurve
3. Füße per IK an Bordstein und Stufe (`TwoBoneIK3D`), Blick und Kopf vor dem Körper
4. Flucht, Stolpern, Treffer, Sturz und Aufstehen; Physik nach dem Treffer weich in die Animation
5. Beamte und Gegner: Waffe halten, zielen, schießen, nachladen, hinter Deckung; Werfen und Schlagen mit ganzem Körper
6. Stehen, reden, telefonieren, rauchen, tragen, sitzen

**Session B „Ego“: deine Hände, Waffen und Kamera.** Besitzt `hands.gd`, `hands_balance.gd`, `hand_*.gd`, `actions/action_throw.gd`,
`actions/action_melee.gd`, `actions/action_carry.gd`, `actions/throw_*.gd` und den Kamerateil von `player.gd`.

1. Halten: jede Waffe mit Gewicht, Ellbogen und Handgelenk natürlich; Ruhe, Gehen, Rennen, Zielen, Ducken, an der Wand
2. Federn statt fester Kurven: Rückstoß, Nachziehen beim Umsehen, Landen, Anhalten
3. Ziehen, Wegstecken, Nachladen je Waffe mit klaren Kontaktpunkten von Hand und Magazin
4. Werfen: Ausholen aus dem Körper, Loslassen genau im richtigen Bild, Nachschwung; je nach Gewicht verschieden
5. Schläge, Messer, Schläger; Handy, Geld, Tütchen, Tür, Aufheben
6. Kamera: Schritt und Atem spürbar, aber nie Übelkeit; Stärke im Pausenmenü einstellbar

**Absprachen:** Keine Session ändert Dateien der anderen; gemeinsame Werkzeuge aus Schritt 0 ändern nur nach Nachricht. `pedestrian.gd` gehört
A; braucht B dort etwas (Wurf, Übergabe), schreibt B es A. Eigene Zweige, je ein
Draft-PR auf main, nacheinander gemergt. Agents: Opus 5.6 auf Mittel, höchstens zwei gleichzeitig, kurze Aufträge.

## Ergebnis Schritt 0 (22.12.2026)

Beschreibung und Übersicht aller 92 Clips: `godot/docs/animation.md`.

- **Werkzeug:** `tools/build_mocap.py` holt die Aufnahmen, überträgt sie auf unser Skelett und schreibt `mocap.res` (92 Clips, rund 1,2 MB).
- **Quellen:** 100STYLE (Gehen, Joggen, Rennen, Stehen), Quaternius UAL 2 (Handlungen) und neu EMM („Environment-aware Motion Matching“,
  CC BY 4.0, zenodo.org/records/17220516) für Loslaufen, Anhalten und Drehen: das fehlt in 100STYLE. CMU wurde nicht gebraucht.
- **Film:** `tools/film_anim.gd` (eine Figur, alt neben neu) und `tools/film_street.gd` (neun Passanten im Betrieb).
- **Rennen neu** (Rückmeldung des Spielers: zu gebückt, Beine zu geknickt): aus Messpunkten echter Läufer (Maus u. a., CC0), siehe
  `godot/docs/animation.md`, Abschnitt „Rennen aus Messpunkten“.
- **Eingeschaltet** (Ja des Spielers, 22.12.2026): Gehen, Joggen, Rennen und Stehen der Leute mit Aufnahmen, 20 Gangstile. `-- --anim=alt` schaltet zurück.
- **Nennung:** Seite „Mitwirkende“ im Hauptmenü und Pausenmenü (`scripts/credits.gd`).
- **Prüfung:** `check_mocap` (595 Prüfungen). Beim Bau gefunden: Alte Leute rutschten im langsamen Gehen um 35 %, weil das Spiel dort zur Hälfte
  den Stand einmischte; jetzt 6 %.
- **Grün:** `check_figures`, `check_body`, `check_anim`, `check_riders`, `check_carjack`, `check_saves`, `check_ui_input`, `check_together`,
  `check_mocap`, `load_all` (eine alte Warnung in `game/markers.gd`). `check_body` erlaubt beim Gehen mit Aufnahmen gebeugte
  Arme (Stil der Person), nur das alte Gehen muss sie hängen lassen.
- **Mit den neuen 3D-Modellen (PR 175) probiert:** `check_mocap` 605/0, Gehen und Rennen als Film angesehen, passt ohne Änderung.
- **Schwankt schon auf main:** `check_stream` („nach dem Durchqueren“) fiel in vier Läufen auf main dreimal durch, auf diesem Zweig zweimal.
- **Leistung** (ohne Grafikkarte, ms je Bild im Mittel, `perf_stress`): ruhig 9,4 alt und 7,9 neu, Menge 16,1 und 12,9, Schüsse 17,8 und 15,4. Der
  Unterschied liegt im Rauschen (vor der Änderung 7,7, 14,4, 15,6); Speicher rund 6 MB mehr. Keine Bildrate auf echter Grafikkarte gemessen.
- **Offen für „Körper“:** Loslaufen, Anhalten, Drehen und die Handlungen sind nur als Film gezeigt, nicht eingebaut; Filme mit den neuen
  Körpern aus Auftrag 60 wiederholen; Handy und Gehstock in die Hand geben, dann passen die Telefon- und Stock-Gänge.

## Session „Körper“, Schritt 1: Probe (22.12.2026, wartet auf das Ja des Spielers)

- **Eingebaut:** Loslaufen, Anhalten, Umdrehen und Drehen im Stand, dazu Schreck und Flucht (`ped_steps.gd`, `ped_feet.gd`). Einzelheiten und Messwerte
  in `godot/docs/animation.md`, Abschnitt „Übergänge im Spiel“.
- **Gefunden und behoben:** Füße rutschten umso mehr, je weiter die Bildrate von 60 abwich. Und: Ein Sanitäter an der Wagentür konnte unter den
  Straßenboden gedrückt werden (Meldung aus `check_scenarios`, schon vorher da); `_catch_fall` holt solche Leute zurück. Der Passant unter dem
  Boden war vom Rand der künstlichen Testfläche gelaufen.
- **`check_mocap`** las die Haltung vor der Fußschicht und zählte ohne Bild viel zu viele Bilder; jetzt misst es das, was man sieht.
- **Neue Prüfung** `check_steps`: 89 Prüfungen. Die Testplatte in `check_scenarios` ist größer, dort lief sonst jemand über den Rand.
- **Schwankt schon vorher:** `check_carjack` (Zeugen; alt 1 von 3 Läufen rot, neu 3 von 3 grün), `check_body` unter Last (zwei Physikschritte je Bild).
- **Leistung** (ohne Grafikkarte, `perf_stress`, ms je Bild im Mittel, vorher / nachher): zwei Läufe: ruhig 12,8 / 13,1 und 14,5 / 13,9, Menge 20,8 / 21,5 und 21,2 / 22,9. In der Menge also rund 1 ms mehr.
  `census`: gleich viele Zeichenaufrufe und Dreiecke (unter 3 % Unterschied), 10 bis 15 MB mehr Speicher.
- **Offen:** siehe „Was noch unecht aussieht“. Alles nur als Film auf leerer Fläche gesehen, keine Bildrate auf echter Grafikkarte gemessen.
## Session „Ego“, Schritt 1 (22.12.2026)

**Ja des Spielers am 23.12.2026: Die neuen Handbewegungen sind Standard,** `--anim=alt` schaltet zurück. Was unten vom alten Standard steht, ist überholt.

Drei Filme alt gegen neu: Pistole, Flasche werfen, Faustschläge. Nur mit `-- --anim=neu`, Standard bleibt alt. Beschreibung:
`godot/docs/haende.md`, „Neue Bewegung“.

- **Pistole:** federt und schleppt nach, senkt sich beim Rennen, kommt beim Schuss sofort hoch. Beim Nachladen fällt das leere Magazin heraus,
  die Linke holt ein neues, schiebt es hinein und zieht den Schlitten durch.
- **Wurf:** Ausholen neben dem Kopf, freie Hand zeigt zum Ziel, die Flasche verlässt die Hand im Bild des Loslassens. **Geändert:** Sie fliegt
  dadurch 0,14 s nach dem Loslassen der Taste (vorher sofort, während die Hand noch gar nicht vorn war). Kraft und Tempo sind gleich.
- **Fäuste:** mehr Weg aus Schulter und Kopf, die andere Faust geht im Gegenzug zurück. Schaden, Trefferzeit und Schub sind gleich.
- **Fäuste, zweite Runde** (Rückmeldung: „noch zu starr, der Winkel passt nicht“): alle sechs Schläge neu als Gelenkkette aus Rumpf, Schulter,
  Ellbogen und Unterarm (`scripts/hand_punch.gd`), nach Messungen an Boxern. Der zweite Schlag der Serie ist jetzt eine rechte Gerade. Die Faust geht
  nicht mehr durch die Deckungshand. Danach wieder grün: `load_all`, `check_hands`, `check_melee_feel` und `check_together` in beiden Stilen,
  `check_ego`, `check_melee_game`, `check_actions`, `check_actions_edge`, `check_carry` und `check_crime` im neuen. Am Gegner nur Standbilder gesehen.
- **Kamera:** Schritte, Landung, Schuss und Treffer; Pausenmenü „Kamerabewegung“ (aus, wenig, normal).
- **Schalter:** Die Hände haben einen eigenen (`HandMotion.enabled()`) und laufen nur mit ausdrücklichem `--anim=neu`. Auf dem Zweig von PR 176 sind die
  neuen Bewegungen der Leute schon Standard; dieses Ja gilt nicht für die Probe hier. Nach dem Ja des Spielers den Standard dort umstellen.
- **Grün:** `load_all -d`, `check_items`, `check_mocap`, `check_graphics`, `check_systems`, `check_riders`, `check_carjack`, `check_hud` (mit Auswahlrad, ein
  `check_wheel` gibt es nicht); in beiden Stilen `check_hands`, `check_melee_feel`, `check_melee_game`, `check_actions`, `check_actions_edge`,
  `check_carry`, `check_crime`, `check_together`; neu `check_ego`. Angepasst: `check_actions` und `check_carry` warten im neuen Stil auf das
  Loslassen (0,14 s), `check_hands` misst Zittern und Landung ohne den gewollten Atem.
- **Skriptfehler, der schon da war:** `check_actions_edge` meldet Zugriffe auf freigegebene Figuren in `feel/company.gd`, in beiden Stilen.
- **Leistung** (`perf_stress`, ohne Grafikkarte, ms je Bild im Mittel; vorher, danach alt, danach neu): ruhig 7,0 / 7,6 / 8,4, Menge 17,1 / 14,3 / 15,2,
  Schüsse 17,3 / 15,3 / 15,3. Je ein Lauf, die Läufe schwanken um mehr als diese Unterschiede. Keine Bildrate gemessen.

## Session „Ego“, Schritt 2 (22.12.2026): alle Waffen und Handgriffe, Probe

Der Spieler hat Schritt 1 freigegeben („Mach mal noch die übrigen Waffen und Handgriffe und das optimieren wir dann nochmal im Nachhinein perfekt“).
Weiter nur mit `-- --anim=neu`. Beschreibung: `godot/docs/haende.md`, „Neue Bewegung“.

- **Schusswaffen:** Revolver (Trommel, Hülsen, Schnelllader), Maschinenpistole (Magazin, Verschluss), Schrotflinte (Patrone für Patrone, Pumpe).
  Nachladezeiten unverändert, eigene Töne, deren Klicks auf den Bildern sitzen.
- **Schlagen:** Schläger, Messer, Brechstange, Latte, abgebrochene Flasche auf glatten Bahnen, Rückprall beim Treffer, Reihen mit Rückhand und Stich.
  Trefferzeit, Dauer und Schaden unverändert.
- **Alltag:** Handy, Handel, Geld, Joint, Zugreifen beim Benutzen, Gewicht beim Heben, Tragen und Werfen.
- **Kein Umbau:** Lenken (Fahrzeuge sind in der dritten Person, die Hände sind nicht im Bild). Der Taschendiebstahl hat keine eigene Geste.
- **Gefunden:** Nach der letzten Schrotpatrone sprang die Linke in einem Bild 23 cm an den Vorderschaft; `check_ego` misst das jetzt.
- **Noch unecht:** Ärmel faltet sich beim Stich ein bis zwei Bilder, Griff nach vorn zielt in die Bildmitte statt auf die Klinke, Hände verdecken
  Schnelllader, Magazin und Schlitten oft. Beurteilt an Filmen aus dem Testraum und Standbildern aus der Severinstraße (Tag, Regennacht), Töne nicht angehört,
  nicht im Spiel gespielt.
- **Grün** (nach dem Zusammenführen mit main): `load_all`, `check_hands`, `check_melee_feel`, `check_together` in beiden Stilen; `check_ego`, `check_items`,
  `check_mocap`, `check_graphics`, `check_systems`, `check_melee_game`, `check_actions`, `check_actions_edge`, `check_carry`, `check_crime`, `check_arms` im
  neuen; `check_hud`, `check_riders`, `check_carjack` im alten. Angepasst: `check_hands` wartet, bis die Hand das Ding wirklich hält.
- **Leistung** (`perf_stress`, ohne Grafikkarte, ms je Bild im Mittel, alter / neuer Stil): ruhig 9,3 / 8,5, Menge 15,8 / 15,6, Schüsse 14,6 / 16,9.
  Je ein Lauf, der Unterschied liegt in der Schwankung. Keine Bildrate gemessen.

## Regeln

- **Jede Änderung als Film ansehen**, aus den Bildern des Films in Folge. Zahlen allein gelten nicht als Beleg.
- Alt und neu umschaltbar (`-- --anim=alt`), solange der Spieler vergleicht.
- Leistung: ferne Figuren rechnen weiter seltener (`actor_lod.gd`), Fuß-IK nur nah. `perf_stress` und `census` vorher und nachher.
- Zufall je Figur nur aus ihrem eigenen Generator. Kein fremdes Material ohne Eintrag in `assets/LIZENZ.md`.

## Fertig, wenn

- Füße rutschen am Boden höchstens 5 % des Tempos, auch beim Anlaufen und Drehen; kein Sprung zwischen zwei Haltungen
- `check_figures`, `check_body`, `check_anim`, `check_hands`, `check_arms`, `check_arms_all`, `check_actions`, `check_carry`,
  `check_riders`, `check_carjack`, `check_wanted`, `check_stream`, `check_together`, `load_all` grün
- **der Spieler hat die Filme gesehen und Ja gesagt**, danach selbst gespielt

## Quellen

Lizenzen und Technik gelesen am 22.12.2026: opengameart.org/content/universal-animation-library-2, ianxmason.github.io/100style,
github.com/BandaiNamcoResearchInc/Bandai-Namco-Research-Motiondataset, github.com/ubisoft/ubisoft-laforge-animation-dataset,
bones.studio/info/seed-license, github.com/GuilhermeGSousa/godot-motion-matching, github.com/ahujasid/blender-mcp,
godotengine.org/article/inverse-kinematics-returns-to-godot-4-6, dallasnews.com (Physik in GTA VI), gdcvault.com/play/1027118.
Zum Teil nur als Suchauszug gelesen, nicht die ganze Seite.
