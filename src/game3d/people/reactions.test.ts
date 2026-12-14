import { describe, expect, it } from 'vitest';
import type { PunchKind as AttackKind } from './clips';
import {
  ATTACK_DAMAGE,
  alarm,
  attackLands,
  chooseFall,
  DEATH_TRAUMA,
  FIGHT_SHARES,
  hitPose,
  isAttacking,
  isDead,
  isDown,
  KILL_FORCE,
  newReaction,
  POISE_REGEN,
  type ReactionState,
  stepReaction,
  strike,
  TIMING,
  temperOf,
} from './reactions';

/** Findet einen Schlüssel mit dem gewünschten Wesen (die Würfel sind fest). */
function keyWith(temper: 'coward' | 'steady' | 'tough'): string {
  for (let i = 0; i < 500; i++) if (temperOf(`probe:${i}`) === temper) return `probe:${i}`;
  throw new Error('kein Schlüssel');
}
const run = (state: ReactionState, seconds: number, input = {}, dt = 0.05) => {
  let frame = stepReaction(state, 0, input);
  for (let t = 0; t < seconds; t += dt) frame = stepReaction(state, dt, input);
  return frame;
};
const hit = (
  state: ReactionState,
  force: number,
  zone: 'head' | 'body' = 'body',
  source: 'fist' | 'vehicle' = 'fist',
) => strike(state, { dirX: 0, dirY: 1, force, zone, source });

describe('Wesen aus dem Schlüssel', () => {
  it('ist fest und verteilt sich auf alle drei', () => {
    expect(temperOf('a')).toBe(temperOf('a'));
    const seen = new Set(Array.from({ length: 80 }, (_, i) => temperOf(`k${i}`)));
    expect(seen.size).toBe(3);
  });
  it('Gesundheit ist fest und hängt vom Wesen ab', () => {
    const a = newReaction(keyWith('tough'), true);
    const b = newReaction(keyWith('coward'), true);
    expect(newReaction(keyWith('tough'), true).maxHealth).toBe(a.maxHealth);
    expect(a.maxHealth).toBeGreaterThan(b.maxHealth);
  });
});

