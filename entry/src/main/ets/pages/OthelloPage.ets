import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { OthelloGame, Move, NONE, BLACK, WHITE, DRAW, EMPTY } from '../game/Othello';
import { Sfx, getSfx } from '../common/Sfx';

/** 翻转动画时长（毫秒） */
const FLIP_MS: number = 220;
/** 动画帧间隔 */
const FLIP_FRAME_MS: number = 16;

/**
 * 黑白棋对局面：双人同屏，8×8 格子，落子后自动翻转并判胜。
 * 棋盘用 Canvas 绘制，输入用 onTouch 命中格子中心。
 */
@Entry
@Component
struct OthelloPage {
  @StorageLink('othelloBlackWins') blackWins: number = 0;
  @StorageLink('othelloWhiteWins') whiteWins: number = 0;
  @StorageLink('othelloDraws') draws: number = 0;

  @State current: number = BLACK;
  @State winner: number = NONE;
  @State moveCount: number = 0;
  @State blackCount: number = 2;
  @State whiteCount: number = 2;
  @State blackFirst: boolean = true;
  @State hint: string = '黑棋先行，亮圈处可落子';
  @State resultVisible: boolean = true;

  private game: OthelloGame = new OthelloGame();
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  /** 静态层：底板、格线、星位、可落子提示、未在翻转的棋子 */
  private staticCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private sfx: Sfx = getSfx();

  // 可落子提示按局面缓存：只在静态层重画时按 key 判断要不要重算
  private legalCache: number[] = [];
  private legalKey: string = '';

  // 翻转动画状态：哪几个格子、从什么颜色翻过来、起点时间、定时器
  private flipIndexes: number[] = [];
  private flipFromColor: number = WHITE;
  private flipStart: number = 0;
  private flipTimer: number = -1;

  // 由 render() 计算并缓存，供触摸命中使用
  private pad: number = 0;
  private cell: number = 0;
  /** 终局只记一次战绩，悔棋或重开时复位 */
  private counted: boolean = false;

  private boardColor: string = '#2F6B4F';
  private boardDeep: string = '#2B6248';
  private lineColor: string = '#1F4A37';
  private blackColor: string = '#1E1E1E';
  private whiteColor: string = '#F7F5F0';
  private accent: string = '#E8453C';
  private hintColor: string = '#E8C46A';
  private rulesText: string =
    '黑棋先行，在亮圈处落子。\n落子后，夹在两枚己方棋子中间的对方棋子全部翻面。\n一方无处可落时自动轮空，双方都无处可落即终局。\n终局按棋子数判胜，多者胜，相同为和棋。';

  aboutToAppear(): void {
    AppStorage.setOrCreate<number>('othelloBlackWins', this.blackWins);
    AppStorage.setOrCreate<number>('othelloWhiteWins', this.whiteWins);
    AppStorage.setOrCreate<number>('othelloDraws', this.draws);
    this.sfx.init(getContext(this) as common.UIAbilityContext);
    this.restart(true);
  }

  aboutToDisappear(): void {
    this.stopFlipTimer();
    this.sfx.release();
  }

  private restart(blackFirst: boolean): void {
    this.stopFlipTimer();
    this.flipIndexes = [];
    this.blackFirst = blackFirst;
    this.game.reset(blackFirst);
    this.counted = false;
    this.resultVisible = true;
    this.current = this.game.current;
    this.winner = NONE;
    this.moveCount = 0;
    this.blackCount = this.game.blackCount;
    this.whiteCount = this.game.whiteCount;
    this.hint = blackFirst ? '黑棋先行，亮圈处可落子' : '白棋先行，亮圈处可落子';
    this.redraw();
  }

