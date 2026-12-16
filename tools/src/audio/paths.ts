import path from 'node:path';
import type { AudioEntry } from './catalog.ts';

export const ROOT = path.resolve(import.meta.dirname, '../../..');
export const LEDGER_FILE = path.join(ROOT, 'tools/audio-ledger.json');

/** ElevenLabs 返回的原始 mp3（LFS） */
export function rawAudioPath(entry: AudioEntry): string {
  return path.join(ROOT, 'art/audio', entry.category, `${entry.id}.mp3`);
}

/** 处理后进游戏的 ogg；路径约定与 game/scripts/audio_cues.gd 一致 */
export function gameAudioPath(entry: AudioEntry): string {
  return path.join(ROOT, 'game/assets/audio', entry.category, `${entry.id}.ogg`);
}