describe('Treffer', () => {
  it('ein leichter Schlag lässt taumeln, mit Rückstoß, der abklingt', () => {
    const state = newReaction(keyWith('steady'), true);
    expect(hit(state, 0.3).outcome).toBe('stagger');
    expect(state.phase).toBe('stagger');
    const first = stepReaction(state, 0.05);
    expect(first.gesture).toBe('hit');
    expect(first.frozen).toBe(true);
    expect(first.knockSpeed).toBeGreaterThan(0.8);
    const late = run(state, 0.4);
    expect(late.knockSpeed).toBeLessThan(first.knockSpeed);
  });
  it('ein schwerer Schlag wirft jeden um, aber nicht jeden bewusstlos', () => {
    const state = newReaction(keyWith('tough'), true);
    const result = hit(state, 0.62, 'head');
    expect(['fall', 'ko']).toContain(result.outcome);
    expect(isDown(state)).toBe(true);
    expect(hit(newReaction(keyWith('tough'), true), 0.62, 'body').outcome).toBe('fall');
  });
  it('mehrere Schläge schlagen bewusstlos, ein Feigling früher als ein Starker', () => {
    const count = (temper: 'coward' | 'tough') => {
      const state = newReaction(keyWith(temper), true);
      let n = 0;
      const knocked = () => (state.phase as string) === 'ko' || (state.phase === 'fall' && state.koPending);
      while (!knocked() && n < 30) {
        hit(state, 0.3, 'head');
        // Zwischendurch wieder stehen, damit nur die Gesundheit zählt.
        if (!knocked()) state.phase = 'idle';
        n++;
      }
      return n;
    };
    expect(count('coward')).toBeLessThan(count('tough'));
    expect(count('tough')).toBeLessThan(12);
  });
  it('bewusstlos liegen bleibt liegen, bis die Zeit um ist, dann kommt die Figur zu sich', () => {
    const state = newReaction(keyWith('steady'), true);
    state.health = 0.05;
    expect(hit(state, 0.3, 'head').outcome).toBe('ko');
    run(state, 0.1, { settled: false });
    run(state, 1, { settled: true });
    expect(state.phase).toBe('ko');
    const frame = stepReaction(state, 0.05, { settled: true });
    expect(frame.shut).toBe(1);
    expect(frame.ragdoll).toBe(true);
    run(state, state.koLie + 0.2, { settled: true });
    expect(state.phase).toBe('rise');
    expect(state.health).toBeGreaterThan(0);
  });
  it('weitere Treffer auf eine Bewusstlose töten sie; Tote bleiben tot', () => {
    const state = newReaction(keyWith('steady'), true);
    state.phase = 'ko';
    let n = 0;
    while (!isDead(state) && n < 20) {
      hit(state, 0.6);
      n++;
    }
    expect(isDead(state)).toBe(true);
    expect(n).toBeLessThanOrEqual(Math.ceil(DEATH_TRAUMA / (0.6 * 0.7)) + 1);
    const frame = run(state, 500, { settled: true });
    expect(isDead(state)).toBe(true);
    expect(frame.shut).toBe(1);
    expect(hit(state, 1).outcome).toBe('none');
  });
  it('Bewusste am Boden sterben nicht von einem leichten Tritt', () => {
    const state = newReaction(keyWith('steady'), true);
    state.phase = 'down';
    for (let i = 0; i < 3; i++) hit(state, 0.3);
    expect(isDead(state)).toBe(false);
  });
  it('Autos: leicht wirft um, schnell schlägt bewusstlos, sehr schnell tötet', () => {
    expect(hit(newReaction(keyWith('tough'), true), 0.4, 'body', 'vehicle').outcome).toBe('fall');
    expect(hit(newReaction(keyWith('tough'), true), 0.85, 'body', 'vehicle').outcome).toBe('ko');
    const dead = newReaction(keyWith('tough'), true);
    expect(hit(dead, KILL_FORCE + 0.05, 'body', 'vehicle').outcome).toBe('dead');
    expect(dead.deadPending).toBe(true);
  });
  it('Überrollen einer Liegenden zählt voll', () => {
    const state = newReaction(keyWith('steady'), true);
    state.phase = 'ko';
    hit(state, 0.55, 'body', 'vehicle');
    hit(state, 0.55, 'body', 'vehicle');
    expect(isDead(state)).toBe(true);
  });
});

