// Misst, wie flüssig das 3D-Labor läuft (Auftrag „Flüssigkeit“): fährt die Kamera in einer Kamerafahrt über den Platz und
// den Ubierring entlang, sammelt die Bildzeiten (Median, 95 %, 99 %, längstes Bild, Bilder über 33 ms) und prüft die
// Bewegung der Fahrzeuge zwischen Bildern: Drehrate (Kurven weich?), Tempo pro Bild (gleichmäßig?) und Sprünge.
//
//   node scripts/game3d-frames.mjs                    Standard: 30 s Kamerafahrt, 640x360
//   node scripts/game3d-frames.mjs --dauer=60 --groesse=960x540 --zeit=tag --jitter=1 (schwankende Bildzeiten) --profil=1 (CPU-Profil) --url=http://localhost:5173/3d/
//
// Ohne Grafikkarte rechnet der Browser in Software: Die Bildzeiten sind dann hoch (nur Ausreißer und Sprünge zählen).
// Mit --url wird ein schon laufender Server genutzt (etwa ein zweiter Stand zum Vergleich), sonst startet das Skript einen.

import { launchBrowser, startServer } from './browser.mjs';

function option(name, fallback) {
  const hit = process.argv.find((arg) => arg.startsWith(`--${name}=`));
  return hit ? hit.slice(name.length + 3) : fallback;
}
const seconds = Number(option('dauer', '30'));
const [width, height] = option('groesse', '640x360').split('x').map(Number);
const mood = option('zeit', 'tag');
const url = option('url', '');
const profile = option('profil', '0') === '1';
const jitter = option('jitter', '0') === '1';

