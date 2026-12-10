/**
 * 毒糖试炼 · 规则内核（v1.2「交换回合 · 三局总分」版）
 *
 * 不 import 任何 ArkUI，可复制成 .ts 直接用 node 跑用例。
 *
 * 规则要点（与 README 一致）：
 * - 9 颗糖（1~9），每局双方各自秘密选 1 颗当自己的毒糖，可以重合。
 * - 自己的毒糖对自己无害，只有对方的毒糖会毒死你；糖果重合时谁抽到都安全。
 * - 起始 1 分，吃下安全糖（普通糖或自己的毒糖）分数 ×2。
 * - 吃糖安全后：对方未收手 → 交换回合；对方已收手 → 仍由你继续。
 * - 收手锁分；对方未收手就换手；双方都收手则比分数结束本局。
 * - 抽到对方毒糖：你本局 0 分，对方拿自己当前/锁定分并赢下本局。
 * - 糖吃光则立即比分数结束本局（不能再收手）。
 * - 本局同分：不记录、不加局数，重开本局，先手不变。
 * - 三局分数相加，总分高者赢；同分进入加赛（先手为第三局败者），加赛分不改三局总分。
 */

export const NONE: number = 0;
export const BLUE: number = 1;
export const PINK: number = 2;

/** 默认糖数 */
export const CANDY_COUNT: number = 9;
/** 常规局数 */
export const MAX_ROUNDS: number = 3;

/** 一局的结算记录（平局不记录） */
export class RoundRecord {
  /** 1..3 为常规局，4 为加赛 */
  round: number = 1;
  overtime: boolean = false;
  scoreBlue: number = 0;
  scorePink: number = 0;
  /** BLUE / PINK */
  winner: number = NONE;
  /** 本局公开的毒糖编号（0 基） */
  poisonBlue: number = -1;
  poisonPink: number = -1;
  /** 结束原因：'poison' 踩毒 / 'fold' 双方收手 / 'empty' 糖吃光 */
  reason: string = '';
}

/** 一次吃糖的结果 */
export class CandyPick {
  /** 抽到的糖（0 基） */
  candy: number = -1;
  /** 是否安全（普通糖或自己的毒糖） */
  safe: boolean = true;
  /** 是否抽到自己的毒糖 */
  ownPoison: boolean = false;
  /** 吃下后自己的分数（踩毒时为 0） */
  score: number = 0;
  /** 吃完后轮到谁（本局已结束时为 NONE） */
  turn: number = NONE;
  /** 吃完后本局是否结束 */
  roundOver: boolean = false;
}

export function otherPlayer(player: number): number {
  return player === BLUE ? PINK : BLUE;
}

export class PoisonGame {
  readonly candyCount: number;

  /** 剩下的糖，true = 还在 */
  remaining: boolean[] = [];
  poisonBlue: number = -1;
  poisonPink: number = -1;

  scoreBlue: number = 1;
  scorePink: number = 1;
  stoppedBlue: boolean = false;
  stoppedPink: boolean = false;

  current: number = BLUE;
  /** 1..3 常规局，4 加赛 */
  round: number = 1;
  overtime: boolean = false;
  firstPlayer: number = BLUE;

  /** 已经分出胜负的局（平局不入账） */
  rounds: RoundRecord[] = [];
  totalBlue: number = 0;
  totalPink: number = 0;
  matchWinner: number = NONE;

  /** 本局是否已结束（等页面点「继续」） */
  roundDone: boolean = false;
  /** 本局平局，需要重开 */
  tieRound: boolean = false;
  roundWinner: number = NONE;
  roundRecord: RoundRecord = new RoundRecord();
  /** 本局结束原因 */
  endReason: string = '';

  private nextFirst: number = BLUE;
  private pendingOvertime: boolean = false;
  private seed: number = 1;

  constructor(candyCount: number = CANDY_COUNT, seed: number = 1) {
    this.candyCount = candyCount > 0 ? candyCount : CANDY_COUNT;
    this.seed = seed >>> 0;
    this.startMatch();
  }

  /** 重开整场 */
  startMatch(): void {
    this.rounds = [];
    this.totalBlue = 0;
    this.totalPink = 0;
    this.matchWinner = NONE;
    this.overtime = false;
    this.pendingOvertime = false;
    this.round = 1;
    this.firstPlayer = BLUE;
    this.beginRound(this.firstPlayer);
  }

