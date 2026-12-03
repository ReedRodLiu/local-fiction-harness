import { UIAbility, AbilityConstant, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { FolioKeys } from '../common/FolioBridge';
import {
  applySystemBarTheme,
  attachSystemBarWindow,
  detachSystemBarWindow
} from '../common/FolioSystemBars';

const LOG_DOMAIN: number = 0xF01;
const LOG_TAG: string = 'EntryAbility';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.initializePersistentState();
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

  private initializePersistentState(): void {
    PersistentStorage.persistProp<string>(FolioKeys.THEME_PREFERENCE, 'system');
    // The web app owns the theme; this is only the last value it reported, used
    // to paint the splash and bars correctly before the page has booted. Native
    // never derives the theme from the system mode — `Configuration.colorMode`
    // and the bundle's `prefers-color-scheme` do not always agree, and guessing
    // from the former is what put a dark status bar over a light page.
    PersistentStorage.persistProp<string>(FolioKeys.RESOLVED_THEME, 'light');
    PersistentStorage.persistProp<number>(FolioKeys.FONT_SIZE, 16);
    AppStorage.setOrCreate<number>(FolioKeys.SAFE_AREA_TOP, 0);
    AppStorage.setOrCreate<number>(FolioKeys.SAFE_AREA_BOTTOM, 0);
    AppStorage.setOrCreate<boolean>(FolioKeys.WEB_READY, false);
    AppStorage.setOrCreate<boolean>(FolioKeys.WEB_CAN_GO_BACK, false);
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
   * UIContext. With transparent bars the page has to reserve these itself.
   */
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
