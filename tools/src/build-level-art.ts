// 关卡美术管线：art/backgrounds/glacier/NN_name.png（5120×2880 整幅分层原画）
//   → 裁掉透明边、按原图分辨率输出（游戏里放大 1.5 倍），超过 4096 的边切块
//   → solid 层从 alpha 生成碰撞多边形（cell 下采样 → marching squares → RDP 简化）
//   → 清单写 game/data/level_art/<name>.json，layers 按从后往前排序（NN 大的在前）
import { mkdir, writeFile } from 'node:fs/promises';
import path from 'node:path';
import sharp from 'sharp';
import { type Bounds, findOpaqueBounds } from './bounds.ts';
import { buildMask, chunkOffsets, nodeToWorld, polygonArea, simplifyPolygon, traceContours } from './contour.ts';

interface LayerConfig {
  /** 对应的 LevelSchema 层：background / terrain / props */
  layer: 'background' | 'terrain' | 'props';
  /** 是否生成碰撞多边形 */
  solid: boolean;
  /** alpha 下采样的 cell 边长（原图像素），默认 4；细线条的层用 2 */
  cell?: number;
  /** 把 x 范围内高于 y 的轮廓顶点压到 y：画里下挖地面、描边沿比视觉地面高的区域用（世界坐标） */
  sink?: { x: [number, number]; y: number };
}

interface Chunk {
  file: string;
  /** 世界坐标 [x, y, w, h] */
  rect: [number, number, number, number];
}

interface ManifestLayer {
  name: string;
  layer: string;
  solid: boolean;
  chunks: Chunk[];
  polygons?: number[][][];
}

const ROOT = path.resolve(import.meta.dirname, '../..');
const SCALE = 1.5;
const CANVAS = { width: 5120, height: 2880 };
const MAX_CHUNK = 4096;
const DEFAULT_CELL = 4;
/** RDP 简化的容差（节点坐标，≈1 个 cell） */
const RDP_EPSILON = 1;
/** 丢弃面积小于该值的碎片轮廓（节点坐标²） */
const MIN_POLYGON_AREA = 8;
const ALPHA_THRESHOLD = 8;

// 冰川源头关卡：按从后往前的顺序排（NN 大的在后，先写 30 再写 01）
const LEVELS: Record<string, { sourceDir: string; layers: Record<string, LayerConfig> }> = {
  glacier: {
    sourceDir: 'art/backgrounds/glacier',
    layers: {
      '30_hill': { layer: 'background', solid: false },
      '29_cave_m': { layer: 'background', solid: false },
      '28_column_g': { layer: 'background', solid: false },
      '27_lake_j': { layer: 'background', solid: false },
      '26_shaft_b': { layer: 'background', solid: false },
      '25_ice_chunk_b': { layer: 'background', solid: false },
      '24_ladder_b': { layer: 'background', solid: false },
      '23_route_h_lower': { layer: 'terrain', solid: true, cell: 2 },
      '22_route_h_upper': { layer: 'terrain', solid: true, cell: 2 },
      '21_slab_l': { layer: 'terrain', solid: true },
      // S 营地帐篷下的雪面描边沿（2660）比画面里读出来的地面（~2700）高出一截，角色站着像浮空
      '20_slabs': { layer: 'terrain', solid: true, sink: { x: [0, 1480], y: 2700 } },
      '19_ground_lower': { layer: 'terrain', solid: true },
      '18_lift_g': { layer: 'props', solid: false },
      '17_pool_k': { layer: 'props', solid: false },
      '16_column_k': { layer: 'props', solid: false },
      '15_pedestal_k': { layer: 'props', solid: false },
      '14_stones_k': { layer: 'props', solid: false },
      '13_station_i': { layer: 'props', solid: false },
      '12_gate_e': { layer: 'props', solid: false },
      '11_pavilion_l': { layer: 'props', solid: false },
      '10_flag_i': { layer: 'props', solid: false },
      '09_flag_l': { layer: 'props', solid: false },
      '08_flag_c': { layer: 'props', solid: false },
      '07_flag_d': { layer: 'props', solid: false },
      '06_ice_block_c': { layer: 'background', solid: false },
      '05_hut_c': { layer: 'props', solid: false },
      '04_stairs': { layer: 'terrain', solid: true, cell: 2 },
      '03_tent': { layer: 'props', solid: false },
      '02_telescope': { layer: 'props', solid: false },
      '01_stones_c': { layer: 'props', solid: false },
    },
  },
};