  private sync(): void {
    this.current = this.game.current;
    this.winner = this.game.winner;
    this.moveCount = this.game.moveCount;
    this.blackCount = this.game.blackCount;
    this.whiteCount = this.game.whiteCount;

    if (this.game.winner !== NONE) {
      this.resultVisible = true;
      if (!this.counted) {
        this.counted = true;
        if (this.game.winner === BLACK) {
          this.blackWins += 1;
        } else if (this.game.winner === WHITE) {
          this.whiteWins += 1;
        } else {
          this.draws += 1;
        }
      }
      this.hint = '本局结束，可悔棋复盘';
    } else if (this.game.passed) {
      this.hint = this.game.current === BLACK ? '白棋无处可落，黑棋继续' : '黑棋无处可落，白棋继续';
    } else {
      this.hint = this.game.current === BLACK ? '轮到黑棋' : '轮到白棋';
    }
    this.redraw();
  }

  private resultText(): string {
    if (this.game.winner === DRAW) {
      return `和棋 · ${this.blackCount}:${this.whiteCount}`;
    }
    return this.game.winner === BLACK
      ? `黑棋胜 · ${this.blackCount}:${this.whiteCount}`
      : `白棋胜 · ${this.blackCount}:${this.whiteCount}`;
  }

  private redraw(): void {
    // 状态刷新可能重建 Canvas：统一放到下一帧画一次，避免同一笔状态改动画两遍
    setTimeout(() => {
      this.render();
    }, 0);
  }

  private handleTap(x: number, y: number): void {
    if (this.cell <= 0 || this.game.isOver) {
      return;
    }
    const col: number = Math.floor((x - this.pad) / this.cell);
    const row: number = Math.floor((y - this.pad) / this.cell);
    if (!this.game.inBounds(row, col)) {
      return;
    }
    if (this.game.place(row, col)) {
      const last: Move | undefined = this.game.lastMove();
      this.sfx.play('place');
      if (last !== undefined && last.flipped.length > 0) {
        const from: number = last.player === BLACK ? WHITE : BLACK;
        this.startFlip(last.flipped, from);
        // 翻转音效稍晚一点，和动画同步
        setTimeout(() => {
          this.sfx.play('flip');
        }, 90);
      }
      this.sync();
      if (this.game.winner !== NONE) {
        this.sfx.play('win');
      }
    }
  }

  private startFlip(indexes: number[], from: number): void {
    this.stopFlipTimer();
    this.flipIndexes = indexes;
    this.flipFromColor = from;
    this.flipStart = Date.now();
    // 先把新局面的静态层画出来（翻转子不画），动画帧只刷上层
    this.renderStatic();
    this.flipTimer = setInterval(() => {
      if (Date.now() - this.flipStart >= FLIP_MS) {
        this.stopFlipTimer();
        this.flipIndexes = [];
        // 动画结束把翻转后的颜色落进静态层，再清空上层
        this.renderStatic();
      }
      this.renderFlip();
    }, FLIP_FRAME_MS);
  }

  private stopFlipTimer(): void {
    if (this.flipTimer >= 0) {
      clearInterval(this.flipTimer);
      this.flipTimer = -1;
    }
  }

  /** 返回该格子的翻转进度 0~1；不在翻转中返回 -1 */
  private flipProgress(index: number): number {
    if (this.flipIndexes.length === 0 || this.flipIndexes.indexOf(index) < 0) {
      return -1;
    }
    const p: number = (Date.now() - this.flipStart) / FLIP_MS;
    if (p <= 0) {
      return 0;
    }
    return p >= 1 ? 1 : p;
  }

  private render(): void {
    this.renderStatic();
    this.renderFlip();
  }

