// Misst das Flackern im 3D-Labor: Die Kamera bewegt sich langsam (2 cm Gehen oder 0,3 Grad Drehen je Bild), nach jedem
// Bild liest das Skript die Helligkeit in Kacheln (Standard 16 x 16 Pixel) aus. Flackern ist, wenn eine Kachel von Bild
// zu Bild ausschlägt, obwohl sich die Kamera kaum bewegt. Gemessen wird deshalb die zweite zeitliche Differenz
// |L[t-1] - 2 L[t] + L[t+1]| (gleichmäßiges Wandern von Kanten ergibt wenig, Hin und Her viel).
//
//   node scripts/game3d-flicker.mjs --ausgabe=/tmp/flicker                  Standard: Ubierring, Platz, Seitenstraße
//   node scripts/game3d-flicker.mjs --szenen=gasse,ring --zeit=nacht --regen=1 --leben=0 --bewegung=drehen --bilder=40
//   node scripts/game3d-flicker.mjs --bewegung=still --dt=0.05 --bilder=40    Kamera steht, Zeit läuft (Fenster, Lichter)
//   Der erste Lauf einer Szene läuft die Hauskacheln und Schatten noch ein: einen Lauf `warm` vorneweg stellen und nicht werten.
//   Optionen: --schritt=0.02 (Meter je Bild beim Gehen) --winkel=0.3 (Grad je Bild beim Drehen) --warm=10 (Bilder zum Einlaufen)
//   node scripts/game3d-flicker.mjs --laeufe=normal,bloom:bloom,env:env     mehrere Läufe je Szene (Name:Schalter+Schalter)
//
// Schalter für Läufe (alles schaltet nur aus, danach wird zurückgestellt): bloom (Bloom aus), env (keine Himmelsspiegelung),
// lichter (keine echten Punktlichter), schatten (Schattenkarte aus), msaa (nur zur Anzeige; nicht umschaltbar), korn (kein Korn),
// regen (Regen aus), glas (Glas der Möbel aus), moebel (alle Möbel aus). Zusätzlich liefert das Skript je Lauf die Kennzahlen: Mittel, 99 %, 99,9 % und Maximum der zweiten
// Differenz über alle Kacheln und Bilder, den Anteil der Kacheln über der Schwelle (--schwelle=4 Helligkeitsstufen) und die
// mittlere Bildzeit. Je Lauf entsteht eine Heatmap (größter Zickzack je Kachel über dem letzten Bild) und das Ergebnis
// als JSON in --ausgabe. Die Kennzahl „Spitze" ist das 99,9-Prozent-Quantil der zweiten Differenz, „Zickzack" das der kleineren von zwei
// aufeinanderfolgenden Änderungen mit wechselndem Vorzeichen (nur Hin und Her, kein gleichmäßiges Wandern).
//
// Ohne Grafikkarte rechnet der Browser in Software (SwiftShader): Bildzeiten sind nur im Vergleich aussagekräftig, und
// manche Muster (Treiber, Anisotropie, Hardware-MSAA) sehen auf einer echten Grafikkarte anders aus.

import { mkdirSync, writeFileSync } from 'node:fs';
import { launchBrowser, startServer } from './browser.mjs';

function option(name, fallback) {
  const hit = process.argv.find((arg) => arg.startsWith(`--${name}=`));
  return hit ? hit.slice(name.length + 3) : fallback;
}
const out = option('ausgabe', '/tmp/flicker');
const scenes = option('szenen', 'ring,platz,gasse').split(',');
const mood = option('zeit', 'nacht');
const rain = option('regen', '0');
const life = option('leben', '1');
const motion = option('bewegung', 'gehen');
const frames = Number(option('bilder', '40'));
const step = Number(option('schritt', '0.02'));
const turn = Number(option('winkel', '0.3'));
const dt = Number(option('dt', String(1 / 60)));
const warm = Number(option('warm', '10'));
const [width, height] = option('groesse', '1280x800').split('x').map(Number);
const tile = Number(option('kachel', '16'));
const threshold = Number(option('schwelle', '4'));
const runs = option('laeufe', 'normal')
  .split(',')
  .map((entry) => {
    const [name, toggles = ''] = entry.split(':');
    return { name, toggles: toggles.split('+').filter(Boolean) };
  });