// 按切块表把裁好的图切成 ≤4096 的 PNG，返回各块的世界坐标 rect
async function writeChunks(cropped: Buffer, bounds: Bounds, name: string, outputDir: string): Promise<Chunk[]> {
  const width = bounds.right - bounds.left;
  const height = bounds.bottom - bounds.top;
  const raw = { raw: { width, height, channels: 4 as const } };
  const columns = chunkOffsets(width, MAX_CHUNK);
  const rows = chunkOffsets(height, MAX_CHUNK);
  const chunks: Chunk[] = [];
  let index = 0;
  for (const [top, chunkHeight] of rows) {
    for (const [left, chunkWidth] of columns) {
      const file = `${name}${columns.length * rows.length > 1 ? `_${index}` : ''}.png`;
      await sharp(cropped, raw)
        .extract({ left, top, width: chunkWidth, height: chunkHeight })
        .png({ compressionLevel: 9 })
        .toFile(path.join(outputDir, file));
      chunks.push({
        file: `res://assets/levels/glacier/${file}`,
        rect: [
          round((bounds.left + left) * SCALE),
          round((bounds.top + top) * SCALE),
          round(chunkWidth * SCALE),
          round(chunkHeight * SCALE),
        ],
      });
      index += 1;
    }
  }
  return chunks;
}

// solid 层：alpha → cell 网格 → marching squares 外轮廓 → RDP 简化 → 世界坐标多边形
function buildPolygons(cropped: Buffer, bounds: Bounds, cell: number, sink?: LayerConfig['sink']): number[][][] {
  const width = bounds.right - bounds.left;
  const height = bounds.bottom - bounds.top;
  const mask = buildMask({ data: cropped, width, height, channels: 4 }, cell);
  const offset = { x: bounds.left, y: bounds.top };
  return traceContours(mask)
    .filter((loop) => polygonArea(loop) >= MIN_POLYGON_AREA)
    .map((loop) =>
      simplifyPolygon(loop, RDP_EPSILON).map((point) => {
        const world = nodeToWorld(point, offset, cell, SCALE);
        if (sink && world.x >= sink.x[0] && world.x <= sink.x[1] && world.y < sink.y) {
          return [world.x, sink.y];
        }
        return [world.x, world.y];
      }),
    );
}

for (const [levelName, level] of Object.entries(LEVELS)) {
  const outputDir = path.join(ROOT, 'game/assets/levels', levelName);
  await mkdir(outputDir, { recursive: true });
  const manifestLayers: ManifestLayer[] = [];
  for (const [name, config] of Object.entries(level.layers)) {
    const source = path.join(ROOT, level.sourceDir, `${name}.png`);
    const { data, info } = await sharp(source).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
    const bounds = findOpaqueBounds(
      { data, width: info.width, height: info.height, channels: info.channels },
      ALPHA_THRESHOLD,
    );
    if (!bounds) {
      console.warn(`  ${name}：全透明，跳过`);
      continue;
    }
    const width = bounds.right - bounds.left;
    const height = bounds.bottom - bounds.top;
    const cropped = await sharp(data, { raw: { width: info.width, height: info.height, channels: 4 } })
      .extract({ left: bounds.left, top: bounds.top, width, height })
      .ensureAlpha()
      .raw()
      .toBuffer();
    const chunks = await writeChunks(cropped, bounds, name, outputDir);
    const polygons = config.solid
      ? buildPolygons(cropped, bounds, config.cell ?? DEFAULT_CELL, config.sink)
      : undefined;
    manifestLayers.push({ name, layer: config.layer, solid: config.solid, chunks, polygons });
    console.log(
      `  ${name} ${width}×${height} @(${bounds.left},${bounds.top}) → ${chunks.length} 块` +
        (polygons ? `，${polygons.length} 个多边形 ${polygons.map((p) => p.length).join('/')} 点` : ''),
    );
  }
  const manifest = {
    scale: SCALE,
    size: [CANVAS.width * SCALE, CANVAS.height * SCALE],
    layers: manifestLayers,
  };
  const manifestPath = path.join(ROOT, 'game/data/level_art', `${levelName}.json`);
  await mkdir(path.dirname(manifestPath), { recursive: true });
  await writeFile(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);
  console.log(`  → ${path.relative(ROOT, manifestPath)}`);
}

function round(value: number): number {
  return Math.round(value * 2) / 2;
}
