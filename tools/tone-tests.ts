/**
 * 学说话内核用例：音高提取、归一化、DTW、综合打分。
 * 跑法：复制 ToneMatch.ets → ToneMatch.ts，再 node tone.test.ts
 */
import {
  pitchOfFrame, hzToSemitone, extractTrack, trimSilence, normalizeTrack,
  medianFilter, shapeOf, pearson, dtwMeanCost, compareTracks, pitchRange,
  verdict, ToneTrack, SILENT, SAMPLE_RATE
} from './ToneMatch.ts';

let passed: number = 0;
let failed: number = 0;

function ok(name: string, cond: boolean, extra: string = ''): void {
  if (cond) {
    passed++;
    console.log(`  ok   ${name}`);
  } else {
    failed++;
    console.log(`  FAIL ${name} ${extra}`);
  }
}

function near(a: number, b: number, tol: number): boolean {
  return Math.abs(a - b) <= tol;
}

/** 生成一段正弦波（毫秒） */
function tone(hz: number, ms: number, amp: number = 0.3): number[] {
  const n: number = Math.round((ms / 1000) * SAMPLE_RATE);
  const out: number[] = [];
  for (let i = 0; i < n; i++) {
    out.push(amp * Math.sin((2 * Math.PI * hz * i) / SAMPLE_RATE));
  }
  return out;
}

/** 静音（毫秒） */
function silenceMs(ms: number): number[] {
  const n: number = Math.round((ms / 1000) * SAMPLE_RATE);
  const out: number[] = [];
  for (let i = 0; i < n; i++) {
    out.push(0);
  }
  return out;
}

/** 拼接多段 */
function concat(parts: number[][]): number[] {
  const out: number[] = [];
  for (let i = 0; i < parts.length; i++) {
    for (let j = 0; j < parts[i].length; j++) {
      out.push(parts[i][j]);
    }
  }
  return out;
}

/** 用频率序列合成一段音频 */
function melody(segments: number[][]): number[] {
  // segments: [[hz, ms], ...]
  const parts: number[][] = [];
  for (let i = 0; i < segments.length; i++) {
    parts.push(tone(segments[i][0], segments[i][1]));
  }
  return concat(parts);
}

/** 把一段音频整体升高若干半音 */
function transpose(pcm: number[], semitones: number): number[] {
  const ratio: number = Math.pow(2, semitones / 12);
  const out: number[] = [];
  for (let i = 0; i < pcm.length; i++) {
    const src: number = i * ratio;
    const i0: number = Math.floor(src);
    const frac: number = src - i0;
    const a: number = pcm[Math.min(i0, pcm.length - 1)];
    const b: number = pcm[Math.min(i0 + 1, pcm.length - 1)];
    out.push(a * (1 - frac) + b * frac);
  }
  return out;
}

/** 倒放（用来验证调型分数会掉） */
function reverse(pcm: number[]): number[] {
  const out: number[] = [];
  for (let i = pcm.length - 1; i >= 0; i--) {
    out.push(pcm[i]);
  }
  return out;
}

console.log('tone tests');

// ---- 单帧基频 ----
{
  const cases: number[] = [110, 165, 220, 330, 440];
  for (let i = 0; i < cases.length; i++) {
    const hz: number = cases[i];
    const frame: number[] = tone(hz, Math.round((1024 / SAMPLE_RATE) * 1000));
    const got: number = pitchOfFrame(frame);
    ok(`c1 ${hz}Hz 提取`, near(got, hz, hz * 0.03), `got ${got.toFixed(1)}`);
  }
  const frames: number[] = [];
  for (let i = 0; i < 1024; i++) {
    frames.push(0);
  }
  ok('c1 静音返回 0', pitchOfFrame(frames) === 0);
}

// ---- 半音换算 ----
{
  ok('c2 440Hz = 0 半音', near(hzToSemitone(440), 0, 0.01));
  ok('c2 880Hz = +12 半音', near(hzToSemitone(880), 12, 0.01));
  ok('c2 220Hz = -12 半音', near(hzToSemitone(220), -12, 0.01));
  ok('c2 0Hz = SILENT', hzToSemitone(0) === SILENT);
}

// ---- 整段提取 ----
{
  const pcm: number[] = concat([silenceMs(200), tone(220, 500), silenceMs(200)]);
  const track: ToneTrack = extractTrack(pcm);
  ok('c3 帧数合理', track.length > 50, `len ${track.length}`);
  ok('c3 有声比例 40~90%', track.voicedRatio > 0.4 && track.voicedRatio < 0.95,
    `${(track.voicedRatio * 100).toFixed(0)}%`);
  ok('c3 中位半音接近 220Hz', near(track.medianSemitone, hzToSemitone(220), 0.5),
    `${track.medianSemitone.toFixed(2)}`);

  const trimmed: ToneTrack = trimSilence(track);
  ok('c4 去静音后变短', trimmed.length < track.length);
  ok('c4 去静音后几乎没有清音', trimmed.voicedRatio > 0.9,
    `${(trimmed.voicedRatio * 100).toFixed(0)}%`);

  const norm: ToneTrack = normalizeTrack(trimmed);
  ok('c4 归一化后中位数≈0', Math.abs(norm.medianSemitone) < 0.6);
}