  /** 静态层：只在局面变化或尺寸变化时重画 */
  private renderStatic(): void {
    const ctx: CanvasRenderingContext2D = this.staticCtx;
    const size: number = Math.min(ctx.width, ctx.height);
    if (size <= 0) {
      return;
    }
    const pad: number = size * 0.055;
    const cell: number = (size - pad * 2) / this.game.size;
    this.pad = pad;
    this.cell = cell;

    ctx.clearRect(0, 0, ctx.width, ctx.height);

    // 底板
    ctx.fillStyle = this.boardColor;
    ctx.fillRect(0, 0, size, size);

    // 格子底色交替一点点，避免整片死绿
    ctx.fillStyle = this.boardDeep;
    for (let r = 0; r < this.game.size; r++) {
      for (let c = 0; c < this.game.size; c++) {
        if ((r + c) % 2 === 0) {
          ctx.fillRect(pad + c * cell, pad + r * cell, cell, cell);
        }
      }
    }

    // 网格
    ctx.strokeStyle = this.lineColor;
    ctx.lineWidth = 1;
    for (let i = 0; i <= this.game.size; i++) {
      const p: number = pad + i * cell;
      ctx.beginPath();
      ctx.moveTo(pad, p);
      ctx.lineTo(pad + this.game.size * cell, p);
      ctx.stroke();
      ctx.beginPath();
      ctx.moveTo(p, pad);
      ctx.lineTo(p, pad + this.game.size * cell);
      ctx.stroke();
    }

    // 星位（格子交叉处的小点）
    const stars: number[][] = [[2, 2], [2, 6], [6, 2], [6, 6]];
    ctx.fillStyle = 'rgba(0,0,0,0.35)';
    for (let i = 0; i < stars.length; i++) {
      const sx: number = pad + stars[i][0] * cell;
      const sy: number = pad + stars[i][1] * cell;
      ctx.beginPath();
      ctx.arc(sx, sy, Math.max(1.5, cell * 0.07), 0, Math.PI * 2);
      ctx.fill();
    }

    // 可落子提示：局面没变就直接用缓存
    if (this.game.winner === NONE) {
      const legal: number[] = this.legalMoves();
      for (let i = 0; i < legal.length; i++) {
        const idx: number = legal[i];
        const row: number = Math.floor(idx / this.game.size);
        const col: number = idx % this.game.size;
        const cx: number = pad + (col + 0.5) * cell;
        const cy: number = pad + (row + 0.5) * cell;
        ctx.fillStyle = this.game.current === BLACK ? 'rgba(20,24,20,0.30)' : 'rgba(255,255,255,0.55)';
        ctx.beginPath();
        ctx.arc(cx, cy, cell * 0.13, 0, Math.PI * 2);
        ctx.fill();
      }
    }

    // 棋子：正在翻转的留给上层画
    const r: number = cell * 0.42;
    for (let i = 0; i < this.game.cells.length; i++) {
      const v: number = this.game.cells[i];
      if (v === EMPTY || this.flipProgress(i) >= 0) {
        continue;
      }
      const row: number = Math.floor(i / this.game.size);
      const col: number = i % this.game.size;
      const cx: number = pad + (col + 0.5) * cell;
      const cy: number = pad + (row + 0.5) * cell;
      this.drawDisc(ctx, cx, cy, r, v);
    }

    // 最后一手标记
    const last: Move | undefined = this.game.lastMove();
    if (last !== undefined && this.game.winner === NONE) {
      const row: number = Math.floor(last.index / this.game.size);
      const col: number = last.index % this.game.size;
      const cx: number = pad + (col + 0.5) * cell;
      const cy: number = pad + (row + 0.5) * cell;
      ctx.fillStyle = this.accent;
      ctx.beginPath();
      ctx.arc(cx, cy, Math.max(2, r * 0.2), 0, Math.PI * 2);
      ctx.fill();
    }
  }

