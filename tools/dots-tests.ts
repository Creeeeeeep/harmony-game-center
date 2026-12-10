/** 点与方格规则用例：node 24 直接跑（类型剥离），不依赖 ArkUI。 */
import { DotsAndBoxes, Move, NONE, BLUE, PINK, DRAW, EDGE_H, EDGE_V } from './DotsAndBoxes.ts';
import { DotsMap, rectMap, generateMap, MAX_MAP_SIZE } from './DotsMap.ts';

let passed = 0;
let failed = 0;

function ok(cond: boolean, name: string): void {
  if (cond) {
    passed += 1;
    console.log(`  ok   ${name}`);
  } else {
    failed += 1;
    console.log(`  FAIL ${name}`);
  }
}

function eq(actual: number, expected: number, name: string): void {
  ok(actual === expected, `${name}（期望 ${expected}，实际 ${actual}）`);
}

// case 1 初始状态
{
  const g = new DotsAndBoxes(3);
  eq(g.dots, 3, 'c1 点数');
  eq(g.boxes, 2, 'c1 方格边长');
  eq(g.totalBoxes, 4, 'c1 方格总数');
  eq(g.h.length, 6, 'c1 横线槽位');
  eq(g.v.length, 6, 'c1 竖线槽位');
  eq(g.current, BLUE, 'c1 蓝先');
  eq(g.winner, NONE, 'c1 未结束');
  eq(g.moveCount, 0, 'c1 步数');
  eq(g.blueScore + g.pinkScore, 0, 'c1 无人得分');
}

// case 2 画一条边不圈住方格 → 换人
{
  const g = new DotsAndBoxes(3);
  ok(g.drawH(0, 0), 'c2 画上边成功');
  ok(g.isHDrawn(0, 0), 'c2 边上已有归属');
  eq(g.h[g.hIndex(0, 0)], BLUE, 'c2 边归蓝');
  eq(g.current, PINK, 'c2 换粉方');
  eq(g.moveCount, 1, 'c2 步数 +1');
  ok(!g.drawH(0, 0), 'c2 同一条边不能重复画');
  eq(g.moveCount, 1, 'c2 重复画不入账');
}

// case 3 画一条边圈住方格 → 保留回合
{
  const g = new DotsAndBoxes(3);
  g.drawH(0, 0);   // 蓝 上
  g.drawV(0, 0);   // 粉 左
  g.drawV(0, 1);   // 蓝 右
  eq(g.current, PINK, 'c3 轮到粉方补最后一刀');
  ok(g.drawH(1, 0), 'c3 粉画下边');
  eq(g.owner(0, 0), PINK, 'c3 方格归粉');
  eq(g.pinkScore, 1, 'c3 粉得 1 分');
  eq(g.current, PINK, 'c3 圈住后仍是粉方的回合');
  ok(g.lastMove() !== undefined, 'c3 有最后一手');
  eq((g.lastMove() as Move).claimed.length, 1, 'c3 本手圈住 1 格');
}

// case 4 一条边同时圈住两格
{
  const g = new DotsAndBoxes(3);
  // 上方格 A(0,0)：上、左、右
  g.drawH(0, 0);
  g.drawV(0, 0);
  g.drawV(0, 1);
  // 下方格 B(1,0)：下、左、右
  g.drawH(2, 0);
  g.drawV(1, 0);
  g.drawV(1, 1);
  const before = g.blueScore + g.pinkScore;
  eq(before, 0, 'c4 中间那刀之前没人得分');
  ok(g.drawH(1, 0), 'c4 画中间横线');
  const last = g.lastMove() as Move;
  eq(last.claimed.length, 2, 'c4 一手圈两格');
  eq(g.blueScore + g.pinkScore, 2, 'c4 总分 2');
}

// case 5 连击：一直圈就一直有回合
{
  const g = new DotsAndBoxes(3);
  g.drawH(0, 0);
  g.drawV(0, 0);
  g.drawV(0, 1);
  const p = g.current;
  g.drawH(1, 0);
  eq(g.current, p, 'c5 得分后仍是同一方');
  eq(g.moveCount, 4, 'c5 步数继续累加');
}