  /** 开一局：糖全部回来、分数回到 1、收手状态清空 */
  beginRound(first: number): void {
    this.remaining = [];
    for (let i = 0; i < this.candyCount; i++) {
      this.remaining.push(true);
    }
    this.poisonBlue = -1;
    this.poisonPink = -1;
    this.scoreBlue = 1;
    this.scorePink = 1;
    this.stoppedBlue = false;
    this.stoppedPink = false;
    this.firstPlayer = first;
    this.current = first;
    this.roundDone = false;
    this.tieRound = false;
    this.roundWinner = NONE;
    this.roundRecord = new RoundRecord();
    this.endReason = '';
  }

  /** 选毒糖，返回是否成功（必须是有效编号） */
  setPoison(player: number, index: number): boolean {
    if (this.roundDone || index < 0 || index >= this.candyCount) {
      return false;
    }
    if (player === BLUE) {
      this.poisonBlue = index;
    } else {
      this.poisonPink = index;
    }
    return true;
  }

  /** 双方都选好了毒糖 */
  get poisonsReady(): boolean {
    return this.poisonBlue >= 0 && this.poisonPink >= 0;
  }

  get matchOver(): boolean {
    return this.matchWinner !== NONE;
  }

  get remainingCount(): number {
    let n = 0;
    for (let i = 0; i < this.remaining.length; i++) {
      if (this.remaining[i]) {
        n++;
      }
    }
    return n;
  }

  get blueStopped(): boolean {
    return this.stoppedBlue;
  }

  get pinkStopped(): boolean {
    return this.stoppedPink;
  }

  scoreOf(player: number): number {
    return player === BLUE ? this.scoreBlue : this.scorePink;
  }

  stoppedOf(player: number): boolean {
    return player === BLUE ? this.stoppedBlue : this.stoppedPink;
  }

  poisonedFor(player: number): number {
    return player === BLUE ? this.poisonPink : this.poisonBlue;
  }

  /** 该玩家本局是否还能行动 */
  canAct(player: number): boolean {
    return !this.roundDone && !this.matchOver && this.poisonsReady && !this.stoppedOf(player)
      && this.current === player;
  }

  /** 本局某一局的胜场：先手方 / 后手方 */
  get blueRoundsWon(): number {
    let n = 0;
    for (let i = 0; i < this.rounds.length; i++) {
      if (!this.rounds[i].overtime && this.rounds[i].winner === BLUE) {
        n++;
      }
    }
    return n;
  }

  get pinkRoundsWon(): number {
    let n = 0;
    for (let i = 0; i < this.rounds.length; i++) {
      if (!this.rounds[i].overtime && this.rounds[i].winner === PINK) {
        n++;
      }
    }
    return n;
  }

  /** 从剩下的糖里随机抽一颗（0 基），没有糖返回 -1 */
  nextRandom(): number {
    const left: number[] = [];
    for (let i = 0; i < this.remaining.length; i++) {
      if (this.remaining[i]) {
        left.push(i);
      }
    }
    if (left.length === 0) {
      return -1;
    }
    this.seed = (this.seed * 1664525 + 1013904223) >>> 0;
    return left[this.seed % left.length];
  }

  /** 当前玩家吃一颗糖（随机抽）；不能行动时返回 undefined */
  eat(): CandyPick | undefined {
    if (!this.canAct(this.current)) {
      return undefined;
    }
    const index: number = this.nextRandom();
    if (index < 0) {
      return undefined;
    }
    return this.applyPick(index);
  }

  /** 指定编号吃糖（用例与调试用；正式对局走随机） */
  eatAt(index: number): CandyPick | undefined {
    if (!this.canAct(this.current)) {
      return undefined;
    }
    if (index < 0 || index >= this.candyCount || !this.remaining[index]) {
      return undefined;
    }
    return this.applyPick(index);
  }