let server = null;
let base = url;
if (!url) {
  const started = await startServer(5197);
  server = started.server;
  base = `${started.base}3d/`;
}
const browser = await launchBrowser();
try {
  const page = await browser.newPage({ viewport: { width, height } });
  const errors = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  await page.goto(`${base}?ansicht=platz&zeit=${mood}&regen=0&ui=0&anzeige=0`, {
    waitUntil: 'commit',
    timeout: 120000,
  });
  await page.waitForFunction(() => window.kiezLab?.lab?.lifeReady && window.kiezLab.lab.frames > 5, null, {
    timeout: 240000,
  });

  const cdp = profile ? await page.context().newCDPSession(page) : null;
  if (cdp) {
    await cdp.send('Profiler.enable');
    await cdp.send('Profiler.setSamplingInterval', { interval: 200 });
    await cdp.send('Profiler.start');
  }
  const result = await page.evaluate(
    async ({ duration, jitter }) => {
      const { stage, player, life, kiez } = window.kiezLab;
      // JavaScript-Zeit je Baustein und Bild (das Zeichnen der Software-GPU ist hier nicht interessant).
      const parts = { kiez: [], leben: [] };
      const cur = { kiez: 0, leben: 0 };
      const wrap = (obj, name, key) => {
        const original = obj.update.bind(obj);
        obj.update = (...args) => {
          const t = performance.now();
          const r = original(...args);
          cur[key] += performance.now() - t;
          return r;
        };
      };
      wrap(kiez, 'update', 'kiez');
      wrap(life, 'update', 'leben');
      // Kamerafahrt: Wegpunkte (x, y) in Daten-Koordinaten, 5 m/s, Blick nach vorn.
      const route = [
        [-6.5, -57],
        [-6.5, -75],
        [28, -80.5],
        [90, -62],
        [150, -48],
        [90, -62],
        [28, -80.5],
        [-6.5, -75],
      ];
      const legs = [];
      let total = 0;
      for (let i = 1; i < route.length; i++) {
        const len = Math.hypot(route[i][0] - route[i - 1][0], route[i][1] - route[i - 1][1]);
        legs.push({ from: route[i - 1], to: route[i], len, start: total });
        total += len;
      }
      const placeAt = (d) => {
        const m = d % total;
        const leg = legs.find((l) => m >= l.start && m <= l.start + l.len) ?? legs[0];
        const f = (m - leg.start) / leg.len;
        const x = leg.from[0] + (leg.to[0] - leg.from[0]) * f;
        const y = leg.from[1] + (leg.to[1] - leg.from[1]) * f;
        const dx = (leg.to[0] - leg.from[0]) / leg.len;
        const dy = (leg.to[1] - leg.from[1]) / leg.len;
        return { x, y, tx: x + dx * 20, ty: y + dy * 20 };
      };

      const vehicleMeshes = [];
      life.group.traverse((o) => {
        if (o.isInstancedMesh && o.paint && o.state) vehicleMeshes.push(o);
      });
      const snapshot = () => {
        const out = [];
        for (const mesh of vehicleMeshes) {
          const a = mesh.instanceMatrix.array;
          for (let i = 0; i < mesh.count; i++) {
            const o = i * 16;
            out.push({ x: a[o + 12], z: a[o + 14], yaw: Math.atan2(-a[o + 2], a[o]), y: a[o + 13], mesh: mesh.id });
          }
        }
        return out;
      };

      const times = [];
      const updates = [];
      const yawSteps = [];
      const yawRates = [];
      const speeds = [];
      const speedJitter = [];
      const accels = [];
      const lifts = [];
      let prevSnap = null;
      let dist = 0;
      let elapsed = 0;
      // Zufall nur für die Bildzeiten (fester Startwert), nicht für das Spiel.
      let seed = 12345;
      const random = () => {
        seed = (seed * 1664525 + 1013904223) >>> 0;
        return seed / 4294967296;
      };
      stage.stop();
      while (elapsed < duration) {
        // Virtuelle Zeit: feste 60 Bilder/s oder (jitter) schwankende Bildzeiten zwischen 8 und 28 ms.
        const dt = jitter ? 0.008 + random() * 0.02 : 1 / 60;
        elapsed += dt;
        dist += dt * 5;
        const p = placeAt(dist);
        player.lookFrom([p.x, p.y, 1.7], [p.tx, p.ty, 1.7], true);
        const t0 = performance.now();
        stage.renderOnce(dt);
        const total = performance.now() - t0;
        times.push(total);
        for (const key of Object.keys(cur)) {
          parts[key].push(cur[key]);
          cur[key] = 0;
        }
        // Was nicht im Zeichnen der GPU/Software steckt, ist Rechnen in JavaScript (Simulation, Bau, Aufräumen).
        updates.push(Math.max(0, total - stage.stats.frameMs));
        const snap = snapshot();
        if (prevSnap) {
          snap.forEach((cur) => {
            let best = null;
            let bd = 1.5;
            for (const q of prevSnap) {
              const d = Math.hypot(q.x - cur.x, q.z - cur.z);
              if (d < bd) {
                bd = d;
                best = q;
              }
            }
            if (!best) return;
            const speed = bd / dt;
            let dyaw = cur.yaw - best.yaw;
            while (dyaw > Math.PI) dyaw -= 2 * Math.PI;
            while (dyaw < -Math.PI) dyaw += 2 * Math.PI;
            // Falsche Paare (neues Fahrzeug neben einem alten) fallen an der Drehung auf.
            if (Math.abs(dyaw) > 2) return;
            speeds.push(speed);
            yawSteps.push(Math.abs(dyaw));
            if (speed > 1) yawRates.push(Math.abs(dyaw) / dt);
            lifts.push(cur.y);
            // Tempo-Sprung gegenüber dem Vorbild (nur fahrend): Beschleunigung aus zwei Bildern.
            if (best.speed !== undefined) {
              accels.push(Math.abs(speed - best.speed) / dt);
              if (best.speed > 1) speedJitter.push(Math.abs(speed - best.speed) / best.speed);
            }
            cur.speed = speed;
          });
        }
        prevSnap = snap;
      }
      return { times, parts, updates, speedJitter, yawSteps, yawRates, speeds, accels, lifts, elapsed };
    },
    { duration: seconds, jitter },
  );

  if (cdp) {
    const { profile: cpu } = await cdp.send('Profiler.stop');
    const self = new Map();
    const byId = new Map(cpu.nodes.map((n) => [n.id, n]));
    cpu.samples.forEach((id, i) => {
      const f = byId.get(id).callFrame;
      const key = `${f.functionName || '(anonym)'} ${f.url.split('/').slice(-2).join('/')}:${f.lineNumber}`;
      self.set(key, (self.get(key) ?? 0) + (cpu.timeDeltas[i] ?? 0));
    });
    const top = [...self].sort((a, b) => b[1] - a[1]).slice(0, 18);
    console.log('Profil (Eigenzeit, ms):');
    for (const [name, us] of top) console.log(`  ${(us / 1000).toFixed(0).padStart(6)}  ${name}`);
  }
  const q = (arr, p) => {
    if (arr.length === 0) return 0;
    const s = [...arr].sort((a, b) => a - b);
    return s[Math.min(s.length - 1, Math.floor(p * s.length))];
  };
  const t = result.times.slice(3);
  console.log(`Bilder: ${t.length}, Fahrzeug-Messpunkte: ${result.speeds.length}`);
  for (const [name, list] of Object.entries(result.parts)) {
    const l = list.slice(3);
    console.log(
      `JS-Zeit ${name.padEnd(5)} ms: Median ${q(l, 0.5).toFixed(2)}, 99 % ${q(l, 0.99).toFixed(1)}, längstes ${Math.max(...l).toFixed(1)}, über 4 ms: ${l.filter((x) => x > 4).length}, über 16 ms: ${l.filter((x) => x > 16).length}`,
    );
  }
  const u = result.updates.slice(3);
  console.log(
    `Rechenzeit je Bild ms (ohne Zeichnen): Median ${q(u, 0.5).toFixed(1)}, 95 % ${q(u, 0.95).toFixed(1)}, 99 % ${q(u, 0.99).toFixed(1)}, ` +
      `längstes ${Math.max(...u).toFixed(1)}, über 8 ms: ${u.filter((x) => x > 8).length}, über 20 ms: ${u.filter((x) => x > 20).length}`,
  );
  console.log(
    `Tempo-Schwankung zwischen Bildern (relativ): 99 % ${q(result.speedJitter, 0.99).toFixed(3)}, größte ${Math.max(0, ...result.speedJitter).toFixed(2)}`,
  );
  console.log(
    `Bildzeit ms: Median ${q(t, 0.5).toFixed(1)}, 95 % ${q(t, 0.95).toFixed(1)}, 99 % ${q(t, 0.99).toFixed(1)}, ` +
      `längstes ${Math.max(...t).toFixed(1)}, über 33 ms: ${t.filter((x) => x > 33).length}, über 100 ms: ${t.filter((x) => x > 100).length}`,
  );
  console.log(
    `Drehung der Fahrzeuge je Bild (Grad): 99 % ${((q(result.yawSteps, 0.99) * 180) / Math.PI).toFixed(2)}, 99,9 % ${((q(result.yawSteps, 0.999) * 180) / Math.PI).toFixed(2)}, ` +
      `größte ${((Math.max(0, ...result.yawSteps) * 180) / Math.PI).toFixed(1)}`,
  );
  console.log(
    `Drehrate (Grad/s, nur fahrend): 99 % ${((q(result.yawRates, 0.99) * 180) / Math.PI).toFixed(0)}, 99,9 % ${((q(result.yawRates, 0.999) * 180) / Math.PI).toFixed(0)}, ` +
      `größte ${((Math.max(0, ...result.yawRates) * 180) / Math.PI).toFixed(0)}`,
  );
  console.log(
    `Tempo m/s: Median ${q(result.speeds, 0.5).toFixed(2)}, größtes ${Math.max(0, ...result.speeds).toFixed(2)}; ` +
      `Beschleunigung m/s²: 99 % ${q(result.accels, 0.99).toFixed(1)}, 99,9 % ${q(result.accels, 0.999).toFixed(1)}, größte ${Math.max(0, ...result.accels).toFixed(1)}`,
  );
  console.log(
    `Höhe der Fahrzeuge (m): kleinste ${Math.min(...result.lifts).toFixed(3)}, größte ${Math.max(...result.lifts).toFixed(3)}`,
  );
  if (errors.length) console.log('Fehler im Browser:', errors.slice(0, 3));
} finally {
  await browser.close();
  await server?.close();
}
