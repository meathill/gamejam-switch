// ElevenLabs API 的最小封装：音效、音乐、订阅用量。fetch 可注入，测试不走网络。
// 出错时只打印接口返回的 detail，不打印请求头（含密钥）。
import { createHash } from 'node:crypto';
import type { AudioEntry } from './catalog.ts';

export const API_BASE = 'https://api.elevenlabs.io';
export const OUTPUT_FORMAT = 'mp3_44100_128';
export const MODELS = { sound: 'eleven_text_to_sound_v3', music: 'music_v2_5' } as const;
const RETRY_STATUSES = new Set([429, 500, 502, 503, 504]);
const MAX_ATTEMPTS = 3;

export type FetchLike = (input: string, init: RequestInit) => Promise<Response>;

export interface ApiRequest {
  url: string;
  body: Record<string, unknown>;
}

export interface GeneratedAudio {
  audio: Uint8Array;
  songId: string | null;
}

export class ElevenLabsError extends Error {
  readonly status: number;

  constructor(status: number, detail: string) {
    super(`ElevenLabs ${status}: ${detail}`);
    this.status = status;
  }
}

export interface ClientOptions {
  apiKey: string;
  fetch?: FetchLike;
  /** 退避等待，测试里替换成立即返回 */
  sleep?: (ms: number) => Promise<void>;
}

/** prompt、时长、模型、参数任一变化都视为需要重新生成 */
export function hashEntry(entry: AudioEntry): string {
  const request = buildRequest(entry);
  return createHash('sha256').update(JSON.stringify(request)).digest('hex').slice(0, 16);
}

export function buildRequest(entry: AudioEntry): ApiRequest {
  if (entry.engine === 'music') {
    return {
      url: `${API_BASE}/v1/music?output_format=${OUTPUT_FORMAT}`,
      body: {
        prompt: entry.prompt,
        music_length_ms: Math.round(entry.seconds * 1000),
        model_id: MODELS.music,
        force_instrumental: true,
      },
    };
  }
  return {
    url: `${API_BASE}/v1/sound-generation?output_format=${OUTPUT_FORMAT}`,
    body: {
      text: entry.prompt,
      duration_seconds: entry.seconds,
      prompt_influence: entry.promptInfluence ?? 0.3,
      loop: entry.category === 'ambience',
      model_id: MODELS.sound,
    },
  };
}

export function createClient(options: ClientOptions) {
  const fetchImpl: FetchLike = options.fetch ?? fetch;
  const sleep = options.sleep ?? ((ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms)));
  const headers = { 'xi-api-key': options.apiKey, 'Content-Type': 'application/json' };

  async function send(url: string, init: RequestInit): Promise<Response> {
    for (let attempt = 1; ; attempt++) {
      const response = await fetchImpl(url, { ...init, headers });
      if (response.ok) return response;
      if (!RETRY_STATUSES.has(response.status) || attempt >= MAX_ATTEMPTS) {
        throw new ElevenLabsError(response.status, await readDetail(response));
      }
      await sleep(2000 * 2 ** (attempt - 1));
    }
  }

  async function generate(entry: AudioEntry): Promise<GeneratedAudio> {
    const request = buildRequest(entry);
    const response = await send(request.url, { method: 'POST', body: JSON.stringify(request.body) });
    return {
      audio: new Uint8Array(await response.arrayBuffer()),
      songId: response.headers.get('song-id') ?? response.headers.get('x-song-id'),
    };
  }

  /** 本计费周期已用的 credits；密钥没有 user_read 权限时返回 null */
  async function readUsage(): Promise<number | null> {
    try {
      const response = await send(`${API_BASE}/v1/user/subscription`, { method: 'GET' });
      const body = (await response.json()) as { character_count?: number };
      return typeof body.character_count === 'number' ? body.character_count : null;
    } catch (error) {
      if (error instanceof ElevenLabsError && (error.status === 401 || error.status === 403)) return null;
      throw error;
    }
  }

  return { generate, readUsage };
}

export type ElevenLabsClient = ReturnType<typeof createClient>;

async function readDetail(response: Response): Promise<string> {
  const text = await response.text();
  try {
    const body = JSON.parse(text) as { detail?: unknown };
    return JSON.stringify(body.detail ?? body).slice(0, 600);
  } catch {
    return text.slice(0, 600);
  }
}
