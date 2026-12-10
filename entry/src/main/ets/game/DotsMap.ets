/**
 * 点与方格的地图：可以是矩形，也可以是几块矩形拼出来的不规则形状。
 * 地图用 rows × cols 个方格表示，最多 MAX_MAP_SIZE × MAX_MAP_SIZE。
 */

/** 地图最大边长（格） */
export const MAX_MAP_SIZE: number = 8;

/** 线性同余随机，给定 seed 结果固定，便于测试复现 */
class Lcg {
  private state: number;

  constructor(seed: number) {
    let s: number = Math.floor(seed) >>> 0;
    if (s === 0) {
      s = 0x9e3779b9;
    }
    this.state = s;
  }

  next(): number {
    this.state = (this.state * 1664525 + 1013904223) >>> 0;
    return this.state / 4294967296;
  }

  /** [0, n) 的整数 */
  int(n: number): number {
    if (n <= 1) {
      return 0;
    }
    return Math.floor(this.next() * n);
  }
}

function clamp(v: number, lo: number, hi: number): number {
  if (v < lo) {
    return lo;
  }
  return v > hi ? hi : v;
}

/** 在 grid（cols 列）上把矩形涂成 true */
function fillRect(grid: boolean[], cols: number, r0: number, c0: number, rh: number, rw: number): void {
  for (let r = r0; r < r0 + rh; r++) {
    for (let c = c0; c < c0 + rw; c++) {
      grid[r * cols + c] = true;
    }
  }
}

function listCells(grid: boolean[]): number[] {
  const out: number[] = [];
  for (let i = 0; i < grid.length; i++) {
    if (grid[i]) {
      out.push(i);
    }
  }
  return out;
}

/** 取最大的一块四连通区域，保证地图本身连成一片 */
function largestComponent(grid: boolean[], rows: number, cols: number): number[] {
  const seen: boolean[] = new Array<boolean>(grid.length).fill(false);
  let best: number[] = [];
  for (let start = 0; start < grid.length; start++) {
    if (!grid[start] || seen[start]) {
      continue;
    }
    const queue: number[] = [start];
    const comp: number[] = [];
    seen[start] = true;
    while (queue.length > 0) {
      const idx: number = queue.pop() as number;
      comp.push(idx);
      const r: number = Math.floor(idx / cols);
      const c: number = idx % cols;
      const neighbours: number[] = [idx - cols, idx + cols, r > 0 ? idx - 1 : -1, c < cols - 1 ? idx + 1 : -1];
      for (let k = 0; k < neighbours.length; k++) {
        const nb: number = neighbours[k];
        if (nb >= 0 && nb < grid.length && grid[nb] && !seen[nb]) {
          seen[nb] = true;
          queue.push(nb);
        }
      }
    }
    if (comp.length > best.length) {
      best = comp;
    }
  }
  return best;
}

/**
 * 一局的地图。
 * - rows / cols：方格行数、列数（已归一化，左上角是 (0,0)）
 * - cells：长度 rows*cols，true = 这一格是地盘
 * - dots：内核用的方形点阵边长 = max(rows, cols) + 1
 * - mask：长度 (dots-1)^2，给 DotsAndBoxes 用的地盘掩码
 */
export class DotsMap {
  readonly rows: number;
  readonly cols: number;
  readonly cells: boolean[];
  readonly dots: number;
  readonly mask: boolean[];

  constructor(rows: number, cols: number, cells: boolean[]) {
    this.rows = rows;
    this.cols = cols;
    this.cells = cells;
    const dots: number = (rows > cols ? rows : cols) + 1;
    this.dots = dots;
    const side: number = dots - 1;
    const mask: boolean[] = new Array<boolean>(side * side).fill(false);
    for (let r = 0; r < rows; r++) {
      for (let c = 0; c < cols; c++) {
        if (cells[r * cols + c]) {
          mask[r * side + c] = true;
        }
      }
    }
    this.mask = mask;
  }

