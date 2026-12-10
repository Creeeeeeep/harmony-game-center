import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { PoisonGame, CandyPick, RoundRecord, BLUE, PINK, NONE, CANDY_COUNT, otherPlayer } from '../game/PoisonCandy';
import { Sfx, getSfx } from '../common/Sfx';

/** 阶段：交接遮罩 → 先手选毒 → 再交接 → 后手选毒 → 吃糖 → 本局结算 → 整场结束 */
const PH_COVER = 0;
const PH_PICK_FIRST = 1;
const PH_PICK_SECOND = 2;
const PH_PLAY = 3;
const PH_ROUND_END = 4;
const PH_MATCH_END = 5;

/** 糖格状态：0 未知 / 1 被吃空 / 2 蓝吃过 / 3 粉吃过 / 4 蓝的毒糖 / 5 粉的毒糖 */
const TILE_UNKNOWN = 0;
const TILE_EATEN = 1;
const TILE_BLUE = 2;
const TILE_PINK = 3;
const TILE_POISON_BLUE = 4;
const TILE_POISON_PINK = 5;

/**
 * 毒糖试炼：两人轮流吃糖或收手，吃糖翻倍，踩到对方的毒糖当场出局。
 * 三局总分定胜负，同分加赛。
 */
@Entry
@Component
struct PoisonPage {
  @StorageLink('poisonBlueWins') blueWins: number = 0;
  @StorageLink('poisonPinkWins') pinkWins: number = 0;
  @StorageLink('poisonDraws') draws: number = 0;

  @State phase: number = PH_COVER;
  /** 本局先手（选毒的先后顺序按它来） */
  @State firstOfRound: number = BLUE;
  /** 当前正在选毒糖的人 */
  @State pickingPlayer: number = BLUE;
  /** 本局先手是否已经选完（决定遮罩之后进哪个选毒阶段） */
  @State firstPicked: boolean = false;
  @State hint: string = '';
  @State tileState: number[] = [];
  @State current: number = BLUE;
  @State scoreBlue: number = 1;
  @State scorePink: number = 1;
  @State totalBlue: number = 0;
  @State totalPink: number = 0;
  @State roundNo: number = 1;
  @State overtime: boolean = false;
  @State stoppedBlue: boolean = false;
  @State stoppedPink: boolean = false;
  @State pickIndex: number = -1;
  @State lastPickText: string = '';
  @State roundSummary: string = '';
  @State matchSummary: string = '';
  @State resultVisible: boolean = true;
  @State revealPoison: boolean = false;

  private game: PoisonGame = new PoisonGame(CANDY_COUNT);
  private sfx: Sfx = getSfx();
  private counted: boolean = false;
  private readonly tiles: number[] = [0, 1, 2, 3, 4, 5, 6, 7, 8];

  private bgColor: string = '#0E1116';
  private panelColor: string = '#171C24';
  private blueColor: string = '#3D7EFF';
  private pinkColor: string = '#FF5C9E';
  private blueSoft: string = '#1C2E4D';
  private pinkSoft: string = '#3A1E2B';
  private candyColor: string = '#212B3A';
  private deadColor: string = '#141A22';
  private hintColor: string = '#E8C46A';
  private rulesText: string =
    '每局双方各秘密选 1 颗毒糖（可以撞在同一颗上，撞了就对两人都安全）。\n' +
    '轮流决定「吃糖」或「收手」：吃自己选的毒糖没事，踩到对方的毒糖立刻出局，本局 0 分、对方拿走自己当前的分。\n' +
    '吃安全糖分数翻倍（从 1 开始），吃完这一手换对方；对方已经收手就继续自己吃。\n' +
    '双方都收手或糖被吃光时比分数，三局总分高者胜，同分加赛。';

  aboutToAppear(): void {
    AppStorage.setOrCreate<number>('poisonBlueWins', this.blueWins);
    AppStorage.setOrCreate<number>('poisonPinkWins', this.pinkWins);
    AppStorage.setOrCreate<number>('poisonDraws', this.draws);
    this.sfx.init(getContext(this) as common.UIAbilityContext);
    this.startMatch();
  }