describe('Ablauf', () => {
  it('Feigling: taumelt und flieht', () => {
    const state = newReaction(keyWith('coward'), true);
    hit(state, 0.3);
    run(state, TIMING.stagger + 0.6);
    expect(state.phase).toBe('flee');
    expect(stepReaction(state, 0.05).fleeing).toBe(true);
  });
  it('Fall: meldet den Sturz einmal, liegt, steht auf, ist benommen, beruhigt sich mit Miene', () => {
    const state = newReaction(keyWith('steady'), true);
    hit(state, 0.7);
    expect(state.phase).toBe('fall');
    const first = stepReaction(state, 0.05);
    expect(first.events).toContain('fall');
    expect(first.ragdoll).toBe(true);
    expect(stepReaction(state, 0.05).events).not.toContain('fall');
    run(state, 1, { settled: true });
    expect(state.phase).toBe('down');
    let rose = false;
    for (let t = 0; t < 20 && state.phase === 'down'; t += 0.1)
      rose = stepReaction(state, 0.1, { settled: true }).events.includes('rise') || rose;
    expect(rose).toBe(true);
    const rising = stepReaction(state, 0.5, { settled: true });
    expect(rising.rise).toBeGreaterThan(0);
    run(state, TIMING.rise, { settled: true });
    expect(state.phase).toBe('dazed');
    expect(stepReaction(state, 0.05).dazed).toBe(true);
    run(state, TIMING.dazed + 0.1);
    // Nach der Benommenheit: Deckung, Ruhe oder Flucht, aber die Miene bleibt (nicht gleich ruhig).
    expect(['fight', 'calm', 'flee']).toContain(state.phase);
    let moods = 0;
    for (let t = 0; t < 30 && !stepReaction(state, 0.1).done; t += 0.1) if (stepReaction(state, 0).mood) moods++;
    expect(moods).toBeGreaterThan(10);
    expect(run(state, 40).done).toBe(true);
  });
  it('wer zurückschlägt: geht zu, holt sichtbar aus, trifft und schlägt wieder (nicht nur einmal)', () => {
    const s = newReaction(keyWith('tough'), true);
    hit(s, 0.3);
    const lands: AttackKind[] = [];
    const stages: string[] = [];
    let windupSeen = 0;
    for (let t = 0; t < 12; t += 0.02) {
      const f = stepReaction(s, 0.02, { playerDist: t < 0.5 ? 2.2 : 0.85, playerAngle: 0, attackers: 0 });
      if (f.attack) lands.push(f.attack);
      const st = s.fighter?.stage ?? s.phase;
      if (stages[stages.length - 1] !== st) stages.push(st);
      if (s.fighter?.stage === 'windup') windupSeen += 0.02;
    }
    expect(stages.slice(0, 3)).toEqual(['stagger', 'approach', 'ready']);
    expect(lands.length).toBeGreaterThanOrEqual(4);
    // Vor jedem Schlag liegt ein sichtbares Ausholen (mindestens 0,22 s im Schnitt).
    expect(windupSeen / lands.length).toBeGreaterThan(0.22);
  });
  it('Verteilung: etwa 30 % fliehen, 25 % decken und schubsen, 45 % kämpfen', () => {
    const count = { coward: 0, steady: 0, tough: 0 };
    for (let i = 0; i < 2000; i++) count[temperOf(`mix:${i}`)]++;
    expect(count.coward / 2000).toBeCloseTo(FIGHT_SHARES.flee, 1);
    expect(count.steady / 2000).toBeCloseTo(FIGHT_SHARES.cover, 1);
    expect(count.tough / 2000).toBeCloseTo(FIGHT_SHARES.fight, 1);
  });
  it('höchstens zwei Angreifer: mit zwei anderen Angreifern holt sie nicht aus', () => {
    const s = newReaction(keyWith('tough'), true);
    hit(s, 0.3);
    let struck = false;
    for (let t = 0; t < 8; t += 0.02) {
      stepReaction(s, 0.02, { playerDist: 0.85, attackers: 2 });
      if (isAttacking(s)) struck = true;
    }
    expect(struck).toBe(false);
  });
  it('Gegenschlag: Zurückweichen, Seitwärts und Blocken entgehen ihm', () => {
    expect(attackLands('jab', { dist: 0.8, angle: 0.1, blocking: false })).toBe('hit');
    expect(attackLands('jab', { dist: 1.5, angle: 0.1, blocking: false })).toBe('miss');
    expect(attackLands('cross', { dist: 0.8, angle: 0.9, blocking: false })).toBe('miss');
    expect(attackLands('hook', { dist: 0.8, angle: 0.1, blocking: true })).toBe('blocked');
    expect(ATTACK_DAMAGE.shove).toBeLessThan(ATTACK_DAMAGE.jab);
    expect(ATTACK_DAMAGE.jab).toBeLessThan(ATTACK_DAMAGE.hook);
  });
});

describe('Standfestigkeit', () => {
  it('leichte Treffer lassen taumeln, erst mehrere schnell hintereinander werfen um', () => {
    const s = newReaction(keyWith('steady'), true);
    expect(hit(s, 0.3).outcome).toBe('stagger');
    run(s, 0.4, { playerDist: 9 });
    s.phase = 'idle';
    expect(hit(s, 0.3).outcome).toBe('stagger');
    s.phase = 'idle';
    expect(hit(s, 0.3, 'head').outcome).toBe('fall');
  });
  it('ein schwerer Treffer wirft um', () => {
    expect(hit(newReaction(keyWith('tough'), true), 0.62, 'head').outcome).toBe('fall');
    expect(hit(newReaction(keyWith('steady'), true), 0.62).outcome).toBe('fall');
  });
  it('zwischen den Treffern erholt sich die Standfestigkeit', () => {
    const s = newReaction(keyWith('steady'), true);
    hit(s, 0.3);
    const low = s.poise;
    run(s, 2.5, { playerDist: 9 });
    expect(POISE_REGEN.perSecond * 2.5).toBeGreaterThan(0.3);
    expect(s.poise).toBeGreaterThan(low + 0.2);
    s.phase = 'idle';
    expect(hit(s, 0.3).outcome).toBe('stagger');
  });
});

