import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { DotsAndBoxes, Move, NONE, BLUE, PINK, DRAW, EDGE_H, EDGE_V } from '../game/DotsAndBoxes';
import { DotsMap, rectMap, generateMap, MAX_MAP_SIZE } from '../game/DotsMap';
import { Sfx, getSfx } from '../common/Sfx';

/** 画线动画时长（毫秒） */
const DRAW_MS: number = 160;
/** 动画帧间隔 */
const FRAME_MS: number = 16;

/** 地图模式：0/1/2 = 3×3 / 4×4 / 5×5，3 = 随机 */
const MODE_3: number = 0;
const MODE_4: number = 1;
const MODE_5: number = 2;
const MODE_RANDOM: number = 3;

/**
 * 点与方格：两位玩家轮流在两个相邻点之间画横线或竖线，
 * 谁补上某个方格的最后一条边就占领它，并立刻再画一笔。
 * 地图可以是规整矩形，也可以是随机拼出来的不规则地盘。
 */
@Entry
@Component
struct DotsPage {
  @StorageLink('dotsBlueWins') blueWins: number = 0;
  @StorageLink('dotsPinkWins') pinkWins: number = 0;
  @StorageLink('dotsDraws') draws: number = 0;

  @State current: number = BLUE;
  @State winner: number = NONE;
  @State moveCount: number = 0;
  @State blueCount: number = 0;
  @State pinkCount: number = 0;
  @State mode: number = MODE_3;
  @State mapRows: number = 3;
  @State mapCols: number = 3;
  @State blueFirst: boolean = true;
  @State hint: string = '蓝方先手，点两个点之间的空位画线';
  @State resultVisible: boolean = true;

  private map: DotsMap = rectMap(3);
  private game: DotsAndBoxes = new DotsAndBoxes(3);
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private sfx: Sfx = getSfx();

  // 由 render() 计算并缓存，供触摸命中使用
  private originX: number = 0;
  private originY: number = 0;
  private step: number = 0;
  private randomTick: number = 0;

  // 画线动画
  private animKind: number = -1;
  private animRow: number = 0;
  private animCol: number = 0;
  private animBoxes: number[] = [];
  private animStart: number = 0;
  private animTimer: number = -1;

  private counted: boolean = false;

  private bgColor: string = '#0E1116';
  private panelColor: string = '#151A21';
  private dotColor: string = '#7C8797';
  private ghostColor: string = 'rgba(255,255,255,0.10)';
  /** 可玩格子的极淡底色，用来把「地盘」和缺角区分开 */
  private cellTint: string = '#161E28';
  private blueColor: string = '#3D7EFF';
  private blueSoft: string = 'rgba(61,126,255,0.20)';
  private pinkColor: string = '#FF5C9E';
  private pinkSoft: string = 'rgba(255,92,158,0.20)';

  private rulesText: string =
    '蓝方先手，轮流在相邻两点之间画横线或竖线（不能画斜线）。\n补上某格最后一条边，格里记下你的颜色，并立刻再画一笔，可连着得分。\n格子全部圈完即终局，多者胜，相同为和棋。\n「随机」是几块矩形拼成的不规则地图，缺角处画不了线。';

  aboutToAppear(): void {
    AppStorage.setOrCreate<number>('dotsBlueWins', this.blueWins);
    AppStorage.setOrCreate<number>('dotsPinkWins', this.pinkWins);
    AppStorage.setOrCreate<number>('dotsDraws', this.draws);
    this.sfx.init(getContext(this) as common.UIAbilityContext);
    this.restart(rectMap(3), MODE_3, true);
  }

  aboutToDisappear(): void {
    this.stopAnim();
    this.sfx.release();
  }

  private restart(map: DotsMap, mode: number, blueFirst: boolean): void {
    this.stopAnim();
    this.map = map;
    this.mode = mode;
    this.mapRows = map.rows;
    this.mapCols = map.cols;
    this.blueFirst = blueFirst;
    this.game = new DotsAndBoxes(map.dots, map.mask);
    this.game.reset(blueFirst ? BLUE : PINK);
    this.counted = false;
    this.resultVisible = true;
    this.current = this.game.current;
    this.winner = NONE;
    this.moveCount = 0;
    this.blueCount = 0;
    this.pinkCount = 0;

    const who: string = blueFirst ? '蓝方' : '粉方';
    if (mode === MODE_RANDOM) {
      this.hint = `随机地图 ${map.rows}×${map.cols} · ${who}先手`;
    } else {
      this.hint = `${who}先手，点两个点之间的空位画线`;
    }
    this.redraw();
  }

