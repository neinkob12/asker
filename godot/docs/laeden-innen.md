# Läden von innen (Auftrag 64)

Alle 3D-Modelle in den Läden neu: Formen aus Python (`tools/`), ein Material je Sammelbild, wenige Draw Calls.

## Aufbau

```
tools/shopkit.py             Baukasten: Klasse Shop (Formen, Materialien, Etiketten), Sheet (Sammelbild), write_all (glb, json, jpg)
tools/build_shop_food.py     Modelle „essen“ (Teile shopfood_*.py)  -> assets/shops/essen.glb, essen.json, essen.jpg
tools/build_shop_retail.py   Modelle „handel“ (zweite Session)      -> assets/shops/handel.*
assets/shops/oberflaechen.jpg, oberflaechen_relief.jpg, spuren.png   gemeinsame Materialien und Spuren (schreibt shopkit, wenn sie fehlen)
scripts/shops/interiors/shop_models.gd   ShopModels: Dinge in den Raum stellen und packen
shaders/shop_model*.gdshader, shop_shadow.gdshader
tools/shot_shops.gd          Bilder und Messwerte, ganze Räume oder einzelne Modelle
```

Nach dem Bauen immer `godot --headless --path godot --import`. Gleiche Eingabe ergibt dieselbe Datei (Zufall nur über `seed(name)`).

## Ein Modell bauen

```python
from shopkit import Shop, Sheet, rot, fit_text, write_all

def cells(s):                                             # Bilder malen (Pillow), Größe in Bildpunkten
    im, d = s.cell("etikett_beispiel", 200, 120, "#ffffff")
    fit_text(d, (10, 10, 190, 60), "Beispiel", "sans", "#222222")      # Schriften: sans condensed round serif brush script jugend

def hocker():
    p = Shop("hocker", split=0.0, ao=0.35)                # split: große Flächen so fein teilen (m), sonst zeigt die Verdeckung keine Verläufe
    p.lathe("chrom", [(0.2, 0), (0.2, 0.01), (0.03, 0.03)], "#c8ccd0", seg=24)
    p.tint = True                                         # ab hier: Farbe kommt beim Platzieren (Farbe hier möglichst weiß)
    p.box("leder", (0, 0.6, 0), (0.34, 0.06, 0.34), "#ffffff", bevel=0.02, n=3)
    p.tint = False
    p.glow = 2.0                                          # ab hier leuchtend (0 bis 4), danach wieder auf 0 setzen
    p.label("etikett_beispiel", (0, 0.4, 0.05), (0.1, 0.06))
    p.solid((0, 0.32, 0), (0.36, 0.64, 0.36))             # Körper für die Kollision
    return p

write_all("handel", [hocker], sheet)
```

- Maße in Metern, y hoch, vorn ist +z, das Ding steht auf y = 0 (Hängendes: Ursprung an der Decke, `ground=False`; an der Wand: Ursprung an der Wand).
- Formen: `box` (Fase, `n` Stufen), `lathe` (Drehkörper), `tube`, `rod`, `plate`/`sheet` (Umriss aus shapely), `blob` (unregelmäßige Kugel), `leaf`, `label`, `wrap`
  (Etikett um eine Flasche), `pack_box` (bedruckte Schachtel), `screw`, `include` (anderes Modell hineinnehmen). `place(at, turn)` setzt die Lage für alles Folgende.
- Materialien (`MATS` in `shopkit.py`, erster Parameter jeder Form): lack matt plastik plastik_alt gummi keramik emaille papier karton eiche nussbaum altholz kiefer
  lackholz stahl chrom messing alu eisen blech marmor terrazzo granit terrakotta stoff stoff_fein strick jeans leder geflecht blatt essen feucht licht bild glas.
  Farbe ist immer sRGB und steht in der Ecke; das Material bringt Struktur, Relief, Rauheit und Metall mit.
- **Gebrauchsspuren:** `p.wear` (0 bis 1: Kratzer, blanke oder abgeplatzte Kanten) und `p.fett` (0 bis 1: Fett, Ruß, Finger) gelten für alles danach, in vier
  Stufen (0, 0,33, 0,67, 1). Freie Kanten findet `_edges` selbst. Der Shader legt die Spuren aus `spuren.png` nach der Lage im Raum darüber: Zwei gleiche Stühle
  sind verschieden zerkratzt. Wie stark, sagt der Raum mit `m.worn` (0,3 gepflegt, 0,6 üblich, 1 abgerockt).
- `p.marks["licht"] = (x, y, z)`: benannter Punkt (Lampen).
- Verdeckung, Schattenfleck und ferne Stufe (`<name>~fern`) entstehen von selbst.

## Im Raum

