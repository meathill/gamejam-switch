// 关卡美术管线用的纯几何函数：alpha → 碰撞多边形。
// 约定：
//   - mask 的“节点”是 cell 中心，节点坐标 (x, y) 对应原图像素 ((x + 0.5) * cell, (y + 0.5) * cell)
//   - marching squares 产生的轮廓保持“实心在有手边”，y 向下的坐标里外轮廓面积为正，洞为负
//   - 世界坐标 = (裁切偏移 + 原图像素) * scale

import type { RawImage } from './bounds.ts';

export interface GridPoint {
  x: number;
  y: number;
}

export interface Mask {
  /** 每个 cell 平均 alpha 超过阈值记为 1，按行排列 */
  grid: Uint8Array;
  cols: number;
  rows: number;
}

// marching squares 的边中点
const T = 0;
const R = 1;
const B = 2;
const L = 3;

// 每个 case（TL=8 TR=4 BR=2 BL=1 为实）发出的有向段：from → to，保持实心在有手边。
// 每条段连两个相邻边中点；共享中点在一侧是终点、另一侧是起点，串起来正好是闭合环。
const CASES: Array<Array<[number, number]>> = [
  /* 0  */ [],
  /* 1  */ [[L, B]],
  /* 2  */ [[B, R]],
  /* 3  */ [[L, R]],
  /* 4  */ [[R, T]],
  /* 5  */ [
    [T, L],
    [B, R],
  ],
  /* 6  */ [[B, T]],
  /* 7  */ [[L, T]],
  /* 8  */ [[T, L]],
  /* 9  */ [[T, B]],
  /* 10 */ [
    [R, T],
    [L, B],
  ],
  /* 11 */ [[T, R]],
  /* 12 */ [[R, L]],
  /* 13 */ [[R, B]],
  /* 14 */ [[B, L]],
  /* 15 */ [],
];

const EDGE_MIDPOINTS: GridPoint[] = [
  { x: 0.5, y: 0 }, // T
  { x: 1, y: 0.5 }, // R
  { x: 0.5, y: 1 }, // B
  { x: 0, y: 0.5 }, // L
];

// 把 RGBA 图按 cell 下采样成 0/1 网格：cell 内平均 alpha 超过 threshold 记为实
export function buildMask(image: RawImage, cell: number, threshold = 0.5): Mask {
  const { data, width, height, channels } = image;
  const cols = Math.ceil(width / cell);
  const rows = Math.ceil(height / cell);
  const grid = new Uint8Array(cols * rows);
  for (let row = 0; row < rows; row++) {
    const y0 = row * cell;
    const y1 = Math.min(y0 + cell, height);
    for (let col = 0; col < cols; col++) {
      const x0 = col * cell;
      const x1 = Math.min(x0 + cell, width);
      let sum = 0;
      for (let y = y0; y < y1; y++) {
        const rowOffset = y * width * channels;
        for (let x = x0; x < x1; x++) sum += data[rowOffset + x * channels + channels - 1];
      }
      if (sum / ((y1 - y0) * (x1 - x0) * 255) >= threshold) grid[row * cols + col] = 1;
    }
  }
  return { grid, cols, rows };
}

// marching squares 描所有外轮廓，忽略洞。返回闭合多边形（节点坐标，不重复首尾点）
export function traceContours(mask: Mask): GridPoint[][] {
  const { grid, cols, rows } = mask;
  // 有向段：起点 → 终点，都是节点网格的边中点坐标
  const segments: Array<{ from: GridPoint; to: GridPoint }> = [];
  const starts = new Map<string, number>();
  const key = (point: GridPoint) => `${point.x},${point.y}`;
  // 网格四周视为空（裁切后的图层边缘必有实心像素），保证贴边区域的轮廓也能闭合
  const nodeAt = (x: number, y: number) => (x < 0 || y < 0 || x >= cols || y >= rows ? 0 : grid[y * cols + x]);
  for (let y = -1; y < rows; y++) {
    for (let x = -1; x < cols; x++) {
      const index = nodeAt(x, y) * 8 + nodeAt(x + 1, y) * 4 + nodeAt(x + 1, y + 1) * 2 + nodeAt(x, y + 1);
      for (const [from, to] of CASES[index]) {
        const segment = {
          from: { x: x + EDGE_MIDPOINTS[from].x, y: y + EDGE_MIDPOINTS[from].y },
          to: { x: x + EDGE_MIDPOINTS[to].x, y: y + EDGE_MIDPOINTS[to].y },
        };
        starts.set(key(segment.from), segments.length);
        segments.push(segment);
      }
    }
  }
  const used = new Uint8Array(segments.length);
  const loops: GridPoint[][] = [];
  for (let index = 0; index < segments.length; index++) {
    if (used[index]) continue;
    const loop: GridPoint[] = [];
    let current = index;
    let closed = false;
    while (!used[current]) {
      used[current] = 1;
      const segment = segments[current];
      loop.push(segment.from);
      const next = starts.get(key(segment.to));
      if (next === index) {
        closed = true;
        break;
      }
      if (next === undefined || used[next]) break;
      current = next;
    }
    // 每个中点一侧是终点一侧是起点，正常必然闭合成环回到出发点；提前中断的是残段，丢弃
    if (closed && polygonArea(loop) > 0) loops.push(loop);
  }
  return loops;
}