// case 6 越界与非法参数
{
  const g = new DotsAndBoxes(3);
  ok(!g.drawH(3, 0), 'c6 横线行越界');
  ok(!g.drawH(0, 2), 'c6 横线列越界');
  ok(!g.drawV(0, 3), 'c6 竖线列越界');
  ok(!g.drawV(2, 0), 'c6 竖线行越界');
  eq(g.moveCount, 0, 'c6 非法调用不入账');
}

// case 7 悔棋完整还原
{
  const g = new DotsAndBoxes(3);
  g.drawH(0, 0);
  g.drawV(0, 0);
  g.drawV(0, 1);
  g.drawH(1, 0);              // 粉圈住一格并保留回合
  eq(g.pinkScore, 1, 'c7 得分 1');
  const undone = g.undo();
  ok(undone !== undefined, 'c7 能悔棋');
  eq(g.pinkScore, 0, 'c7 分数回退');
  eq(g.current, PINK, 'c7 行动方回退到被撤销那手');
  ok(!g.isHDrawn(1, 0), 'c7 边回退');
  eq(g.moveCount, 3, 'c7 步数回退');
  // 全部撤销
  g.undo();
  g.undo();
  g.undo();
  eq(g.moveCount, 0, 'c7 撤空');
  ok(g.undo() === undefined, 'c7 空历史不能再撤');
  eq(g.current, BLUE, 'c7 撤空后回到蓝先');
}

// case 8 最小盘面：2×2 点阵 = 1 格
{
  const g = new DotsAndBoxes(2);
  eq(g.totalBoxes, 1, 'c8 一格');
  g.drawH(0, 0);
  g.drawV(0, 0);
  g.drawV(0, 1);
  eq(g.current, PINK, 'c8 三条边后轮到粉（前面两手各换一次）');
  ok(g.drawH(1, 0), 'c8 粉补最后一刀');
  eq(g.winner, PINK, 'c8 粉胜');
  ok(g.isOver, 'c8 结束');
  ok(!g.drawH(1, 0), 'c8 结束后不能再画');
  ok(!g.drawV(0, 0), 'c8 结束后竖线也不行');
}

// case 9 填满整盘：格子总数与边数守恒
{
  const g = new DotsAndBoxes(3);
  const hAll = g.h.length;
  const vAll = g.v.length;
  let moves = 0;
  for (let r = 0; r < g.dots; r++) {
    for (let c = 0; c < g.boxes; c++) {
      if (g.drawH(r, c)) {
        moves += 1;
      }
    }
  }
  for (let r = 0; r < g.boxes; r++) {
    for (let c = 0; c < g.dots; c++) {
      if (g.drawV(r, c)) {
        moves += 1;
      }
    }
  }
  eq(moves, hAll + vAll, 'c9 所有边都画上');
  eq(g.blueScore + g.pinkScore, g.totalBoxes, 'c9 所有格都有归属');
  ok(g.isOver, 'c9 终局');
  ok(g.winner === BLUE || g.winner === PINK || g.winner === DRAW, 'c9 胜负合法');
}

// case 10 随机对局不变量（固定种子，跑多少次结果都一样）
{
  let bad = 0;
  const seeded = (seed: number): (() => number) => {
    let s = seed >>> 0;
    return (): number => {
      s = (s * 1664525 + 1013904223) >>> 0;
      return s / 4294967296;
    };
  };
  for (let game = 0; game < 100; game++) {
    const g = new DotsAndBoxes(3 + (game % 3));
    const rnd = seeded(game * 7919 + 17);
    let tries = 0;
    while (!g.isOver) {
      const kind = rnd() < 0.5 ? EDGE_H : EDGE_V;
      const r = Math.floor(rnd() * g.dots);
      const c = Math.floor(rnd() * g.dots);
      const drew = kind === EDGE_H ? g.drawH(r, c) : g.drawV(r, c);
      tries += 1;
      if (!drew) {
        // 随机点到了越界/已画的边，换一条继续；连续 5000 次都画不上才判异常
        if (tries > 5000) {
          break;
        }
        continue;
      }
      // 有归属的格子必须四条边都在
      for (let i = 0; i < g.owners.length; i++) {
        if (g.owners[i] !== 0) {
          const br = Math.floor(i / g.boxes);
          const bc = i % g.boxes;
          if (g.sidesDrawn(br, bc) !== 4) {
            bad += 1;
          }
        }
      }
      // 分数与归属一致
      if (g.blueScore + g.pinkScore > g.totalBoxes) {
        bad += 1;
      }
      if (g.moveCount > g.h.length + g.v.length) {
        bad += 1;
      }
    }
    if (!g.isOver) {
      bad += 1;
    }
  }
  eq(bad, 0, 'c10 100 局随机对局不变量无异常');
}

