import { UIAbility, AbilityConstant, Configuration, ConfigurationConstant, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { FolioKeys } from '../common/FolioBridge';
import {
  applySystemBarTheme,
  attachSystemBarWindow,
  detachSystemBarWindow,
  folioResolveTheme
} from '../common/FolioSystemBars';

const LOG_DOMAIN: number = 0xF01;
const LOG_TAG: string = 'EntryAbility';

export default class EntryAbility extends UIAbility {
  private cachedSystemColorMode: number = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.initializePersistentState();
    const config: Configuration = this.context.config;
    this.cachedSystemColorMode = config.colorMode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    this.reconcileTheme();
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    try {
      const mainWindow: window.Window = windowStage.getMainWindowSync();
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

  onWindowStageDestroy(): void {
    detachSystemBarWindow();
  }

  /** Follows live system theme changes while the preference is `system`. */
  onConfigurationUpdate(newConfig: Configuration): void {
    const nextMode: number = newConfig.colorMode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    if (nextMode === this.cachedSystemColorMode) {
      return;
    }
    this.cachedSystemColorMode = nextMode;
    this.reconcileTheme();
  }

  private initializePersistentState(): void {
    PersistentStorage.persistProp<string>(FolioKeys.THEME_PREFERENCE, 'system');
    // Last theme the app actually rendered. Restored on a cold start so the
    // splash and the bars are painted correctly before the page boots.
    PersistentStorage.persistProp<string>(FolioKeys.RESOLVED_THEME, 'light');
    PersistentStorage.persistProp<number>(FolioKeys.FONT_SIZE, 16);
    AppStorage.setOrCreate<number>(FolioKeys.SAFE_AREA_TOP, 0);
    AppStorage.setOrCreate<number>(FolioKeys.SAFE_AREA_BOTTOM, 0);
    AppStorage.setOrCreate<boolean>(FolioKeys.WEB_READY, false);
    AppStorage.setOrCreate<boolean>(FolioKeys.WEB_CAN_GO_BACK, false);
  }

  /**
   * Resolves light/dark from the preference (plus the system mode for
   * `system`) and publishes it.
   *
   * The web view runs with `darkMode(WebDarkMode.Auto)`, so the page sees the
   * same system setting this reads; the page still reports its own theme through
   * `setResolvedTheme`, which overrides this whenever the two could disagree.
   */
  private reconcileTheme(): void {
    const preference: string = AppStorage.get<string>(FolioKeys.THEME_PREFERENCE) ?? 'system';
    const resolved: string = folioResolveTheme(preference, this.cachedSystemColorMode);
    AppStorage.setOrCreate<string>(FolioKeys.RESOLVED_THEME, resolved);
    applySystemBarTheme(resolved);
  }

  /**
   * Configures a true edge-to-edge layout: the window lays out under the system
   * bars and both bars are painted transparent, so the page canvas (and the top
   * bar the web app reserves via `--safe-area-inset-top`) shows through.
   *
   * The bar properties must be applied *after* the full-screen layout settles:
   * applying them first lets the layout change repaint the bars back to opaque.
   */
  private configureImmersiveWindow(mainWindow: window.Window): void {
    attachSystemBarWindow(mainWindow);
    mainWindow.setWindowLayoutFullScreen(true)
      .then(() => {
        hilog.info(LOG_DOMAIN, LOG_TAG, 'Immersive layout enabled');
        const resolved: string = AppStorage.get<string>(FolioKeys.RESOLVED_THEME) ?? 'light';
        applySystemBarTheme(resolved);
      })
      .catch((error: BusinessError) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, `setWindowLayoutFullScreen failed: ${error.code}`);
      });
    mainWindow.setWindowSystemBarEnable(['status', 'navigation'])
      .catch((error: BusinessError) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, `setWindowSystemBarEnable failed: ${error.code}`);
      });
  }

  /**
   * Reads the system avoid areas in px; the page converts them to vp via
   * UIContext. With transparent bars the page has to reserve these itself — and
   * on gesture navigation the status bar area alone is not enough: the home
   * indicator lives in its own avoid area, which reports zero for TYPE_SYSTEM.
   */
  private readSafeArea(mainWindow: window.Window): void {
    try {
      const statusArea: window.AvoidArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const cutoutArea: window.AvoidArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      const indicatorArea: window.AvoidArea =
        mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const topPx: number = Math.max(statusArea.topRect.height, cutoutArea.topRect.height);
      const bottomPx: number = Math.max(statusArea.bottomRect.height, indicatorArea.bottomRect.height);
      AppStorage.setOrCreate<number>(FolioKeys.SAFE_AREA_TOP, topPx);
      AppStorage.setOrCreate<number>(FolioKeys.SAFE_AREA_BOTTOM, bottomPx);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.warn(LOG_DOMAIN, LOG_TAG, `readSafeArea failed: ${err.code}`);
    }
  }
}
