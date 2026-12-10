import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import {
  PlaneBoard, Plane, nextDir, dirName,
  DIR_UP, DIR_RIGHT, DIR_DOWN, DIR_LEFT,
  SHOT_NONE, SHOT_MISS, SHOT_BODY, SHOT_NOSE, SHOT_DOWN_BODY,
  PLANE_COUNT, GRID_SIZE
} from '../game/Airplanes';
import { Sfx, getSfx } from '../common/Sfx';

/** 蓝方摆飞机（遮罩） */
const PHASE_COVER_BLUE: number = 0;
/** 蓝方摆飞机 */
const PHASE_PLACE_BLUE: number = 1;
/** 粉方摆飞机（遮罩） */
const PHASE_COVER_PINK: number = 2;
/** 粉方摆飞机 */
const PHASE_PLACE_PINK: number = 3;
/** 对轰 */
const PHASE_BATTLE: number = 4;

/** 蓝方 */
const BLUE: number = 1;
/** 粉方 */
const PINK: number = 2;
/** 还没有赢家 */
const NONE: number = 0;

/** 画格子的最小可点边长（vp），太小就不画坐标字 */
const HIT_ANIM_MS: number = 260;

/**
 * 飞机棋 / 空中霸王：双人同屏，10×10。
 * 每方藏 3 架十字形飞机，轮流点名一格：打机头击落、打机身只击伤、打空无事。
 * 摆飞机时用遮罩挡住屏幕，对轰阶段只看得到命中结果、看不到对方的飞机。
 */
@Entry
@Component
struct PlanesPage {
  @StorageLink('planesBlueWins') blueWins: number = 0;
  @StorageLink('planesPinkWins') pinkWins: number = 0;
  @StorageLink('planesDraws') draws: number = 0;

  @State phase: number = PHASE_COVER_BLUE;
  @State turn: number = BLUE;
  @State winner: number = NONE;
  @State dir: number = DIR_UP;
  @State blueDown: number = 0;
  @State pinkDown: number = 0;
  @State shots: number = 0;
  @State hint: string = '先旋转选朝向，再点机身中心放下飞机';
  @State resultVisible: boolean = true;
  @State lastIndex: number = -1;
  @State flashUntil: number = 0;
  /** 这一方已经摆了几架（镜像 activeBoard().planeCount，用来驱动 UI 刷新） */
  @State placedCount: number = 0;

  private blueBoard: PlaneBoard = new PlaneBoard(GRID_SIZE);
  private pinkBoard: PlaneBoard = new PlaneBoard(GRID_SIZE);
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private sfx: Sfx = getSfx();

  // 由 render() 缓存，供命中判定
  private pad: number = 0;
  private cell: number = 0;
  private animTimer: number = -1;
  private counted: boolean = false;

  private bgColor: string = '#0E1116';
  private panelColor: string = '#151A21';
  private lineColor: string = '#222C38';
  private labelColor: string = '#5E6877';
  private blueColor: string = '#3D7EFF';
  private blueSoft: string = 'rgba(61,126,255,0.28)';
  private pinkColor: string = '#FF5C9E';
  private pinkSoft: string = 'rgba(255,92,158,0.28)';
  private missColor: string = '#5E6877';
  private bodyColor: string = '#E8A33D';
  private noseColor: string = '#E8453C';
  private ghostColor: string = 'rgba(255,255,255,0.05)';
  private hintColor: string = '#E8C46A';

  private rulesText: string =
    '各摆 3 架（旋转换朝向，点机身中心放下，不能重叠）。\n轮流点对方格子：打空 X，机身 o 只击伤，机头 Y 直接击落。\n三架都击落即胜——机头藏在哪一侧，要靠命中提示推。';

  aboutToAppear(): void {
    AppStorage.setOrCreate<number>('planesBlueWins', this.blueWins);
    AppStorage.setOrCreate<number>('planesPinkWins', this.pinkWins);
    AppStorage.setOrCreate<number>('planesDraws', this.draws);
    this.sfx.init(getContext(this) as common.UIAbilityContext);
    this.restart();
  }

  aboutToDisappear(): void {
    this.stopAnim();
    this.sfx.release();
  }