```gdscript
var m := ShopModels.new(b)                                   # b = RoomBatch
m.worn = 0.8                                                 # Gebrauchsspuren des ganzen Ladens
m.corners(w, d, h)                                           # weiche dunkle Ecken des Raums
var reg := m.counter(Vector3(0, 0, -1), 3.0, "kachel", Color("#7a2f24"), "stein")    # holz kachel stahl lack latten | stein dunkel marmor holz nuss stahl
m.register(reg)                                              # Kasse mit Kartengerät; Bedienung bei −z. Ältere Bauart: m.put("kasse_alt", reg)
m.put("hocker", Vector3(1, 0, 1), PI / 2, {"tint": Color.RED, "solid": true})
m.line(["dose_a", "dose_b"], von, bis, 0.07, 0.0, {}, rng, 0.2)
m.lamp(root, "lampe_schirm", Vector3(0, h, 0), Color(1, 0.84, 0.62), 1.3, 6.0, {"tint": Color.DARK_GREEN})
m.commit(root)                                               # vor b.commit(root)
return {…, "counter": reg, …}
```

Die Platte der Theke liegt auf 1,0 m (`ShopModels.TOP`).

Ansehen: `tools/shot_shops.gd -- --aus=<Ordner> --modelle=kasse,hocker` (Einzelteile) oder `--raeume=doener --blicke=tuer,links,kasse` (Aufruf im Kopf der Datei).

## Boden, Wände, Decke

`m.shell(root, w, d, h, style, rng)` statt `RoomKit.shell` (Shader `shop_shell.gdshader`): echte Fliesen, Dielen, Putz, Kunststein und Deckenplatten in Metern, mit Laufspur
von der Tür zur Theke, Schmutz in den Ecken und Flecken an der Decke (Stärke über `m.worn`, vorher setzen). `style` hat `floor`, `wall`, `ceil` (`art` 0 Putz, 1 Fliesen,
2 Dielen, 3 Kunststein, 4 Deckenplatten; `farbe1`, `farbe2`, `fuge`, `mass`, an der Wand `sockel_art`, `sockel_h`, `sockel1` …), `trim` und `weg`. Beispiele: `kinds/doener.gd`, `kneipe.gd`.
Jeder Raum würfelt über `rng` mindestens drei Farbstimmungen, damit zwei Läden derselben Art verschieden aussehen.

**Dateigröße:** `write_all` schreibt sparsam (`Writer.compact` in `glb.py`): gleiche Ecken nur einmal, Farben mit 8 Bit (so rechnet Godot ohnehin), Indizes mit 16 Bit, Punkte auf 0,12 mm gerundet.
essen.glb 19 MB (vorher 30), handel.glb 35 MB (vorher 53). Gleiche Eingabe, gleiche Datei: Wer ein geteiltes Modell (`item`) mit `include` übernimmt, bekommt eine eigene Kopie der Farben.
Beide Dateien nur einspielen, wenn sich etwas geändert hat, jede Fassung bleibt für immer in der Git-Historie.

## Nichts darf schweben

Rückmeldung des Spielers vom 23.12.2026: Ständer ohne Kontakt, Kabel, die nichts berühren, Balken in der Luft. Dafür gibt es zwei Prüfungen, beide nach jeder Änderung an Modell oder Raum:

- `cd tools && python3 check_shop_joints.py essen|handel [modell …]` zerlegt jedes Modell in Einzelteile und meldet, was nichts berührt (ab 1,6 mm Luft), mit Lage und Lücke.
  Unveränderte Modelle kommen aus einem Zwischenspeicher; der erste Lauf dauert Minuten.
- `tools/check_shop_models.gd [-- --raeume=a,b]` (headless, Sekunden): Maße bekannter Dinge, Dreiecke je Modell (8.000, ganze Möbel ab 0,9 m mit Ware 13.000) und Raum (260.000), höchstens 14 Lampen,
  und für jedes aufgestellte Stück: Steht es auf dem Boden, liegt es auf etwas, hängt es an Wand oder Decke?

Beide finden keine Logikfehler, die sich berühren (offener Ring, falsche Seite). Neue Modelle deshalb immer auch von der Seite und von unten ansehen (`shot_shops.gd --modelle=… --x=1.4 --y=-0.3`).

## Die zehn Räume „Essen und Trinken“

