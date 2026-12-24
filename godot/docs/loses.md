# Lose Dinge (Auftrag 69, System `loses`)

Alles, was in der Stadt nicht festgemacht ist: Papier im Wind und im Fahrtsog, Dinge zum Nehmen und Werfen, Bälle und Dosen zum Treten,
Laubhaufen, Flyer, Plakate, Geldregen. Das System kennt andere Systeme nur über `Events`, Gruppen und `game.systems` und darf fehlen:
`-- --loses=0` schaltet alles ab, `-- --loses=air,papers` lässt nur diese Teile laufen.

## Aufbau

```
scripts/loses/
  loses_balance.gd   Teile (PARTS) mit Grafikstufe, alle Stellwerte, Papierarten (PAPER), Klänge (SOUNDS)
  loses_system.gd    lädt die Teile, misst ihre Zeit (`cost`, `peak`), Spielstand (Abschnitt `loses`), Testmenü
  loses_audio.gd     ein Vorrat an Stimmen: `play_at(key, ort, db)`, `impact(key, ort, tempo, belag)`, `looped(key)`
  air_field.gd       `flow(ort, boden)`: Wind mit Böen, Wirbel hinter Fahrzeugen, Druckwellen, Windhosen
  papers.gd          alle Bögen in einem Zug: liegen, fliegen, hängen, mitfahren, nass kleben
  throw_list.gd      DIE LISTE: jedes kleine Ding (ITEMS), was es hinterlässt (MESS), alles andere in der Welt (WORLD), vor welchem Laden was steht (LOTS)
  loses_models.gd    Bild eines Dings (Ladenmodell, Fundstück oder eigenes)
  splats.gd          Flecken, Pfützen, Scherben, Krümel
  rolling.gd         Treten, Rollklang, Wiese bremst, Dose platt, Ball zurück
  lots.gd            Dinge vor den Läden, Inhalt aufgeplatzter Kisten und Säcke
  piles.gd           Laubhaufen
  birds.gd           Tauben fliegen vor Würfen auf und picken Brot
  flyer_man.gd       Flyerverteilung am Platz
  posters.gd         Plakate abreißen
  money_rain.gd      Geldregen
scripts/actions/throwable.gd, action_throw.gd, throw_hit.gd   Aufheben, Werfen, Treffen (System `actions`, liest `ThrowList`)
assets/loses/        papier.png, kleckse.png, ball.png, ball_n.png, dose.png (alles selbst gerechnet)
assets/audio/loses/  77 Töne (selbst gerechnet)
```

Neu bauen: `tools/build_loses_atlas.py`, `build_loses_things.py`, `build_loses_audio.py`, danach `--import`.

## Was man werfen kann und was nicht

**Ein Ding ist eine Zeile in `ThrowList`.** Fehlt eine Art aus der Welt in der Liste, wird `check_loses -- --nur=liste` rot.

| Gruppe | Dinge | Was passiert |
| --- | --- | --- |
| Zerplatzt | Ei, Tomate, Orange, Banane, Joghurt, Milch, voller Becher | Fleck am Boden, an der Wand (läuft herunter) oder am Auto (fährt mit), Regen wäscht ihn ab |
| Zerbricht | Bierflasche, Limo, Gurkenglas, Tasse, Blumentopf | Scherben, dazu Pfütze, Erde oder Gurken |
| Platzt auf, ein Rest bleibt | volle Bierdose, Kaffeebecher, Farbdose | Schaum, Kaffee oder Lack; Dose, Becher und Eimer rollen leer weiter |
| Bleibt ganz | Stein, Ziegel, leere Dose, Konserve, Apfel, Zwiebel, Brötchen, Tennisball, Fußball, Papierknäuel, Papierflieger | prallt je nach Material und Untergrund ab |
| Groß, beidhändig (E, dann werfen) | Kisten, Kasten, Kartons, Müllsäcke, Stühle, Schilder, Kegel … (`WORLD`, `do: "tragen"`) | Obstkiste streut Früchte, Kasten Flaschen, Sack Papier |
| Nur schieben und umfahren | Tonnen, Roller, Räder, Auslagen (`do: "schieben"`) | siehe `hindernisse.md` |
| Bricht nur durch Fahrzeuge | Laterne, Mülleimer, Briefkasten, Hydrant, Schilder (`do: "brechen"`) | siehe `hindernisse.md` |
| Bricht erst vor einem Fahrzeug | Poller, Bank, Fahrradbügel, Parkautomat, Schaltkasten, Glascontainer, Pflanzkasten (`do: "brechen"`, siehe [anprall.md](anprall.md)) | von Hand nichts |
| Fest | Litfaßsäule, Bäume (`do: "fest"`; junge Bäume fällt nur `anprall`) | nichts |

