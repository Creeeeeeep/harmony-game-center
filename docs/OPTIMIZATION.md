# 性能优化待办

代码层的可核验优化候选。**已完成的**（Sfx 单例与页面释放、重复 `redraw` 合并、DTW 二维数组改滚动两行）见 git 历史里的优化提交；下面三条是**尚未动手**的，按「位置 / 现象 / 建议 / 风险 / 怎么验」记录，供后续单独改、单独测。

改动前的基线：本机 DevEco Studio 26.0.0.865 + hvigor 6.26.9，`assembleHap` 通过；规则用例 389 断言全过。

---

## 1. 黑白棋翻子动画每帧全盘重绘并重算合法手

- **位置**：`entry/src/main/ets/pages/OthelloPage.ets:163-169`（16 ms `setInterval` 逐帧改 `flipProgress` 触发整页刷新）、`entry/src/main/ets/pages/OthelloPage.ets:246`（`render()` 内每帧调用 `game.legalMovesFor()`）
- **现象**：一次翻子 220 ms 约 14 帧，每帧都会重画 8×8 棋盘，且每帧都重算 64 格的合法手（每格 × `flipsFor` 八个方向）。翻子期间同一份合法手结果不变，属于纯重复计算。
- **建议**：翻子开始时算一次合法手并缓存到成员变量，动画帧只读缓存；或把合法手提示层拆成独立 Canvas/自定义组件，动画期间不重绘该层。
- **风险**：中。合法手是落子校验的依据，缓存失效的时机（落子后、悔棋后、换手后）必须覆盖全，否则会出现「能点但判非法」。
- **怎么验**：黑白棋规则用例全过（43 断言）+ 真机连续翻子 20 次不丢帧、不误判；`setInterval` 期间打点统计 `legalMovesFor` 调用次数应从约 14 次降到 1 次。

## 2. 学说话一次打分把 YIN 提取跑四遍

- **位置**：`entry/src/main/ets/pages/TonePage.ets:240-245`（`scoreBlue`：先 `tracksOf`，再 `extractTrack` 两次）、`entry/src/main/ets/pages/TonePage.ets:259-264`（`scorePink` 同样）；`entry/src/main/ets/pages/TonePage.ets:230-238`（`tracksOf` 内部已 `extractTrack` 两路）；`entry/src/main/ets/game/ToneMatch.ets:48-145`（`analyzeFrame` 的 YIN 内层循环）
- **现象**：5 秒录音按 16 kHz / hop 160 约 500 帧，每帧 YIN 约 104 个 tau × 512 点，单次 `extractTrack` 约 2600 万次乘加；一次打分做 4 次（缓存可见的 2 次 + `compareTracks` 前的 2 次），全在 UI 线程同步执行，打分瞬间会卡顿。
- **建议**：`tracksOf` 返回归一化后的两条轨道，`scoreBlue`/`scorePink` 直接复用、不再二次提取（`compareTracks` 内部会重复 `trimSilence` + `normalizeTrack`，对已归一化轨道是幂等的，可安全传入）；进一步可把整段提取挪到 `taskpool`/Worker，UI 线程只收结果。
- **风险**：中。必须保证分数逐位一致（复用轨道与重新提取的输入若有差异，分数会变）；`compareTracks` 的质量门依赖 `voicedRatio`，归一化前后该字段不变，但要实测确认。
- **怎么验**：用固定输入序列跑改动前后的 `compareTracks`，逐位比对 `pitch/contour/rhythm/overall`；再跑学说话用例（35 断言）。

## 3. 五子棋整盘重绘 + 每子阴影

- **位置**：`entry/src/main/ets/pages/GomokuPage.ets:157-168`（`render()` 全盘 225 格逐格绘制）、`entry/src/main/ets/pages/GomokuPage.ets:198` 起（`drawStone` 给每颗子设 `shadowBlur = 4`）
- **现象**：每落一手重画 15×15 网格、星位、全部棋子（含每颗子的阴影模糊）；阴影模糊在大画布上是较贵的绘制操作，且棋子层与网格层内容不随每手变化的部分被整盘重复绘制。
- **建议**：把静态层（木色底、网格、星位）缓存到 offscreen canvas 或 `@State` 之外的位图，落子时只重绘棋子层；阴影改为预渲染的径向渐变或去掉（棋子本身已有高光）。
- **风险**：中。Canvas 分层后坐标系、清屏时机、`onSizeChange` 重建缓存都要对齐，否则会出现残影或错位。
- **怎么验**：五子棋用例（27 断言）+ 真机连续落子到终局，截图与改动前一致；用 `hitest`/帧率工具对比落子帧耗时。

---

## 附：已完成的优化（对照用）

| 项 | 做法 | 位置 |
| --- | --- | --- |
| Sfx 单例 + 释放 | 七个页面共用一个 `Sfx`，`aboutToDisappear` 里释放 SoundPool | `common/Sfx.ets`、七个页面 |
| 重复 `redraw` 合并 | 定时器 + `setTimeout(0)` 双触发改为只画一次 | 五处页面 |
| DTW 滚动数组 | `dtwMeanCost` 的 n×m 矩阵改为滚动两行，结果逐位一致 | `game/ToneMatch.ets` |
| DTW 滚动两行 | `n×m` 二维数组改为两行滚动，结果逐位一致 | `game/ToneMatch.ets` `dtwMeanCost` |
