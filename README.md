# HarmonyOS 双人游戏中心

一台设备，两人同屏。用 ArkTS 和 ArkUI 的 Stage 模型实现五子棋、黑白棋、点与方格、飞机棋、学说话和毒糖试炼。

| 大厅 | 学说话 · 评分 | 点与方格 · 随机地图 |
| --- | --- | --- |
| ![游戏大厅](docs/screenshots/device-lobby-6.jpeg) | ![语音模仿打分](docs/screenshots/device-tone-score2.jpeg) | ![不规则点阵](docs/screenshots/device-dots-random.jpeg) |

真机截图来自 BLK-AL80，HarmonyOS 6.1.0.145。

## 先跑游戏逻辑

从仓库根目录运行，推荐 Node.js 24。无需 HarmonyOS SDK 或第三方依赖。

```bash
node tools/run-logic-tests.mjs
```

六套规则测试共 389 个断言。另有 13 组语音评分对照，检查减少音高提取次数前后的结果是否一致。界面绘制、录音权限和真机交互需要单独验证。

- [语音打分](entry/src/main/ets/game/ToneMatch.ets) 用 DTW 对齐两段速度不同的音高曲线。
- [随机地图](entry/src/main/ets/game/DotsMap.ets) 生成连通的不规则区域，固定种子可以复现棋盘。
- [五子棋页面](entry/src/main/ets/pages/GomokuPage.ets) 将棋盘底图与落子绘制分层。

