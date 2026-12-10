/**
 * 点与方格（Dots and Boxes）纯规则内核，不依赖 ArkUI。
 *
 * 支持"不规则地图"：点阵仍是 dots × dots，但只有 cells 里标记为 true 的方格算地盘。
 * 一条边只有在相邻至少一个方格属于地盘时才存在（hasH / hasV），画不存在的边会被拒绝。
 */

export const NONE: number = 0;
export const BLUE: number = 1;
export const PINK: number = 2;
export const DRAW: number = 3;

/** 横线 */
export const EDGE_H: number = 0;
/** 竖线 */
export const EDGE_V: number = 1;

/** 一次落笔：画了哪条边、谁画的、圈住了哪些方格 */
export class Move {
  readonly kind: number;
  readonly row: number;
  readonly col: number;
  readonly player: number;
  readonly claimed: number[];

  constructor(kind: number, row: number, col: number, player: number, claimed: number[]) {
    this.kind = kind;
    this.row = row;
    this.col = col;
    this.player = player;
    this.claimed = claimed;
  }
}

/** 悔棋用的快照 */
class Snapshot {
  readonly h: number[];
  readonly v: number[];
  readonly owners: number[];
  readonly current: number;
  readonly winner: number;

  constructor(h: number[], v: number[], owners: number[], current: number, winner: number) {
    this.h = h;
    this.v = v;
    this.owners = owners;
    this.current = current;
    this.winner = winner;
  }
}

/**
 * 点阵是 dots × dots 个点，方格是 (dots-1) × (dots-1) 个。
 * 横线数组 h 长度 dots*(dots-1)，下标 row*(dots-1)+col。
 * 竖线数组 v 长度 (dots-1)*dots，下标 row*dots+col。
 * 方格 owners 长度 (dots-1)^2，下标 r*(dots-1)+c；cells 同尺寸，标记这一格是否属于地盘。
 */
export class DotsAndBoxes {
  readonly dots: number;
  readonly boxes: number;
  /** 地盘：true = 这一格是方格，false = 地图上的空洞 */
  readonly cells: boolean[];

  h: number[] = [];
  v: number[] = [];
  owners: number[] = [];
  current: number = BLUE;
  winner: number = NONE;
  history: Move[] = [];

  private snapshots: Snapshot[] = [];

  /**
   * @param dots 点阵边长（点个数）
   * @param cells 可选地盘掩码，长度 (dots-1)^2；不传就是整块矩形
   */
  constructor(dots: number = 3, cells?: boolean[]) {
    this.dots = dots < 2 ? 2 : dots;
    this.boxes = this.dots - 1;
    const count: number = this.boxes * this.boxes;
    if (cells !== undefined && cells.length === count) {
      this.cells = cells.slice();
    } else {
      const full: boolean[] = new Array<boolean>(count);
      for (let i = 0; i < count; i++) {
        full[i] = true;
      }
      this.cells = full;
    }
    this.reset(BLUE);
  }

  reset(startPlayer: number): void {
    const hCount: number = this.dots * (this.dots - 1);
    const vCount: number = (this.dots - 1) * this.dots;
    const bCount: number = this.boxes * this.boxes;
    this.h = new Array<number>(hCount).fill(0);
    this.v = new Array<number>(vCount).fill(0);
    this.owners = new Array<number>(bCount).fill(0);
    this.current = startPlayer;
    this.winner = NONE;
    this.history = [];
    this.snapshots = [];
  }

  /** 地盘的方格总数（不规则地图时小于 boxes*boxes） */
  get totalBoxes(): number {
    let n: number = 0;
    for (let i = 0; i < this.cells.length; i++) {
      if (this.cells[i]) {
        n += 1;
      }
    }
    return n;
  }

  get moveCount(): number {
    return this.history.length;
  }

  get isOver(): boolean {
    return this.winner !== NONE;
  }

  hIndex(row: number, col: number): number {
    return row * this.boxes + col;
  }

  vIndex(row: number, col: number): number {
    return row * this.dots + col;
  }

  inHBounds(row: number, col: number): boolean {
    return row >= 0 && row < this.dots && col >= 0 && col < this.boxes;
  }

  inVBounds(row: number, col: number): boolean {
    return row >= 0 && row < this.boxes && col >= 0 && col < this.dots;
  }

  /** 这一格是否属于地盘 */
  isCell(r: number, c: number): boolean {
    if (r < 0 || r >= this.boxes || c < 0 || c >= this.boxes) {
      return false;
    }
    return this.cells[r * this.boxes + c];
  }

  /** 这条横线是否存在（至少挨着一格地盘） */
  hasH(row: number, col: number): boolean {
    if (!this.inHBounds(row, col)) {
      return false;
    }
    return this.isCell(row, col) || this.isCell(row - 1, col);
  }