  /** 地盘的方格数 */
  get boxCount(): number {
    let n: number = 0;
    for (let i = 0; i < this.cells.length; i++) {
      if (this.cells[i]) {
        n += 1;
      }
    }
    return n;
  }
}

/** 规整的 n × n 地图（3×3 / 4×4 / 5×5） */
export function rectMap(size: number): DotsMap {
  const n: number = size < 2 ? 2 : size;
  const cells: boolean[] = new Array<boolean>(n * n).fill(true);
  return new DotsMap(n, n, cells);
}

/**
 * 随机地图：在 maxSize × maxSize 以内，用 2~4 个矩形叠在一起，取最大连通块，
 * 再归一化到左上角。同样 seed 一定得到同样的地图。
 */
export function generateMap(seed: number, maxSize: number = MAX_MAP_SIZE): DotsMap {
  const limit: number = maxSize < 4 ? 4 : maxSize;
  const rnd: Lcg = new Lcg(seed * 2654435761 + 12345);

  for (let attempt = 0; attempt < 80; attempt++) {
    const rowCount: number = 4 + rnd.int(limit - 3);
    const colCount: number = 4 + rnd.int(limit - 3);
    const grid: boolean[] = new Array<boolean>(rowCount * colCount).fill(false);

    // 第一块：2×2 起，四周随机
    const rectCount: number = 3 + rnd.int(3);
    let rh: number = 2 + rnd.int(Math.min(5, rowCount - 1));
    let rw: number = 2 + rnd.int(Math.min(5, colCount - 1));
    let r0: number = rnd.int(rowCount - rh + 1);
    let c0: number = rnd.int(colCount - rw + 1);
    fillRect(grid, colCount, r0, c0, rh, rw);

    // 后面的块都压在某一个已有格子上，保证连得上
    for (let k = 1; k < rectCount; k++) {
      const list: number[] = listCells(grid);
      const anchor: number = list[rnd.int(list.length)];
      const ar: number = Math.floor(anchor / colCount);
      const ac: number = anchor % colCount;
      rh = 1 + rnd.int(Math.min(6, rowCount));
      rw = 1 + rnd.int(Math.min(6, colCount));
      r0 = clamp(ar - rnd.int(rh), 0, rowCount - rh);
      c0 = clamp(ac - rnd.int(rw), 0, colCount - rw);
      fillRect(grid, colCount, r0, c0, rh, rw);
    }

    const comp: number[] = largestComponent(grid, rowCount, colCount);
    if (comp.length < 8) {
      continue;
    }

    let minR: number = rowCount;
    let maxR: number = -1;
    let minC: number = colCount;
    let maxC: number = -1;
    for (let i = 0; i < comp.length; i++) {
      const r: number = Math.floor(comp[i] / colCount);
      const c: number = comp[i] % colCount;
      minR = Math.min(minR, r);
      maxR = Math.max(maxR, r);
      minC = Math.min(minC, c);
      maxC = Math.max(maxC, c);
    }
    const rows: number = maxR - minR + 1;
    const cols: number = maxC - minC + 1;
    if (rows < 2 || cols < 2) {
      continue;
    }

    const cells: boolean[] = new Array<boolean>(rows * cols).fill(false);
    let filled: number = 0;
    for (let i = 0; i < comp.length; i++) {
      const r: number = Math.floor(comp[i] / colCount) - minR;
      const c: number = comp[i] % colCount - minC;
      cells[r * cols + c] = true;
      filled += 1;
    }
    // 形状要像「几块拼起来的」：包围盒里至少留一个缺口，别退化成整块矩形
    if (filled >= rows * cols && attempt < 70) {
      continue;
    }
    return new DotsMap(rows, cols, cells);
  }

  // 兜底：3×3 的 L 形（5 格）
  const fallback: boolean[] = [
    true, true, true,
    true, false, false,
    true, false, false
  ];
  return new DotsMap(3, 3, fallback);
}
