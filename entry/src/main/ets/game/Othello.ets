export const BOARD_SIZE: number = 8;
export const EMPTY: number = 0;
export const NONE: number = 0;
export const BLACK: number = 1;
export const WHITE: number = 2;
export const DRAW: number = 3;

const DIRS: number[][] = [
  [-1, -1], [-1, 0], [-1, 1],
  [0, -1], [0, 1],
  [1, -1], [1, 0], [1, 1]
];

/** 一手棋：落子点、执行方、被翻转的格子索引。 */
export class Move {
  readonly index: number;
  readonly player: number;
  readonly flipped: number[];

  constructor(index: number, player: number, flipped: number[]) {
    this.index = index;
    this.player = player;
    this.flipped = flipped;
  }
}

/** 悔棋用的完整快照，一次落子前压栈。 */
class Snapshot {
  cells: number[];
  current: number;
  winner: number;

  constructor(cells: number[], current: number, winner: number) {
    this.cells = cells;
    this.current = current;
    this.winner = winner;
  }
}

/**
 * 黑白棋（奥赛罗）规则内核，不依赖 ArkUI，可单独用 node 跑测试。
 * 8×8，黑先行；标准开局四子居中交叉摆：白在 (3,3)(4,4)，黑在 (3,4)(4,3)。
 * 一方无处可落时自动轮空，双方都无处可落则按子数判胜负。
 */
export class OthelloGame {
  readonly size: number = BOARD_SIZE;
  cells: number[] = [];
  current: number = BLACK;
  winner: number = NONE;
  history: Move[] = [];
  /** 上一手是否导致了对方轮空 */
  passed: boolean = false;

  private stack: Snapshot[] = [];

  constructor() {
    this.reset(true);
  }

  reset(blackFirst: boolean): void {
    this.cells = new Array<number>(BOARD_SIZE * BOARD_SIZE).fill(EMPTY);
    this.set(3, 3, WHITE);
    this.set(4, 4, WHITE);
    this.set(3, 4, BLACK);
    this.set(4, 3, BLACK);
    this.current = blackFirst ? BLACK : WHITE;
    this.winner = NONE;
    this.history = [];
    this.stack = [];
    this.passed = false;
    // 极端情况：某一方开局就无子可下（正常不会发生），这里兜一次
    this.settleTurn();
  }

  indexOf(row: number, col: number): number {
    return row * BOARD_SIZE + col;
  }

  inBounds(row: number, col: number): boolean {
    return row >= 0 && row < BOARD_SIZE && col >= 0 && col < BOARD_SIZE;
  }

  at(row: number, col: number): number {
    if (!this.inBounds(row, col)) {
      return EMPTY;
    }
    return this.cells[this.indexOf(row, col)];
  }

  private set(row: number, col: number, player: number): void {
    if (this.inBounds(row, col)) {
      this.cells[this.indexOf(row, col)] = player;
    }
  }

  get moveCount(): number {
    return this.history.length;
  }

  get isOver(): boolean {
    return this.winner !== NONE;
  }

  opponent(player: number): number {
    return player === BLACK ? WHITE : BLACK;
  }

  score(player: number): number {
    let n: number = 0;
    for (let i = 0; i < this.cells.length; i++) {
      if (this.cells[i] === player) {
        n += 1;
      }
    }
    return n;
  }

  get blackCount(): number {
    return this.score(BLACK);
  }

  get whiteCount(): number {
    return this.score(WHITE);
  }

  /** 若 player 在 (row,col) 落子，会翻转哪些格子（不含落子点本身）。 */
  flipsFor(row: number, col: number, player: number): number[] {
    const result: number[] = [];
    if (!this.inBounds(row, col) || this.at(row, col) !== EMPTY) {
      return result;
    }
    for (let d = 0; d < DIRS.length; d++) {
      const dr: number = DIRS[d][0];
      const dc: number = DIRS[d][1];
      const line: number[] = [];
      let r: number = row + dr;
      let c: number = col + dc;
      while (this.inBounds(r, c) && this.at(r, c) === this.opponent(player)) {
        line.push(this.indexOf(r, c));
        r += dr;
        c += dc;
      }
      if (line.length > 0 && this.inBounds(r, c) && this.at(r, c) === player) {
        for (let i = 0; i < line.length; i++) {
          result.push(line[i]);
        }
      }
    }
    return result;
  }

  isLegal(row: number, col: number, player: number): boolean {
    return this.flipsFor(row, col, player).length > 0;
  }

  legalMovesFor(player: number): number[] {
    const list: number[] = [];
    for (let i = 0; i < this.cells.length; i++) {
      if (this.cells[i] !== EMPTY) {
        continue;
      }
      const row: number = Math.floor(i / BOARD_SIZE);
      const col: number = i % BOARD_SIZE;
      if (this.isLegal(row, col, player)) {
        list.push(i);
      }
    }
    return list;
  }

  hasMove(player: number): boolean {
    for (let i = 0; i < this.cells.length; i++) {
      if (this.cells[i] !== EMPTY) {
        continue;
      }
      if (this.isLegal(Math.floor(i / BOARD_SIZE), i % BOARD_SIZE, player)) {
        return true;
      }
    }
    return false;
  }

  /** 落子；成功返回 true 并把状态推进到下一个行动方。 */
  place(row: number, col: number): boolean {
    if (this.isOver || !this.inBounds(row, col)) {
      return false;
    }
    const flipped: number[] = this.flipsFor(row, col, this.current);
    if (flipped.length === 0) {
      return false;
    }
    this.stack.push(new Snapshot(this.cells.slice(), this.current, this.winner));

    const player: number = this.current;
    const idx: number = this.indexOf(row, col);
    this.cells[idx] = player;
    for (let i = 0; i < flipped.length; i++) {
      this.cells[flipped[i]] = player;
    }
    this.history.push(new Move(idx, player, flipped));

    this.current = this.opponent(player);
    this.passed = false;
    this.settleTurn();
    return true;
  }

  /** 处理「无子可下」的轮空，并判定终局。 */
  private settleTurn(): void {
    const other: number = this.opponent(this.current);
    if (!this.hasMove(this.current) && this.hasMove(other)) {
      this.current = other;
      this.passed = true;
      return;
    }
    if (!this.hasMove(this.current) && !this.hasMove(other)) {
      const b: number = this.score(BLACK);
      const w: number = this.score(WHITE);
      this.winner = b > w ? BLACK : (w > b ? WHITE : DRAW);
    }
  }

  undo(): Move | undefined {
    const snap: Snapshot | undefined = this.stack.pop();
    const last: Move | undefined = this.history.pop();
    if (snap === undefined || last === undefined) {
      return undefined;
    }
    this.cells = snap.cells;
    this.current = snap.current;
    this.winner = snap.winner;
    this.passed = false;
    return last;
  }

  lastMove(): Move | undefined {
    return this.history.length === 0 ? undefined : this.history[this.history.length - 1];
  }
}