  aboutToDisappear(): void {
    this.sfx.release();
  }

  // ---------- 流程 ----------

  private startMatch(): void {
    this.game.startMatch();
    this.counted = false;
    this.overtime = false;
    this.totalBlue = 0;
    this.totalPink = 0;
    this.matchSummary = '';
    this.beginPick(this.game.firstPlayer);
  }

  /** 进入某一局的「选毒糖」阶段（先给谁选就弹哪个遮罩） */
  private beginPick(first: number): void {
    this.firstOfRound = first;
    this.pickingPlayer = first;
    this.firstPicked = false;
    this.phase = PH_COVER;
    this.pickIndex = -1;
    this.revealPoison = false;
    this.roundSummary = '';
    this.lastPickText = '';
    this.syncScores();
    this.syncTiles();
    this.hint = first === BLUE ? '蓝方先选毒糖' : '粉方先选毒糖';
  }

  /** 确认当前这位玩家选的毒糖；选完先手后还要把手机交给后手再选一次 */
  private confirmPoison(): void {
    if (this.pickIndex < 0) {
      this.hint = '先点一颗糖当作毒糖';
      return;
    }
    const player: number = this.pickingPlayer;
    if (!this.game.setPoison(player, this.pickIndex)) {
      this.hint = '这颗糖不能选，换一颗';
      return;
    }
    const first: boolean = this.phase === PH_PICK_FIRST;
    this.pickIndex = -1;
    if (first) {
      this.firstPicked = true;
      this.pickingPlayer = otherPlayer(player);
      this.phase = PH_COVER;
      this.hint = this.pickingPlayer === BLUE ? '把手机交给蓝方' : '把手机交给粉方';
    } else {
      this.phase = PH_PLAY;
      this.hint = this.game.current === BLUE ? '开始！蓝方先手' : '开始！粉方先手';
    }
    this.syncTiles();
  }

  private eatTile(index: number): void {
    if (this.phase !== PH_PLAY) {
      return;
    }
    const pick: CandyPick | undefined = this.game.eatAt(index);
    if (pick === undefined) {
      this.hint = '这颗不能吃了，换一颗';
      return;
    }
    if (pick.safe) {
      this.sfx.play('candy');
    } else {
      this.sfx.play('fail');
    }
    this.current = this.game.current;
    this.lastPickText = pick.safe
      ? `${pick.score} 分` + (pick.ownPoison ? '（自己的毒糖，安全）' : '')
      : '踩到对方的毒糖！';
    this.syncScores();
    this.syncTiles();
    if (this.game.roundDone) {
      this.finishRound();
      return;
    }
    this.hint = this.game.current === BLUE ? '轮到蓝方' : '轮到粉方';
  }

  private foldTurn(): void {
    if (this.phase !== PH_PLAY) {
      return;
    }
    if (!this.game.fold()) {
      return;
    }
    this.lastPickText = '收手';
    this.syncScores();
    this.syncTiles();
    if (this.game.roundDone) {
      this.finishRound();
      return;
    }
    this.hint = this.game.current === BLUE ? '轮到蓝方' : '轮到粉方';
  }

  private finishRound(): void {
    const rec: RoundRecord | undefined = this.game.roundRecord;
    if (rec === undefined) {
      return;
    }
    this.phase = PH_ROUND_END;
    this.revealPoison = true;
    const blueReveal: string = `蓝方毒糖 ${rec.poisonBlue + 1} 号`;
    const pinkReveal: string = `粉方毒糖 ${rec.poisonPink + 1} 号`;
    const reason: string = this.game.reasonText();
    if (this.game.tieRound) {
      this.roundSummary = `同分重开（${rec.scoreBlue}:${rec.scorePink}）\n${blueReveal} · ${pinkReveal}`;
      this.hint = '本局平局，重开这一局';
    } else if (rec.overtime) {
      this.roundSummary = `加赛结束 ${rec.scoreBlue}:${rec.scorePink}\n${blueReveal} · ${pinkReveal}`;
      this.hint = '加赛结束';
    } else {
      const who: string = rec.winner === BLUE ? '蓝方' : '粉方';
      this.roundSummary = `第 ${rec.round} 局 ${who}胜 ${rec.scoreBlue}:${rec.scorePink}（${reason}）\n${blueReveal} · ${pinkReveal}`;
      this.hint = `${who}拿下第 ${rec.round} 局`;
    }
    this.syncScores();
    this.syncTiles();
    if (this.game.matchOver) {
      this.phase = PH_MATCH_END;
      this.recordWin();
      this.sfx.play('win');
      this.matchSummary = this.game.matchWinner === BLUE ? '蓝方赢了整场' : '粉方赢了整场';
    }
  }

