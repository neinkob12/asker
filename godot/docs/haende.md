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
| Prüfung | `tools/check_hands.gd` | 220 Prüfungen ohne Bild (mit Randfällen und einer Zufallsfolge) |
| Bilder | `tools/shot_hands.gd` | Haltungen als PNG (Lavapipe, siehe unten) |

Die Hände wissen nichts von anderen Systemen: Wer sie benutzt, ruft die Schnittstelle unten auf. `weapon_defs.gd`, `armory.gd` und
`shot.gd` gehören dem Strang `arms`; `Hands` liest nur das Feld `hold` einer Waffe aus `WeaponDefs.get_def(id)`.

## Schnittstelle (`Hands`)

| Aufruf | Wirkung |
| --- | --- |
| `set_weapon(id, hold := "")` | Waffe in die Hand (`""`, `"fists"` oder unbekannt = wegstecken, die Waffe wandert erst aus dem Bild). `hold` aus dem Aufruf, sonst `WeaponDefs.get_def(id)["hold"]`, sonst `HandsBalance.DEFAULT_HOLD`: `"pistol"` einhändig mit Stützhand, `"two_hand"` Langwaffe, `"melee_swing"` Schläger, `"knife"` Messer |
| `set_gun(on)` | alter Aufruf, `true` zieht die Pistole |
| `set_aim(a)` / `set_ads(a)` | Zielen 0..1 (Mündung wandert in die Bildmitte, `ads_y` je Waffe) |
| `fire_kick(distance := 0.05)` | Rückstoß, Schlitten oder Verschluss, Hammer, Mündungsfeuer (Billboard und Licht, `MUZZLE_LIGHT`), Hülse (`SHELLS`) |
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

## Drei Stil-Vorschläge zur Auswahl (20.12.2026)

Rückmeldung des Spielers: Hände zu dünn, zu glänzend, Finger und Proportionen ergeben keinen Sinn. Der Stand davor heißt jetzt
`klassik` und bleibt Standard, bis gewählt ist. Die Vorschläge sind reine Daten in `scripts/hand_style.gd` (`HandStyle.STYLES`):

| Stil | Idee | Bild |
| --- | --- | --- |
| `kantig` (A) | wenige Flächen, flach schattiert, kurze dicke Finger mit sechs Kanten, stumpfe Kuppen | `docs/bilder/haende-stile/a-kantig.png` |
| `weich` (B) | runde, dicke Finger, breite Hand, Licht in zwei Stufen wie im Comic | `b-weich.png` |
| `block` (C) | Zeigefinger und Daumen einzeln, die anderen drei Finger ein Block | `c-block.png` |

Allen gemeinsam: ganz matt (`gloss` 0: kein Glanzlicht, kein heller Rand), dickerer Unterarm und Ärmel (`arm`), breitere und dickere
Hand (`palm_w`, `palm_t`, `thick`), und größer im Bild: `view` streckt die Hände quer und hoch, die Tiefe bleibt. Das wirkt wie ein
engerer Blickwinkel nur für die Hände (in Ego-Spielen üblich), `lift` holt sie wieder ins Bild. Vergleich der Form:
`form-offene-hand.png` und `form-faust.png` (oben links vorher, oben rechts A, unten links B, unten rechts C), vorher: `vorher.png`.

Ansehen: im Spiel `godot --path godot -- --haende=kantig|weich|block`, als Bild
`tools/shot_hands.gd -- <Ordner> --stil=<stil>` (mit `--studie` die rechte Hand aus der Nähe von schräg vorn).

Offen, bis gewählt ist: Die Haltungen sind für `klassik` abgestimmt. In den neuen Stilen liegt die Mündung beim Zielen zu hoch
(`check_hands -- --haende=<stil>`: 3 Fehler bei Schrotflinte, Maschinenpistole, Schläger), die Finger greifen Waffe und Handy nicht
sauber, die Faust ist noch grob, und der Ärmel füllt beim Schlag viel Bild. Das wird für den gewählten Stil nachgezogen; die anderen
beiden und `klassik` fliegen dann raus.

## Waffenmodelle (`WeaponModels`)

Vereinbarung: **+Y** ist die Griffachse (Faust), **−Z** vorn (Lauf), +X rechts, Ursprung in der Mitte der rechten Faust.
Marker (`Node3D`, nur Ort): `Muzzle` (Mündung), `Grip` (Griff), `Support` (Stützhand), `EjectPort` (Auswurf).
Bewegliche Teile, gefunden über den Namen, mit Meta `rest`: `Slide` (Schlitten), `Hammer`, `Cylinder` (Trommel), `Pump`
(Vorderschaft), `Bolt` (Verschluss), `Mag` (Magazin). Am Wurzelknoten: Meta `weapon_id`, `tris`, `parts`, `kind`.