// case 11 蓝粉轮换顺序
{
  const g = new DotsAndBoxes(3);
  g.drawH(0, 0);
  eq(g.current, PINK, 'c11 第一手后轮到粉');
  g.drawH(0, 1);
  eq(g.current, BLUE, 'c11 第二手后轮到蓝');
  g.drawV(0, 0);
  eq(g.current, PINK, 'c11 第三手后轮到粉');
}

// case 12 不规则地图：L 形 3 格（空洞里的边不存在）
{
  // 3×3 点阵（2×2 格），只留左上、右上、左下三格
  const mask: boolean[] = [true, true, true, false];
  const g = new DotsAndBoxes(3, mask);
  eq(g.totalBoxes, 3, 'c12 地盘只有 3 格');
  ok(g.isCell(0, 0) && g.isCell(0, 1) && g.isCell(1, 0), 'c12 三格在地盘里');
  ok(!g.isCell(1, 1), 'c12 右下是空洞');

  ok(g.hasH(0, 0) && g.hasH(0, 1), 'c12 上沿两条边存在');
  ok(g.hasH(1, 0), 'c12 左下格的底边存在');
  ok(g.hasH(1, 1), 'c12 右上格的底边存在');
  ok(!g.hasH(2, 1), 'c12 空洞下方没有边');
  ok(g.hasV(0, 2), 'c12 右上格的右边存在');
  ok(!g.hasV(1, 2), 'c12 空洞右边没有边');

  ok(!g.drawH(2, 1), 'c12 不存在的横线画不上');
  ok(!g.drawV(1, 2), 'c12 不存在的竖线画不上');

  // 把地盘所有边画完，三格都要有归属且终局
  const hEdges: number[][] = [[0, 0], [0, 1], [1, 0], [1, 1], [2, 0]];
  const vEdges: number[][] = [[0, 0], [0, 1], [0, 2], [1, 0], [1, 1]];
  for (let i = 0; i < hEdges.length; i++) {
    ok(g.drawH(hEdges[i][0], hEdges[i][1]), `c12 画横线 ${hEdges[i][0]},${hEdges[i][1]}`);
  }
  for (let i = 0; i < vEdges.length; i++) {
    ok(g.drawV(vEdges[i][0], vEdges[i][1]), `c12 画竖线 ${vEdges[i][0]},${vEdges[i][1]}`);
  }
  eq(g.blueScore + g.pinkScore, 3, 'c12 三格都归属');
  ok(g.isOver, 'c12 终局');
  eq(g.owner(1, 1), 0, 'c12 空洞永远没有归属');
}

