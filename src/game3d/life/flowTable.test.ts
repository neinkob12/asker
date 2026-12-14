// Messschleife: FLOW_TABLE=1 (optional FLOW_KEYS=a,b FLOW_SECONDS=600) gibt je Schlüssel eine Zeile aus.
import { describe, it } from 'vitest';
import { runFlow } from './flowHarness';

const keys = (process.env.FLOW_KEYS ?? 'flow,zwei,drei').split(',');
describe.skipIf(!process.env.FLOW_TABLE)('Messtabelle', () => {
  for (const key of keys) {
    it(key, () => {
      const t0 = Date.now();
      const r = runFlow({
        key,
        seconds: Number(process.env.FLOW_SECONDS ?? 600),
        dummies: Boolean(process.env.FLOW_DUMMIES),
        cars: process.env.FLOW_CARS ? Number(process.env.FLOW_CARS) : undefined,
        bikes: process.env.FLOW_BIKES ? Number(process.env.FLOW_BIKES) : undefined,
      });
      const ov = [...r.overlaps].map(([k, n]) => `${k}:${n}`).join(' ') || '0';
      console.log(
        `TABLE ${key} | overlaps ${ov} | stand ${(r.standing * 100).toFixed(0)}% | idle ${r.longestIdle.toFixed(0)} | >60 ${r.idleOver60} | tramHeld ${r.tramHeld.toFixed(0)} (max ${r.tramHeldMax.toFixed(0)}) | removed ${r.removed} | trains ${r.trains} | veh ${r.traffic.vehicles.length + r.traffic.buses.length} | worst ${r.worstAt} | mean ${r.meanVehicles.toFixed(1)} | ${((Date.now() - t0) / 1000).toFixed(0)}s`,
      );
      if (process.env.FLOW_WHY)
        console.log(
          'WHY',
          key,
          [...r.stuckWhy]
            .sort((a, b) => b[1] - a[1])
            .slice(0, 8)
            .map(([k, n]) => `${k}:${n}`)
            .join(' | '),
        );
      if (process.env.FLOW_WHY)
        console.log(
          'TRAMWHY',
          key,
          [...r.tramWhy]
            .sort((a, b) => b[1] - a[1])
            .slice(0, 6)
            .map(([k, n]) => `${k}:${n.toFixed(0)}`)
            .join(' | '),
        );
      if (process.env.FLOW_WHY)
        console.log(
          'ROOT',
          key,
          [...r.rootWhy]
            .sort((a, b) => b[1] - a[1])
            .slice(0, 10)
            .map(([k, n]) => `${k}:${n}`)
            .join(' | '),
        );
    }, 600000);
  }
});