| Waffe | Dreiecke | Haltung | Besonderheiten |
| --- | --- | --- | --- |
| `pistol` | 844 | `pistol` | Schlitten mit Rillen, Kimme und Korn, Magazin wechselt beim Nachladen |
| `revolver` | 1012 | `pistol` | Trommel (dreht beim Schuss, schwenkt zum Laden aus), Hammer spannt |
| `shotgun` | 768 | `two_hand` | Holzschaft, Pumpe: die Stützhand läuft mit, Patronen einzeln |
| `smg` | 1324 | `two_hand` | Magazin, Drahtschaft, Stützhand am senkrechten Griff |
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
* Schläger- und Messerhiebe: die Schlüssel `BAT_KEYS`/`KNIFE_KEYS` geben mit `f` an, wohin der Unterarm zeigt; der Ellbogen liegt im Arm
  immer senkrecht zur Waffenachse, darum muss `f` nicht parallel zu `d` sein (sonst springt der Ellbogen nach oben ins Bild).
* **Fund:** `Node3D.basis = …` überschreibt den Maßstab. Der frühere `ARM_SCALE` von 1,32 hat darum nie gewirkt; alle Haltungen sind
  für 1,0 abgestimmt, `ARM_SCALE` steht jetzt auf 1,0 und wird beim Setzen der Basis mit eingerechnet.
* Stützhand der Langwaffen: Faustmitte am Marker `Support` (`SUPPORT_RIG`: `rod` Vorderschaft von unten links, `vertical` senkrechter
  Griff, `handle` Schläger), sie folgt der Pumpe und dem Magazin. Pistolen und Revolver nutzen die feste Haltung `SUPPORT_LEGACY`.
* Kleine Bewegungen: Atmen (`BREATHE_*`), Schwanken beim Gehen (`bob`), Zittern bei niedriger Gesundheit (liest `GameState.health`
  über `/root/GameState`, fehlt es, ist es 0) oder `set_strain`, Landestoß, Zurückweichen vor Wänden (ein Strahl, `WALL_MASK`, Länge nach der Waffe),
  Finger bewegen sich leise von selbst.

## Schalter und Stellwerte (`hands_balance.gd`)

`SHOW_WATCH`, `SHOW_RING`, `SHOW_BRACELET`, `SHOW_TATTOO`, `SHOW_PHONE`, `SHELLS`, `MUZZLE_LIGHT`, `WALL_GUARD`, `TREMOR`,
`SUPPORT_TRACKING`, `NEAR_FADE`, `LANDING`: `false` schaltet die Neuerung ab, der Rest läuft weiter. Dazu `LOOK` (Aussehen), Fingerwinkel,
Zittern (`TREMOR_AMP`, `TREMOR_ROT`, `TREMOR_RATE`, Schwelle der Gesundheit), Landestoß (`LAND_*`), Wandschutz (`WALL_*`), Handy
(`PHONE_*`), die Tabelle `WEAPONS` (Maßstab, Lage in der Faust, Gierwinkel in der Hüfte, Rückstoß, Schlittenweg, Auswurf,
Mündungsfeuer, Zielhöhe, Nachladeart, Stützhand), `FLASH_SCALE` (Größe des Feuers) und die Hieb-Schlüssel `BAT_KEYS`, `KNIFE_KEYS` mit `SWING_TIMES` und
`SWING_HIT_AT`.

Würfe (Hülsenflug) kommen aus einem eigenen `RandomNumberGenerator` mit festem Seed, nie aus dem Spielzufall.

## Kosten

`update_motion` braucht je Aufruf etwa 20 µs ohne Waffe und 55 bis 85 µs mit Waffe (Messung im Hintergrundlauf, 2000 Aufrufe), die Hände
zusammen etwa 8 400 Dreiecke und 46 Knoten, die Waffe ein Mesh je Teil. Hülsen (8) und Mündungsfeuer sind gedeckelte Pools.

## Prüfen und Bilder

```bash
export XDG_DATA_HOME=/tmp/godot-xdg-hands
godot --headless --path godot --script tools/check_hands.gd          # 211 Prüfungen, 0 Fehler, ohne Bild
godot --headless --path godot --script tools/load_all.gd -d           # keine Warnungen
# Bilder (Software-Vulkan): eine Haltung oder mehrere mit Komma
export VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json
xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan --resolution 960x540 \
  --script tools/shot_hands.gd -- /tmp/hands_img --only=gun,bat_hit,phone
```

Haltungen im Bildskript: `rest, guard, block, punch, punchl, handover, cash, joint, phone, gun, gun_aim, gun_fire, gun_draw,
gun_reload, gun_reload2, revolver, revolver_aim, shotgun, shotgun_aim, smg, smg_aim, bat, bat_wind, bat_hit, bat_follow, knife,
knife_stab, sleeves_up`.
Die Prüfung deckt ab: Modelle (Marker, bewegliche Teile, Dreiecksbudget, Umlaufrichtung), Haltungen ohne ungültige Zahlen und ohne
offenes Armende, Zielen (Mündung bei x = 0), Stützhand an der Pumpe, Hiebe, Hülsen (gedeckelt auf 8), Mündungsfeuer, Wandschutz,
Zittern, Landestoß, Handy, Look-Wechsel und 36 Waffenwechsel ohne wachsende Knoten- oder Objektzahl.

## Offen

* Händewechsel (Waffe oder Ware in die andere Hand legen) fehlt, die Arme sind nicht spiegelbildlich (Uhr links, Ring und Armband
  rechts, Halter der Waffe rechts).
* Die Stützhand der Pistole ist eine feste Haltung (`SUPPORT_LEGACY`), sie folgt dem Rückstoß, nicht der Hand des Magazins.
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
