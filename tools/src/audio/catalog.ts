// 用 ElevenLabs 生成的全部音频。改 prompt / 时长后重新运行 `pnpm run audio:generate` 会只重新生成改动过的条目。
// 生成结果是 art/audio/<category>/<id>.mp3（原始文件，LFS），`pnpm run audio` 再处理成 game/assets/audio/<category>/<id>.ogg。

/** 输出目录，同时决定游戏里的播放方式：music/ambience 循环播放，sfx 单次播放。Web 版只有 music 外置按需下载 */
export type AudioCategory = 'sfx' | 'ambience' | 'music';
/** sound = 音效接口（/v1/sound-generation），music = 音乐接口（/v1/music） */
export type AudioEngine = 'sound' | 'music';

export interface AudioEntry {
  id: string;
  category: AudioCategory;
  engine: AudioEngine;
  prompt: string;
  /** 请求的时长（秒） */
  seconds: number;
  /** 音效接口：0～1，越高越贴近 prompt、变化越少。默认 0.3 */
  promptInfluence?: number;
  /** 后处理：在响度标准化之后再加的增益（dB） */
  gainDb?: number;
  /** 后处理：循环素材结尾交叉淡化回开头的秒数 */
  loopCrossfade?: number;
  /** 后处理：裁掉结尾的秒数（音乐常带收尾，影响循环） */
  trimEnd?: number;
}

type EntryOptions = Pick<AudioEntry, 'promptInfluence' | 'gainDb' | 'loopCrossfade' | 'trimEnd'>;

export const SOUND_SECONDS = { min: 0.5, max: 30 } as const;
export const MUSIC_SECONDS = { min: 3, max: 300 } as const;
const ID_PATTERN = /^[a-z][a-z0-9]*(_[a-z0-9]+)*$/;

function sfx(id: string, seconds: number, prompt: string, options: EntryOptions = {}): AudioEntry {
  return { id, category: 'sfx', engine: 'sound', seconds, prompt, ...options };
}

function music(id: string, seconds: number, prompt: string, options: EntryOptions = {}): AudioEntry {
  return { id, category: 'music', engine: 'music', seconds, prompt, loopCrossfade: 3, ...options };
}

// 音乐统一的结尾要求：纯器乐、能无缝循环
const LOOP_TAIL =
  'Instrumental only. Seamless loop: starts directly in the theme with no intro, no ending, no fade out.';

