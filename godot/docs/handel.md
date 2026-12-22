# Handel, Handy, Lieferanten, Aufträge (Auftrag 56, Strang `handel`)

Alles hier ist erfunden: Sorten, Leute, Preise. Eine Sorte ist nur eine Handvoll Spielzahlen (Einkauf, Straßenpreis, Güte, Geruch,
Beliebtheit). Es gibt keine Angaben zu Herstellung oder echter Verwendung, und so soll es bleiben.

## Entwurf: die Spielschleife

1. **Einkaufen.** Hein am Büdchen hat jeden Tag etwas anderes zu etwas anderen Preisen, mit begrenztem Bestand. Man kann feilschen, größere
   Mengen sind billiger, Vertrauen schaltet bessere Sorten frei. Später: fünf weitere Lieferanten, die man erst finden muss.
2. **Loswerden.** Kunden stehen an Ecken in der ganzen Südstadt oder schreiben aufs Handy (Sorte, Menge, Ort, Zeitfenster, Preis).
   Jede Ecke zahlt anders, und das wandert: durch Tageszeit, Zufall des Tages und das, was man dort selbst verkauft hat.
3. **Verhandeln.** Von Angesicht zu Angesicht oder per Nachricht. Jeder hat eine Vorstellung und eine Schmerzgrenze, die man nicht sieht,
   aber an Gesicht und Sätzen ablesen kann.
4. **Weiterkommen.** Faire Geschäfte bringen Vertrauen (je Kunde) und Ruf (überall). Ruf bringt mehr Bestellungen, Gerüchte, Lieferanten.
   Aufträge aus dem Handy bringen Geld, wenn gerade nichts geht.
5. **Risiko.** Wer an einer Ecke viel verkauft, zieht die Streife dorthin. Stark riechende Ware fällt Beamten in der Nähe auf. Festnahme
   kostet, was man am Körper trägt; was im Lager liegt, bleibt.

## Zahlen

Eine Spielstunde dauert 80 Sekunden, eine Stunde Spielzeit sind also knapp zwei Spieltage.

| Sorte | Einkauf €/g | Straße €/g | Güte | Geruch | Wer sie mag |
| --- | --- | --- | --- | --- | --- |
| Veedelsmische | 4,6 | 7,5 | 1 | 2 | Studis, Weiterverkäufer |
| Gras | 7 | 11 | 2 | 3 | alle ein bisschen |
| Platanenharz | 8 | 12,5 | 2 | 1 | Dauergäste, Künstler |
| Hopfengold | 9 | 14 | 3 | 3 | Feierleute |
| Domspitze | 10,5 | 16,5 | 3 | 4 | Alteingesessene, Dauergäste |
| Rheinnebel | 13 | 20 | 4 | 5 | Anzugträger |
| Nachtschicht | 15,5 | 24 | 4 | 3 | Künstler, Anzugträger |
| Rosenmontag | 21 | 33 | 5 | 2 | Anzugträger, Feierleute |

Start: 350 € Schwarzgeld, 120 € sauber, 20 g Gras. Alle Stellwerte stehen mit Kommentar in `scripts/deal/deal_balance.gd`.

### Kurve (Bot, Mittel über sechs Samen)

`godot --headless --path godot --script res://tools/sim_deal.gd -- --minutes=120 --seeds=6 [--only=jobs|corner|orders]`

| Minute | Vermögen € | Umsatz je 10 min | Ruf | Lieferanten | Sorten |
| --- | --- | --- | --- | --- | --- |
| 10 | 783 | 361 | 5 | 1,2 | 3,0 |
| 30 | 1.483 | 311 | 12 | 1,8 | 4,0 |
| 60 | 3.080 | 685 | 31 | 3,5 | 4,8 |
| 90 | 4.769 | 882 | 43 | 5,5 | 7,0 |
| 120 | 7.095 | 796 | 45 | 6,0 | 7,0 |