  /** 回到最初的遮罩，重新开始 */
  private restart(): void {
    this.stopAnim();
    this.blueBoard = new PlaneBoard(GRID_SIZE);
    this.pinkBoard = new PlaneBoard(GRID_SIZE);
    this.phase = PHASE_COVER_BLUE;
    this.turn = BLUE;
    this.winner = NONE;
    this.dir = DIR_UP;
    this.blueDown = 0;
    this.pinkDown = 0;
    this.shots = 0;
    this.lastIndex = -1;
    this.resultVisible = true;
    this.counted = false;
    this.hint = '先旋转选朝向，再点机身中心放下飞机';
    this.placedCount = 0;
    this.redraw();
  }

  private activeBoard(): PlaneBoard {
    if (this.phase === PHASE_PLACE_BLUE) {
      return this.blueBoard;
    }
    if (this.phase === PHASE_PLACE_PINK) {
      return this.pinkBoard;
    }
    return this.turn === BLUE ? this.pinkBoard : this.blueBoard;
  }

  private blueRemaining(): number {
    return this.blueBoard.remaining;
  }

  private pinkRemaining(): number {
    return this.pinkBoard.remaining;
  }

  private redraw(): void {
    // 状态刷新可能重建 Canvas：统一放到下一帧画一次，避免同一笔状态改动画两遍
    setTimeout(() => {
      this.render();
    }, 0);
  }

  private stopAnim(): void {
    if (this.animTimer >= 0) {
      clearTimeout(this.animTimer);
      this.animTimer = -1;
    }
  }

  /** 摆飞机阶段：点一下就用当前朝向放 */
  private handlePlaceTap(row: number, col: number): void {
    const board: PlaneBoard = this.activeBoard();
    if (!board.canPlace(row, col, this.dir)) {
      this.hint = '这里放不下——换一格，或先「旋转」换个朝向';
      this.redraw();
      return;
    }
    board.place(row, col, this.dir);
    this.sfx.play('place');
    this.placedCount = board.planeCount;
    if (board.ready) {
      this.hint = `摆好了 ${PLANE_COUNT} 架，点「摆好了」交给对方`;
    } else {
      this.hint = `已摆 ${board.planeCount}/${PLANE_COUNT} 架，继续放或换朝向`;
    }
    this.redraw();
  }

  /** 对轰阶段：点一格开火 */
  private handleShootTap(row: number, col: number): void {
    if (this.winner !== NONE) {
      return;
    }
    const board: PlaneBoard = this.activeBoard();
    const index: number = row * GRID_SIZE + col;
    const result: number = board.shoot(index);
    if (result === SHOT_NONE) {
      this.hint = '这一格已经打过了，换一格';
      this.redraw();
      return;
    }
    this.shots += 1;
    this.lastIndex = index;
    this.flashUntil = Date.now() + HIT_ANIM_MS;
    this.blueDown = this.blueBoard.downCount;
    this.pinkDown = this.pinkBoard.downCount;

    const shooterIsBlue: boolean = this.turn === BLUE;
    const shooterName: string = shooterIsBlue ? '蓝方' : '粉方';
    const targetName: string = shooterIsBlue ? '粉方' : '蓝方';

    if (result === SHOT_MISS) {
      this.sfx.play('fire');
      this.hint = `${shooterName}打空（X）· 轮到${targetName}`;
    } else if (result === SHOT_BODY) {
      this.sfx.play('fire');
      this.hint = `${shooterName}打中机身（o）· 只是击伤，轮到${targetName}`;
    } else {
      this.sfx.play('win');
      const left: number = board.remaining;
      this.hint = left > 0
        ? `击落！机头被打中（Y），${targetName}还剩 ${left} 架`
        : `击落！${targetName}三架全灭`;
    }

    // 胜负
    if (board.allDown) {
      this.winner = shooterIsBlue ? BLUE : PINK;
      this.blueDown = this.blueBoard.downCount;
      this.pinkDown = this.pinkBoard.downCount;
      this.resultVisible = true;
      this.hint = this.winner === BLUE ? '蓝方击落了全部飞机' : '粉方击落了全部飞机';
      if (!this.counted) {
        this.counted = true;
        if (this.winner === BLUE) {
          this.blueWins += 1;
        } else {
          this.pinkWins += 1;
        }
      }
      this.redraw();
      return;
    }

    this.turn = shooterIsBlue ? PINK : BLUE;
    this.redraw();
    this.startFlash();
  }

