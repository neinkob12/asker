# Hände, Arme und Waffenmodelle in Ego-Sicht (Auftrag 55, Strang hands)

Fiktives Erwachsenen-Spiel: keine echten Waffenmarken, Modelle sind erfunden und aus Grundformen im Code gebaut (nichts wird
geladen). Kein Blut an den Händen (Blut kommt nur über `Gore.blood_on`), keine Kinderfiguren, keine Körperteile.

## Aufbau

| Teil | Datei | Aufgabe |
| --- | --- | --- |
| Hände des Spielers | `scripts/hands.gd` (`Hands`) | Kind der Kamera: zwei Arme, Haltungen, Waffe, Rückstoß, Nachladen, Hiebe, Zittern, Landestoß, Wandschutz |
| Stellwerte | `scripts/hands_balance.gd` (`HandsBalance`) | alle Zahlen und Schalter (siehe unten) |
| Handform | `scripts/hand_mesh.gd` (`HandMesh`) | `skinned(side, tattoo)`: Unterarm, Handfläche, Daumenballen, vier Finger und Daumen als EIN Mesh mit Knochen-Gewichten; `skeleton(side)`: 16 Knochen; dazu Ärmel, Uhr, Armband, Ring, Tattoo (zwischengespeichert) |
| Baukasten | `scripts/weapons/model_kit.gd` (`ModelKit`) | Quader mit Fase, Zylinder, Drehkörper, Rohr mit Querschnitten, Klinge; ein `ArrayMesh` je Teil |
| Waffenmodelle | `scripts/weapons/weapon_models.gd` (`WeaponModels`) | `build(id)` für `pistol`, `revolver`, `shotgun`, `smg`, `bat`, `knife` |
| Shader | `shaders/hand_skin.gdshader`, `hand.gdshader`, `hand_gun.gdshader` | Haut (weiches Licht, warmer Rand, Nägel), Stoff, Waffe (Material je Scheitelfarbe) |
| Griffe | `scripts/hand_grip.gd` (`HandGrip`) | rechnet aus den groben Formen eines Gegenstands, wie sich die Finger darum legen (siehe „Griffe“) |
| Prüfung | `tools/check_hands.gd` | 346 Prüfungen ohne Bild (mit Randfällen, einer Zufallsfolge und den Griffen) |
| Bilder | `tools/shot_hands.gd` | Haltungen als PNG (Lavapipe, siehe unten) |

Die Hände wissen nichts von anderen Systemen: Wer sie benutzt, ruft die Schnittstelle unten auf. `weapon_defs.gd`, `armory.gd` und
`shot.gd` gehören dem Strang `arms`; `Hands` liest nur das Feld `hold` einer Waffe aus `WeaponDefs.get_def(id)`.

## Schnittstelle (`Hands`)

| Aufruf | Wirkung |
| --- | --- |
| `set_weapon(id, hold := "")` | Waffe in die Hand (`""`, `"fists"` oder unbekannt = wegstecken, die Waffe wandert erst aus dem Bild). `hold` aus dem Aufruf, sonst `WeaponDefs.get_def(id)["hold"]`, sonst `HandsBalance.DEFAULT_HOLD`: `"pistol"` einhändig mit Stützhand, `"two_hand"` Langwaffe, `"melee_swing"` Schläger, `"knife"` Messer |
| `set_gun(on)` | alter Aufruf, `true` zieht die Pistole |
| `set_aim(a)` / `set_ads(a)` | Zielen 0..1 (Mündung wandert in die Bildmitte, `ads_y` je Waffe) |
| `fire_kick(distance := 0.05)` | Rückstoß, Schlitten oder Verschluss, Hammer, Mündungsfeuer (`MuzzleFx`, Licht mit `MUZZLE_LIGHT`), Hülse (`SHELLS`) |
| `set_reload(p)` | Nachladen 0..1 (`-1` = aus): Magazinwechsel, Trommel auf, Patronen einlegen, Repetieren |
| `swing(kind := "")` | Hieb mit Schläger oder Messer, gibt die Dauer zurück; Signal `swing_hit(kind)` genau einmal mitten im Hieb, `swing_finished(kind)` am Ende |
| `start_handover(dauer, ware)`, `start_joint(dauer)` | offene Hand mit Ware oder Geld, Joint mit Glut |
| `start_phone(dauer := 0.0)` / `stop_phone()` | Handy auf der offenen Hand (Bildschirm leuchtet); Dauer 0 = bis `stop_phone`; nur ohne Waffe, Waffe ziehen steckt es weg; gibt `true`, wenn es klappt |
| `set_look(d)` | Aussehen: Haut, Ärmel (`jacket`, `hoodie`, `tee`), Uhr, Ring, Armband, Tattoo (Daten, Standard `HandsBalance.LOOK`); darf auch vor dem Einhängen kommen, baut die Arme neu und lässt Waffe, Handy, Joint und Ware in der Hand |
| `set_strain(a)` | Anstrengung oder Angst 0..1 zusätzlich zur Gesundheit (Zittern) |
| `land_kick(a)` | Landestoß (wird auch von selbst erkannt: Elternkörper `is_on_floor`/`velocity`) |
| `update_motion(delta, tempo, bob_phase, block)` | wie vorher; Haltung, Mischung, Anwenden auf die Knoten |
| `visible_cuts(fov, aspect, near)` | Prüfhilfe: offene Armenden im Bild (soll 0 sein) |

`Mode`: `REST, GUARD, BLOCK, HANDOVER, JOINT, GUN, PHONE`. `is_busy()` ist wahr bei Übergabe, Joint und Handy.

Dazu seit Auftrag 56 (Faustkampf, Einzelheiten im Abschnitt „Faustkampf“):

| Aufruf | Wirkung |
| --- | --- |
| `punch(seite, art := "", kraft := 0, tiefe := 0)` | Schlag (`hook`, `upper`, `over`, `body`, `jab`, `heavy`, `throw`; ohne Art links Haken, rechts Überhand); `tiefe` = Abstand des Trefferpunkts vor der Kamera |
| Signal `strike_contact(art, seite, kraft)` | genau im Trefferbild. **Schaden, Ton und Stoß hängen daran, nie an einer eigenen Uhr** |
| `strike_landed(stärke)` / `swing_landed(stärke)` | Antwort auf `strike_contact` / `swing_hit`: es hat getroffen (kurzer Halt, Rückprall, Stoß der Kamera). Ohne die Antwort geht der Schlag durch |
| `shove()`, `set_charge(0..1)`, `set_windup(0..1)`, `block_hit(stärke)`, `lean(richtung, zeit)` | beide Hände stoßen vor; rechte Faust holt aus; Schläger holt aus; Treffer in die Deckung; Kopf legt sich in den Ausweichschritt |
| `cam_rot` (Grad), `cam_pos` (m) | Bewegung der Kamera aus alldem, der Spieler legt sie auf seine Kamera |

## Faustkampf (Auftrag 56)

Rückmeldung des Spielers: Hände zu groß und zu undynamisch, ein Schlag „macht noch keinen Sinn“. Gemessen war das so: In der Deckung
nahm eine Hand 31 % der Bildhöhe ein (nur Knöchel und Finger 23 %), der Schlag hob den Arm, die Faust landete 15 % der Bildhöhe neben
dem Fadenkreuz, und der Schaden kam nach einer eigenen Uhr. Jetzt sind es 20 % (10 %), in Ruhe sind die Hände ganz aus dem Bild, und
der Schlag endet am Fadenkreuz. Bilder: `docs/bilder/haende-kampf/` (`vorher-nachher.jpg`, `schlaege.jpg`, `schwer-schubsen-messer.jpg`, `gelenke-von-oben.jpg`,
`schlaeger.jpg`, `im-spiel.jpg`).

**Größe.** `view` 1,18 statt 1,6 und `lift` 0,03 statt 0,11 (`hand_style.gd`), dazu Haltungen weiter weg vom Auge. Die Orte aller
Haltungen, Waffen und Requisiten (`HandsBalance.PROPS`, `BAT_*`, `KNIFE_*`, `WEAPONS[…].hip.p`) stehen jetzt im **Kamerabild** (m: rechts,
hoch, −Z nach vorn; x = y = 0 ist das Fadenkreuz), eine Änderung von `view` verschiebt sie nicht mehr. Griffe rechnen weiter vom
Gegenstand aus und sind unverändert.

**Schläge als schwingender Arm** (`scripts/hand_fight.gd`, reine Rechnung ohne Knoten; zweite und dritte Runde). Rückmeldung des Spielers:
erst „du schlägst, als ob du deinen Arm nach vorne ausstreckst“, dann „der Arm ist einfach in einem 90-Grad-Winkel, nicht in einem Bogen“.
Gemessen stand der Ellbogen vom Ausholen bis zum Ausschwung bei 69 bis 80°. Jetzt hat jedes Gelenk seine eigene Kurve:

