import { describe, expect, it } from 'vitest';
import type { AudioEntry } from './catalog.ts';
import { buildRequest, createClient, ElevenLabsError, type FetchLike, hashEntry, MODELS } from './elevenlabs.ts';

const SOUND: AudioEntry = { id: 'jump', category: 'sfx', engine: 'sound', seconds: 0.5, prompt: 'jump' };
const MUSIC: AudioEntry = { id: 'title', category: 'music', engine: 'music', seconds: 90, prompt: 'piano' };

function fakeFetch(responses: Response[]) {
  const calls: { url: string; init: RequestInit }[] = [];
  const fetch: FetchLike = async (url, init) => {
    calls.push({ url, init });
    const response = responses.shift();
    if (!response) throw new Error('no more responses');
    return response;
  };
  return { fetch, calls };
}

const noSleep = async () => {};

describe('buildRequest', () => {
  it('builds a sound effect request with model, duration and influence', () => {
    const request = buildRequest(SOUND);
    expect(request.url).toMatch(/\/v1\/sound-generation\?output_format=mp3_44100_128$/);
    expect(request.body).toEqual({
      text: 'jump',
      duration_seconds: 0.5,
      prompt_influence: 0.3,
      loop: false,
      model_id: MODELS.sound,
    });
  });

  it('requests seamless loops for ambience', () => {
    expect(buildRequest({ ...SOUND, category: 'ambience' }).body.loop).toBe(true);
  });

  it('builds an instrumental music request in milliseconds', () => {
    const request = buildRequest(MUSIC);
    expect(request.url).toMatch(/\/v1\/music\?/);
    expect(request.body).toEqual({
      prompt: 'piano',
      music_length_ms: 90000,
      model_id: MODELS.music,
      force_instrumental: true,
    });
  });
});

describe('hashEntry', () => {
  it('changes when anything sent to the api changes, not when post-processing changes', () => {
    expect(hashEntry(SOUND)).toBe(hashEntry({ ...SOUND, gainDb: -3, trimEnd: 1 }));
    expect(hashEntry(SOUND)).not.toBe(hashEntry({ ...SOUND, prompt: 'jump!' }));
    expect(hashEntry(SOUND)).not.toBe(hashEntry({ ...SOUND, seconds: 0.6 }));
  });
});

describe('createClient', () => {
  it('sends the api key header and returns audio bytes with the song id', async () => {
    const { fetch, calls } = fakeFetch([new Response(new Uint8Array([1, 2, 3]), { headers: { 'song-id': 's1' } })]);
    const client = createClient({ apiKey: 'key', fetch, sleep: noSleep });
    const result = await client.generate(MUSIC);
    expect([...result.audio]).toEqual([1, 2, 3]);
    expect(result.songId).toBe('s1');
    expect((calls[0].init.headers as Record<string, string>)['xi-api-key']).toBe('key');
    expect(JSON.parse(calls[0].init.body as string).prompt).toBe('piano');
  });

  it('retries rate limits and server errors, then succeeds', async () => {
    const { fetch, calls } = fakeFetch([
      new Response('busy', { status: 429 }),
      new Response('oops', { status: 503 }),
      new Response(new Uint8Array([9])),
    ]);
    const result = await createClient({ apiKey: 'key', fetch, sleep: noSleep }).generate(SOUND);
    expect(calls).toHaveLength(3);
    expect([...result.audio]).toEqual([9]);
  });

  it('does not retry client errors and surfaces the api detail without the key', async () => {
    const body = JSON.stringify({ detail: { status: 'bad_prompt', message: 'no artists' } });
    const { fetch, calls } = fakeFetch([new Response(body, { status: 400 })]);
    const promise = createClient({ apiKey: 'secret-key', fetch, sleep: noSleep }).generate(MUSIC);
    await expect(promise).rejects.toThrow(ElevenLabsError);
    await expect(promise).rejects.toThrow(/bad_prompt/);
    await expect(promise).rejects.not.toThrow(/secret-key/);
    expect(calls).toHaveLength(1);
  });

  it('gives up after three attempts', async () => {
    const { fetch, calls } = fakeFetch([0, 1, 2].map(() => new Response('', { status: 500 })));
    await expect(createClient({ apiKey: 'k', fetch, sleep: noSleep }).generate(SOUND)).rejects.toThrow(/500/);
    expect(calls).toHaveLength(3);
  });

  it('reads usage, and returns null when the key cannot read the subscription', async () => {
    const ok = fakeFetch([new Response(JSON.stringify({ character_count: 1234 }))]);
    expect(await createClient({ apiKey: 'k', fetch: ok.fetch }).readUsage()).toBe(1234);
    const denied = fakeFetch([new Response('{}', { status: 401 })]);
    expect(await createClient({ apiKey: 'k', fetch: denied.fetch }).readUsage()).toBeNull();
  });
});
