import { GomokuGame, Move, NONE, BLACK, WHITE, DRAW } from './Gomoku.ts';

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

function play(game: GomokuGame, moves: number[][]): void {
  for (const m of moves) {
    game.place(m[0], m[1]);
  }
}

console.log('case 1: 横向五连');
{
  const g = new GomokuGame();
  play(g, [[7, 3], [0, 0], [7, 4], [0, 1], [7, 5], [0, 2], [7, 6], [0, 3], [7, 7]]);
  check('winner=BLACK', g.winner === BLACK, `winner=${g.winner}`);
  check('winLine=5', g.winLine.length === 5, `len=${g.winLine.length}`);
  check('current 保持为黑方', g.current === BLACK, `current=${g.current}`);
  const next = g.place(9, 9);
  check('结束后不可落子', next === false && g.at(9, 9) === NONE);
  check('结束后不可悔棋', g.undo() === undefined);
}

console.log('case 2: 纵向五连（白方）');
{
  const g = new GomokuGame();
  play(g, [[0, 0], [4, 9], [0, 1], [5, 9], [0, 3], [6, 9], [0, 4], [7, 9], [0, 6], [8, 9]]);
  check('winner=WHITE', g.winner === WHITE, `winner=${g.winner}`);
  check('winLine=5', g.winLine.length === 5, `len=${g.winLine.length}`);
}

console.log('case 3: 主对角线五连');
{
  const g = new GomokuGame();
  const moves: number[][] = [];
  for (let i = 0; i < 5; i++) {
    moves.push([2 + i, 2 + i]);
    if (i < 4) {
      moves.push([13 - i, 0]);
    }
  }
  play(g, moves);
  check('winner=BLACK', g.winner === BLACK, `winner=${g.winner}`);
  check('winLine=5', g.winLine.length === 5, `len=${g.winLine.length}`);
}

console.log('case 4: 反对角线五连');
{
  const g = new GomokuGame();
  play(g, [[3, 11], [13, 0], [4, 10], [13, 1], [5, 9], [13, 2], [6, 8], [13, 3], [7, 7]]);
  check('winner=BLACK', g.winner === BLACK, `winner=${g.winner}`);
}

console.log('case 5: 只有四连不算胜');
{
  const g = new GomokuGame();
  play(g, [[7, 3], [0, 0], [7, 4], [0, 1], [7, 5], [0, 2], [7, 6]]);
  check('winner=NONE', g.winner === NONE, `winner=${g.winner}`);
  check('current=WHITE', g.current === WHITE, `current=${g.current}`);
}

console.log('case 6: 悔棋');
{
  const g = new GomokuGame();
  g.place(7, 7);
  g.place(8, 8);
  const undone = g.undo();
  check('undo 返回被撤销的着法', undone !== undefined && undone!.index === 8 * 15 + 8);
  check('棋盘清空', g.at(8, 8) === NONE && g.moveCount === 1);
  check('撤销白棋后仍轮到白方', g.current === WHITE, `current=${g.current}`);
  const last = g.undo();
  check('再悔一步', last !== undefined && last!.player === BLACK && g.moveCount === 0);
  check('空盘悔棋返回 undefined', g.undo() === undefined);
}

console.log('case 7: 非法落子');
{
  const g = new GomokuGame();
  g.place(7, 7);
  check('占用点', g.place(7, 7) === false);
  check('越界行', g.place(-1, 0) === false && g.place(15, 0) === false);
  check('越界列', g.place(0, -1) === false && g.place(0, 15) === false);
}

console.log('case 8: 满盘判和（4x4 盘不可能五连）');
{
  const g = new GomokuGame(4);
  const cells: number[][] = [];
  for (let r = 0; r < 4; r++) {
    for (let c = 0; c < 4; c++) {
      cells.push([r, c]);
    }
  }
  play(g, cells);
  check('满盘判和', g.winner === DRAW, `winner=${g.winner}`);
  check('落满 16 手', g.moveCount === 16, `moves=${g.moveCount}`);
}

console.log('case 9: 白先手开局');
{
  const g = new GomokuGame();
  g.reset(false);
  check('白先', g.current === WHITE);
  g.place(7, 7);
  check('白落子后轮到黑', g.current === BLACK);
  check('cell 记录白棋', g.at(7, 7) === WHITE);
}

console.log('case 10: 长连（六连）仍判胜');
{
  const g = new GomokuGame();
  play(g, [[7, 3], [0, 0], [7, 4], [0, 1], [7, 5], [0, 2], [7, 6], [0, 3], [7, 7], [0, 4], [7, 8]]);
  check('winner=BLACK', g.winner === BLACK, `winner=${g.winner}`);
  check('winLine 至少 5', g.winLine.length >= 5, `len=${g.winLine.length}`);
}

console.log(`\n${pass} passed, ${fail} failed`);
if (fail > 0) {
  process.exit(1);
}
