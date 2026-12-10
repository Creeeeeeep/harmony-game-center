import {
  PoisonGame, CandyPick, RoundRecord, NONE, BLUE, PINK, CANDY_COUNT, MAX_ROUNDS
} from './PoisonCandy.ts';

let passed = 0;
let failed = 0;

function check(cond: boolean, name: string): void {
  if (cond) {
    passed++;
    console.log(`  ok   ${name}`);
  } else {
    failed++;
    console.log(`  FAIL ${name}`);
  }
}

function checkEq<T>(actual: T, expect: T, name: string): void {
  const ok: boolean = actual === expect;
  if (!ok) {
    console.log(`       got ${String(actual)} expect ${String(expect)}`);
  }
  check(ok, name);
}

/** 建一局已选好毒的盘面 */
function readyGame(poisonBlue: number = 0, poisonPink: number = 1, seed: number = 7): PoisonGame {
  const g: PoisonGame = new PoisonGame(CANDY_COUNT, seed);
  g.setPoison(BLUE, poisonBlue);
  g.setPoison(PINK, poisonPink);
  return g;
}

/** 打一局：先手吃一颗安全糖，然后双方收手 */
function playQuickRound(g: PoisonGame, safe: number): void {
  g.eatAt(safe);
  if (!g.roundDone) {
    g.fold();
  }
  if (!g.roundDone) {
    g.fold();
  }
}

console.log('毒糖试炼用例');

// 1. 初始状态
{
  const g: PoisonGame = new PoisonGame(CANDY_COUNT, 1);
  checkEq(g.candyCount, CANDY_COUNT, 'c1 默认 9 颗糖');
  checkEq(g.round, 1, 'c1 首局从第 1 局开始');
  checkEq(g.firstPlayer, BLUE, 'c1 首局蓝方先手');
  checkEq(g.current, BLUE, 'c1 当前轮到蓝方');
  checkEq(g.scoreBlue, 1, 'c1 蓝方起始 1 分');
  checkEq(g.scorePink, 1, 'c1 粉方起始 1 分');
  checkEq(g.remainingCount, CANDY_COUNT, 'c1 剩余糖数 9');
  check(!g.poisonsReady, 'c1 未选毒时不算就绪');
  check(!g.canAct(BLUE), 'c1 未选毒不能行动');
  checkEq(g.matchWinner, NONE, 'c1 开局没有胜者');
}

// 2. 选毒
{
  const g: PoisonGame = new PoisonGame(CANDY_COUNT, 1);
  check(g.setPoison(BLUE, 3), 'c2 蓝方可以选 3 号');
  check(!g.poisonsReady, 'c2 只有一方选完不算就绪');
  check(g.setPoison(PINK, 7), 'c2 粉方可以选 7 号');
  check(g.poisonsReady, 'c2 双方选完就绪');
  check(g.canAct(BLUE), 'c2 蓝方先手可行动');
  check(!g.canAct(PINK), 'c2 不是粉方回合');
  check(!g.setPoison(BLUE, 9), 'c2 越界编号拒绝');
  check(!g.setPoison(BLUE, -1), 'c2 负数编号拒绝');
  check(g.setPoison(BLUE, 7), 'c2 允许与对方选同一颗');
}

// 3. 吃安全糖翻倍并换手
{
  const g: PoisonGame = readyGame(0, 1);
  const p: CandyPick | undefined = g.eatAt(5);
  check(p !== undefined, 'c3 吃糖返回结果');
  checkEq(p!.candy, 5, 'c3 抽到 5 号');
  check(p!.safe, 'c3 5 号安全');
  checkEq(p!.score, 2, 'c3 安全糖分数 1→2');
  checkEq(g.scoreBlue, 2, 'c3 蓝方分数翻倍');
  checkEq(g.current, PINK, 'c3 对方未收手 → 换手给粉方');
  checkEq(g.remainingCount, 8, 'c3 糖少了一颗');
  check(!g.remaining[5], 'c3 5 号已被吃掉');
}

// 4. 自己的毒糖对自己无害
{
  const g: PoisonGame = readyGame(2, 7);
  const p: CandyPick | undefined = g.eatAt(2);
  check(p!.safe, 'c4 吃自己的毒糖安全');
  check(p!.ownPoison, 'c4 标记为自己的毒糖');
  checkEq(g.scoreBlue, 2, 'c4 自己的毒糖也翻倍');
  check(!g.roundDone, 'c4 本局继续');
}