  /** 这条竖线是否存在（至少挨着一格地盘） */
  hasV(row: number, col: number): boolean {
    if (!this.inVBounds(row, col)) {
      return false;
    }
    return this.isCell(row, col) || this.isCell(row, col - 1);
  }

  isHDrawn(row: number, col: number): boolean {
    return this.hasH(row, col) && this.h[this.hIndex(row, col)] !== 0;
  }

  isVDrawn(row: number, col: number): boolean {
    return this.hasV(row, col) && this.v[this.vIndex(row, col)] !== 0;
  }

  owner(r: number, c: number): number {
    if (!this.isCell(r, c)) {
      return 0;
    }
    return this.owners[r * this.boxes + c];
  }

  scoreOf(player: number): number {
    let n: number = 0;
    for (let i = 0; i < this.owners.length; i++) {
      if (this.owners[i] === player) {
        n += 1;
      }
    }
    return n;
  }

  get blueScore(): number {
    return this.scoreOf(BLUE);
  }

  get pinkScore(): number {
    return this.scoreOf(PINK);
  }

  lastMove(): Move | undefined {
    if (this.history.length === 0) {
      return undefined;
    }
    return this.history[this.history.length - 1];
  }

  /** 画横线：row 行点、col 与 col+1 点之间 */
  drawH(row: number, col: number): boolean {
    if (this.isOver || !this.hasH(row, col) || this.isHDrawn(row, col)) {
      return false;
    }
    this.apply(EDGE_H, row, col);
    return true;
  }

  /** 画竖线：col 列点、row 与 row+1 点之间 */
  drawV(row: number, col: number): boolean {
    if (this.isOver || !this.hasV(row, col) || this.isVDrawn(row, col)) {
      return false;
    }
    this.apply(EDGE_V, row, col);
    return true;
  }

  private apply(kind: number, row: number, col: number): void {
    this.snapshots.push(new Snapshot(this.h.slice(), this.v.slice(), this.owners.slice(),
      this.current, this.winner));

    const player: number = this.current;
    if (kind === EDGE_H) {
      this.h[this.hIndex(row, col)] = player;
    } else {
      this.v[this.vIndex(row, col)] = player;
    }

    const claimed: number[] = this.collectBoxes(kind, row, col, player);
    this.history.push(new Move(kind, row, col, player, claimed));

    // 圈住方格就再来一笔，否则换人
    if (claimed.length === 0) {
      this.current = player === BLUE ? PINK : BLUE;
    } else {
      this.current = player;
    }

    if (this.blueScore + this.pinkScore >= this.totalBoxes) {
      if (this.blueScore > this.pinkScore) {
        this.winner = BLUE;
      } else if (this.pinkScore > this.blueScore) {
        this.winner = PINK;
      } else {
        this.winner = DRAW;
      }
    }
  }

  private collectBoxes(kind: number, row: number, col: number, player: number): number[] {
    const found: number[] = [];
    if (kind === EDGE_H) {
      // 这条横线上方和下方的方格
      this.tryClaim(row - 1, col, player, found);
      this.tryClaim(row, col, player, found);
    } else {
      this.tryClaim(row, col - 1, player, found);
      this.tryClaim(row, col, player, found);
    }
    return found;
  }

  private tryClaim(r: number, c: number, player: number, found: number[]): void {
    if (!this.isCell(r, c)) {
      return;
    }
    if (this.owners[r * this.boxes + c] !== 0) {
      return;
    }
    const top: boolean = this.isHDrawn(r, c);
    const bottom: boolean = this.isHDrawn(r + 1, c);
    const left: boolean = this.isVDrawn(r, c);
    const right: boolean = this.isVDrawn(r, c + 1);
    if (top && bottom && left && right) {
      this.owners[r * this.boxes + c] = player;
      found.push(r * this.boxes + c);
    }
  }

  undo(): Move | undefined {
    if (this.history.length === 0) {
      return undefined;
    }
    const snap: Snapshot | undefined = this.snapshots.pop();
    const move: Move = this.history.pop() as Move;
    if (snap !== undefined) {
      this.h = snap.h;
      this.v = snap.v;
      this.owners = snap.owners;
      this.current = snap.current;
      this.winner = snap.winner;
    }
    return move;
  }

  /** 某个方格已经画了几条边，用来给 UI 提示 */
  sidesDrawn(r: number, c: number): number {
    let n: number = 0;
    if (this.isHDrawn(r, c)) {
      n += 1;
    }
    if (this.isHDrawn(r + 1, c)) {
      n += 1;
    }
    if (this.isVDrawn(r, c)) {
      n += 1;
    }
    if (this.isVDrawn(r, c + 1)) {
      n += 1;
    }
    return n;
  }
}
