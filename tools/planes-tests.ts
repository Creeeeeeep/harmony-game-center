/** 飞机棋规则用例：node 24 直接跑（类型剥离），不依赖 ArkUI。 */
import {
  PlaneBoard, Plane, planeCells, nextDir, dirName,
  DIR_UP, DIR_RIGHT, DIR_DOWN, DIR_LEFT,
  SHOT_NONE, SHOT_MISS, SHOT_BODY, SHOT_NOSE, SHOT_DOWN_BODY,
  PLANE_COUNT, PLANE_CELLS, GRID_SIZE
} from './Airplanes.ts';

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

function same(actual: number[], expected: number[], name: string): void {
  let same2: boolean = actual.length === expected.length;
  for (let i = 0; i < actual.length && same2; i++) {
    if (actual[i] !== expected[i]) {
      same2 = false;
    }
  }
  ok(same2, `${name}（期望 [${expected}]，实际 [${actual}]）`);
}

// case 1 四种朝向的 5 个格子
{
  const id = (r: number, c: number): number => r * 10 + c;
  same(planeCells(5, 5, DIR_UP), [id(4, 5), id(5, 5), id(5, 4), id(5, 6), id(6, 5)], 'c1 机头朝上');
  same(planeCells(5, 5, DIR_RIGHT), [id(5, 6), id(5, 5), id(4, 5), id(6, 5), id(5, 4)], 'c1 机头朝右');
  same(planeCells(5, 5, DIR_DOWN), [id(6, 5), id(5, 5), id(5, 4), id(5, 6), id(4, 5)], 'c1 机头朝下');
  same(planeCells(5, 5, DIR_LEFT), [id(5, 4), id(5, 5), id(4, 5), id(6, 5), id(5, 6)], 'c1 机头朝左');
  eq(planeCells(5, 5, DIR_UP).length, PLANE_CELLS, 'c1 一架 5 格');
}

// case 2 越界摆不下
{
  eq(planeCells(0, 5, DIR_UP).length, 0, 'c2 贴顶边朝上越界');
  eq(planeCells(5, 0, DIR_LEFT).length, 0, 'c2 贴左边朝左越界');
  eq(planeCells(9, 5, DIR_DOWN).length, 0, 'c2 贴底边朝下越界');
  eq(planeCells(5, 9, DIR_RIGHT).length, 0, 'c2 贴右边朝右越界');
  ok(planeCells(1, 1, DIR_UP).length === 5, 'c2 往里一格就摆得下');
}

// case 3 摆放 / 重叠 / 撤销
{
  const b = new PlaneBoard(10);
  eq(b.planeCount, 0, 'c3 初始没有飞机');
  ok(!b.ready, 'c3 还没准备好');
  ok(b.place(2, 2, DIR_UP), 'c3 第一架摆下');
  eq(b.planeCount, 1, 'c3 一架飞机');
  ok(!b.canPlace(2, 2, DIR_UP), 'c3 同一位置不能再摆');
  // 机身 (2,2) 的机翼在 (2,1)(2,3)，机头 (1,2)，机尾 (3,2)
  ok(!b.canPlace(2, 1, DIR_UP), 'c3 压住机翼也不行');
  ok(b.canPlace(5, 5, DIR_DOWN), 'c3 远处可以摆');
  ok(b.place(5, 5, DIR_DOWN), 'c3 第二架摆下');
  ok(b.canPlace(8, 8, DIR_UP), 'c3 第三架位置可用');
  ok(b.place(8, 8, DIR_UP), 'c3 第三架摆下');
  ok(b.ready, 'c3 三架齐了');
  ok(!b.place(5, 8, DIR_UP), 'c3 满了不能再摆');
  eq(b.downCount, 0, 'c3 都还没被击落');
  eq(b.remaining, PLANE_COUNT, 'c3 剩余三架');

  ok(b.removeLast(), 'c3 撤销最后一架');
  eq(b.planeCount, 2, 'c3 只剩两架');
  ok(!b.ready, 'c3 又不完整了');
  ok(b.canPlace(8, 8, DIR_UP), 'c3 撤销后原地可再用');
}

// case 4 打空 / 打机身 / 打机头
{
  const b = new PlaneBoard(10);
  ok(b.place(2, 2, DIR_UP), 'c4 摆一架');
  const plane: Plane = b.planes[0];

  eq(b.shoot(9 * 10 + 9), SHOT_MISS, 'c4 打空地是落空');
  eq(b.shots[9 * 10 + 9], SHOT_MISS, 'c4 落空记 X');
  eq(b.shoot(2 * 10 + 2), SHOT_BODY, 'c4 打机身是击伤');
  eq(b.shots[2 * 10 + 2], SHOT_BODY, 'c4 击伤记 o');
  eq(b.downCount, 0, 'c4 打机身不击落');
  ok(!b.allDown, 'c4 没全灭');

  eq(b.shoot(plane.nose), SHOT_NOSE, 'c4 打机头直接击落');
  ok(b.planes[0].down, 'c4 飞机被击落');
  eq(b.downCount, 1, 'c4 击落一架');
  eq(b.shots[plane.nose], SHOT_NOSE, 'c4 机头记 Y');
  // 击落后机身格都变得可见（之前已打伤的仍然是「击伤」，其余翻成「击落机身」）
  let visible: number = 0;
  for (let i = 1; i < plane.cells.length; i++) {
    if (b.shots[plane.cells[i]] === SHOT_DOWN_BODY || b.shots[plane.cells[i]] === SHOT_BODY) {
      visible += 1;
    }
  }
  eq(visible, 4, 'c4 击落后 4 个机身格可见');
}