// case 13 随机地图形状：连成一片、贴着包围盒四边、不超过 8×8
{
  let bad = 0;
  let minBoxes = 999;
  let maxBoxes = 0;
  for (let seed = 1; seed <= 60; seed++) {
    const map = generateMap(seed, MAX_MAP_SIZE);
    if (map.rows > MAX_MAP_SIZE || map.cols > MAX_MAP_SIZE) {
      bad += 1;
    }
    if (map.cells.length !== map.rows * map.cols) {
      bad += 1;
    }
    if (map.mask.length !== (map.dots - 1) * (map.dots - 1)) {
      bad += 1;
    }
    if (map.boxCount < 5) {
      bad += 1;
    }
    minBoxes = Math.min(minBoxes, map.boxCount);
    maxBoxes = Math.max(maxBoxes, map.boxCount);

    // 四边都要有格子（说明已经归一化到左上角、没有多余空白）
    let top = false;
    let bottom = false;
    let left = false;
    let right = false;
    for (let r = 0; r < map.rows; r++) {
      for (let c = 0; c < map.cols; c++) {
        if (!map.cells[r * map.cols + c]) {
          continue;
        }
        if (r === 0) {
          top = true;
        }
        if (r === map.rows - 1) {
          bottom = true;
        }
        if (c === 0) {
          left = true;
        }
        if (c === map.cols - 1) {
          right = true;
        }
      }
    }
    if (!top || !bottom || !left || !right) {
      bad += 1;
    }

    // 四连通
    const seen: boolean[] = new Array<boolean>(map.cells.length).fill(false);
    const queue: number[] = [0];
    let reached = 0;
    for (let i = 0; i < map.cells.length; i++) {
      if (map.cells[i]) {
        queue.length = 0;
        queue.push(i);
        break;
      }
    }
    while (queue.length > 0) {
      const idx = queue.pop() as number;
      if (seen[idx]) {
        continue;
      }
      seen[idx] = true;
      reached += 1;
      const r = Math.floor(idx / map.cols);
      const c = idx % map.cols;
      if (r > 0 && map.cells[idx - map.cols]) {
        queue.push(idx - map.cols);
      }
      if (r < map.rows - 1 && map.cells[idx + map.cols]) {
        queue.push(idx + map.cols);
      }
      if (c > 0 && map.cells[idx - 1]) {
        queue.push(idx - 1);
      }
      if (c < map.cols - 1 && map.cells[idx + 1]) {
        queue.push(idx + 1);
      }
    }
    if (reached !== map.boxCount) {
      bad += 1;
    }
  }
  eq(bad, 0, 'c13 60 张随机地图形状合法');
  ok(minBoxes >= 5, `c13 最少格子数 ${minBoxes} >= 5`);
  ok(maxBoxes <= 64, `c13 最多格子数 ${maxBoxes} <= 64`);
}

// case 14 同一个 seed 生成的地图完全一样
{
  const a = generateMap(424242, MAX_MAP_SIZE);
  const b = generateMap(424242, MAX_MAP_SIZE);
  let same = a.rows === b.rows && a.cols === b.cols && a.cells.length === b.cells.length;
  for (let i = 0; i < a.cells.length && same; i++) {
    if (a.cells[i] !== b.cells[i]) {
      same = false;
    }
  }
  ok(same, 'c14 同 seed 同地图');
}

// case 15 每张随机地图都能画完：边数守恒、格子全部归属
{
  let bad = 0;
  for (let seed = 1; seed <= 25; seed++) {
    const map = generateMap(seed, MAX_MAP_SIZE);
    const g = new DotsAndBoxes(map.dots, map.mask);
    if (g.totalBoxes !== map.boxCount) {
      bad += 1;
    }
    // 每格的四条边都必须存在
    for (let r = 0; r < map.rows; r++) {
      for (let c = 0; c < map.cols; c++) {
        if (!map.cells[r * map.cols + c]) {
          continue;
        }
        if (!g.hasH(r, c) || !g.hasH(r + 1, c) || !g.hasV(r, c) || !g.hasV(r, c + 1)) {
          bad += 1;
        }
      }
    }
    // 把所有存在的边都画上
    for (let r = 0; r <= map.rows; r++) {
      for (let c = 0; c < map.cols; c++) {
        if (g.hasH(r, c) && !g.isHDrawn(r, c)) {
          g.drawH(r, c);
        }
      }
    }
    for (let r = 0; r < map.rows; r++) {
      for (let c = 0; c <= map.cols; c++) {
        if (g.hasV(r, c) && !g.isVDrawn(r, c)) {
          g.drawV(r, c);
        }
      }
    }
    if (!g.isOver) {
      bad += 1;
    }
    if (g.blueScore + g.pinkScore !== g.totalBoxes) {
      bad += 1;
    }
  }
  eq(bad, 0, 'c15 25 张随机地图都能下完');
}

console.log(`\n${passed} passed, ${failed} failed`);
if (failed > 0) {
  process.exit(1);
}
