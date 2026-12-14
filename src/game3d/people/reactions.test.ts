import { describe, expect, it } from 'vitest';
import {
  ATTACK_DAMAGE,
  ATTACK_REACH,
  alarm,
  attackLands,
  chooseFall,
  DEATH_TRAUMA,
  FIGHT_BACK,
  hitPose,
  isDead,
  isDown,
  KILL_FORCE,
  newReaction,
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
    expect(['guard', 'calm', 'flee']).toContain(state.phase);
    let moods = 0;
    for (let t = 0; t < 30 && !stepReaction(state, 0.1).done; t += 0.1) if (stepReaction(state, 0).mood) moods++;
    expect(moods).toBeGreaterThan(10);
    expect(run(state, 40).done).toBe(true);
  });
  it('wer zurückschlägt: zugehen, ausholen (Vorwarnung), Schlag, Pause', () => {
    let state: ReactionState | null = null;
    for (let i = 0; i < 200 && !state; i++) {
      const s = newReaction(`probe:${i}`, true);
      if (s.temper !== 'tough') continue;
      hit(s, 0.3);
      run(s, 2, { playerDist: 1.0, attackers: 0 });
      if (['close', 'windup', 'swing', 'recover'].includes(s.phase) || s.attacks > 0)
        state = newReaction(`probe:${i}`, true);
    }
    expect(state).not.toBeNull();
    const s = state as ReactionState;
    hit(s, 0.3);
    const phases: string[] = [];
    let events: string[] = [];
    for (let t = 0; t < 4; t += 0.02) {
      const f = stepReaction(s, 0.02, { playerDist: t < 0.9 ? 2.5 : 1.0, attackers: 0 });
      events = events.concat(f.events);
      if (phases[phases.length - 1] !== s.phase) phases.push(s.phase);
    }
    const seq = phases.join('>');
    expect(seq).toMatch(/stagger>close>windup>swing>recover/);
    expect(events).toContain('attack-start');
    expect(events).toContain('attack-land');
    // Zwischen Beginn des Ausholens und Treffer liegt die Vorwarnung.
    expect(TIMING.windup).toBeGreaterThanOrEqual(0.3);
  });
  it('höchstens zwei Angreifer: mit zwei anderen Angreifern bleibt sie in Deckung', () => {
    const s = newReaction(keyWith('tough'), true);
    hit(s, 0.3);
    run(s, 1.5, { playerDist: 1, attackers: 2 });
    expect(['close', 'windup', 'swing', 'recover']).not.toContain(s.phase);
  });
  it('Gegenschlag: Zurückweichen und Blocken entgehen ihm', () => {
    expect(attackLands('punch', { dist: 1.0, angle: 0.1, blocking: false })).toBe('hit');
    expect(attackLands('punch', { dist: ATTACK_REACH + 0.3, angle: 0.1, blocking: false })).toBe('miss');
    expect(attackLands('punch', { dist: 1.0, angle: 1.2, blocking: false })).toBe('miss');
    expect(attackLands('punch', { dist: 1.0, angle: 0.1, blocking: true })).toBe('blocked');
    expect(ATTACK_DAMAGE.shove).toBeLessThan(ATTACK_DAMAGE.punch);
    expect(FIGHT_BACK.coward).toBe(0);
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
    // Bei einer Schlägerei wird nicht gefilmt oder gekniet.
    const fight = outcomes('fight');
    expect(fight.get('film') ?? 0).toBe(0);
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
