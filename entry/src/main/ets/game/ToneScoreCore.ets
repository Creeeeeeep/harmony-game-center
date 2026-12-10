/**
 * 学说话打分的纯逻辑核心（不依赖 taskpool / ArkUI，可在 node 下直接跑）。
 *
 * 旧路径对每条 PCM 各抽两次曲线（tracksOf 一次、compareTracks 参数再各一次），
 * 一次打分共 4 遍 YIN；这里每条只抽一次，再用同一份曲线打分。
 * buildScorePack() / decodeScorePack() 与 ToneScorer.ets 的 taskpool 入口共用。
 */

import {
  ToneTrack, ToneScore, extractTrack, normalizeTrack, trimSilence, compareTracks
} from './ToneMatch';

/** 分数字段个数（pitch/contour/rhythm/overall/refMs/candMs/refRange/candRange） */
export const SCORE_NUM: number = 8;
/** 曲线头：refLen、candLen */
export const CURVE_HEAD: number = 2;

/** 后台算好后回传 UI 线程的一组结果 */
export class ToneScorePack {
  score: ToneScore = new ToneScore();
  refSemis: number[] = [];
  candSemis: number[] = [];
}

/** 纯计算：每条 PCM 只抽一次曲线，打分后再生成展示用的归一化曲线 */
export function buildScorePack(refPcm: number[], candPcm: number[]): number[] {
  const refRaw: ToneTrack = extractTrack(refPcm);
  const candRaw: ToneTrack = extractTrack(candPcm);
  const s: ToneScore = compareTracks(refRaw, candRaw);
  const refDisp: ToneTrack = normalizeTrack(trimSilence(refRaw));
  const candDisp: ToneTrack = normalizeTrack(trimSilence(candRaw));

  const out: number[] = [];
  out.push(s.pitch);
  out.push(s.contour);
  out.push(s.rhythm);
  out.push(s.overall);
  out.push(s.refMs);
  out.push(s.candMs);
  out.push(s.refRange);
  out.push(s.candRange);
  out.push(refDisp.semitones.length);
  out.push(candDisp.semitones.length);
  for (let i = 0; i < refDisp.semitones.length; i++) {
    out.push(refDisp.semitones[i]);
  }
  for (let i = 0; i < candDisp.semitones.length; i++) {
    out.push(candDisp.semitones[i]);
  }
  return out;
}

/** 扁平数组还原成结构化结果 */
export function decodeScorePack(flat: number[]): ToneScorePack {
  const pack: ToneScorePack = new ToneScorePack();
  if (flat.length < SCORE_NUM + CURVE_HEAD) {
    return pack;
  }
  const s: ToneScore = new ToneScore();
  s.pitch = flat[0];
  s.contour = flat[1];
  s.rhythm = flat[2];
  s.overall = flat[3];
  s.refMs = flat[4];
  s.candMs = flat[5];
  s.refRange = flat[6];
  s.candRange = flat[7];
  pack.score = s;
  const refLen: number = flat[SCORE_NUM];
  const candLen: number = flat[SCORE_NUM + 1];
  const refFrom: number = SCORE_NUM + CURVE_HEAD;
  const candFrom: number = refFrom + refLen;
  for (let i = 0; i < refLen; i++) {
    pack.refSemis.push(flat[refFrom + i]);
  }
  for (let i = 0; i < candLen; i++) {
    pack.candSemis.push(flat[candFrom + i]);
  }
  return pack;
}
