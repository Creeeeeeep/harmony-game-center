/**
 * 学说话：音高曲线提取与相似度打分。
 *
 * 纯逻辑，不 import 任何 ArkUI / 系统能力，因此可以复制成 .ts 在 node 下直接跑用例。
 *
 * 思路：
 * 1. 把 PCM 切成 64 ms 窗、10 ms 跳的帧，逐帧用 YIN 求基频；
 * 2. 基频转半音后按中位数归零，消除男女音域差；
 * 3. 两条序列用 DTW 对齐，平均代价越小越像；
 * 4. 调型（升降走势）、节奏（时长比）单独给分，最后加权。
 */

/** 采样率 */
export const SAMPLE_RATE: number = 16000;
/** 帧移：10 ms */
export const HOP_SIZE: number = 160;
/** 分析窗：64 ms，够覆盖 70 Hz 的两个周期 */
export const WINDOW_SIZE: number = 1024;
/** 基频搜索范围 */
export const MIN_PITCH_HZ: number = 70;
export const MAX_PITCH_HZ: number = 800;
/** YIN 的累积均值归一化差分阈值 */
export const YIN_THRESHOLD: number = 0.18;
/** 清音/静音标记 */
export const SILENT: number = -99;
/** 一方清音时的对齐代价（半音） */
export const DTW_SILENT_COST: number = 4.5;
/** 静音能量门限（均方） */
const ENERGY_FLOOR: number = 1.5e-6;

/** 浊音判决：周期相似度下限（1 - 最小累积均值归一化差分） */
export const CLARITY_FLOOR: number = 0.6;

/** 单帧分析结果 */
export class FramePitch {
  /** 基频（Hz）；0 表示清音 */
  hz: number = 0;
  /** 周期相似度 0~1，越大越像有明确周期的浊音；噪声/摩擦音会接近 0 */
  clarity: number = 0;
}

/** 一帧基频（Hz）；清音返回 0 */
export function pitchOfFrame(frame: number[], sampleRate: number = SAMPLE_RATE): number {
  return analyzeFrame(frame, sampleRate).hz;
}

/** 分析一帧：同时给出基频与周期相似度 */
export function analyzeFrame(frame: number[], sampleRate: number = SAMPLE_RATE): FramePitch {
  const out: FramePitch = new FramePitch();
  const n: number = frame.length;
  const half: number = Math.floor(n / 2);
  if (half < 32) {
    return out;
  }

  let mean: number = 0;
  for (let i = 0; i < n; i++) {
    mean += frame[i];
  }
  mean = mean / n;

  const x: number[] = [];
  let energy: number = 0;
  for (let i = 0; i < n; i++) {
    const v: number = frame[i] - mean;
    x.push(v);
    energy += v * v;
  }
  if (energy / n < ENERGY_FLOOR) {
    return out;
  }

  const minTau: number = Math.max(2, Math.floor(sampleRate / MAX_PITCH_HZ));
  const maxTau: number = Math.min(half - 1, Math.floor(sampleRate / MIN_PITCH_HZ));
  if (maxTau <= minTau + 2) {
    return out;
  }

  const diff: number[] = [];
  for (let i = 0; i <= maxTau + 1; i++) {
    diff.push(0);
  }
  for (let tau = minTau; tau <= maxTau; tau++) {
    let s: number = 0;
    for (let j = 0; j < half; j++) {
      const d: number = x[j] - x[j + tau];
      s += d * d;
    }
    diff[tau] = s;
  }

  const cmnd: number[] = [];
  for (let i = 0; i <= maxTau + 1; i++) {
    cmnd.push(1);
  }
  let running: number = 0;
  for (let tau = minTau; tau <= maxTau; tau++) {
    running += diff[tau];
    cmnd[tau] = running === 0 ? 1 : (diff[tau] * (tau - minTau + 1)) / running;
  }

  // 找第一个明显的谷
  let best: number = -1;
  for (let tau = minTau + 1; tau < maxTau; tau++) {
    if (cmnd[tau] < YIN_THRESHOLD && cmnd[tau] <= cmnd[tau - 1] && cmnd[tau] <= cmnd[tau + 1]) {
      best = tau;
      break;
    }
  }
  if (best < 0) {
    // 没找到明显谷：取全局最小，但相似度会很低，交给 CLARITY_FLOOR 过滤
    let minVal: number = 1;
    for (let tau = minTau + 1; tau < maxTau; tau++) {
      if (cmnd[tau] < minVal) {
        minVal = cmnd[tau];
        best = tau;
      }
    }
    if (best < 0) {
      return out;
    }
  }

  // 抛物线插值，取亚采样精度的周期
  const y0: number = cmnd[best - 1];
  const y1: number = cmnd[best];
  const y2: number = cmnd[best + 1];
  const denom: number = 2 * (2 * y1 - y0 - y2);
  let shift: number = 0;
  if (denom !== 0) {
    shift = (y2 - y0) / denom;
  }
  shift = Math.max(-0.5, Math.min(0.5, shift));
  const tau: number = best + shift;
  if (tau <= 0) {
    return out;
  }
  const hz: number = sampleRate / tau;
  if (hz < MIN_PITCH_HZ || hz > MAX_PITCH_HZ) {
    return out;
  }
  out.hz = hz;
  out.clarity = Math.max(0, Math.min(1, 1 - y1));
  return out;
}