  /** 切到固定尺寸（3×3 / 4×4 / 5×5） */
  private startSize(size: number, mode: number): void {
    this.restart(rectMap(size), mode, this.blueFirst);
  }

  /** 随机地图：每次点都换一张，最大 8×8 */
  private startRandom(): void {
    this.randomTick += 1;
    const seed: number = (Date.now() % 1000000) + this.randomTick * 7919;
    this.restart(generateMap(seed, MAX_MAP_SIZE), MODE_RANDOM, this.blueFirst);
  }

  private sync(): void {
    this.current = this.game.current;
    this.winner = this.game.winner;
    this.moveCount = this.game.moveCount;
    this.blueCount = this.game.blueScore;
    this.pinkCount = this.game.pinkScore;

    if (this.game.winner !== NONE) {
      this.resultVisible = true;
      if (!this.counted) {
        this.counted = true;
        if (this.game.winner === BLUE) {
          this.blueWins += 1;
        } else if (this.game.winner === PINK) {
          this.pinkWins += 1;
        } else {
          this.draws += 1;
        }
      }
      this.hint = '本局结束，可悔棋复盘';
    } else {
      const who: string = this.game.current === BLUE ? '蓝方' : '粉方';
      this.hint = `${who}画线 · 圈到方格可以再来一笔`;
    }
    this.redraw();
  }

  private redraw(): void {
    // 状态刷新可能重建 Canvas：统一放到下一帧画一次，避免同一笔状态改动画两遍
    setTimeout(() => {
      this.render();
    }, 0);
  }

  private handleTap(x: number, y: number): void {
    if (this.step <= 0 || this.game.isOver) {
      return;
    }
    // 找到离点击处最近的一条可画边
    const near: number[] = this.nearestEdge(x, y);
    if (near.length === 0) {
      return;
    }
    const kind: number = near[0];
    const row: number = near[1];
    const col: number = near[2];
    const okDraw: boolean = kind === EDGE_H ? this.game.drawH(row, col) : this.game.drawV(row, col);
    if (!okDraw) {
      return;
    }
    const last: Move | undefined = this.game.lastMove();
    this.sfx.play('place');
    if (last !== undefined && last.claimed.length > 0) {
      this.startAnim(kind, row, col, last.claimed);
      setTimeout(() => {
        this.sfx.play('flip');
      }, 90);
    } else {
      this.startAnim(kind, row, col, []);
    }
    this.sync();
    if (this.game.winner !== NONE) {
      this.sfx.play('win');
    }
  }

  /** 返回 [kind, row, col]，没有落点返回空数组 */
  private nearestEdge(x: number, y: number): number[] {
    const nearestDotCol: number = Math.round((x - this.originX) / this.step);
    const nearestDotRow: number = Math.round((y - this.originY) / this.step);
    let bestDist: number = this.step * 0.42;
    const best: number[] = [];

    // 最近点周围的四条候选边
    const candidates: number[][] = [
      [EDGE_H, nearestDotRow, nearestDotCol - 1],
      [EDGE_H, nearestDotRow, nearestDotCol],
      [EDGE_V, nearestDotRow - 1, nearestDotCol],
      [EDGE_V, nearestDotRow, nearestDotCol]
    ];

    for (let i = 0; i < candidates.length; i++) {
      const kind: number = candidates[i][0];
      const row: number = candidates[i][1];
      const col: number = candidates[i][2];
      const exists: boolean = kind === EDGE_H ? this.game.hasH(row, col) : this.game.hasV(row, col);
      if (!exists) {
        continue;
      }
      const drawn: boolean = kind === EDGE_H ? this.game.isHDrawn(row, col) : this.game.isVDrawn(row, col);
      if (drawn) {
        continue;
      }
      const seg: number[] = this.edgeSegment(kind, row, col);
      const d: number = this.distToSegment(x, y, seg[0], seg[1], seg[2], seg[3]);
      if (d < bestDist) {
        bestDist = d;
        best.length = 0;
        best.push(kind, row, col);
      }
    }
    return best;
  }