// 5. 抽到对方毒糖：本局 0 分，对方拿分
{
  const g: PoisonGame = readyGame(0, 7);
  g.eatAt(7);
  check(g.roundDone, 'c5 踩毒本局立即结束');
  checkEq(g.scoreBlue, 0, 'c5 踩毒方 0 分');
  checkEq(g.scorePink, 1, 'c5 对方拿自己当前分');
  checkEq(g.roundWinner, PINK, 'c5 对方赢下本局');
  checkEq(g.endReason, 'poison', 'c5 结束原因是踩毒');
  check(g.roundRecord.poisonPink === 7, 'c5 记录里公开毒糖位置');
  checkEq(g.rounds.length, 1, 'c5 本局计入局数');
  checkEq(g.totalPink, 1, 'c5 总分累加对方得分');
}

// 6. 收手锁分并换手
{
  const g: PoisonGame = readyGame(0, 1);
  g.eatAt(5); // 蓝 2 分，换手
  check(g.fold(), 'c6 粉方收手成功');
  check(g.stoppedPink, 'c6 粉方已收手');
  checkEq(g.current, BLUE, 'c6 收手后换手给蓝方');
  checkEq(g.scorePink, 1, 'c6 收手分数不变');
  check(g.canAct(BLUE), 'c6 蓝方仍可行动');
}

// 7. 对方已收手时可连吃
{
  const g: PoisonGame = readyGame(0, 1);
  g.fold(); // 蓝方直接收手，换粉
  g.fold(); // 粉方收手 → 双方收手，比分数
  check(g.roundDone, 'c7 双方收手本局结束');
  check(g.tieRound, 'c7 1:1 判平局');
  checkEq(g.rounds.length, 0, 'c7 平局不计入局数');
  const adv: boolean = g.advance();
  check(adv, 'c7 平局后重开本局');
  checkEq(g.round, 1, 'c7 重开不增加局数');
  checkEq(g.scoreBlue, 1, 'c7 重开分数回到 1');
  checkEq(g.remainingCount, CANDY_COUNT, 'c7 重开糖全部回来');
  checkEq(g.firstPlayer, BLUE, 'c7 重开先手不变');
}

// 8. 对方收手后自己继续吃
{
  const g: PoisonGame = readyGame(0, 8);
  g.eatAt(5); // 蓝 2，换粉
  g.fold();   // 粉收手，换蓝
  checkEq(g.current, BLUE, 'c8 粉方收手后轮到蓝方');
  const p: CandyPick | undefined = g.eatAt(4);
  check(p !== undefined, 'c8 蓝方可以继续吃');
  checkEq(g.scoreBlue, 4, 'c8 连吃继续翻倍');
  checkEq(g.current, BLUE, 'c8 对方已收手 → 不换手');
  checkEq(g.scorePink, 1, 'c8 粉方锁定 1 分');
}

// 9. 吃光糖立即比分数
{
  // 两颗毒糖重合在 0 号：0 号对双方都安全，可以把 9 颗全吃光
  const g: PoisonGame = readyGame(0, 0);
  for (let i = 1; i < CANDY_COUNT; i++) {
    g.eatAt(i);
  }
  check(!g.roundDone, 'c9 还有 0 号没吃，本局继续');
  g.eatAt(0);
  check(g.roundDone, 'c9 吃完最后一颗本局结束');
  checkEq(g.endReason, 'empty', 'c9 结束原因是糖吃光');
  checkEq(g.remainingCount, 0, 'c9 糖全部吃光');
}

// 10. 三局流程与败者先手
{
  const g: PoisonGame = readyGame(0, 1);
  playQuickRound(g, 2); // 蓝 2 : 粉 1 → 蓝胜第 1 局
  check(g.roundDone, 'c10 第 1 局结束');
  checkEq(g.roundWinner, BLUE, 'c10 第 1 局蓝方胜');
  check(g.advance(), 'c10 进入第 2 局');
  checkEq(g.round, 2, 'c10 局数 2');
  checkEq(g.firstPlayer, PINK, 'c10 上一局败者（粉方）先手');
  checkEq(g.scoreBlue, 1, 'c10 新一局分数重置');

  g.setPoison(BLUE, 2);
  g.setPoison(PINK, 3);
  playQuickRound(g, 5); // 粉先手吃 5 → 粉 2，比 1 胜
  checkEq(g.roundWinner, PINK, 'c10 第 2 局粉方胜');
  check(g.advance(), 'c10 进入第 3 局');
  checkEq(g.firstPlayer, BLUE, 'c10 第 3 局由第 2 局败者蓝方先手');
  checkEq(g.totalBlue, 3, 'c10 蓝方两局累计 2 + 1 = 3');
  checkEq(g.totalPink, 3, 'c10 粉方两局累计 1 + 2 = 3');

  const rec: RoundRecord = g.rounds[1];
  checkEq(rec.round, 2, 'c10 记录里有第 2 局');
  checkEq(rec.poisonBlue, 2, 'c10 记录里公开蓝方毒糖');
}