describe('Umstehende', () => {
  const outcomes = (severity: 'fight' | 'ko' | 'dead') => {
    const seen = new Map<string, number>();
    for (let i = 0; i < 300; i++) {
      const s = newReaction(`zeuge:${i}`, true);
      const r = alarm(s, severity, { near: 4 });
      seen.set(String(r), (seen.get(String(r)) ?? 0) + 1);
    }
    return seen;
  };
  it('reagieren je nach Schlüssel verschieden und fest', () => {
    const a = newReaction('zeuge:1', true);
    const b = newReaction('zeuge:1', true);
    expect(alarm(a, 'dead')).toBe(alarm(b, 'dead'));
    const dead = outcomes('dead');
    expect(dead.get('flee') ?? 0).toBeGreaterThan(60);
    expect(dead.get('film') ?? 0).toBeGreaterThan(10);
    expect(dead.get('gawk') ?? 0).toBeGreaterThan(10);
    expect(dead.get('kneel') ?? 0).toBeGreaterThan(0);
    // Bei einer Schlägerei wird nicht gekniet; einzelne filmen.
    const fight = outcomes('fight');
    expect(fight.get('film') ?? 0).toBeGreaterThan(0);
    expect(fight.get('kneel') ?? 0).toBe(0);
  });
  it('wer nicht weglaufen kann, bleibt und schaut', () => {
    for (let i = 0; i < 50; i++) {
      const s = newReaction(`fest:${i}`, false);
      alarm(s, 'dead');
      expect(s.phase).not.toBe('flee');
    }
  });
  it('Filmende heben das Handy, Kniende gehen in die Hocke', () => {
    let film = false;
    let kneel = false;
    for (let i = 0; i < 400; i++) {
      const s = newReaction(`zeuge:${i}`, true);
      const r = alarm(s, 'dead', { near: 3 });
      const f = stepReaction(s, 1);
      if (r === 'film') film = f.gesture === 'film' || film;
      if (r === 'kneel') kneel = f.crouch > 0.5 || kneel;
    }
    expect(film).toBe(true);
    expect(kneel).toBe(true);
  });
});

describe('Fallart', () => {
  it('ist fest und deckt alle Arten ab', () => {
    const kinds = new Set<string>();
    for (let i = 0; i < 300; i++) {
      const h = {
        px: i % 3 === 0 ? 0.8 : 0,
        pz: i % 3 === 0 ? -0.6 : -1,
        zone: i % 2 ? ('head' as const) : ('body' as const),
        force: 0.6,
        source: 'fist' as const,
      };
      const a = chooseFall(`k${i}`, h, i % 5 === 0);
      expect(chooseFall(`k${i}`, h, i % 5 === 0)).toEqual(a);
      kinds.add(a.kind);
      expect(Math.hypot(a.dir[0], a.dir[1])).toBeCloseTo(1);
    }
    expect(kinds.size).toBeGreaterThanOrEqual(4);
  });
  it('von hinten geschubst: nach vorn', () => {
    const a = chooseFall('x', { px: 0, pz: 1, zone: 'head', force: 0.6, source: 'fist' }, false);
    expect(['knees', 'forward']).toContain(a.kind);
    expect(a.dir[1]).toBeGreaterThan(0);
  });
  it('Schlag von vorn auf den Kopf: nach hinten oder zur Seite', () => {
    const a = chooseFall('y', { px: 0, pz: -1, zone: 'head', force: 0.6, source: 'fist' }, false);
    expect(['back', 'side']).toContain(a.kind);
  });
});