  private edgeSegment(kind: number, row: number, col: number): number[] {
    const x1: number = this.originX + col * this.step;
    const y1: number = this.originY + row * this.step;
    if (kind === EDGE_H) {
      return [x1, y1, x1 + this.step, y1];
    }
    return [x1, y1, x1, y1 + this.step];
  }

  private distToSegment(px: number, py: number, x1: number, y1: number, x2: number, y2: number): number {
    const dx: number = x2 - x1;
    const dy: number = y2 - y1;
    const len2: number = dx * dx + dy * dy;
    let t: number = 0;
    if (len2 > 0) {
      t = ((px - x1) * dx + (py - y1) * dy) / len2;
      t = Math.max(0, Math.min(1, t));
    }
    const cx: number = x1 + dx * t;
    const cy: number = y1 + dy * t;
    return Math.hypot(px - cx, py - cy);
  }

  private startAnim(kind: number, row: number, col: number, boxes: number[]): void {
    this.stopAnim();
    this.animKind = kind;
    this.animRow = row;
    this.animCol = col;
    this.animBoxes = boxes;
    this.animStart = Date.now();
    this.animTimer = setInterval(() => {
      if (Date.now() - this.animStart >= DRAW_MS) {
        this.stopAnim();
      }
      this.render();
    }, FRAME_MS);
  }

  private stopAnim(): void {
    if (this.animTimer >= 0) {
      clearInterval(this.animTimer);
      this.animTimer = -1;
    }
    this.animKind = -1;
    this.animBoxes = [];
  }

  private animProgress(): number {
    if (this.animKind < 0) {
      return 1;
    }
    const p: number = (Date.now() - this.animStart) / DRAW_MS;
    return p >= 1 ? 1 : p;
  }

  private render(): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const size: number = Math.min(ctx.width, ctx.height);
    if (size <= 0 || this.mapRows < 2 || this.mapCols < 2) {
      return;
    }
    const rows: number = this.mapRows;
    const cols: number = this.mapCols;
    const pad: number = size * 0.10;
    const cell: number = Math.min((size - pad * 2) / cols, (size - pad * 2) / rows);
    const originX: number = (size - cols * cell) / 2;
    const originY: number = (size - rows * cell) / 2;
    this.originX = originX;
    this.originY = originY;
    this.step = cell;

    ctx.clearRect(0, 0, ctx.width, ctx.height);

    // 底板
    ctx.fillStyle = this.panelColor;
    ctx.fillRect(0, 0, size, size);

    const progress: number = this.animProgress();

    // 可玩区域铺一层极淡的底，洞（不属于地盘的格子）保持和页面同色
    ctx.fillStyle = this.cellTint;
    for (let r = 0; r < rows; r++) {
      for (let c = 0; c < cols; c++) {
        if (this.game.isCell(r, c)) {
          ctx.fillRect(originX + c * cell, originY + r * cell, cell, cell);
        }
      }
    }

    // 已占方格：先铺色，再写字
    for (let r = 0; r < rows; r++) {
      for (let c = 0; c < cols; c++) {
        const owner: number = this.game.owner(r, c);
        if (owner === 0) {
          continue;
        }
        const idx: number = r * this.game.boxes + c;
        let alpha: number = 1;
        if (this.animBoxes.indexOf(idx) >= 0) {
          alpha = progress;
        }
        ctx.globalAlpha = alpha;
        ctx.fillStyle = owner === BLUE ? this.blueSoft : this.pinkSoft;
        ctx.fillRect(originX + c * cell, originY + r * cell, cell, cell);

        ctx.fillStyle = owner === BLUE ? this.blueColor : this.pinkColor;
        ctx.font = `bold ${Math.round(cell * 0.34)}px sans-serif`;
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';
        ctx.fillText(owner === BLUE ? '蓝' : '粉',
          originX + (c + 0.5) * cell, originY + (r + 0.5) * cell);
        ctx.globalAlpha = 1;
      }
    }