| Raum | Was man sofort sieht |
|---|---|
| `doener` | drehender Spieß vor glühendem Grill, Salattheke mit Schalen, Fladenbrot, Fritteuse, Menütafel |
| `imbiss` | Pizzaofen mit Glut, Wurstrost, Salattheke, Schachbrettboden, Stehtische |
| `nudel` | Wokherd und Suppentopf, Dampfkörbe, Tresen mit Hockern, rote Laternen |
| `kneipe` | Zapfanlage, Flaschenwand, Fußstange, Musikbox, Dartscheibe, Spielautomaten |
| `baeckerei`, `baeckerei_cafe` | Brotwand, Backofen, Kuchenvitrine, Körbe; im Café-Teil Tische, Siebträger und Tortentisch |
| `cafe` | Siebträgermaschine, Kuchenvitrine, Kugellampen, Ledersessel |
| `kiosk`, `spaeti` | Tabakwand, Flaschen, Süßes, Zeitungen, Eistruhe; im Späti Kühlschrankreihe, Lichterkette, Leuchtschild |
| `supermarkt` | Obststände, Kassenband, Kühlwand, Gondeln, Pfandautomat, Einkaufswagen |

Eigene erfundene Marken: Klüngel (Brause), Frostfritz (Eis), Siebenquell (Wasser). Jeder Laden würfelt Wand, Boden, Fliesen, Lampen und Wandschmuck aus seiner Kennung.
Vor dem Platz `clerk` bleiben auf der Theke rund 40 cm frei: Dort laufen die Handgriffe aus `laeden-mitarbeiter.md`. Namen an der Wand mit `RetailProps.title`; keine Lampe davor hängen.

### Gemessen, vorher → nachher

Netze und Dreiecke aus `check_shop_models` (Zufallswert 7), Bauzeit ohne Bild auf vier CPU-Kernen (schwankt mit der Last; der erste Raum eines Laufs lädt die Modelle mit). Keine Bildrate: Hier gibt es keine Grafikkarte.

| Raum | Netze | Dreiecke | Lampen | Bauzeit ms |
|---|---|---|---|---|
| doener | 12 → 17 | 9.922 → 84.000 | 4 → 7 | 11 → 38 |
| imbiss | 14 → 17 | 19.406 → 90.700 | 8 → 8 | 7 → 39 |
| nudel | 12 → 21 | 12.502 → 95.500 | 10 → 8 | 33 → 31 |
| kneipe | 13 → 23 | 40.026 → 122.000 | 9 → 11 | 19 → 60 |
| baeckerei | 12 → 16 | 14.182 → 82.300 | 6 → 7 | 9 → 56 |
| baeckerei_cafe | 12 → 18 | 25.052 → 131.200 | 6 → 7 | 11 → 57 |
| cafe | 12 → 17 | 12.896 → 107.600 | 7 → 7 | 25 → 66 |
| kiosk | 13 → 17 | 18.006 → 78.400 | 4 → 6 | 12 → 40 |
| spaeti | 12 → 18 | 33.080 → 92.200 | 4 → 7 | 13 → 48 |
| supermarkt | 21 → 29 | 102.282 → 188.200 | 9 → 7 | 45 → 67 |

### Ansehen

- `tools/shot_shops.gd`: Räume und Einzelmodelle ohne Stadt, in Sekunden. `tools/shot_shop_live.gd`: die Läden, die im Haus stehen, im laufenden Spiel von der Straße und von innen (Minuten).
- In der Cloud-Umgebung zeichnet der vorinstallierte Vulkan-Treiber viel zu harte Kontraste (Wände ausgebrannt, Metall schwarz). Für Bilder `VK_ICD_FILENAMES` auf das neuere Lavapipe setzen; das Spiel selbst ist nicht betroffen.

## Handel und Dienste

Zwölf Räume sind neu eingerichtet: apotheke, bank, blumen, buecher, drogerie, elektro, fahrrad, friseur, haushalt, kleidung, optiker, waschsalon. Dazu kommt von hier für
**alle** Läden: Tafeln, Schilder, Uhren, Plakate, Aushänge, Bilder, Stühle, Hocker, Tische, Bänke, Regale, Pflanzen und die Mitarbeiter (`laeden-mitarbeiter.md`).

Gebaut wird mit `tools/build_shop_retail.py` nach `assets/shops/handel.glb` (Maße in `handel.json`, Bilder in `handel.jpg`), danach `--import`. Der Aufruf liefert immer dieselbe Datei:

| Datei | Inhalt |
| --- | --- |
| `shopretail_base.py` | Gemeinsames: Möbel, Regale, Tafeln, Schilder, Pflanzen, Uhr, Heizung |
| `shopretail_buch.py` | Bücher, Büchertisch, Leiter, Leseecke |
| `shopretail_pflege.py` | Apotheke und Drogerie |
| `shopretail_amt.py` | Optiker und Bank |
| `shopretail_mode.py` | Kleidung, Schuhe, Puppen, Umkleide |
| `shopretail_garten.py` | Blumen, Töpfe, Sträuße |
| `shopretail_dienst.py`, `shopretail_bilder_dienst.py` | Waschsalon, Friseur, Fahrrad |
| `shopretail_technik.py` | Elektro und Haushaltswaren |