  private nextRound(): void {
    if (this.game.matchOver) {
      return;
    }
    this.game.advance();
    this.roundNo = this.game.round;
    this.overtime = this.game.overtime;
    this.beginPick(this.game.firstPlayer);
  }

  private recordWin(): void {
    if (this.counted) {
      return;
    }
    this.counted = true;
    if (this.game.matchWinner === BLUE) {
      this.blueWins += 1;
    } else if (this.game.matchWinner === PINK) {
      this.pinkWins += 1;
    } else {
      this.draws += 1;
    }
  }

  private restart(): void {
    this.startMatch();
  }

  private syncScores(): void {
    this.scoreBlue = this.game.scoreBlue;
    this.scorePink = this.game.scorePink;
    this.totalBlue = this.game.totalBlue;
    this.totalPink = this.game.totalPink;
    this.current = this.game.current;
    this.stoppedBlue = this.game.blueStopped;
    this.stoppedPink = this.game.pinkStopped;
    this.roundNo = this.game.round;
    this.overtime = this.game.overtime;
  }

  /** 把内核状态翻成格子状态；选毒阶段只显示自己的选择 */
  private syncTiles(): void {
    const out: number[] = [];
    for (let i = 0; i < this.game.candyCount; i++) {
      // 本局结束时先亮毒糖，让双方看清踩在哪
      if (this.revealPoison && i === this.game.poisonBlue) {
        out.push(TILE_POISON_BLUE);
        continue;
      }
      if (this.revealPoison && i === this.game.poisonPink) {
        out.push(TILE_POISON_PINK);
        continue;
      }
      out.push(this.game.remaining[i] ? TILE_UNKNOWN : TILE_EATEN);
    }
    this.tileState = out;
  }

  private tileColor(index: number): string {
    if ((this.phase === PH_PICK_FIRST || this.phase === PH_PICK_SECOND) && this.pickingPlayer === BLUE && index === this.pickIndex) {
      return this.blueSoft;
    }
    if ((this.phase === PH_PICK_FIRST || this.phase === PH_PICK_SECOND) && this.pickingPlayer === PINK && index === this.pickIndex) {
      return this.pinkSoft;
    }
    if (this.phase === PH_PLAY && index === this.pickIndex) {
      return this.panelColor;
    }
    const s: number = this.tileState[index] !== undefined ? this.tileState[index] : TILE_UNKNOWN;
    if (s === TILE_EATEN) {
      return this.deadColor;
    }
    if (s === TILE_POISON_BLUE) {
      return this.blueSoft;
    }
    if (s === TILE_POISON_PINK) {
      return this.pinkSoft;
    }
    return this.candyColor;
  }

  private tileLabel(index: number): string {
    if ((this.phase === PH_PICK_FIRST || this.phase === PH_PICK_SECOND) && this.pickingPlayer === BLUE && index === this.pickIndex) {
      return '毒';
    }
    if ((this.phase === PH_PICK_FIRST || this.phase === PH_PICK_SECOND) && this.pickingPlayer === PINK && index === this.pickIndex) {
      return '毒';
    }
    if (this.phase === PH_PLAY && index === this.pickIndex) {
      return '毒';
    }
    const s: number = this.tileState[index] !== undefined ? this.tileState[index] : TILE_UNKNOWN;
    if (s === TILE_EATEN) {
      return '空';
    }
    if (s === TILE_POISON_BLUE) {
      return '蓝毒';
    }
    if (s === TILE_POISON_PINK) {
      return '粉毒';
    }
    return '糖';
  }

