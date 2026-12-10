/**
 * 飞机棋 / 空中霸王 —— 纯规则内核，不 import 任何 ArkUI。
 *
 * 棋盘 size×size（默认 10×10）。每方 3 架飞机，飞机是 5 格：
 *           机头
 *        机翼·机身·机翼
 *           机尾
 * 只有打中「机头」才算击落；打中机身只是击伤（o），不会击落。
 */

/** 一方的飞机数量 */
export const PLANE_COUNT: number = 3;
/** 每架飞机占的格子数 */
export const PLANE_CELLS: number = 5;
/** 默认棋盘边长 */
export const GRID_SIZE: number = 10;

/** 机头朝上 */
export const DIR_UP: number = 0;
/** 机头朝右 */
export const DIR_RIGHT: number = 1;
/** 机头朝下 */
export const DIR_DOWN: number = 2;
/** 机头朝左 */
export const DIR_LEFT: number = 3;

/** 格子没被打过 */
export const SHOT_NONE: number = 0;
/** 打空 */
export const SHOT_MISS: number = 1;
/** 打中机身（击伤） */
export const SHOT_BODY: number = 2;
/** 打中机头（击落） */
export const SHOT_NOSE: number = 3;
/** 被击落的飞机露出来的机身格 */
export const SHOT_DOWN_BODY: number = 4;

/** 一架飞机：锚点在机身，dir 表示机头朝向 */
export class Plane {
  readonly row: number;
  readonly col: number;
  readonly dir: number;
  /** 5 个格子的下标（第一个是机头） */
  readonly cells: number[];
  /** 是否已被击落 */
  down: boolean = false;

  constructor(row: number, col: number, dir: number, cells: number[]) {
    this.row = row;
    this.col = col;
    this.dir = dir;
    this.cells = cells;
  }

  get nose(): number {
    return this.cells[0];
  }
}

/** 方向名，给 UI 显示用 */
export function dirName(dir: number): string {
  if (dir === DIR_RIGHT) {
    return '朝右';
  }
  if (dir === DIR_DOWN) {
    return '朝下';
  }
  if (dir === DIR_LEFT) {
    return '朝左';
  }
  return '朝上';
}

/** 下一个方向（点「旋转」时用） */
export function nextDir(dir: number): number {
  return (dir + 1) % 4;
}

/**
 * 算出以 (row,col) 为机身、机头朝 dir 的飞机的 5 个格子。
 * 越界返回空数组。第一个元素是机头。
 */
export function planeCells(row: number, col: number, dir: number, size: number = GRID_SIZE): number[] {
  let noseRow: number = row;
  let noseCol: number = col;
  let tailRow: number = row;
  let tailCol: number = col;
  let wingRow1: number = row;
  let wingCol1: number = col;
  let wingRow2: number = row;
  let wingCol2: number = col;

  if (dir === DIR_UP) {
    noseRow = row - 1;
    tailRow = row + 1;
    wingCol1 = col - 1;
    wingCol2 = col + 1;
  } else if (dir === DIR_RIGHT) {
    noseCol = col + 1;
    tailCol = col - 1;
    wingRow1 = row - 1;
    wingRow2 = row + 1;
  } else if (dir === DIR_DOWN) {
    noseRow = row + 1;
    tailRow = row - 1;
    wingCol1 = col - 1;
    wingCol2 = col + 1;
  } else {
    noseCol = col - 1;
    tailCol = col + 1;
    wingRow1 = row - 1;
    wingRow2 = row + 1;
  }

  const rows: number[] = [noseRow, row, wingRow1, wingRow2, tailRow];
  const cols: number[] = [noseCol, col, wingCol1, wingCol2, tailCol];
  const out: number[] = [];
  for (let i = 0; i < rows.length; i++) {
    if (rows[i] < 0 || rows[i] >= size || cols[i] < 0 || cols[i] >= size) {
      return [];
    }
    out.push(rows[i] * size + cols[i]);
  }
  return out;
}

/** 一方的场地：摆飞机 + 记录被打过的格子 */
export class PlaneBoard {
  readonly size: number;
  readonly planes: Plane[] = [];
  /** 每格属于哪架飞机（-1 表示空） */
  private owner: number[] = [];
  /** 每格的射击结果 */
  readonly shots: number[] = [];

