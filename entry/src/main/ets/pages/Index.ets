import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { Sfx, getSfx } from '../common/Sfx';

/**
 * 游戏中心大厅：五子棋 + 黑白棋 + 点与方格，双人同屏，战绩在本次运行内累计。
 * 注意：战绩数字必须直接写在 build 里，不能经 @Builder 按值传参，
 * 否则数字不会随状态刷新（踩过两次）。
 */
@Entry
@Component
struct Index {
  @StorageLink('gomokuBlackWins') blackWins: number = 0;
  @StorageLink('gomokuWhiteWins') whiteWins: number = 0;
  @StorageLink('gomokuDraws') draws: number = 0;

  @StorageLink('othelloBlackWins') oBlackWins: number = 0;
  @StorageLink('othelloWhiteWins') oWhiteWins: number = 0;
  @StorageLink('othelloDraws') oDraws: number = 0;

  @StorageLink('dotsBlueWins') dBlueWins: number = 0;
  @StorageLink('dotsPinkWins') dPinkWins: number = 0;
  @StorageLink('dotsDraws') dDraws: number = 0;

  @StorageLink('planesBlueWins') pBlueWins: number = 0;
  @StorageLink('planesPinkWins') pPinkWins: number = 0;
  @StorageLink('planesDraws') pDraws: number = 0;

  @StorageLink('toneBlueWins') tBlueWins: number = 0;
  @StorageLink('tonePinkWins') tPinkWins: number = 0;
  @StorageLink('toneDraws') tDraws: number = 0;
  @StorageLink('poisonBlueWins') pnBlueWins: number = 0;
  @StorageLink('poisonPinkWins') pnPinkWins: number = 0;
  @StorageLink('poisonDraws') pnDraws: number = 0;

  private sfx: Sfx = getSfx();

  aboutToAppear(): void {
    this.sfx.init(getContext(this) as common.UIAbilityContext);
    AppStorage.setOrCreate<number>('gomokuBlackWins', this.blackWins);
    AppStorage.setOrCreate<number>('gomokuWhiteWins', this.whiteWins);
    AppStorage.setOrCreate<number>('gomokuDraws', this.draws);
    AppStorage.setOrCreate<number>('othelloBlackWins', this.oBlackWins);
    AppStorage.setOrCreate<number>('othelloWhiteWins', this.oWhiteWins);
    AppStorage.setOrCreate<number>('othelloDraws', this.oDraws);
    AppStorage.setOrCreate<number>('dotsBlueWins', this.dBlueWins);
    AppStorage.setOrCreate<number>('dotsPinkWins', this.dPinkWins);
    AppStorage.setOrCreate<number>('dotsDraws', this.dDraws);
    AppStorage.setOrCreate<number>('planesBlueWins', this.pBlueWins);
    AppStorage.setOrCreate<number>('planesPinkWins', this.pPinkWins);
    AppStorage.setOrCreate<number>('planesDraws', this.pDraws);
    AppStorage.setOrCreate<number>('toneBlueWins', this.tBlueWins);
    AppStorage.setOrCreate<number>('tonePinkWins', this.tPinkWins);
    AppStorage.setOrCreate<number>('toneDraws', this.tDraws);
    AppStorage.setOrCreate<number>('poisonBlueWins', this.pnBlueWins);
    AppStorage.setOrCreate<number>('poisonPinkWins', this.pnPinkWins);
    AppStorage.setOrCreate<number>('poisonDraws', this.pnDraws);
  }

  aboutToDisappear(): void {
    this.sfx.release();
  }

