import { describe, expect, it } from 'vitest';
import { GAZE_MIN_DISTANCE, GAZE_PITCH_DOWN, GAZE_PITCH_UP, GAZE_YAW_LIMIT, gazeAt } from './gaze';

// Raum der Figur: x zu ihrer linken Seite, y nach oben, z nach vorn. Der Kopf sitzt auf Augenhöhe.
const head = { x: 0, y: 1.6, z: 0 };

describe('Blick der Figur', () => {
  it('sieht geradeaus, wenn das Ziel genau vor ihr in Augenhöhe steht', () => {
    const gaze = gazeAt(head, { x: 0, y: 1.6, z: 2 });
    expect(gaze?.yaw).toBeCloseTo(0, 6);
    expect(gaze?.pitch).toBeCloseTo(0, 6);
  });

  it('dreht den Kopf zur Seite des Ziels: links (+x) positiv, rechts negativ', () => {
    const left = gazeAt(head, { x: 1, y: 1.6, z: 1 });
    const right = gazeAt(head, { x: -1, y: 1.6, z: 1 });
    expect(left?.yaw).toBeCloseTo(Math.PI / 4, 6);
    expect(right?.yaw).toBeCloseTo(-Math.PI / 4, 6);
  });

  it('sieht niemanden an, der hinter ihr oder zu weit seitlich steht', () => {
    expect(gazeAt(head, { x: 0, y: 1.6, z: -2 })).toBeNull();
    expect(gazeAt(head, { x: 3, y: 1.6, z: 0.2 })).toBeNull();
    // Knapp innerhalb der Grenze wird noch angesehen.
    const edge = { x: Math.sin(GAZE_YAW_LIMIT - 0.02) * 2, y: 1.6, z: Math.cos(GAZE_YAW_LIMIT - 0.02) * 2 };
    expect(gazeAt(head, edge)).not.toBeNull();
  });

  it('sieht niemanden an, der ihr fast auf den Füßen steht (waagerechter Abstand unter der Mindestgrenze)', () => {
    expect(gazeAt(head, { x: 0.05, y: 0.2, z: GAZE_MIN_DISTANCE / 2 })).toBeNull();
    expect(gazeAt(head, { x: 0, y: 1.6, z: GAZE_MIN_DISTANCE + 0.05 })).not.toBeNull();
  });

  it('neigt den Kopf nach unten, wenn das Ziel tiefer liegt, und begrenzt die Neigung nach unten und oben', () => {
    const low = gazeAt(head, { x: 0, y: 0.6, z: 2 });
    expect(low?.pitch).toBeCloseTo(Math.atan2(1, 2), 6);
    expect(low?.pitch).toBeGreaterThan(0);
    // Wer direkt vor ihren Füßen am Boden liegt: höchstens bis zur unteren Grenze.
    expect(gazeAt(head, { x: 0, y: -1.4, z: 1 })?.pitch).toBeCloseTo(GAZE_PITCH_DOWN, 6);
    // Wer weit über ihr steht: höchstens bis zur oberen Grenze (negativ = nach oben).
    expect(gazeAt(head, { x: 0, y: 4.6, z: 1 })?.pitch).toBeCloseTo(-GAZE_PITCH_UP, 6);
  });

  it('rechnet in Metern und verändert die übergebenen Punkte nicht', () => {
    const target = { x: 0.5, y: 1.2, z: 1.5 };
    const before = { ...target };
    gazeAt(head, target);
    expect(target).toEqual(before);
    expect(head).toEqual({ x: 0, y: 1.6, z: 0 });
  });
});
