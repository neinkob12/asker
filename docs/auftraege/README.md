# Bauplan: Aufträge für parallele Claude-Sessions

Hier liegen die Aufträge, mit denen der Prototyp zu einem richtigen Spiel ausgebaut wird.
Jeder Auftrag ist ein Prompt für eine eigene Claude-Session.
Der Plan ist so geschnitten, dass mehrere Sessions gleichzeitig arbeiten können, ohne sich in die Quere zu kommen.

## Ablauf

```
Phase 0  Fundament          1 Session, allein          00-fundament.md
            │  PR mergen
            ▼
Phase 1  Systeme            5 Sessions gleichzeitig    10 bis 14
            │  PRs nacheinander mergen
            ▼
Phase 2  Integration        1 Session, allein          20-integration.md
```

1. **Phase 0 (Fundament):** Eine Session baut den Prototyp in die neue Architektur um. Danach hat jedes Spielsystem einen eigenen Ordner mit fester Schnittstelle. Solange Phase 0 läuft, arbeitet niemand sonst am Code.
2. **Phase 1 (Systeme):** Wenn der PR aus Phase 0 in `main` ist, starten fünf Sessions gleichzeitig. Jede arbeitet nur in ihren eigenen Ordnern (Tabelle unten).
3. **Phase 2 (Integration):** Wenn alle fünf PRs gemergt sind, verbindet eine Session die Systeme miteinander, balanciert und testet das Ganze.

## Wie eine Session gestartet wird

Neue Claude-Code-Session auf diesem Repo starten und diesen Prompt einfügen (Dateinamen anpassen):

```
Setze den Auftrag in docs/auftraege/00-fundament.md vollständig um.
Lies vorher CLAUDE.md (falls vorhanden), docs/konzept.md und docs/auftraege/README.md.
```

## Wer arbeitet wo (Phase 1)

| Auftrag | Thema | Ordner, die nur diese Session ändert |
| --- | --- | --- |
| [10](10-veedel-reviere-polizei.md) | Veedel, Reviere und Polizei | `src/modules/veedel/`, `src/modules/territory/`, `src/modules/police/` |
| [11](11-gangs-konfrontationen.md) | Gangs und Konfrontationen | `src/modules/gangs/`, `src/modules/encounters/` |
| [12](12-wirtschaft-ware.md) | Wirtschaft und Ware | `src/modules/goods/`, `src/modules/market/`, `src/modules/suppliers/`, `src/modules/customers/`, `src/modules/spots/`, `src/modules/reputation/`, `src/modules/laundering/` |
| [13](13-personal-hierarchie.md) | Personal und Hierarchie | `src/modules/staff/`, `src/modules/hierarchy/`, `src/modules/recruiting/` |
| [14](14-look-handy.md) | Look, Spiel-Handy und Sound | `src/ui/`, `src/map/`, `src/audio/`, `src/modules/weather/`, `public/` |

`src/core/`, `src/main.tsx`, `index.html`, `scripts/`, `CLAUDE.md`, `docs/konzept.md`, `docs/architektur.md`, `package.json`, `package-lock.json`, die Konfigurationsdateien im Repo-Root (`tsconfig.json`, `vite.config.ts`, `biome.json`) und `.github/` gehören in Phase 1 niemandem. Die ändert erst wieder die Integration.

Was jede Session nach dem Fundament vorfindet und welche Schnittstellen sie nutzen kann, steht in [`docs/architektur.md`](../architektur.md) im Abschnitt "Was die parallelen Sessions vorfinden".

## Regeln für alle Sessions in Phase 1

1. **Nur die eigenen Ordner ändern.** Alles außerhalb der Tabellenzeile ist tabu.
2. **Fehlt etwas bei einem anderen Modul, nicht dort einbauen.** Stattdessen im eigenen Modul mit einer Übergangslösung arbeiten und den Wunsch im PR unter "Für die Integration" aufschreiben.
3. **Öffentliche Schnittstellen nur erweitern, nie brechen.** Andere Sessions benutzen sie gleichzeitig. Muss etwas wegfallen, kommt das unter "Für die Integration".
4. **Andere Module nur über ihre öffentliche Schnittstelle nutzen:** die Exporte aus `index.ts`, ihre Befehle und ihre Ereignisse.
5. **Keine neuen npm-Pakete, außer es geht wirklich nicht ohne.** Dann im PR begründen.
6. **Ändert sich die Form des eigenen Spielzustands:** Version hochzählen und eine Migration schreiben, damit alte Spielstände weiter laden.
7. **Vor jedem Push `npm run check` ausführen.** Es muss grün sein, und das eigene Modul braucht Tests. `npm run check` prüft auch die Ordnerregeln aus `CLAUDE.md`.
8. **Selbst ausprobieren:** das Spiel im Browser starten (z.B. `npm run screenshot`, siehe `scripts/screenshot.mjs`) und prüfen, dass das Neue funktioniert.
9. **Wurde `main` zwischendurch geändert, weil andere PRs gemergt wurden:** `main` in den eigenen Branch mergen, nicht rebasen.
10. **PR-Beschreibung mit drei Abschnitten:** "Was ist neu", "Wie testen", "Für die Integration".

