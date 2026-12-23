# Klettern (System `climb`)

Wunsch des Spielers: über mittelhohe Sachen klettern und sich hochdrücken, mit Animation; Vorbild ist das Gefühl von GTA 6.

## Was passiert

**Leertaste vor einem Hindernis** klettert, auch im Rennen und im Sprung; ohne Hindernis springt sie wie bisher. Die Art folgt aus Höhe und Tiefe:

| Art | Höhe | Bewegung | Dauer |
|---|---|---|---|
| `vault` | 0,5 bis 1,18 m, schmal (Geländer, niedrige Mauer) | eine Hand abstützen (dabei kurz langsamer), drüberschwingen, fast das ganze Tempo mitnehmen, beim Aufkommen in die Knie | 0,55 bis 0,65 s |
| `mantle` | 0,5 bis 1,5 m (Bahnsteig, Motorhaube, Autodach, Kiste) | beide Hände auf die Kante, hochdrücken, Knie nach, stehen | 0,8 bis 1,1 s |
| `high` | bis 2,25 m (Mauer, Zaun, Transporter) | anspringen, hängen, hochziehen, hochdrücken | 1,5 bis 1,8 s |

- **Aufkommen:** Hinter Geländer, Zaun und Mauer gibt der Blick rund 15 bis 20 cm nach, der Kopf nickt und man hört es (`_touch_down`); oben angekommen nur ganz sanft.
- Waffe und Handy verschwinden vorher und kommen danach wieder in die Hand. Mit einem getragenen Ding geht nur das Drüberschwingen.
- Es kostet Ausdauer (dieselbe wie beim Schlagen); müde dauert das Hochziehen länger.
- Abbruch bei Treffer, Tod, Verhaftung, und wenn sich das Hindernis bewegt oder verschwindet: Man landet dort, wo Platz ist.
- Ein Hinweis nur beim ersten Mal (gemerkt in `user://klettern.cfg`), dazu eine Zeile in der Tastenhilfe.
- **Es geht nicht:** höher als 2,25 m, ohne Platz zum Stehen, unter Dächern und Decken, auf Fensterbänke, in Höfe ohne Weg dahinter, an fahrenden
  Autos, Bussen und Bahnen, an leichten Dingen, die wegrutschen (unter 35 kg).

**Verfolger und Fliehende** klettern über alles bis 1,5 m: Beamte zu Fuß, Schläger, Leute auf der Flucht (alte und verletzte nicht). Sie nehmen den
geraden Weg nur, wenn der Weg außen herum länger ist, oder wenn du oben stehst. Auf einem Autodach kommt ein Schläger nach und schlägt oben weiter; auf
Transporter, Mauern und Zäune (über 1,5 m) kommen sie nicht. Beamte, die dich aus der Bahn holen, drücken sich an der Bahnsteigkante hoch.

## Wie es gebaut ist

| Datei (`scripts/climb/`) | Inhalt |
|---|---|
| `climb_balance.gd` | alle Werte; Verfolger: `PEOPLE_*` |
| `climb_probe.gd` | misst mit Strahlen: Kante, Neigung, Tiefe, Platz oben, Weg dahinter, zwei Griffpunkte. `last_fail` sagt, warum es nicht geht |
| `climb_path.gd` | die Bewegung als Kurven: Füße, Augen, Nicken, Rollen, Zeiten der Hände |
| `climb_hands.gd` | Haltung der Ego-Hand auf der Kante (hängend, drückend) |
| `climb_system.gd` | der Ablauf für den Spieler |
| `climb_people.gd` | der Ablauf für Figuren: wer, wann, ob es sich lohnt |
| `climb_pose.gd` | Haltung der Figuren (dritte Person) |
| `../car_profile.gd` | genauere Form der Autos (Haube, Scheiben, Dach) aus dem Modell, erst wenn der Spieler nahe ist |

Andockstellen: `player.gd` (`climb`, `climbing`), `hands.gd` (`pin`, `repin`, `unpin`: Hand an einen Punkt der Welt heften; geheftet ist die
**Handfläche**, nicht das Handgelenk), `pedestrian.gd` (`climber`: ein Objekt, das die Figur einen Schritt lang führt), `ride_stop.gd` (Bahnsteigkante).
Ereignisse: `climb_started` {kind, height, body}, `climb_ended` {kind, done, why}. Aus mit `-- --climb=0`.

**Figuren ohne Aufnahme:** Freie Kletter-Aufnahmen gibt es nur für eine feste Kistenhöhe (`ClimbUp_1m_RM`). `ClimbPose` rechnet die Haltung deshalb aus
der gemessenen Kante: Hüfte und Rumpf folgen Kurven, Hände und Füße werden mit `LimbIK` gesetzt. Reicht ein Arm nicht, geht der ganze Körper mit
(`_lean_in`), statt dass die Hand rutscht. Es steckt also kein fremdes Material darin.

Regeln daraus:
- **Neue Formen an einem Körper sieht die Physik erst im nächsten Schritt.** Autos bekommen ihre Form darum im Voraus (`CarProfile.refine`).
- Nach dem Klettern `has_safe = false` setzen: Die Ausweichrechnung kennt sonst noch das alte Tempo und bremst die Figur auf null.
- Ein Skript darf Höhe und Lage von `Pedestrian.model` nur getrennt anfassen (`_hold_model` gleicht unter 60 Bildern je Sekunde aus; blieb der Ausgleich
  stehen, lief das Modell seinem Körper bis zu 90 cm davon).

## Ansehen und prüfen

```bash
# Bildbogen aus den Augen des Spielers bzw. einer Figur von außen; ohne --bogen entsteht ein Film
xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --fixed-fps 60 --resolution 640x480 \
  --script tools/film_climb.gd -- --nur=kiste,mauer --out=/ordner --bogen=0.5,2.4,0.1
  … tools/film_climb_people.gd -- --nur=gelaender,dach --art=polizei|schlaeger|flucht --out=/ordner --bogen=0.8,1.8,0.05

godot --headless --fixed-fps 60 --path godot --script tools/check_climb.gd -- --nur=raum          # auch 30 und 45, dann --bilder-je-s=30
godot --headless --fixed-fps 60 --path godot --script tools/check_climb.gd -- --nur=grenzen
godot --headless --fixed-fps 60 --path godot --script tools/check_climb.gd -- --nur=welt          # Bahnsteige, Autos, Häuser der Stadt
godot --headless --fixed-fps 60 --path godot --script tools/check_climb_people.gd -- --nur=raum   # auch 30 und 45
godot --headless --fixed-fps 60 --path godot --script tools/check_climb_people.gd -- --nur=welt
```

Figuren außerhalb des Blicks rechnen ihre Haltung absichtlich seltener: Wer sie misst, stellt eine Kamera auf sie.

## Offen

- Alles ist an Bildfolgen und Zahlen beurteilt, im laufenden Spiel hat es noch niemand gesehen; dasselbe gilt für die Geräusche (`tools/build_climb_audio.py`).
- An der Bahnsteigkante (0,60 m) liegen die Hände tief und sind nur kurz im Bild.
- Bei 45 Bildern je Sekunde stecken in manchem Bild zwei Rechenschritte (wie beim Laufen auch), dort ist die Bewegung etwas ungleichmäßiger.
- Eine Stelle eines Bahnsteigs von 24 geprüften lässt sich nicht erklettern.