const extra = option('query', '');
mkdirSync(out, { recursive: true });

// Kamerastände (Auge, Ziel) der Szenen; gleiche Stellen wie die Ansichten des Labors.
const SCENES = {
  gasse: { eye: [-58, -112.5, 1.7], target: [-140, -137, 4] },
  ring: { eye: [24, -84, 1.7], target: [150, -60, 4] },
  platz: { eye: [-6.5, -57, 1.7], target: [-17.5, 6, 9] },
  kreisel: { eye: [-14, -112, 1.7], target: [5, -60, 6] },
  buedchen: { eye: [-7, -39, 1.7], target: [10.5, -25, 2.4] },
  torburg: { eye: [-4, -15, 1.7], target: [-17.5, 5, 12.5] },
};

const { server, base } = await startServer(5199);
const browser = await launchBrowser();
const results = [];
try {
  const context = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: 1 });
  for (const sceneName of scenes) {
    const scene =
      SCENES[sceneName] ??
      (() => {
        const [eye, target] = sceneName.split('>').map((part) => part.split('/').map(Number));
        return { eye, target };
      })();
    const page = await context.newPage();
    page.on('pageerror', (e) => console.error('Fehler:', String(e)));
    const zeit = { nacht: 'nacht', abend: 'daemmerung', tag: 'tag' }[mood] ?? mood;
    await page.goto(
      `${base}3d/?ui=0&anzeige=0&namen=0&frei=1&zeit=${zeit}&regen=${rain}&leben=${life}${extra ? `&${extra}` : ''}`,
      { waitUntil: 'load', timeout: 180000 },
    );
    await page.waitForFunction(() => (window.kiezLab?.lab.frames ?? 0) >= 4 && window.kiezLab.lab.peopleReady, null, {
      timeout: 300000,
      polling: 250,
    });
    if (life !== '0') {
      await page.waitForFunction(() => window.kiezLab.lab.lifeReady, null, { timeout: 120000, polling: 250 });
    }
    await page.evaluate(() => window.kiezLab.stage.stop());
    for (const run of runs) {
      const t0 = Date.now();
      const data = await page.evaluate(
        async ({ eye, target, frames, tile, motion, toggles, warm, dt, step, turn }) => {
          const lab = window.kiezLab;
          const { stage } = lab;
          const undo = [];
          const bloomPass = stage.composer?.passes?.find((p) => p.constructor.name === 'UnrealBloomPass');
          for (const name of toggles) {
            if (name === 'bloom') {
              const old = bloomPass.enabled;
              bloomPass.enabled = false;
              undo.push(() => {
                bloomPass.enabled = old;
              });
            } else if (name === 'env') {
              const old = stage.scene.environment;
              stage.scene.environment = null;
              stage.scene.traverse((o) => {
                if (o.material) for (const m of [].concat(o.material)) m.needsUpdate = true;
              });
              undo.push(() => {
                stage.scene.environment = old;
                stage.scene.traverse((o) => {
                  if (o.material) for (const m of [].concat(o.material)) m.needsUpdate = true;
                });
              });
            } else if (name === 'lichter') {
              const lights = [];
              stage.scene.traverse((o) => {
                if (o.isPointLight || o.isSpotLight) lights.push(o);
              });
              const old = lights.map((l) => l.visible);
              for (const l of lights) l.visible = false;
              undo.push(() => {
                lights.forEach((l, i) => {
                  l.visible = old[i];
                });
              });
            } else if (name === 'schatten') {
              stage.renderer.shadowMap.enabled = false;
              undo.push(() => {
                stage.renderer.shadowMap.enabled = true;
              });
            } else if (name === 'korn') {
              const grade = stage.composer?.passes?.find((p) => p.uniforms?.time && p.material?.name !== 'x');
              if (grade)
                grade.material.fragmentShader = grade.material.fragmentShader.replace(/\* \(1\.6 \/ 255\.0\)/, '* 0.0');
              if (grade) grade.material.needsUpdate = true;
            } else if (name === 'glas' || name === 'moebel') {
              // Glasflächen der Möbel bzw. alle Möbel ausblenden (Z-Fighting und Spiegelung eingrenzen).
              const hidden = [];
              stage.scene.traverse((o) => {
                if (o.visible && o.name.startsWith('furniture-') && (name === 'moebel' || o.name.endsWith('-glass')))
                  hidden.push(o);
              });
              for (const o of hidden) o.visible = false;
              undo.push(() => {
                for (const o of hidden) o.visible = true;
              });
            } else if (name === 'regen') {
              lab.set({ rain: false });
              undo.push(() => lab.set({ rain: true }));
            }
          }
          const dirX = target[0] - eye[0];
          const dirY = target[1] - eye[1];
          const len = Math.hypot(dirX, dirY);
          const ux = dirX / len;
          const uy = dirY / len;
          const canvas = stage.renderer.domElement;
          const w = canvas.width;
          const h = canvas.height;
          const copy = document.createElement('canvas');
          copy.width = w;
          copy.height = h;
          const ctx = copy.getContext('2d', { willReadFrequently: true });
          const tx = Math.ceil(w / tile);
          const ty = Math.ceil(h / tile);
          const series = [];
          // Einlaufen: Hauskacheln, Schatten und Übergänge sollen vor der Messung fertig sein.
          lab.player.lookFrom(eye, target, true);
          for (let i = 0; i < warm; i++) stage.renderOnce(1 / 60);
          let last = null;
          let msTotal = 0;
          for (let i = 0; i < frames; i++) {
            let e = eye;
            let t = target;
            if (motion === 'gehen') {
              e = [eye[0] + ux * step * i, eye[1] + uy * step * i, eye[2]];
              t = [target[0] + ux * step * i, target[1] + uy * step * i, target[2]];
            } else if (motion === 'drehen') {
              const a = (turn * i * Math.PI) / 180;
              const rx = dirX * Math.cos(a) - dirY * Math.sin(a);
              const ry = dirX * Math.sin(a) + dirY * Math.cos(a);
              t = [eye[0] + rx, eye[1] + ry, target[2]];
            }
            // bewegung=still: Kamera steht, nur die Zeit läuft (--dt=0.05 für zeitliches Flackern wie Fernseher und Lichter).
            lab.player.lookFrom(e, t, true);
            const before = performance.now();
            stage.renderOnce(dt);
            ctx.drawImage(canvas, 0, 0);
            msTotal += performance.now() - before;
            const px = ctx.getImageData(0, 0, w, h).data;
            const mean = new Float32Array(tx * ty);
            const count = new Float32Array(tx * ty);
            for (let y = 0; y < h; y++) {
              const row = Math.floor(y / tile) * tx;
              for (let x = 0; x < w; x++) {
                const o = (y * w + x) * 4;
                const luma = 0.2126 * px[o] + 0.7152 * px[o + 1] + 0.0722 * px[o + 2];
                const k = row + Math.floor(x / tile);
                mean[k] += luma;
                count[k]++;
              }
            }
            for (let k = 0; k < mean.length; k++) mean[k] /= count[k];
            series.push(mean);
            if (i === frames - 1) last = copy.toDataURL('image/png');
          }
          for (const fn of undo.reverse()) fn();
          // Zweite zeitliche Differenz je Kachel und Bild.
          const d2 = [];
          const zig = [];
          const worst = new Float32Array(tx * ty);
          const worstZig = new Float32Array(tx * ty);
          for (let i = 1; i < series.length - 1; i++) {
            for (let k = 0; k < tx * ty; k++) {
              const v = Math.abs(series[i - 1][k] - 2 * series[i][k] + series[i + 1][k]);
              d2.push(v);
              if (v > worst[k]) worst[k] = v;
              // Zickzack: Es geht hoch und gleich wieder runter (oder umgekehrt). Gleichmäßiges Wandern zählt nicht.
              const a = series[i][k] - series[i - 1][k];
              const b = series[i + 1][k] - series[i][k];
              const z = a * b < 0 ? Math.min(Math.abs(a), Math.abs(b)) : 0;
              zig.push(z);
              if (z > worstZig[k]) worstZig[k] = z;
            }
          }
          // Verlauf der auffälligsten Kachel (zum Nachsehen, ob es hin und her springt oder gleichmäßig wandert).
          let worstTile = 0;
          for (let k = 1; k < worstZig.length; k++) if (worstZig[k] > worstZig[worstTile]) worstTile = k;
          const worstSeries = series.map((frame) => Math.round(frame[worstTile] * 10) / 10);
          return {
            d2: Array.from(d2),
            zig,
            worst: Array.from(worstZig),
            tx,
            ty,
            last,
            msPerFrame: msTotal / frames,
            worstTile: [worstTile % tx, Math.floor(worstTile / tx)],
            worstSeries,
          };
        },
        { eye: scene.eye, target: scene.target, frames, tile, motion, toggles: run.toggles, warm, dt, step, turn },
      );
      const sorted = Float32Array.from(data.d2).sort();
      const q = (p) => sorted[Math.min(sorted.length - 1, Math.floor(p * sorted.length))];
      const mean = sorted.reduce((a, b) => a + b, 0) / sorted.length;
      const zigSorted = Float32Array.from(data.zig).sort();
      const zq = (p) => zigSorted[Math.min(zigSorted.length - 1, Math.floor(p * zigSorted.length))];
      const over = sorted.filter((v) => v > threshold).length / sorted.length;
      const row = {
        szene: sceneName,
        lauf: run.name,
        mittel: +mean.toFixed(3),
        p99: +q(0.99).toFixed(2),
        spitze: +q(0.999).toFixed(2),
        max: +sorted[sorted.length - 1].toFixed(1),
        zickzackSpitze: +zq(0.999).toFixed(2),
        zickzackMax: +zigSorted[zigSorted.length - 1].toFixed(1),
        anteilUeberSchwelle: +(over * 100).toFixed(3),
        msProBild: Math.round(data.msPerFrame),
        schlimmsteKachel: data.worstTile,
        verlauf: data.worstSeries,
      };
      results.push(row);
      console.log(
        `${sceneName.padEnd(8)} ${run.name.padEnd(10)} mittel ${row.mittel} · p99 ${row.p99} · Spitze(99,9%) ${row.spitze} · max ${row.max} · Zickzack(99,9%) ${row.zickzackSpitze} · >${threshold}: ${row.anteilUeberSchwelle}% · ${row.msProBild} ms/Bild (${((Date.now() - t0) / 1000).toFixed(0)} s)`,
      );
      // Heatmap: letztes Bild abgedunkelt, darüber der größte Zickzack je Kachel (Rot, 8 Stufen = voll).
      const heat = await page.evaluate(
        async ({ last, worst, tx, ty, tile }) => {
          const img = new Image();
          img.src = last;
          await img.decode();
          const c = document.createElement('canvas');
          c.width = img.width;
          c.height = img.height;
          const g = c.getContext('2d');
          g.drawImage(img, 0, 0);
          g.fillStyle = 'rgba(0,0,0,0.55)';
          g.fillRect(0, 0, c.width, c.height);
          for (let y = 0; y < ty; y++) {
            for (let x = 0; x < tx; x++) {
              const v = Math.min(1, worst[y * tx + x] / 8);
              if (v < 0.04) continue;
              g.fillStyle = `rgba(255,${Math.round(220 * (1 - v))},0,${0.25 + 0.7 * v})`;
              g.fillRect(x * tile, y * tile, tile, tile);
            }
          }
          return c.toDataURL('image/png');
        },
        { last: data.last, worst: data.worst, tx: data.tx, ty: data.ty, tile },
      );
      writeFileSync(`${out}/${sceneName}-${run.name}-heat.png`, Buffer.from(heat.split(',')[1], 'base64'));
      writeFileSync(`${out}/${sceneName}-${run.name}-last.png`, Buffer.from(data.last.split(',')[1], 'base64'));
    }
    await page.close();
  }
  writeFileSync(`${out}/ergebnis.json`, JSON.stringify(results, null, 1));
} finally {
  await browser.close();
  server.close();
}