export function polygonArea(points: GridPoint[]): number {
  let sum = 0;
  for (let index = 0; index < points.length; index++) {
    const next = (index + 1) % points.length;
    sum += points[index].x * points[next].y - points[next].x * points[index].y;
  }
  return sum / 2;
}

// Ramer–Douglas–Peucker 简化闭合多边形：从最远的对径点劈成两条开链分别简化
export function simplifyPolygon(points: GridPoint[], epsilon: number): GridPoint[] {
  if (points.length <= 3) return points.slice();
  let farthest = 0;
  let maxDistance = -1;
  for (let index = 1; index < points.length; index++) {
    const distance = (points[index].x - points[0].x) ** 2 + (points[index].y - points[0].y) ** 2;
    if (distance > maxDistance) {
      maxDistance = distance;
      farthest = index;
    }
  }
  const first = rdpOpen([...points.slice(0, farthest + 1)], epsilon);
  const second = rdpOpen([...points.slice(farthest), points[0]], epsilon);
  return [...first.slice(0, -1), ...second.slice(0, -1)];
}

function rdpOpen(points: GridPoint[], epsilon: number): GridPoint[] {
  if (points.length <= 2) return points.slice();
  const from = points[0];
  const to = points[points.length - 1];
  let farthest = -1;
  let maxDistance = epsilon;
  for (let index = 1; index + 1 < points.length; index++) {
    const distance = pointToLineDistance(points[index], from, to);
    if (distance > maxDistance) {
      maxDistance = distance;
      farthest = index;
    }
  }
  if (farthest < 0) return [from, to];
  return [...rdpOpen(points.slice(0, farthest + 1), epsilon).slice(0, -1), ...rdpOpen(points.slice(farthest), epsilon)];
}

function pointToLineDistance(point: GridPoint, from: GridPoint, to: GridPoint): number {
  const dx = to.x - from.x;
  const dy = to.y - from.y;
  const lengthSquared = dx * dx + dy * dy;
  if (lengthSquared === 0) return Math.hypot(point.x - from.x, point.y - from.y);
  const t = ((point.x - from.x) * dx + (point.y - from.y) * dy) / lengthSquared;
  const clamped = Math.max(0, Math.min(1, t));
  return Math.hypot(point.x - (from.x + clamped * dx), point.y - (from.y + clamped * dy));
}

// 节点坐标 → 世界坐标：(裁切偏移 + (节点坐标 + 0.5) * cell) * scale
export function nodeToWorld(point: GridPoint, offset: GridPoint, cell: number, scale: number): GridPoint {
  return {
    x: round((offset.x + (point.x + 0.5) * cell) * scale),
    y: round((offset.y + (point.y + 0.5) * cell) * scale),
  };
}

// 把 length 平均切成每段不超过 maxSize 的偏移表：[[offset, size], ...]
export function chunkOffsets(length: number, maxSize: number): Array<[number, number]> {
  const count = Math.ceil(length / maxSize);
  const size = Math.ceil(length / count);
  const offsets: Array<[number, number]> = [];
  for (let offset = 0; offset < length; offset += size) {
    offsets.push([offset, Math.min(size, length - offset)]);
  }
  return offsets;
}

function round(value: number): number {
  return Math.round(value * 2) / 2;
}