export const CATALOG: AudioEntry[] = [
  // 音乐：id 与场景 / 关卡 id 一致
  music(
    'title',
    90,
    `Gentle, melancholic yet hopeful solo piano theme for the title screen of a hand-painted watercolor adventure game about a stray cat who uses weather magic to save people in a flooded city. Soft felt piano, warm sustained strings underneath, faint rain texture, slow tempo around 70 BPM, intimate and tender. ${LOOP_TAIL}`,
  ),
  music(
    'level_01',
    80,
    `Melancholic piano and strings for exploring a flooded city in steady rain, cozy watercolor puzzle-platformer. Soft piano melody, legato cello and violins, light pizzicato for curiosity, calm and gentle, 80 BPM, not dramatic. ${LOOP_TAIL}`,
  ),
  music(
    'level_02',
    80,
    `Warm pastoral acoustic music for farm fields and underground irrigation channels, cozy watercolor puzzle-platformer. Fingerpicked acoustic guitar, flute and clarinet melody, soft hand percussion, hopeful and earthy, 90 BPM. ${LOOP_TAIL}`,
  ),
  music(
    'level_03',
    80,
    `Flowing river valley music with a hint of tension, cozy watercolor puzzle-platformer about taming floods. Rippling harp arpeggios, flowing strings, soft low drums pulsing like rushing water, oboe melody, 95 BPM, adventurous but gentle. ${LOOP_TAIL}`,
  ),
  music(
    'level_04',
    80,
    `Ethereal music for a glacier at the source of the river, final level of a cozy watercolor puzzle-platformer. Celesta and music box melody, airy choir pads, shimmering glassy textures, slow and awe-filled, cold but hopeful, 70 BPM. ${LOOP_TAIL}`,
  ),
  // 通关短曲随包加载，所以放 sfx 目录（单次播放），只是用音乐接口生成
  {
    ...music(
      'level_clear',
      7,
      'Short uplifting victory jingle for completing a level in a cozy watercolor game: rising warm piano and harp arpeggio resolving to a bright major chord, soft bell sparkle, gentle strings. Instrumental, one complete short phrase that ends cleanly.',
      { loopCrossfade: 0 },
    ),
    category: 'sfx',
  },

  // 环境音：音效接口的 loop 模式本身就是无缝的
  {
    ...sfx(
      'rain_loop',
      30,
      'Steady heavy rain falling on a quiet flooded city street at night, raindrops on water puddles and rooftops, distant soft gutters, no thunder, no voices',
    ),
    category: 'ambience',
  },

  // 天气
  sfx(
    'weather_switch',
    0.6,
    'Soft magical chime of a small wooden dial clicking to the next notch, gentle sparkle, cozy fantasy game interface',
    { gainDb: -4 },
  ),
  sfx(
    'cast_rain',
    2,
    'A gentle magic spell summoning rain: soft shimmering whoosh, then a short burst of raindrops pattering on water and leaves',
  ),
  sfx(
    'cast_wind',
    2,
    'A magic spell summoning a gust of wind: airy rising whoosh, swirling breeze and rustling leaves, fading out',
  ),
  sfx(
    'cast_snow',
    2,
    'A magic spell summoning snow: delicate crystalline sparkles, soft icy chimes and the cold hush of falling snowflakes',
  ),
  sfx(
    'cast_sun',
    2,
    'A magic spell summoning warm sunlight: bright warm shimmering swell, soft choir-like glow and gentle bell sparkle',
  ),
  sfx('cast_fail', 0.6, 'A soft muted magic fizzle, a short dull puff of a spell that fails, gentle and not harsh', {
    gainDb: -4,
  }),

  // 水
  sfx(
    'water_rise',
    2.5,
    'Water level rising in a flooded street: gurgling, sloshing water filling up, bubbling streams',
  ),
  sfx('water_drain', 2.5, 'Flood water draining away into a drain: swirling gurgle and sucking flow of receding water'),
  sfx('ice_freeze', 1.5, 'A pool of water freezing into ice: crackling and creaking ice forming, crystalline crunch'),
  sfx('ice_thaw', 1.5, 'Ice melting and breaking apart in sunlight: soft cracking, dripping and trickling water'),
  sfx('raft_move', 2, 'A wooden crate floating and drifting across water: water lapping against wood, gentle sloshing'),
  sfx(
    'raft_dock',
    0.8,
    'A floating wooden crate bumping softly against a stone ledge: hollow wooden knock with a small splash',
  ),

  // 机关
  sfx('lever_pull', 0.8, 'Pulling a heavy rusty metal lever: metallic clunk and ratchet'),
  sfx(
    'machine_start',
    2.5,
    'An old drainage pump machine starting up: electric hum rising, motor whirring to life, low rumble',
  ),
  sfx(
    'waterwheel_turn',
    2,
    'A wooden waterwheel turning one notch: creaking wood, clacking gears, water splashing off paddles',
  ),
  sfx('elevator_move', 2.5, 'A small wooden mine elevator moving: creaking ropes, squeaking pulley, rumbling platform'),
  sfx('winch_turn', 1.5, 'A wooden winch turning: ratcheting clicks and creaking rope tightening'),
  sfx(
    'weir_board_fall',
    2.5,
    'A heavy wooden weir board falling over into a river: wooden creak, heavy thud, then rushing water pouring over',
  ),
  sfx('flood_breach', 4, 'A small dam bursting: deep rumble, cracking wood, a massive rushing torrent of flood water'),
  sfx(
    'glacier_collapse',
    4,
    'A glacier collapsing: deep thunderous ice cracking, huge chunks of ice crashing, rumbling avalanche',
  ),
  sfx(
    'gondola_move',
    3,
    'A small cable car bucket gliding along a steel cable over a valley: rolling pulley wheels, humming cable, gentle creak and wind',
  ),
  sfx('slide_move', 3, 'Sliding down a long icy slope: smooth swooshing glide over snow and ice'),
  sfx('fan_start', 2, 'An old ventilation fan starting to spin: whirring blades speeding up, airy whoosh'),
  sfx('light_on', 1, 'A warm lantern lighting up in a dark tunnel: soft whoomp of flame and a gentle warm shimmer'),
  sfx(
    'debris_clear',
    0.8,
    'Pushing away a pile of wet trash and debris: rustling plastic, soggy cardboard, small clatter',
  ),

  // 剧情与目标
  sfx(
    'sprout',
    1.5,
    'A magical seed sprouting from the ground: soft rustling growth, gentle magical sparkle and a warm chime',
  ),
  sfx('rescue', 1.5, 'A heartwarming rescue moment in a cozy game: gentle rising harp arpeggio with soft bell sparkle'),
  sfx('checkpoint', 0.8, 'A soft magical checkpoint chime: two gentle bell notes with a warm shimmer', { gainDb: -4 }),
  sfx('warning', 1.2, 'A tense warning: low creaking wood and an uneasy deep pulse, water pressure building up'),

  // 小猫
  sfx('jump', 0.5, 'A small cat jumping: quick soft paw push-off and a light whoosh', {
    promptInfluence: 0.5,
    gainDb: -8,
  }),
  sfx('land', 0.5, 'A small cat landing softly on wet stone: light soft thump of paws', {
    promptInfluence: 0.5,
    gainDb: -8,
  }),
  sfx('footstep', 0.5, 'A single soft cat paw step on wet pavement, tiny light tap', {
    promptInfluence: 0.6,
    gainDb: -12,
  }),
  sfx('splash', 1, 'A small cat falling into deep water: splash and bubbling plunge'),

  // 界面与转场
  sfx('ui_click', 0.5, 'Soft wooden button click, cozy and warm, very short', { promptInfluence: 0.6, gainDb: -8 }),
  sfx('dialogue_next', 0.5, 'A very soft paper tap for advancing dialogue text, gentle and very short', {
    promptInfluence: 0.6,
    gainDb: -10,
  }),
  sfx(
    'title_whoosh',
    2,
    'A gentle cinematic transition whoosh with soft rain swelling and fading, for a level title card',
  ),
  sfx(
    'ilda_appear',
    3,
    'An ancient tree goddess appearing in the rain: warm magical swell, soft ethereal choir, rustling leaves and a glowing shimmer',
  ),
];