// 11. 三局总分相同 → 加赛，且加赛分数不改总分
{
  const g: PoisonGame = new PoisonGame(CANDY_COUNT, 3);
  // 第 1 局：蓝先手连吃两颗（2 → 4），粉吃一颗（2）后双方收手 → 蓝 4:2 胜
  g.setPoison(BLUE, 0);
  g.setPoison(PINK, 1);
  g.eatAt(5);   // 蓝 2
  g.eatAt(6);   // 粉 2
  g.eatAt(7);   // 蓝 4
  g.fold();     // 粉收手
  g.fold();     // 蓝收手 → 4:2
  checkEq(g.roundWinner, BLUE, 'c11 第 1 局蓝方 4:2 胜');
  g.advance();
  // 第 2 局：换成粉先手，粉吃一颗后双方收手 → 粉 2:1 胜
  g.setPoison(BLUE, 0);
  g.setPoison(PINK, 1);
  g.eatAt(5);
  g.fold();
  g.fold();
  checkEq(g.roundWinner, PINK, 'c11 第 2 局粉方 2:1 胜');
  g.advance();
  // 第 3 局：蓝先手直接收手，粉吃一颗 → 粉 2:1 胜；总分 6:6
  g.setPoison(BLUE, 0);
  g.setPoison(PINK, 1);
  g.fold();
  g.eatAt(5);
  g.fold();
  check(g.roundDone, 'c11 第 3 局结束');
  checkEq(g.roundWinner, PINK, 'c11 第 3 局粉方胜');
  checkEq(g.totalBlue, 6, 'c11 三局打完蓝方总分 4+1+1=6');
  checkEq(g.totalPink, 6, 'c11 三局打完粉方总分 2+2+2=6');
  checkEq(g.matchWinner, NONE, 'c11 总分相同先不判胜');
  check(g.advance(), 'c11 进入加赛');
  check(g.overtime, 'c11 标记为加赛');
  checkEq(g.round, MAX_ROUNDS + 1, 'c11 加赛局号 4');
  checkEq(g.firstPlayer, BLUE, 'c11 加赛由第三局败者（蓝方）先手');
  checkEq(g.totalBlue, 6, 'c11 加赛不改总分');

  g.setPoison(BLUE, 0);
  g.setPoison(PINK, 1);
  g.eatAt(2);
  g.fold();
  g.fold();     // 蓝 2:1 赢加赛
  checkEq(g.matchWinner, BLUE, 'c11 加赛胜者赢整场');
  checkEq(g.totalBlue, 6, 'c11 加赛得分不计入总分');
  checkEq(g.totalPink, 6, 'c11 加赛得分不改粉方总分');
  check(!g.advance(), 'c11 整场结束后没有下一局');
}

// 12. 加赛平局 → 重开加赛，先手不变
{
  const g: PoisonGame = new PoisonGame(CANDY_COUNT, 5);
  // 第 1 局：蓝 2:1 胜
  g.setPoison(BLUE, 0); g.setPoison(PINK, 1);
  g.eatAt(5); g.fold(); g.fold();
  g.advance();
  // 第 2 局：粉 4:2 胜（粉连吃两颗）
  g.setPoison(BLUE, 0); g.setPoison(PINK, 1);
  g.eatAt(6);   // 粉 2（粉先手）
  g.eatAt(7);   // 蓝 2
  g.eatAt(8);   // 粉 4
  g.fold();     // 蓝收手
  g.fold();     // 粉收手 → 4:2 粉胜
  checkEq(g.roundWinner, PINK, 'c12 第 2 局粉方胜');
  check(g.advance(), 'c12 进入第 3 局');
  // 第 3 局：蓝 2:1 胜 → 总分 6:6
  g.setPoison(BLUE, 0); g.setPoison(PINK, 1);
  g.eatAt(5); g.fold(); g.fold();
  checkEq(g.totalBlue, 6, 'c12 三局后蓝方总分 2+2+2=6');
  checkEq(g.totalPink, 6, 'c12 三局后粉方总分 1+4+1=6');
  checkEq(g.matchWinner, NONE, 'c12 总分相同不判胜');
  check(g.advance(), 'c12 进入加赛');
  check(g.overtime, 'c12 是加赛');
  checkEq(g.firstPlayer, PINK, 'c12 加赛由第三局败者粉方先手');
  const first: number = g.firstPlayer;
  g.setPoison(BLUE, 2); g.setPoison(PINK, 3);
  g.fold();
  g.fold();                                     // 1:1 加赛平局
  check(g.tieRound, 'c12 加赛平局');
  g.advance();
  check(g.overtime, 'c12 仍是加赛');
  checkEq(g.firstPlayer, first, 'c12 加赛重开先手不变');
  checkEq(g.totalBlue, 6, 'c12 加赛重开总分不变');
  g.setPoison(BLUE, 4); g.setPoison(PINK, 5);
  g.eatAt(0); g.fold(); g.fold();               // 粉先手吃一颗 → 2:1
  checkEq(g.matchWinner, PINK, 'c12 加赛分出胜负后整场结束');
  checkEq(g.totalBlue, 6, 'c12 加赛分不改总分（蓝方）');
  checkEq(g.totalPink, 6, 'c12 加赛分不改总分（粉方）');
}

