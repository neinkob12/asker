# Kontakt: wer trifft wen (Auftrag 66, `scripts/contact/`)

Regel des Spielers: **Was ich nicht berühre, fällt nicht. Was ich berühre, fällt immer.** Und ein umgefahrenes Rad soll nicht jedes Mal gleich aussehen.

## Was vorher falsch war (gemessen)

In 64 von 64 Vorbeifahrten **ohne** Berührung fiel das Rad um. Zwei Gründe: Der Treffer wurde mit einem Rechteck um Auto und Rad gerechnet (es schlug 26 bis 87 cm zu früh zu), und ein
geparktes Rad, das vor dem Auto zum Körper wurde, sackte 12 mm ab, hielt das für einen Stoß und kippte von selbst um. Nachmessen mit `tools/measure_contact.gd`.

## Dateien

| Datei | Aufgabe |
|---|---|
| `shape_bands.gd` | Netz in waagerechte Bänder schneiden, je Band die gewölbte Hülle von oben; Abstand zweier Hüllen |
| `car_outline.gd` | Umriss jedes Fahrzeugs aus seinem gezeichneten Netz, ohne Spiegel. Daraus auch der Körper der Physik (`shapes`, `whole` für Geparkte, `trunk` für den Rumpf) |
| `data/car_outlines.json` | die fertigen Umrisse, gebaut mit `tools/build_outlines.gd` |
| `contact_shape.gd` | dasselbe für das Ding (Rad, Roller, Tonne …), und `touch`: berührt das Blech das Ding auf dem Weg dieses Schritts? Ergebnis: Tiefe, Stelle am Ding, Richtung |
| `contact_rules.gd` | die Tabelle Art × Art |
| `bike_damage.gd` | Schadensstufen als Daten, Verbiegen der Netze (läuft in Helfer-Threads) |
| `bike_wrecker.gd` | wendet den Schaden an: Teile lösen, Laufrad rollen lassen, Rahmen trennen, Körper an die neue Form anpassen |

Auto und Ding werden in **denselben Höhen** geschnitten (`CUTS` in beiden Dateien, um die Gürtellinie alle 4 cm). Zu grobe Bänder machen das Auto oben breiter, als es gezeichnet ist: Ein Lenker auf 1,05 m
galt sonst als getroffen, obwohl das Blech dort schon 20 cm eingezogen ist. Wer `CUTS` ändert, ändert beide und baut die Umrisse neu.

Schnelle Autos springen nicht durch: Geprüft wird die ganze Strecke eines Physikschritts, nicht nur ihr Ende.

## Die Tabelle

`ContactRules.outcome(wer, wen, tempo)` nennt die Folge, `ContactRules.from(wer, wen, folge)` das Tempo, ab dem sie eintritt (m/s, relativ). Arten: `light`, `person`, `player`, `bike` (ohne Fahrer), `rider`
(mit Fahrer), `heavy`, `mast`, `car`, `bus`, `tram`, `fixed`. `VEHICLE` gilt für Auto, Bus und Bahn, `PAIRS` nennt Abweichungen, `DEFAULT` gilt für alles Unbekannte.

**Etwas Neues, das man treffen kann,** steht in einer Gruppe aus `GROUPS` oder trägt die Marke `contact_kind`. Neue Straßenmöbel kommen als Mast in `ObstaclesBalance.BREAK` oder in `FIXED_PROPS`/`SOFT_PROPS`. Fehlt
beides, wird `check_contacts --nur=tabelle` rot. Ein neues Fahrzeugmodell braucht `build_outlines.gd`, auch das meldet die Prüfung.

Heute lesen `run_over`, `traffic_system` und das Zweirad-System aus der Tabelle. `scripts/impact/` (Personen) hat seine Tempi noch selbst; die Tabelle nimmt sie von dort, damit es nur eine Zahl gibt. Die Trefferfläche für **Personen**
ist noch das alte Rechteck.

## Schaden am Zweirad

`BikeDamage.STAGES` hat je Stelle (vorn, Mitte, hinten) und Richtung (quer, längs) fünf Stufen nach Tempo: Lenker schief, Achter, eingedrücktes Laufrad, geknickte Gabel, krummer oder hochgeklappter Rahmen, Laufrad ab,
in zwei Teilen. Unter `SCRATCH` (1,5 m/s) fällt es nur um. Dazu fliegen Sattel, Klingel oder Spiegel, und die Kette hängt heraus. Ein gelöstes Laufrad rollt aufrecht weiter, bis der Schwung weg ist.

Motorrad und Mofa vertragen mehr (`FRAIL`): Der gleiche Schaden braucht mehr Tempo, zerrissen werden sie nicht. Derselbe Treffer gibt dieselbe Folge, aber jedes Mal andere Beulen.

