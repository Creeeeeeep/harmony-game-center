import { router } from '@kit.ArkUI';
import { Sfx, getSfx } from '../common/Sfx';
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Recorder } from '../common/Recorder';
import { ToneTrack, ToneScore, verdict, SILENT } from '../game/ToneMatch';
import { ToneScorePack } from '../game/ToneScoreCore';
import { scorePackAsync } from '../game/ToneScorer';

/** 阶段：粉方出题 → 蓝方听/模仿/得分 → 蓝方出题 → 粉方听/模仿/得分 → 结算 */
const PH_COVER_PINK_CH: number = 0;
const PH_PINK_CH: number = 1;
const PH_COVER_BLUE: number = 2;
const PH_BLUE_LISTEN: number = 3;
const PH_BLUE_IMITATE: number = 4;
const PH_BLUE_SCORE: number = 5;
const PH_COVER_BLUE_CH: number = 6;
const PH_BLUE_CH: number = 7;
const PH_COVER_PINK: number = 8;
const PH_PINK_LISTEN: number = 9;
const PH_PINK_IMITATE: number = 10;
const PH_PINK_SCORE: number = 11;
const PH_RESULT: number = 12;

const MAX_CHALLENGE_MS: number = 5000;
const TIE_MARGIN: number = 2;
const TICK_MS: number = 100;

@Entry
@Component
struct TonePage {
  @StorageLink('toneBlueWins') blueWins: number = 0;
  @StorageLink('tonePinkWins') pinkWins: number = 0;
  @StorageLink('toneDraws') draws: number = 0;

  @State phase: number = PH_COVER_PINK_CH;
  @State hint: string = '粉方先出题：随便说一句话';
  @State recording: boolean = false;
  @State elapsedMs: number = 0;
  @State limitMs: number = MAX_CHALLENGE_MS;
  @State listenCount: number = 0;
  @State blueTotal: number = 0;
  @State pinkTotal: number = 0;
  @State refLabel: string = '';
  @State candLabel: string = '';
  @State bluePitch: number = 0;
  @State blueContour: number = 0;
  @State blueRhythm: number = 0;
  @State pinkPitch: number = 0;
  @State pinkContour: number = 0;
  @State pinkRhythm: number = 0;
  @State verdictText: string = '';
  @State refRangeText: string = '';
  @State permissionOk: boolean = false;
  @State resultVisible: boolean = true;

  private recorder: Recorder = new Recorder();
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private ticker: number = -1;

  // 两段题目与两次模仿的采样
  private pinkChallenge: number[] = [];
  private blueChallenge: number[] = [];
  private blueImitation: number[] = [];
  private pinkImitation: number[] = [];

  // 画曲线用的轨道
  private refTrack: ToneTrack = new ToneTrack();
  private candTrack: ToneTrack = new ToneTrack();
  private counted: boolean = false;
  /** 打分是否正在后台跑，避免重复提交 */
  private scoring: boolean = false;
  /** 重开时自增，丢弃上一次还没回来的打分结果 */
  private scoreToken: number = 0;

  private blueScore: ToneScore = new ToneScore();
  private pinkScore: ToneScore = new ToneScore();

  private bgColor: string = '#0E1116';
  private panelColor: string = '#151A21';
  private blueColor: string = '#3D7EFF';
  private pinkColor: string = '#FF5C9E';
  private refColor: string = '#6E7889';
  private accent: string = '#E8453C';
  private hintColor: string = '#E8C46A';

  private sfx: Sfx = getSfx();

  aboutToAppear(): void {
    this.sfx.init(getContext(this) as common.UIAbilityContext);
    AppStorage.setOrCreate<number>('toneBlueWins', this.blueWins);
    AppStorage.setOrCreate<number>('tonePinkWins', this.pinkWins);
    AppStorage.setOrCreate<number>('toneDraws', this.draws);
    this.requestMic();
    this.restart();
  }