Nur ein Weg allein, Vermögen nach 60 und 120 Minuten: Ecke 2.605 und 5.962 €, Bestellungen 2.951 und 6.601 €,
Aufträge 2.050 und 3.339 €. Alles zusammen bringt am meisten: Herumkommen lohnt sich mehr als Stehenbleiben. Der Bot läuft Luftlinie × 1,3, kennt
keine Streife, keine Festnahme und kein Falschgeld-Prüfen; ein Mensch wird langsamer sein. **Die Kurve ist gerechnet, nicht gespielt.**

## Bedienung

- **P** öffnet und schließt das Handy (`Controls.add_key("phone", …)`). WASD läuft weiter, rechte Maustaste gehalten = umsehen.
  Maus oder Pfeiltasten und Enter, Rücktaste = zurück, 1 bis 5 = App, Esc = zu. Die Ego-Hand hält dabei das Handy (`Hands.start_phone`).
- **Verhandeln (E am Kunden):** Sorte, Menge, Preis; Pfeiltasten und Enter, dazu 1 Probe, 2 Hart bleiben, 3 Scheine prüfen, 4 Weggehen.
  Gesicht (fünf Stufen) und Satz zeigen die Laune. Wer mehrmals weit über der Grenze liegt, verliert den Kunden.
- **Selten, erst nach acht Verkäufen, nie bei Stammkunden:** Falschgeld (Scheine prüfen hilft, kostet Laune), zu wenig Geld (weniger geben,
  anschreiben, absagen), Abzieher (rennt weg; ein Treffer bringt die Ware zurück).

## Lieferanten

| Wer | Wo | Wann | Ab | Eigenart |
| --- | --- | --- | --- | --- |
| Hein | Büdchen, Chlodwigplatz | immer | 5 g | fünf Sorten, zwei sofort |
| Mirella | Severinstraße | 15 bis 4 Uhr | 15 g | Hopfengold, später Rheinnebel und Rosenmontag |
| Der Pförtner | Ulrepforte | 20 bis 6 Uhr | 50 g | billig, wiegt manchmal zu leicht |
| Frau Linden | Volksgarten | 9 bis 21 Uhr | 10 g | wenig, gut, höflich; mag kein Drängeln |
| Kranich | Rheinauhafen | 18 bis 5 Uhr | 40 g | gute Ware, Ablagen öfter bewacht |
| Onkel Bo | Mainzer Straße | 10 bis 23 Uhr | 60 g | Kommission bis 1.500 €, zwei Tage Zeit |

Gefunden werden sie durch Tipps von Kunden mit Vertrauen, den Auftrag „Jemanden kennenlernen“, Vorbeikommen (die Figur steht zu ihrer Zeit
wirklich da) oder genug Ruf. Bestellen am Handy geht ab etwas Vertrauen; die Ware liegt ein, zwei Stunden später in einer Ablage.

## Aufbau

| Datei (`scripts/deal/`) | Aufgabe |
| --- | --- |
| `deal_system.gd` | verbindet alles mit der Welt (Figuren, Ablagen, Marker, Streife, Geruch, Tipps, Testmenü, Spielstand-Abschnitt `deal`) |
| `sorts.gd`, `clients.gd`, `corners.gd`, `suppliers.gd` | Daten und Regeln ohne Knoten: Sorten, Kundentypen und Sätze, Ecken und Orte, Lieferanten |
| `deal_market.gd` | Preis je Ecke: Tageslaune, gefragte Sorte, Sättigung, Hitze, Gerüchte |
| `deal_orders.gd` | Nachrichten, Bestellungen, Lieferungen, Schulden, Tipps |
| `deal_jobs.gd`, `sneak_step.gd` | Aufträge-Baukasten; meldet gewöhnliche Missionen bei `scripts/game` an, eigener Schritt „unauffällig bleiben“ |
| `deal_phone.gd`, `trade_panel.gd`, `shop_panel.gd`, `stash_panel.gd`, `order_strip.gd`, `deal_ui.gd` | Oberfläche |
| `../trade_session.gd` | ein Gespräch (Laune, Schmerzgrenze, Runden); auch für Verhandlungen am Handy |

