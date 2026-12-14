// Ein Zweikampf ohne Browser: der Gegner (Zustandsmaschine aus reactions.ts und fighter.ts) gegen einen Spieler-Bot.
// Prüft das Gefühl in Zahlen: Wer nur stehen bleibt, verliert in 8 bis 12 Sekunden; wer blockt, verliert viel langsamer;
// wer ausweicht und kontert, gewinnt meistens. Die Rechnung bildet life/fights.ts nach (Bewegung, Drehen, Treffer).

import { describe, expect, it } from 'vitest';
import { hurt, newVitals, stepVitals } from '../ego/vitals';
import { angleDelta, figureYaw } from '../life/geom';
import { answerPunch, BLOCKED_SHARE, interrupt } from './fighter';
import {
  ATTACK_DAMAGE,
  attackLands,
  isAttacking,
  isDown,
  isFleeing,
  newReaction,
  type ReactionState,
  stepReaction,
  strike,
  temperOf,
} from './reactions';

type Bot = 'passive' | 'blocker' | 'dodger';

interface Result {
  /** Sekunden, bis der Spieler am Boden liegt (null = nie). */
  playerDownAt: number | null;
  /** Sekunden, bis der Gegner flieht, liegt (K.o.) oder aufgibt. */
  foeOutAt: number | null;
  playerHealth: number;
  hits: number;
  swings: number;
}

function keyWith(temper: 'coward' | 'steady' | 'tough', from = 0): string {
  for (let i = from; i < from + 800; i++) if (temperOf(`duel:${i}`) === temper) return `duel:${i}`;
  throw new Error('kein Schlüssel');
}

function duel(key: string, bot: Bot, seconds: number): Result {
  const foe: ReactionState = newReaction(key, true);
  const vitals = newVitals();
  // Der Gegner steht bei (0, 0), der Spieler 2 m östlich; der Gegner wurde gerade leicht getroffen.
  let fx = 0;
  let fy = 0;
  let yaw = figureYaw(1, 0);
  let px = 2;
  const py = 0;
  strike(foe, { dirX: -1, dirY: 0, force: 0.3, zone: 'body', source: 'fist' });
  const dt = 1 / 60;
  let blocking = false;
  const result: Result = { playerDownAt: null, foeOutAt: null, playerHealth: 1, hits: 0, swings: 0 };
  let reactAt = -1;
  let dodgeLeft = 0;
  let dodgeDir = 1;
  let punchCooldown = 0.5;
  let sideY = 0;
  let pending: { at: number; heavy: boolean } | null = null;
  let prevStage = '';
  let time = 0;
  for (let step = 0; step < seconds * 60; step++) {
    time += dt;
    const dx = px - fx;
    const dy = py + sideY - fy;
    const dist = Math.hypot(dx, dy);
    const angle = Math.abs(angleDelta(yaw, figureYaw(dx, dy)));
    const attackers = 0;
    const frame = stepReaction(foe, dt, { settled: true, playerDist: dist, playerAngle: angle, attackers });
    // Bewegung des Gegners wie in fights.update.
    if (frame.knockSpeed > 0) {
      fx += foe.dirX * frame.knockSpeed * dt;
      fy += foe.dirY * frame.knockSpeed * dt;
    }
    const ff = frame.fight;
    if (ff) {
      const tx = dx / (dist || 1);
      const ty = dy / (dist || 1);
      let forward = ff.forward;
      if (forward > 0 && dist < 0.78) forward = 0;
      fx += (tx * forward - ty * ff.side) * dt;
      fy += (ty * forward + tx * ff.side) * dt;
      const delta = angleDelta(yaw, figureYaw(dx, dy));
      const limit = ff.turnRate * dt;
      yaw += Math.max(-limit, Math.min(limit, delta));
    }
    const stage = foe.fighter?.stage ?? '';
    if (frame.attack) {
      result.swings++;
      const cx = dx;
      const cy = dy;
      const d = Math.hypot(cx, cy);
      const a = Math.abs(angleDelta(yaw, figureYaw(cx, cy)));
      const outcome = attackLands(frame.attack, { dist: d, angle: a, blocking });
      const damage =
        outcome === 'hit'
          ? ATTACK_DAMAGE[frame.attack]
          : outcome === 'blocked'
            ? ATTACK_DAMAGE[frame.attack] * BLOCKED_SHARE
            : 0;
      if (outcome === 'hit') result.hits++;
      if (hurt(vitals, damage) && result.playerDownAt === null) result.playerDownAt = time;
    }
    stepVitals(vitals, dt);
    // Der Gegner ist ausgeschieden?
    if (result.foeOutAt === null && (isDown(foe) || isFleeing(foe) || foe.phase === 'calm')) result.foeOutAt = time;

    // Spieler-Bot.
    if (bot === 'blocker') {
      // Hält die Deckung, sobald der Gegner ausholt (mit Reaktionszeit 0,12 s) und kurz danach.
      if (isAttacking(foe) || stage === 'windup') {
        if (reactAt < 0) reactAt = time + 0.12;
      } else reactAt = -1;
      blocking = reactAt >= 0 && time >= reactAt;
      if (!isAttacking(foe) && stage !== 'strike') blocking = blocking && time < reactAt + 0.3;
    } else if (bot === 'dodger') {
      if (stage === 'windup' && prevStage !== 'windup' && dodgeLeft <= 0) {
        reactAt = time + 0.16;
      }
      if (reactAt >= 0 && time >= reactAt) {
        dodgeLeft = 0.42;
        dodgeDir = ((Math.floor(time * 7) % 2) as number) === 0 ? 1 : -1;
        reactAt = -1;
      }
      if (dodgeLeft > 0) {
        dodgeLeft -= dt;
        // Zurückweichen (weg vom Gegner) mit Schritttempo.
        px += (dx / (dist || 1)) * 2.5 * dt;
        sideY += dodgeDir * 0.4 * dt;
        blocking = false;
      } else if (dist > 1.4 && !isDown(foe)) px -= 1.5 * dt;
      // Kontert aus dem Rückzug oder im Moment der Bereitschaft, nie, wenn der Gegner ausholt.
      punchCooldown -= dt;
      if (
        punchCooldown <= 0 &&
        dist < 1.4 &&
        stage !== 'windup' &&
        stage !== 'strike' &&
        !isDown(foe) &&
        dodgeLeft <= 0
      ) {
        pending = { at: time + 0.11, heavy: false };
        punchCooldown = 0.55;
      }
    }
    prevStage = stage;
    if (bot === 'passive') blocking = false;
    // Der Schlag des Spielers landet.
    if (pending && time >= pending.at) {
      const d = Math.hypot(px - fx, py + sideY - fy);
      if (d < 1.15 + 0.3 && !isDown(foe)) {
        const fighter = foe.phase === 'fight' ? foe.fighter : null;
        const answer = fighter ? answerPunch(fighter, pending.heavy) : 'hit';
        if (fighter && answer === 'block') {
          interrupt(fighter, 'block');
          foe.poise = Math.max(0, foe.poise - 0.1);
        } else if (fighter && answer === 'slip') interrupt(fighter, 'slip');
        else
          strike(foe, {
            dirX: fx - px,
            dirY: fy - py,
            force: pending.heavy ? 0.62 : 0.3,
            zone: 'head',
            source: 'fist',
          });
      }
      pending = null;
    }
    if (vitals.down > 0 && bot !== 'passive' && result.playerDownAt === null) result.playerDownAt = time;
    if (result.playerDownAt !== null) break;
  }
  result.playerHealth = vitals.health;
  return result;
}

