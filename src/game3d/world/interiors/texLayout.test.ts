import { describe, expect, it } from 'vitest';
import { ATLAS_HEIGHT, atlasRows, texRect } from './texLayout';

describe('Innenraum-Atlas', () => {
  it('passt vollständig in den Bogen', () => {
    expect(atlasRows()).toBeLessThanOrEqual(ATLAS_HEIGHT / 128);
    const last = texRect('sticker');
    expect(last.v0).toBeGreaterThanOrEqual(0);
    expect(last.u1).toBeLessThanOrEqual(1);
  });
});