| Angabe je Schlüssel | Bedeutung |
| --- | --- |
| `k` | Knöchel im Kamerabild |
| `a` | **Winkel im Ellbogen** (Grad, 180 = gestreckt): geht im Schwung auf und rollt sich danach zu |
| `e` | wohin der Ellbogen zeigt (macht den Schwenk des Unterarms) |
| `sh` | Schulter, dreht sich mit dem Körper vor; rückt so, dass `a` bei echten Armlängen stimmt |
| `b` | wohin der Handrücken zeigt; die Faust steht gerade in Verlängerung des Unterarms (Schubsen: `h` = Finger) |

Schlüssel sind `wind` (Ausholen), `hit` (Treffer), `past` (Ausschwung) und `back` (Rückweg auf anderer Bahn), Zeiten in `at`, Tempo der Faust am
Umkehrpunkt `v0` und im Treffer `v1`. **`v1` macht die Schlagart.** Gerechnet mit glatten Bögen (`arc`), Gelenke versetzt (`LEAD_BODY`,
`LEAD_ELBOW`): Schulter, Ellbogen, Faust. Vorbild sind Messungen an Boxern (Auszüge aus Studien: Ellbogen im Treffer im Mittel rund 117° beim Haken,
113° bei der Geraden, 100° beim Aufwärtshaken; der Ellbogen ist vor dem Treffer am schnellsten).

| Schlag | Treffer nach | Ellbogen: Ausholen, Treffer, danach | Faust im Treffer |
| --- | --- | --- | --- |
| Haken `hook` | 215 ms | 101°, 116°, 71° | quer, zieht über die Mitte hinaus |
| Aufwärtshaken `upper` | 225 ms | 117°, 98°, 58° | steil nach oben |
| Überhand `over` | 230 ms | 65°, 122°, 101° | schräg herunter |
| Körperhaken `body` | 200 ms | 82°, 106°, 69° | quer, tief |
| Jab `jab` (selten) | 140 ms | 85°, 132°, 139° | nach vorn, nie gestreckt |
| schwer `heavy` | 200 ms nach dem Loslassen | 100°, 128°, 85° | weiter Schwinger, Körper dreht mit |

Der Oberarm ist ein biegsamer Schlauch (`_bend_upper`, `UPPER_RINGS`, `ELBOW_BEND`): Er läuft aus dem Unterarm heraus und biegt dann zur Schulter,
statt als Kante anzusetzen. Mit Waffe bleibt er gerade wie bisher.

Trefferbild: Die Zeit wird genau auf `hit` geklemmt, dann erst kommt `strike_contact`. Traf es, wird die Faust 30 bis 100 ms fast
angehalten (`STOP_CREEP`, nur die Hände, nie die Spielzeit), gibt gegen ihre Schlagrichtung nach und zieht dann weiter durch
(`LANDED_SWING`); ein Fehlschlag schwingt weiter aus. Die Kamera dreht in Schlagrichtung (`cam`, `dip`).

Welcher Schlag kommt, würfelt `next_kind` (Gewichte `MIX`, beim dritten, stärkeren `MIX_STRONG`): links und rechts im Wechsel, nie zweimal
dieselbe Art. Jeder Schlag weicht etwas ab (`VARY`: Neigung, Höhe, Weite, Tempo; `Hands.variation = false` für Messungen). Der Kopf der getroffenen
Person fliegt in Schlagrichtung (`dir`; `Pedestrian._jolt_head`, `LookPose.jolt`).

Das Messer schneidet schräg durch die Mitte und zieht nach links unten durch (vorher ein gerader Stoß). Schläger und Messer folgen denselben Regeln (`SWING_*`): Trefferbild und Schaden (`windup` in `WeaponDefs`) sind
derselbe Moment, vorher lagen sie bis zu 150 ms auseinander.

**Trägheit.** Hände laufen beim Umsehen nach (`LOOK_SWAY`, `SWAY_*`), schwingen im Gang (`WALK_SWING`), pumpen beim Rennen (`RUN_*`), die
Deckung federt (`GUARD_BOUNCE`). Übergänge laufen über Quaternionen und beginnen immer an der gerade gezeigten Lage. `HIT_STOP`, `CAM_FEEL`
und `LOOK_SWAY` schalten Halt, Kamera und Nachlauf ab (wem von Kamerabewegung übel wird: `CAM_FEEL := false`).

**Prüfen und ansehen.** `tools/check_melee_feel.gd` (ohne Stadt: Größen, Treffer am Fadenkreuz, Trefferzeit, Ellbogenwinkel, Richtung und
Krümmung der Bahnen, Rückweg, Sprünge zwischen Bildern, Kamera), `tools/check_melee_game.gd` (im Spiel: Schaden im Trefferbild, Schritt, Rutschen, Reihe, Puffer, Schubsen; mit `-- --bilder=<Ordner>`
Bilder aus dem Spiel), Bildfolgen `tools/shot_fight.gd -- <Ordner> --only=hook,upper --gegner --kreuz --aus-ruhe --look=tee`, von außen mit Gelenkpunkten `--oben` und `--seite`, Zahlen je Bild `tools/probe_punch.gd -- hook`. **Wer eine Bahn ändert,
sieht sich die Bildfolge mit `--gegner` an**: Die Zahlen sagen nicht, ob ein Schlag wie ein Schlag aussieht.

## Tragen (Auftrag 56)

`start_carry(key, node, raw, grips, held, frame)` legt ein Ding in die Hände, `stop_carry()` nimmt es weg (Modus `CARRY`). Mit einem Griff
(`r`) hängt es an der rechten Hand, `held` ist seine Lage im Bild. Mit zwei Griffen (`r`, `l`) folgen beide Hände der Lage, die `frame` je Bild
liefert; die Finger rechnet derselbe Griff-Rechner wie bei den Waffen aus `raw`. `carry_grab` (0 bis 1) führt die Hände beim Zugreifen heran,
`carry_charge` holt aus. Der Schlagring hängt am Grundglied des rechten Mittelfingers (`_set_fist`).

## Neue Bewegung (Auftrag 59, Standard; `-- --anim=alt` zeigt die alte)

Schalter `HandMotion.enabled()`: seit dem Ja des Spielers (23.12.2026) an, `--anim=alt` schaltet auf die alten Bewegungen zurück (zusammen mit denen der Leute).
Rechnung in `scripts/hand_motion.gd` (`HandMotion`), `Hands` fragt sie nur, wenn der Schalter an ist (`hands.motion`, sonst `null`).
Zwei Bausteine statt Sinus und gleichmäßiger Rampen: **Haltungen**, zwischen denen Federn überblenden, und **Stöße** auf Federn (Schritt, Schuss,
Landung, Drehung), die nach dem Gewicht ausschwingen.

- **Waffen** stehen in `HandMotionData.WEAPONS` (`scripts/hand_motion_data.gd`: Nachlauf, Rückstoß, Haltung beim Rennen, Weg aus dem Holster,
  Haltungen beim Nachladen), alle neun. Eine Waffe ohne Eintrag bewegt sich wie vorher. Die Griffe sind dieselben, dazu kamen welche zum Nachladen.
- **Übergänge:** `bump()` merkt sich den Abstand jeder Hand von ihrer neuen Bahn, er klingt in etwa 0,2 s ab. So springt beim Abbrechen nichts.
- **Schritte:** Mit dem neuen Stil ist ein Umlauf von `bob_t` ein Schritt (`STRIDE_WALK`, `STRIDE_SPRINT`), Bild, Hände und Ton haben einen Takt.
- **Nachladen:** Zeiten als Anteile (`MAG_DROP` … `RACK_GO`). Das leere Magazin fällt frei durch die Welt, das neue hängt an der linken Hand.
- **Faustschläge** sind eine Gelenkkette (`scripts/hand_punch.gd`, `HandPunch`), siehe unten „Schläge als Gelenkkette“. Zeiten, Schub und Kamera
  stehen in `HandFight.STRIKES_NEW`; Trefferzeit und Wirkung bleiben, `check_ego` vergleicht sie.
- **Wurf:** noch Eckpunkte in `STRIKES_NEW`. Er meldet `strike_contact`, erst dann lässt `ActionThrow` das Ding los; wird er unterbrochen, bleibt es
  in der Tasche. `throw_now` wirft weiter sofort (Prüfskripte).
