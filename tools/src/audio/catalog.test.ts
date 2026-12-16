import { describe, expect, it } from 'vitest';
import { type AudioEntry, CATALOG, isLooping, validateCatalog } from './catalog.ts';

const BASE: AudioEntry = { id: 'ok', category: 'sfx', engine: 'sound', seconds: 1, prompt: 'x' };

describe('CATALOG', () => {
  it('is valid', () => {
    expect(validateCatalog(CATALOG)).toEqual([]);
  });

  it('has one music track per scene, a clear jingle and the rain loop', () => {
    const ids = CATALOG.map((entry) => entry.id);
    for (const id of ['title', 'level_01', 'level_02', 'level_03', 'level_04', 'level_clear', 'rain_loop']) {
      expect(ids).toContain(id);
    }
    expect(CATALOG.filter((entry) => entry.category === 'music')).toHaveLength(5);
  });

  it('keeps every music loop instrumental and loopable in its prompt', () => {
    for (const entry of CATALOG.filter((item) => item.category === 'music')) {
      expect(entry.prompt).toMatch(/Instrumental only/);
      expect(entry.prompt).toMatch(/no intro/);
    }
  });

  it('plays the clear jingle once and loops music and ambience', () => {
    const byId = new Map(CATALOG.map((entry) => [entry.id, entry]));
    expect(isLooping(byId.get('level_clear') as AudioEntry)).toBe(false);
    expect(isLooping(byId.get('rain_loop') as AudioEntry)).toBe(true);
    expect(isLooping(byId.get('level_01') as AudioEntry)).toBe(true);
  });
});

describe('validateCatalog', () => {
  it('rejects duplicate and non snake_case ids', () => {
    const errors = validateCatalog([BASE, BASE, { ...BASE, id: 'BadId' }]);
    expect(errors.some((error) => error.includes('重复'))).toBe(true);
    expect(errors.some((error) => error.includes('snake_case'))).toBe(true);
  });

  it('enforces api duration limits per engine', () => {
    expect(validateCatalog([{ ...BASE, seconds: 0.2 }])).toHaveLength(1);
    expect(validateCatalog([{ ...BASE, seconds: 31 }])).toHaveLength(1);
    expect(validateCatalog([{ ...BASE, engine: 'music', category: 'music', seconds: 2 }])).toHaveLength(1);
    expect(validateCatalog([{ ...BASE, engine: 'music', category: 'music', seconds: 90 }])).toEqual([]);
  });

  it('rejects prompt influence on music and out of range values', () => {
    expect(validateCatalog([{ ...BASE, promptInfluence: 1.5 }])).toHaveLength(1);
    expect(validateCatalog([{ ...BASE, engine: 'music', seconds: 10, promptInfluence: 0.5 }])).toHaveLength(1);
  });
});