## Stand

Phase 0, Phase 1 und Phase 2 (Integration, Branch `claude/integration-20`) sind erledigt, dazu
[Auftrag 21](21-logistik-strassen.md) (Logistik mit echten Straßen, Hafen, Fahrern, mehreren Lagern und
Lieferanten zum Freischalten), Auftrag 22 (Handy wie iOS), [Auftrag 24 „Look Glas“](24-look-glas.md) und
[Auftrag 24 „Feinschliff“](24-feinschliff-geld-leutnants-polizei.md) (Kasse mit Gewinn- und Verlustrechnung, Stillhaltegeld statt
vollem Lohn in Haft, Leutnants mit bis zu drei Spots, eigenem Personal und Bestellregeln, Rechte Hand mit
Tagesbericht, Polizei-Härte nach Größe des Geschäfts, mehr Geld im frühen Spiel; neues Modul `finance`). Neue Arbeit kommt als eigene Aufträge (unten), jede Session darf dann wieder den
ganzen Code ändern, sofern der Auftrag nichts anderes sagt. Vor jedem Push: `npm run check`, `npm run build`,
`npm run e2e`.

[Auftrag 26](26-handy-aufraeumen.md) ist erledigt: sechs Apps im Raster, vier im Dock, schwarzer Startbildschirm, Wetter und
Verlauf (Ereignisse, Meldungen, Aufträge) in den Einstellungen, Personal mit „Leute finden“, Geldwäsche als App, Hafen und
Umlagern auf der Lager- bzw. Hafen-Seite, Nachrichten kompakt mit Löschen, Banner nur für Dringendes, HUD mit Ruf · Reviere
und aufklappbarem Lager. [Auftrag 27](27-handy-inhalte-bilanz.md) ist erledigt: Optik-Regeln in den Bausteinen (Chips statt
„a · b“, Gruppen mit Unterlage und farbiger Kopfzeile, „Mehr dazu“ statt langer Hinweise, kein Umbruch im Wort), Kasse als
Bilanz mit Zeitraum und Filter, Geldwäsche mit drei Wegen, mehr Bewerber und Rumfragen mit Rollenwahl, Gangs-Kopf mit Stärke.

Zwei Aufträge tragen die Nummer 24 (parallel entstanden). [Auftrag 24 „Look Glas“](24-look-glas.md) setzt den Look „Glas“ für alles außerhalb des Handys um (HUD, Spot-Schilder, Marker,
Konfrontation als Akte mit sechs Wegen, Razzia, Lieferung live, Veedel übernommen).

Geplant: [Auftrag 23](23-mehr-leben-in-koeln.md) (Spot-Arten und Ausbau, Kunden-Anfragen mit automatischem Übergang,
eigene Stimmen und Methoden der Gangs, Einbruch und Abwerben, Lieferprobleme mit Entscheidungen, Fuhrpark,
Daueraufträge mit Disponent, Stadt-Events). Baut auf Auftrag 24 „Feinschliff“ auf: Leutnants führen Spots (nicht Veedel), Geld
immer mit Kategorie buchen, Lieferanten mit Liegeplatz für Leutnants über `isPortSupplierAllowed` in
`src/modules/hierarchy/orders.ts` freigeben, sobald es den Disponenten gibt.

### Nächste Runde: Feedback vom 02.10.2026 (Handy und Spielablauf)

```
Auftrag 26  Handy aufräumen          ─┐  gleichzeitig möglich
Auftrag 28  Spots, Rechte Hand        ─┘
            als Auftragsfahrer
               │  26 mergen
               ▼
Auftrag 27  Handy-Inhalte (Bilanz, Geldwäsche, Personal, Gangs, Optik)
```

| Auftrag | Thema | Wann |
| --- | --- | --- |
| [26](26-handy-aufraeumen.md) | Weniger Apps, schwarzer Startbildschirm, Personal und Geldwäsche als Apps, Nachrichten (gelesen, löschen), weniger Banner, HUD (Ruf + Reviere, Lager klappt auf) | erledigt |
| [28](28-spots-rechte-hand.md) | Spots in jedem Veedel, weniger Aufträge, Kuriere fallen weg, nur die Rechte Hand nimmt Aufträge an und fährt aus, Rechte Hand mit Aufgaben bis "Köln läuft allein" | erledigt |
| [27](27-handy-inhalte-bilanz.md) | Kasse als Bilanz, Geldwäsche mit drei Wegen, mehr Bewerber, Gangs-Kopf, Chips statt "·", keine Umbrüche im Wort | erledigt |