  private startFlash(): void {
    this.stopAnim();
    this.animTimer = setTimeout(() => {
      this.animTimer = -1;
      this.render();
    }, HIT_ANIM_MS);
  }

  private render(): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const size: number = Math.min(ctx.width, ctx.height);
    if (size <= 0) {
      return;
    }
    ctx.clearRect(0, 0, ctx.width, ctx.height);

    // 底板
    ctx.fillStyle = this.panelColor;
    ctx.fillRect(0, 0, size, size);

    // 左边留一行行号、上面留一列字母
    const labelGap: number = size * 0.055;
    const pad: number = labelGap + size * 0.035;
    const cell: number = (size - pad * 2) / GRID_SIZE;
    this.pad = pad;
    this.cell = cell;

    const placing: boolean = this.phase === PHASE_PLACE_BLUE || this.phase === PHASE_PLACE_PINK;
    const board: PlaneBoard = this.activeBoard();

    // 网格
    ctx.strokeStyle = this.lineColor;
    ctx.lineWidth = 1;
    for (let i = 0; i <= GRID_SIZE; i++) {
      const p: number = pad + i * cell;
      ctx.beginPath();
      ctx.moveTo(pad, p);
      ctx.lineTo(pad + GRID_SIZE * cell, p);
      ctx.stroke();
      ctx.beginPath();
      ctx.moveTo(p, pad);
      ctx.lineTo(p, pad + GRID_SIZE * cell);
      ctx.stroke();
    }

    // 坐标：上面 A~J，左边 1~10
    ctx.fillStyle = this.labelColor;
    ctx.font = `${Math.round(cell * 0.34)}px sans-serif`;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    const letters: string = 'ABCDEFGHIJ';
    for (let c = 0; c < GRID_SIZE; c++) {
      ctx.fillText(letters.charAt(c), pad + (c + 0.5) * cell, pad - labelGap * 0.6);
    }
    ctx.textAlign = 'right';
    for (let r = 0; r < GRID_SIZE; r++) {
      ctx.fillText(`${r + 1}`, pad - labelGap * 0.5, pad + (r + 0.5) * cell);
    }