// ---- 中值滤波 ----
{
  const raw: number[] = [0, 0, 12, 0, 0, 0, 0];
  const filtered: number[] = medianFilter(raw, 5);
  ok('c5 压掉单帧跳变', filtered[2] === 0, `got ${filtered[2]}`);
  const keep: number[] = [0, 0, 0, 0, 0];
  ok('c5 全零保持全零', medianFilter(keep, 5).join(',') === '0,0,0,0,0');
}

// ---- 调型与相关 ----
{
  const a: number[] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];
  const b: number[] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];
  const c: number[] = [11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0];
  ok('c6 同形状相关=1', near(pearson(a, b), 1, 0.001));
  ok('c6 反向形状相关<0', pearson(a, c) < 0, `${pearson(a, c).toFixed(2)}`);
  ok('c6 shapeOf 长度固定', shapeOf([1, 2, 3, 4, 5, 6]).length === 12);
}

// ---- DTW ----
{
  const a: number[] = [0, 0, 2, 4, 4, 2, 0];
  ok('c7 同序列代价=0', near(dtwMeanCost(a, a), 0, 1e-6));
  const stretched: number[] = [0, 0, 0, 2, 2, 4, 4, 4, 2, 2, 0, 0];
  ok('c7 拉伸后代价仍很小', dtwMeanCost(a, stretched) < 1.2,
    `${dtwMeanCost(a, stretched).toFixed(2)}`);
  const shifted: number[] = [0, 0, 2, 4, 4, 2, 6];
  ok('c7 末尾不同代价>0', dtwMeanCost(a, shifted) > 0.2);
  ok('c7 空序列代价=12', dtwMeanCost([], a) === 12);
}

// ---- 完整比对 ----
{
  const pcm: number[] = melody([[220, 260], [262, 180], [330, 240], [262, 200]]);
  const ref: ToneTrack = extractTrack(pcm);
  const same: ToneTrack = extractTrack(pcm);
  const s1 = compareTracks(ref, same);
  ok('c8 自己比自己 ≥95 分', s1.overall >= 95, `${s1.overall}`);
  ok('c8 自己比自己音高=100', near(s1.pitch, 100, 0.6), `${s1.pitch.toFixed(1)}`);
  ok('c8 判定为几乎是原声', verdict(s1) === '几乎是原声');

  // 整体升高 7 个半音再比：归一化后应该仍然很高
  const higher: ToneTrack = extractTrack(transpose(pcm, 7));
  const s2 = compareTracks(ref, higher);
  ok('c9 移调后仍高分', s2.overall >= 80, `${s2.overall}`);

  // 倒放：调型应该掉
  const rev: ToneTrack = extractTrack(reverse(pcm));
  const s3 = compareTracks(ref, rev);
  ok('c10 倒放调型分更低', s3.contour < s1.contour, `${s3.contour.toFixed(1)} vs ${s1.contour.toFixed(1)}`);

  // 只说一半（节奏差）：节奏分掉
  const half: ToneTrack = extractTrack(melody([[220, 130], [262, 90], [330, 120], [262, 100]]));
  const s4 = compareTracks(ref, half);
  ok('c11 时长减半节奏分更低', s4.rhythm < s1.rhythm, `${s4.rhythm.toFixed(1)} vs ${s1.rhythm.toFixed(1)}`);

  // 乱唱：音高分应该低
  const noise: number[] = [];
  for (let i = 0; i < pcm.length; i++) {
    noise.push((Math.random() - 0.5) * 0.6);
  }
  const s5 = compareTracks(ref, extractTrack(noise));
  ok('c12 噪声分数很低', s5.overall < 45, `${s5.overall}`);
}

// ---- 音高跨度 / 判定文案 ----
{
  const flat: ToneTrack = extractTrack(tone(220, 600));
  ok('c13 单音跨度接近 0', pitchRange(normalizeTrack(trimSilence(flat))) < 1.5);
  const wide: ToneTrack = extractTrack(melody([[180, 150], [360, 150], [180, 150], [360, 150]]));
  ok('c13 大跳跨度 >10 半音', pitchRange(normalizeTrack(trimSilence(wide))) > 10,
    `${pitchRange(normalizeTrack(trimSilence(wide))).toFixed(1)}`);
  ok('c14 verdict 分级', verdict({ pitch: 0, contour: 0, rhythm: 0, overall: 90, refMs: 0, candMs: 0, refRange: 0, candRange: 0 } as any) === '几乎是原声');
}

console.log(`\n${passed} passed, ${failed} failed`);
if (failed > 0) {
  process.exit(1);
}
