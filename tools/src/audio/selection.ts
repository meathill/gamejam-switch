// 决定这次要生成哪些条目：文件缺失或 prompt 变了才生成；--only 限定范围，--force 无视现状重做。
import type { AudioEntry } from './catalog.ts';

export interface GenerateOptions {
  only: string[];
  isForce: boolean;
  isDryRun: boolean;
}

export type SelectionReason = 'missing' | 'stale' | 'forced';

export interface SelectedEntry {
  entry: AudioEntry;
  reason: SelectionReason;
}

export interface EntryState {
  hasFile: boolean;
  /** 上次成功生成时的 hash，没生成过为 undefined */
  lastHash: string | undefined;
  currentHash: string;
}

export function parseArgs(argv: readonly string[]): GenerateOptions {
  const options: GenerateOptions = { only: [], isForce: false, isDryRun: false };
  for (let index = 0; index < argv.length; index++) {
    const arg = argv[index];
    if (arg === '--force') options.isForce = true;
    else if (arg === '--dry-run') options.isDryRun = true;
    else if (arg === '--only') {
      const value = argv[++index];
      if (!value) throw new Error('--only 需要 id，多个用逗号分隔');
      options.only.push(...value.split(',').filter(Boolean));
    } else if (arg !== '--') throw new Error(`未知参数：${arg}`);
  }
  if (options.isForce && options.only.length === 0) throw new Error('--force 必须配合 --only，避免误把全部重做一遍');
  return options;
}

export function selectEntries(
  catalog: readonly AudioEntry[],
  options: GenerateOptions,
  getState: (entry: AudioEntry) => EntryState,
): SelectedEntry[] {
  const known = new Set(catalog.map((entry) => entry.id));
  const unknown = options.only.filter((id) => !known.has(id));
  if (unknown.length > 0) throw new Error(`清单里没有：${unknown.join(', ')}`);
  const scope = options.only.length > 0 ? catalog.filter((entry) => options.only.includes(entry.id)) : catalog;
  const selected: SelectedEntry[] = [];
  for (const entry of scope) {
    if (options.isForce) {
      selected.push({ entry, reason: 'forced' });
      continue;
    }
    const state = getState(entry);
    if (!state.hasFile) selected.push({ entry, reason: 'missing' });
    else if (state.lastHash !== state.currentHash) selected.push({ entry, reason: 'stale' });
  }
  return selected;
}