Auftrag 23 (geplant) überschneidet sich mit 28 (Disponent, Daueraufträge). Wird 23 später gestartet, gilt: Der
Disponent ist in der Rechten Hand aus Auftrag 28 aufgegangen.

**Stand Auftrag 28:** umgesetzt und gemergt. Jedes Veedel hat mindestens zwei
Spots, Lieferanfragen kommen halb so oft, Kuriere sind weg, die Rechte Hand fährt Aufträge und hat sechs Aufgaben mit
Stufen (`hierarchy/tasks.ts`); das Ziel "mehrere Städte" steht in `docs/konzept.md`.

**Stand Auftrag 27:** umgesetzt. Offen geblieben (spätere Aufträge): Regel-Blätter für die Aufgaben der Rechten Hand,
Tarnfirmen mit eigenem Gameplay (die drei Wege der Geldwäsche sind die Vorstufe), Chips im Chat (Routine/Chefsache).

### Nächste Runde: Städte (Fragerunde vom 02.10.2026, 16 Fragen)

```
Auftrag 30  Köln komplett, Vollmacht, Hamburg, Routen   (Spiellogik, zuerst; Etappe 0 löst die Performance-Bremsen)
               │  mergen
               ▼
Auftrag 31  Die Karte lebt                             (Verkehr, Leute an Spots, Flüsse und Straßen aus Daten, Budget)
```

