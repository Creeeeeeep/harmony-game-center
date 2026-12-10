/**
 * 学说话打分等价性向量：旧路径（每条 PCM 抽 4 次）对比新路径（每条只抽 2 次）。
 *
 * 旧路径复刻 TonePage 改动前的真实调用：
 *   tracksOf: extractTrack(toFloat(ref)) / extractTrack(toFloat(cand))
 *   compareTracks(extractTrack(toFloat(ref)), extractTrack(toFloat(cand)))
 * 新路径直接跑 ToneScoreCore.buildScorePack + decodeScorePack（与 ToneScorer 后台同一份代码）。
 *
 * 只比数值，两条展示曲线（半音序列）也逐元素比。
 */

import {
  ToneScore, extractTrack, normalizeTrack, trimSilence, compareTracks
} from './ToneMatch.ts';
import { buildScorePack, decodeScorePack, ToneScorePack } from './ToneScoreCore.ts';

/** 与 Recorder.toFloat 相同的换算（int16 → -1~1） */
function toFloat(samples: number[]): number[] {
  const out: number[] = [];
  for (let i = 0; i < samples.length; i++) {
    out.push(samples[i] / 32768);
  }
  return out;
}

/** 改动前的打分路径 */
function oldScore(ref: number[], cand: number[]): ToneScore {
  const refRaw = extractTrack(toFloat(ref));
  const candRaw = extractTrack(toFloat(cand));
  // tracksOf 里这两条只是画曲线用，旧代码并不会把结果传给 compareTracks
  normalizeTrack(trimSilence(refRaw));
  normalizeTrack(trimSilence(candRaw));
  return compareTracks(extractTrack(toFloat(ref)), extractTrack(toFloat(cand)));
}

/** 改动后的打分路径 */
function newScore(ref: number[], cand: number[]): ToneScorePack {
  return decodeScorePack(buildScorePack(toFloat(ref), toFloat(cand)));
}

let mismatches: number = 0;
let cases: number = 0;

function same(name: string, a: number, b: number): void {
  if (!Object.is(a, b)) {
    mismatches++;
    console.log(`MISMATCH ${name}: old=${a} new=${b}`);
  }
}

function sameArray(name: string, a: number[], b: number[]): void {
  if (a.length !== b.length) {
    mismatches++;
    console.log(`MISMATCH ${name}.length: old=${a.length} new=${b.length}`);
    return;
  }
  for (let i = 0; i < a.length; i++) {
    if (!Object.is(a[i], b[i])) {
      mismatches++;
      console.log(`MISMATCH ${name}[${i}]: old=${a[i]} new=${b[i]}`);
      return;
    }
  }
}

function check(ref: number[], cand: number[], label: string): void {
  cases++;
  const o: ToneScore = oldScore(ref, cand);
  const n: ToneScorePack = newScore(ref, cand);
  const s: ToneScore = n.score;
  same(`${label}.pitch`, o.pitch, s.pitch);
  same(`${label}.contour`, o.contour, s.contour);
  same(`${label}.rhythm`, o.rhythm, s.rhythm);
  same(`${label}.overall`, o.overall, s.overall);
  same(`${label}.refMs`, o.refMs, s.refMs);
  same(`${label}.candMs`, o.candMs, s.candMs);
  same(`${label}.refRange`, o.refRange, s.refRange);
  same(`${label}.candRange`, o.candRange, s.candRange);
  // 展示曲线：旧代码 tracksOf 得到的归一化半音序列
  const oldRef = normalizeTrack(trimSilence(extractTrack(toFloat(ref))));
  const oldCand = normalizeTrack(trimSilence(extractTrack(toFloat(cand))));
  sameArray(`${label}.refSemis`, oldRef.semitones, n.refSemis);
  sameArray(`${label}.candSemis`, oldCand.semitones, n.candSemis);
}

/** 固定种子的 LCG，保证每次跑向量一样 */
function makeRandom(seed: number): () => number {
  let s: number = seed >>> 0;
  return (): number => {
    s = (Math.imul(1664525, s) + 1013904223) >>> 0;
    return s / 4294967296;
  };
}

function int16(x: number): number {
  const v: number = Math.round(x);
  return v > 32767 ? 32767 : (v < -32768 ? -32768 : v);
}

