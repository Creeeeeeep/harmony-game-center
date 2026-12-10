/**
 * 五子棋规则内核（纯逻辑，不依赖 ArkUI）。
 * 与界面完全解耦，便于单测；后续新增棋类游戏可复用同样的分层。
 */

export const NONE: number = 0;
export const BLACK: number = 1;
export const WHITE: number = 2;
export const DRAW: number = 3;
export const BOARD_SIZE: number = 15;

/** 一步落子记录。 */
export class Move {
  index: number;
  player: number;
  row: number;
  col: number;

  constructor(index: number, player: number, row: number, col: number) {
    this.index = index;
    this.player = player;
    this.row = row;
    this.col = col;
  }
}

/** 对局状态机：落子、判胜、悔棋、重开。 */
export class GomokuGame {
  readonly size: number;
  cells: number[] = [];
  history: Move[] = [];
  current: number = BLACK;
  /** 0 = 未结束，BLACK/WHITE = 胜方，DRAW = 和棋 */
  winner: number = NONE;
  /** 命中五连的格子索引，用于界面高亮。 */
  winLine: number[] = [];

  constructor(size: number = BOARD_SIZE) {
    this.size = size;
    this.reset(true);
  }

  reset(blackFirst: boolean): void {
    const total: number = this.size * this.size;
    const next: number[] = [];
    for (let i = 0; i < total; i++) {
      next.push(NONE);
    }
    this.cells = next;
    this.history = [];
    this.current = blackFirst ? BLACK : WHITE;
    this.winner = NONE;
    this.winLine = [];
  }

  get moveCount(): number {
    return this.history.length;
  }

  get isOver(): boolean {
    return this.winner !== NONE;
  }

  indexOf(row: number, col: number): number {
    return row * this.size + col;
  }

  inBounds(row: number, col: number): boolean {
    return row >= 0 && row < this.size && col >= 0 && col < this.size;
  }

  at(row: number, col: number): number {
    if (!this.inBounds(row, col)) {
      return -1;
    }
    return this.cells[this.indexOf(row, col)];
  }

  isEmpty(row: number, col: number): boolean {
    return this.at(row, col) === NONE;
  }

  lastMove(): Move | undefined {
    if (this.history.length === 0) {
      return undefined;
    }
    return this.history[this.history.length - 1];
  }

  /**
   * 落子。非法落子（越界、已占、对局已结束）返回 false。
   */
  place(row: number, col: number): boolean {
    if (this.isOver || !this.inBounds(row, col) || !this.isEmpty(row, col)) {
      return false;
    }
    const idx: number = this.indexOf(row, col);
    const player: number = this.current;
    this.cells[idx] = player;
    this.history.push(new Move(idx, player, row, col));

    const line: number[] = this.findWinLine(row, col, player);
    if (line.length >= 5) {
      this.winner = player;
      this.winLine = line;
    } else if (this.history.length >= this.size * this.size) {
      this.winner = DRAW;
    } else {
      this.current = player === BLACK ? WHITE : BLACK;
    }
    return true;
  }

  /**
   * 悔棋一步。对局结束后不允许悔棋。
   */
  undo(): Move | undefined {
    if (this.isOver || this.history.length === 0) {
      return undefined;
    }
    const last: Move = this.history.pop() as Move;
    this.cells[last.index] = NONE;
    this.current = last.player;
    return last;
  }

  /**
   * 以 (row,col) 为落点，沿四个方向统计连子，返回命中的五连坐标。
   */
  private findWinLine(row: number, col: number, player: number): number[] {
    const dirs: number[][] = [[0, 1], [1, 0], [1, 1], [1, -1]];
    for (let d = 0; d < dirs.length; d++) {
      const dr: number = dirs[d][0];
      const dc: number = dirs[d][1];
      const line: number[] = [];
      line.push(this.indexOf(row, col));
      // 正向
      let r: number = row + dr;
      let c: number = col + dc;
      while (this.inBounds(r, c) && this.at(r, c) === player) {
        line.push(this.indexOf(r, c));
        r += dr;
        c += dc;
      }
      // 反向
      r = row - dr;
      c = col - dc;
      while (this.inBounds(r, c) && this.at(r, c) === player) {
        line.unshift(this.indexOf(r, c));
        r -= dr;
        c -= dc;
      }
      if (line.length >= 5) {
        // 只取命中五连的那一段，长连也截到 5 个用于高亮起点
        return line;
      }
    }
    return [];
  }
}