    // 还没画的边：淡淡的引导线，只画地图上确实存在的边
    ctx.strokeStyle = this.ghostColor;
    ctx.lineWidth = Math.max(1, cell * 0.02);
    ctx.lineCap = 'round';
    for (let r = 0; r <= rows; r++) {
      for (let c = 0; c < cols; c++) {
        if (!this.game.hasH(r, c) || this.game.isHDrawn(r, c)) {
          continue;
        }
        const x1: number = originX + c * cell;
        const y: number = originY + r * cell;
        ctx.beginPath();
        ctx.moveTo(x1, y);
        ctx.lineTo(x1 + cell, y);
        ctx.stroke();
      }
    }
    for (let r = 0; r < rows; r++) {
      for (let c = 0; c <= cols; c++) {
        if (!this.game.hasV(r, c) || this.game.isVDrawn(r, c)) {
          continue;
        }
        const x: number = originX + c * cell;
        const y1: number = originY + r * cell;
        ctx.beginPath();
        ctx.moveTo(x, y1);
        ctx.lineTo(x, y1 + cell);
        ctx.stroke();
      }
    }

    // 已画的边：按归属上色
    ctx.lineWidth = Math.max(2, cell * 0.075);
    for (let r = 0; r <= rows; r++) {
      for (let c = 0; c < cols; c++) {
        if (!this.game.isHDrawn(r, c)) {
          continue;
        }
        const owner: number = this.game.h[this.game.hIndex(r, c)];
        const x1: number = originX + c * cell;
        const y: number = originY + r * cell;
        let x2: number = x1 + cell;
        if (this.animKind === EDGE_H && this.animRow === r && this.animCol === c) {
          x2 = x1 + cell * progress;
        }
        ctx.strokeStyle = owner === BLUE ? this.blueColor : this.pinkColor;
        ctx.beginPath();
        ctx.moveTo(x1, y);
        ctx.lineTo(x2, y);
        ctx.stroke();
      }
    }
    for (let r = 0; r < rows; r++) {
      for (let c = 0; c <= cols; c++) {
        if (!this.game.isVDrawn(r, c)) {
          continue;
        }
        const owner: number = this.game.v[this.game.vIndex(r, c)];
        const x: number = originX + c * cell;
        const y1: number = originY + r * cell;
        let y2: number = y1 + cell;
        if (this.animKind === EDGE_V && this.animRow === r && this.animCol === c) {
          y2 = y1 + cell * progress;
        }
        ctx.strokeStyle = owner === BLUE ? this.blueColor : this.pinkColor;
        ctx.beginPath();
        ctx.moveTo(x, y1);
        ctx.lineTo(x, y2);
        ctx.stroke();
      }
    }