/** 正弦：可选颤音与静音段 */
function tone(freq: number, ms: number, vibrato: number, leadMs: number, tailMs: number): number[] {
  const out: number[] = [];
  const rate: number = 16000;
  const lead: number = Math.round((leadMs * rate) / 1000);
  const body: number = Math.round((ms * rate) / 1000);
  const tail: number = Math.round((tailMs * rate) / 1000);
  for (let i = 0; i < lead + body + tail; i++) {
    if (i < lead || i >= lead + body) {
      out.push(0);
      continue;
    }
    const t: number = (i - lead) / rate;
    const f: number = freq * (1 + vibrato * Math.sin(2 * Math.PI * 5 * t));
    out.push(int16(0.5 * 32767 * Math.sin(2 * Math.PI * f * t)));
  }
  return out;
}

/** 两段音高的滑音（模仿一句话的升降调） */
function sweep(f1: number, f2: number, ms: number, leadMs: number, tailMs: number): number[] {
  const out: number[] = [];
  const rate: number = 16000;
  const lead: number = Math.round((leadMs * rate) / 1000);
  const body: number = Math.round((ms * rate) / 1000);
  const tail: number = Math.round((tailMs * rate) / 1000);
  let phase: number = 0;
  for (let i = 0; i < lead + body + tail; i++) {
    if (i < lead || i >= lead + body) {
      out.push(0);
      continue;
    }
    const k: number = (i - lead) / body;
    const f: number = f1 + (f2 - f1) * k;
    phase += (2 * Math.PI * f) / rate;
    out.push(int16(0.45 * 32767 * Math.sin(phase)));
  }
  return out;
}

/** 噪声：验证清音门控 */
function noise(ms: number, rand: () => number): number[] {
  const out: number[] = [];
  const n: number = Math.round((ms * 16000) / 1000);
  for (let i = 0; i < n; i++) {
    out.push(int16((rand() * 2 - 1) * 0.3 * 32767));
  }
  return out;
}

/** 一串音高段拼起来的“句子” */
function phrase(freqs: number[], segMs: number, vibrato: number): number[] {
  const out: number[] = [];
  for (let i = 0; i < freqs.length; i++) {
    const seg: number[] = tone(freqs[i], segMs, vibrato, i === 0 ? 200 : 0, i === freqs.length - 1 ? 200 : 0);
    for (let j = 0; j < seg.length; j++) {
      out.push(seg[j]);
    }
  }
  return out;
}

// ---------- 合成向量 ----------
const rand: () => number = makeRandom(20261210);
const refA: number[] = tone(220, 2500, 0, 300, 400);
const candA: number[] = tone(220, 2500, 0, 300, 400);
const refB: number[] = sweep(160, 320, 2000, 200, 300);
const candB: number[] = sweep(170, 300, 2100, 250, 350);
const refC: number[] = phrase([196, 247, 294, 330], 500, 0.02);
const candC: number[] = phrase([196, 250, 290, 330], 520, 0.02);
const refD: number[] = phrase([130, 165, 196, 220, 247], 400, 0.03);
const candD: number[] = noise(2000, rand);
const silence: number[] = new Array<number>(8000).fill(0);
const short: number[] = tone(261, 30, 0, 0, 0);
const long: number[] = phrase([220, 262, 294, 330, 349, 392, 440], 600, 0.01);

check(refA, candA, 'same-tone');
check(refA, candB, 'tone-vs-sweep');
check(refB, candB, 'sweep-vs-sweep');
check(refC, candC, 'phrase-vs-phrase');
check(refC, candD, 'phrase-vs-noise');
check(refA, silence, 'tone-vs-silence');
check(silence, silence, 'silence-vs-silence');
check(short, refA, 'short-vs-tone');
check(refA, short, 'tone-vs-short');
check(long, candD, 'long-vs-noise');
check(noise(500, rand), noise(500, rand), 'noise-vs-noise');

// 量化噪声：同一句加一点抖动，模拟真机录音差异
const jitter: number[] = [];
for (let i = 0; i < refC.length; i++) {
  jitter.push(int16(refC[i] + (rand() * 2 - 1) * 300));
}
check(refC, jitter, 'phrase-vs-jitter');
check(refD, candD, 'low-phrase-vs-noise');

console.log(`cases=${cases} mismatches=${mismatches}`);
if (mismatches > 0) {
  process.exit(1);
}
