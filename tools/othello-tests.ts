import { OthelloGame, Move, NONE, BLACK, WHITE, DRAW, EMPTY } from './Othello.ts';

let pass = 0;
let fail = 0;

function check(name: string, cond: boolean, detail: string = ''): void {
  if (cond) {
    pass++;
    console.log(`  ok   ${name}`);
  } else {
    fail++;
    console.log(`  FAIL ${name} ${detail}`);
  }
}

function clearBoard(g: OthelloGame): void {
  for (let i = 0; i < g.cells.length; i++) {
    g.cells[i] = EMPTY;
  }
}

/** 确定性伪随机，保证用例可复现 */
function makeRng(seed: number): () => number {
  let s = seed >>> 0;
  return (): number => {
    s = (s * 1664525 + 1013904223) >>> 0;
    return s / 4294967296;
  };
}

console.log('case 1: 初始局面');
{
  const g = new OthelloGame();
  check('黑 2 子', g.blackCount === 2, `black=${g.blackCount}`);
  check('白 2 子', g.whiteCount === 2, `white=${g.whiteCount}`);
  check('黑先行', g.current === BLACK, `current=${g.current}`);
  check('(3,3)=白', g.at(3, 3) === WHITE);
  check('(4,4)=白', g.at(4, 4) === WHITE);
  check('(3,4)=黑', g.at(3, 4) === BLACK);
  check('(4,3)=黑', g.at(4, 3) === BLACK);
  const legal = g.legalMovesFor(BLACK);
  check('黑有 4 个合法点', legal.length === 4, `len=${legal.length}`);
  const want = [g.indexOf(2, 3), g.indexOf(3, 2), g.indexOf(4, 5), g.indexOf(5, 4)].sort((a, b) => a - b);
  check('合法点位置正确', JSON.stringify(legal.slice().sort((a, b) => a - b)) === JSON.stringify(want),
    `got=${JSON.stringify(legal)}`);
  check('空地不可落', g.place(0, 0) === false);
  check('已有子处不可落', g.place(3, 3) === false);
}

console.log('case 2: 单步翻转与换手');
{
  const g = new OthelloGame();
  check('place(2,3) 成功', g.place(2, 3) === true);
  check('黑 4 子', g.blackCount === 4, `black=${g.blackCount}`);
  check('白 1 子', g.whiteCount === 1, `white=${g.whiteCount}`);
  check('(3,3) 翻成黑', g.at(3, 3) === BLACK);
  check('换白方行动', g.current === WHITE, `current=${g.current}`);
  check('history=1', g.moveCount === 1);
  const last = g.lastMove() as Move;
  check('最后一手记录翻子数', last.flipped.length === 1, `flipped=${last.flipped.length}`);
}

console.log('case 3: 多子连翻');
{
  const g = new OthelloGame();
  clearBoard(g);
  // 黑 (4,4)，白 (4,5)(4,6)，黑落 (4,7) 一次翻两子
  g.cells[g.indexOf(4, 4)] = BLACK;
  g.cells[g.indexOf(4, 5)] = WHITE;
  g.cells[g.indexOf(4, 6)] = WHITE;
  g.current = BLACK;
  const flips = g.flipsFor(4, 7, BLACK);
  check('右侧翻 2 子', flips.length === 2, `len=${flips.length}`);
  check('落子后翻成黑', g.place(4, 7) === true && g.at(4, 5) === BLACK && g.at(4, 6) === BLACK);
  check('黑 4 子（原有 1 + 落子 1 + 翻 2）', g.blackCount === 4, `black=${g.blackCount}`);
}

console.log('case 4: 斜向与边界');
{
  const g = new OthelloGame();
  clearBoard(g);
  g.cells[g.indexOf(0, 0)] = BLACK;
  g.cells[g.indexOf(1, 1)] = WHITE;
  g.cells[g.indexOf(2, 2)] = WHITE;
  g.current = BLACK;
  check('斜向可翻 2 子', g.flipsFor(3, 3, BLACK).length === 2, `len=${g.flipsFor(3, 3, BLACK).length}`);
  check('越界落子不合法', g.isLegal(-1, 0, BLACK) === false && g.isLegal(8, 8, BLACK) === false);
}

