import { media } from '@kit.MediaKit';
import { audio } from '@kit.AudioKit';
import { common } from '@kit.AbilityKit';
import { resourceManager } from '@kit.LocalizationKit';

/**
 * 极简音效播放器：用 SoundPool 播放 rawfile 里的短音效。
 * 初始化失败（比如没有音频设备）时静默降级，不影响游戏本身。
 *
 * 整个应用只保留一个实例（见 getSfx）：SoundPool 建一次、七个 wav 只加载一次，
 * 页面切换不再各自 new 一份。页面用 init/release 成对引用计数，最后一个页面
 * 退出时才真正释放。
 */
export class Sfx {
  private pool: media.SoundPool | undefined = undefined;
  private ids: Map<string, number> = new Map<string, number>();
  private ready: boolean = false;
  private failed: boolean = false;
  private refs: number = 0;

  async init(context: common.UIAbilityContext): Promise<void> {
    this.refs += 1;
    if (this.ready || this.failed) {
      return;
    }
    try {
      const info: audio.AudioRendererInfo = {
        usage: audio.StreamUsage.STREAM_USAGE_GAME,
        rendererFlags: 0
      };
      const pool: media.SoundPool = await media.createSoundPool(6, info);
      // 先创建再赋值，避免并发初始化时拿到半个对象
      const names: string[] = ['place', 'flip', 'win', 'candy', 'fire', 'click', 'fail'];
      for (let i = 0; i < names.length; i++) {
        const name: string = names[i];
        const fd: resourceManager.RawFileDescriptor = await context.resourceManager.getRawFd(`${name}.wav`);
        const id: number = await pool.load(fd.fd, fd.offset, fd.length);
        this.ids.set(name, id);
        await context.resourceManager.closeRawFd(`${name}.wav`);
      }
      this.pool = pool;
      this.ready = true;
    } catch (err) {
      this.failed = true;
      console.warn(`[Sfx] 初始化失败，静音继续: ${JSON.stringify(err)}`);
    }
  }

  /**
   * 页面退出时调用；引用计数归零才真正释放 SoundPool。
   * 用引用计数是为了避免「新页面 aboutToAppear 已 init、旧页面 aboutToDisappear 才 release」
   * 这种先后顺序把正在用的池子关掉。
   */
  release(): void {
    this.refs = this.refs > 0 ? this.refs - 1 : 0;
    if (this.refs > 0) {
      return;
    }
    const pool: media.SoundPool | undefined = this.pool;
    this.pool = undefined;
    this.ready = false;
    this.failed = false;
    this.ids.clear();
    if (pool !== undefined) {
      pool.release().catch((err: Object) => {
        console.warn(`[Sfx] 释放失败: ${JSON.stringify(err)}`);
      });
    }
  }

  play(name: string): void {
    if (!this.ready || this.pool === undefined) {
      return;
    }
    const id: number | undefined = this.ids.get(name);
    if (id === undefined) {
      return;
    }
    this.pool.play(id).catch((err: Object) => {
      console.warn(`[Sfx] 播放 ${name} 失败: ${JSON.stringify(err)}`);
    });
  }

  /** 按钮/菜单点击音，页面里统一调这个 */
  tap(): void {
    this.play('click');
  }
}

let shared: Sfx | undefined = undefined;

/** 全局共享的音效播放器：SoundPool 只建一次，七个页面共用 */
export function getSfx(): Sfx {
  if (shared === undefined) {
    shared = new Sfx();
  }
  return shared;
}
