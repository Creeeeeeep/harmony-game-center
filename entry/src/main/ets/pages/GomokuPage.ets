import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { GomokuGame, Move, NONE, BLACK, WHITE, DRAW } from '../game/Gomoku';
import { Sfx, getSfx } from '../common/Sfx';

/**
 * 五子棋对局面：双人同屏轮流落子。
 * 棋盘用 Canvas 绘制，输入用 onTouch 命中交叉点。
 */
@Entry
@Component
struct GomokuPage {
  @StorageLink('gomokuBlackWins') blackWins: number = 0;
  @StorageLink('gomokuWhiteWins') whiteWins: number = 0;
  @StorageLink('gomokuDraws') draws: number = 0;

  @State current: number = BLACK;
  @State winner: number = NONE;
  @State moveCount: number = 0;
  @State blackFirst: boolean = true;
  @State hint: string = '黑棋先行，点击交叉点落子';
  @State resultVisible: boolean = true;

  private game: GomokuGame = new GomokuGame();
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  /** 静态层：底板、网格、星位，只在布局变化时重画 */
  private staticCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private sfx: Sfx = getSfx();

  // 由 render() 计算并缓存，供触摸命中使用
  private pad: number = 0;
  private gap: number = 0;

  private boardColor: string = '#E7C48C';
  private lineColor: string = '#8C5B2E';
  private blackColor: string = '#1E1E1E';
  private whiteColor: string = '#F7F5F0';
  private accent: string = '#E8453C';
  private rulesText: string = '黑棋先行，两人轮流在交叉点落子。\n横、竖、斜任意方向先连成五子即胜。\n棋盘下满且无人五连，判为和棋。\n终局后可悔棋复盘，或点「重开」再来一局。';

  aboutToAppear(): void {
    AppStorage.setOrCreate<number>('gomokuBlackWins', this.blackWins);
    AppStorage.setOrCreate<number>('gomokuWhiteWins', this.whiteWins);
    AppStorage.setOrCreate<number>('gomokuDraws', this.draws);
    this.sfx.init(getContext(this) as common.UIAbilityContext);
    this.restart(true);
  }

  aboutToDisappear(): void {
    this.sfx.release();
  }

  private restart(blackFirst: boolean): void {
    this.blackFirst = blackFirst;
    this.game.reset(blackFirst);
    this.current = this.game.current;
    this.winner = NONE;
    this.moveCount = 0;
    this.resultVisible = true;
    this.hint = blackFirst ? '黑棋先行，点击交叉点落子' : '白棋先行，点击交叉点落子';
    this.redraw();
  }

  /** 状态机变化后同步到 @State，并重绘棋盘。 */
  private sync(): void {
    this.current = this.game.current;
    this.winner = this.game.winner;
    this.moveCount = this.game.history.length;
    if (this.game.winner !== NONE) {
      this.resultVisible = true;
    }
    if (this.game.winner === BLACK) {
      this.blackWins += 1;
      this.hint = '黑棋五连，胜！';
    } else if (this.game.winner === WHITE) {
      this.whiteWins += 1;
      this.hint = '白棋五连，胜！';
    } else if (this.game.winner === DRAW) {
      this.draws += 1;
      this.hint = '棋盘已满，和棋';
    } else {
      this.hint = this.game.current === BLACK ? '轮到黑棋' : '轮到白棋';
    }
    this.redraw();
  }

  private redraw(): void {
    // 状态刷新可能重建 Canvas：统一放到下一帧画一次，只重画棋子层
    setTimeout(() => {
      this.renderStones();
    }, 0);
  }

  private handleTap(x: number, y: number): void {
    if (this.gap <= 0 || this.game.isOver) {
      return;
    }
    const col: number = Math.round((x - this.pad) / this.gap);
    const row: number = Math.round((y - this.pad) / this.gap);
    if (!this.game.inBounds(row, col)) {
      return;
    }
    const cx: number = this.pad + col * this.gap;
    const cy: number = this.pad + row * this.gap;
    if (Math.hypot(x - cx, y - cy) > this.gap * 0.55) {
      return;
    }
    if (this.game.place(row, col)) {
      this.sfx.play('place');
      this.sync();
      if (this.game.winner !== NONE) {
        this.sfx.play('win');
      }
    }
  }

