// art/audio/**/*.mp3 → game/assets/audio/<category>/<id>.ogg（pnpm run audio）
// 流程：整形（音效去首尾静音 / 音乐找正文做无缝循环）→ 测响度 → 增益到目标响度、音效转单声道 → oggenc。
// 需要 ffmpeg 和 oggenc（brew install ffmpeg vorbis-tools）。不调用 ElevenLabs，可以反复跑。
import { execFile } from 'node:child_process';
import { existsSync } from 'node:fs';
import { mkdir, rm, stat } from 'node:fs/promises';
import path from 'node:path';
import { promisify } from 'node:util';
import { type AudioCategory, type AudioEntry, CATALOG } from './audio/catalog.ts';
import { gameAudioPath, ROOT, rawAudioPath } from './audio/paths.ts';
import {
  buildShapeFilter,
  computeGain,
  LEVEL_WINDOW_SECONDS,
  OGG_QUALITY,
  parseLevels,
  parseLoudness,
  TARGET_LUFS,
} from './audio/process.ts';

const run = promisify(execFile);
const TEMP_DIR = path.join(ROOT, 'build/audio-tmp');
const CONCURRENCY = 4;
const SAMPLE_RATE = 44100;

async function exec(command: string, args: string[]): Promise<{ stdout: string; stderr: string }> {
  try {
    return await run(command, args, { maxBuffer: 64 * 1024 * 1024 });
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') {
      throw new Error(`找不到 ${command}，先安装：brew install ffmpeg vorbis-tools`);
    }
    throw error;
  }
}

function ffmpeg(args: string[]) {
  return exec('ffmpeg', ['-hide_banner', '-nostats', '-y', ...args]);
}

async function readLevels(file: string): Promise<number[]> {
  const samples = Math.round(SAMPLE_RATE * LEVEL_WINDOW_SECONDS);
  const filter = `aformat=channel_layouts=mono,asetnsamples=n=${samples},astats=metadata=1:reset=1,ametadata=mode=print:key=lavfi.astats.Overall.RMS_level:file=-`;
  const { stdout } = await ffmpeg(['-i', file, '-af', filter, '-f', 'null', '-']);
  return parseLevels(stdout);
}

async function readLoudness(file: string) {
  const { stderr } = await ffmpeg(['-i', file, '-af', 'ebur128=peak=sample', '-f', 'null', '-']);
  return parseLoudness(stderr);
}

async function readDuration(file: string): Promise<number> {
  const { stdout } = await exec('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', file]);
  return Number.parseFloat(stdout);
}

async function buildEntry(entry: AudioEntry): Promise<void> {
  const source = rawAudioPath(entry);
  const shaped = path.join(TEMP_DIR, `${entry.id}.shaped.wav`);
  const final = path.join(TEMP_DIR, `${entry.id}.wav`);
  const output = gameAudioPath(entry);

  const filter = buildShapeFilter(entry, entry.category === 'music' ? await readLevels(source) : []);
  const shapeArgs = filter ? ['-filter_complex', filter, '-map', '[out]'] : [];
  await ffmpeg(['-i', source, ...shapeArgs, '-ar', String(SAMPLE_RATE), '-c:a', 'pcm_f32le', shaped]);

  const gain = computeGain(await readLoudness(shaped), TARGET_LUFS[entry.category], entry.gainDb);
  const channels = entry.category === 'sfx' ? '1' : '2';
  await ffmpeg([
    '-i',
    shaped,
    '-af',
    `volume=${gain.toFixed(2)}dB`,
    '-ac',
    channels,
    '-c:a',
    'pcm_s16le',
    '-bitexact',
    '-map_metadata',
    '-1',
    final,
  ]);

  await mkdir(path.dirname(output), { recursive: true });
  await exec('oggenc', ['-Q', '-q', String(OGG_QUALITY[entry.category]), '-o', output, final]);
  const [before, after] = await Promise.all([readDuration(source), readDuration(output)]);
  const size = (await stat(output)).size;
  console.log(
    `  ${entry.id.padEnd(18)} ${before.toFixed(1).padStart(5)}s → ${after.toFixed(1).padStart(5)}s  ${gain >= 0 ? '+' : ''}${gain.toFixed(1)}dB  ${(size / 1024).toFixed(0).padStart(4)}KB`,
  );
}

async function main(): Promise<void> {
  const entries = CATALOG.filter((entry) => existsSync(rawAudioPath(entry)));
  const missing = CATALOG.filter((entry) => !entries.includes(entry)).map((entry) => entry.id);
  if (missing.length > 0) console.warn(`还没生成，跳过：${missing.join(', ')}`);
  await mkdir(TEMP_DIR, { recursive: true });
  const queue = [...entries];
  await Promise.all(
    Array.from({ length: CONCURRENCY }, async () => {
      for (let entry = queue.shift(); entry; entry = queue.shift()) await buildEntry(entry);
    }),
  );
  await rm(TEMP_DIR, { recursive: true, force: true });

  const totals = new Map<AudioCategory, number>();
  for (const entry of entries) {
    totals.set(entry.category, (totals.get(entry.category) ?? 0) + (await stat(gameAudioPath(entry))).size);
  }
  for (const [category, bytes] of totals) console.log(`${category.padEnd(9)} ${(bytes / 1024).toFixed(0)}KB`);
}

main().catch((error: unknown) => {
  console.error(error instanceof Error ? error.message : error);
  process.exitCode = 1;
});
