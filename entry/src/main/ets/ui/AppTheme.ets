import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';

export type ThemePreference = 'system' | 'light' | 'dark';

export interface ThemePalette {
  isDark: boolean;
  bg: string;
  bgGradTop: string;
  bgGradTopQq: string;
  bgGradMid: string;
  bgGradBottom: string;
  surface: string;
  surfaceAlt: string;
  surfaceInset: string;
  surfaceSubtle: string;
  sheetBg: string;
  cardBg: string;
  line: string;
  divider: string;
  text: string;
  textSecondary: string;
  muted: string;
  accent: string;
  qqAccent: string;
  onAccent: string;
  accentSoftBg: string;
  scrim: string;
  headerBtnBg: string;
  headerPillBg: string;
  headerGrad0: string;
  headerGrad1: string;
  headerGrad2: string;
  headerGrad3: string;
  dockGlassTint: string;
  searchBarTint: string;
  inputBg: string;
  closeBtnBg: string;
  warnText: string;
  errorText: string;
  borderSubtle: string;
  shadowColor: string;
  sheetTopFade0: string;
  sheetTopFade1: string;
}

export const DARK_THEME: ThemePalette = {
  isDark: true,
  bg: '#0E1411',
  bgGradTop: '#1B332A',
  bgGradTopQq: '#163333',
  bgGradMid: '#0E1411',
  bgGradBottom: '#0C120F',
  surface: '#18221D',
  surfaceAlt: '#213028',
  surfaceInset: '#121B17',
  surfaceSubtle: '#141D18',
  sheetBg: '#F21C2220',
  cardBg: '#1B2520',
  line: '#26362E',
  divider: '#16FFFFFF',
  text: '#F1F7F3',
  textSecondary: '#D4E2D9',
  muted: '#9FB0A6',
  accent: '#A9EFAD',
  qqAccent: '#9EE8E5',
  onAccent: '#0E1F15',
  accentSoftBg: '#20A9EFAD',
  scrim: '#7A060A08',
  headerBtnBg: '#4D1A2821',
  headerPillBg: '#8C18221D',
  headerGrad0: '#C80E1411',
  headerGrad1: '#880E1411',
  headerGrad2: '#220E1411',
  headerGrad3: '#000E1411',
  dockGlassTint: '#5C222524',
  searchBarTint: '#7A18251F',
  inputBg: '#202B25',
  closeBtnBg: '#28FFFFFF',
  warnText: '#FFD2A9',
  errorText: '#FF9C9C',
  borderSubtle: '#22FFFFFF',
  shadowColor: '#40020805',
  sheetTopFade0: '#D8161C19',
  sheetTopFade1: '#00161C19'
};

export const LIGHT_THEME: ThemePalette = {
  isDark: false,
  bg: '#F4F7F5',
  bgGradTop: '#DFF1E5',
  bgGradTopQq: '#DCF0F0',
  bgGradMid: '#F4F7F5',
  bgGradBottom: '#EEF3F0',
  surface: '#FFFFFF',
  surfaceAlt: '#E7F0EA',
  surfaceInset: '#EDF3EF',
  surfaceSubtle: '#EAF1EC',
  sheetBg: '#F7F8FBF9',
  cardBg: '#F1F6F3',
  line: '#DCE6DF',
  divider: '#14000000',
  text: '#111C16',
  textSecondary: '#35483E',
  muted: '#64766C',
  accent: '#1E8E52',
  qqAccent: '#138286',
  onAccent: '#FFFFFF',
  accentSoftBg: '#1C1E8E52',
  scrim: '#5809120E',
  headerBtnBg: '#CCFFFFFF',
  headerPillBg: '#DDE7EFEA',
  headerGrad0: '#E8F4F7F5',
  headerGrad1: '#B8F4F7F5',
  headerGrad2: '#40F4F7F5',
  headerGrad3: '#00F4F7F5',
  dockGlassTint: '#CCFFFFFF',
  searchBarTint: '#DCFFFFFF',
  inputBg: '#EBF1ED',
  closeBtnBg: '#14000000',
  warnText: '#B85D14',
  errorText: '#C93746',
  borderSubtle: '#16111C16',
  shadowColor: '#1E0A1610',
  sheetTopFade0: '#D8F8FBF9',
  sheetTopFade1: '#00F8FBF9'
};

export function normalizeThemePreference(raw: string | undefined): ThemePreference {
  if (raw === 'light' || raw === 'dark' || raw === 'system') {
    return raw;
  }
  return 'system';
}

export function resolveIsDark(pref: ThemePreference, systemIsDark: boolean): boolean {
  if (pref === 'light') {
    return false;
  }
  if (pref === 'dark') {
    return true;
  }
  return systemIsDark;
}

export function getAppTheme(isDark: boolean): ThemePalette {
  return isDark ? DARK_THEME : LIGHT_THEME;
}

export function themeModeLabel(pref: ThemePreference): string {
  if (pref === 'light') {
    return '浅色模式';
  }
  if (pref === 'dark') {
    return '深色模式';
  }
  return '跟随系统';
}

export function syncWindowStatusBarColor(context: common.UIAbilityContext, lightIcons: boolean): void {
  const contentColor = lightIcons ? '#F2F7F4' : '#111C16';
  window.getLastWindow(context).then((win) => {
    win.setWindowSystemBarProperties({
      statusBarColor: '#00000000',
      statusBarContentColor: contentColor,
      navigationBarColor: '#00000000',
      navigationBarContentColor: contentColor
    }).catch(() => {});
  }).catch(() => {});
}

export function applyAppThemePreference(
  context: common.UIAbilityContext,
  pref: ThemePreference,
  systemIsDark: boolean
): boolean {
  const isDark = resolveIsDark(pref, systemIsDark);
  AppStorage.setOrCreate<string>('themePreference', pref);
  AppStorage.setOrCreate<boolean>('isDarkTheme', isDark);
  try {
    const appCtx = context.getApplicationContext();
    if (pref === 'light') {
      appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    } else if (pref === 'dark') {
      appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    } else {
      appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    }
  } catch (_) {
    // Ignore color mode override errors on unsupported environments.
  }
  syncWindowStatusBarColor(context, isDark);
  return isDark;
}