// 13. 两颗毒糖重合：谁抽到都安全
{
  const g: PoisonGame = readyGame(3, 3);
  const p: CandyPick | undefined = g.eatAt(3);
  check(p!.safe, 'c13 重合毒糖对先手安全');
  check(!g.roundDone, 'c13 抽到重合毒糖本局继续');
  checkEq(g.scoreBlue, 2, 'c13 重合毒糖也翻倍');
  checkEq(g.current, PINK, 'c13 换手');
  const p2: CandyPick | undefined = g.eatAt(3);
  check(p2 === undefined, 'c13 同一颗糖已被吃掉，不能重复抽');
  g.eatAt(4);
  checkEq(g.scorePink, 2, 'c13 粉方也能正常吃');
}

// 14. 随机抽糖：同 seed 结果一致，且总是抽到剩下的糖
{
  const a: PoisonGame = readyGame(0, 1, 12345);
  const b: PoisonGame = readyGame(0, 1, 12345);
  const seqA: number[] = [];
  const seqB: number[] = [];
  for (let i = 0; i < 4; i++) {
    const pa: CandyPick | undefined = a.eat();
    if (pa === undefined) {
      break;
    }
    seqA.push(pa.candy);
    if (!a.roundDone) {
      a.fold();
    }
  }
  for (let i = 0; i < 4; i++) {
    const pb: CandyPick | undefined = b.eat();
    if (pb === undefined) {
      break;
    }
    seqB.push(pb.candy);
    if (!b.roundDone) {
      b.fold();
    }
  }
  checkEq(seqA.join(','), seqB.join(','), 'c14 同 seed 抽糖顺序一致');
  const seen: Set<number> = new Set<number>();
  let dup: boolean = false;
  for (let i = 0; i < seqA.length; i++) {
    if (seen.has(seqA[i])) {
      dup = true;
    }
    seen.add(seqA[i]);
  }
  check(!dup, 'c14 同局不会抽到重复的糖');
  checkEq(a.remainingCount, CANDY_COUNT - seqA.length, 'c14 剩余糖数对得上');
}

// 15. 非法操作
{
  const g: PoisonGame = readyGame(0, 1);
  check(g.eatAt(9) === undefined, 'c15 越界编号不能吃');
  check(g.eatAt(-1) === undefined, 'c15 负数编号不能吃');
  g.eatAt(5);
  check(g.eatAt(5) === undefined, 'c15 已吃掉的糖不能再吃');
  g.fold();   // 粉收手
  g.fold();   // 蓝收手 → 本局结束
  check(!g.fold(), 'c15 本局结束后不能再收手');
  const ng: PoisonGame = new PoisonGame(CANDY_COUNT, 1);
  ng.setPoison(BLUE, 0);
  check(ng.eat() === undefined, 'c15 只有一方选毒时不能吃');
}

// 16. 自定义糖数
{
  const g: PoisonGame = new PoisonGame(8, 9);
  checkEq(g.candyCount, 8, 'c16 可以改成 8 颗');
  checkEq(g.remainingCount, 8, 'c16 剩余糖数跟着变');
  g.setPoison(BLUE, 7);
  g.setPoison(PINK, 6);
  g.eatAt(0);
  checkEq(g.scoreBlue, 2, 'c16 8 颗糖也能正常玩');
}

console.log(`\n${passed} passed, ${failed} failed`);
if (failed > 0) {
  process.exit(1);
}
