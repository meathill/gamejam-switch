// 用 ElevenLabs 生成 catalog.ts 里的音频到 art/audio/<category>/<id>.mp3。
//   pnpm run audio:generate -- --dry-run            列出待生成条目和额度，不发请求
//   pnpm run audio:generate                         生成缺失或 prompt 改过的条目
//   pnpm run audio:generate -- --only a,b --force   重做指定条目
// 请求串行执行，每次前后查询订阅用量算出实测花费，记进 tools/audio-ledger.json；超出 CREDIT_BUDGET 前停下。
import { existsSync } from 'node:fs';
import { mkdir, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { type AudioEntry, CATALOG, validateCatalog } from './audio/catalog.ts';
import { createClient, type ElevenLabsClient, hashEntry, MODELS } from './audio/elevenlabs.ts';
import {
  CREDIT_BUDGET,
  checkBudget,
  estimateCost,
  findLatestRecord,
  type Ledger,
  measureRates,
  readLedger,
  writeLedger,
} from './audio/ledger.ts';
import { LEDGER_FILE, rawAudioPath } from './audio/paths.ts';
import { parseArgs, selectEntries } from './audio/selection.ts';

const USAGE_SETTLE_MS = 2000;
const USAGE_SETTLE_ATTEMPTS = 3;

async function measureSpend(client: ElevenLabsClient, before: number | null): Promise<number | null> {
  if (before === null) return null;
  // 用量统计可能比响应晚一点更新，量到 0 就稍等再查
  for (let attempt = 0; attempt < USAGE_SETTLE_ATTEMPTS; attempt++) {
    const after = await client.readUsage();
    if (after === null) return null;
    if (after > before) return after - before;
    await new Promise((resolve) => setTimeout(resolve, USAGE_SETTLE_MS));
  }
  return null;
}

async function generateOne(client: ElevenLabsClient, ledger: Ledger, entry: AudioEntry, estimated: number) {
  const before = await client.readUsage();
  const record = {
    id: entry.id,
    engine: entry.engine,
    seconds: entry.seconds,
    model: MODELS[entry.engine],
    promptHash: hashEntry(entry),
    ok: false,
    estimated,
    actual: null as number | null,
    songId: null as string | null,
    at: new Date().toISOString(),
  };
  try {
    const result = await client.generate(entry);
    const file = rawAudioPath(entry);
    await mkdir(path.dirname(file), { recursive: true });
    await writeFile(file, result.audio);
    record.ok = true;
    record.songId = result.songId;
  } finally {
    record.actual = await measureSpend(client, before);
    ledger.records.push(record);
    await writeLedger(LEDGER_FILE, ledger);
  }
  const cost = record.actual === null ? `~${estimated}（未测到）` : String(record.actual);
  console.log(`  ✓ ${entry.id}  ${cost} credits`);
}

async function main(): Promise<void> {
  const options = parseArgs(process.argv.slice(2));
  const errors = validateCatalog(CATALOG);
  if (errors.length > 0) throw new Error(`清单有误：\n${errors.join('\n')}`);
  const ledger = await readLedger(LEDGER_FILE);
  const selected = selectEntries(CATALOG, options, (entry) => ({
    hasFile: existsSync(rawAudioPath(entry)),
    lastHash: findLatestRecord(ledger, entry.id)?.promptHash,
    currentHash: hashEntry(entry),
  }));
  const rates = measureRates(ledger);
  const planned = selected.reduce((sum, item) => sum + estimateCost(item.entry, rates), 0);
  const budget = checkBudget(ledger, planned);

  for (const { entry, reason } of selected) {
    console.log(
      `  ${entry.id.padEnd(18)} ${entry.engine.padEnd(5)} ${String(entry.seconds).padStart(5)}s  ~${estimateCost(entry, rates)}  (${reason})`,
    );
  }
  console.log(`费率 credits/s：sound ${rates.sound.toFixed(1)}，music ${rates.music.toFixed(1)}`);
  console.log(`已花费 ${budget.spent}，本次预估 ${planned}，上限 ${CREDIT_BUDGET}，剩余 ${budget.remaining}`);
  if (selected.length === 0 || options.isDryRun) return;
  if (!budget.isWithinBudget)
    throw new Error('本次预估会超出额度上限，已取消。用 --only 缩小范围，或调整 CREDIT_BUDGET');

  const apiKey = process.env.ELEVENLAB_API_KEY;
  if (!apiKey) throw new Error('缺少环境变量 ELEVENLAB_API_KEY（放在仓库根目录 .env）');
  const client = createClient({ apiKey });
  for (const { entry } of selected) {
    // 每条都按最新的实测费率重新核对，前面的实测偏高时提前停下
    const cost = estimateCost(entry, measureRates(ledger));
    if (!checkBudget(ledger, cost).isWithinBudget) throw new Error(`生成 ${entry.id} 会超出额度上限，已停止`);
    await generateOne(client, ledger, entry, cost);
  }
  console.log(`完成。累计花费 ${checkBudget(ledger, 0).spent} / ${CREDIT_BUDGET}`);
}

main().catch((error: unknown) => {
  console.error(error instanceof Error ? error.message : error);
  process.exitCode = 1;
});
