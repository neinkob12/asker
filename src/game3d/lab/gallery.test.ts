import { describe, expect, it } from 'vitest';
import { lookFor } from '../../core';
import { ACCESSORIES } from '../people/details';
import { buildFigureData } from '../people/figure';
import { GALLERY, GALLERY_GROUP, GALLERY_GROUPS } from './gallery';
import { GALLERY_ROW, galleryY } from './views';

describe('Galerie der Vielfalt im Labor', () => {
  it('besteht aus vollen Gruppen zu je einer Reihe von fünf Plätzen', () => {
    expect(GALLERY_GROUP).toBe(GALLERY_ROW.count);
    expect(GALLERY.length % GALLERY_GROUP).toBe(0);
    expect(GALLERY_GROUPS).toBe(GALLERY.length / GALLERY_GROUP);
    expect(GALLERY_GROUPS).toBeGreaterThanOrEqual(4);
  });

  it('gibt jeder Figur einen eigenen Namen und einen Hinweis, was an ihr zu sehen ist', () => {
    const names = GALLERY.map((entry) => entry.name);
    expect(new Set(names).size).toBe(names.length);
    for (const entry of GALLERY) {
      expect(entry.name.length).toBeGreaterThan(2);
      expect(entry.note.length).toBeGreaterThan(5);
    }
  });

  it('baut jede Figur mit dem verlangten Zubehör und Körperbau, ohne dass der Bogen überläuft', () => {
    for (const [i, entry] of GALLERY.entries()) {
      const key = `lab:gal:${i}`;
      const data = buildFigureData(lookFor(key, entry.name, entry.look), key, entry.options);
      if (entry.options?.accessory) expect(data.plan.accessory, entry.name).toBe(entry.options.accessory);
      if (entry.options?.build) expect(data.shape.build, entry.name).toBe(entry.options.build);
      expect(data.sheet.usage, entry.name).toBeLessThan(0.6);
    }
  });

  it('zeigt wirklich Vielfalt: alles Zubehör, schmal und kräftig, jung und alt, beide Dienstkleidungen', () => {
    const accessories = new Set(GALLERY.map((entry) => entry.options?.accessory).filter(Boolean));
    for (const accessory of ACCESSORIES.filter((entry) => entry !== 'none'))
      expect(accessories.has(accessory), accessory).toBe(true);
    const builds = new Set(GALLERY.map((entry) => entry.options?.build).filter(Boolean));
    expect(builds.has('slim')).toBe(true);
    expect(builds.has('stocky')).toBe(true);
    const ages = GALLERY.map((entry) => entry.look.age ?? 0);
    expect(Math.min(...ages)).toBeLessThanOrEqual(20);
    expect(Math.max(...ages)).toBeGreaterThanOrEqual(70);
    const hats = new Set(GALLERY.map((entry) => entry.look.hat));
    for (const hat of ['police', 'customs', 'balaclava'] as const) expect(hats.has(hat), hat).toBe(true);
    // Beide Geschlechter und mehrere Hauttöne.
    expect(new Set(GALLERY.map((entry) => entry.look.feminine)).size).toBe(2);
    expect(new Set(GALLERY.map((entry) => entry.look.skin)).size).toBeGreaterThanOrEqual(5);
  });

  it('stellt die fünf Plätze einer Gruppe mit gleichem Abstand um die Mitte, von Norden nach Süden', () => {
    const ys = Array.from({ length: GALLERY_ROW.count }, (_, slot) => galleryY(slot));
    for (let i = 1; i < ys.length; i++) expect(ys[i - 1] - ys[i]).toBeCloseTo(GALLERY_ROW.step, 6);
    expect((ys[0] + ys[ys.length - 1]) / 2).toBeCloseTo(GALLERY_ROW.y, 6);
  });
});