Alle Titel, Marken und Etiketten sind erfunden und werden im Skript gezeichnet; fremdes Material ist in dieser Datei keines.

**Baukasten im Raum** (`scripts/shops/interiors/retail.gd`): `RetailProps.title` (Namensschild), `rack` (Regal samt Ware je Fach), `facing` (Einzelstücke in Blöcken mit Preisschild),
`board` und `mark` (Oberkante eines Fachs). Auf halbhohe Regale stellt man mit `mark(key, "boden3")`, nicht mit `size_of(key).end.y`: Die Kranzleiste steht höher als der Boden.

**Wie stark benutzt?** Der Maßstab kommt vom Spieler: benutzt, aber geputzt. Kanten dürfen blank sein, Flächen haben ein paar Spuren, nie viele Flecken. Weißer Lack und die
Heizung bekommen deshalb eigene, kleine Werte (`p.wear`, `p.fett`), den Rest stellt der Raum mit `m.worn` ein (Apotheke, Bank und Optiker niedrig, Waschsalon und Fahrradladen hoch).

**Regeln für einen neuen Raum:** Kunden stehen neben der Mitte eines Fachs, sonst verdecken sie es dem Spieler. Auf der Theke bleiben vor dem Mitarbeiter 40 cm frei, dort liegt seine
Arbeit. Der Raum nennt seine Deckenhöhe als `"h"`.

**Prüfungen:** `check_shop_retail.gd` (Maße, nichts schwebt, Budget, Warenfächer vor einem Möbel, Bauzeit; `-- --raeume=bank`), `check_shop_joints.py handel` (lose Teile in einem Modell, muss 0 melden).
**Lose Teile:** `shopretail_dock.py` rückt beim Bauen alles an, was höchstens 26 mm neben seinem Nachbarn hängt (Modelle in `MODELLE`, neue dort eintragen), Ware im Aktionskorb fällt nach unten.

### Vorher und nachher

Draw Calls und Dreiecke aus `tools/shot_shops.gd … --nur=messen`. Bauzeit vorher aus demselben Skript, nachher der beste von drei Läufen in `check_shop_retail.gd`: Die beiden Zeiten sind
nur grob vergleichbar. Der erste neue Raum braucht einmal rund 0,5 bis 0,7 s zusätzlich, um die Modelle zu lesen (im Thread der Räume). Eine Bildrate wurde nicht gemessen (kein Rechner mit Grafikkarte).

| Raum | Draw Calls | Dreiecke | Bauzeit (ms) |
| --- | --- | --- | --- |
| apotheke | 11 → 15 | 13.896 → 55.292 | 17,9 → 18,7 |
| bank | 12 → 15 | 4.992 → 59.330 | 14,8 → 16,0 |
| blumen | 12 → 17 | 77.534 → 144.695 | 89,7 → 37,0 |
| buecher | 11 → 17 | 36.880 → 81.496 | 37,5 → 22,8 |
| drogerie | 18 → 25 | 67.988 → 152.508 | 95,2 → 31,3 |
| elektro | 11 → 17 | 3.880 → 81.975 | 8,9 → 30,6 |
| fahrrad | 11 → 16 | 16.968 → 115.828 | 21,9 → 53,1 |
| friseur | 12 → 16 | 16.616 → 121.830 | 15,5 → 48,7 |
| haushalt | 11 → 19 | 42.324 → 130.586 | 52,7 → 49,6 |
| kleidung | 11 → 15 | 8.598 → 108.652 | 24,8 → 26,5 |
| optiker | 12 → 15 | 5.608 → 77.498 | 17,4 → 23,6 |
| waschsalon | 12 → 21 | 12.644 → 125.113 | 22,2 → 26,6 |

**Sparen ohne sichtbaren Verlust:** `build_shop_retail.py` wirft bei Regalware, Regalen, Blumeneimern und Sträußen alle Dreiecke weg, die niemand sehen kann (`unsichtbar`: Strahlen aus allen möglichen
Blickrichtungen, auch von oben, weil man klettern kann). Neue Ware für Regale bekommt einen Namen aus `VORN`, von allen Seiten Sichtbares einen aus `RUNDUM`. Gestapelte Schachteln
bleiben ganz, sonst blitzen die Fugen. Fingergroße Deckel und Pumpen haben keine Fasen. Drogerie: 225.593 auf 152.508 Dreiecke, Blumen: 185.610 auf 144.695.

Die Dreiecke steigen deutlich, die Draw Calls kaum: Gleiche Teile liegen in einem Netz, aus der Ferne nimmt der Lader die einfache Stufe.

**Offen:** Alles ist nur an Standbildern beurteilt. Die Spiegel beim Friseur zeigen ein festes, unscharfes Bild statt einer echten Spiegelung.
