// Bilder aus dem Stil-Labor des 3D-Spiels (Auftrag 53): öffnet /3d/ im Browser ohne Fenster, stellt Blickpunkt,
// Tageszeit, Regen und Pixelgröße ein und speichert je Einstellung ein Bild.
//
//   npm run screenshot:3d                         alle Bilder der Liste unten nach docs/3d/stil/
//   npm run screenshot:3d -- --nur=platz-nacht    nur Bilder, deren Name so anfängt (mehrere mit Komma)
//   npm run screenshot:3d -- --out=screenshots/3d --groesse=1920x1080
//
// Ohne Grafikkarte rechnet der Browser die Bilder in Software: Das dauert pro Bild einige Sekunden.

import { mkdirSync } from 'node:fs';
import { resolve } from 'node:path';
import { launchBrowser, startServer } from './browser.mjs';

/** Name des Bildes → Einstellungen des Labors. */
const SHOTS = [
  { name: 'platz-nacht', ansicht: 'platz', zeit: 'nacht', regen: 1, pixel: 16 },
  { name: 'platz-nacht-trocken', ansicht: 'platz', zeit: 'nacht', regen: 0, pixel: 16 },
  { name: 'platz-daemmerung', ansicht: 'platz', zeit: 'daemmerung', regen: 0, pixel: 16 },
  { name: 'platz-tag', ansicht: 'platz', zeit: 'tag', regen: 0, pixel: 16 },
  { name: 'torburg-nacht', ansicht: 'torburg', zeit: 'nacht', regen: 1, pixel: 16 },
  { name: 'torburg-tag', ansicht: 'torburg', zeit: 'tag', regen: 0, pixel: 16 },
  { name: 'kreisel-nacht', ansicht: 'kreisel', zeit: 'nacht', regen: 1, pixel: 16 },
  { name: 'ring-nacht', ansicht: 'ring', zeit: 'nacht', regen: 1, pixel: 16 },
  { name: 'ring-daemmerung', ansicht: 'ring', zeit: 'daemmerung', regen: 0, pixel: 16 },
  { name: 'gasse-nacht', ansicht: 'gasse', zeit: 'nacht', regen: 1, pixel: 16 },
  { name: 'gasse-tag', ansicht: 'gasse', zeit: 'tag', regen: 0, pixel: 16 },
  { name: 'pixel-16', ansicht: 'gasse', zeit: 'tag', regen: 0, pixel: 16 },
  { name: 'pixel-32', ansicht: 'gasse', zeit: 'tag', regen: 0, pixel: 32 },
  { name: 'figuren-nacht', ansicht: 'figuren', zeit: 'nacht', regen: 0, pixel: 16 },
  { name: 'figuren-gehen', ansicht: 'figuren', zeit: 'tag', regen: 0, pixel: 16, gehen: 1 },
  {
    name: 'gang-code',
    ansicht: 'figuren',
    zeit: 'tag',
    regen: 0,
    pixel: 16,
    fokus: 0,
    seite: 1,
    gehen: 1,
    solo: 1,
    abstand: 3.4,
    hoehe: 0.95,
  },
  {
    name: 'gang-paket',
    ansicht: 'figuren',
    zeit: 'tag',
    regen: 0,
    pixel: 16,
    fokus: 1,
    seite: 1,
    gehen: 1,
    solo: 1,
    abstand: 3.4,
    hoehe: 0.95,
  },
  // Der Gang in acht Phasen (größer gerendert, die Figuren sind klein im Bild).
  { name: 'gang-phasen-tag', ansicht: 'gang', zeit: 'tag', regen: 0, pixel: 16, size: [2400, 1350] },
  { name: 'gang-phasen-nacht', ansicht: 'gang', zeit: 'nacht', regen: 0, pixel: 16, size: [2400, 1350] },
  // Gesten der Figur aus dem Code (Murat von vorn).
  ...['winken', 'handy', 'uebergabe', 'reden'].map((geste) => ({
    name: `geste-${geste}`,
    ansicht: 'figuren',
    zeit: 'tag',
    regen: 0,
    pixel: 16,
    fokus: 0,
    solo: 1,
    abstand: 2.7,
    hoehe: 1.15,
    geste,
  })),
  // Ego-Hände (ego/hands.ts) mit der Anzeige (ego/hud.ts): Handy am Büdchen, Übergabe und Fäuste gegenüber einer Figur.
  { name: 'haende-handy-nacht', ansicht: 'buedchen', zeit: 'nacht', regen: 1, pixel: 16, haende: 'handy', anzeige: 1 },
  { name: 'haende-handy-tag', ansicht: 'buedchen', zeit: 'tag', regen: 0, pixel: 16, haende: 'handy', anzeige: 1 },
  {
    name: 'haende-uebergabe-nacht',
    ansicht: 'figuren',
    zeit: 'nacht',
    regen: 1,
    pixel: 16,
    fokus: 0,
    abstand: 1.5,
    hoehe: 1.3,
    haende: 'uebergabe',
    anzeige: 1,
  },
  {
    name: 'haende-faeuste-nacht',
    ansicht: 'figuren',
    zeit: 'nacht',
    regen: 1,
    pixel: 16,
    fokus: 6,
    abstand: 1.7,
    hoehe: 1.5,
    haende: 'faeuste',
    anzeige: 1,
  },
  // Der Schlag auf dem Höhepunkt: rechte Faust ganz vorn.
  {
    name: 'haende-schlag-nacht',
    ansicht: 'figuren',
    zeit: 'nacht',
    regen: 1,
    pixel: 16,
    fokus: 6,
    abstand: 1.7,
    hoehe: 1.5,
    haende: 'faeuste',
    anzeige: 1,
    schlag: 1,
  },
  // Nur die Anzeige: Uhr, Termin, Geld, Ort, Aufmerksamkeit, Fadenkreuz mit Hinweis auf die Taste.
  {
    name: 'anzeige-nacht',
    ansicht: 'figuren',
    zeit: 'nacht',
    regen: 1,
    pixel: 16,
    fokus: 0,
    abstand: 3.4,
    hoehe: 1.45,
    anzeige: 1,
    hinweis: 1,
  },
  { name: 'anzeige-tag', ansicht: 'platz', zeit: 'tag', regen: 0, pixel: 16, anzeige: 1 },
  // Gesichter bei Nacht und Regen (mit Gesichtslicht, siehe people/figure.ts setNightLift).
  { name: 'nacht-murat', ansicht: 'figuren', zeit: 'nacht', regen: 1, pixel: 16, fokus: 0 },
  { name: 'nacht-jana', ansicht: 'figuren', zeit: 'nacht', regen: 1, pixel: 16, fokus: 2 },
  { name: 'nacht-kerim', ansicht: 'figuren', zeit: 'nacht', regen: 1, pixel: 16, fokus: 6 },
  // Gesichter ganz nah (die Figuren sehen die Kamera an): Nase, Ohren, Augen, Brille, Bart.
  ...[
    ['murat', 0],
    ['jana', 2],
    ['hein', 4],
    ['kerim', 6],
  ].map(([name, fokus]) => ({
    name: `gesicht-${name}`,
    ansicht: 'figuren',
    zeit: 'tag',
    regen: 0,
    pixel: 16,
    fokus,
    solo: 1,
    abstand: 0.85,
    hoehe: 1.66,
  })),
  // Die Vielfalt: fünf Gruppen zu je fünf Figuren, von vorn und von hinten, dazu eine bei Nacht und Regen.
  ...[1, 2, 3, 4, 5].flatMap((gruppe) => [
    { name: `vielfalt-${gruppe}`, ansicht: 'vielfalt', zeit: 'tag', regen: 0, pixel: 16, gruppe },
    { name: `vielfalt-${gruppe}-rueck`, ansicht: 'vielfalt', zeit: 'tag', regen: 0, pixel: 16, gruppe, rueck: 1 },
  ]),
  { name: 'vielfalt-1-nacht', ansicht: 'vielfalt', zeit: 'nacht', regen: 1, pixel: 16, gruppe: 1 },
  { name: 'vielfalt-5-nacht', ansicht: 'vielfalt', zeit: 'nacht', regen: 1, pixel: 16, gruppe: 5 },
  // Stimmung im Gesicht: dieselbe Figur in allen fünf Ausdrücken, nah.
  ...['neutral', 'froh', 'wuetend', 'aengstlich', 'traurig'].map((stimmung) => ({
    name: `stimmung-${stimmung}`,
    ansicht: 'figuren',
    zeit: 'tag',
    regen: 0,
    pixel: 16,
    fokus: 2,
    solo: 1,
    abstand: 0.85,
    hoehe: 1.66,
    stimmung,
  })),
  { name: 'nah-murat', ansicht: 'figuren', zeit: 'tag', regen: 0, pixel: 16, fokus: 0 },
  { name: 'nah-paketmann', ansicht: 'figuren', zeit: 'tag', regen: 0, pixel: 16, fokus: 1 },
  { name: 'nah-jana', ansicht: 'figuren', zeit: 'tag', regen: 0, pixel: 16, fokus: 2 },
  { name: 'nah-hein', ansicht: 'figuren', zeit: 'tag', regen: 0, pixel: 16, fokus: 4 },
  { name: 'nah-kerim', ansicht: 'figuren', zeit: 'tag', regen: 0, pixel: 16, fokus: 6 },
  { name: 'figuren-tag', ansicht: 'figuren', zeit: 'tag', regen: 0, pixel: 16 },
  { name: 'ueberblick-daemmerung', ansicht: 'ueberblick', zeit: 'daemmerung', regen: 0, pixel: 16 },
  { name: 'ueberblick-nacht', ansicht: 'ueberblick', zeit: 'nacht', regen: 0, pixel: 16 },
  // Leben auf der Straße (life/): Passanten, Szenen, Verkehr, Stadtbahn, Tauben, zu einem festen Zeitpunkt angehalten.
  { name: 'leben-platz-tag', ansicht: 'platz', zeit: 'tag', regen: 0, pixel: 16, zeitpunkt: 95 },
  { name: 'leben-buedchen-nacht', ansicht: 'buedchen', zeit: 'nacht', regen: 0, pixel: 16, zeitpunkt: 60 },
  { name: 'leben-ring-tag', ansicht: 'ring', zeit: 'tag', regen: 0, pixel: 16, zeitpunkt: 30 },
  { name: 'leben-kreisel-daemmerung', ansicht: 'kreisel', zeit: 'daemmerung', regen: 0, pixel: 16, zeitpunkt: 70 },
  { name: 'leben-platz-regen', ansicht: 'platz', zeit: 'nacht', regen: 1, pixel: 16, zeitpunkt: 40 },
];