/** 频率转半音（A4 = 440 Hz = 0 半音） */
export function hzToSemitone(hz: number): number {
  if (hz <= 0) {
    return SILENT;
  }
  return (12 * Math.log(hz / 440)) / Math.LN2;
}

/** 音高曲线：每帧一个半音值，清音为 SILENT */
export class ToneTrack {
  readonly semitones: number[] = [];
  readonly hzList: number[] = [];
  /** 每帧的周期相似度 0~1 */
  readonly clarity: number[] = [];
  readonly frameMs: number = 10;

  get length(): number {
    return this.semitones.length;
  }

  get durationMs(): number {
    return this.semitones.length * this.frameMs;
  }

  get voicedCount(): number {
    let c: number = 0;
    for (let i = 0; i < this.semitones.length; i++) {
      if (this.semitones[i] !== SILENT) {
        c++;
      }
    }
    return c;
  }

  get voicedRatio(): number {
    if (this.semitones.length === 0) {
      return 0;
    }
    return this.voicedCount / this.semitones.length;
  }

  /** 有声帧的中位半音；没有有声帧返回 SILENT */
  get medianSemitone(): number {
    const voiced: number[] = [];
    for (let i = 0; i < this.semitones.length; i++) {
      if (this.semitones[i] !== SILENT) {
        voiced.push(this.semitones[i]);
      }
    }
    if (voiced.length === 0) {
      return SILENT;
    }
    voiced.sort((a: number, b: number) => a - b);
    return voiced[Math.floor(voiced.length / 2)];
  }

  clone(): ToneTrack {
    const t: ToneTrack = new ToneTrack();
    for (let i = 0; i < this.semitones.length; i++) {
      t.semitones.push(this.semitones[i]);
      t.hzList.push(this.hzList[i]);
      t.clarity.push(this.clarity[i]);
    }
    return t;
  }
}

/** 从 PCM（-1~1 的采样）提取音高曲线；window/hop 可覆盖，方便测试 */
export function extractTrack(pcm: number[], windowSize: number = WINDOW_SIZE,
  hopSize: number = HOP_SIZE, sampleRate: number = SAMPLE_RATE): ToneTrack {
  const track: ToneTrack = new ToneTrack();
  if (pcm.length < windowSize) {
    return track;
  }
  for (let start = 0; start + windowSize <= pcm.length; start += hopSize) {
    const frame: number[] = [];
    for (let i = 0; i < windowSize; i++) {
      frame.push(pcm[start + i]);
    }
    const fp: FramePitch = analyzeFrame(frame, sampleRate);
    const voiced: boolean = fp.hz > 0 && fp.clarity >= CLARITY_FLOOR;
    track.hzList.push(voiced ? fp.hz : 0);
    track.clarity.push(fp.clarity);
    track.semitones.push(voiced ? hzToSemitone(fp.hz) : SILENT);
  }
  return track;
}

/** 中值滤波，压掉单帧的跳变（八度误判、爆音） */
export function medianFilter(values: number[], k: number = 5): number[] {
  if (k <= 1 || values.length === 0) {
    return values.slice();
  }
  const half: number = Math.floor(k / 2);
  const out: number[] = [];
  for (let i = 0; i < values.length; i++) {
    const win: number[] = [];
    for (let j = i - half; j <= i + half; j++) {
      if (j >= 0 && j < values.length && values[j] !== SILENT) {
        win.push(values[j]);
      }
    }
    if (win.length === 0) {
      out.push(SILENT);
    } else {
      win.sort((a: number, b: number) => a - b);
      out.push(win[Math.floor(win.length / 2)]);
    }
  }
  return out;
}