console.log('case 5: 悔棋完整还原');
{
  const g = new OthelloGame();
  check('第 1 手合法', g.place(2, 3) === true);
  check('第 2 手合法', g.place(2, 4) === true);
  const before = g.cells.slice();
  const cur = g.current;
  const legal = g.legalMovesFor(g.current);
  check('第 3 手有合法点', legal.length > 0, `legal=${legal.length}`);
  const idx = legal[0];
  check('第 3 手成功', g.place(Math.floor(idx / g.size), idx % g.size) === true);
  check('悔棋返回上一手', g.undo() !== undefined);
  check('棋盘还原', JSON.stringify(g.cells) === JSON.stringify(before));
  check('行动方还原', g.current === cur, `current=${g.current}`);
  check('历史长度还原', g.moveCount === 2, `count=${g.moveCount}`);
  g.undo();
  g.undo();
  check('空历史时悔棋为 undefined', g.undo() === undefined);
}

console.log('case 6: 一方无子可下则轮空');
{
  const g = new OthelloGame();
  clearBoard(g);
  // 只剩黑子，白无处可落；黑落一子后白轮到但无路可走
  g.cells[g.indexOf(0, 0)] = BLACK;
  g.cells[g.indexOf(0, 1)] = WHITE;
  g.current = BLACK;
  check('黑可落 (0,2)', g.isLegal(0, 2, BLACK) === true);
  check('place 成功', g.place(0, 2) === true);
  check('翻开中间白子', g.at(0, 1) === BLACK);
  check('白无子可下 → 轮空标记', g.passed === true || g.isOver, `passed=${g.passed} over=${g.isOver}`);
}

console.log('case 7: 双无子可下则终局并计分');
{
  const g = new OthelloGame();
  clearBoard(g);
  g.cells[g.indexOf(0, 0)] = BLACK;
  g.cells[g.indexOf(1, 1)] = BLACK;
  g.cells[g.indexOf(7, 7)] = WHITE;
  g.current = BLACK;
  check('无合法手', g.hasMove(BLACK) === false && g.hasMove(WHITE) === false);
  check('黑落子被拒', g.place(0, 2) === false);
}

console.log('case 8: 随机对局不变量（200 局）');
{
  const rng = makeRng(20261106);
  let games = 0;
  let totalMoves = 0;
  let sawPass = 0;
  let badInvariant = 0;
  let badScore = 0;

  for (let round = 0; round < 200; round++) {
    const g = new OthelloGame();
    let guard = 0;
    let passes = 0;
    while (!g.isOver && guard < 80) {
      guard++;
      const legal = g.legalMovesFor(g.current);
      if (legal.length === 0) {
        badInvariant++; // 未终局却无合法手，说明 settleTurn 漏了轮空
        break;
      }
      const idx = legal[Math.floor(rng() * legal.length)];
      const row = Math.floor(idx / g.size);
      const col = idx % g.size;
      if (g.passed) {
        passes++;
      }
      if (!g.place(row, col)) {
        badInvariant++;
        break;
      }
      totalMoves++;
    }
    if (!g.isOver) {
      badInvariant++;
    }
    games++;
    if (passes > 0) {
      sawPass++;
    }
    // 终局时胜方必须与子数一致
    const b = g.blackCount;
    const w = g.whiteCount;
    if (b + w > 64) {
      badScore++;
    }
    if (b > w && g.winner !== BLACK) {
      badScore++;
    }
    if (w > b && g.winner !== WHITE) {
      badScore++;
    }
    if (b === w && g.winner !== DRAW) {
      badScore++;
    }
  }
  check(`跑完 ${games} 局`, games === 200);
  check('步数在合理范围', totalMoves > 2000 && totalMoves < 200 * 65, `moves=${totalMoves}`);
  check('不变量无异常', badInvariant === 0, `bad=${badInvariant}`);
  check('终局计分一致', badScore === 0, `bad=${badScore}`);
  check('出现过轮空（轮空逻辑生效）', sawPass > 0, `passGames=${sawPass}`);
}

console.log(`\n${pass} passed, ${fail} failed`);
if (fail > 0) {
  process.exit(1);
}