- **Kamera:** `HandMotion.comfort` (Pausenmenü „Kamerabewegung“). „Aus“ hält die Kamera ganz still, auch bei Schlägen.
- **Ansehen:** `tools/film_ego.gd` (Szenen u. a. `pistole`, `ziehen`, `laufen`, `schiessen`, `laden`, `wurf`, `faust`), mit `--bogen=von,bis,schritt` als
  Bilderbogen. **Prüfen:** `tools/check_ego.gd`, dazu `check_hands`, `check_melee_feel` und `check_actions` auch mit `-- --anim=alt`.
- **Noch unecht:** Bei weitem Blickwinkel sieht man beim Ausschwung der Haken den Ellbogen als harte Kante. Der Handrücken verdeckt beim Durchladen den Schlitten. Beim Nachladen und Haken ist der Ärmel sehr dick. Die Finger bewegen
  sich beim Griff ans Magazin kaum einzeln. Alles an Filmen aus einem Testraum beurteilt, nicht im Spiel gespielt.

### Nachladen je Waffe (Schritt 2, `scripts/hand_reload.gd`)

- **Revolver:** Trommel ausschwenken, auf den Ausstoßer drücken (Hülsen fallen), Schnelllader ansetzen, Trommel zu. Nach dem Schuss spannt der Hahn.
- **Maschinenpistole:** wie die Pistole mit eigenen Zeiten (`mag`), das Magazin fällt vor dem Griff heraus, dann Verschluss zurück und vor.
- **Schrotflinte:** Patrone für Patrone von unten an die Klappe; die Pumpe reißt zurück, schlägt an, schnellt vor und stößt dabei die Waffe.
- **Töne:** eigene Dateien `…_neu.wav` (`tools/build_crime_audio.py`), die Klicks sitzen auf den Bildern. **Wer Zeiten ändert, ändert beides.**

### Hiebe (`scripts/hand_swing.gd`, `HandSwing`)

Eine Bahn sind Haltungen der Waffe mit Sekunde, Ort, Richtung der Spitze und der Schneide; Ort und Drehung laufen auf glatten Kurven hindurch.
Die Hände eilen voraus, die Spitze schnellt erst kurz vor dem Treffer durch. Treffer, Dauer und Schaden sind unverändert.

- **Treffer:** Schläger, Brechstange und Latte prallen zurück (`bounce`), Messer und Flasche ziehen durch. Ins Leere schwingt alles weit aus.
- **Reihe:** Innerhalb von 0,4 s folgt beim Schläger die Rückhand, beim Messer Rückschnitt und Stich. Nach einem Rückprall wird neu ausgeholt.
- Die freie Linke geht als Gegengewicht mit, die Kamera folgt dem Rumpf.

### Alltag (`scripts/hand_daily.gd`, `HandDaily`)

- **Handy, Joint, Ware, Geld** kommen aus der Tasche und gehen dorthin zurück, sichtbar nur, solange die Hand sie hält. Der Spieler ist beim
  Wegstecken sofort wieder frei.
- **Übergabe:** ab 1,2 s ein ganzer Handel (Ware hin, leere Hand, Geld zurück), kürzer oder mit Geld ein Zugreifen und Einstecken.
- **Zugreifen:** Jede Benutzung (Signal `Player.interact`, außer bei Leuten) löst einen kurzen Griff nach vorn aus. Mit Waffe in einer Hand greift
  die Linke, mit zwei Händen an der Waffe niemand.
- **Tragen und Werfen:** Schweres hängt tiefer, sackt bei jedem Schritt durch und kostet beim Heben und Werfen einen Ruck der Kamera (`effort`).
- **Lenken:** nichts zu tun, Auto und Zweirad fahren in der dritten Person, die Hände sind dort nicht im Bild.
- **Ansehen:** Szenen `revolver`, `mp`, `schrot`, `schlaeger`, `messer`, `eisen`, `latte`, `scherbe`, `alltag`, `ziegel` in `film_ego.gd`;
  in der echten Straße mit Licht und Regen des Spiels `tools/shot_ego_street.gd`.
- **Noch unecht:** Beim Stich mit Messer und Flasche faltet sich der Ärmel am Ellbogen für ein bis zwei Bilder sichtbar. Der Griff nach vorn zielt
  in die Bildmitte, nicht auf die Klinke. Beim Laden des Revolvers verdeckt die Hand den Schnelllader fast ganz.

### Schläge als Gelenkkette (`HandPunch`)

Rückmeldung des Spielers zur ersten Probe: „noch zu starr, der Winkel passt nicht“. Der Grund: Schläge waren Punkte im Bild, zwischen denen die Faust
wanderte, der Arm hing hinterher. Jetzt nennt `KEYS` je Schlag vier **Haltungen** (Ausholen, Treffer, Ausschwung, Rückweg) mit Drehung des Rumpfs,
Knöchel, Ellbogen und Handrücken. Daraus rechnet `_solve` Gelenkwinkel, und nur die laufen dazwischen: Rumpf → Schulter → Oberarm → Ellbogen →
Unterarm → Faust. Die Bögen entstehen von selbst.

- **Reihenfolge:** `LEAD` lässt den Rumpf schon ziehen, während die Faust noch ausholt; `DRIVE` macht jedes Gelenk bis zum Treffer schneller.
- **Gerade** (`jab`, `over`): Die Schulter kommt vor und zur Mitte, der Ellbogen hinter die Faust, die Faust dreht sich zuletzt ein. `over` war eine
  Überhand von oben und ist jetzt eine rechte Gerade: Die Serie hatte sonst fast keinen geraden Schlag.
- **Haken** (`hook`, `body`, `heavy`): Der Arm bleibt rund 90 bis 110° gebeugt, der Ellbogen steigt fast auf Höhe der Faust, der Rumpf macht den Schwung.
- **Aufwärtshaken:** Der Unterarm sinkt fast in die Waagerechte und steht im Treffer senkrecht, Handfläche zu dir.
- **Deckungshand:** geht mit der Gegenschulter zurück, damit die Schlagfaust nicht durch sie fährt (`check_ego`: mindestens 85 mm).
- **Prüfung:** `check_melee_feel` misst im neuen Stil dieselben Dinge mit zwei begründeten Ausnahmen: `over` muss in den Gegner hinein statt herunter,
  und der Ellbogen darf bei Haken ruhiger sein (15 statt 25° Spiel), weil er es in echt auch ist.
- **Vorbild:** nur gemessene Zahlen, keine fremden Bewegungsdaten im Spiel. Handgelenke von Boxern (zenodo.org/records/14965635, CC BY 4.0: Gerade
  rund 0,12 s, Haken 0,19 bis 0,31 s, die Faust dreht vor allem in den letzten 80 ms), Winkel und Tempo beim Haken (pmc.ncbi.nlm.nih.gov/articles/PMC7739747),
  Schulterweg aus den CC0-Bewegungen in `mocap.res`. Eine freie Ganzkörper-Aufnahme von Boxschlägen haben wir nicht gefunden.
- **Ansehen:** `film_ego --nur=faust`, am Gegner `tools/shot_fight.gd … --gegner --anim=neu`.

## Härtung (Gegenprüfung, was ein Aufrufer falsch oder zur falschen Zeit tun kann)

* **Requisiten bleiben nie liegen:** Handy, Joint, Ware und Geld wechseln einander ab (`_clear_props`): Joint nehmen legt das Handy
  weg, Waffe ziehen räumt Joint, Übergabe und Handy ab, ein Schlag steckt das Handy weg. Früher blieb der Joint nach dem Ziehen einer
  Waffe für immer im Bild.
* **Ungültige Zahlen heilen:** `set_aim`, `fire_kick`, `set_reload`, `set_strain`, `land_kick` und `update_motion` prüfen ihre Eingaben auf
  `is_finite`, ein einzelner Schritt ist auf 0,25 s begrenzt, und `_heal` setzt einen vergifteten Zustand (NaN, unendlich) auf die
  Ruhehaltung zurück. Aus einem NaN rechnet jede Glättung wieder ein NaN, die Hände wären nie zurückgekommen.
* **Hiebe hängen nie:** Wird die Waffe mitten im Hieb gewechselt, weggesteckt oder durch `set_look` neu gebaut, meldet `swing_finished`
  das Ende genau einmal (ohne Treffer); `swing(...)` gehört immer zur Waffe in der Hand, das Signal nennt ihre wirkliche Art.
* **Vor dem Einhängen:** `set_weapon` (etwa beim Laden eines Spielstands) merkt sich die Waffe, `_ready` zieht sie; `set_look` vor dem
  Einhängen geht nicht verloren; Aufrufe von Joint, Übergabe, Schuss, Hülse und Schritt vor dem Bauen oder nach dem Aushängen sind
  ohne Fehler. Dieselbe Waffe, die gerade nach unten wandert, wird einfach wieder hochgeholt (nichts wird neu gebaut).
