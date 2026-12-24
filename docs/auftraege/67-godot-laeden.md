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