  private applyPick(index: number): CandyPick {
    const player: number = this.current;
    this.remaining[index] = false;

    const pick: CandyPick = new CandyPick();
    pick.candy = index;

    const own: number = player === BLUE ? this.poisonBlue : this.poisonPink;
    const deadly: number = this.poisonedFor(player);
    // 两颗毒糖重合时，这颗糖对双方都是「自己的毒糖」，谁抽到都安全
    const overlap: boolean = own >= 0 && own === deadly;
    if (index === deadly && !overlap) {
      // 踩到对方毒糖：本局 0 分，对方拿自己的分数赢下本局
      pick.safe = false;
      pick.score = 0;
      pick.roundOver = true;
      pick.turn = NONE;
      const winner: number = otherPlayer(player);
      const sBlue: number = player === BLUE ? 0 : this.scoreBlue;
      const sPink: number = player === PINK ? 0 : this.scorePink;
      this.finishRound('poison', winner, sBlue, sPink);
      return pick;
    }

    // 安全：普通糖或自己的毒糖
    pick.ownPoison = index === own || overlap;
    if (player === BLUE) {
      this.scoreBlue = this.scoreBlue * 2;
    } else {
      this.scorePink = this.scorePink * 2;
    }
    pick.safe = true;
    pick.score = this.scoreOf(player);

    if (this.remainingCount === 0) {
      // 糖吃光，立即比分数
      pick.roundOver = true;
      pick.turn = NONE;
      this.compareAndFinish('empty');
      return pick;
    }

    // 对方已收手则继续由自己行动，否则换手
    if (!this.stoppedOf(otherPlayer(player))) {
      this.current = otherPlayer(player);
    }
    pick.turn = this.current;
    return pick;
  }

  /** 当前玩家收手；成功返回 true */
  fold(): boolean {
    if (!this.canAct(this.current)) {
      return false;
    }
    const player: number = this.current;
    if (player === BLUE) {
      this.stoppedBlue = true;
    } else {
      this.stoppedPink = true;
    }
    if (this.stoppedBlue && this.stoppedPink) {
      this.compareAndFinish('fold');
      return true;
    }
    this.current = otherPlayer(player);
    return true;
  }

  /** 比较双方分数结算本局 */
  private compareAndFinish(reason: string): void {
    const sBlue: number = this.scoreBlue;
    const sPink: number = this.scorePink;
    if (sBlue === sPink) {
      this.finishRound(reason, NONE, sBlue, sPink);
      return;
    }
    this.finishRound(reason, sBlue > sPink ? BLUE : PINK, sBlue, sPink);
  }

  private finishRound(reason: string, winner: number, sBlue: number, sPink: number): void {
    this.scoreBlue = sBlue;
    this.scorePink = sPink;
    this.roundWinner = winner;
    this.endReason = reason;
    this.roundDone = true;

    const rec: RoundRecord = new RoundRecord();
    rec.round = this.round;
    rec.overtime = this.overtime;
    rec.scoreBlue = sBlue;
    rec.scorePink = sPink;
    rec.winner = winner;
    rec.poisonBlue = this.poisonBlue;
    rec.poisonPink = this.poisonPink;
    rec.reason = reason;
    this.roundRecord = rec;

    if (winner === NONE) {
      // 平局：不计局数、不记分，重开本局（先手不变）
      this.tieRound = true;
      this.nextFirst = this.firstPlayer;
      return;
    }

    this.tieRound = false;
    this.rounds.push(rec);

    if (this.overtime) {
      this.matchWinner = winner;
      return;
    }

    this.totalBlue += sBlue;
    this.totalPink += sPink;

    if (this.round < MAX_ROUNDS) {
      this.nextFirst = otherPlayer(winner);
      return;
    }

    // 三局打完
    this.nextFirst = otherPlayer(winner);
    if (this.totalBlue === this.totalPink) {
      this.pendingOvertime = true;
    } else {
      this.matchWinner = this.totalBlue > this.totalPink ? BLUE : PINK;
    }
  }

  /**
   * 本局结束后推进到下一局（平局重开、三局后加赛、或整场结束）。
   * 返回是否还有下一局要打。
   */
  advance(): boolean {
    if (!this.roundDone) {
      return false;
    }
    if (this.tieRound) {
      this.beginRound(this.firstPlayer);
      return true;
    }
    this.roundDone = false;
    if (this.matchWinner !== NONE) {
      return false;
    }
    if (this.pendingOvertime) {
      this.pendingOvertime = false;
      this.overtime = true;
      this.round = MAX_ROUNDS + 1;
      this.beginRound(this.nextFirst);
      return true;
    }
    this.round += 1;
    this.beginRound(this.nextFirst);
    return true;
  }

  /** 本局结束原因的中文说明 */
  reasonText(): string {
    if (this.endReason === 'poison') {
      return this.roundWinner === BLUE ? '粉方踩到蓝方的毒糖' : '蓝方踩到粉方的毒糖';
    }
    if (this.endReason === 'fold') {
      return '双方都收手，比分数';
    }
    if (this.endReason === 'empty') {
      return '糖吃光了，比分数';
    }
    return '';
  }
}