Nach dem Verbiegen bekommt der Körper die Form der verbogenen Teile (`refit`). Mit der alten geraden Platte steckte alles Krumme halb im Boden. `FallenBike.raise` hebt außerdem heraus, was beim Hinfallen im Boden eingeschlafen ist.

Ereignis `bike_damaged {bike, kind, damage, stage, speed, pos}` für andere Systeme.

## Vor den Läden

Sonnenschirme, Aufsteller, Kleiderständer, Blumenregale, Obstauslagen, Säcke und Kartons stehen als Bild im Netz der Straße (`shop_fronts.bin`, `Shopfront`).
Erst wenn der Spieler oder ein Fahrzeug nahe kommt (`STAND_REACH`, `STAND_LOOKAHEAD`), macht `FrontThings` (`scripts/obstacles/front_things.gd`) sie zu beweglichen Körpern und nimmt sie
aus dem Netz. Unberührte werden wieder zum Bild; Umgefahrenes bleibt bis `STAND_DROP` liegen und steht jenseits von `STAND_MEND` wieder da.

- **Schirm** (`parasol.gd`): Fuß, Mast und Dach sind eigene Teile. Berührbar sind nur Fuß und Mast, unter dem Dach ist Platz. Angerempelt federt der Mast rund 3° und beruhigt sich.
  Von Auto, Zweirad oder Explosion getroffen gilt je Tempo eine Stufe aus `PARASOL_STAGES`: gekippt, geknickt, abgerissen (Fuß bleibt), zerlegt (auch das Dach ist ab). Der Stoff schlägt dabei zusammen.
  Fährt ein Rad darüber, bricht der Betonfuß ab, platt wird nur der Rest.
  Schiebt ihn etwas anderes (ein Tisch vor der Stoßstange), kippt er genauso; aufrecht rutscht er höchstens 0,3 s mit.
- **Ständer**: eine Zeile je Art in `STANDS` (Kasten, Masse, Fuß, Kisten). Von der Obstauslage fliegen die Kisten einzeln davon. Mehrere Ständer vor einem Laden sind getrennt.
- **Zweirad des Spielers**: Leichteres wird weggestoßen und kostet Tempo, ab `RIDER_FALLS` (14 kg) stürzt man oberhalb des Sturztempos.
- **Tische und Stühle** (`PhysProps`): Bei einem Temposprung zählt der Takt sofort, und wer angefahren kommt, bekommt sie auch über dem Körper-Budget als Körper. Vorher blieb der erste Tisch sonst eine Mauer.
- **Explosion**: `CarFx.blast` weckt alles im Umkreis, auch weit weg vom Spieler.

Neue Auslage in `tools/shop_fronts.py`? Ihr Kasten braucht eine Zeile in `STANDS` und einen Anteil in `FLAT`, sonst wird `check_contacts --nur=tabelle` rot. Dieselbe Prüfung meldet jedes Ding ohne Körper, das
keinen Grund dafür hat (`BODYLESS`), und alles, was im Netz auf dem Gehweg steht und zu keinem bekannten Stück gehört. Heizpilze, Markisenständer und Absperrungen vor Läden gibt es in den Daten nicht.

## Prüfen

```
godot --headless --path godot --script tools/build_outlines.gd                                        # nach jeder Änderung an einem Fahrzeugmodell
godot --headless --path godot --fixed-fps 60 --script tools/check_contacts.gd -- --nur=tabelle,luft,verkehr,spiel [--wagen=van,bus_solo]
godot --headless --path godot --fixed-fps 60 --script tools/check_bike_wrecks.gd [-- --was=bike --liste]
xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 480x300 --fixed-fps 60 --script tools/shot_bike_wrecks.gd -- --out=<Datei.png> --was=bike
```

`luft` fährt jedes Modell mit gemessenem Abstand (+10, +5, −3, −8 cm …) an Rad und Roller vorbei. Der Abstand kommt aus einer eigenen, feineren Messung, nicht aus der Rechnung, die geprüft wird. Das Auto läuft dabei auf einer Schiene; seine
Höhe wird festgehalten, sonst sackt es ab und fährt mit einer anderen Stelle vorbei. `check_bike_wrecks` wartet in echter Zeit auf die Helfer, sonst misst es Räder, die noch gar nicht verbogen sind.

Vor den Läden: `check_front_things` (`--nur=finden,auto,rad,fuss,knall,laden`, `--was=schirm,board,…`). Bilder: `shot_wreck.gd --was=parasol,parasol_zu,clothes,fruit,…` ohne Stadt, `shot_terrace_hit.gd` an einer echten Terrasse.

Kosten (headless gemessen, keine Bildrate): ein Takt ohne etwas in Reichweite 0,12 ms, sieben Mal je Sekunde; einen Schirm wecken 1 bis 2 ms, unter Last bis 11 ms. Offen: Beim Wecken wird der Stoff eine Spur heller, weil der
Schatten der fernen Stufe dann fehlt.