* **Haltung aus den Daten:** Eine unbekannte `hold` wird durch die Standardhaltung der Waffe ersetzt (`HandsBalance.HOLDS`).
* **Waffe nie in der Wand:** Der Strahl reicht so weit wie die Waffe (`reach` in `WEAPONS`, Abstand der Spitze von der Kamera in der
  Hüfthaltung). Näher kommende Wände gelten sofort (`wall_dist`), Weggehen mit Verzögerung (`WALL_OPEN_SPEED`); die Waffe rückt
  so weit zurück, dass ihre Spitze `WALL_MARGIN` vor der Wand bleibt (`_wall_retreat`). Gemessen: Die Schrotflinte ragte bei
  0,25 m Wandabstand 43 cm hinein, jetzt bleibt jede Waffe bei 0,70, 0,45 und 0,25 m vor der Wand. `WALL_GUARD = false` schaltet
  auch dieses längenabhängige Zurückrücken ab.

## Vorschlag „Modell-Hand“ (20.12.2026)

Rückmeldung des Spielers: Hände zu dünn, zu glänzend, Finger und Proportionen ergeben keinen Sinn. Drei Abwandlungen der errechneten
Röhren-Hand (kantig, weich, Blockhand) hat er abgelehnt; sie sind wieder raus. Der Vorschlag jetzt ist ein von Hand modellierter
Low-Poly-Arm (265 Ecken, „Low Poly Arms Rigged“ von DevMops, OpenGameArt, CC0, siehe `assets/LIZENZ.md`), also die Form, die man aus
Low-Poly-Spielen in Ego-Sicht kennt. Der Spieler hat zugestimmt: `modell` ist der Standard, der alte Stand heißt `klassik`.

| Teil | Datei | Aufgabe |
| --- | --- | --- |
| Stil | `scripts/hand_style.gd` (`HandStyle`) | `klassik` und `modell` als Daten; `asset` schaltet auf das Modell um |
| Baustein | `tools/build_hands.py` (braucht `bpy`) | liest `tools/hands_src/arms_low_poly.blend`, schreibt `data/hand_arm.json`: rechter Arm bis zum Ellbogen in Lage und Maß der Hände, Gewichte auf die 16 Knochen von `HandMesh` umgelegt, Umriss des Unterarms für den Ärmel |
| Haut und Skelett | `HandMesh._asset_mesh`, `_asset_skeleton` | linke Hand gespiegelt; jeder Knochen liegt entlang seines Glieds, die Ruhedrehung steht als `fix` am Skelett |
| Haltungen | `Hands._pose_bone` | setzt die Beugung hinter die Ruhedrehung; alle Haltungen, Waffen und Requisiten laufen unverändert weiter |

Was den Stil ausmacht: flach schattierte Flächen (`flat`), ganz matt (`gloss` 0), ein festes Licht von oben links vorn, das die Flächen
auch im Abendlicht trennt (`facet` im Shader `hand_skin`), Hand rund 22 cm lang und Unterarm 33 cm (vorher 20 und 40: zu langer,
dünner Arm), und größer im Bild: `view` streckt die Hände quer und hoch, die Tiefe bleibt. Das wirkt wie ein engerer Blickwinkel nur
für die Hände, `lift` holt sie ins Bild zurück und wandert beim Zielen so, dass die Mündung wieder auf Zielhöhe liegt. Eigene Werte
für die Faust des Daumens (`thumb_fist`). Seit Auftrag 56 ist die Streckung kleiner (1,18), siehe „Faustkampf“.

Bilder in `docs/bilder/haende-stile/`: `vorher.png`, `modell-form.png` (offene Hand und Faust aus der Nähe: Jacke, Hoodie
hochgekrempelt, T-Shirt), `modell-jacke.png`, `modell-hoodie.png`, `modell-tshirt.png` (Ego-Sicht: Deckung, Pistole, Übergabe, Handy,
Schlag, Messer), `modell-weitere-haltungen.png`.

Den alten Stand ansehen: im Spiel `godot --path godot -- --haende=klassik`, als Bild `tools/shot_hands.gd -- <Ordner> --stil=klassik`
(`--look=hoodie|tee`, `--studie` aus der Nähe, `--blick=x,y,z` Standort der Studien-Kamera, `--name=` Zusatz im Dateinamen).

Offen: nur als Standbild über Software-Vulkan gesehen, nicht im laufenden Spiel. Tattoo und Fingernägel fehlen der Modell-Hand.

## Griffe (20.12.2026, nach der Rückmeldung „die Hände halten nichts so, wie man es hält“)

Rückmeldung des Spielers: Handy lag in der Handfläche und ging durch die Finger, Messer nach innen gedreht, Schläger und Langwaffen
ohne Sinn; die Pistole soll eine Hand halten. Die Ursache war die Bauart: Jede Haltung war eine Lage der Hand im Bild plus eine feste
Fingerkrümmung, und der Gegenstand hing irgendwo daran. Jetzt ist es umgekehrt, **vom Gegenstand aus gedacht**:

1. Der Gegenstand hat eine Lage im Bild (Hüfte, Visier, Hieb, Requisit: `WEAPONS`, `BAT_KEYS`, `PROPS`).
2. Ein **Griff** (`HandsBalance.GRIPS`) sagt, wo die Hand am Gegenstand sitzt: Punkt der Hand (`palm`) auf Punkt des Gegenstands (`at`,
   dazu `mark` für einen Marker wie `Support`) und die Richtung der Hand. Die Hand im Bild ist immer Gegenstand × Griff
   (`Hands._hand_in_item`), sie kann also nie neben dem Gegenstand hängen.
3. Die Finger rechnet `HandGrip` aus den **groben Formen** des Gegenstands (Quader und Stäbe, die `ModelKit` beim Bauen als Meta
   `shapes` mitschreibt): Jeder Finger schließt sich, bis ein Glied anliegt (`_close`), oder eine Kuppe sucht ein Ziel (`reach`, etwa
   den Abzug oder den Rand des Handys) und darf dabei nirgends eindringen.
4. Der Arm folgt per IK. Das Handgelenk hat einen Kegel (`WRIST_FLEX` 62°, `WRIST_SIDE` 40°); `wrist_over` sagt, um wie viel Grad eine
   Haltung ihn sprengt, `wrist_want` wohin der Unterarm aus Sicht der Hand zeigen will.

Formen eines Griffs in `GRIPS`:

| Angabe | Bedeutung |
| --- | --- |
| `x`, `z` | Achsen der Hand im Raum des Gegenstands (Pistole, Revolver, Messer, Stützhände) |
| `ix`, `iy` | Achsen des Gegenstands im Raum der Hand (Handy, Ware, Geld, Joint) |
| `axis`, `side`, `psi`, `lean` | Griff um einen Stiel: `axis` den Stiel entlang zum kleinen Finger, `side` vom Stiel zur Handfläche, `psi` dreht die Hand um den Stiel, `lean` kippt die Knöchelreihe gegen den Stiel (ein Pistolengriff liegt schräg in der Hand, der Unterarm kommt dann von unten); `"hand": 0` für die linke |
| `fingers` | je Finger: nichts (schließt sich), `tip` (Ziel der Kuppe im Raum des Gegenstands), `fixed` mit `from` (feste Winkel), `pad`, `dip`, `lo`, `hi` |
| `thumb` | `base` (Stellung des Ballens), `tip` oder `tip_hand` (Ziel), `bend`, `yaw`, `deep` (Ballen liegt hinter dem Gegenstand), `lo`, `hi` |
| `skip` | Namen von Teilen, deren Formen nicht zählen (MP: `Mag`) |
| `wrap` | die Linke umfasst die Rechte: deren Finger zählen als Formen mit (Revolver) |
| `curl` | feste Krümmung ohne Rechnung (Magazin beim Nachladen) |

Was sich daraus für die Haltungen ergibt:

* **Handy:** liegt zwischen den vier Fingern am linken Rand und dem Daumen am rechten, der Bildschirm frei.
* **Pistole:** nur die rechte Hand. **Revolver:** beide, die Linke legt sich um die Finger der Rechten.
* **Messer:** Hammergriff, Klinge nach vorn oben, Daumen vorn auf dem Griff, die Finger schließen von hinten.
* **Schläger:** beide Fäuste übereinander am Griffband, der Schläger steht 30° gegen die Knöchelreihe (ein Säbelgriff in Linie mit dem
  Unterarm sprengt das Handgelenk). Die Lage zwischen zwei Schlüsseln dreht auf dem kürzesten Weg (Quaternion); zwei gemischte
  Richtungen liefen bei der halben Drehung zwischen Ausholen und Treffer durch null, und das Bild kippte.