/** 去掉首尾静音，只留有声段 */
export function trimSilence(track: ToneTrack, margin: number = 0): ToneTrack {
  let first: number = -1;
  let last: number = -1;
  for (let i = 0; i < track.semitones.length; i++) {
    if (track.semitones[i] !== SILENT) {
      if (first < 0) {
        first = i;
      }
      last = i;
    }
  }
  if (first < 0) {
    return track.clone();
  }
  const from: number = Math.max(0, first - margin);
  const to: number = Math.min(track.semitones.length - 1, last + margin);
  const out: ToneTrack = new ToneTrack();
  for (let i = from; i <= to; i++) {
    out.semitones.push(track.semitones[i]);
    out.hzList.push(track.hzList[i]);
    out.clarity.push(track.clarity[i]);
  }
  return out;
}

/** 以中位数为基准归零，消除男女音域差；返回新曲线 */
export function normalizeTrack(track: ToneTrack): ToneTrack {
  const base: number = track.medianSemitone;
  const out: ToneTrack = new ToneTrack();
  for (let i = 0; i < track.semitones.length; i++) {
    const v: number = track.semitones[i];
    out.semitones.push(v === SILENT ? SILENT : v - base);
    out.hzList.push(track.hzList[i]);
    out.clarity.push(track.clarity[i]);
  }
  return out;
}

/** 压成固定点数（默认 12 段）的平均半音，便于比调型 */
export function shapeOf(values: number[], buckets: number = 12): number[] {
  const out: number[] = [];
  if (values.length === 0) {
    for (let i = 0; i < buckets; i++) {
      out.push(0);
    }
    return out;
  }
  for (let b = 0; b < buckets; b++) {
    const from: number = Math.floor((b * values.length) / buckets);
    const to: number = Math.floor(((b + 1) * values.length) / buckets);
    let sum: number = 0;
    let count: number = 0;
    for (let i = from; i < to; i++) {
      if (values[i] !== SILENT) {
        sum += values[i];
        count++;
      }
    }
    out.push(count > 0 ? sum / count : 0);
  }
  return out;
}

/** 皮尔逊相关系数 */
export function pearson(a: number[], b: number[]): number {
  const n: number = Math.min(a.length, b.length);
  if (n < 2) {
    return 0;
  }
  let ma: number = 0;
  let mb: number = 0;
  for (let i = 0; i < n; i++) {
    ma += a[i];
    mb += b[i];
  }
  ma = ma / n;
  mb = mb / n;
  let num: number = 0;
  let da: number = 0;
  let db: number = 0;
  for (let i = 0; i < n; i++) {
    const x: number = a[i] - ma;
    const y: number = b[i] - mb;
    num += x * y;
    da += x * x;
    db += y * y;
  }
  if (da === 0 || db === 0) {
    return 0;
  }
  return num / Math.sqrt(da * db);
}

/**
 * DTW 对齐两条半音序列，返回平均代价（半音）。
 * 允许 0.5×~2× 的局部拉伸：只走 (i-1,j)、(i,j-1)、(i-1,j-1) 三个方向。
 */
export function dtwMeanCost(a: number[], b: number[]): number {
  const n: number = a.length;
  const m: number = b.length;
  if (n === 0 || m === 0) {
    return 12;
  }
  const cost: number[][] = [];
  for (let i = 0; i < n; i++) {
    const row: number[] = [];
    for (let j = 0; j < m; j++) {
      row.push(0);
    }
    cost.push(row);
  }
  for (let i = 0; i < n; i++) {
    for (let j = 0; j < m; j++) {
      let c: number = 0;
      const va: number = a[i];
      const vb: number = b[j];
      if (va !== SILENT && vb !== SILENT) {
        c = Math.min(Math.abs(va - vb), 12);
      } else if (va === SILENT && vb === SILENT) {
        c = 0;
      } else {
        c = DTW_SILENT_COST;
      }
      if (i === 0 && j === 0) {
        cost[i][j] = c;
      } else if (i === 0) {
        cost[0][j] = cost[0][j - 1] + c;
      } else if (j === 0) {
        cost[i][0] = cost[i - 1][0] + c;
      } else {
        const best: number = Math.min(cost[i - 1][j - 1], Math.min(cost[i - 1][j], cost[i][j - 1]));
        cost[i][j] = best + c;
      }
    }
  }
  // 路径长度用 |n-m| + 较小长度近似（省一次回溯）
  const pathLen: number = Math.max(n, m);
  return cost[n - 1][m - 1] / pathLen;
}