  private render(): void {
    this.renderStatic();
    this.renderStones();
  }

  /** 静态层：底板、网格、星位。第一次布局或尺寸变化时画一次即可 */
  private renderStatic(): void {
    const ctx: CanvasRenderingContext2D = this.staticCtx;
    const size: number = Math.min(ctx.width, ctx.height);
    if (size <= 0) {
      return;
    }
    const pad: number = size * 0.055;
    const gap: number = (size - pad * 2) / (this.game.size - 1);
    this.pad = pad;
    this.gap = gap;

    ctx.clearRect(0, 0, ctx.width, ctx.height);

    // 底板
    ctx.fillStyle = this.boardColor;
    ctx.fillRect(0, 0, size, size);

    // 网格
    ctx.strokeStyle = this.lineColor;
    ctx.lineWidth = 1;
    for (let i = 0; i < this.game.size; i++) {
      const p: number = pad + i * gap;
      ctx.beginPath();
      ctx.moveTo(pad, p);
      ctx.lineTo(size - pad, p);
      ctx.stroke();
      ctx.beginPath();
      ctx.moveTo(p, pad);
      ctx.lineTo(p, size - pad);
      ctx.stroke();
    }

    // 星位
    const stars: number[][] = [[3, 3], [3, 11], [11, 3], [11, 11], [7, 7]];
    ctx.fillStyle = this.lineColor;
    for (let i = 0; i < stars.length; i++) {
      const sx: number = pad + stars[i][0] * gap;
      const sy: number = pad + stars[i][1] * gap;
      ctx.beginPath();
      ctx.arc(sx, sy, Math.max(2, gap * 0.08), 0, Math.PI * 2);
      ctx.fill();
    }
  }

  /** 棋子层：棋子、最后一手、五连高亮。每次落子/悔棋/重开只清这一层 */
  private renderStones(): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const size: number = Math.min(ctx.width, ctx.height);
    if (size <= 0) {
      return;
    }
    ctx.clearRect(0, 0, ctx.width, ctx.height);
    if (this.gap <= 0) {
      return;
    }
    const pad: number = this.pad;
    const gap: number = this.gap;

    // 棋子
    const r: number = gap * 0.44;
    for (let i = 0; i < this.game.cells.length; i++) {
      const v: number = this.game.cells[i];
      if (v === NONE) {
        continue;
      }
      const row: number = Math.floor(i / this.game.size);
      const col: number = i % this.game.size;
      const cx: number = pad + col * gap;
      const cy: number = pad + row * gap;
      this.drawStone(ctx, cx, cy, r, v);
    }

    // 最后一手标记
    const last: Move | undefined = this.game.lastMove();
    if (last !== undefined && this.game.winner === NONE) {
      const cx: number = pad + last.col * gap;
      const cy: number = pad + last.row * gap;
      ctx.fillStyle = this.accent;
      ctx.beginPath();
      ctx.arc(cx, cy, Math.max(2, r * 0.2), 0, Math.PI * 2);
      ctx.fill();
    }