* **MP, Schrotflinte:** rechte Hand am Pistolengriff, Zeigefinger am Abzug, linke Hand am Vordergriff bzw. unter der Pumpe. Für die
  rechte Schulter gibt es an Langwaffen einen eigenen Punkt (`SHOULDER_LONG`, `ELBOW_POLE_LONG`), sonst knickt das Handgelenk.
* **Ware, Geld:** liegen auf Zeige- und Mittelfinger, der Daumen hält sie von oben. **Joint:** zwischen Zeige- und Mittelfinger.

**Die Waffen mussten zur Hand passen.** Die Modell-Hand ist kräftig (Handfläche 12 cm breit). Mit echten Maßen lag der Abzug 2 bis
3 cm hinter der Stelle, an der der Zeigefinger durch den Bügel greift, und ein gerader Gewehrschaft lässt sich von unten gar nicht
greifen. Darum: Pistole und Revolver im Maßstab 1,3 mit längerem Bügel und dem Abzug weiter vorn, MP 1,25 (Abzug weiter vorn, Magazin
vor dem Bügel), Schrotflinte 1,1 mit **Pistolengriff**, echtem Abzugsbügel und breiterer Pumpe. Wer ein Waffenmodell ändert, lässt
danach `check_hands` laufen: Die Prüfung misst, ob der Zeigefinger noch am Abzug liegt.

**Hand und Gegenstand auseinanderhalten.** Beim Zielen mit der Schrotflinte lag der Schaft dicht vor der Kamera und leuchtete
hautfarben: helles Holz im vollen Licht, während die Haut gedeckelt ist (`HAND_SUN_CAP`). Darum ist das Handlicht ohne Abfall mit der
Entfernung (`omni_attenuation` 0, sonst bekommt alles Nahe ein Vielfaches), Holz im Shader `hand_gun` matt (kein Glanz), und der
Schaft dunkles Nussholz (`WOOD_STOCK`). `tools/shot_hands.gd … --nur-waffe` blendet beide Arme aus und zeigt, was im Bild Gegenstand ist.

**Kosten:** Ein Griff kostet beim ersten Rechnen 25 bis 100 ms. `Hands.warm_grips()` rechnet darum alle 15 beim Bauen der Hände vor
(einmal je Programmlauf rund 0,5 s, Schalter `WARM_GRIPS`), gemerkt in `Hands._grip_cache` je Griff, Seite und Stil. Danach kostet
das Ziehen einer Waffe 1 bis 4 ms und ein Schritt der Hände 0,13 ms (gemessen ohne Bild).

**Hilfslinien** (Vorschlag des Spielers: Skelettlinien wie auf dem Bild des Hand-Pakets). `tools/shot_hands.gd` zeichnet sie über
das Bild, ohne Tiefe, damit man Hand und Gegenstand auseinanderhält:

```bash
# Ego-Bild mit Knochen: Zeigefinger gelb, Mittelfinger grün, Ringfinger türkis, kleiner Finger magenta, Daumen rot, Gelenke weiß,
# Unterarm und Oberarm blau, Ziele der Kuppen als weiße Kreuze
… --script tools/shot_hands.gd -- <Ordner> --only=shotgun_aim --skelett
# Studie aus der Nähe um den Gegenstand herum (Achsen des Gegenstands): g_links, g_rechts, g_oben, g_unten, g_hinten, g_vorn
… --script tools/shot_hands.gd -- <Ordner> --only=smg --blicke=g_links,g_unten --skelett --solo
#   --solo blendet die andere Hand aus, --links nimmt die linke Hand, --umriss zeichnet dazu die Formen des Gegenstands (orange),
#   --nur-waffe blendet beide Arme aus
```

Eine Studie druckt je Griff: wie viele Kuppen anliegen, wie tief die Haut im Gegenstand steckt (und an welchem Knochen), um wie viel
jede Kuppe ihr Ziel verfehlt, die Gelenkwinkel und das Handgelenk über der Grenze.

**Prüfung** (`check_hands`, Abschnitt „Griffe“, 14 Haltungen): Hände am Gegenstand, Kuppen liegen an, Haut steckt höchstens so tief
wie gemessen plus Luft, jede Kuppe trifft ihr Ziel (Zeigefinger am Abzug auf 4 mm), kein Gelenk überdreht, Handgelenke höchstens 10°
über dem Kegel, alle Griffe vorgerechnet, Ziehen unter 25 ms. Dazu die Hiebe: Die Lage springt zwischen zwei Bildern nie.

Bilder in `docs/bilder/haende-griffe/`: `griffe.png` (Ego-Sicht), `griffe-hilfslinien.png` (dieselben Haltungen mit Knochen),
`schlaeger-hieb.png` (sechs Bilder aus dem Hieb).

Offen und ehrlich: Alles ist an Standbildern über Software-Vulkan beurteilt, nichts im laufenden Spiel. Der Daumen liegt an den
dicken Griffen 1 bis 1,5 cm neben seinem Ziel. Die linke Hand am Revolver streckt den Zeigefinger nach vorn unter den Bügel, statt
ihn mit herumzulegen. **Revolver neu gegriffen (22.12.2026, Rückmeldung des Spielers aus dem Spiel):** Der rechte Daumen lag gestreckt wie
ein Brett bis vor die Trommel, und in der Lücke hinter dem Griff sah man die Finger der Linken als Leiter. Jetzt sitzt die Rechte hinter dem
Griff, ihr Daumen ist gebeugt, der Ballen der Linken schließt die linke Seite, und beim Zielen steht die Waffe 7 cm weiter vorn. Gilt in beiden
Stilen (alt und neu). Ansehen: `shot_ego_street.gd -- --nur=revolver`. Am Schläger liegen drei von fünf Kuppen an, die anderen beiden halten 1 cm Abstand. Der Stil `klassik` nutzt
dieselben Griffe, ist aber nicht darauf abgestimmt (`check_hands -- --haende=klassik` lässt den Abschnitt „Griffe“ aus und sagt das).
Im Visier der Schrotflinte sieht man von hinten auf den Schaft; näher heran sprengt das Handgelenk seinen Kegel um 17 bis 26°.


### Zweite Runde (20.12.2026, Rückmeldung zu den Bildern)

- **Übergabe (Ware und Geld):** Seitgriff wie beim Geldreichen. Die Hand steht wie zum Handschlag, die Finger sind eine lockere
  Faust, der Gegenstand liegt flach auf der Daumenseite des Zeigefingers und ragt nach vorn oben zum Gegenüber, der Daumen
  drückt von oben. Vorher lag er auf den gestreckten Fingern und steckte in ihnen. Die Prüfung verlangt hier nur eine
  anliegende Kuppe (den Daumen): Der Zeigefinger stützt mit seiner Seite, das misst `touching` nicht.
- **Deckung:** Fäuste höher und enger, auf Höhe des Gesichts (seit Auftrag 56 `HandFight.GUARD`).
- **Schläger, Treffer:** Der Hieb läuft schräg durchs Bild. Im Treffer zeigt der Schläger nach vorn links, der Kopf liegt vor der
  Bildmitte (vorher zeigte er fast genau von der Kamera weg und war verkürzt kaum zu erkennen). `e` der Schlüssel ist aus der
  Regel „vom Körper zum Griff, senkrecht zum Schläger“ gerechnet, alle Handgelenke bleiben im Kegel.
- **MP:** Schulterstütze eingeklappt an der linken Seite, hinten eine Kappe. Die zwei Drähte nach hinten wirkten im Visier leer;
  ein fester Schaft verdeckte das halbe Bild. Die MP ist dadurch kürzer (0,43 m, Grenze der Prüfung auf 0,4 m gesenkt).
- Bilder: `docs/bilder/haende-griffe/runde-2.png`, `schlaeger-hieb.png`.

## Waffenmodelle (`WeaponModels`)

Vereinbarung: **+Y** ist die Griffachse (Faust), **−Z** vorn (Lauf), +X rechts, Ursprung in der Mitte der rechten Faust.
Marker (`Node3D`, nur Ort): `Muzzle` (Mündung), `Grip` (Griff), `Support` (Stützhand), `EjectPort` (Auswurf).
Bewegliche Teile, gefunden über den Namen, mit Meta `rest`: `Slide` (Schlitten), `Hammer`, `Cylinder` (Trommel), `Pump`
(Vorderschaft), `Bolt` (Verschluss), `Mag` (Magazin). Am Wurzelknoten: Meta `weapon_id`, `tris`, `parts`, `kind`.

