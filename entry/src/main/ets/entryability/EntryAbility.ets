import { ConfigurationConstant, UIAbility } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

export default class EntryAbility extends UIAbility {
  private mainWindow?: window.Window;

  onCreate(): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    } catch (_) {
      hilog.warn(0x0210, 'SoundIsle', 'Could not set the app color mode');
    }
  }

  onWindowStageCreate(stage: window.WindowStage): void {
    stage.getMainWindow().then((mainWindow) => {
      this.mainWindow = mainWindow;
      const syncAvoidAreas = (): void => {
        try {
          const uiContext = mainWindow.getUIContext();
          const sysArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
          const navArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
          const statusTop = uiContext.px2vp(sysArea.topRect.height);
          const navBottom = uiContext.px2vp(navArea.bottomRect.height);
          AppStorage.setOrCreate<number>('statusBarHeight', statusTop > 0 ? statusTop : 36);
          AppStorage.setOrCreate<number>('navIndicatorHeight', navBottom > 0 ? navBottom : 20);
        } catch (_) {
          AppStorage.setOrCreate<number>('statusBarHeight', 36);
          AppStorage.setOrCreate<number>('navIndicatorHeight', 20);
        }
      };

      mainWindow.setWindowLayoutFullScreen(true).then(() => {
        syncAvoidAreas();
      }).catch(() => hilog.warn(0x0210, 'SoundIsle', 'Could not enable full-screen layout'));

      mainWindow.on('avoidAreaChange', () => {
        syncAvoidAreas();
      });

      return mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        statusBarContentColor: '#F2F7F4',
        navigationBarColor: '#00000000',
        navigationBarContentColor: '#F2F7F4'
      });
    }).catch(() => hilog.warn(0x0210, 'SoundIsle', 'Could not set system bar properties'));

    stage.loadContent('pages/Index', (error) => {
      if (error.code) {
        hilog.error(0x0210, 'SoundIsle', 'Failed to load the home page: %{public}d', error.code);
      } else if (this.mainWindow) {
        try {
          const uiContext = this.mainWindow.getUIContext();
          const sysArea = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
          const navArea = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
          AppStorage.setOrCreate<number>('statusBarHeight',
            sysArea.topRect.height > 0 ? uiContext.px2vp(sysArea.topRect.height) : 36);
          AppStorage.setOrCreate<number>('navIndicatorHeight',
            navArea.bottomRect.height > 0 ? uiContext.px2vp(navArea.bottomRect.height) : 20);
        } catch (_) {
          AppStorage.setOrCreate<number>('statusBarHeight', 36);
          AppStorage.setOrCreate<number>('navIndicatorHeight', 20);
        }
      }
    });
  }

  onWindowStageDestroy(): void {
    try {
      this.mainWindow?.off('avoidAreaChange');
    } catch (_) {
      // Ignore cleanup failures during destroy.
    }
    this.mainWindow = undefined;
  }
}