  /** 糖格上要不要显示贴图（没被吃、没被翻开、没被选中时才是完整一颗糖） */
  private tileShowsCandy(index: number): boolean {
    return this.tileLabel(index) === '糖';
  }

  private tileKey(index: number): string {
    return `${index}-${this.tileState[index]}-${this.phase}-${this.pickIndex}`;
  }

  private roundLine(): string {
    if (this.overtime) {
      return `加赛 · 总分 ${this.totalBlue}:${this.totalPink}`;
    }
    return `第 ${this.roundNo} 局 · 总分 ${this.totalBlue}:${this.totalPink}`;
  }

  // ---------- UI ----------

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

  @Builder
  coverCard(title: string, subtitle: string, buttonText: string, buttonColor: string) {
    Column() {
      Text(title)
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
      Text(subtitle)
        .fontSize(13)
        .fontColor('#8A94A6')
        .margin({ top: 10 })
      Button(buttonText)
        .fontSize(16)
        .height(46)
        .width('80%')
        .backgroundColor(buttonColor)
        .margin({ top: 24 })
        .onClick(() => {
          this.sfx.tap();
          this.phase = this.firstPicked ? PH_PICK_SECOND : PH_PICK_FIRST;
          this.hint = this.pickingPlayer === BLUE ? '蓝方：选一颗糖当毒糖' : '粉方：选一颗糖当毒糖';
        })
    }
    .width('100%')
    .height(300)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.panelColor)
    .borderRadius(16)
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
        Text('毒糖试炼')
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

