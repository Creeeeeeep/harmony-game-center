import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';

const DOMAIN: number = 0x0000;
const TAG: string = 'GomokuCenter';
/** 与各页面根容器一致的深色底，用作窗口 / 系统栏背景 */
const WINDOW_BG: string = '#0E1116';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'Ability onCreate');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err && err.code) {
        hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, TAG, 'loadContent succeeded');
      this.applyImmersive(windowStage);
    });
  }

  /**
   * 让窗口与状态栏 / 导航栏都染成页面底色，避免上下出现白色系统栏。
   * 只改颜色、不改布局区域，页面内容仍在安全区内，不会压到摄像头或 Home 条。
   */
  private applyImmersive(windowStage: window.WindowStage): void {
    try {
      const mainWindow: window.Window = windowStage.getMainWindowSync();
      mainWindow.setWindowBackgroundColor(WINDOW_BG);

      const props: window.SystemBarProperties = {
        statusBarColor: WINDOW_BG,
        statusBarContentColor: '#FFFFFF',
        navigationBarColor: WINDOW_BG,
        navigationBarContentColor: '#FFFFFF'
      };
      mainWindow.setWindowSystemBarProperties(props).catch((e: BusinessError) => {
        hilog.warn(DOMAIN, TAG, 'setWindowSystemBarProperties failed: %{public}s', JSON.stringify(e));
      });

      // 状态栏 / 导航栏保持可见（有图标与手势条），只是配色与页面一致
      mainWindow.setWindowSystemBarEnable(['status', 'navigation']).catch((e: BusinessError) => {
        hilog.warn(DOMAIN, TAG, 'setWindowSystemBarEnable failed: %{public}s', JSON.stringify(e));
      });
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'applyImmersive failed: %{public}s', JSON.stringify(e));
    }
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(DOMAIN, TAG, 'Ability onForeground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, TAG, 'Ability onBackground');
  }
}
