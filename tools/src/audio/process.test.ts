import { execFileSync } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { afterAll, describe, expect, it } from 'vitest';
import type { AudioEntry } from './catalog.ts';
import {
  buildLoopFilter,
  buildShapeFilter,
  computeGain,
  findLoopBody,
  PEAK_CEILING_DB,
  parseLevels,
  parseLoudness,
} from './process.ts';

const MUSIC: AudioEntry = { id: 'm', category: 'music', engine: 'music', seconds: 80, prompt: 'x', loopCrossfade: 3 };

describe('computeGain', () => {
  it('moves integrated loudness to the target', () => {
    expect(computeGain({ integrated: -14, peak: -6 }, -18)).toBe(-4);
  });

  it('never pushes the peak over the ceiling', () => {
    expect(computeGain({ integrated: -30, peak: -3 }, -16)).toBe(PEAK_CEILING_DB + 3);
  });

  it('peak-normalises clips too short to measure, then adds the extra gain', () => {
    expect(computeGain({ integrated: null, peak: -10 }, -16, -2)).toBe(PEAK_CEILING_DB + 10 - 2);
  });

  it('rejects silence', () => {
    expect(() => computeGain({ integrated: null, peak: Number.NEGATIVE_INFINITY }, -16)).toThrow(/静音/);
  });
});

describe('findLoopBody', () => {
  // 1s 静音前奏、8s 正文、2s 淡出
  const levels = [-90, -60, ...Array(16).fill(-20), -30, -40, -50, -70];

  it('skips the silent intro and the fade out', () => {
    expect(findLoopBody(levels, 0.5)).toEqual({ start: 1, end: 9 });
  });

  it('applies the manual trimEnd on top', () => {
    expect(findLoopBody(levels, 0.5, 1.5).end).toBe(7.5);
  });

  it('keeps a track without intro or fade whole', () => {
    expect(findLoopBody(Array(10).fill(-15), 0.5)).toEqual({ start: 0, end: 5 });
  });
});

describe('filters', () => {
  it('builds a crossfaded loop from the body', () => {
    const filter = buildLoopFilter({ start: 1, end: 71 }, 3);
    expect(filter).toContain('atrim=start=1.000:end=71.000');
    expect(filter).toContain('atrim=start=3:end=67.000');
    expect(filter).toContain('acrossfade=d=3:c1=qsin:c2=qsin');
  });

  it('refuses a body too short for the crossfade', () => {
    expect(() => buildLoopFilter({ start: 0, end: 8 }, 3)).toThrow(/不够/);
  });

  it('keeps ambience untouched, trims sfx silence and loops music', () => {
    expect(buildShapeFilter({ ...MUSIC, category: 'ambience' }, [])).toBeNull();
    expect(buildShapeFilter({ ...MUSIC, category: 'sfx' }, [])).toContain('silenceremove');
    expect(buildShapeFilter(MUSIC, Array(160).fill(-18))).toContain('acrossfade');
  });
});

describe('parsers', () => {
  it('parses per-window RMS including silence', () => {
    expect(
      parseLevels('frame:0\nlavfi.astats.Overall.RMS_level=-20.5\nframe:1\nlavfi.astats.Overall.RMS_level=-inf\n'),
    ).toEqual([-20.5, Number.NEGATIVE_INFINITY]);
  });

  it('parses the ebur128 summary and treats -70 LUFS as unmeasurable', () => {
    const summary = '  Integrated loudness:\n    I:         -14.6 LUFS\n  Sample peak:\n    Peak:       -0.5 dBFS\n';
    expect(parseLoudness(summary)).toEqual({ integrated: -14.6, peak: -0.5 });
    expect(parseLoudness(summary.replace('-14.6', '-70.0')).integrated).toBeNull();
  });
});

function hasFfmpeg(): boolean {
  try {
    execFileSync('ffmpeg', ['-version'], { stdio: 'ignore' });
    return true;
  } catch {
    return false;
  }
}

describe.skipIf(!hasFfmpeg())('loop filter with ffmpeg', () => {
  const dir = mkdtempSync(path.join(tmpdir(), 'audio-loop-'));
  afterAll(() => rmSync(dir, { recursive: true, force: true }));

  it('outputs body length minus the crossfade', () => {
    const output = path.join(dir, 'loop.wav');
    const filter = buildLoopFilter({ start: 1, end: 13 }, 2);
    execFileSync('ffmpeg', [
      '-v',
      'error',
      '-y',
      '-f',
      'lavfi',
      '-i',
      'sine=f=220:d=15',
      '-filter_complex',
      filter,
      '-map',
      '[out]',
      output,
    ]);
    const duration = Number.parseFloat(
      execFileSync('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', output], {
        encoding: 'utf8',
      }),
    );
    expect(duration).toBeCloseTo(10, 1);
  });
});