  aboutToDisappear(): void {
    this.stopTicker();
    this.sfx.release();
  }

  private async requestMic(): Promise<void> {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const perms: Permissions[] = ['ohos.permission.MICROPHONE'];
      const result = await atManager.requestPermissionsFromUser(getContext(this) as common.UIAbilityContext, perms);
      const codes: number[] = result.authResults;
      this.permissionOk = codes.length > 0 && codes[0] === 0;
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      console.error(`requestMic failed: ${e.code} ${e.message}`);
      this.permissionOk = false;
    }
    if (!this.permissionOk) {
      this.hint = '没有麦克风权限，去系统设置里开一下';
    }
  }

  private restart(): void {
    this.stopTicker();
    this.phase = PH_COVER_PINK_CH;
    this.recording = false;
    this.elapsedMs = 0;
    this.limitMs = MAX_CHALLENGE_MS;
    this.listenCount = 0;
    this.blueTotal = 0;
    this.pinkTotal = 0;
    this.bluePitch = 0;
    this.blueContour = 0;
    this.blueRhythm = 0;
    this.pinkPitch = 0;
    this.pinkContour = 0;
    this.pinkRhythm = 0;
    this.verdictText = '';
    this.refRangeText = '';
    this.resultVisible = true;
    this.counted = false;
    this.scoreToken = this.scoreToken + 1;
    this.pinkChallenge = [];
    this.blueChallenge = [];
    this.blueImitation = [];
    this.pinkImitation = [];
    this.refTrack = new ToneTrack();
    this.candTrack = new ToneTrack();
    this.hint = '粉方先出题：随便说一句话';
    this.redraw();
  }

  private blueTurn(): boolean {
    return this.phase <= PH_BLUE_SCORE;
  }

  private stopTicker(): void {
    if (this.ticker >= 0) {
      clearInterval(this.ticker);
      this.ticker = -1;
    }
  }

  private async beginRecord(limit: number): Promise<void> {
    if (this.recording) {
      return;
    }
    const ok: boolean = await this.recorder.start();
    if (!ok) {
      this.hint = '录音启动失败，检查麦克风权限';
      return;
    }
    this.recording = true;
    this.elapsedMs = 0;
    this.limitMs = limit;
    this.ticker = setInterval(() => {
      this.elapsedMs = this.recorder.durationMs();
      if (this.elapsedMs >= this.limitMs) {
        this.finishRecord();
      }
    }, TICK_MS);
  }

  /** 用户点「录好了」或到达时长上限 */
  private async finishRecord(): Promise<void> {
    if (!this.recording) {
      return;
    }
    this.stopTicker();
    this.recording = false;
    const samples: number[] = await this.recorder.stop();
    const doneMs: number = Math.round((samples.length * 1000) / 16000);
    if (doneMs < 600) {
      this.hint = '太短了，再说一句（至少 0.6 秒）';
      this.elapsedMs = 0;
      return;
    }
    if (this.phase === PH_PINK_CH) {
      this.pinkChallenge = samples;
      this.phase = PH_COVER_BLUE;
      this.hint = '把手机交给蓝方，别让他听到题目';
    } else if (this.phase === PH_BLUE_LISTEN || this.phase === PH_BLUE_IMITATE) {
      this.blueImitation = samples;
      this.scoreBlue();
    } else if (this.phase === PH_BLUE_CH) {
      this.blueChallenge = samples;
      this.phase = PH_COVER_PINK;
      this.hint = '把手机交给粉方，别让他听到题目';
    } else if (this.phase === PH_PINK_LISTEN || this.phase === PH_PINK_IMITATE) {
      this.pinkImitation = samples;
      this.scorePink();
    }
    this.elapsedMs = 0;
    this.redraw();
  }

  private async playChallenge(imitate: boolean): Promise<void> {
    const src: number[] = this.blueTurn() ? this.pinkChallenge : this.blueChallenge;
    if (src.length === 0) {
      return;
    }
    if (imitate) {
      this.phase = this.blueTurn() ? PH_BLUE_IMITATE : PH_PINK_IMITATE;
      this.hint = '轮到你模仿，说完点「录好了」';
      const refMs: number = Math.round((src.length * 1000) / 16000);
      const limit: number = Math.min(8000, Math.max(2000, Math.round(refMs * 1.4)));
      this.limitMs = limit;
      this.redraw();
      return;
    }
    this.hint = '播放中…听完可以再听一遍';
    await Recorder.play(src);
    this.listenCount = this.listenCount + 1;
    this.hint = this.listenCount >= 2 ? '听完了就开始模仿' : '再听一遍也行';
  }

  /**
   * 抽曲线 + 打分都放到后台线程（taskpool），每条 PCM 只抽一次，
   * 原来是 tracksOf 抽两次、compareTracks 再抽两次，共四遍 YIN。
   */
  private async scoreInBackground(ref: number[], cand: number[]): Promise<ToneScorePack | undefined> {
    if (this.scoring) {
      return undefined;
    }
    this.scoring = true;
    const token: number = this.scoreToken;
    this.hint = '正在算分…';
    this.redraw();
    try {
      const pack: ToneScorePack = await scorePackAsync(Recorder.toFloat(ref), Recorder.toFloat(cand));
      if (token !== this.scoreToken) {
        return undefined;
      }
      return pack;
    } finally {
      this.scoring = false;
    }
  }

  /** 把后台返回的分数与曲线装回页面：展示轨道与旧 tracksOf 完全一致 */
  private applyPack(pack: ToneScorePack): void {
    const refTrack: ToneTrack = new ToneTrack();
    for (let i = 0; i < pack.refSemis.length; i++) {
      refTrack.semitones.push(pack.refSemis[i]);
    }
    const candTrack: ToneTrack = new ToneTrack();
    for (let i = 0; i < pack.candSemis.length; i++) {
      candTrack.semitones.push(pack.candSemis[i]);
    }
    this.refTrack = refTrack;
    this.candTrack = candTrack;
    this.refRangeText = `题目音域 ${pack.score.refRange.toFixed(1)} 个半音`;
  }

  private async scoreBlue(): Promise<void> {
    const pack: ToneScorePack | undefined =
      await this.scoreInBackground(this.pinkChallenge, this.blueImitation);
    if (pack === undefined) {
      return;
    }
    this.applyPack(pack);
    const s: ToneScore = pack.score;
    this.blueScore = s;
    this.blueTotal = s.overall;
    this.bluePitch = s.pitch;
    this.blueContour = s.contour;
    this.blueRhythm = s.rhythm;
    this.verdictText = verdict(s);
    this.refLabel = '题目（粉方）';
    this.candLabel = '模仿（蓝方）';
    this.phase = PH_BLUE_SCORE;
    this.hint = '蓝方得分出来了，记一下，接着换蓝方出题';
    this.redraw();
  }

  private async scorePink(): Promise<void> {
    const pack: ToneScorePack | undefined =
      await this.scoreInBackground(this.blueChallenge, this.pinkImitation);
    if (pack === undefined) {
      return;
    }
    this.applyPack(pack);
    const s: ToneScore = pack.score;
    this.pinkScore = s;
    this.pinkTotal = s.overall;
    this.pinkPitch = s.pitch;
    this.pinkContour = s.contour;
    this.pinkRhythm = s.rhythm;
    this.verdictText = verdict(s);
    this.refLabel = '题目（蓝方）';
    this.candLabel = '模仿（粉方）';
    this.phase = PH_PINK_SCORE;
    this.hint = '粉方得分出来了，看看谁更像';
    this.redraw();
  }

  private nextFromBlueScore(): void {
    this.phase = PH_COVER_BLUE_CH;
    this.hint = '换蓝方出题：说一句给粉方模仿';
    this.listenCount = 0;
    this.elapsedMs = 0;
    this.limitMs = MAX_CHALLENGE_MS;
    this.refTrack = new ToneTrack();
    this.candTrack = new ToneTrack();
    this.redraw();
  }

  private nextFromPinkScore(): void {
    this.phase = PH_RESULT;
    this.resultVisible = true;
    if (!this.counted) {
      this.counted = true;
      if (Math.abs(this.blueTotal - this.pinkTotal) <= TIE_MARGIN) {
        this.draws += 1;
      } else if (this.blueTotal > this.pinkTotal) {
        this.blueWins += 1;
      } else {
        this.pinkWins += 1;
      }
    }
    this.hint = '这局结束，比一比分数';
    this.redraw();
  }

  private resultText(): string {
    if (Math.abs(this.blueTotal - this.pinkTotal) <= TIE_MARGIN) {
      return `平局 · ${this.blueTotal.toFixed(1)} : ${this.pinkTotal.toFixed(1)}`;
    }
    return this.blueTotal > this.pinkTotal
      ? `蓝方胜 · ${this.blueTotal.toFixed(1)} : ${this.pinkTotal.toFixed(1)}`
      : `粉方胜 · ${this.blueTotal.toFixed(1)} : ${this.pinkTotal.toFixed(1)}`;
  }

  private redraw(): void {
    // 状态刷新可能重建 Canvas：统一放到下一帧画一次，避免同一笔状态改动画两遍
    setTimeout(() => {
      this.render();
    }, 0);
  }

  /** 画半音曲线：灰色题目 + 彩色模仿 */
  private drawTrack(ctx: CanvasRenderingContext2D, track: ToneTrack, color: string,
    pad: number, size: number, mid: number, unit: number, width: number): void {
    const n: number = track.semitones.length;
    if (n < 2) {
      return;
    }
    ctx.strokeStyle = color;
    ctx.lineWidth = width;
    ctx.lineCap = 'round';
    let started: boolean = false;
    ctx.beginPath();
    for (let i = 0; i < n; i++) {
      const v: number = track.semitones[i];
      if (v === SILENT) {
        started = false;
        continue;
      }
      const x: number = pad + (i / (n - 1)) * (size - pad * 2);
      const y: number = Math.max(pad, Math.min(size - pad, mid - v * unit));
      if (!started) {
        ctx.moveTo(x, y);
        started = true;
      } else {
        ctx.lineTo(x, y);
      }
    }
    ctx.stroke();
  }

  private render(): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const size: number = Math.min(ctx.width, ctx.height);
    if (size <= 0) {
      return;
    }
    const pad: number = size * 0.08;
    const mid: number = size / 2;
    const unit: number = size * 0.03;

    ctx.clearRect(0, 0, ctx.width, ctx.height);
    ctx.fillStyle = '#12171F';
    ctx.fillRect(0, 0, size, size);

    // 横向参考线（每 6 个半音一条）
    ctx.strokeStyle = 'rgba(255,255,255,0.06)';
    ctx.lineWidth = 1;
    for (let s = -12; s <= 12; s += 6) {
      const y: number = mid - s * unit;
      if (y < pad || y > size - pad) {
        continue;
      }
      ctx.beginPath();
      ctx.moveTo(pad, y);
      ctx.lineTo(size - pad, y);
      ctx.stroke();
    }

    const candColor: string = this.blueTurn() ? this.blueColor : this.pinkColor;
    this.drawTrack(ctx, this.refTrack, this.refColor, pad, size, mid, unit, 2);
    this.drawTrack(ctx, this.candTrack, candColor, pad, size, mid, unit, 2.5);

    if (this.refTrack.semitones.length === 0) {
      ctx.fillStyle = 'rgba(255,255,255,0.25)';
      ctx.font = `${Math.round(size * 0.05)}px sans-serif`;
      ctx.textAlign = 'center';
      ctx.fillText('录完一句就能看到音高曲线', size / 2, size / 2);
    }
  }

  /** 蓝方得分卡（不用带参 @Builder，避免按值不刷新） */
  @Builder
  blueScoreCard() {
    Column() {
      Row() {
        Text('蓝方')
          .fontSize(13)
          .fontColor(this.blueColor)
        Blank()
        Text(`${this.blueTotal.toFixed(1)} 分`)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
      }
      .width('100%')

      Row() {
        Text(`音高 ${this.bluePitch.toFixed(0)}`)
          .fontSize(11)
          .fontColor('#8A94A6')
        Text(`调型 ${this.blueContour.toFixed(0)}`)
          .fontSize(11)
          .fontColor('#8A94A6')
          .margin({ left: 10 })
        Text(`节奏 ${this.blueRhythm.toFixed(0)}`)
          .fontSize(11)
          .fontColor('#8A94A6')
          .margin({ left: 10 })
      }
      .width('100%')
      .margin({ top: 4 })
    }
    .width('100%')
    .padding(12)
    .borderRadius(12)
    .backgroundColor(this.panelColor)
  }

  @Builder
  pinkScoreCard() {
    Column() {
      Row() {
        Text('粉方')
          .fontSize(13)
          .fontColor(this.pinkColor)
        Blank()
        Text(`${this.pinkTotal.toFixed(1)} 分`)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
      }
      .width('100%')

      Row() {
        Text(`音高 ${this.pinkPitch.toFixed(0)}`)
          .fontSize(11)
          .fontColor('#8A94A6')
        Text(`调型 ${this.pinkContour.toFixed(0)}`)
          .fontSize(11)
          .fontColor('#8A94A6')
          .margin({ left: 10 })
        Text(`节奏 ${this.pinkRhythm.toFixed(0)}`)
          .fontSize(11)
          .fontColor('#8A94A6')
          .margin({ left: 10 })
      }
      .width('100%')
      .margin({ top: 4 })
    }
    .width('100%')
    .padding(12)
    .borderRadius(12)
    .backgroundColor(this.panelColor)
  }

  @Builder
  coverPinkChallenge() {
    Column() {
      Text('粉方出题')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
      Text('随便说一句话，说完让对方照着说一遍')
        .fontSize(13)
        .fontColor('#8A94A6')
        .margin({ top: 10 })
        .textAlign(TextAlign.Center)
      Button('我是粉方，开始出题')
        .fontSize(15)
        .height(46)
        .width('80%')
        .borderRadius(23)
        .backgroundColor(this.pinkColor)
        .margin({ top: 26 })
        .onClick(() => {
          this.sfx.tap();
          this.phase = PH_PINK_CH;
          this.hint = '粉方出题：说一句 5 秒以内的话';
          this.redraw();
        })
    }
    .width('100%')
    .padding(24)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  coverBlueListen() {
    Column() {
      Text('把手机交给蓝方')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
      Text('粉方的题目已经录好，蓝方先别偷听')
        .fontSize(13)
        .fontColor('#8A94A6')
        .margin({ top: 10 })
        .textAlign(TextAlign.Center)
      Button('我是蓝方，开始听题')
        .fontSize(15)
        .height(46)
        .width('80%')
        .borderRadius(23)
        .backgroundColor(this.blueColor)
        .margin({ top: 26 })
        .onClick(() => {
          this.sfx.tap();
          this.phase = PH_BLUE_LISTEN;
          this.listenCount = 0;
          this.hint = '先听一遍题目';
          this.redraw();
        })
    }
    .width('100%')
    .padding(24)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  coverBlueChallenge() {
    Column() {
      Text('换蓝方出题')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
      Text('蓝方说一句 5 秒以内的话，给粉方模仿')
        .fontSize(13)
        .fontColor('#8A94A6')
        .margin({ top: 10 })
        .textAlign(TextAlign.Center)
      Button('我是蓝方，开始出题')
        .fontSize(15)
        .height(46)
        .width('80%')
        .borderRadius(23)
        .backgroundColor(this.blueColor)
        .margin({ top: 26 })
        .onClick(() => {
          this.sfx.tap();
          this.phase = PH_BLUE_CH;
          this.hint = '蓝方出题：说一句 5 秒以内的话';
          this.redraw();
        })
    }
    .width('100%')
    .padding(24)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  coverPinkListen() {
    Column() {
      Text('把手机交给粉方')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
      Text('蓝方的题目已经录好，粉方先别偷听')
        .fontSize(13)
        .fontColor('#8A94A6')
        .margin({ top: 10 })
        .textAlign(TextAlign.Center)
      Button('我是粉方，开始听题')
        .fontSize(15)
        .height(46)
        .width('80%')
        .borderRadius(23)
        .backgroundColor(this.pinkColor)
        .margin({ top: 26 })
        .onClick(() => {
          this.sfx.tap();
          this.phase = PH_PINK_LISTEN;
          this.listenCount = 0;
          this.hint = '先听一遍题目';
          this.redraw();
        })
    }
    .width('100%')
    .padding(24)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  controls() {
    Column() {
      if (this.phase === PH_COVER_PINK_CH) {
        this.coverPinkChallenge()
      } else if (this.phase === PH_PINK_CH || this.phase === PH_BLUE_CH) {
        Text(`出题中 · ${(this.elapsedMs / 1000).toFixed(1)} / 5.0 秒`)
          .fontSize(13)
          .fontColor(this.recording ? this.accent : '#8A94A6')
        Button(this.recording ? '录好了' : '开始录制')
          .fontSize(16)
          .height(46)
          .width('100%')
          .margin({ top: 10 })
          .backgroundColor(this.recording ? this.accent : (this.phase === PH_PINK_CH ? this.pinkColor : this.blueColor))
          .onClick(() => {
            this.sfx.tap();
            if (this.recording) {
              this.finishRecord();
            } else {
              this.beginRecord(MAX_CHALLENGE_MS);
            }
          })
      } else if (this.phase === PH_COVER_BLUE) {
        this.coverBlueListen()
      } else if (this.phase === PH_BLUE_LISTEN || this.phase === PH_PINK_LISTEN) {
        Row() {
          Button('听一遍')
            .fontSize(15)
            .height(44)
            .layoutWeight(1)
            .backgroundColor(this.panelColor)
            .onClick(() => {
              this.sfx.tap();
              this.playChallenge(false);
            })
          Button('开始模仿')
            .fontSize(15)
            .height(44)
            .layoutWeight(1)
            .margin({ left: 12 })
            .backgroundColor(this.phase === PH_BLUE_LISTEN ? this.blueColor : this.pinkColor)
            .onClick(() => {
              this.sfx.tap();
              this.playChallenge(true);
            })
        }
        .width('100%')
        .margin({ top: 8 })
      } else if (this.phase === PH_BLUE_IMITATE || this.phase === PH_PINK_IMITATE) {
        Text(`模仿中 · ${(this.elapsedMs / 1000).toFixed(1)} / ${(this.limitMs / 1000).toFixed(1)} 秒`)
          .fontSize(13)
          .fontColor(this.recording ? this.accent : '#8A94A6')
        Button(this.recording ? '录好了' : '开始模仿')
          .fontSize(16)
          .height(46)
          .width('100%')
          .margin({ top: 10 })
          .backgroundColor(this.recording ? this.accent : (this.phase === PH_BLUE_IMITATE ? this.blueColor : this.pinkColor))
          .onClick(() => {
            this.sfx.tap();
            if (this.recording) {
              this.finishRecord();
            } else {
              this.beginRecord(this.limitMs);
            }
          })
      } else if (this.phase === PH_BLUE_SCORE) {
        this.blueScoreCard()
        Text(this.verdictText)
          .fontSize(13)
          .fontColor(this.hintColor)
          .margin({ top: 10 })
        Button('换蓝方出题')
          .fontSize(16)
          .height(46)
          .width('100%')
          .backgroundColor(this.blueColor)
          .margin({ top: 12 })
          .onClick(() => {
            this.sfx.tap();
            this.nextFromBlueScore();
          })
      } else if (this.phase === PH_COVER_BLUE_CH) {
        this.coverBlueChallenge()
      } else if (this.phase === PH_COVER_PINK) {
        this.coverPinkListen()
      } else if (this.phase === PH_PINK_SCORE) {
        this.pinkScoreCard()
        Text(this.verdictText)
          .fontSize(13)
          .fontColor(this.hintColor)
          .margin({ top: 10 })
        Button('看结果')
          .fontSize(16)
          .height(46)
          .width('100%')
          .backgroundColor(this.pinkColor)
          .margin({ top: 12 })
          .onClick(() => {
            this.sfx.tap();
            this.nextFromPinkScore();
          })
      } else if (this.phase === PH_RESULT) {
        Text(this.resultText())
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.hintColor)
          .margin({ bottom: 8 })
        this.blueScoreCard()
        Column() {
          this.pinkScoreCard()
        }
        .margin({ top: 8 })
        Button('再来一局')
          .fontSize(16)
          .height(46)
          .width('100%')
          .backgroundColor(this.accent)
          .margin({ top: 12 })
          .onClick(() => {
            this.sfx.tap();
            this.restart();
          })
      }
    }
    .width('100%')
  }

  @Builder
  rulesCard() {
    Column() {
      Text('玩法')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor('#8A94A6')
      Text('粉方先出一题（5 秒以内），蓝方听两遍后照着说，系统按音高曲线打分。\n然后换蓝方出题、粉方模仿。\n最后比总分，差 2 分以内算平局。\n分数 = 音高 60% + 调型 25% + 节奏 15%，只看调子像不像，不认人。')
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
  resultBar() {
    Row() {
      Text(this.resultText())
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
        .maxLines(1)
      Blank()
      Button('再来一局')
        .fontSize(13)
        .height(30)
        .backgroundColor(this.accent)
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

  build() {
    Column() {
      Row() {
        Text('‹ 大厅')
          .fontSize(15)
          .fontColor('#9AA5B5')
          .onClick(() => {
            this.sfx.tap();
            router.back();
          })
        Blank()
        Text('学说话')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
        Blank()
        Text('重开')
          .fontSize(15)
          .fontColor(this.accent)
          .onClick(() => {
            this.sfx.tap();
            this.restart();
          })
      }
      .width('100%')
      .height(52)
      .padding({ left: 18, right: 18 })

      Row() {
        Row() {
          Image($r('app.media.meeple_blue'))
            .width(14)
            .height(14)
          Text(`${this.blueTotal.toFixed(0)}`)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.blueTurn() ? '#FFFFFF' : '#8A94A6')
            .margin({ left: 6 })
        }
        Text('·')
          .fontSize(15)
          .fontColor('#3C4553')
          .margin({ left: 8, right: 8 })
        Row() {
          Image($r('app.media.meeple_pink'))
            .width(14)
            .height(14)
          Text(`${this.pinkTotal.toFixed(0)}`)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(!this.blueTurn() ? '#FFFFFF' : '#8A94A6')
            .margin({ left: 6 })
        }
        Blank()
        Text(this.refRangeText)
          .fontSize(11)
          .fontColor('#7C8797')
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 2, bottom: 8 })

      Column() {
        Canvas(this.ctx)
          .width(240)
          .height(240)
          .borderRadius(10)
          .onReady(() => {
            this.render();
          })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .margin({ top: 8 })

      Text(this.hint)
        .fontSize(13)
        .fontColor(this.phase === PH_RESULT ? this.hintColor : '#8A94A6')
        .margin({ top: 10, bottom: 6 })
        .textAlign(TextAlign.Center)

      Column() {
        this.controls()
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 2 })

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