  constructor(size: number = GRID_SIZE) {
    this.size = size;
    this.owner = new Array<number>(size * size).fill(-1);
    this.shots = new Array<number>(size * size).fill(SHOT_NONE);
  }

  get planeCount(): number {
    return this.planes.length;
  }

  get ready(): boolean {
    return this.planes.length === PLANE_COUNT;
  }

  get downCount(): number {
    let n: number = 0;
    for (let i = 0; i < this.planes.length; i++) {
      if (this.planes[i].down) {
        n += 1;
      }
    }
    return n;
  }

  get remaining(): number {
    return PLANE_COUNT - this.downCount;
  }

  get allDown(): boolean {
    return this.planes.length === PLANE_COUNT && this.downCount === PLANE_COUNT;
  }

  planeAt(index: number): number {
    return this.owner[index];
  }

  /** 该位置能不能摆（不越界、不压别的飞机） */
  canPlace(row: number, col: number, dir: number): boolean {
    const cells: number[] = planeCells(row, col, dir, this.size);
    if (cells.length === 0 || this.planes.length >= PLANE_COUNT) {
      return false;
    }
    for (let i = 0; i < cells.length; i++) {
      if (this.owner[cells[i]] >= 0) {
        return false;
      }
    }
    return true;
  }

  place(row: number, col: number, dir: number): boolean {
    if (!this.canPlace(row, col, dir)) {
      return false;
    }
    const cells: number[] = planeCells(row, col, dir, this.size);
    const plane: Plane = new Plane(row, col, dir, cells);
    const id: number = this.planes.length;
    for (let i = 0; i < cells.length; i++) {
      this.owner[cells[i]] = id;
    }
    this.planes.push(plane);
    return true;
  }

  /** 撤掉最后摆的一架，已打过的格子保持原样 */
  removeLast(): boolean {
    if (this.planes.length === 0) {
      return false;
    }
    const plane: Plane = this.planes[this.planes.length - 1];
    for (let i = 0; i < plane.cells.length; i++) {
      this.owner[plane.cells[i]] = -1;
      this.shots[plane.cells[i]] = SHOT_NONE;
    }
    this.planes.pop();
    return true;
  }

  /** 随机把 3 架飞机摆好（seed 相同则结果相同） */
  randomFill(seed: number): void {
    this.planes.length = 0;
    this.owner.fill(-1);
    this.shots.fill(SHOT_NONE);
    let s: number = seed >>> 0;
    const next: () => number = (): number => {
      s = (s * 1664525 + 1013904223) >>> 0;
      return s / 4294967296;
    };
    let guard: number = 0;
    while (this.planes.length < PLANE_COUNT && guard < 20000) {
      guard += 1;
      const row: number = Math.floor(next() * this.size);
      const col: number = Math.floor(next() * this.size);
      const dir: number = Math.floor(next() * 4);
      this.place(row, col, dir);
    }
  }

  /**
   * 打这一格。
   * 返回 SHOT_MISS / SHOT_BODY / SHOT_NOSE（击落）/ SHOT_NONE（重复或越界，无效）。
   * 击落时把整架飞机的格子都翻出来。
   */
  shoot(index: number): number {
    if (index < 0 || index >= this.owner.length) {
      return SHOT_NONE;
    }
    if (this.shots[index] !== SHOT_NONE) {
      return SHOT_NONE;
    }
    const id: number = this.owner[index];
    if (id < 0) {
      this.shots[index] = SHOT_MISS;
      return SHOT_MISS;
    }
    const plane: Plane = this.planes[id];
    if (index === plane.nose) {
      plane.down = true;
      this.shots[index] = SHOT_NOSE;
      // 击落后把机身格子露出来
      for (let i = 1; i < plane.cells.length; i++) {
        if (this.shots[plane.cells[i]] === SHOT_NONE) {
          this.shots[plane.cells[i]] = SHOT_DOWN_BODY;
        }
      }
      return SHOT_NOSE;
    }
    this.shots[index] = SHOT_BODY;
    return SHOT_BODY;
  }

  /** 统计打空的格子数（UI 上算命中率用） */
  get missCount(): number {
    let n: number = 0;
    for (let i = 0; i < this.shots.length; i++) {
      if (this.shots[i] === SHOT_MISS) {
        n += 1;
      }
    }
    return n;
  }
}