const median = (xs: number[]): number => [...xs].sort((a, b) => a - b)[Math.floor(xs.length / 2)];

describe('Zweikampf gegen einen Spieler-Bot', () => {
  const toughKeys = Array.from({ length: 12 }, (_, i) => keyWith('tough', i * 40));

  it('wer nur stehen bleibt, verliert in 8 bis 12 Sekunden (Mittel über viele Gegner)', () => {
    const times: number[] = [];
    for (const key of toughKeys) {
      const r = duel(key, 'passive', 40);
      expect(r.playerDownAt, key).not.toBeNull();
      times.push(r.playerDownAt ?? 40);
    }
    const m = median(times);
    console.log('passiv, Mittel', m.toFixed(1), 's, alle', times.map((t) => t.toFixed(1)).join(' '));
    expect(m).toBeGreaterThan(5.5);
    expect(m).toBeLessThan(13);
  });

  it('wer blockt, verliert viel langsamer', () => {
    let lost = 0;
    let passiveLost = 0;
    for (const key of toughKeys) {
      lost += 1 - duel(key, 'blocker', 12).playerHealth;
      passiveLost += 1 - duel(key, 'passive', 12).playerHealth;
    }
    console.log('Verlust in 12 s: blockend', (lost / 12).toFixed(2), 'passiv', (passiveLost / 12).toFixed(2));
    expect(lost).toBeLessThan(passiveLost * 0.45);
  });

  it('wer ausweicht und kontert, gewinnt meistens', () => {
    let wins = 0;
    const detail: string[] = [];
    for (const key of toughKeys) {
      const r = duel(key, 'dodger', 40);
      const won = r.playerDownAt === null && r.foeOutAt !== null;
      if (won) wins++;
      detail.push(`${won ? 'S' : 'N'}${r.playerHealth.toFixed(2)}@${(r.foeOutAt ?? 0).toFixed(0)}`);
    }
    console.log('Ausweichen und Kontern:', wins, 'von 12 gewonnen', detail.join(' '));
    expect(wins).toBeGreaterThanOrEqual(8);
  });

  it('der Gegner schlägt wirklich zu (Gegenschläge pro Sekunde) und trifft einen stehenden Spieler fast immer', () => {
    let swings = 0;
    let hits = 0;
    let seconds = 0;
    for (const key of toughKeys) {
      const r = duel(key, 'passive', 6);
      swings += r.swings;
      hits += r.hits;
      seconds += 6;
    }
    console.log('Schläge pro Sekunde', (swings / seconds).toFixed(2), 'Trefferquote', (hits / swings).toFixed(2));
    expect(swings / seconds).toBeGreaterThan(0.4);
    expect(hits / swings).toBeGreaterThan(0.85);
  });
});
