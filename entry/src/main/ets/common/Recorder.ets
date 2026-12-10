import { audio } from '@kit.AudioKit';
import { BusinessError } from '@kit.BasicServicesKit';

/** 录音采样率：16 kHz 足够做人声基频分析 */
export const RECORD_SAMPLE_RATE: number = 16000;

/**
 * 麦克风录音与回放。
 * 只负责采集原始 PCM（16 kHz / 单声道 / S16LE），分析交给 ToneMatch。
 */
export class Recorder {
  private capturer: audio.AudioCapturer | undefined = undefined;
  private samples: number[] = [];
  private recording: boolean = false;

  isRecording(): boolean {
    return this.recording;
  }

  sampleCount(): number {
    return this.samples.length;
  }

  durationMs(): number {
    return Math.round((this.samples.length * 1000) / RECORD_SAMPLE_RATE);
  }

  /** 开始录音；失败返回 false（通常是没给麦克风权限） */
  async start(): Promise<boolean> {
    if (this.recording) {
      return true;
    }
    this.samples = [];
    const options: audio.AudioCapturerOptions = {
      streamInfo: {
        samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
        channels: audio.AudioChannel.CHANNEL_1,
        sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
        encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
      },
      capturerInfo: {
        source: audio.SourceType.SOURCE_TYPE_VOICE_RECOGNITION,
        capturerFlags: 0
      }
    };
    try {
      const cap: audio.AudioCapturer = await audio.createAudioCapturer(options);
      this.capturer = cap;
      cap.on('readData', (buffer: ArrayBuffer) => {
        if (!this.recording) {
          return;
        }
        const view: Int16Array = new Int16Array(buffer);
        for (let i = 0; i < view.length; i++) {
          this.samples.push(view[i]);
        }
      });
      await cap.start();
      this.recording = true;
      return true;
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      console.error(`Recorder.start failed: ${e.code} ${e.message}`);
      this.capturer = undefined;
      this.recording = false;
      return false;
    }
  }

  /** 停止录音，返回采集到的 int16 采样 */
  async stop(): Promise<number[]> {
    this.recording = false;
    const cap: audio.AudioCapturer | undefined = this.capturer;
    this.capturer = undefined;
    if (cap !== undefined) {
      try {
        cap.off('readData');
        await cap.stop();
        await cap.release();
      } catch (err) {
        const e: BusinessError = err as BusinessError;
        console.error(`Recorder.stop failed: ${e.code} ${e.message}`);
      }
    }
    return this.samples;
  }

  /** int16 → -1~1 的浮点，供基频分析 */
  static toFloat(samples: number[]): number[] {
    const out: number[] = [];
    for (let i = 0; i < samples.length; i++) {
      out.push(samples[i] / 32768);
    }
    return out;
  }

  /** 回放一段 int16 采样（创建临时 AudioRenderer，播完释放） */
  static async play(samples: number[]): Promise<void> {
    if (samples.length === 0) {
      return;
    }
    const options: audio.AudioRendererOptions = {
      streamInfo: {
        samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
        channels: audio.AudioChannel.CHANNEL_1,
        sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
        encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
      },
      rendererInfo: {
        content: audio.ContentType.CONTENT_TYPE_SPEECH,
        usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
        rendererFlags: 0
      }
    };
    let renderer: audio.AudioRenderer | undefined = undefined;
    try {
      renderer = await audio.createAudioRenderer(options);
      await renderer.start();
      const chunk: number = 1600;
      for (let from = 0; from < samples.length; from += chunk) {
        const to: number = Math.min(from + chunk, samples.length);
        const buf: ArrayBuffer = new ArrayBuffer((to - from) * 2);
        const view: Int16Array = new Int16Array(buf);
        for (let i = from; i < to; i++) {
          view[i - from] = samples[i];
        }
        await renderer.write(buf);
      }
      await renderer.stop();
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      console.error(`Recorder.play failed: ${e.code} ${e.message}`);
    } finally {
      if (renderer !== undefined) {
        try {
          await renderer.release();
        } catch (err) {
          const e: BusinessError = err as BusinessError;
          console.error(`Recorder release failed: ${e.code} ${e.message}`);
        }
      }
    }
  }
}
