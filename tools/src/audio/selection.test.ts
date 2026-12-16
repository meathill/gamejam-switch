import { describe, expect, it } from 'vitest';
import type { AudioEntry } from './catalog.ts';
import { type EntryState, parseArgs, selectEntries } from './selection.ts';

const entries: AudioEntry[] = ['a', 'b', 'c'].map((id) => ({
  id,
  category: 'sfx',
  engine: 'sound',
  seconds: 1,
  prompt: id,
}));

const states: Record<string, EntryState> = {
  a: { hasFile: true, lastHash: 'h', currentHash: 'h' },
  b: { hasFile: false, lastHash: undefined, currentHash: 'h' },
  c: { hasFile: true, lastHash: 'old', currentHash: 'new' },
};

function select(argv: string[]) {
  return selectEntries(entries, parseArgs(argv), (entry) => states[entry.id]).map(
    (item) => `${item.entry.id}:${item.reason}`,
  );
}

describe('parseArgs', () => {
  it('parses flags and comma separated ids, ignoring the pnpm separator', () => {
    expect(parseArgs(['--', '--dry-run', '--only', 'a,b', '--only', 'c'])).toEqual({
      only: ['a', 'b', 'c'],
      isForce: false,
      isDryRun: true,
    });
  });

  it('requires --only with --force so a typo cannot regenerate everything', () => {
    expect(() => parseArgs(['--force'])).toThrow(/--only/);
  });

  it('rejects unknown flags and a missing --only value', () => {
    expect(() => parseArgs(['--forse'])).toThrow(/未知参数/);
    expect(() => parseArgs(['--only'])).toThrow(/需要 id/);
  });
});

describe('selectEntries', () => {
  it('selects missing files and changed prompts, skipping up to date ones', () => {
    expect(select([])).toEqual(['b:missing', 'c:stale']);
  });

  it('limits to --only and forces regeneration', () => {
    expect(select(['--only', 'a'])).toEqual([]);
    expect(select(['--only', 'a', '--force'])).toEqual(['a:forced']);
  });

  it('rejects unknown ids', () => {
    expect(() => select(['--only', 'nope'])).toThrow(/nope/);
  });
});
