import { describe, expect, it } from 'vitest';
import {
  CREDIT_BUDGET,
  checkBudget,
  createLedger,
  DEFAULT_RATES,
  estimateCost,
  findLatestRecord,
  type Ledger,
  type LedgerRecord,
  measureRates,
  spentCredits,
} from './ledger.ts';

function record(overrides: Partial<LedgerRecord>): LedgerRecord {
  return {
    id: 'a',
    engine: 'sound',
    seconds: 1,
    model: 'm',
    promptHash: 'h',
    ok: true,
    estimated: 40,
    actual: null,
    songId: null,
    at: '2026-01-01T00:00:00.000Z',
    ...overrides,
  };
}

describe('measureRates', () => {
  it('falls back to default rates without measurements', () => {
    expect(measureRates(createLedger())).toEqual(DEFAULT_RATES);
  });

  it('uses measured credits per second for each engine separately', () => {
    const ledger: Ledger = {
      records: [
        record({ engine: 'music', seconds: 90, actual: 9000 }),
        record({ engine: 'music', seconds: 10, actual: 1000 }),
        record({ engine: 'sound', seconds: 2, actual: null }),
      ],
    };
    expect(measureRates(ledger)).toEqual({ sound: DEFAULT_RATES.sound, music: 100 });
  });

  it('ignores failed requests when measuring', () => {
    const ledger: Ledger = { records: [record({ ok: false, seconds: 1, actual: 500 })] };
    expect(measureRates(ledger).sound).toBe(DEFAULT_RATES.sound);
  });
});

describe('budget', () => {
  it('counts actual spend and falls back to the estimate when unmeasured', () => {
    const ledger: Ledger = { records: [record({ actual: 30 }), record({ actual: null, estimated: 50 })] };
    expect(spentCredits(ledger)).toBe(80);
  });

  it('rounds estimates up', () => {
    expect(estimateCost({ engine: 'sound', seconds: 0.6 }, DEFAULT_RATES)).toBe(24);
    expect(estimateCost({ engine: 'sound', seconds: 0.61 }, DEFAULT_RATES)).toBe(25);
  });

  it('refuses plans that would exceed the budget', () => {
    const ledger: Ledger = { records: [record({ actual: CREDIT_BUDGET - 100 })] };
    expect(checkBudget(ledger, 100).isWithinBudget).toBe(true);
    const over = checkBudget(ledger, 101);
    expect(over.isWithinBudget).toBe(false);
    expect(over.remaining).toBe(100);
  });
});

describe('findLatestRecord', () => {
  it('returns the latest successful generation of an id', () => {
    const ledger: Ledger = {
      records: [
        record({ promptHash: 'old' }),
        record({ promptHash: 'new' }),
        record({ promptHash: 'failed', ok: false }),
        record({ id: 'b', promptHash: 'other' }),
      ],
    };
    expect(findLatestRecord(ledger, 'a')?.promptHash).toBe('new');
    expect(findLatestRecord(ledger, 'missing')).toBeUndefined();
  });
});
