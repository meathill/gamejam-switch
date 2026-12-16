// 额度账本：记录每一次生成（含重做）的预估与实测花费，并按实测费率估算下一次。
// 账本入普通 git（tools/audio-ledger.json），art/ 下会被 LFS 接管、不方便看 diff。
import { readFile, writeFile } from 'node:fs/promises';
import type { AudioEngine, AudioEntry } from './catalog.ts';

/** 这次音频制作的总额度上限（credits）。要突破只能改这里，没有命令行参数可以绕过 */
export const CREDIT_BUDGET = 100_000;
/** 没有实测数据时的预估费率（credits/秒）：音效按文档 40/s；音乐按美元价比例推算 */
export const DEFAULT_RATES: Readonly<Record<AudioEngine, number>> = { sound: 40, music: 50 };

export interface LedgerRecord {
  id: string;
  engine: AudioEngine;
  seconds: number;
  model: string;
  promptHash: string;
  /** 请求失败也会记账（失败时可能已经扣费） */
  ok: boolean;
  estimated: number;
  /** 前后两次订阅查询的 character_count 差值；量不到时为 null，按 estimated 记账 */
  actual: number | null;
  songId: string | null;
  at: string;
}

export interface Ledger {
  records: LedgerRecord[];
}

export interface BudgetCheck {
  spent: number;
  planned: number;
  remaining: number;
  isWithinBudget: boolean;
}

export function createLedger(): Ledger {
  return { records: [] };
}

/** 有实测数据的引擎用实测平均费率，否则用预估费率 */
export function measureRates(ledger: Ledger): Record<AudioEngine, number> {
  const rates = { ...DEFAULT_RATES };
  for (const engine of Object.keys(rates) as AudioEngine[]) {
    const measured = ledger.records.filter((record) => record.engine === engine && record.ok && record.actual !== null);
    const seconds = measured.reduce((sum, record) => sum + record.seconds, 0);
    if (seconds > 0) rates[engine] = measured.reduce((sum, record) => sum + (record.actual ?? 0), 0) / seconds;
  }
  return rates;
}

export function estimateCost(
  entry: Pick<AudioEntry, 'engine' | 'seconds'>,
  rates: Record<AudioEngine, number>,
): number {
  return Math.ceil(entry.seconds * rates[entry.engine]);
}

export function spentCredits(ledger: Ledger): number {
  return ledger.records.reduce((sum, record) => sum + (record.actual ?? record.estimated), 0);
}

export function checkBudget(ledger: Ledger, plannedCost: number, budget: number = CREDIT_BUDGET): BudgetCheck {
  const spent = spentCredits(ledger);
  return {
    spent,
    planned: plannedCost,
    remaining: budget - spent,
    isWithinBudget: spent + plannedCost <= budget,
  };
}

export function findLatestRecord(ledger: Ledger, id: string): LedgerRecord | undefined {
  return ledger.records.findLast((record) => record.id === id && record.ok);
}

export async function readLedger(file: string): Promise<Ledger> {
  try {
    return JSON.parse(await readFile(file, 'utf8')) as Ledger;
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') return createLedger();
    throw error;
  }
}

export async function writeLedger(file: string, ledger: Ledger): Promise<void> {
  await writeFile(file, `${JSON.stringify(ledger, null, 2)}\n`);
}