| Waffe | Dreiecke | Haltung | Besonderheiten |
| --- | --- | --- | --- |
| `pistol` | 844 | `pistol` | Schlitten mit Rillen, Kimme und Korn, Magazin wechselt beim Nachladen; **eine Hand** |
| `revolver` | 1056 | `pistol` | Trommel (dreht beim Schuss, schwenkt zum Laden aus), Hammer spannt; beide Hände, die Linke umfasst die Rechte |
| `shotgun` | 828 | `two_hand` | Pistolengriff und Schaft aus Holz, Abzugsbügel, breite Pumpe: die Stützhand läuft mit, Patronen einzeln |
| `smg` | 1324 | `two_hand` | Magazin vor dem Abzugsbügel, Drahtschaft, Stützhand am senkrechten Griff |
| `bat` | 432 | `melee_swing` | Hiebbahn über Schlüsselbilder (Ausholen, Hieb, Nachschwung) |
| `knife` | 252 | `knife` | Stich nach vorn, Klinge mit Schneide |

Alle Waffen zusammen unter 5 000 Dreiecke, je Modell ein Aufruf mit Material `hand_gun`.

## Hände

**Neu (Phase D, hands2, 19.12.2026): eine Haut mit Skelett.** Jede Hand ist ein `Skeleton3D` mit 16 Knochen (Handgelenk, je Finger
Grund-, Mittel- und Endglied, Daumen Mittelhand, Grund-, Endglied) und ein einziges `MeshInstance3D` „Hand“ (rund 1 900 bis 2 000 Dreiecke samt
Unterarm, glatte Normalen, Scheitelfarbe für Beugefalten und Nagelmaske). Die Finger sind durchgehende, konische Rohre (Wurzel dick und mit
den Nachbarn verschmolzen, Gelenke leicht verdickt, Spitze abgerundet, Nagel auf dem Rücken); die Gewichte gehen an den Gelenken weich
vom einen Knochen zum nächsten über (`_chain_weights`), darum beugen sie glatt und es gibt keine Löcher. Der Ring sitzt an einem
`BoneAttachment3D` am Grundglied des Ringfingers. Die Haltung kommt nur aus den Knochendrehungen in `_apply` (`set_bone_pose_rotation`).
Daten dazu in `hands_balance.gd`: `JOINT_SCALE` (je Finger ein Faktor auf Grund-, Mittel-, Endgelenk, der kleine Finger rollt sich weiter
ein) und `REST_CASCADE` (offene Finger hängen entspannt leicht gekrümmt, der kleine am meisten). Die Fingerlängen stehen in `hand_mesh.gd`
(`FINGER_LEN`: Mittelfinger am längsten, kleiner Finger am kürzesten). Die Haut bleibt `hand_skin.gdshader` (`HAND_SUN_CAP` unverändert).
Bild: `tools/shot_hands.gd -- <Ordner> --nah --only=...` zeigt die rechte Hand groß.

(Alte Beschreibung der Knotenzahlen unten gilt nicht mehr: es sind etwa 12 Knoten je Arm.)

* Je Arm etwa 22 Knoten (Grenze 40): Unterarm, Ärmel, Oberarm (rund, mit Ellbogenkugel), Handfläche, Daumenballen, vier Finger mit je
  drei Gliedern, Daumen mit drei Gliedern, Uhr oder Armband, Ring. Zusammen etwa 8 400 Dreiecke.
* Finger krümmen je Glied (`PROX_MAX`, `MID_MAX`, `DIST_MAX`), der Daumen legt sich in der Faust quer über die Finger.
* Haut: Shader `hand_skin` (Umhüllungslicht statt hartem Schatten, warmer Rand als Ersatz für Streulicht unter der Haut,
  Nagelmaske über die Scheitelfarbe), Selbstbeleuchtung nachts (`HAND_LIFT`, `CLOTH_LIFT`, `GUN_LIFT`; die Sonne auf der Haut ist auf `HAND_SUN_CAP` gedeckelt, siehe „Weißer Schleier um die Faust“ unten), damit sie im Dunkeln nie
  schwarz sind.
* Der Oberarm zeigt im Kamerabild immer nach unten aus dem Bild (`ELBOW_DIR`), egal wie der Unterarm gedreht ist (Radius am Ellbogen
  `UPPER_START_R`, am Ende `UPPER_END_R`).
* **Nahes Ausblenden** (`NEAR_FADE`, `FADE_NEAR` 0,08 m, `FADE_FAR` 0,18 m): Die Shader `hand` und `hand_skin` lassen alles, was
  näher als `FADE_NEAR` vor der Kamera liegt, weg und dünnen bis `FADE_FAR` per Raster aus; sie zeichnen beide Seiten. So füllt ein
  Ellbogen, der dicht an der Kamera vorbeigeht (Nachschwung des Schlägers), nie das Bild, und die nahe Ebene schneidet keinen Arm auf.
  `visible_cuts` rechnet dann mit `FADE_NEAR` als nahe Ebene.
* Schläger- und Messerhiebe: die Schlüssel `BAT_KEYS`/`KNIFE_KEYS` geben die Lage der Waffe an (`d` Kopf bzw. Spitze, `e` Seite der
  Handfläche), die Hände folgen über ihren Griff; mehr unter „Griffe“.
* **Fund:** `Node3D.basis = …` überschreibt den Maßstab. Der frühere `ARM_SCALE` von 1,32 hat darum nie gewirkt; alle Haltungen sind
  für 1,0 abgestimmt, `ARM_SCALE` steht jetzt auf 1,0 und wird beim Setzen der Basis mit eingerechnet.
* Stützhand der Langwaffen: Griff am Marker `Support` (`"mark": "Support"` im Griff), sie folgt der Pumpe; mehr unter „Griffe“.
* Kleine Bewegungen: Atmen (`BREATHE_*`), Schwanken beim Gehen (`bob`), Zittern bei niedriger Gesundheit (liest `GameState.health`
  über `/root/GameState`, fehlt es, ist es 0) oder `set_strain`, Landestoß, Zurückweichen vor Wänden (ein Strahl, `WALL_MASK`, Länge nach der Waffe),
  Finger bewegen sich leise von selbst.

## Schalter und Stellwerte (`hands_balance.gd`)

`SHOW_WATCH`, `SHOW_RING`, `SHOW_BRACELET`, `SHOW_TATTOO`, `SHOW_PHONE`, `SHELLS`, `MUZZLE_LIGHT`, `WALL_GUARD`, `TREMOR`,
`SUPPORT_TRACKING`, `NEAR_FADE`, `LANDING`: `false` schaltet die Neuerung ab, der Rest läuft weiter. Dazu `LOOK` (Aussehen), Fingerwinkel,
Zittern (`TREMOR_AMP`, `TREMOR_ROT`, `TREMOR_RATE`, Schwelle der Gesundheit), Landestoß (`LAND_*`), Wandschutz (`WALL_*`), Handy
(`PHONE_*`), die Tabelle `WEAPONS` (Maßstab, Lage in der Faust, Gierwinkel in der Hüfte, Rückstoß, Schlittenweg, Auswurf,
Zielhöhe, Nachladeart, Stützhand; das Mündungsfeuer steht in `MuzzleFx.DATA`) und die Hieb-Schlüssel `BAT_KEYS`, `KNIFE_KEYS` mit `SWING_TIMES` und
`SWING_HIT_AT`.

Würfe (Hülsenflug) kommen aus einem eigenen `RandomNumberGenerator` mit festem Seed, nie aus dem Spielzufall.

## Kosten

`update_motion` braucht je Aufruf etwa 20 µs ohne Waffe und 55 bis 85 µs mit Waffe (Messung im Hintergrundlauf, 2000 Aufrufe), die Hände
zusammen etwa 8 400 Dreiecke und 46 Knoten, die Waffe ein Mesh je Teil. Hülsen (16, sie fliegen in der Welt und melden `shell_landed`) und Mündungsfeuer sind gedeckelte Pools.

## Prüfen und Bilder

```bash
export XDG_DATA_HOME=/tmp/godot-xdg-hands
godot --headless --path godot --script tools/check_hands.gd          # 346 Prüfungen, 0 Fehler, ohne Bild
godot --headless --path godot --script tools/load_all.gd -d           # keine Warnungen
# Bilder (Software-Vulkan): eine Haltung oder mehrere mit Komma
export VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json
xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan --resolution 960x540 \
  --script tools/shot_hands.gd -- /tmp/hands_img --only=gun,bat_hit,phone
```