  /** 动画层：每帧只清上层，画正在翻转的棋子 */
  private renderFlip(): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const size: number = Math.min(ctx.width, ctx.height);
    if (size <= 0) {
      return;
    }
    ctx.clearRect(0, 0, ctx.width, ctx.height);
    if (this.flipIndexes.length === 0 || this.cell <= 0) {
      return;
    }
    const pad: number = this.pad;
    const cell: number = this.cell;
    const r: number = cell * 0.42;
    for (let i = 0; i < this.flipIndexes.length; i++) {
      const idx: number = this.flipIndexes[i];
      const p: number = this.flipProgress(idx);
      if (p < 0) {
        continue;
      }
      const row: number = Math.floor(idx / this.game.size);
      const col: number = idx % this.game.size;
      const cx: number = pad + (col + 0.5) * cell;
      const cy: number = pad + (row + 0.5) * cell;
      // 前半个动画显示旧颜色，后半个显示新颜色；宽度按 |1-2p| 收缩再展开
      const scaleX: number = Math.max(0.06, Math.abs(1 - p * 2));
      const color: number = p < 0.5 ? this.flipFromColor : this.game.cells[idx];
      this.drawDiscScaled(ctx, cx, cy, r, color, scaleX);
    }
  }

  /** 可落子提示按局面缓存：静态层重画时才判断要不要重算 */
  private legalMoves(): number[] {
    const key: string = `${this.game.current}|${this.game.winner}|${this.game.cells.join(',')}`;
    if (key !== this.legalKey) {
      this.legalKey = key;
      this.legalCache = this.game.legalMovesFor(this.game.current);
    }
    return this.legalCache;
  }

  private drawDisc(ctx: CanvasRenderingContext2D, cx: number, cy: number, r: number, player: number): void {
    ctx.save();
    ctx.shadowBlur = 5;
    ctx.shadowColor = 'rgba(0,0,0,0.4)';
    ctx.shadowOffsetY = 2;
    ctx.beginPath();
    ctx.arc(cx, cy, r, 0, Math.PI * 2);
    ctx.fillStyle = player === BLACK ? this.blackColor : this.whiteColor;
    ctx.fill();
    ctx.restore();

    // 高光，做出一点弧度感
    ctx.beginPath();
    ctx.arc(cx - r * 0.28, cy - r * 0.3, r * 0.34, 0, Math.PI * 2);
    ctx.fillStyle = player === BLACK ? 'rgba(255,255,255,0.14)' : 'rgba(255,255,255,0.75)';
    ctx.fill();

    if (player === WHITE) {
      ctx.beginPath();
      ctx.arc(cx, cy, r, 0, Math.PI * 2);
      ctx.strokeStyle = 'rgba(120,112,96,0.55)';
      ctx.lineWidth = 1;
      ctx.stroke();
    }
  }

  /** 横向压缩的棋子，用于翻转动画 */
  private drawDiscScaled(ctx: CanvasRenderingContext2D, cx: number, cy: number, r: number,
    player: number, scaleX: number): void {
    ctx.save();
    ctx.translate(cx, cy);
    ctx.scale(scaleX, 1);
    this.drawDisc(ctx, 0, 0, r, player);
    ctx.restore();
  }

  /** 终局提示条：半透明、只占棋盘底部一条，不挡棋局。 */
  @Builder
  resultBar() {
    Row() {
      Text(this.resultText())
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')

      Blank()

      Button('再来一局')
        .fontSize(13)
        .height(30)
        .backgroundColor('#E8453C')
        .onClick(() => {
          this.sfx.tap();
          this.restart(this.blackFirst);
        })
      Button('收起')
        .fontSize(13)
        .height(30)
        .backgroundColor('rgba(255,255,255,0.14)')
        .margin({ left: 8 })
        .onClick(() => {
          this.sfx.tap();
          this.resultVisible = false;
        })
    }
    .width('94%')
    .padding({ left: 14, right: 10, top: 7, bottom: 7 })
    .borderRadius(14)
    .backgroundColor('rgba(10,13,18,0.55)')
    .backdropBlur(20)
    .margin({ bottom: 10 })
  }

  @Builder
  rulesCard() {
    Column() {
      Text('玩法')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor('#8A94A6')
      Text(this.rulesText)
        .fontSize(12)
        .lineHeight(21)
        .fontColor('#727D8C')
        .margin({ top: 6 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius(12)
    .backgroundColor('#151A21')
  }

  build() {
    Column() {
      // 顶栏
      Row() {
        Text('‹ 大厅')
          .fontSize(15)
          .fontColor('#9AA5B5')
          .onClick(() => {
            this.sfx.tap();
            router.back();
          })
        Blank()
        Text('黑白棋')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
        Blank()
        Text('重开')
          .fontSize(15)
          .fontColor('#E8453C')
          .onClick(() => {
            this.sfx.tap();
            this.restart(this.blackFirst);
          })
      }
      .width('100%')
      .height(52)
      .padding({ left: 18, right: 18 })

      // 比分（直接写 UI，@Builder 按值传参不会刷新）
      Row() {
        Row() {
          Circle()
            .width(14)
            .height(14)
            .fill(this.blackColor)
          Text(`${this.blackCount}`)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.winner === NONE && this.current === BLACK ? '#FFFFFF' : '#8A94A6')
            .margin({ left: 6 })
        }
        .padding({ left: 10, right: 12, top: 5, bottom: 5 })
        .borderRadius(14)
        .backgroundColor(this.winner === NONE && this.current === BLACK ? '#25303F' : '#00000000')

        Text('·')
          .fontSize(16)
          .fontColor('#3C4553')
          .margin({ left: 6, right: 6 })

        Row() {
          Circle()
            .width(14)
            .height(14)
            .fill(this.whiteColor)
            .stroke('#8A8377')
            .strokeWidth(1)
          Text(`${this.whiteCount}`)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.winner === NONE && this.current === WHITE ? '#FFFFFF' : '#8A94A6')
            .margin({ left: 6 })
        }
        .padding({ left: 10, right: 12, top: 5, bottom: 5 })
        .borderRadius(14)
        .backgroundColor(this.winner === NONE && this.current === WHITE ? '#25303F' : '#00000000')

        Blank()
        Text(this.winner === NONE ? `第 ${this.moveCount + 1} 手` : `共 ${this.moveCount} 手`)
          .fontSize(12)
          .fontColor('#7C8797')
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 4, bottom: 10 })

      // 棋盘
      Stack({ alignContent: Alignment.Bottom }) {
        // 静态层：底板、格线、提示、不在翻转的棋子，只在局面/尺寸变化时重画
        Canvas(this.staticCtx)
          .width('100%')
          .aspectRatio(1)
          .borderRadius(10)

        // 动画层：只画正在翻转的棋子，每帧只清这一层
        Canvas(this.ctx)
          .width('100%')
          .aspectRatio(1)
          .borderRadius(10)
          .onReady(() => {
            this.render();
          })
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down && event.touches.length > 0) {
              const t: TouchObject = event.touches[0];
              this.handleTap(t.x, t.y);
            }
          })

        if (this.winner !== NONE && this.resultVisible) {
          Column() {
            this.resultBar()
          }
          .width('100%')
          .hitTestBehavior(HitTestMode.Transparent)
        }
      }
      .width('100%')
      .padding({ left: 12, right: 12 })

      // 提示 + 操作
      Text(this.hint)
        .fontSize(13)
        .fontColor(this.winner === NONE ? '#8A94A6' : this.hintColor)
        .margin({ top: 14 })

      Row() {
        Button('悔棋')
          .fontSize(15)
          .height(42)
          .layoutWeight(1)
          .backgroundColor('#232C38')
          .enabled(this.moveCount > 0)
          .fontColor(this.moveCount > 0 ? '#FFFFFF' : '#5E6877')
          .onClick(() => {
            this.sfx.tap();
            if (this.game.undo() !== undefined) {
              this.stopFlipTimer();
              this.flipIndexes = [];
              this.counted = false;
              this.sync();
            }
          })
        Button(this.blackFirst ? '白棋先行' : '黑棋先行')
          .fontSize(15)
          .height(42)
          .layoutWeight(1)
          .margin({ left: 12 })
          .backgroundColor('#232C38')
          .onClick(() => {
            this.sfx.tap();
            this.restart(!this.blackFirst);
          })
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 12 })

      // 棋盘下方的玩法说明（让 Scroll 拿满剩余高度，不要再用 Blank 抢空间）
      Scroll() {
        this.rulesCard()
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 18, right: 18, top: 14 })
      .scrollBar(BarState.Off)

      Text('双人同屏 · 夹住即翻 · 无处可落自动轮空')
        .fontSize(11)
        .fontColor('#4E5866')
        .margin({ bottom: 10 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#0E1116')
  }
}
