import { ConfigurationConstant } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';

const LOG_DOMAIN: number = 0xF01;
const LOG_TAG: string = 'FolioSystemBars';

/**
 * Transparent on purpose. The ArkWeb surface already reserves the system insets
 * (`--safe-area-*`), so letting the page paint underneath the clock is what
 * removes the seam between the status bar and the app's own top bar.
 */
const TRANSPARENT: string = '#00000000';

let mainWindow: window.Window | undefined = undefined;
let lastAppliedTheme: string = '';

/**
 * Resolves the effective theme ('light' | 'dark') from a raw preference and the
 * current system color mode. Only used as the *initial guess* before the web app
 * reports what it actually rendered: with a `system` preference the web decides
 * from `prefers-color-scheme`, which does not necessarily agree with
 * `Configuration.colorMode`.
 */
export function folioResolveTheme(preference: string, systemColorMode: number): string {
  if (preference === 'light' || preference === 'warm') {
    return 'light';
  }
  if (preference === 'dark') {
    return 'dark';
  }
  return systemColorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK ? 'dark' : 'light';
}

/** The Ability is the only owner of the main window, so it hands it over once. */
export function attachSystemBarWindow(target: window.Window): void {
  mainWindow = target;
  lastAppliedTheme = '';
}

export function detachSystemBarWindow(): void {
  mainWindow = undefined;
  lastAppliedTheme = '';
}

/**
 * Normalises any theme token the web app may report into the two values the
 * system bars care about ('warm' is a light reading theme).
 */
export function normalizeFolioTheme(theme: string): string {
  return theme === 'dark' ? 'dark' : 'light';
}

/**
 * Paints both system bars for the given resolved theme. Only the *content*
 * colour differs per theme; the bar backgrounds stay transparent.
 */
export function applySystemBarTheme(resolved: string): void {
  const theme: string = normalizeFolioTheme(resolved);
  if (mainWindow === undefined || theme === lastAppliedTheme) {
    return;
  }
  lastAppliedTheme = theme;
  const contentColor: string = theme === 'dark' ? '#F3F4F6' : '#18181B';
  const properties: window.SystemBarProperties = {
    statusBarColor: TRANSPARENT,
    statusBarContentColor: contentColor,
    navigationBarColor: TRANSPARENT,
    navigationBarContentColor: contentColor
  };
  hilog.info(LOG_DOMAIN, LOG_TAG, `system bars -> ${theme} (${contentColor})`);
  mainWindow.setWindowSystemBarProperties(properties)
    .catch((error: BusinessError) => {
      hilog.warn(LOG_DOMAIN, LOG_TAG, `setWindowSystemBarProperties failed: ${error.code}`);
    });
}