Haltungen im Bildskript: `rest, guard, block, punch, punchl, handover, cash, joint, phone, gun, gun_aim, gun_fire, gun_draw,
gun_reload, gun_reload2, revolver, revolver_aim, shotgun, shotgun_aim, smg, smg_aim, bat, bat_wind, bat_mid0, bat_mid1, bat_mid15,
bat_hit, bat_mid2, bat_swing, bat_follow, bat_back, knife, knife_stab, sleeves_up`. Hilfslinien und Blicke um den Gegenstand: siehe „Griffe“.
Die Prüfung deckt ab: Modelle (Marker, bewegliche Teile, Dreiecksbudget, Umlaufrichtung), Haltungen ohne ungültige Zahlen und ohne
offenes Armende, Zielen (Mündung bei x = 0), Stützhand an der Pumpe, Hiebe, Hülsen (gedeckelt auf 16), Mündungsfeuer, Wandschutz,
Zittern, Landestoß, Handy, Look-Wechsel und 36 Waffenwechsel ohne wachsende Knoten- oder Objektzahl.

## Echte Hände (Auftrag 66, Stil `echt`, Standard seit dem Ja des Spielers)

Zweiter Anlauf, nachdem dem Spieler keiner der ersten Vorschläge gefiel (*„sehen irgendwie nicht aus wie Hände“*). Seit dem 24.12.2026 Standard, der alte Stand kommt mit `-- --haende=modell`. Bild `bilder/haende-echt.jpg`.

- **Warum die alten Hände falsch wirkten:** Alle hingen am ersten Skelett: Mittelhand 96 mm breit, vier fast gleich lange Finger. Der Stil `echt` hat eigene Gelenke in echten Maßen (Hand rund 20 cm lang, Finger verschieden lang) und nimmt die Form eines von Hand
  geformten Körpers (Blender Studio, „Human Base Meshes“, CC0): Hand und Unterarm bis zum Ellbogen in einem Stück, 31.478 Dreiecke je Arm.
- **Haut:** Farbe, Relief und Rauheit als Texturen (`assets/hands/haut_*.webp`), gerechnet, ohne Fotos: Falten an den Gelenken, Handlinien, Adern, Poren, Nägel. Shader `hand_echt.gdshader`: Rot läuft weiter in den Schatten als Blau, `direct_cap` und nahes Ausblenden wie bisher.
  Der Hautton des Looks (`look["skin"]`) färbt die Textur (Bezug `HandsBalance.REAL_SKIN`).
- **Jacke und Uhr:** `hand_stoff.gdshader` rechnet Gewebe und Strickbündchen; das Muster wird weich, bevor es flimmert. Uhr mit Zifferblatt und Zeigern (`HandMesh._real_watch`).
- **Bauen:** `tools/build_hands_real.py` (rund 45 s, Quelle `tools/hands_src/hand_real.npz`), dann `--import`.
- **Dicke** (Rückmeldung „einen Ticken dicker“): Faktoren in `tools/hands_real/export.py` (Finger 1,13, Daumen 1,10, Handteller 1,06 breit und 1,10 tief, Gelenk 1,09).
- **Größe der Waffen:** `HandsBalance.REAL_WEAPONS`. Pistole und Revolver waren für eine echte Hand rund ein Zehntel zu groß gezeichnet; gemessen wird in echten Maßen.
- **Griffe an Waffen** kommen aus einer Rechnung, nicht aus Probieren: `tools/export_grips.gd` schreibt Hand und Waffe heraus, `tools/fit_grips.py` (JAX) sucht Lage und 23 Gelenkwinkel zugleich, sodass Handfläche und Fingerkuppen
  anliegen, der Sattel zwischen Daumen und Zeigefinger hinter dem Griff sitzt, der Zeigefinger am Abzug liegt und nichts in der **sichtbaren** Waffe steckt. Das Ergebnis steht als `"pose"` in `REAL_GRIPS`, Alltagsgriffe weiter über
  `tools/tune_grips.gd`. **Abstand immer zur äußeren Oberfläche messen:** Waffen bestehen aus ineinandergesteckten Teilen; gegen die Innenflächen gemessen sahen 20 mm wie 5 mm aus.
- **Gerader Arm** (Rückmeldung: „jeder hält die gerade“): `Hands._straight_arm` legt den Unterarm bei Schusswaffen in die Verlängerung der Hand (`ARM_IN_LINE`, `ELBOW_SINK`), solange die Waffe nach vorn zeigt; beim Nachladen blendet es aus.
- **Ansehen:** `tools/lab_grips.gd -- --skelett --weit=1.6 --blicke=ich,rechts,oben` malt Fingerknochen, Schulter, Ellbogen, Handgelenk (blau) und die Richtung des Laufs (schwarz). **Nach jeder Änderung beides:** Bild ansehen und
  `check_hands -- --haende=echt` laufen lassen. Die Prüfung misst mit `tools/skin_probe.gd` gegen die sichtbare Waffe (höchstens 5 mm, so viel gibt Haut nach) und ob sich die Daumen beider Hände schneiden. Die frühere Ausnahme von 21 mm ist weg.

## Schläge aus Aufnahmen (Auftrag 67, `HandBox`, wartet auf das Ja des Spielers)

Ansehen: Pausenmenü „Neue Schläge“ (wirkt sofort, wird in `user://schlaege.cfg` gemerkt) oder `-- --haende=echt --schlag=neu`. Standard bleibt die Gelenkkette (`HandPunch`). Bild alt/neu: `bilder/schlaege-alt-neu.jpg`.

**Was vorher schlecht war** (Bildfolgen alt): Der Unterarm wuchs im Schlag dick und starr ins Bild und endete unten offen; der Oberarm sah aus wie ein zweites, angesetztes Rohr. Die Faust war im Haken halb offen und das Handgelenk geknickt. Die Gegenhand stand still, tief und
mit gleicher Haltung. Alle Schläge kamen aus denselben sechs Haltungen, der Kopf ging kaum mit. Falten im Ärmel waren gleichmäßige Wülste.

- **Quelle:** Boxen aus der CMU-Datenbank (Aufnahmen 14_01 bis 14_03, 17_10), Nennung in `credits.gd` und `assets/LIZENZ.md`. `tools/build_punches.py` schneidet daraus 23 Schläge (Jab 4, Gerade 5, Haken 6, Aufwärtshaken 3, Körper 2, schwer 3; Liste `CLIPS`) und eine Deckungsschleife,
  gesehen vom Kopf des Boxers, nach `data/schlaege.bin`. Rohdaten liegen nicht im Repo.
- **Was das Spiel ändert:** Echte Fäuste stehen am Kinn und wären nicht zu sehen; sie rücken von `CHIN` nach `HOME`. Zum Treffer zieht das Ziel den Arm ans Fadenkreuz (`AIM_FROM`). Das Handgelenk wird begradigt (`WRIST`, `BEND_MAX`), die Gegenhand gedämpft (`OFF_*`) und nie durchfahren (`APART`).
  Übergänge klingen samt Tempo ab, darum fließt eine Serie. Links ist gespiegelt.
- **Faust:** `HandBox.FIST_REAL`, gerechnete Gelenkwinkel nur für den Stil `echt`: Kuppen in der Handfläche, Daumen über Zeige- und Mittelfinger.
- **Treffer:** Tiefe der Faust aus der gezeichneten Haut (`Player._skin`, `BodyHit`); danach bremst sie (`BRAKE`). Kopf oder Rumpf (`Pedestrian.touch_part`): Der Kopf fliegt, beim Körpertreffer nickt er nach vorn. Ins Leere kippt der Blick kurz nach und der nächste Schlag kommt `PUNCH_WHIFF` später.
- **Ziel im Bild:** Die Kamera dreht im Schlag rund 10° mit; `_aim` rechnet das heraus, sonst landet die Faust neben dem Kopf.
- **Block** (`_block`): dieselbe Deckung, hoch und eng vor dem Gesicht (`BLOCK_AT`, `BLOCK_FORE`). Ein abgefangener Schlag drückt die Unterarme federnd zu dir (`block_hit`, `BLOCK_GIVE`).
- **Hiebe** (`HandTool`, `tools/build_swings.py` → `data/hiebe.bin`): Vorhand des Schlägers aus einem Baseballschlag (CMU 124_07), Latte und Eisen aus Holzhacken (80_71). Zeiten, Trefferpunkt und Ruhehaltung bleiben die von `HandSwing`.
  Den Nachschwung nehmen nur Latte und Eisen (`THROUGH`), beim Schläger wanderte er hinter den Kopf.
- **Schläge der Leute** aus denselben Aufnahmen: `docs/schlaegerei.md`.
- **Weiter gesetzt, nicht aufgenommen:** Schubsen (in der CMU-Datenbank gibt es keinen schnellen Schubs), Rückhand des Schlägers, Flasche (die Aufnahme sah im Bild schlechter aus als die alte Bahn).
- **Prüfen:** `check_ego`, `check_melee_feel`, `check_melee_game`, `check_hands`, je mit `-- --haende=echt --schlag=neu`; Grenzen, die nur für gesetzte Haltungen galten, sind dort für `HandBox` eigene. Bilder: `tools/shot_punch.gd -- --out=x.png --nur=jab:1,hook --haende=echt` (`--nur=block` zeigt die Deckung mit zwei Treffern, `--serie=`, `--film=<Ordner>`, `--alt`, `--look=tee`).