- **Tasten** wie bisher (`aktionen.md`): E nimmt, linke Maustaste halten und loslassen wirft. Mit einem Papierknäuel in der Hand faltet **R** einen
  Papierflieger; er gleitet, kurvt und nimmt den Wind mit.
- **Klang:** der des Dings, darunter leiser der des Untergrunds (`ThrowList.echo`), auf Wiese gedämpft. Auch getragene Dinge (`PhysProps`) klingen so.
- **Weiches** tut nicht weh, ärgert aber: Wer mit Dreck beworfen wird, schaut, läuft weg oder kommt auf dich zu; beim zweiten Mal reicht es jedem.
  Beamte zählen es als Angriff (`crime`, `assault`). Ein Papierknäuel nehmen die meisten hin.
- **Liegen bleibt** ein geworfenes Ding zehn Minuten, höchstens 40 zugleich (`THROW_LIFETIME`, `THROW_MAX_ITEMS`).
- **Griffe:** Neue Dinge nehmen einen Griff aus `CarryBalance.GRIPS`. Ein neuer Griff: `tools/tune_grips.gd -- --griffe=<name>`, dann ansehen mit
  `tools/shot_loses.gd -- --was=hand --dinge=<art>`.

## Papier und Luft

- Eine Kiste mit Kartons oder Säcke sind die Kartonhaufen des Spiels (`hindernisse.md`); reißen sie auf, fliegt Papier heraus.
- Verteilt fest je Tag und Feld von 9 m, höchstens 170 Bögen (niedrig 70), höchstens 26 fliegen zugleich, ein Zeichenaufruf.
- Es hebt ab, wenn Wind, Bö oder Fahrtsog am Boden stärker sind als sein Gewicht; Bus und Bahn ziehen stärker als ein Auto, ein Läufer schwach.
- Vor einer Wand trägt der Wind es nach oben, dort bleibt es hängen (bis über Kopfhöhe). Bis zu zwölf Bögen hängen schon an Hauswänden, Laternen und
  Schildern, wenn man in eine Straße kommt; an Ladenfronten nicht, dort steht die Verkleidung vor der Wand (`HANG_FRONT`).
- Es bleibt an Wand und Zaun hängen, fährt auf Autos mit, wird im Regen schwer und klebt.
- E hebt ein Blatt auf (genau hinsehen). Geldscheine gehen in die Tasche.
- Die alten Papier-Partikel aus `life` und `finds` ruhen, solange es einen Knoten der Gruppe `loose_papers` gibt.

Vor den Läden steht nach Tag und Ladenart etwas davon (`LOTS`): Eier, Tomaten, Brötchen und Milch in flachen Kisten an der Hauswand, Töpfe,
Farbdosen, Flaschen und Bälle daneben. Fährt der Spieler hindurch, ist die Kiste weg und der Inhalt kullert davon.

## Treten, Haufen, Flyer, Plakate, Geld

- **Treten:** einfach dagegenlaufen. Der Ball fliegt weiter als alles andere, auf Wiese rollt nichts weit, bergab rollt es von selbst. Rollt ein Ball
  zu jemandem, spielt er ihn oft zurück. Reifen drücken Dosen platt.
