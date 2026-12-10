// 生成一局贪心对局（每步选翻子最多的合法点），输出点击用的 (row, col) 序列。
// 用法：与本文件同目录需有 Othello.ts（由 Othello.ets 复制而来）
import { OthelloGame } from './Othello.ts';

const g = new OthelloGame();
const moves: Array<{ row: number; col: number; flips: number }> = [];

while (!g.isOver) {
  const legal = g.legalMovesFor(g.current);
  if (legal.length === 0) break;
  let best = legal[0];
  let bestFlips = -1;
  for (const idx of legal) {
    const r = Math.floor(idx / g.size);
    const c = idx % g.size;
    const n = g.flipsFor(r, c, g.current).length;
    if (n > bestFlips) { bestFlips = n; best = idx; }
  }
  const row = Math.floor(best / g.size);
  const col = best % g.size;
  const flips = g.flipsFor(row, col, g.current).length;
  moves.push({ row, col, flips });
  if (!g.place(row, col)) throw new Error(`illegal move ${row},${col}`);
}

console.log(JSON.stringify({
  moves,
  total: moves.length,
  winner: g.winner,
  black: g.blackCount,
  white: g.whiteCount,
}));