Neue Sorte, Person, Ecke oder neuer Lieferant: ein Eintrag in den Daten. `check_deal` prüft, ob alles zusammenpasst und jeder Ort begehbar ist.

## Schnittstelle für andere (Wohnung, Läden, Funde)

Alles über `Events` (Systeme kennen einander nicht); wer direkt lesen will: `game.systems.get("deal")`.

| Ereignis hinein | Wirkung |
| --- | --- |
| `stash_register {id, name, pos, capacity}` | meldet ein Lager an (bei jedem Start, Bestand bleibt im Spielstand). Ab dann bietet das Handy „Lieferung dorthin“ an |
| `stash_open {id}` | Fenster Ein- und Auslagern |
| `phone_open {app}` | Handy öffnen (`messages`, `contacts`, `suppliers`, `jobs`, `map`), zum Beispiel am Computer |
| `phone_charger {}` | es gibt eine Ladestelle: Erst ab jetzt zählt der Akku (bei 0 % gehen Lieferanten und Aufträge nicht) |
| `phone_charge {on}` | Handy hängt am Kabel oder nicht mehr |

| Ereignis hinaus | Angaben |
| --- | --- |
| `order_new`, `order_done` | id, cid, grams, sort, total, punctual |
| `supplier_met`, `supplier_hint` | supplier |
| `goods_bought`, `drop_ready`, `drop_taken`, `debt_settled` | siehe Kopf von `deal_system.gd` |
| `stash_changed` | id, sort, grams |
| `phone_opened`, `phone_closed` | |

Methoden: `stash_put(id, sorte, gramm) -> int`, `stash_take(…) -> int`, `stash_items(id)`, `stash_free(id)`. Ware in der Tasche:
`GameState.add_grams(sorte, gramm)`, `take_grams`, `grams_of`, `total_grams`; Sorten in `Sorts.ALL`. Ruf: `GameState.add_reputation`.

## Risiko

- Jeder Verkauf macht die Ecke heißer (Karte im Handy: roter Ring). Ab 45 verlegt die Streife ihre Runde dorthin und kehrt nach dem Abkühlen zurück.
- Getragene Ware riecht (Gramm × Geruch). Sieht ein Beamter dich näher als 7 m, steigt die Aufmerksamkeit; im Auto nicht.
- Eine Festnahme nimmt, was du am Körper trägst; Lager und offene Lieferungen bleiben.

## Testmenü, Bilder, Prüfungen

- Testmenü: Gruppe „Handel“ (alle Lieferanten, Ruf, Bestellung, Aufträge, Ablagen füllen), jede Sorte unter „Ware“, alle Ecken und Lieferanten als Orte.
- Start-Angaben: `-- --phone[=app]`, `--supplier=<id>`.
- `tools/check_deal.gd` (Regeln und Spiel, rund 60 s; `-- --rules` nur die Regeln, Sekunden).
- `tools/shot_deal.gd` macht Bilder der ganzen Oberfläche ohne die Stadt (Sekunden).

## Alte Spielstände

Fehlen Ruf und Lieferanten, wird der Ruf aus den Verkäufen geschätzt und Hein ist bekannt; unbekannte Sorten werden Gras.

## Grenzen

- Kunden an Verabredungen und Lieferanten erscheinen erst in der Nähe (150 bzw. 130 m), sonst rechnet nur die Uhr.
- Das Navigationsnetz besteht aus Gehweg-Inseln: Laufkundschaft kommt nur von Punkten, von denen sie auch ankommt.
- Spielgefühl und Tempo der Kurve hat noch niemand am laufenden Spiel erlebt.