- **Hunde** (System `alltag`) hören auf `ball_rolls`: Sie laufen so weit die Leine reicht zum Ball, bellen und stupsen ihn an, ängstliche weichen aus.
- **Laubhaufen** unter etwa jedem vierten Baum: jeder Schritt nimmt Blätter mit, ein Auto fegt ihn weg, morgen liegt ein neuer da.
- **Belegte Leute:** Wer Geld sammelt, trägt `feel = "geldregen"` und `keep_live`; jeder Weg hinaus führt über `_let_go`, sonst stünde er für immer.
- **Flyerverteilung:** (nur wer die Haupthand frei hat, nimmt einen) 9:30 bis 20 Uhr am Platz, jeden Tag an einer von vier Stellen, bei Regen nicht. Knapp die Hälfte nimmt einen, davon werfen ihn
  zwei Drittel nach ein paar Metern weg. Erschreckt, umgerannt oder getroffen: Der Stapel fliegt in die Luft.
- **Tauben** fliegen auf, wenn neben ihnen etwas aufschlägt. Ein hingeworfenes Brötchen lockt sie an, bis nur Krümel bleiben.
- **Plakate** des Kleinlebens (an Kästen, Masten, Wänden): E reißt sie ab, Streifen des Bogens und Kleister bleiben (`loses_rest.gdshader`). Die Aushänge neben Ladentüren sind fest.
- **Geldregen:** Auswahlrad (Tab) › Werfen › „Geld werfen“, 50 €. Bis zu sechs Leute bücken sich danach (Haltung aus `alltag`), der Spieler darf mitmachen.

## Ereignisse

Neu geschickt: `throwable_landed {pos, kind, speed, surface, body}`, `thing_kicked {kind, pos, speed}`, `ball_returned {ped, pos}`,
`prop_crashed {kind, pos, vel, speed, body}` (getragenes Ding schlägt nach einem Wurf auf), `sack_torn {pos, vel}`, `paper_taken {kind, value, pos, tag}`,
`poster_torn {pos, count}`, `flyer_taken {pos}`, `flyers_burst {pos}`, `money_rained {pos, amount, people}`,
`ball_rolls {ball, kind, pos, speed}` (höchstens alle 0,35 s je Ball). Von `alltag`: `dog_ball {animal, pos}` (Hund stupst den Ball).
Erweitert: `throwable_shattered` trägt jetzt auch `mess`, `surface`, `node`; `throwable_hit` bei Weichem `mood` (`schaut`, `läuft`, `wütend`, `beamter`);
`thrown` auch `body`.
Gehört: `laden_offen {shop, open, pos, jumped}` (von `hausleben`: Schließt ein Laden, kommt seine Auslage herein, sobald der Spieler wegschaut; was er bewegt hat, bleibt
liegen, Weggeräumtes gilt nicht als genommen), `street_swept {pos, radius}` (Kehrmaschine, Straßenreinigung: räumt Papier und Laub weg), `vehicle_exploded`, `pole_broken`, `weather_changed`.

**Andockstelle ohne Körper:** Gruppe `loose_reach` mit `reach_hint(eye, dir) -> String` und `reach() -> bool`, dann antwortet E darauf (nach allem anderen).

## Prüfen und Ansehen

- `tools/check_loses.gd` (`-- --nur=papier,liste,wurf,rollen,flyer,plakat,haufen,geld,hund,kiste,haengen`), dazu `check_actions`, `check_actions_edge`, `check_carry`, `check_finds`.
- `tools/film_loses.gd` (Papier als Bildfolge), `shot_loses.gd` (Dinge in der Hand, am Boden, Flecken), beide ohne Stadt; `shot_loses_live.gd` im Spiel
  (langsam: mehrere Minuten je Szene). `tools/measure_loses.gd` misst die Kosten je Teil.
- Gemessen (24.12.2026, ohne Bild): 0,17 bis 0,27 ms je Bild im Mittel, höchste Spitze 0,5 ms. `perf_stress.gd` schwankt um rund 1 ms je Lauf, mit
  `loses` lagen die Mittel 0,4 bis 1,2 ms höher.

## Offen

Nur an Standbildern und kurzen Bildfolgen beurteilt: Klang hat niemand gehört, Bildrate nicht gemessen.
