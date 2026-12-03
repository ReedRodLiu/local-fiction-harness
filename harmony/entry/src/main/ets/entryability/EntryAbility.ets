import { UIAbility, AbilityConstant, Configuration, ConfigurationConstant, Want, common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { FolioKeys } from '../common/FolioBridge';

const LOG_DOMAIN: number = 0xF01;
const LOG_TAG: string = 'EntryAbility';

/**
 * Resolves the effective theme ('light' | 'dark') from a raw preference and the
 * current system color mode. Kept as a pure function so both the Ability and the
 * page can share identical logic.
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

export default class EntryAbility extends UIAbility {
  private cachedSystemColorMode: number = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
  private mainWindow: window.Window | undefined = undefined;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.initializePersistentState();
    const context: common.UIAbilityContext = this.context;
    const config: Configuration = context.config;
    this.cachedSystemColorMode = config.colorMode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    this.applyResolvedTheme();
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    try {
      const mainWindow: window.Window = windowStage.getMainWindowSync();
      this.mainWindow = mainWindow;
      this.configureImmersiveWindow(mainWindow);
      this.readSafeArea(mainWindow);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.error(LOG_DOMAIN, LOG_TAG, `window setup failed: ${err.code}`);
    }
    windowStage.loadContent('pages/Index')
      .catch((error: BusinessError) => {
        hilog.error(LOG_DOMAIN, LOG_TAG, `loadContent failed: ${error.code} ${error.message}`);
      });
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    const nextMode: number = newConfig.colorMode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    if (nextMode !== this.cachedSystemColorMode) {
      this.cachedSystemColorMode = nextMode;
      this.applyResolvedTheme();
    }
  }

  onWindowStageDestroy(): void {
    this.mainWindow = undefined;
  }

  private initializePersistentState(): void {
    PersistentStorage.persistProp<string>(FolioKeys.THEME_PREFERENCE, 'system');
    PersistentStorage.persistProp<number>(FolioKeys.FONT_SIZE, 16);
    AppStorage.setOrCreate<string>(FolioKeys.RESOLVED_THEME, 'light');
    AppStorage.setOrCreate<number>(FolioKeys.SAFE_AREA_TOP, 0);
    AppStorage.setOrCreate<number>(FolioKeys.SAFE_AREA_BOTTOM, 0);
    AppStorage.setOrCreate<boolean>(FolioKeys.WEB_READY, false);
    AppStorage.setOrCreate<boolean>(FolioKeys.WEB_CAN_GO_BACK, false);
  }

  /** Re-resolves light/dark whenever the preference or system mode changes. */
  private applyResolvedTheme(): void {
    const preference: string = AppStorage.get<string>(FolioKeys.THEME_PREFERENCE) ?? 'system';
    const resolved: string = folioResolveTheme(preference, this.cachedSystemColorMode);
    AppStorage.setOrCreate<string>(FolioKeys.RESOLVED_THEME, resolved);
    this.applySystemBarColors(resolved);
  }

  /** Configures a true edge-to-edge layout while keeping system bars legible. */
  private configureImmersiveWindow(mainWindow: window.Window): void {
    mainWindow.setWindowLayoutFullScreen(true)
      .then(() => {
        hilog.info(LOG_DOMAIN, LOG_TAG, 'Immersive layout enabled');
      })
      .catch((error: BusinessError) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, `setWindowLayoutFullScreen failed: ${error.code}`);
      });
    mainWindow.setWindowSystemBarEnable(['status', 'navigation'])
      .catch((error: BusinessError) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, `setWindowSystemBarEnable failed: ${error.code}`);
      });
    const resolved: string = AppStorage.get<string>(FolioKeys.RESOLVED_THEME) ?? 'light';
    this.applySystemBarColorsOn(resolved, mainWindow);
  }

  private applySystemBarColors(resolved: string): void {
    if (this.mainWindow !== undefined) {
      this.applySystemBarColorsOn(resolved, this.mainWindow);
    }
  }

  private applySystemBarColorsOn(resolved: string, mainWindow: window.Window): void {
    const isDark: boolean = resolved === 'dark';
    const barColor: string = isDark ? '#131416' : '#FFFFFF';
    const contentColor: string = isDark ? '#F3F4F6' : '#18181B';
    const properties: window.SystemBarProperties = {
      statusBarColor: barColor,
      statusBarContentColor: contentColor,
      navigationBarColor: barColor,
      navigationBarContentColor: contentColor
    };
    mainWindow.setWindowSystemBarProperties(properties)
      .catch((error: BusinessError) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, `setWindowSystemBarProperties failed: ${error.code}`);
      });
    // Window background follows the page canvas (see Index.canvasColor), so no
    // separate setWindowBackgroundColor call is needed here.
  }

  /** Reads the system avoid areas in px; the page converts them to vp via UIContext. */
  private readSafeArea(mainWindow: window.Window): void {
    try {
      const topArea: window.AvoidArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const cutoutArea: window.AvoidArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      const topPx: number = Math.max(topArea.topRect.height, cutoutArea.topRect.height);
      const bottomPx: number = topArea.bottomRect.height;
      AppStorage.setOrCreate<number>(FolioKeys.SAFE_AREA_TOP, topPx);
      AppStorage.setOrCreate<number>(FolioKeys.SAFE_AREA_BOTTOM, bottomPx);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.warn(LOG_DOMAIN, LOG_TAG, `readSafeArea failed: ${err.code}`);
    }
  }
}
