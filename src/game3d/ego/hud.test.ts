import { describe, expect, it } from 'vitest';
import { formatDistance, formatEuro, HEAT_STEPS, heatSteps } from './hud';

describe('Anzeige: Formate', () => {
  it('schreibt Geld mit Tausenderpunkt und ohne Nachkommastellen', () => {
    expect(formatEuro(0)).toBe('0 €');
    expect(formatEuro(320)).toBe('320 €');
    expect(formatEuro(1250)).toBe('1.250 €');
    expect(formatEuro(1234567.4)).toBe('1.234.567 €');
  });

  it('zeigt nie etwas Unsinniges: kein Minus, kein NaN', () => {
    expect(formatEuro(-50)).toBe('0 €');
    expect(formatEuro(Number.NaN)).toBe('0 €');
    expect(formatEuro(Number.POSITIVE_INFINITY)).toBe('0 €');
  });

  it('zählt die Striche der Aufmerksamkeit: ruhig bleibt leer, jede Spur zeigt mindestens einen', () => {
    expect(heatSteps(0)).toBe(0);
    expect(heatSteps(0.01)).toBe(1);
    expect(heatSteps(0.2)).toBe(1);
    expect(heatSteps(0.21)).toBe(2);
    expect(heatSteps(0.6)).toBe(3);
    expect(heatSteps(1)).toBe(HEAT_STEPS);
    expect(heatSteps(7)).toBe(HEAT_STEPS);
    expect(heatSteps(-1)).toBe(0);
    expect(heatSteps(Number.NaN)).toBe(0);
  });

  it('rundet Entfernungen auf fünf Meter und wechselt ab einem Kilometer', () => {
    expect(formatDistance(40)).toBe('40 m');
    expect(formatDistance(42)).toBe('40 m');
    expect(formatDistance(43)).toBe('45 m');
    expect(formatDistance(0)).toBe('0 m');
    expect(formatDistance(997)).toBe('995 m');
    expect(formatDistance(998)).toBe('1,0 km');
    expect(formatDistance(1500)).toBe('1,5 km');
    expect(formatDistance(Number.NaN)).toBe('0 m');
  });
});