    // 点：只画挨着地盘的，空洞里的点不画
    ctx.fillStyle = this.dotColor;
    for (let r = 0; r <= rows; r++) {
      for (let c = 0; c <= cols; c++) {
        const near: boolean = this.game.isCell(r, c) || this.game.isCell(r - 1, c) ||
          this.game.isCell(r, c - 1) || this.game.isCell(r - 1, c - 1);
        if (!near) {
          continue;
        }
        const x: number = originX + c * cell;
        const y: number = originY + r * cell;
        ctx.beginPath();
        ctx.arc(x, y, Math.max(2.5, cell * 0.065), 0, Math.PI * 2);
        ctx.fill();
      }
    }
  }

  private resultText(): string {
    if (this.winner === DRAW) {
      return `和棋 · ${this.blueCount}:${this.pinkCount}`;
    }
    return this.winner === BLUE
      ? `蓝方胜 · ${this.blueCount}:${this.pinkCount}`
      : `粉方胜 · ${this.blueCount}:${this.pinkCount}`;
  }

  private chipLabel(mode: number): string {
    if (mode === MODE_3) {
      return '3×3';
    }
    if (mode === MODE_4) {
      return '4×4';
    }
    if (mode === MODE_5) {
      return '5×5';
    }
    return '随机';
  }

  private pickMode(mode: number): void {
    if (mode === MODE_RANDOM) {
      this.startRandom();
      return;
    }
    const size: number = mode === MODE_3 ? 3 : (mode === MODE_4 ? 4 : 5);
    if (this.mode === mode && this.map.rows === size && this.map.boxCount === size * size) {
      return;
    }
    this.startSize(size, mode);
  }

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
        .backgroundColor(this.blueColor)
        .onClick(() => {
          this.sfx.tap();
          this.restart(this.map, this.mode, this.blueFirst);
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
    .backgroundColor('rgba(10,13,18,0.62)')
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
        .fontSize(11.5)
        .lineHeight(19)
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
        Text('点与方格')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
        Blank()
        Text('重开')
          .fontSize(15)
          .fontColor(this.blueColor)
          .onClick(() => {
            this.sfx.tap();
            this.restart(this.map, this.mode, this.blueFirst);
          })
      }
      .width('100%')
      .height(52)
      .padding({ left: 18, right: 18 })

      // 比分 + 手数
      Row() {
        Row() {
          Image($r('app.media.meeple_blue'))
            .width(16)
            .height(16)
          Text(`${this.blueCount}`)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.winner === NONE && this.current === BLUE ? '#FFFFFF' : '#8A94A6')
            .margin({ left: 6 })
        }
        .padding({ left: 10, right: 12, top: 5, bottom: 5 })
        .borderRadius(14)
        .backgroundColor(this.winner === NONE && this.current === BLUE ? '#1D2740' : '#00000000')

        Text('·')
          .fontSize(16)
          .fontColor('#3C4553')
          .margin({ left: 6, right: 6 })

        Row() {
          Image($r('app.media.meeple_pink'))
            .width(16)
            .height(16)
          Text(`${this.pinkCount}`)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.winner === NONE && this.current === PINK ? '#FFFFFF' : '#8A94A6')
            .margin({ left: 6 })
        }
        .padding({ left: 10, right: 12, top: 5, bottom: 5 })
        .borderRadius(14)
        .backgroundColor(this.winner === NONE && this.current === PINK ? '#3A1D2B' : '#00000000')

        Blank()
        Text(this.winner === NONE ? `第 ${this.moveCount + 1} 笔` : `共 ${this.moveCount} 笔`)
          .fontSize(12)
          .fontColor('#7C8797')
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 4, bottom: 8 })

      // 地图模式：三种固定尺寸 + 随机地图
      Row() {
        ForEach([MODE_3, MODE_4, MODE_5, MODE_RANDOM], (m: number) => {
          Text(this.chipLabel(m))
            .fontSize(12)
            .fontColor(this.mode === m ? '#FFFFFF' : '#7C8797')
            .padding({ left: 12, right: 12, top: 5, bottom: 5 })
            .borderRadius(11)
            .backgroundColor(this.mode === m ? '#232C38' : '#00000000')
            .margin({ right: 8 })
            .onClick(() => {
              this.sfx.tap();
              this.pickMode(m);
            })
        }, (m: number) => `mode-${m}`)
        Blank()
      }
      .width('100%')
      .padding({ left: 18, right: 18, bottom: 8 })

      // 棋盘
      Stack({ alignContent: Alignment.Bottom }) {
        Canvas(this.ctx)
          .width('100%')
          .aspectRatio(1)
          .borderRadius(12)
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

      // 提示
      Text(this.hint)
        .fontSize(13)
        .fontColor(this.winner === NONE ? '#8A94A6' : '#E8C46A')
        .margin({ top: 14 })

      // 操作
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
              this.stopAnim();
              this.counted = false;
              this.sync();
            }
          })
        Button(this.mode === MODE_RANDOM ? '换一张' : (this.blueFirst ? '粉方先行' : '蓝方先行'))
          .fontSize(15)
          .height(42)
          .layoutWeight(1)
          .margin({ left: 12 })
          .backgroundColor('#232C38')
          .onClick(() => {
            this.sfx.tap();
            if (this.mode === MODE_RANDOM) {
              this.startRandom();
            } else {
              this.restart(this.map, this.mode, !this.blueFirst);
            }
          })
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 12 })

      // 玩法说明
      Scroll() {
        this.rulesCard()
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 18, right: 18, top: 14, bottom: 12 })
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#0E1116')
  }
}
