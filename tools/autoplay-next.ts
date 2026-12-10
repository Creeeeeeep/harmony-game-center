// 自适应自动对局用：给定已经落下的走法序列，返回下一手（贪心：翻子最多）。
// 用法：node autoplay-next.ts '[[2,3],[2,4]]'
// 输出： "row,col player" 或 "over winner black:white"
import { OthelloGame } from './Othello.ts';

const arg: string = process.argv.length > 2 ? process.argv[2] : '[]';
const moves: number[][] = JSON.parse(arg) as number[][];

const g = new OthelloGame();
for (let i = 0; i < moves.length; i++) {
  const r: number = moves[i][0];
  const c: number = moves[i][1];
  if (!g.place(r, c)) {
    console.log(`ERROR illegal ${r},${c} at step ${i + 1}`);
    process.exit(1);
  }
}

if (g.isOver) {
  console.log(`over ${g.winner} ${g.blackCount}:${g.whiteCount}`);
  process.exit(0);
}

const legal: number[] = g.legalMovesFor(g.current);
if (legal.length === 0) {
  console.log('ERROR no legal move but not over');
  process.exit(1);
}

let best: number = legal[0];
let bestFlips: number = -1;
for (let i = 0; i < legal.length; i++) {
  const idx: number = legal[i];
  const r: number = Math.floor(idx / g.size);
  const c: number = idx % g.size;
  const n: number = g.flipsFor(r, c, g.current).length;
  if (n > bestFlips) {
    bestFlips = n;
    best = idx;
  }
}
console.log(`${Math.floor(best / g.size)},${best % g.size} ${g.current}`);
