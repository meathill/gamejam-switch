import { describe, expect, it } from 'vitest';
import type { RawImage } from './bounds.ts';
import { buildMask, chunkOffsets, nodeToWorld, polygonArea, simplifyPolygon, traceContours } from './contour.ts';

function makeImage(width: number, height: number, opaquePixels: Array<[number, number]>): RawImage {
  const data = new Uint8Array(width * height * 4);
  for (const [x, y] of opaquePixels) data[(y * width + x) * 4 + 3] = 255;
  return { data, width, height, channels: 4 };
}

function maskFromGrid(rows: string[]): { grid: Uint8Array; cols: number; rows: number } {
  const cols = rows[0].length;
  const grid = new Uint8Array(cols * rows.length);
  rows.forEach((row, y) => {
    [...row].forEach((cell, x) => {
      grid[y * cols + x] = cell === '#' ? 1 : 0;
    });
  });
  return { grid, cols, rows: rows.length };
}

describe('buildMask', () => {
  it('把 alpha 按 cell 平均下采样，过半记为实', () => {
    // 2×2 cell：第一个 cell 3/4 实，第二个 1/4 实
    const image = makeImage(4, 2, [
      [0, 0],
      [1, 0],
      [0, 1],
      [2, 0],
    ]);
    const mask = buildMask(image, 2);
    expect(Array.from(mask.grid)).toEqual([1, 0]);
    expect(mask.cols).toBe(2);
    expect(mask.rows).toBe(1);
  });

  it('边缘不足一个 cell 的部分按实际像素平均', () => {
    const image = makeImage(3, 4, [
      [2, 0],
      [2, 1],
    ]);
    const mask = buildMask(image, 2);
    // 只有最右 1px 宽的 cell（x=2, y=0..1）满 → [0, 1, 0, 0]
    expect(Array.from(mask.grid)).toEqual([0, 1, 0, 0]);
  });
});

describe('traceContours', () => {
  it('单个矩形返回一个外轮廓', () => {
    const contours = traceContours(maskFromGrid(['....', '.##.', '.##.', '....']));
    expect(contours).toHaveLength(1);
    // marching squares 走边中点，2×2 块的轮廓是切角的八边形
    expect(contours[0]).toHaveLength(8);
    expect(polygonArea(contours[0])).toBeCloseTo(3.5);
  });

  it('L 形返回一个贴合的轮廓', () => {
    const contours = traceContours(maskFromGrid(['##.', '#..', '#..']));
    expect(contours).toHaveLength(1);
    // L 形外轮廓 10 个顶点（含切角），面积 3.5
    expect(contours[0]).toHaveLength(10);
    expect(polygonArea(contours[0])).toBeCloseTo(3.5);
  });

  it('两个分离的块返回两个轮廓', () => {
    const contours = traceContours(maskFromGrid(['##...', '##...', '...##', '...##']));
    expect(contours).toHaveLength(2);
  });

  it('洞被忽略，只返回外轮廓，简化后是方形', () => {
    const contours = traceContours(maskFromGrid(['#####', '#...#', '#...#', '#...#', '#####']));
    expect(contours).toHaveLength(1);
    expect(polygonArea(contours[0])).toBeCloseTo(24.5);
    expect(simplifyPolygon(contours[0], 1)).toHaveLength(4);
  });
});

describe('simplifyPolygon', () => {
  it('共线的中间点被去掉', () => {
    const square = [
      { x: 0, y: 0 },
      { x: 1, y: 0 },
      { x: 2, y: 0 },
      { x: 3, y: 0 },
      { x: 3, y: 3 },
      { x: 0, y: 3 },
    ];
    const simplified = simplifyPolygon(square, 0.5);
    expect(simplified).toHaveLength(4);
    expect(simplified).toContainEqual({ x: 0, y: 0 });
    expect(simplified).toContainEqual({ x: 3, y: 3 });
  });

  it('保留超过 epsilon 的拐点', () => {
    const zigzag = [
      { x: 0, y: 0 },
      { x: 2, y: 2 },
      { x: 4, y: 0 },
      { x: 4, y: 4 },
      { x: 0, y: 4 },
    ];
    expect(simplifyPolygon(zigzag, 0.5)).toHaveLength(5);
  });

  it('三角形不再简化', () => {
    const triangle = [
      { x: 0, y: 0 },
      { x: 4, y: 0 },
      { x: 2, y: 3 },
    ];
    expect(simplifyPolygon(triangle, 1)).toEqual(triangle);
  });
});

describe('nodeToWorld', () => {
  it('节点坐标换算：((节点 + 0.5) * cell + 裁切偏移) * scale', () => {
    // 节点 (1, 0) 是 cell(1,0) 的中心 → 原图 (6, 2)，加偏移 (10, 20) → 世界 (24, 33)
    expect(nodeToWorld({ x: 1, y: 0 }, { x: 10, y: 20 }, 4, 1.5)).toEqual({ x: 24, y: 33 });
  });
});

describe('chunkOffsets', () => {
  it('不超过上限时整块返回', () => {
    expect(chunkOffsets(3000, 4096)).toEqual([[0, 3000]]);
  });

  it('超过上限平均切块，每块不超过上限且无缝覆盖', () => {
    const offsets = chunkOffsets(4289, 4096);
    expect(offsets).toHaveLength(2);
    expect(offsets[0]).toEqual([0, 2145]);
    expect(offsets[1]).toEqual([2145, 2144]);
    expect(offsets.reduce((sum, [, size]) => sum + size, 0)).toBe(4289);
    for (const [, size] of offsets) expect(size).toBeLessThanOrEqual(4096);
  });

  it('三倍以上也覆盖完整', () => {
    const offsets = chunkOffsets(9000, 4096);
    expect(offsets).toHaveLength(3);
    const last = offsets[offsets.length - 1];
    expect(last[0] + last[1]).toBe(9000);
  });
});