// case 5 重复打同一格无效
{
  const b = new PlaneBoard(10);
  ok(b.place(4, 4, DIR_RIGHT), 'c5 摆一架');
  eq(b.shoot(0), SHOT_MISS, 'c5 第一次落空');
  eq(b.shoot(0), SHOT_NONE, 'c5 同一格再打无效');
  const plane: Plane = b.planes[0];
  eq(b.shoot(plane.nose), SHOT_NOSE, 'c5 打机头击落');
  eq(b.shoot(plane.nose), SHOT_NONE, 'c5 打已击落的机头无效');
  eq(b.shoot(plane.cells[1]), SHOT_NONE, 'c5 打已露出的机身无效');
}

// case 6 只打机身四格也不会击落
{
  const b = new PlaneBoard(10);
  ok(b.place(5, 5, DIR_UP), 'c6 摆一架');
  const plane: Plane = b.planes[0];
  eq(b.shoot(plane.cells[1]), SHOT_BODY, 'c6 机身 1');
  eq(b.shoot(plane.cells[2]), SHOT_BODY, 'c6 机翼 1');
  eq(b.shoot(plane.cells[3]), SHOT_BODY, 'c6 机翼 2');
  eq(b.shoot(plane.cells[4]), SHOT_BODY, 'c6 机尾');
  eq(b.downCount, 0, 'c6 四格都打中仍未击落');
  eq(b.shoot(plane.nose), SHOT_NOSE, 'c6 最后补机头才击落');
  eq(b.downCount, 1, 'c6 击落一架');
}

// case 7 三架全被点掉机头即全灭
{
  const b = new PlaneBoard(10);
  ok(b.place(2, 2, DIR_UP), 'c7 第一架');
  ok(b.place(2, 7, DIR_DOWN), 'c7 第二架');
  ok(b.place(7, 5, DIR_LEFT), 'c7 第三架');
  ok(b.ready, 'c7 三架就位');
  for (let i = 0; i < b.planes.length; i++) {
    eq(b.shoot(b.planes[i].nose), SHOT_NOSE, `c7 击落第 ${i + 1} 架`);
  }
  eq(b.downCount, PLANE_COUNT, 'c7 三架全灭');
  eq(b.remaining, 0, 'c7 剩余 0');
  ok(b.allDown, 'c7 胜利条件成立');
}

// case 8 随机摆机：3 架、15 格、不重叠、不越界、同 seed 同结果
{
  let bad = 0;
  for (let seed = 1; seed <= 200; seed++) {
    const b = new PlaneBoard(10);
    b.randomFill(seed);
    if (b.planeCount !== PLANE_COUNT) {
      bad += 1;
      continue;
    }
    const occupied: number[] = [];
    for (let i = 0; i < b.planes.length; i++) {
      const cells: number[] = b.planes[i].cells;
      if (cells.length !== PLANE_CELLS) {
        bad += 1;
      }
      for (let k = 0; k < cells.length; k++) {
        if (cells[k] < 0 || cells[k] >= 100) {
          bad += 1;
        }
        occupied.push(cells[k]);
      }
    }
    const unique: number[] = [];
    for (let i = 0; i < occupied.length; i++) {
      if (unique.indexOf(occupied[i]) < 0) {
        unique.push(occupied[i]);
      }
    }
    if (unique.length !== PLANE_COUNT * PLANE_CELLS) {
      bad += 1;
    }
  }
  eq(bad, 0, 'c8 200 张随机摆法都合法');

  const a = new PlaneBoard(10);
  a.randomFill(2024);
  const c = new PlaneBoard(10);
  c.randomFill(2024);
  let identical: boolean = a.planeCount === c.planeCount;
  for (let i = 0; i < a.planes.length && identical; i++) {
    if (a.planes[i].nose !== c.planes[i].nose || a.planes[i].dir !== c.planes[i].dir) {
      identical = false;
    }
  }
  ok(identical, 'c8 同 seed 同摆法');
}

// case 9 朝向与旋转
{
  eq(nextDir(DIR_UP), DIR_RIGHT, 'c9 上→右');
  eq(nextDir(DIR_RIGHT), DIR_DOWN, 'c9 右→下');
  eq(nextDir(DIR_DOWN), DIR_LEFT, 'c9 下→左');
  eq(nextDir(DIR_LEFT), DIR_UP, 'c9 左→上');
  ok(dirName(DIR_UP) === '朝上' && dirName(DIR_LEFT) === '朝左', 'c9 方向名');
}

// case 10 一条随机对局：只打机头能赢，打机身不赢
{
  const mine = new PlaneBoard(10);
  mine.randomFill(77);
  const enemy = new PlaneBoard(10);
  enemy.randomFill(99);
  // 把敌方所有机身格子打一遍，确认没被击落
  for (let i = 0; i < enemy.planes.length; i++) {
    const plane: Plane = enemy.planes[i];
    for (let k = 1; k < plane.cells.length; k++) {
      enemy.shoot(plane.cells[k]);
    }
  }
  eq(enemy.downCount, 0, 'c10 只打机身一架都没落');
  ok(!enemy.allDown, 'c10 还没赢');
  // 再补机头
  for (let i = 0; i < enemy.planes.length; i++) {
    enemy.shoot(enemy.planes[i].nose);
  }
  ok(enemy.allDown, 'c10 补机头后全灭');
  eq(mine.downCount, 0, 'c10 己方不受影响');
}

console.log(`\n${passed} passed, ${failed} failed`);
if (failed > 0) {
  process.exit(1);
}