describe('Haltung beim Treffer', () => {
  it('der Kopf schnappt in Schlagrichtung weg und kommt zurück', () => {
    const impact = { force: 0.6, px: 0, pz: -1, zone: 'head' as const, side: 1 as const };
    const peak = hitPose(impact, 0.08);
    const later = hitPose(impact, 1.5);
    // Nach hinten: Kopf nickt zurück (negativer Winkel um x).
    expect(peak.head?.[0]).toBeLessThan(-0.15);
    expect(Math.abs(later.head?.[0] ?? 0)).toBeLessThan(Math.abs(peak.head?.[0] ?? 0) * 0.3);
  });
  it('Körpertreffer klappt den Oberkörper nach vorn', () => {
    const body = hitPose({ force: 0.6, px: 0, pz: -1, zone: 'body', side: 1 }, 0.15);
    const head = hitPose({ force: 0.6, px: 0, pz: -1, zone: 'head', side: 1 }, 0.15);
    expect((body.spine?.[0] ?? 0) - (head.spine?.[0] ?? 0)).toBeGreaterThan(0.05);
  });
  it('ein Treffer von links dreht den Kopf zur anderen Seite als von rechts', () => {
    const left = hitPose({ force: 0.5, px: 0.7, pz: -0.7, zone: 'head', side: 1 }, 0.08);
    const right = hitPose({ force: 0.5, px: -0.7, pz: -0.7, zone: 'head', side: -1 }, 0.08);
    expect(Math.sign(left.head?.[1] ?? 0)).toBe(-Math.sign(right.head?.[1] ?? 0));
  });
});

describe('Weglaufen und Aufgeben (Runde 11)', () => {
  it('Verteilung bei Jab, Jab, schwerem Schlag: etwa 30 % fliehen, 25 % decken, 45 % kämpfen', () => {
    const n = 1000;
    const counts = { flee: 0, cover: 0, fight: 0 };
    for (let i = 0; i < n; i++) {
      const key = `passant:${i}`;
      const state = newReaction(key, true);
      let fled = false;
      hit(state, 0.3);
      run(state, 0.6, { playerDist: 1.2 });
      fled = fled || state.phase === 'flee';
      hit(state, 0.3);
      run(state, 0.6, { playerDist: 1.8 });
      fled = fled || state.phase === 'flee';
      if (fled) counts.flee++;
      else if (temperOf(key) === 'steady') counts.cover++;
      else counts.fight++;
    }
    expect(Math.abs(counts.flee / n - FIGHT_SHARES.flee)).toBeLessThan(0.08);
    expect(Math.abs(counts.cover / n - FIGHT_SHARES.cover)).toBeLessThan(0.08);
    expect(Math.abs(counts.fight / n - FIGHT_SHARES.fight)).toBeLessThan(0.08);
  });
  it('Feigling zuckt 0,3 s, schaut einmal nach 2 bis 4 s über die Schulter und läuft immer weiter', () => {
    const cowards: string[] = [];
    for (let i = 0; cowards.length < 40; i++) if (temperOf(`feig:${i}`) === 'coward') cowards.push(`feig:${i}`);
    for (const key of cowards) {
      const state = newReaction(key, true);
      hit(state, 0.3);
      expect(state.phase).toBe('stagger');
      run(state, 0.2);
      expect(state.phase).toBe('stagger');
      run(state, 0.2);
      expect(state.phase).toBe('flee');
      expect(state.glanceAt).toBeGreaterThanOrEqual(2);
      expect(state.glanceAt).toBeLessThanOrEqual(4);
      let glances = 0;
      let was = false;
      for (let t = 0; t < 8; t += 0.05) {
        const f = stepReaction(state, 0.05, { playerDist: 5 });
        if (f.glance && !was) glances++;
        was = f.glance;
        expect(f.fleeing).toBe(true);
      }
      expect(glances).toBe(1);
    }
  });
  it('ein leichter Treffer wirft einen Läufer nicht um, ein schwerer schon', () => {
    const state = newReaction(keyWith('coward'), true);
    hit(state, 0.3);
    run(state, 0.8);
    expect(state.phase).toBe('flee');
    for (let i = 0; i < 2; i++) {
      expect(hit(state, 0.3).outcome).toBe('stagger');
      run(state, 0.8);
      expect(state.phase).toBe('flee');
    }
    const heavy = newReaction(keyWith('coward'), true);
    hit(heavy, 0.3);
    run(heavy, 0.8);
    expect(hit(heavy, 0.9).outcome).toMatch(/fall|ko/);
  });
});