function option(name, fallback) {
  const hit = process.argv.find((arg) => arg.startsWith(`--${name}=`));
  return hit ? hit.slice(name.length + 3) : fallback;
}

const out = resolve(option('out', 'docs/3d/stil'));
const only = option('nur', '').split(',').filter(Boolean);
const [width, height] = option('groesse', '1600x900').split('x').map(Number);
const frames = Number(option('bilder', '4'));
const shots = SHOTS.filter((shot) => only.length === 0 || only.some((prefix) => shot.name.startsWith(prefix)));
if (shots.length === 0) {
  console.error(`Kein Bild passt zu --nur=${only.join(',')}. Namen: ${SHOTS.map((shot) => shot.name).join(', ')}`);
  process.exit(1);
}

mkdirSync(out, { recursive: true });
const { server, base } = await startServer(5196);
const browser = await launchBrowser();
let failed = 0;
try {
  const context = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: 1 });
  for (const shot of shots) {
    const page = await context.newPage();
    if (shot.size) await page.setViewportSize({ width: shot.size[0], height: shot.size[1] });
    const errors = [];
    page.on('pageerror', (error) => errors.push(String(error)));
    page.on('console', (message) => {
      if (message.type() === 'error') errors.push(message.text());
    });
    const query = new URLSearchParams({
      ansicht: shot.ansicht,
      zeit: shot.zeit,
      regen: String(shot.regen),
      pixel: String(shot.pixel),
      ui: '0',
    });
    if (shot.fokus !== undefined) {
      query.set('fokus', String(shot.fokus));
      query.set('namen', '0');
    }
    // Die Anzeige ist nur auf den Bildern an, die sie zeigen sollen.
    query.set('anzeige', String(shot.anzeige ?? 0));
    for (const key of [
      'seite',
      'gehen',
      'solo',
      'abstand',
      'hoehe',
      'geste',
      'haende',
      'hinweis',
      'blick',
      'gruppe',
      'rueck',
      'stimmung',
      'leben',
      'zeitpunkt',
    ])
      if (shot[key] !== undefined) query.set(key, String(shot[key]));
    // Leben auf der Straße: auf Bildern der Figuren aus (ruhiger Hintergrund), sonst an und zu einem festen Zeitpunkt.
    const figureShot = shot.fokus !== undefined || ['vielfalt', 'gang', 'figuren'].includes(shot.ansicht);
    if (shot.leben === undefined && figureShot) query.set('leben', '0');
    else if (shot.zeitpunkt === undefined) query.set('zeitpunkt', '45');
    const started = Date.now();
    await page.goto(`${base}3d/?${query}`, { waitUntil: 'load', timeout: 120_000 });
    try {
      await page.waitForFunction(
        (count) =>
          (window.kiezLab?.lab.frames ?? 0) >= count &&
          window.kiezLab.lab.peopleReady &&
          window.kiezLab.lab.lifeReady !== false,
        frames,
        {
          timeout: 240_000,
          polling: 250,
        },
      );
      // Ein paar Bilder nach dem Laden der Figuren, damit ihre Haltung und die Schilder stehen.
      await page.evaluate(
        (count) =>
          new Promise((done) => {
            const start = window.kiezLab.lab.frames;
            const check = () =>
              window.kiezLab.lab.frames >= start + count ? done(true) : requestAnimationFrame(check);
            check();
          }),
        frames,
      );
      const stats = await page.evaluate((punch) => {
        const lab = window.kiezLab;
        lab.stage.stop();
        // schlag: ein Bild auf dem Höhepunkt des Schlags (die halbe Dauer ist vorbei).
        if (punch) {
          lab.hands.punch();
          lab.stage.renderOnce(0.14);
        }
        return {
          calls: lab.stage.stats.calls,
          triangles: lab.stage.stats.triangles,
          ...lab.kiez.stats,
          life: lab.life ? { ...lab.life.stats } : null,
        };
      }, Boolean(shot.schlag));
      await page.screenshot({ path: `${out}/${shot.name}.png` });
      const seconds = ((Date.now() - started) / 1000).toFixed(1);
      console.log(
        `${shot.name}.png  (${seconds} s, ${stats.calls} Draw Calls, ${Math.round(stats.triangles / 1000)} Tsd. Dreiecke` +
          (stats.life ? `, ${stats.life.people} Leute, ${stats.life.vehicles + stats.life.trams} Fahrzeuge)` : ')'),
      );
    } catch (error) {
      failed++;
      console.error(`${shot.name}: ${error.message.split('\n')[0]}`);
    }
    if (errors.length > 0) {
      failed++;
      console.error(`${shot.name}: Fehler im Browser:\n  ${[...new Set(errors)].slice(0, 6).join('\n  ')}`);
    }
    await page.close();
  }
} finally {
  await browser.close();
  await server.close();
}
console.log(`${shots.length - failed} von ${shots.length} Bildern nach ${out}`);
process.exit(failed > 0 ? 1 : 0);