      // 比分
      Row() {
        Row() {
          Image($r('app.media.meeple_blue'))
            .width(16)
            .height(16)
          Text(`${this.scoreBlue}`)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .margin({ left: 6 })
        }
        .padding({ left: 10, right: 12, top: 4, bottom: 4 })
        .borderRadius(14)
        .backgroundColor(this.current === BLUE && this.phase === PH_PLAY ? this.blueSoft : '#00000000')

        Text('·').fontSize(15).fontColor('#3C4553').margin({ left: 6, right: 6 })

        Row() {
          Image($r('app.media.meeple_pink'))
            .width(16)
            .height(16)
          Text(`${this.scorePink}`)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .margin({ left: 6 })
        }
        .padding({ left: 10, right: 12, top: 4, bottom: 4 })
        .borderRadius(14)
        .backgroundColor(this.current === PINK && this.phase === PH_PLAY ? this.pinkSoft : '#00000000')

        Blank()
        Text(this.roundLine())
          .fontSize(11.5)
          .fontColor('#7C8797')
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 2, bottom: 8 })

      // 棋盘 / 遮罩 / 结算
      Stack({ alignContent: Alignment.Center }) {
        Column() {
          ForEach([0, 1, 2], (row: number) => {
            Row() {
              ForEach([0, 1, 2], (col: number) => {
                Stack() {
                  if (this.tileShowsCandy(row * 3 + col)) {
                    Image($r('app.media.candy'))
                      .width('62%')
                      .height('62%')
                      .objectFit(ImageFit.Contain)
                      .draggable(false)
                  } else {
                    Text(this.tileLabel(row * 3 + col))
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.tileState[row * 3 + col] === TILE_EATEN ? '#4A5566' : '#FFFFFF')
                  }
                }
                .width('31%')
                .aspectRatio(1)
                .borderRadius(14)
                .backgroundColor(this.tileColor(row * 3 + col))
                .border({
                  width: this.pickIndex === row * 3 + col ? 2 : 1,
                  color: this.pickIndex === row * 3 + col ? this.hintColor : '#232C38'
                })
                .margin(4)
                .onClick(() => {
                  this.sfx.tap();
                  if (this.phase === PH_PICK_FIRST || this.phase === PH_PICK_SECOND) {
                    if (this.game.remaining[row * 3 + col]) {
                      this.pickIndex = row * 3 + col;
                    }
                    return;
                  }
                  this.eatTile(row * 3 + col);
                })
              }, (col: number) => `${row}-${col}-${this.tileKey(row * 3 + col)}`)
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
          }, (row: number) => `row-${row}-${this.phase}`)
        }
        .width('100%')
        .padding({ left: 10, right: 10 })

        if (this.phase === PH_COVER) {
          this.coverCard(
            this.pickingPlayer === BLUE ? '蓝方选毒糖' : '粉方选毒糖',
            this.pickingPlayer === BLUE ? '把手机交给蓝方，粉方先回避一下' : '把手机交给粉方，蓝方先回避一下',
            this.pickingPlayer === BLUE ? '我是蓝方，开始选' : '我是粉方，开始选',
            this.pickingPlayer === BLUE ? this.blueColor : this.pinkColor
          )
        }
      }
      .width('100%')
      .padding({ left: 12, right: 12 })

      // 提示
      Text(this.hint)
        .fontSize(13)
        .fontColor(this.phase === PH_ROUND_END || this.phase === PH_MATCH_END ? this.hintColor : '#8A94A6')
        .margin({ top: 10 })
        .textAlign(TextAlign.Center)

      if (this.lastPickText.length > 0 && this.phase === PH_PLAY) {
        Text(this.lastPickText)
          .fontSize(12)
          .fontColor('#7C8797')
          .margin({ top: 4 })
      }

      // 操作区
      Column() {
        if (this.phase === PH_PICK_FIRST || this.phase === PH_PICK_SECOND) {
          Button('就是这颗')
            .fontSize(16)
            .height(46)
            .width('100%')
            .backgroundColor(this.pickingPlayer === BLUE ? this.blueColor : this.pinkColor)
            .enabled(this.pickIndex >= 0)
            .onClick(() => {
              this.sfx.tap();
              this.confirmPoison();
            })
        } else if (this.phase === PH_PLAY) {
          Row() {
            Button('收手')
              .fontSize(16)
              .height(46)
              .layoutWeight(1)
              .backgroundColor('#232C38')
              .onClick(() => {
                this.sfx.tap();
                this.foldTurn();
              })
            Button(this.current === BLUE ? '蓝方吃糖' : '粉方吃糖')
              .fontSize(16)
              .height(46)
              .layoutWeight(1)
              .margin({ left: 12 })
              .backgroundColor(this.current === BLUE ? this.blueColor : this.pinkColor)
              .onClick(() => {
                this.sfx.tap();
                this.eatTile(this.firstRemaining());
              })
          }
          .width('100%')
          Text('点上面的糖也能直接吃；收手后对方可以继续吃')
            .fontSize(11)
            .fontColor('#4E5866')
            .margin({ top: 8 })
        } else if (this.phase === PH_ROUND_END || this.phase === PH_MATCH_END) {
          Text(this.phase === PH_MATCH_END ? this.matchSummary : this.roundSummary)
            .fontSize(13)
            .lineHeight(21)
            .fontColor('#C9D2E0')
            .textAlign(TextAlign.Center)
            .margin({ bottom: 10 })
          if (this.phase === PH_MATCH_END) {
            Button('再来一场')
              .fontSize(16)
              .height(46)
              .width('100%')
              .backgroundColor('#E8453C')
              .onClick(() => {
                this.sfx.tap();
                this.restart();
              })
          } else {
            Button(this.game.tieRound ? '重开这一局' : '下一局')
              .fontSize(16)
              .height(46)
              .width('100%')
              .backgroundColor(this.blueColor)
              .onClick(() => {
                this.sfx.tap();
                this.nextRound();
              })
          }
        }
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 12 })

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

  /** 「吃糖」按钮默认吃第一颗没吃过的 */
  private firstRemaining(): number {
    for (let i = 0; i < this.game.candyCount; i++) {
      if (this.game.remaining[i]) {
        return i;
      }
    }
    return -1;
  }
}
