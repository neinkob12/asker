# Auftrag 67, Session F: Läden überarbeiten (Godot)

Rückmeldung des Spielers: „Es sind ja noch nicht alle Läden begehbar und nicht jeder Laden soll einfach viereckig sein. Das Layout soll immer so ein
bisschen unterschiedlich sein, je nach Laden. Und manche Läden machen auch noch keinen Sinn, weil die Kassen und so nicht richtig sitzen, weil die
falsch sind, weil die buggen.“

Wie es jetzt gebaut ist, steht in `godot/docs/laeden-grundriss.md` und `godot/docs/laeden.md`.

## Zählung

| | vorher | jetzt |
| --- | --- | --- |
| Läden mit Tür auf der Karte | 379 | 379 |
| davon zu betreten | 119 | 379 |
| davon einfach durch die Tür, ohne Taste und Schwarzbild | 114 | 378 (einer wartet auf eine versetzte Tür) |
| Raumarten | 22 | 46 |
| Raumformen | 1 (Rechteck) | 9 |

Warum so viele fehlten: Beim Bau der Ladenliste galten Obergrenzen (Umkreis 230 m, acht je Art, 110 insgesamt), und für 25 Arten gab es keinen Raum.
Die fünf in zu engen Häusern scheiterten, weil nur Rechtecke erlaubt waren. Weitere 63 Fronten sind die zweite Seite eines Eckladens, sie haben von
außen keine Tür. Leer stehende Läden gibt es auf der Karte zurzeit keine.

## Mängel und was aus ihnen wurde

**An der gemeinsamen Stelle** (betrafen alle oder viele Läden):

| Mangel | Ursache | Behoben in |
| --- | --- | --- |
| Alle Läden einer Art fast gleich, jeder ein Viereck | feste Möbellisten für ein Rechteck | `build_shop_rooms.py` (Formen aus dem Haus), `RoomLayout` |
| Kasse am Rand der Theke, in schmalen Läden weit weg vom Mitarbeiter | feste Koordinaten, Raum danach gestaucht | `RoomLayout.counter`: Kasse sitzt fest im Bezug zur Theke |
| Bildschirm der Kasse für den Mitarbeiter schwarz | Bild lag hinter dem Rahmen | `shopfood_base.py` |
| Schmale Läden: bis zu acht Möbel fielen weg, kahle Wände | Möbel ohne Platz wurden weggelassen | Möbel suchen sich freie Wand, Wände werden bis zur Lücke gefüllt |
| Große Läden: leere Mitte | nur Wandmöbel | `RoomLayout.islands` |
| Tafeln und Schilder von Decke, Lampe oder Haube verdeckt | feste Höhen | `RoomLayout.sign`, Lampen hängen neben dem Schild |
| Kunden standen ineinander oder in Umkleiden | feste Plätze | nur Plätze, die man erreicht, mit Abstand |
| Gespiegelte Räume brauchten überall Sonderfälle | Spiegeln nach dem Bau | entfällt, jeder Raum entsteht gleich richtig |
| Unsichtbare Körper standen neben dem Möbel (Stange im Eingang, „hinein geht es nicht“) | doppelte Verschiebung | `ShopModels.solids` |
| Diebstahl schlug in breiten Läden weit weg von der Tür an | nur die Tiefe zählte | `shop_theft.gd` misst den Weg zur Tür |

**Je Laden** (von den Bildern, Blick von Tür, Theke und oben):


Alle 378 Läden sind auf Bildern angesehen. Was dabei auffiel, traf fast immer mehrere Läden und ist deshalb im Baukasten oder in der Raumart behoben:

| Wo | Mangel | Stand |
| --- | --- | --- |
| viele, z. B. fahrrad severinskirchplatz-12, optiker severinstr-48 | Lampe oder Leuchttafel vor dem Namen des Ladens | behoben, Lampen und Tafeln weichen der Sicht von der Tür zum Schild aus (`RoomLayout.veils`) |
| bank karolingerring-11, severinswall-3 | Hängeschilder „Kasse“ und „Beratung“ vor dem Namen | behoben |
| laden merowingerstr-71, schmuck alteburgerstr-30, kino severinstr-81 | Teppich halb unter der Theke oder auf der Fußmatte | behoben, Teppich nur auf freiem Boden (`RoomLayout.rug`) |
| hoerakustik bonnerstr-2, schmuck chlodwigplatz-1, foto sachsenring-37 | Schrank mit Tellern und Geschirr | behoben, passt nur noch in Trödel und Pfandhaus |
| doener merowingerstr-3, chlodwigplatz-15 | asiatische Papierlaternen | behoben |
| nudel (fünf Läden) | Schild steckte in der Speisetafel | behoben |
| cafe chlodwigplatz-2 | Theke ohne Kuchen und Kaffee | behoben |
| eis severinstr-52 | keine Eistheke | behoben |
| eis bonnerstr-40, merowingerstr-9 | winzig und kahl | Bank an der Wand |
| metzger severinstr-11, wein | zu leer | behoben |
| shisha chlodwigplatz-13 | Theke verdeckte die Sitznischen | behoben, Theke an der Seite |
| restaurant severinstr-78, bar severinswall-35 | Mitarbeiter eingesperrt | behoben |
| restaurant kartaeuserwall-12 | Lampenschiene durch die Wand | behoben |
| club, alle | Tanzfläche unsichtbar (lag unter dem Boden) | behoben |
| kneipe annostr-1 | Wandtisch zu groß für den Raum | behoben |

Was bleibt, weil das Haus es nicht hergibt:

- Theke von der Tür aus nicht zu sehen (steht im hinteren Teil): kosmetik metzerstr-19, club sachsenring-3, cafe merowingerstr-20.
- Küche an anderer Stelle als hinter der Theke: doener chlodwigplatz-9, nudel severinstr-78 und ubierring-27, imbiss severinstr-28, sechs schmale Restaurants.
- Kein Flaschenregal hinter der Theke (es steht an einer anderen Wand oder ist nur ein Bord): kneipe darmstaedterstr-6, severinstr-28, kartaeusergasse-30.
- Eher sparsam eingerichtet: schluesseldienst chlodwigplatz-3 und darmstaedterstr-7, foto severinstr-39.
- pizzeria chlodwigplatz-2: noch mit Taste E, bis die Tür in der Hausfront versetzt ist.

Welche Möbel in welchem Laden keinen Platz fanden, sagt `python3 tools/plan_shops.py --pruefen`.