/** 返回所有问题；空数组表示清单合法 */
export function validateCatalog(entries: readonly AudioEntry[]): string[] {
  const errors: string[] = [];
  const seen = new Set<string>();
  for (const entry of entries) {
    if (!ID_PATTERN.test(entry.id)) errors.push(`${entry.id}: id 必须是 snake_case`);
    if (seen.has(entry.id)) errors.push(`${entry.id}: id 重复`);
    seen.add(entry.id);
    const range = entry.engine === 'sound' ? SOUND_SECONDS : MUSIC_SECONDS;
    if (entry.seconds < range.min || entry.seconds > range.max) {
      errors.push(`${entry.id}: 时长 ${entry.seconds}s 超出 ${range.min}～${range.max}s`);
    }
    if (entry.promptInfluence !== undefined && (entry.promptInfluence < 0 || entry.promptInfluence > 1)) {
      errors.push(`${entry.id}: promptInfluence 必须在 0～1`);
    }
    if (entry.engine === 'music' && entry.promptInfluence !== undefined) {
      errors.push(`${entry.id}: 音乐接口不支持 promptInfluence`);
    }
    if (entry.prompt.trim().length === 0) errors.push(`${entry.id}: prompt 为空`);
  }
  return errors;
}

/** 循环播放的素材：music、ambience 目录 */
export function isLooping(entry: AudioEntry): boolean {
  return entry.category !== 'sfx';
}
