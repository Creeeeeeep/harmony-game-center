/**
 * 学说话打分的后台执行器：把「抽两条曲线 → 打分」整体放进 taskpool。
 *
 * 纯计算在 ToneScoreCore.ets（可在 node 下直接跑用例），这里只做两件事：
 * - @Concurrent 入口，把结果以扁平 number[] 跨线程传回；
 * - UI 线程侧封装，后台不可用时退回同一份同步逻辑。
 */

import { taskpool } from '@kit.ArkTS';
import { buildScorePack, decodeScorePack, ToneScorePack } from './ToneScoreCore';

/** taskpool 入口：把抽取与打分放到后台线程 */
@Concurrent
function buildScorePackInWorker(refPcm: number[], candPcm: number[]): number[] {
  return buildScorePack(refPcm, candPcm);
}

/** UI 线程调用：后台算分，失败时退回同步计算（同一份 buildScorePack） */
export async function scorePackAsync(refPcm: number[], candPcm: number[]): Promise<ToneScorePack> {
  try {
    const ret: Object = await taskpool.execute(buildScorePackInWorker, refPcm, candPcm);
    return decodeScorePack(ret as number[]);
  } catch (err) {
    console.error(`tone score taskpool failed, fallback to sync: ${JSON.stringify(err)}`);
    return decodeScorePack(buildScorePack(refPcm, candPcm));
  }
}