### Ärmel aus einem Stück (`HandSleeve`, Stil `echt`, immer an)

Statt Unterarm, Kugel und Oberarm ein Schlauch vom Bündchen über den Ellbogen bis hinter die Schulter: 24 Knoten je Bild an den Shader (`hand_schlauch.gdshaderinc`), Falten in der Armbeuge folgen der Beugung. Stoff `hand_aermel.gdshader`, nackter Oberarm mit kurzem Ärmel `hand_oberarm.gdshader`.
Der Oberarm darf im Schlag bis 0,5 m lang werden (`UPPER`), weil eine echte Länge dick ins Bild ragt; die Schulter ist nie zu sehen.

## Erste Vorschläge für neue Arme (Auftrag 66, dem Spieler gefiel keiner)

Nicht eingebaut, Standard ist `echt`. Ansehen im Spiel mit `-- --haende=glatt|natur|kante`, als Bild mit `shot_hands.gd -- --stil=…`; Vergleich: `bilder/arme-vorschlaege-tag.jpg` und `-nacht.jpg`.

| Stil | Was es ist | Dreiecke je Hand |
| --- | --- | --- |
| `glatt` | heutige Hand, verfeinert und geglättet, mit Nägeln (am Daumen fehlt er) | 3088 |
| `natur` | Hand und Unterarm aus dem Grundkörper von MakeHuman (CC0), Gelenk für Gelenk auf die heutigen Gelenke gelegt | 3892 |
| `kante` | dieselbe Form auf wenige Flächen vereinfacht | 1306 |

Alle drei haben Ärmel mit Falten und Bündchen, kein rotes Armband und einen Daumen, der über der Faust liegt (`thumb_fist`, siebter Wert = Rollen). Griffe und Namen bleiben gleich, der Griffrechner nimmt die Dicke der Glieder aus der Datei (`radii`).
Gebaut mit `tools/build_hands_fine.py` (für `natur` und `kante` mit `--mh=<Ordner>` der MakeHuman-Dateien, die noch nicht im Repo liegen).
**Vor dem Einbau noch zu tun:** Griffe je Waffe im gewählten Stil prüfen (der Abschnitt in `check_hands` misst nur `modell`), bei `natur` 4 und bei `kante` 2 falsch herum liegende Dreiecke beheben, `natur` unter die Grenze der Prüfung bringen,
Oberarm und Ellbogen anpassen, Uhrband (am Bündchen schaut Haut durch).

## Rauchen (Auftrag 66)

Joint (Auswahlrad, J am Boden) und Kippe (U) laufen über `HandSmoke` (`scripts/hand_smoke.gd`), gestartet mit `Hands.start_smoke("stand" | "down", haze)`. Freie Aufnahmen aus der Ego-Sicht
gab es nicht, die Bewegung ist deshalb selbst gebaut.

- **Ablauf im Stehen (7,35 s):** Joint aus der Tasche, zum Mund, linke Hand mit Feuerzeug, zwei Funken, Flamme an der Spitze, drei Züge (Glut lodert auf, danach Ausatmen), Asche abstreifen, wegschnippen.
  Am Boden (3,4 s): anzünden, ein Zug, weg. Zeiten in `PLANS`, Bahnen aus wenigen Haltungen in `_build_tracks`.
- **Vom Gegenstand aus gedacht:** Die Bahnen geben an, wo Mundstück und Flamme im Bild sind; Hände folgen aus den Griffen `joint` und `lighter` (`_pose_of` rechnet die Streckung des Handbilds mit).
- **Wirkung:** Wer heilen will, hört auf `dragged(Zug, von)`. Das Rad verteilt `JOINT_HEAL` so auf die Züge; am Boden heilt weiter `revive_with_joint` sofort, die Kippe nie.
- **Abbruch:** `is_busy()` ist beim Rauchen falsch, also geht alles andere vor: Waffe, Schlag, Deckung, Tragen, Klettern, Auto und Treffer rufen `stop_smoke()`. Ein brennender Joint fällt dann zu Boden.
- **Bild und Ton** in `SmokeFx`: Flamme, Schein, Funken, Asche, höchstens sechs Kippen am Boden (glimmen 5 s, weg nach 25 s). Rauch kommt aus `GunFx.puff`. Klänge aus `tools/build_smoke_audio.py`.
- **Rausch im Bild** (`SmokeHaze`): leicht satter, wärmer, dunklere Ränder, kaum merkliches Atmen, klingt in 22 s ab. Pausenmenü „Rausch im Bild“ schaltet ihn aus.
- Haut dünnt beim Rauchen erst dichter vor der Kamera aus (`Hands.show_close`), sonst wären die Finger am Mund durchsichtig.
- Ansehen: `film_ego.gd -- --nur=rauchen` und `rauchen_boden`. Prüfen: `check_ego` (Mund, Flamme, Finger, Sprünge, Abbruch) und `check_smoke` (Heilung, Treffer, Boden im Spiel).

## Offen

* Händewechsel (Waffe oder Ware in die andere Hand legen) fehlt, die Arme sind nicht spiegelbildlich (Uhr links, Ring und Armband
  rechts, Halter der Waffe rechts).
* Die Pistole hält nur die rechte Hand; die Linke kommt zum Nachladen (Griff `mag_l`, eine feste Fingerhaltung).
* Die Hände zeigen keine Haltung für Auto, Rad oder Bahn; wer fährt, entscheidet selbst, ob die Hände sichtbar bleiben (`Hands` ist ein normaler `Node3D`).

## Weißer Schleier um die Faust (Auftrag 55, fixes)

Ursache (gerechnet, nicht gesehen): In der Mittagssonne (Sonne 1,5, Umgebungslicht 0,85) kam die hellste Haut mit Sonne, Umgebungslicht,
`HAND_LIFT` und Randglühen auf 1,4 bis 1,9 (Farbwert je Kanal), die Glühschwelle der Umgebung (`glow_hdr_threshold`, am Tag 1,1) liegt
darunter. Beim Schlag dreht die Faust nach vorn in die Sonne, die Haut überschreitet die Schwelle und das Glühen (Bloom) legt einen hellen
Schleier um die Faust. Behoben mit `HAND_SUN_CAP` (0,25): Das direkte Licht **einer einzelnen Lichtquelle** auf der Haut wird auf diesen Wert im hellsten
Farbkanal begrenzt (`direct_cap` in `shaders/hand_skin.gdshader`, der Farbton bleibt); schwächere Lichter (Laternen, Mond, Taschenlampe)
bleiben unberührt, damit die Hände nachts nicht dunkler werden als zuvor. Die hellste Haut liegt danach bei 1,08 (Sonne und das Handlicht von `hands.gd` zusammen, Handlicht 1,3; ohne Grenze wären es 2,68)
(`tools/check_fixes.gd`, Rechnung des Shaders für Mittagssonne und eine fast zur Sonne gedrehte Fläche). Kleiner = flacher in der Sonne,
größer = näher am alten Zustand (ab 1,5 keine Wirkung mehr). Nicht
gesehen: Der Software-Renderer zeigt kein Glühen, ob der Schleier verschwunden ist, prüft erst ein Blick im Spiel bei Sonne.

## Hände 3 (zweite Welle, Strang hands3)

- Haltungen auf Bildern geprüft (Deckung/Faust, Joint, Schläger, Handy, Übergabe, Hieb): Faust mit quer liegendem Daumen, Daumen und Finger ohne
  Abknicken, Handy und Schläger sitzen im Griff. Ruhehaltung liegt im Spielblickwinkel unten am Bildrand (nur die Knöchel sichtbar, so gewollt).
  An den Werten (`hands_balance.gd`) war deshalb nichts zu ändern; `HAND_SUN_CAP` unverändert.
- Neue Prüfung in `tools/check_hands.gd`: Fingerglieder (Mittel- und Endglied) benachbarter Finger als Kapseln, in sechs Handformen
  (offen, Ruhe, Faust, Joint, Handy, Greifen); schlechtester Abstand muss ≥ −1,5 mm bleiben (aktuell +10,9 mm, Faust).
- Offen: Dreiecke je Hand weiter ≈2000 (Ziel 1600 nicht erreicht, nicht auf Kosten der Form); Nahbilder von Lenkrad, Durchsuchen,
  Schubsen/Werfen und der linken Hand nicht gesehen (`shot_hands.gd` kennt diese Haltungen nicht). Leerlauf-Zucken der Finger gibt es
  schon (`IDLE_FINGER_MOTION`).