/** 一次比对的分数明细 */
export class ToneScore {
  /** 音高轮廓（0~100）：DTW 平均代价换算 */
  pitch: number = 0;
  /** 调型（0~100）：12 段走势的相关系数 */
  contour: number = 0;
  /** 节奏（0~100）：时长比的惩罚 */
  rhythm: number = 0;
  /** 综合分（0~100） */
  overall: number = 0;
  /** 参考/模仿的时长，单位 ms */
  refMs: number = 0;
  candMs: number = 0;
  /** 参考/模仿的音高跨度（半音），用来提示题目难度 */
  refRange: number = 0;
  candRange: number = 0;
}

/** 音高跨度：5%~95% 分位差 */
export function pitchRange(track: ToneTrack): number {
  const voiced: number[] = [];
  for (let i = 0; i < track.semitones.length; i++) {
    if (track.semitones[i] !== SILENT) {
      voiced.push(track.semitones[i]);
    }
  }
  if (voiced.length < 4) {
    return 0;
  }
  voiced.sort((a: number, b: number) => a - b);
  const lo: number = voiced[Math.floor(voiced.length * 0.05)];
  const hi: number = voiced[Math.floor(voiced.length * 0.95)];
  return hi - lo;
}

/**
 * 比对参考曲线与模仿曲线。
 * 调用前建议先 trimSilence + normalizeTrack（这里也会再保险一次）。
 */
export function compareTracks(refRaw: ToneTrack, candRaw: ToneTrack): ToneScore {
  const ref: ToneTrack = normalizeTrack(trimSilence(refRaw));
  const cand: ToneTrack = normalizeTrack(trimSilence(candRaw));

  const score: ToneScore = new ToneScore();
  score.refMs = ref.durationMs;
  score.candMs = cand.durationMs;
  score.refRange = pitchRange(ref);
  score.candRange = pitchRange(cand);

  // 质量门：任一侧几乎没有浊音，说明没录上/全是噪声，不参与正常打分
  if (ref.voicedRatio < 0.2 || cand.voicedRatio < 0.2) {
    score.pitch = 0;
    score.contour = 0;
    score.rhythm = 0;
    score.overall = 0;
    return score;
  }

  // 音高：平均代价 0 半音 = 100 分，每差 1 半音扣 12 分
  const cost: number = dtwMeanCost(ref.semitones, cand.semitones);
  score.pitch = Math.max(0, Math.min(100, 100 - cost * 12));

  // 调型：压成 12 段后比走势相关
  const r: number = pearson(shapeOf(ref.semitones), shapeOf(cand.semitones));
  score.contour = Math.max(0, Math.min(100, 50 + 50 * r));

  // 节奏：时长比的惩罚，允许 ±15% 不扣分
  const a: number = Math.max(1, ref.durationMs);
  const b: number = Math.max(1, cand.durationMs);
  const ratio: number = Math.max(a, b) / Math.min(a, b);
  const excess: number = Math.max(0, ratio - 1.15);
  score.rhythm = Math.max(0, Math.min(100, 100 * (1 - excess / 0.85)));

  score.overall = Math.round(
    (score.pitch * 0.6 + score.contour * 0.25 + score.rhythm * 0.15) * 10
  ) / 10;

  // 模仿者一半以上是清音/噪声：再压一次分，避免“瞎念”拿高分
  if (cand.voicedRatio < 0.5) {
    score.overall = Math.min(score.overall, 45);
  }
  return score;
}

/** 一句话听起来像不像：给 UI 用的简短判定（只做提示，不做硬门槛） */
export function verdict(score: ToneScore): string {
  if (score.overall >= 80) {
    return '几乎是原声';
  }
  if (score.overall >= 65) {
    return '调子抓住了';
  }
  if (score.overall >= 45) {
    return '有点像';
  }
  return '完全不像';
}