| Auftrag | Thema | Wann |
| --- | --- | --- |
| [30](30-staedte-hamburg.md) | Sieg erst bei allen 12 Veedeln (7 bleibt Meilenstein „Boss von Köln“), Vollbild-Anruf aus dem Hamburger Hafen, Vollmacht der Rechten Hand (Stufe 5, alle Aufgaben, 80 % vom Kölner Tagesgewinn, Eingreifen jederzeit), Modul `city` mit Schlafmodus (nur die sichtbare Stadt läuft voll), Hamburg mit 12 Stadtteilen, Hafen-Großmengen, höheren Preisen, Reeperbahn, härterer Polizei und Zoll, Toni als Startlieferant, Routen mit Fahrplan über die A1, Charakter der Städte (Köln: Stadt-Events, Klüngel, Studenten und Kneipen), Schablone für Stadt drei | umgesetzt (PR #32) |
| [31](31-karte-lebt.md) | Verkehr und Leute an Spots als Kulisse mit Performance-Budget, Rhein und Elbe aus Overture-Daten, Prüfskript „Fahrzeuge überall auf der Straße“, Hamburger Wahrzeichen, schöne Deutschland-Ansicht, Quellenangabe im Spiel | umgesetzt (PR #33 ohne 30, PR #36 der Rest auf Grundlage von 30) |

**Stand Auftrag 30:** umgesetzt in neun Etappen (PR #32). Neu: Modul `city` (aktive Stadt, Aufenthalt, Schlafmodus,
Fahrt über die A1), Modul `events` (Stadt-Events), Hamburg als zweite Stadt mit eigenem Straßennetz, Routen mit
Fahrplan zwischen den Städten, Vollmacht und Rechte Hand pro Stadt, Anrufe im Handy, Klüngel und Kneipen. Beim Merge mit
Auftrag 31: `roads` hat jetzt Zufahrten pro Stadt (`roadApproaches(cityId)`, Hamburg noch ohne), `roadEntryFrom(far, via?,
into?)` und `roadGraph(cityId?)`. Später: größere Fahrzeuge für Routen (Fuhrpark), eine dritte
Stadt (Schablone Berlin steht, Checkliste in `docs/architektur.md`, Abschnitt „Städte“), das Kartell.

Die Messung zum Ruckeln (Hotspots, Skripte, Zahlen) steht in [`docs/perf/2026-10-messung.md`](../perf/2026-10-messung.md).
Beide Aufträge messen damit vorher und nachher.

**Stand Auftrag 31:** umgesetzt in zwei PRs. PR #33 (parallel zu 30): Karten-Bremsen gelöst und Messhilfe `?perf=1`,
`check-roads` mit Fußwegen und Autobahn-Zufahrten, Rhein und Elbe aus Overture, Verkehr, Leute an Spots, Hamburger
Wahrzeichen, Quellenangabe. PR #36 (nach 30):
- Zufahrten in Hamburg und `Supplier.via` pro Stadt.
- Elbe bis zum Liegeplatz, Kamera pro Stadt.
- Verkehr in der aktiven Stadt.
- Deutschland-Ansicht: Marker der Stadt aus, Wechsel beim Zoomen, A1 in Gold während einer Fahrt, Ausschnitt nach den
  freien Städten.
- Kneipen mit Bierglas, Island am Handy ohne verdeckte Kacheln, Kölner Lichter und Hafengeburtstag auf der Karte.

### Nächste Runde: Der Bogen (Fragerunde vom 04.10.2026)

Grundlage ist [`docs/plan.md`](../plan.md): Tycoon vor Drama, fünf Städte in freier Reihenfolge, dann Verkauf, Hafen und
Produktion. Die Aufträge laufen in vier Wellen. Innerhalb einer Welle arbeiten die Sessions gleichzeitig, jede in ihren
Ordnern; eine Welle startet, wenn die vorige gemergt ist. Gestartet und geprüft werden die Sessions aus der
Planungs-Session heraus (Prüf-Loop, siehe unten).

```
Welle 1   23 Mehr Leben in Köln (gekürzt) · 32 Markt und Verträge · 33 Lager, Fahrzeuge, Hafen · 35 Konfrontationen
             │  alle mergen
Welle 2   34 Leute und Gegner · 36 Deutschland
             │  alle mergen
Welle 3   37 Berlin · 38 München · 39 Frankfurt (optional)
             │  mergen
Welle 4   40 Verkauf und Hafen ──► 41 Schiffe und Europa ──► 42 Produktion   (nacheinander)
```

| Auftrag | Thema | Welle | Ordner (gehören in der Welle dieser Session) |
| --- | --- | --- | --- |
| [23](23-mehr-leben-in-koeln.md) | Texte und Stimmen, Gang-Methoden, Lieferprobleme, Spot-Arten (gekürzt) | 1 | `gangs`, `spots`, Text-Helfer im Kern; in `suppliers` Lieferprobleme, in `customers` Kunden-Anfragen |
| [32](32-markt-vertraege.md) | Preisindex, Rabatt-Aktionen, Marktereignisse, Qualität treibt Nachfrage, Wochenverträge | 1 | `market`, `quests`, `events`; in `customers` Qualitäts-Faktor, in `suppliers` Preis und Aktionen |
| [33](33-lager-fahrzeuge-hafen.md) | Lagerkapazität und Ausbau, Fahrzeuge, Routenwahl, Hafen-Ausbau, Warenfluss | 1 | `goods`, `logistics`, neu `fleet`; in `roads` Gewicht pro Straßenart, in `suppliers` Container-Pakete |
| [35](35-konfrontationen-neu.md) | Absicht, zwei Zeiger, Polizei-Uhr, Crew, mehrere Einsätze, Rat, Zollkontrolle | 1 | `encounters` |
| [34](34-leute-und-gegner.md) | Eigenschaften und Beziehungen, Gang-Gedächtnis und Kriege, Stammabnehmer, Capo | 2 | `staff`, `recruiting`, `gangs`; in `hierarchy` Capo und Rat, in `customers` Dealer |
| [36](36-deutschland.md) | Freie Reihenfolge, Autobahn-Netz, Statthalter, Startpaket, Ränge | 2 | `city`, `roads`, `leaderboard`; in `hierarchy` Übergabe und Statthalter, in `quests` Kapitel |
| [37](37-berlin.md) | Berlin als Stadt (Daten) | 3 | Daten der Stadt |
| [38](38-muenchen.md) | München als Stadt (Daten) | 3 | Daten der Stadt |
| [39](39-frankfurt.md) | Frankfurt als Stadt (Daten, optional) | 3 | Daten der Stadt |
| [40](40-verkauf-hafen.md) | Boss von Deutschland, Verkauf, Hafen-Phase mit Kunden, Konkurrenz, Zoll | 4 | neu `trade`, `city`, Häfen in `logistics`, Zoll in `police` |
| [41](41-schiffe-europa.md) | Schiffe, Container, weitere Häfen, Europa-Kunden (umgesetzt) | 4 | `trade`, `logistics`, `fleet`, Seewege in `roads` |
| [42](42-produktion.md) | Fincas, Produktionskette, Ziel Europa | 4 | neu `grow` |

**Stand Auftrag 35:** umgesetzt in sechs Etappen (PR #57). Konfrontationen mit sichtbarer Absicht, zwei Zeigern
(Aggression, Entschlossenheit), Polizei-Uhr, Einsätzen mit Schutz und Teil-Ergebnissen, Gegnern mit Rollen, Crew mit
Spezialzügen (Haken `specialMoves(member)` für Auftrag 34), Rat der Rechten Hand und Zollkontrolle als eigener Anlass
(`customsCheck`, Autobahn und Hafen). Messung in `docs/architektur.md`, Abschnitt „Balancing“.

**Stand Auftrag 36:** umgesetzt in fünf Etappen (PR #60). Freie Reihenfolge nach Köln (Angebote pro Stadt, Kontakte
mit Gesicht und Dreh, Glas-Karten in der Deutschland-Ansicht, Schablonen „bald“), Autobahn-Netz aus Overture (sechs
Linien, Routen über eine Stadt hinweg), Statthalter mit Razzia im Schlaf, Startpaket und Startgeld im Übergabe-Dialog,
Ränge des Spielers (HUD, Banner, Bestenliste), Kapitel pro Stadt, Bot wählt die nächste Stadt, Bericht „Tage pro
Stadt“. Für Auftrag 34: Das Startpaket nimmt bis dahin einen Leutnant ab Level 5 (`hierarchy/handover.ts`,
`startPackLeaders`); mit dem Capo wird nur diese Auswahl umgestellt. Für 37 bis 39: Kontakt, Dreh, Gespräch und
Quest-Kapitel der Städte stehen schon; die Enden ihrer Autobahn-Linien in `build-roads.py` (`AUTOBAHNEN`) auf Punkte im
neuen Straßennetz legen und `--autobahn all` neu bauen.

**Stand Auftrag 37:** umgesetzt (PR #61). Berlin ist die dritte spielbare Stadt: zwölf Ortsteile mit Grenzen aus
Overture, Straßennetz mit Zufahrten A111, A115 und A113, 40 Spots (vier Clubs nur am Wochenende, neues Spot-Feld
`weekHours`), fünf Lager, vier Gangs mit Stimmen und Verhältnissen, Stammabnehmer, Events (Fête de la Musique, CSD,
Silvester mit Feuerwerk), Mirko zu Hause in Berlin (`Supplier.home`), Wahrzeichen. Der Bot spielt Berlin als zweite Stadt
(Median 8 Tage bis komplett). Für 38 und 39: `check-roads` prüft Städte ohne Hafen ohne Hafen, die Migrationen von
`gangs` und `territory` legen fehlende Gangs und Veedel allgemein an.
**Stand Auftrag 38 (Welle 3):** umgesetzt (PR #63, nach Berlin gemergt). München ist die vierte spielbare Stadt: zwölf
Stadtbezirke mit Grenzen aus Overture, 24 Spots (`spots/config-muenchen.ts`), fünf Lager, vier Gangs mit Stimmen
(`gangs/texts-muenchen.ts`), Straßennetz mit Zufahrten, Wahrzeichen, Dreh „teuer und streng“ als Daten (höchste Löhne
und Immobilien, Polizei startet als Händler, Oktoberfest, Bayern-Heimspiel, Enzo aus Verona über den Brenner mit Zoll).
Migrationen gangs 7 und territory 6. Balancing: München als dritte Stadt nach Berlin Median 9,5 Tage, als zweite 14;
Köln komplett unverändert gegenüber `main`.
**Stand Auftrag 39:** Frankfurt ist spielbar (PR #62, nach Berlin und München gemergt): zwölf Stadtteile aus Overture, Straßennetz mit Zufahrten,
31 Spots, fünf Lager, vier Gangs mit Stimmen, Stammabnehmer, Messe, Museumsuferfest und Eintracht, Wahrzeichen. Der
Dreh als Daten: Banker-Kundschaft, Bahnhofsviertel als Brennpunkt, Kofi mit Luftfracht und scharfem Zoll
(`Supplier.customs`, Weg `'air'`), Toni zu Hause, mehr Geldwäsche (`LAUNDERING_CAPACITY_BY_CITY`). Kleine allgemeine
Erweiterungen: `CityDef.offerRank` (Frankfurt ruft nicht vor Hamburg an), `check-roads` ohne Hafen, Marktindex würfelt
nur für freie Städte (neue Städte verschieben die Kölner Würfelfolge nicht mehr). Die Autobahn-Enden am Frankfurter
Kreuz liegen im neuen Netz, `autobahn.ts` ist nach dem Merge mit `--autobahn all` neu gebaut. Screenshots in `docs/integration/auftrag-39/`.

`src/core/`, `scripts/`, `package.json` und die Doku-Dateien gehören in den Wellen niemandem fest: nur erweitern, beim
Mergen beide Seiten behalten. `CLAUDE.md`, `docs/architektur.md` und `docs/konzept.md` ergänzt jede Session in ihrem
eigenen Abschnitt.

**Stand Auftrag 23 (Welle 1, gekürzt):** umgesetzt (PR #56): Text-Helfer im Kern (`texts.pick`), eigene Stimmen für
Gangs, Lieferanten, Personal, Leutnants und Hafen, Gang-Methoden mit Einbruch, Abwerben, Einschüchtern, Polizei-Tipp,
Erpressung und Chancen, Lieferprobleme mit Gründen und Entscheidungen, Spot-Arten mit Bekanntheit, Ausbau, Verlegen,
Umbenennen und Aufgeben. Kunden-Anfragen (Etappe 4) bewusst nicht umgebaut: Seit Auftrag 28 regelt das die Rechte Hand.
**Stand Auftrag 32:** umgesetzt in fünf Etappen (PR #54): Preisindex pro Ware und Stadt (`market`), Rabatt-Aktionen
(`suppliers`), Marktereignisse (`events`), Marktbericht am Montag, Preisgrenze in Bestellregeln (`hierarchy`, klein),
Qualität treibt Nachfrage (`customers/quality.ts`), Wochenverträge (`quests/contracts.ts`), Bot und Balancing.

**Stand Auftrag 33:** umgesetzt in sechs Etappen (PR #55). Lager mit Kapazität und Ausbau (Regale, Tresor, Tarnung;
`storeFitting`, `warehouseModifiers`), neues Modul `fleet` (Roller, Kombi, Transporter; Privatauto ohne eigenes Fahrzeug),
Routenwahl (Autobahn, Landstraße, nachts; `roads` mit Gewicht pro Straßenart), Liegeplatz-Stufen, ganze und geteilte
Container, Schiffs-Tracker, Seite Warenfluss und Ebene Lieferwege. Für Welle 2: Auftrag 23 (Einbruch) nutzt
`warehouseModifiers(...).lossFactor`; Auftrag 36 übernimmt mit dem Startpaket die Fahrzeuge (`fleet`, Fahrzeuge stehen in
einer Stadt) und sollte im Schlafmodus einmalige Ausgaben (`expansion`) aus dem Schnitt nehmen.

**Stand Auftrag 34 (Welle 2):** umgesetzt in fünf Etappen (PR #59). Leute mit Eigenschaften (Faktoren, Spezialzüge über
den Haken aus Auftrag 35), Beziehungen und 16 Geschichten per Handy; Gangs mit Gedächtnis (Preise, Texte, Chips) und
Gang-Kriegen, in denen man Partei ergreifen kann; Stammabnehmer mit Vertrauen bis zum Zwischenhändler; Capo in
`hierarchy` (für Auftrag 36: `getCapos`, `isCapo`) und ein Satz Rat im Tagesbericht. Köln komplett im Schnitt Tag 22,65
(vorher 22,85, 20 Seeds).

**Stand Auftrag 40 (Welle 4):** umgesetzt in sechs Etappen (PR #64). Etappe 0: Würfe für Preisindex, Rabatte und
Marktereignisse fest pro (Seed, Stadt, Tag, Zweck) (`cityDayDice` im Kern), Balancing über fünf Städte (Startgeld wächst
mit der Zahl fertiger Städte, Schlafmodus ohne Ausbau und Anwerben). Danach Boss von Deutschland, Verkauf an Jansen,
Rotterdam als Ausland, neues Modul `trade` (Kunden, Bestellungen, Container, Häfen, Konkurrenz), Zoll-Heat pro Hafen in
`police`, Europa-Ansicht, Bot und Test-Spielstände `deutschland` und `hafen`.

**Stand Auftrag 41 (Welle 4):** umgesetzt in vier Etappen (PR #65). Seewege aus Overture-Tiefen (`build-water.py
--sea`: Mittelmeer, Atlantik, Ärmelkanal, Nordsee) und Fahrwasser nach Rotterdam und Antwerpen, Hafen-Lager mit Platz
und Hallen, eigene Schiffe (Küstenmotorschiff, Frachter) neben dem Charter pro Container, Deckladung (ohne, Fliesen,
Bananen), Schiffs-Tracker, sieben Europa-Kunden mit Grenze und neuen Autobahn-Linien (Mailand über den Brenner). Für
Auftrag 42: Produzenten haben einen Knoten im Seewege-Netz (`Producer.sea`); neue Häfen in Übersee (Cartagena) brauchen
einen Knoten und eine Linie in `SEA_LANES` von `build-water.py` (Ausschnitt `SEA_BOX` erweitern).

**Stand Auftrag 42 (Welle 4):** umgesetzt in vier Etappen (PR #66). Neues Modul `grow`: Anrufe aus Kolumbien und
Marokko nach drei Wochen Hafen-Phase, Regionen als Daten in `city`, Seeweg Cartagena – Ärmelkanal aus Overture,
Fincas mit Arbeitern und Gärtnern (Rollen in `staff`), Genetik, Gewächshaus, Ernte, Trocknen, Pressen, Verpacken,
Ausfuhrlager in `trade` (Cartagena und Tanger als Quelle für Container und eigene Schiffe, eigene Ware markiert),
Kühlschiff in `fleet`, Kartell-Anteil und Aufmerksamkeit der Behörden pro Region, Ränge Produzent und Europa (auch in
der Bestenliste), Abschnitt „Anbau“ in der Kunden-App, Bot und Test-Spielstand `produktion`. Dazu in `trade`: Der Ruf
erholt sich jede Woche ein Stück (vorher stand der Handel nach ein paar geplatzten Lieferungen für immer still).
Edibles, Vapes und Öl werden weiter zugekauft (zählen für „Europa“ nicht). Tempo nach den Änderungswünschen: neue
Fincas mit stehender Ernte, „Produzent“ etwa 50 bis 65 Tage nach dem Anruf, „Europa“ nach 108 bis 156 Tagen (Bot).

**Prüf-Loop:** Die Planungs-Session startet jede Welle als eigene Cloud-Sessions (je ein Branch `claude/auftrag-<nr>-…`
und ein Draft-PR), schaut stündlich nach, prüft fertige PRs gegen ihren Auftrag (Checkliste „Fertig, wenn“, CI, Review
des Diffs), schickt Änderungswünsche an die Session zurück und meldet dem Spieler, welche PRs bereit zum Mergen sind.
Gemergt wird vom Spieler. Ist eine Welle gemergt, startet der Loop die nächste.

### Nächste Runde: Minispiele (Feedback vom 06.10.2026)

[Auftrag 44](44-minispiele.md): zehn Minispiele bei Ereignissen (Verfolgungsjagd, Razzia-Countdown, Verkehrskontrolle,
Zivi oder Kunde, Straßenkampf, Tresor knacken, Bude durchsuchen, Container packen, Papiere fälschen,
Bewerbungsgespräch). Pflicht, außer die Rechte Hand übernimmt (mit Wahrscheinlichkeit). Elf Teile in fünf Wellen, jeder
Teil eine eigene Session mit eigenem Branch und PR. Eine steuernde Session schaut stündlich nach, schreibt bei rotem CI
oder Konflikten die Session an und **mergt selbst nach `main`, sobald CI grün ist** (so vom Spieler gewünscht); ist
eine Welle gemergt, startet sie die nächste.

**Stand:** Auftrag 44 ist erledigt. Alle zehn Minispiele sind scharf (Teile 0 bis 9, PRs #78 bis #87), Teil 10 hat den
Abschluss gemacht: Rahmen mit „Die Karte gehört dem Minispiel“ (`takeOverMap`, `activeMap`), eigene Stempel je Ausgang
(`resultLabel`), Ton-Schleifen (`audio.loop`), Akte vor Tresor und Bude, zurück ins Bewerber-Blatt, Mützen im
Look-System, geteilter Baukasten (`kit/goods.ts`, `LOOK_COLORS`), Dev-Haken und Optionen für Screenshots, ein e2e-Schritt
mit einem gespielten Minispiel und der vollständige Abschnitt „Minispiele“ in `docs/architektur.md`.

### Nächste Runde: Feedback vom 07.10.2026

[Auftrag 45](45-feedback-bestellung-handy-quests.md): Minispiele kamen im normalen Spiel kaum (erstes frühestens an
Tag 8), jetzt an Tag 1 bis 3; Lieferanten-Angebot nach Warenart mit Sammel- oder Einzelbestellung und „Papiere
fälschen“ bei drohender Beschlagnahme; Handy Schritt für Schritt mit Peters Quests; Quests als goldenes Banner und
auffällige Karte. Umgesetzt in einer Session, das Handy und die Quests parallel in einer zweiten Arbeitskopie.

[Auftrag 46](46-feedback-minispiele.md): Minispiele kamen zu selten und sahen schlecht aus; keine Fragen mit Antworten
mehr. Verfolgungsjagd als Arcade-Rennspiel von hinten (Spuren, Verkehr, Blaulicht, Turbo, Sperren, Abhängen-Balken),
Verkehrskontrolle als „Verstecken und Nerven“ (Beamter mit Taschenlampe ums Auto, Pakete umräumen, Puls im Takt),
Bewerbungsgespräch als Lügendetektor (Zeichen antippen), Razzia-Countdown neu gezeichnet, Auslöser etwa doppelt so oft
auf den Pfaden des Spielers. Nachtrag: ein Test-Spielstand je Minispiel (`minispiel-<art>`, Gruppe „Minispiele“), der
Rahmen öffnet sich nach dem Laden von selbst. Fragerunde als Pop-ups in der Session, eine Session.

[Auftrag 47](47-minispiele-3d.md): Fragerunde vom 07.10.2026 (vier Runden Pop-ups): Design-Art fotorealistisch, echtes
3D mit three.js (Modelle im Code aus Grundformen), Verfolgungsjagd mit freiem Lenken im Straßennetz, Verkehrskontrolle
als Gespräch mit Widersprüchen aus dem Auto, Tresor leichter. Razzia-Lauf, Bude in Ego-Sicht, Gespräch mit Druck und die
Optik der 2D-Spiele folgen als Auftrag 48. Eine Session.

### Minispiele, zweite Runde (20.10.2026)

[Auftrag 48](48-minispiele-gefuehl.md) (Minispiele fühlen sich gut an, PRs #136 bis #141) ist erledigt.
[Auftrag 49](49-minispiele-runde-2.md) baut darauf auf: eine steuernde Session (Rahmen, Spielhalle, Pause, Doku) und
fünf Kollegen-Sessions (A Jagd, B Kontrolle und Papiere, C Kampf und Tresor, D Razzia und Bude, E Container, Zivi und
Bewerbung), jede mit eigenen Ordnern, Notizen in `49/<teil>.md`, Schwierigkeit als Simulation im Test. Das Büro erlaubt
höchstens fünf Nachrichten pro Stunde zwischen Sessions: Befunde für alle stehen deshalb im Plan.

### Neues Spiel: Köln Tycoon 3D in Ego-Sicht (Fragerunde vom 12.12.2026)

[Auftrag 53](53-3d-stil-labor.md): Der Spieler will das Spiel als 3D-Spiel in Ego-Sicht (selbst herumlaufen, Abchecks
machen, die Leute sehen), Low Poly, für den PC im Browser. Fragerunde mit 30 Fragen als Pop-ups; alle Entscheidungen
stehen in [`docs/3d/konzept.md`](../3d/konzept.md): eigenes Spiel im selben Repo mit der Welt des 2D-Spiels, Start am
Chlodwigplatz aus echten Grundrissen, „Nachtschicht in Low Poly“ mit Pixel-Texturen, Gaming-PC. Vor der Umsetzung wird
das Design an einem Stil-Labor geklärt (eigener Einstieg `3d/index.html`, Code unter `src/game3d/`; gebaut in zwei
Runden: Welt und Figuren, dann Bewegung, Gesichter bei Nacht, Hände und Anzeige). Das 2D-Spiel bleibt unberührt.

## Mergen

- Ein PR wird gemergt, sobald er fertig und die CI grün ist. Die Reihenfolge in Phase 1 ist egal.
- Meldet GitHub nach einem Merge einen Konflikt in einem anderen PR, schreibst du dessen Session: "Merge main in deinen Branch und löse die Konflikte."
- Konflikte in `package-lock.json` nie von Hand lösen, sondern mit `npm install` neu erzeugen.

## Danach (spätere Aufträge)

Eine Einordnung, was dem Spiel im Vergleich zu den großen Tycoon-, Simulations- und Logistikspielen noch fehlt, mit
31 Ideen, Vorbildern und Andockpunkten im Code, steht in [`docs/ideen.md`](../ideen.md). Was davon nach der Fragerunde
vom 04.10.2026 gebaut wird, und der Bogen des Spiels (fünf Städte in freier Reihenfolge, Verkauf, Lieferant am Hafen,
eigene Produktion) mit den Aufträgen 32 bis 42 steht in [`docs/plan.md`](../plan.md).

Die alte Liste der späteren Themen ist durch den Plan ersetzt: Tarnfirmen, Charakter-Erstellung, Upgrade-Baum und
Immobilien sind verworfen, Fuhrpark, Städte und Anbau stehen in den Aufträgen 33, 36 bis 39 und 42. Offen bleiben
KI-Porträts, Hosting mit Passwortschutz und Multiplayer.

### Performance (Feedback vom 07.10.2026)

[Auftrag 47](47-performance.md): Das Spätspiel ruckelte, weil die Simulation mit den Städten wuchs (alle Leute aller
Städte in einer Liste), alle Stunden-Ticks in dieselbe Minute fielen und der Autosave bis 1,4 MB synchron in den
localStorage schrieb (Grenze etwa 5 MB). Erledigt: Personal-Index je Stadt, `tickOffset` im Modul-Vertrag, Spielstände
in IndexedDB mit Spiegel und Notfallspeicher, Perf-Leitplanke mit den großen Test-Spielständen, Spot-Marker nur für
die aktive Stadt, eigene Build-Dateien für MapLibre und Straßennetze, Fehlerfänger mit Lebenszeichen (`src/ui/crashlog.ts`).
Offen: Ursache des Absturzes bei Hamburg (der Verlauf meldet ihn jetzt mit Moment und Sprachmodell).