  /** 大厅里的游戏入口卡片（参数都是常量，可以用 @Builder） */
  @Builder
  gameCard(icon: ResourceStr, iconBg: string, title: string, subtitle: string, url: string) {
    Row() {
      Stack() {
        Image(icon)
          .width(28)
          .height(28)
          .objectFit(ImageFit.Contain)
          .draggable(false)
      }
      .width(46)
      .height(46)
      .borderRadius(23)
      .backgroundColor(iconBg)
      .opacity(0.92)

      Column() {
        Text(title)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
        Text(subtitle)
          .fontSize(12)
          .fontColor('#8A94A6')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 6 })
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 14 })
      .layoutWeight(1)

      Button('开始')
        .fontSize(14)
        .height(36)
        .backgroundColor('#E8453C')
        .onClick(() => {
          this.sfx.tap();
          router.pushUrl({ url: url });
        })
    }
    .width('100%')
    .padding(12)
    .borderRadius(18)
    .backgroundColor('#171C24')
  }

  build() {
    Column() {
      Text('游戏中心')
        .fontSize(30)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
      Text('单机 · 双人同屏')
        .fontSize(13)
        .fontColor('#7C8797')
        .margin({ top: 6 })
        .alignSelf(ItemAlign.Start)

      Scroll() {
        Column() {
          Column() {
            this.gameCard($r('app.media.ic_gomoku'), '#A9762F', '五子棋', '15×15 · 五连即胜', 'pages/GomokuPage')
          }
          .margin({ top: 16 })

          Column() {
            this.gameCard($r('app.media.ic_othello'), '#2F6B4F', '黑白棋', '8×8 · 多子为胜', 'pages/OthelloPage')
          }
          .margin({ top: 9 })

          Column() {
            this.gameCard($r('app.media.ic_dots'), '#3D7EFF', '点与方格', '点阵 · 圈格得分', 'pages/DotsPage')
          }
          .margin({ top: 9 })

          Column() {
            this.gameCard($r('app.media.ic_planes'), '#7A5CFF', '飞机棋', '10×10 · 打机头', 'pages/PlanesPage')
          }
          .margin({ top: 9 })

          Column() {
            this.gameCard($r('app.media.ic_tone'), '#FF8A3D', '学说话', '录音 · 模仿打分', 'pages/TonePage')
          }
          .margin({ top: 9 })

          Column() {
            this.gameCard($r('app.media.ic_poison'), '#8E5BFF', '毒糖试炼', '吃糖翻倍 · 踩毒出局', 'pages/PoisonPage')
          }
          .margin({ top: 9 })

          // 战绩（数字必须内联在 build 里，@Builder 按值传参不会刷新）
          Column() {
            Text('战绩')
              .fontSize(13)
              .fontColor('#7C8797')
              .alignSelf(ItemAlign.Start)

            Row() {
              Text('五子棋')
                .fontSize(12)
                .fontColor('#8A94A6')
                .width(64)
              Row() {
                Text(`${this.blackWins}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                Text(' 黑胜')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .width(80)
              Row() {
                Text(`${this.whiteWins}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                Text(' 白胜')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .width(80)
              Row() {
                Text(`${this.draws}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#7C8797')
                Text(' 和棋')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .layoutWeight(1)
            }
            .width('100%')
            .margin({ top: 10 })

            Row() {
              Text('黑白棋')
                .fontSize(12)
                .fontColor('#8A94A6')
                .width(64)
              Row() {
                Text(`${this.oBlackWins}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                Text(' 黑胜')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .width(80)
              Row() {
                Text(`${this.oWhiteWins}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                Text(' 白胜')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .width(80)
              Row() {
                Text(`${this.oDraws}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#7C8797')
                Text(' 和棋')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .layoutWeight(1)
            }
            .width('100%')
            .margin({ top: 5 })

            Row() {
              Text('点与方格')
                .fontSize(12)
                .fontColor('#8A94A6')
                .width(64)
              Row() {
                Text(`${this.dBlueWins}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                Text(' 蓝胜')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .width(80)
              Row() {
                Text(`${this.dPinkWins}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                Text(' 粉胜')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .width(80)
              Row() {
                Text(`${this.dDraws}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#7C8797')
                Text(' 和棋')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .layoutWeight(1)
            }
            .width('100%')
            .margin({ top: 5 })

            Row() {
              Text('飞机棋')
                .fontSize(12)
                .fontColor('#8A94A6')
                .width(64)
              Row() {
                Text(`${this.pBlueWins}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                Text(' 蓝胜')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .width(80)
              Row() {
                Text(`${this.pPinkWins}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                Text(' 粉胜')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .width(80)
              Row() {
                Text(`${this.pDraws}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#7C8797')
                Text(' 和棋')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .layoutWeight(1)
            }
            .width('100%')
            .margin({ top: 5 })

            Row() {
              Text('学说话')
                .fontSize(12)
                .fontColor('#8A94A6')
                .width(64)
              Row() {
                Text(`${this.tBlueWins}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                Text(' 蓝胜')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .width(80)
              Row() {
                Text(`${this.tPinkWins}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                Text(' 粉胜')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .width(80)
              Row() {
                Text(`${this.tDraws}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#7C8797')
                Text(' 平局')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .layoutWeight(1)
            }
            .width('100%')
            .margin({ top: 5 })

            Row() {
              Text('毒糖试炼')
                .fontSize(12)
                .fontColor('#8A94A6')
                .width(64)
              Row() {
                Text(`${this.pnBlueWins}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                Text(' 蓝胜')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .width(80)
              Row() {
                Text(`${this.pnPinkWins}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                Text(' 粉胜')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .width(80)
              Row() {
                Text(`${this.pnDraws}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#7C8797')
                Text(' 平局')
                  .fontSize(10)
                  .fontColor('#7C8797')
              }
              .layoutWeight(1)
            }
            .width('100%')
            .margin({ top: 5 })
          }
          .width('100%')
          .padding(14)
          .borderRadius(20)
          .backgroundColor('#171C24')
          .margin({ top: 12 })

          Text('更多游戏 · 敬请期待')
            .fontSize(12)
            .fontColor('#4E5866')
            .margin({ top: 18, bottom: 12 })
        }
        .width('100%')
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .align(Alignment.Top)

      Text('战绩仅保存在本次运行期间')
        .fontSize(11)
        .fontColor('#4E5866')
        .margin({ top: 6, bottom: 12 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 28 })
    .backgroundColor('#0E1116')
    .alignItems(HorizontalAlign.Start)
  }
}
