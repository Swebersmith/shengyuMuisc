import { Configuration, ConfigurationConstant, UIAbility } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  normalizeThemePreference,
  resolveIsDark,
  ThemePreference
} from '../ui/AppTheme';

interface StoredThemePrefs {
  themeMode?: string;
}

export default class EntryAbility extends UIAbility {
  private mainWindow?: window.Window;

  private readSavedThemePreference(): ThemePreference {
    try {
      const store = preferences.getPreferencesSync(this.context, { name: 'sound_isle' });
      const raw = store.getSync('library', '{}') as string;
      const parsed = JSON.parse(raw) as StoredThemePrefs;
      return normalizeThemePreference(parsed?.themeMode);
    } catch (_) {
      return 'system';
    }
  }

  private applySystemBarForTheme(isDark: boolean): void {
    if (!this.mainWindow) {
      return;
    }
    const contentColor = isDark ? '#F2F7F4' : '#111C16';
    this.mainWindow.setWindowSystemBarProperties({
      statusBarColor: '#00000000',
      statusBarContentColor: contentColor,
      navigationBarColor: '#00000000',
      navigationBarContentColor: contentColor
    }).catch(() => hilog.warn(0x0210, 'SoundIsle', 'Could not update system bar properties'));
  }

  onCreate(): void {
    const pref = this.readSavedThemePreference();
    const sysDark = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    const isDark = resolveIsDark(pref, sysDark);
    AppStorage.setOrCreate<boolean>('systemIsDark', sysDark);
    AppStorage.setOrCreate<string>('themePreference', pref);
    AppStorage.setOrCreate<boolean>('isDarkTheme', isDark);
    try {
      const appCtx = this.context.getApplicationContext();
      if (pref === 'light') {
        appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
      } else if (pref === 'dark') {
        appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      } else {
        appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
      }
    } catch (_) {
      hilog.warn(0x0210, 'SoundIsle', 'Could not set the app color mode');
    }
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    const pref = normalizeThemePreference(AppStorage.get<string>('themePreference'));
    if (pref === 'system' && newConfig.colorMode !== undefined) {
      const sysDark = newConfig.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      AppStorage.setOrCreate<boolean>('systemIsDark', sysDark);
      AppStorage.setOrCreate<boolean>('isDarkTheme', sysDark);
      this.applySystemBarForTheme(sysDark);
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

      const isDark = AppStorage.get<boolean>('isDarkTheme') ?? true;
      this.applySystemBarForTheme(isDark);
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