    if (placing) {
      this.renderOwnPlanes(ctx, board, pad, cell);
    } else {
      this.renderShots(ctx, board, pad, cell);
    }
  }

  /** 摆飞机阶段：显示自己的飞机 */
  private renderOwnPlanes(ctx: CanvasRenderingContext2D, board: PlaneBoard, pad: number, cell: number): void {
    const color: string = this.phase === PHASE_PLACE_BLUE ? this.blueColor : this.pinkColor;
    const soft: string = this.phase === PHASE_PLACE_BLUE ? this.blueSoft : this.pinkSoft;

    for (let i = 0; i < board.planes.length; i++) {
      const plane: Plane = board.planes[i];
      for (let k = 0; k < plane.cells.length; k++) {
        const idx: number = plane.cells[k];
        const r: number = Math.floor(idx / GRID_SIZE);
        const c: number = idx % GRID_SIZE;
        const x: number = pad + c * cell;
        const y: number = pad + r * cell;
        ctx.fillStyle = k === 0 ? color : soft;
        ctx.fillRect(x + 1, y + 1, cell - 2, cell - 2);
        if (k === 0) {
          // 机头画个小三角，指向朝向
          ctx.fillStyle = '#FFFFFF';
          const cx: number = x + cell / 2;
          const cy: number = y + cell / 2;
          const t: number = cell * 0.16;
          ctx.beginPath();
          if (plane.dir === DIR_UP) {
            ctx.moveTo(cx, cy - t);
            ctx.lineTo(cx - t * 0.75, cy + t * 0.6);
            ctx.lineTo(cx + t * 0.75, cy + t * 0.6);
          } else if (plane.dir === DIR_DOWN) {
            ctx.moveTo(cx, cy + t);
            ctx.lineTo(cx - t * 0.75, cy - t * 0.6);
            ctx.lineTo(cx + t * 0.75, cy - t * 0.6);
          } else if (plane.dir === DIR_RIGHT) {
            ctx.moveTo(cx + t, cy);
            ctx.lineTo(cx - t * 0.6, cy - t * 0.75);
            ctx.lineTo(cx - t * 0.6, cy + t * 0.75);
          } else {
            ctx.moveTo(cx - t, cy);
            ctx.lineTo(cx + t * 0.6, cy - t * 0.75);
            ctx.lineTo(cx + t * 0.6, cy + t * 0.75);
          }
          ctx.closePath();
          ctx.fill();
        }
      }
    }
  }

  /** 对轰阶段：只显示打过的痕迹，绝不画对方的飞机 */
  private renderShots(ctx: CanvasRenderingContext2D, board: PlaneBoard, pad: number, cell: number): void {
    const flash: boolean = this.lastIndex >= 0 && Date.now() < this.flashUntil;
    for (let i = 0; i < board.shots.length; i++) {
      const v: number = board.shots[i];
      if (v === SHOT_NONE) {
        continue;
      }
      const r: number = Math.floor(i / GRID_SIZE);
      const c: number = i % GRID_SIZE;
      const x: number = pad + c * cell;
      const y: number = pad + r * cell;
      const cx: number = x + cell / 2;
      const cy: number = y + cell / 2;

      if (v === SHOT_DOWN_BODY) {
        ctx.fillStyle = 'rgba(232,69,60,0.16)';
        ctx.fillRect(x + 1, y + 1, cell - 2, cell - 2);
        continue;
      }
      if (v === SHOT_MISS) {
        ctx.strokeStyle = this.missColor;
        ctx.lineWidth = Math.max(1.5, cell * 0.045);
        const t: number = cell * 0.16;
        ctx.beginPath();
        ctx.moveTo(cx - t, cy - t);
        ctx.lineTo(cx + t, cy + t);
        ctx.moveTo(cx + t, cy - t);
        ctx.lineTo(cx - t, cy + t);
        ctx.stroke();
        continue;
      }
      if (v === SHOT_BODY) {
        ctx.strokeStyle = this.bodyColor;
        ctx.lineWidth = Math.max(2, cell * 0.075);
        ctx.beginPath();
        ctx.arc(cx, cy, cell * 0.24, 0, Math.PI * 2);
        ctx.stroke();
        continue;
      }
      // 机头：击落
      const radius: number = cell * 0.3;
      ctx.fillStyle = this.noseColor;
      ctx.beginPath();
      ctx.arc(cx, cy, radius, 0, Math.PI * 2);
      ctx.fill();
      ctx.strokeStyle = '#FFFFFF';
      ctx.lineWidth = Math.max(2, cell * 0.06);
      const t: number = radius * 0.55;
      ctx.beginPath();
      ctx.moveTo(cx - t, cy - t);
      ctx.lineTo(cx + t, cy + t);
      ctx.moveTo(cx + t, cy - t);
      ctx.lineTo(cx - t, cy + t);
      ctx.stroke();
    }

    // 刚打中的那一格闪一下
    if (flash && this.lastIndex >= 0) {
      const r: number = Math.floor(this.lastIndex / GRID_SIZE);
      const c: number = this.lastIndex % GRID_SIZE;
      ctx.strokeStyle = '#FFFFFF';
      ctx.lineWidth = 2;
      ctx.strokeRect(pad + c * cell + 2, pad + r * cell + 2, cell - 4, cell - 4);
    }
  }

  private handleTap(x: number, y: number): void {
    if (this.phase === PHASE_COVER_BLUE || this.phase === PHASE_COVER_PINK) {
      return;
    }
    if (this.cell <= 0) {
      return;
    }
    const col: number = Math.floor((x - this.pad) / this.cell);
    const row: number = Math.floor((y - this.pad) / this.cell);
    if (row < 0 || row >= GRID_SIZE || col < 0 || col >= GRID_SIZE) {
      return;
    }
    if (this.phase === PHASE_BATTLE) {
      this.handleShootTap(row, col);
    } else {
      this.handlePlaceTap(row, col);
    }
  }

  private placeTitle(): string {
    return this.phase === PHASE_PLACE_BLUE ? '蓝方摆飞机' : '粉方摆飞机';
  }

  private placeColor(): string {
    return this.phase === PHASE_PLACE_BLUE ? this.blueColor : this.pinkColor;
  }

  /** 摆飞机阶段的按钮区 */
  @Builder
  placeControls() {
    Column() {
      Row() {
        Text('朝向')
          .fontSize(12)
          .fontColor('#8A94A6')
        Text(dirName(this.dir))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .margin({ left: 8 })
        Blank()
        Text(`已放 ${this.placedCount}/${PLANE_COUNT}`)
          .fontSize(12)
          .fontColor('#8A94A6')
      }
      .width('100%')

      Row() {
        Button('旋转')
          .fontSize(14)
          .height(40)
          .layoutWeight(1)
          .backgroundColor('#232C38')
          .onClick(() => {
            this.sfx.tap();
            this.dir = nextDir(this.dir);
            this.redraw();
          })
        Button('撤销')
          .fontSize(14)
          .height(40)
          .layoutWeight(1)
          .margin({ left: 10 })
          .backgroundColor('#232C38')
          .enabled(this.placedCount > 0)
          .fontColor(this.placedCount > 0 ? '#FFFFFF' : '#5E6877')
          .onClick(() => {
            this.sfx.tap();
            this.activeBoard().removeLast();
            this.placedCount = this.activeBoard().planeCount;
            this.hint = '撤掉了一架，重新放';
            this.redraw();
          })
        Button('随机')
          .fontSize(14)
          .height(40)
          .layoutWeight(1)
          .margin({ left: 10 })
          .backgroundColor('#232C38')
          .onClick(() => {
            this.sfx.tap();
            const seed: number = Date.now() % 1000000 + this.phase * 7919;
            this.activeBoard().randomFill(seed);
            this.placedCount = this.activeBoard().planeCount;
            this.hint = '随机摆好了，不满意可以撤销或重来';
            this.redraw();
          })
      }
      .width('100%')
      .margin({ top: 12 })

      Button(this.placedCount === PLANE_COUNT ? '摆好了，交给对方' : `还差 ${PLANE_COUNT - this.placedCount} 架`)
        .fontSize(15)
        .height(44)
        .width('100%')
        .margin({ top: 12 })
        .backgroundColor(this.placedCount === PLANE_COUNT ? this.placeColor() : '#232C38')
        .fontColor(this.placedCount === PLANE_COUNT ? '#FFFFFF' : '#5E6877')
        .enabled(this.placedCount === PLANE_COUNT)
        .onClick(() => {
          this.sfx.tap();
          this.nextPhase();
        })
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 14 })
  }

  private nextPhase(): void {
    if (this.phase === PHASE_PLACE_BLUE) {
      this.phase = PHASE_COVER_PINK;
      this.dir = DIR_UP;
      this.hint = '把手机交给粉方，别偷看蓝方的飞机';
    } else if (this.phase === PHASE_PLACE_PINK) {
      this.phase = PHASE_BATTLE;
      this.turn = BLUE;
      this.hint = '开打：蓝方先手，点对方格子喊坐标';
    }
    this.redraw();
  }

  /** 遮罩：摆放阶段的挡板 */
  @Builder
  coverCard() {
    Column() {
      Text(this.phase === PHASE_COVER_BLUE ? '蓝方摆飞机' : '粉方摆飞机')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
      Text(this.phase === PHASE_COVER_BLUE
        ? '把手机交给蓝方，粉方先回避一下'
        : '把手机交给粉方，蓝方先回避一下')
        .fontSize(13)
        .fontColor('#8A94A6')
        .margin({ top: 8 })
      Text(`每人 ${PLANE_COUNT} 架，可以叠着放，但不能重叠`)
        .fontSize(12)
        .fontColor('#5E6877')
        .margin({ top: 16 })
      Button(this.phase === PHASE_COVER_BLUE ? '我是蓝方，开始摆' : '我是粉方，开始摆')
        .fontSize(15)
        .height(46)
        .width(200)
        .margin({ top: 24 })
        .backgroundColor(this.phase === PHASE_COVER_BLUE ? this.blueColor : this.pinkColor)
        .onClick(() => {
          this.sfx.tap();
          this.phase = this.phase === PHASE_COVER_BLUE ? PHASE_PLACE_BLUE : PHASE_PLACE_PINK;
          this.dir = DIR_UP;
          this.placedCount = this.activeBoard().planeCount;
          this.hint = '先旋转选朝向，再点机身中心放下飞机';
          this.redraw();
        })
    }
    .width('100%')
    .padding(24)
    .alignItems(HorizontalAlign.Center)
  }

  /** 终局提示条 */
  @Builder
  resultBar() {
    Row() {
      Text(this.winner === BLUE ? `蓝方胜 · ${this.shots} 发` : `粉方胜 · ${this.shots} 发`)
        .fontSize(14)
        .maxLines(1)
        .margin({ right: 6 })
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
      Blank()
      Button('再来一局')
        .fontSize(13)
        .height(30)
        .backgroundColor(this.winner === BLUE ? this.blueColor : this.pinkColor)
        .onClick(() => {
          this.sfx.tap();
          this.restart();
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
        .fontSize(11.5)
        .lineHeight(19)
        .fontColor('#727D8C')
        .margin({ top: 6 })
      Row() {
        Text('X 落空')
          .fontSize(11)
          .fontColor(this.missColor)
        Text('o 击伤')
          .fontSize(11)
          .fontColor(this.bodyColor)
          .margin({ left: 14 })
        Text('Y 击落')
          .fontSize(11)
          .fontColor(this.noseColor)
          .margin({ left: 14 })
      }
      .margin({ top: 8 })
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
        Text('飞机棋')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
        Blank()
        Text('重开')
          .fontSize(15)
          .fontColor('#E8453C')
          .onClick(() => {
            this.sfx.tap();
            this.restart();
          })
      }
      .width('100%')
      .height(52)
      .padding({ left: 18, right: 18 })

      // 剩余飞机 / 回合
      Row() {
        Row() {
          Image($r('app.media.meeple_blue'))
            .width(16)
            .height(16)
          Text(`蓝 ${this.blueRemaining()}`)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.turn === BLUE && this.winner === NONE ? '#FFFFFF' : '#8A94A6')
            .margin({ left: 6 })
        }
        .padding({ left: 10, right: 12, top: 5, bottom: 5 })
        .borderRadius(14)
        .backgroundColor(this.turn === BLUE && this.winner === NONE ? '#25303F' : '#00000000')

        Text('·')
          .fontSize(16)
          .fontColor('#3C4553')
          .margin({ left: 6, right: 6 })

        Row() {
          Image($r('app.media.meeple_pink'))
            .width(16)
            .height(16)
          Text(`粉 ${this.pinkRemaining()}`)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.turn === PINK && this.winner === NONE ? '#FFFFFF' : '#8A94A6')
            .margin({ left: 6 })
        }
        .padding({ left: 10, right: 12, top: 5, bottom: 5 })
        .borderRadius(14)
        .backgroundColor(this.turn === PINK && this.winner === NONE ? '#25303F' : '#00000000')

        Blank()
        Text(this.phase === PHASE_BATTLE ? `第 ${this.shots + 1} 发` : '摆飞机')
          .fontSize(12)
          .fontColor('#7C8797')
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 4, bottom: 10 })

      // 棋盘：Stack 自己撑成正方形，遮罩/终局条才能按 100% 覆盖
      Column() {
        Stack({ alignContent: Alignment.Bottom }) {
          Canvas(this.ctx)
            .width('100%')
            .height('100%')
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

          if (this.phase === PHASE_COVER_BLUE || this.phase === PHASE_COVER_PINK) {
            Column() {
              this.coverCard()
            }
            .width('100%')
            .height('100%')
            .justifyContent(FlexAlign.Center)
            .backgroundColor('rgba(14,17,22,0.97)')
          }

          if (this.winner !== NONE && this.resultVisible) {
            Column() {
              this.resultBar()
            }
            .width('100%')
            .hitTestBehavior(HitTestMode.Transparent)
          }
        }
        .height('100%')
        .aspectRatio(1)
        .borderRadius(10)
        .clip(true)
      }
      .height(300)
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ left: 12, right: 12 })

      // 提示
      Text(this.hint)
        .fontSize(13)
        .fontColor(this.winner === NONE ? '#8A94A6' : this.hintColor)
        .margin({ top: 12 })

      // 摆飞机阶段的按钮
      if (this.phase === PHASE_PLACE_BLUE || this.phase === PHASE_PLACE_PINK) {
        this.placeControls()
      }

      // 玩法说明
      Scroll() {
        this.rulesCard()
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 18, right: 18, top: 12 })
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.bgColor)
  }
}