[构建与安装](#构建方式) · [测试覆盖](#规则逻辑已单独验证) · [界面适配](#屏幕适配与系统栏)

<details>
<summary>查看其余真机截图</summary>

| 五子棋 · 终局 | 黑白棋 · 终局 |
| --- | --- |
| ![五子棋](docs/screenshots/device-gomoku-win.jpeg) | ![黑白棋](docs/screenshots/device-othello-end.jpeg) |

| 点与方格 · 开局 | 点与方格 · 圈格 | 点与方格 · 终局 |
| --- | --- | --- |
| ![点阵开局](docs/screenshots/device-dots-start.jpeg) | ![圈格](docs/screenshots/device-dots-play.jpeg) | ![点阵终局](docs/screenshots/device-dots-end.jpeg) |

| 随机地图 · 画线 | 飞机棋 · 摆机 |
| --- | --- |
| ![随机地图画线](docs/screenshots/device-dots-random-play.jpeg) | ![飞机棋摆机](docs/screenshots/device-planes-placed.jpeg) |

| 五子棋 · 玩法说明 | 黑白棋 · 玩法说明 |
| --- | --- |
| ![五子棋规则](docs/screenshots/device-gomoku-rules.jpeg) | ![黑白棋规则](docs/screenshots/device-othello-rules.jpeg) |

| 飞机棋 · 终局 | 学说话 · 出题 |
| --- | --- |
| ![飞机棋终局](docs/screenshots/device-planes-end.jpeg) | ![学说话出题](docs/screenshots/device-tone-cover.jpeg) |

| 毒糖试炼 · 选毒交接 | 毒糖试炼 · 本局结算 |
| --- | --- |
| ![选毒遮罩](docs/screenshots/device-poison-cover.jpeg) | ![本局结算](docs/screenshots/device-poison-round.jpeg) |

| 毒糖试炼 · 糖果与米宝 |
| --- |
| ![糖果与米宝](docs/screenshots/device-poison-candy.jpeg) |

</details>

## 已实现

**大厅**

- 六张游戏卡（五子棋 / 黑白棋 / 点与方格 / 飞机棋 / 学说话 / 毒糖试炼），点「开始」进对局页。
- 战绩分六行（黑胜 / 白胜 / 和棋；点与方格、飞机棋、毒糖试炼是蓝胜 / 粉胜 / 和棋；学说话是蓝胜 / 粉胜 / 平局），用 `AppStorage` + `@StorageLink` 与对局页实时打通；只活在本次运行内；数字必须内联在 `build()` 里，走 `@Builder` 传值不会刷新。
- 卡片区放在 `Scroll` 里，屏幕矮时也能滑。

**五子棋**（15×15）

- Canvas 绘制：木色底、星位、黑白棋子带高光、最后一手红点。
- 点击交叉点落子（命中半径 0.55 格，防误触）。
- 五连判胜（横 / 竖 / 两条斜线），命中后红圈标出成五的棋子并锁盘；满盘判和。
- 悔棋（终局禁用）、重开、交换先手。

**黑白棋**（8×8）

- 初始四子（白 (3,3)(4,4)、黑 (3,4)(4,3)），黑先。
- 合法手用亮圈提示；落子后八方向夹住的子一次翻转。
- 一方无子可下自动轮空并提示；双方都无子可下时按子数判胜/和。
- 悔棋按快照完整还原（子、行动方、终局状态、轮空标记）。
- 翻子有动画：被夹住的棋子横向压扁（`scaleX` 由 1→0→1）、前半个动画显示旧颜色、后半个翻成新颜色，整段 220 ms。

**点与方格**（Dots and Boxes）

- 点阵可选 3×3 / 4×4 / 5×5，切尺寸即重开；还有「随机」模式：点阵不再是一个矩形，而是 3~5 块矩形拼出来的不规则区域（最大 8×8），点「换一张」立刻换一张新图。
- 随机地图由 `game/DotsMap.ets` 生成：块与块必须相互压住保证连通、取最大连通块、归一化到左上角、填满包围盒（退化成整块矩形）的图会被丢掉重来；可玩区域铺一层极淡底色，缺角处不画线、不画点、也占不了格。
- 蓝方先手；轮流在相邻两点之间画横线或竖线，点的位置与边的距离用点到线段距离判定（阈值 0.42 格），不能画斜线，已画的边点不动。
- 补上某格最后一条边即占领该格：格子填成己方色调（蓝 `#3D7EFF` / 粉 `#FF5C9E` 的 20% 透明度）并写上「蓝」「粉」；这一笔不换手，可以连着得分。
- 全部方格圈完按格数判胜/和；画线与圈格都有 160 ms 的生长/渐显动画；音效复用 `place` / `flip` / `win`。
- 悔棋按快照完整还原（边、占领格、行动方、终局状态）。

**飞机棋 / 空中霸王**（10×10）

- 双方各藏 3 架十字形飞机（机头 + 机身 + 两翼 + 机尾，可朝上下左右），不重叠但可贴着放；摆机时点格子即放、可旋转 / 撤销 / 随机摆。
- 摆完一方弹遮罩「把手机交给对方」，避免看见对方的机位。
- 轮流开火：打空画灰叉 `X`，打中机身画橙圈 `o`（只算击伤，永远打不沉），打中机头画红底白叉 `Y` 并**直接击落整架**（露出它的四个机身格）。
- 击落对方 3 架即胜；终局条显示「用 N 发」。对轰阶段只画痕迹，绝不画对方飞机。
- 命中 / 落空 / 击落分别播 `fire` / `fire` / `win` 音效，命中后棋盘闪一次白框提醒换手。

**学说话**（录音比模仿）

- 两个人互相出题：粉方先说一句（5 秒以内），交给蓝方听两遍后照着说，系统按两条音高曲线的相似度打分；再换蓝方出题、粉方模仿。
- 分数 = 音高 60% + 调型 25% + 节奏 15%：音高走 DTW 对齐平均代价（每差 1 个半音扣 12 分），调型把曲线压成 12 段后比相关系数，节奏按两段时长比（±15% 内不扣分）。
- 归一化会减掉各自的中位半音，所以男生学女生、女生学男生都不吃亏；只看「调子像不像」，不认人、不存声纹。
- 质量门：任一侧几乎全是清音（没录上）记 0 分；模仿侧一半以上是清音封顶 45 分，避免瞎念拿高分。
- 终局比总分，差 2 分以内算平局；战绩计入大厅第五行。
- 音频链路：`common/Recorder.ets` 用 `audio.createAudioCapturer` 采 16 kHz / 单声道 / S16LE，回放用临时 `AudioRenderer`；分析全在 `game/ToneMatch.ets`（YIN 基频 + 中值滤波 + DTW），不依赖任何 SDK 语音能力（系统没给声纹/音高 API）。
- 需要 `ohos.permission.MICROPHONE`：`module.json5` 里声明了 `usedScene`，进页面时用 `abilityAccessCtrl.requestPermissionsFromUser` 申请。
**毒糖试炼**（9 颗糖 · 三局总分）

- 开局每人 1 分、9 颗糖一局；每局双方**各秘密选 1 颗毒糖**（可以撞在同一颗上，撞了对两人都安全），选的时候弹遮罩「把手机交给对方」防偷看，先手先选、后手再选。
- 轮流决定「吃糖」或「收手」：吃到安全糖分数翻倍（1→2→4…），然后**换对方吃**；对方已经收手就继续自己吃。
- 吃自己选的毒糖没事；踩到对方的毒糖立刻出局——本局 0 分，对方拿走自己当前分并赢下本局。
- 双方都收手或糖被吃光时比本局分数；每局结束亮出双方毒糖位置。
- 三局分数相加，总分高者赢整场；总分相同进加赛（先手 = 第三局败者，加赛只判加赛、不改变三局总分）；每局由上一局**败者先手**，平局重开时先手不变。
- 内核在 `game/PoisonCandy.ets`（`eatAt` 可指定吃哪颗，供用例精确构造盘面），页面把「选毒 / 吃糖 / 收手 / 结算 / 加赛」画成 3×3 糖格 + 上下家比分。
**音效（六个游戏共用）**

- `common/Sfx.ets` 用 `media.createSoundPool` 播 `resources/rawfile` 里的七个 wav：落子 `place.wav`（0.09 s 木质短音）、翻子 `flip.wav`（卡牌落下）、获胜 `win.wav`（0.55 s 三音上行）、吃糖 `candy.wav`（筹码落下）、开火 `fire.wav`（激光）、点击 `click.wav`（0.09 s 按钮声）、出错 `fail.wav`。落子与胜利音由 `tools/make_sfx.py` 合成，生成时已夹紧到 ±1 并做指数包络，不会削波；Kenney 素材统一做了峰值归一化（点击 0.55、其余 0.70~0.75），按钮音不会过响。
- 落子 / 胜利音为仓库自产；其余五个来自 Kenney（CC0）素材库，统一用 ffmpeg 转成 44.1 kHz / 单声道 / 16-bit PCM 并去掉首尾静音：见「素材来源与授权」一节。
- 初始化失败（比如设备没有音频输出）只打一行 `console.warn` 静默降级，不影响下棋；`createSoundPool(6, …)` 最多同时 6 个流。
- 各游戏用到的音效：五子棋 / 黑白棋 `place`+`flip`+`win`；飞机棋 `fire`+`win`；毒糖试炼 `candy`+`fail`+`win`；学说话 `click`+`win`。
- 所有页面（含大厅）的按钮都调 `sfx.tap()`（即 `click`）；开局、重启、悔棋、收手、旋转、随机、下一局等一律有按键音。

**素材来源与授权**

- 图标与部分音效来自 [Kenney](https://kenney.nl) 的 7 个 CC0（公有领域）素材包：`interface-sounds`、`impact-sounds`、`casino-audio`、`music-jingles`、`digital-audio`、`boardgame-pack`、`board-game-icons`，可商用、无需署名，这里仍保留出处。
- 项目里真正用到的图片只有 9 个：六张大厅图标（`ic_gomoku` / `ic_othello` / `ic_dots` / `ic_planes` / `ic_tone` / `ic_poison`，取自 `board-game-icons` 的 `Double (128px)`）、`meeple_blue.png` / `meeple_pink.png`（`boardgame-pack` 的 `pieceBlue_single04.png` 按亮度归一化重新着色）、`candy.png`（Pillow 自绘的糖纸糖）。
- 音频统一转成 44.1 kHz / 单声道 / 16-bit PCM，并去掉首尾静音：
  `ffmpeg -y -i in.ogg -ac 1 -ar 44100 -sample_fmt s16 -af "silenceremove=start_periods=1:start_threshold=-50dB:start_silence=0.02" out.wav`
- 七个音效**全部可以自由分发**：`place.wav` / `win.wav` 由仓库自带的 `tools/make_sfx.py` 现场合成（纯 Python 正弦 + 噪声包络，44.1 kHz / 16-bit 单声道，随机噪声起音所以每次重跑细节略有不同）；`flip` / `candy` / `fire` / `click` / `fail` 来自 Kenney 素材包（CC0）并经上述流程处理。
- 仓库里不再包含任何第三方授权受限的音效素材；`tools/make_sfx.py` 也能重新生成 `flip.wav`，需要时可以整组替换。
- 想再下载更多 Kenney 包（开发者备注）：从 [Kenney 素材页](https://kenney.nl/assets) 拿 `data-download-id`（= hex("assets/<slug>")），用 `https://kenney.nl/download-link/<hexid>` 请求下载地址，并带上 `referer` 头（`https://kenney.nl/assets/<slug>`，不带会被 403）；返回的是带 expires 的签名 zip 地址。


**玩法说明**

- 五个对局页在下方都有一张「玩法」卡片（飞机棋那张带 `X` / `o` / `Y` 图例），写清规则与终局判定；空间不够时卡片区域可滚动（`Scroll` + `layoutWeight(1)`），棋盘尺寸不受影响。

**终局提示条（四个棋盘游戏共用样式）**

- 贴在棋盘底部一条，`rgba(10,13,18,0.55)` + `backdropBlur(20)`，不再用居中不透明卡片挡棋局。
- 「再来一局」重开，「收起」直接隐藏，收起后整盘棋完全可见；终局后手数显示改成「共 N 笔 / 共 N 手」。

## 目录

```
gomoku-center/
├── AppScope/                          应用级配置与图标
├── entry/src/main/
│   ├── module.json5                   模块与 Ability 声明
│   ├── ets/
│   │   ├── entryability/EntryAbility.ets
│   │   ├── common/Sfx.ets              ★ SoundPool 音效播放（静默降级）
│   │   ├── common/Recorder.ets         ★ 麦克风录音 / 回放（16 kHz S16LE）
│   │   ├── game/
│   │   │   ├── Gomoku.ets             ★ 五子棋纯规则内核，不依赖 ArkUI
│   │   │   ├── Othello.ets            ★ 黑白棋纯规则内核，不依赖 ArkUI
│   │   │   ├── DotsAndBoxes.ets       ★ 点与方格纯规则内核，支持非矩形地盘
│   │   │   ├── DotsMap.ets            ★ 随机地图生成器（几块矩形拼起来，最大 8×8）
│   │   │   ├── Airplanes.ets          ★ 飞机棋纯规则内核（十字机、机头/机身/落空三态）
│   │   │   ├── ToneMatch.ets           ★ 学说话内核（YIN 基频 + DTW + 打分）
│   │   │   ├── PoisonCandy.ets         ★ 毒糖试炼内核（三局总分 / 选毒 / 吃糖 / 加赛）
│   │   │   └── (以上内核都不 import ArkUI，可复制成 .ts 跑用例)
│   │   └── pages/
│   │       ├── Index.ets              大厅
│   │       ├── GomokuPage.ets         五子棋 + Canvas 渲染
│   │       ├── OthelloPage.ets        黑白棋 + Canvas 渲染 + 翻子动画
│   │       ├── DotsPage.ets           点与方格 + Canvas 渲染 + 画线动画
│   │       ├── PlanesPage.ets         飞机棋 + Canvas 渲染 + 交接遮罩
│   │       ├── TonePage.ets           学说话 + 曲线绘制 + 十阶段流程
│   │       └── PoisonPage.ets         毒糖试炼 + 3×3 糖格 + 选毒交接遮罩
│   └── resources/
│       └── rawfile/place.wav · flip.wav · win.wav · candy.wav · fire.wav · click.wav · fail.wav
├── tools/
│   ├── logic-tests.ts                 五子棋用例（27 断言）
│   ├── othello-tests.ts               黑白棋用例（43 断言）
│   ├── dots-tests.ts                  点与方格用例（87 断言，含不规则地图与随机生成器）
│   ├── planes-tests.ts                飞机棋用例（75 断言，含四种朝向与随机摆机）
│   ├── tone-tests.ts                  学说话用例（35 断言：基频、DTW、质量门）
│   ├── poison-tests.ts                毒糖试炼用例（122 断言：三局总分、加赛、重合毒糖）
│   ├── run-logic-tests.mjs            跨平台规则与评分对照测试
│   ├── run-logic-tests.ps1            复制 .ets → .ts 后跑六套用例
│   ├── autoplay-plan.ts               生成一局贪心对局，输出落子序列
│   ├── autoplay-next.ts               自适应对局：给定已落子序列返回下一手
│   ├── make_sfx.py                    早期纯 wave 合的音效草稿（现已换成 Kenney 素材，留作参考）
│   └── make_icons.py                  生成 app_icon / startIcon
├── docs/
│   ├── screenshots/                   17 张真机截图（README 引用）
│   └── OPTIMIZATION.md                性能优化 TODO（带 文件:行）
├── LICENSE                            Apache-2.0
├── .gitignore / .gitattributes
└── build-profile.json5 / hvigorfile.ts / oh-package.json5
```

## 构建方式

### 环境要求

- **DevEco Studio 26.0.0.865 及以上**（自带 HarmonyOS SDK、hvigor 6.26.9、ohpm、hdc）。
- 工程按 **API 12 / 5.0.0(12)** 兼容编译，`modelVersion 5.0.0`；更高的 SDK 版本也能按该目标出包，可装在 HarmonyOS 5.x 及以上设备。
- 命令行构建要设置 `DEVECO_SDK_HOME`，并把 DevEco 自带的 node 加进 `PATH`。

### 命令行构建

```powershell
# 把 <DevEco> 换成本机 DevEco Studio 安装目录
$env:DEVECO_SDK_HOME = "<DevEco>/sdk"
$env:PATH = "<DevEco>/tools/node;" + $env:PATH
& "<DevEco>/tools/hvigor/bin/hvigorw.bat" --mode module -p module=entry@default -p product=default assembleHap --no-daemon
```

产物在 `entry/build/default/outputs/default/` 下。

> 公开仓库里**不放签名配置**：原来的 `app.signingConfigs` 含本机证书路径与加密口令，已从 `build-profile.json5` 移除并备份在仓库外。没配签名时 hvigor 会跳过签名、只出 `entry-default-unsigned.hap`，构建任务本身仍然是 `BUILD SUCCESSFUL`，属正常现象。

### 装到真机

```powershell
& "<DevEco>/sdk/default/openharmony/toolchains/hdc.exe" install -r <已签名 hap 路径>
& "<DevEco>/sdk/default/openharmony/toolchains/hdc.exe" shell aa start -a EntryAbility -b com.example.gomokucenter
```

也可以在 DevEco Studio 里 `File → Open` 选本目录，接上手机直接 Run（IDE 会走自动签名）。

### 签名怎么补

1. DevEco Studio → `File → Project Structure → Signing Configs`，勾选自动生成签名并登录华为账号，生成 `.p12` / `.cer` / `.p7b`。
2. 确认 `build-profile.json5` 里出现 `app.signingConfigs`，**并在 `app.products[0]` 显式写 `"signingConfig": "default"`**。
3. 签名材料默认落在用户目录的 `.ohos/config`，**不要提交**：`.gitignore` 已拦截 `*.p12` / `*.cer` / `*.p7b` / `*.csr` / `*.key`。

> **关键坑**：只生成 `signingConfigs` 不够，必须在 `app.products[0]` 里显式绑定 `signingConfig`。少了这一行，hvigor 会静默跳过签名、只出 `-unsigned.hap`，装不上设备（日志里只有一句 `WARN: No signingConfig found for product default`）。

`storePassword` / `keyPassword` 是 DevEco 用本机密钥加密过的串（不是明文），但配合证书泄露后仍可能被滥用，所以公开仓库里不放这个文件。

## 规则逻辑已单独验证

上述 Node.js 脚本把纯逻辑内核复制到独立临时目录，转换导入路径后运行测试，并在退出前清理目录。任何一组失败都会返回非零退出码。

Windows 上也可以使用现有 PowerShell 入口。请确保 PATH 中的 Node.js 可直接执行 TypeScript，推荐 Node.js 24。

```powershell
powershell -ExecutionPolicy Bypass -File tools\run-logic-tests.ps1
```

当前结果：**五子棋 27 + 黑白棋 43 + 点与方格 87 + 飞机棋 75 + 学说话 35 + 毒糖试炼 122，共 389 个断言全部通过**。

- 五子棋：横/竖/两条斜线成五、四连不算胜、六连仍判胜、终局后禁止落子与悔棋、越界与重复落子、悔棋回合归还、满盘判和、白先手。
- 黑白棋：初始四子与四个合法点、单步/多子/斜向翻转、越界与非法落子、悔棋完整还原、单方轮空、双方无手终局判分，以及 200 局随机对局的棋盘不变量。
- 学说话：110/165/220/330/440 Hz 单帧基频误差 <3%、静音帧返回 0、半音换算、整段提取与去静音、中值滤波、相关系数、DTW 容忍时长拉伸、自己比自己 ≥95、整体升 7 个半音仍 ≥80、倒放调型更低、时长减半节奏扣分、纯噪声 <45、音域跨度、判定分级。
- 点与方格：画线与换手、重复画同一条边无效、补最后一刀后保留回合、一次圈两格、悔棋完整还原（含占领与行动方）、越界、2×2 点阵单格终局、填满后格子总数守恒，以及 100 局随机对局的不变量与轮换顺序；不规则地图部分覆盖 L 形地盘的边存在性、缺角处画不了线、空洞永不归属、随机图 ≤8×8 且四连通、同 seed 同图、任意随机图都能画完。

## 屏幕适配与系统栏

- 手机屏幕上下原来各有一条白框：那是状态栏和导航栏（系统栏）的默认浅色底。
- `EntryAbility.applyImmersive()` 在 `loadContent` 成功后把窗口底色和两条系统栏都染成页面底色 `#0E1116`，图标转白：

  ```ts
  const mainWindow: window.Window = windowStage.getMainWindowSync();
  mainWindow.setWindowBackgroundColor('#0E1116');
  mainWindow.setWindowSystemBarProperties({
    statusBarColor: '#0E1116', statusBarContentColor: '#FFFFFF',
    navigationBarColor: '#0E1116', navigationBarContentColor: '#FFFFFF'
  });
  ```

- 只改颜色、**不改布局区域**：页面内容仍然落在安全区内，不会压到摄像头挖孔和底部手势条。
- 页面里所有尺寸都用 `vp` 与百分比，棋盘用 `aspectRatio(1)` 自适应宽度，所以换到别的分辨率只需要确认一下大厅能不能一屏放下。
- 启动页底色在 `entry/src/main/resources/base/element/color.json` 的 `start_window_background`（同样是 `#0E1116`），改主题色时记得一起改，否则启动瞬间会闪白。

## 界面踩过四个坑（改 UI 时注意）

1. **`@Builder` 按值传参不会刷新**。之前比分数字放在 `@Builder statItem(label, value, color)` 里，对局中永远显示初始值（0:0）；加第三个游戏时大厅战绩又踩了一次（`statCol(value, …)` 传进去的数字一直停在 0）。现在所有会变的数字都直接写在 `build()` 里；`@Builder` 只留给参数是常量的结构（如游戏卡）。
2. **`Stack` 里放 `.height('100%')` 的子节点会把父容器撑开**。终局提示条最初写成 `Column().height('100%').justifyContent(FlexAlign.End)`，结果终局时整块棋盘被挤到屏幕下半部分。改成 `Stack({ alignContent: Alignment.Bottom })` + 子节点只写 `.width('100%')`（高度由内容决定）即可，同时保留 `.hitTestBehavior(HitTestMode.Transparent)` 让棋盘仍能响应点击。
3. **`Blank()` 会和 `layoutWeight(1)` 的 `Scroll` 抢空间**。玩法卡片原来前面有个 `Blank()`，两者同时占剩余高度，结果卡片底部被裁掉半行。把 `Blank()` 去掉，只让 `Scroll` 拿 `layoutWeight(1)`。
4. **脚本化点按棋盘的坐标公式**。格子中心是 `pad + (index + 0.5) * cell`，不是 `pad + index * cell`——少了 `0.5` 会整体偏半格，点在两个格子中间就落到隔壁非法点，表现成「点了没反应」。用于真机自动化（`hdc shell uinput -T -c x y`）时尤其容易踩。

## 你可能会想改的地方

- **战绩不落盘**：现在只活在本次运行内（重启清零）。要持久化就接 `@kit.ArkData` 的 `preferences`。
- **没有 AI**：目前都是纯双人。五子棋加 α-β 剪枝的启发式搜索，15×15 上 3~4 层就够像个对手；黑白棋可以用"位置权重 + 一层搜索"起步；点与方格可以按"3 边格数量最少"的贪心/极小极大起步。
- **音效**：七个 wav 在 `resources/rawfile/`，整体替换同名文件即可换音色（注意用 16-bit PCM 单声道）；**震动**还没做，要 `ohos.permission.VIBRATE`。
- **动画时长**：`OthelloPage.ets` 的 `FLIP_MS`（现在 220 ms），`DotsPage.ets` 的 `DRAW_MS`（现在 160 ms），嫌快都可以调大。
- **棋盘尺寸**：`Gomoku.ets` 构造函数接受 size，改成 19 就是 19 路盘；`Othello.ets` 固定 8 路（黑白棋标准）；点与方格的固定尺寸在 `DotsPage.ets` 里 `ForEach([3, 4, 5])` 改一行即可增减。
- **随机地图**：`game/DotsMap.ets` 顶部的 `MAX_MAP_SIZE`（现在 8）控制上限，`generateMap` 里的块数 `3 + rnd.int(3)`、边长 `2 + rnd.int(...)`、最少格数（`comp.length < 8`）控制形状风格；想每次都固定同一张图就把 `DotsPage.ets` 里 `startRandom()` 的 seed 写死。
- **配色**：蓝 `#3D7EFF` / 粉 `#FF5C9E`、五子棋木色 `#E7C48C`、黑白棋棋盘 `#2F6B4F`，都写在对应页面顶部的成员变量里。

## 已知限制

- `router` 是 API 12 时代的页面跳转方式，新版本推荐 `Navigation` + `NavDestination`；这里为兼容各版本先用了 router（构建时有 deprecated 警告，不影响出包）。
- 棋盘用 Canvas 自绘，没做无障碍描述（`accessibilityText`），后续可补。
- 工程按 **API 12（5.0.0(12)）** 兼容编译、`modelVersion 5.0.0`；SDK 26 的编译器可以正常按 API 12 目标出包，能装在 HarmonyOS 5.x 及以上设备。
- 点与方格一次点击只能画一条边；手机上点按精度按 `step*0.42` 半径判定，5×5 或随机大地图时边更短，手指较粗可能点到相邻边。
- 若需要迁移到新建的 Empty Ability 工程，请一并迁移 `entry/src/main/ets/` 下的 `pages`、`game`、`common` 和所需的 `resources`。按 [页面清单](entry/src/main/resources/base/profile/main_pages.json) 注册大厅与六个游戏页面，对照 [模块配置](entry/src/main/module.json5) 合并麦克风权限及用途说明，再验证录音和资源加载。

## 开源许可

- 代码与工程文件：**Apache License 2.0**，Copyright (c) 2026 Creeeeeeep，全文见 [LICENSE](LICENSE)。
- 第三方素材：Kenney 素材为 CC0（公有领域）；`place.wav` / `win.wav` 由仓库自带的 `tools/make_sfx.py` 合成，可自由分发。早期草稿曾用过爱给网音效，现已全部替换；如从历史版本取回旧文件，请自行核对授权。
- README 里的截图为真机 BLK-AL80（HarmonyOS 6.1.0.145）拍摄。