    // 五连高亮
    if (this.game.winLine.length >= 5) {
      ctx.strokeStyle = this.accent;
      ctx.lineWidth = 3;
      for (let i = 0; i < this.game.winLine.length; i++) {
        const idx: number = this.game.winLine[i];
        const row: number = Math.floor(idx / this.game.size);
        const col: number = idx % this.game.size;
        const cx: number = pad + col * gap;
        const cy: number = pad + row * gap;
        ctx.beginPath();
        ctx.arc(cx, cy, r * 0.62, 0, Math.PI * 2);
        ctx.stroke();
      }
    }
  }

  private drawStone(ctx: CanvasRenderingContext2D, cx: number, cy: number, r: number, player: number): void {
    ctx.save();
    ctx.shadowBlur = 4;
    ctx.shadowColor = 'rgba(0,0,0,0.35)';
    ctx.shadowOffsetY = 1;
    ctx.beginPath();
    ctx.arc(cx, cy, r, 0, Math.PI * 2);
    ctx.fillStyle = player === BLACK ? this.blackColor : this.whiteColor;
    ctx.fill();
    ctx.restore();

    if (player === BLACK) {
      ctx.beginPath();
      ctx.arc(cx - r * 0.3, cy - r * 0.32, r * 0.26, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.16)';
      ctx.fill();
    } else {
      ctx.beginPath();
      ctx.arc(cx, cy, r, 0, Math.PI * 2);
      ctx.strokeStyle = '#B8B0A2';
      ctx.lineWidth = 1;
      ctx.stroke();
    }
  }

  /** 终局提示条：半透明、只贴棋盘底部一条，收起后仍能看到整盘棋。 */
  @Builder
  resultBar() {
    Row() {
      Column() {
        Text(this.winner === DRAW ? '和棋' : (this.winner === BLACK ? '黑棋胜' : '白棋胜'))
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
        Text(this.winner === DRAW ? '棋盘已满' : '五子连珠')
          .fontSize(11)
          .fontColor('#C9D1DE')
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)

      Blank()

      Button('再来一局')
        .fontSize(13)
        .height(32)
        .backgroundColor('#E8453C')
        .onClick(() => {
          this.sfx.tap();
          this.restart(this.blackFirst);
        })
      Button('收起')
        .fontSize(13)
        .height(32)
        .backgroundColor('rgba(255,255,255,0.14)')
        .margin({ left: 8 })
        .onClick(() => {
          this.sfx.tap();
          this.resultVisible = false;
        })
    }
    .width('94%')
    .padding({ left: 14, right: 10, top: 9, bottom: 9 })
    .borderRadius(14)
    .backgroundColor('rgba(10,13,18,0.55)')
    .backdropBlur(20)
    .margin({ bottom: 12 })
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
        Text('五子棋')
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

      // 比分（直接写 UI，不用 @Builder，避免按值传参不刷新）
      Row() {
        Row() {
          Circle()
            .width(14)
            .height(14)
            .fill(this.blackColor)
          Text('黑')
            .fontSize(14)
            .fontColor(this.winner === NONE && this.current === BLACK ? '#FFFFFF' : '#8A94A6')
            .margin({ left: 6 })
        }
        .padding({ left: 10, right: 12, top: 6, bottom: 6 })
        .borderRadius(16)
        .backgroundColor(this.winner === NONE && this.current === BLACK ? '#25303F' : '#00000000')

        Text(`${this.blackWins} : ${this.whiteWins}`)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .margin({ left: 10, right: 10 })

        Row() {
          Circle()
            .width(14)
            .height(14)
            .fill(this.whiteColor)
            .stroke('#B8B0A2')
            .strokeWidth(1)
          Text('白')
            .fontSize(14)
            .fontColor(this.winner === NONE && this.current === WHITE ? '#FFFFFF' : '#8A94A6')
            .margin({ left: 6 })
        }
        .padding({ left: 10, right: 12, top: 6, bottom: 6 })
        .borderRadius(16)
        .backgroundColor(this.winner === NONE && this.current === WHITE ? '#25303F' : '#00000000')

        Blank()
        Text(`和 ${this.draws}`)
          .fontSize(12)
          .fontColor('#7C8797')
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 4, bottom: 10 })

      // 棋盘
      Stack({ alignContent: Alignment.Bottom }) {
        // 静态层：底板、网格、星位，只在布局变化时重画
        Canvas(this.staticCtx)
          .width('100%')
          .aspectRatio(1)
          .borderRadius(8)

        // 棋子层：每次落子/悔棋/重开只清这一层
        Canvas(this.ctx)
          .width('100%')
          .aspectRatio(1)
          .borderRadius(8)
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
        .fontColor(this.winner === NONE ? '#8A94A6' : '#E8453C')
        .margin({ top: 14 })

      Row() {
        Button('悔棋')
          .fontSize(15)
          .height(42)
          .layoutWeight(1)
          .backgroundColor('#232C38')
          .enabled(this.moveCount > 0 && this.winner === NONE)
          .fontColor(this.moveCount > 0 && this.winner === NONE ? '#FFFFFF' : '#5E6877')
          .onClick(() => {
            this.sfx.tap();
            if (this.game.undo() !== undefined) {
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

      Text('双人同屏 · 落子后自动判胜')
        .fontSize(11)
        .fontColor('#4E5866')
        .margin({ bottom: 10 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#0E1116')
  }
}
