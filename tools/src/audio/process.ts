// 后处理的纯函数部分：响度增益、循环区间检测、ffmpeg 滤镜、输出解析。真正调用 ffmpeg/oggenc 在 build-audio.ts。
import type { AudioCategory, AudioEntry } from './catalog.ts';

/** 各类目标响度（LUFS）。三类之间的平衡在游戏里再用总线音量微调 */
export const TARGET_LUFS: Readonly<Record<AudioCategory, number>> = { music: -18, ambience: -22, sfx: -16 };
/** 峰值上限（dBFS）：增益不会把峰值推过这里，不需要再加限幅器 */
export const PEAK_CEILING_DB = -1;
/** oggenc -q：music 约 96kbps，sfx 单声道质量稍高 */
export const OGG_QUALITY: Readonly<Record<AudioCategory, number>> = { music: 2, ambience: 2, sfx: 3 };
/** 循环区间检测的 RMS 窗口（秒） */
export const LEVEL_WINDOW_SECONDS = 0.5;
/** 低于中位数这么多 dB 的开头算前奏（level_01 开头有 3s 从 -67dB 渐强到 -42dB 的前奏，留着会让接缝处音量凹陷） */
const LOOP_START_DROP_DB = 12;
/** 低于中位数这么多 dB 的结尾算淡出收尾 */
const LOOP_END_DROP_DB = 8;
/** ebur128 太短的片段测不出积分响度，会给 -70 */
const UNMEASURABLE_LUFS = -70;
const SILENCE_THRESHOLD = '-50dB';

export interface Loudness {
  /** 积分响度 LUFS，片段太短测不出时为 null */
  integrated: number | null;
  /** 采样峰值 dBFS */
  peak: number;
}

export interface LoopBody {
  start: number;
  end: number;
}

/** 达到目标响度需要的增益，但不让峰值超过上限；测不出响度的短音效只按峰值归一化 */
export function computeGain(loudness: Loudness, target: number, extraDb = 0): number {
  if (!Number.isFinite(loudness.peak)) throw new Error('音频是静音的');
  const peakRoom = PEAK_CEILING_DB - loudness.peak;
  const toTarget = loudness.integrated === null ? peakRoom : target - loudness.integrated;
  return Math.min(toTarget, peakRoom) + extraDb;
}

/** 按 RMS 找出正文：跳过开头静音和结尾淡出。trimEnd 是清单里手动再多裁的秒数 */
export function findLoopBody(levels: readonly number[], windowSeconds: number, trimEnd = 0): LoopBody {
  const finite = levels.filter(Number.isFinite).toSorted((a, b) => a - b);
  if (finite.length === 0) throw new Error('音频是静音的');
  const median = finite[Math.floor(finite.length / 2)];
  const startIndex = levels.findIndex((level) => level >= median - LOOP_START_DROP_DB);
  const endIndex = levels.findLastIndex((level) => level >= median - LOOP_END_DROP_DB);
  return { start: startIndex * windowSeconds, end: (endIndex + 1) * windowSeconds - trimEnd };
}

/**
 * 无缝循环：把正文最后 crossfade 秒和开头 crossfade 秒做等功率交叉淡化，接在中段后面。
 * 输出 = 中段 [C, L-C) + 混合(尾 → 头)，长度 L-C；播到结尾时正好是头部 [0, C)，接回开头的 C 处无缝。
 */
export function buildLoopFilter(body: LoopBody, crossfade: number): string {
  const length = body.end - body.start;
  if (length <= crossfade * 3) throw new Error(`正文只有 ${length.toFixed(1)}s，不够做 ${crossfade}s 交叉淡化`);
  const tailStart = (length - crossfade).toFixed(3);
  return [
    `[0:a]atrim=start=${body.start.toFixed(3)}:end=${body.end.toFixed(3)},asetpts=PTS-STARTPTS,asplit=3[a][b][c]`,
    `[a]atrim=end=${crossfade},asetpts=PTS-STARTPTS[head]`,
    `[b]atrim=start=${crossfade}:end=${tailStart},asetpts=PTS-STARTPTS[mid]`,
    `[c]atrim=start=${tailStart},asetpts=PTS-STARTPTS[tail]`,
    `[tail][head]acrossfade=d=${crossfade}:c1=qsin:c2=qsin[mix]`,
    '[mid][mix]concat=n=2:v=0:a=1[out]',
  ].join(';');
}

/** 单次播放的音效：去掉首尾静音，减少触发延迟和包体 */
export function buildOneShotFilter(): string {
  const trimStart = `silenceremove=start_periods=1:start_threshold=${SILENCE_THRESHOLD}`;
  return `[0:a]${trimStart},areverse,${trimStart},areverse[out]`;
}

/** 每个条目的整形滤镜；null 表示原样保留（环境音由接口生成为无缝循环，裁剪反而会破坏接缝） */
export function buildShapeFilter(entry: AudioEntry, levels: readonly number[]): string | null {
  if (entry.category === 'ambience') return null;
  if (entry.category === 'sfx') return buildOneShotFilter();
  const body = findLoopBody(levels, LEVEL_WINDOW_SECONDS, entry.trimEnd);
  return buildLoopFilter(body, entry.loopCrossfade ?? 3);
}

/** 解析 astats + ametadata=print 输出的逐窗口 RMS（dB） */
export function parseLevels(output: string): number[] {
  return [...output.matchAll(/RMS_level=(\S+)/g)].map((match) =>
    match[1] === '-inf' ? Number.NEGATIVE_INFINITY : Number.parseFloat(match[1]),
  );
}

/** 解析 ebur128=peak=sample 的汇总 */
export function parseLoudness(output: string): Loudness {
  const integrated = [...output.matchAll(/^\s+I:\s+(-?[\d.]+) LUFS/gm)].at(-1);
  const peak = [...output.matchAll(/^\s+Peak:\s+(-?[\d.]+|-inf) dBFS/gm)].at(-1);
  if (!integrated || !peak) throw new Error('无法解析 ebur128 输出');
  const lufs = Number.parseFloat(integrated[1]);
  return {
    integrated: lufs <= UNMEASURABLE_LUFS ? null : lufs,
    peak: peak[1] === '-inf' ? Number.NEGATIVE_INFINITY : Number.parseFloat(peak[1]),
  };
}
