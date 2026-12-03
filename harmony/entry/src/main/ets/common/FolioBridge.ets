import { pasteboard } from '@kit.BasicServicesKit';
import { vibrator } from '@kit.SensorServiceKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { applySystemBarTheme, normalizeFolioTheme } from './FolioSystemBars';

const LOG_DOMAIN: number = 0xF01;
const LOG_TAG: string = 'FolioBridge';

/**
 * AppStorage keys shared between the native shell and the ArkWeb runtime.
 */
export class FolioKeys {
  static readonly THEME_PREFERENCE: string = 'folioThemePreference';
  static readonly RESOLVED_THEME: string = 'folioResolvedTheme';
  static readonly FONT_SIZE: string = 'folioFontSize';
  static readonly SAFE_AREA_TOP: string = 'folioSafeAreaTopVp';
  static readonly SAFE_AREA_BOTTOM: string = 'folioSafeAreaBottomVp';
  static readonly WEB_READY: string = 'folioWebReady';
  static readonly WEB_CAN_GO_BACK: string = 'folioWebCanGoBack';
}

/**
 * The object injected into ArkWeb via registerJavaScriptProxy and exposed to the
 * React runtime as window.FolioNative. Every method here is intentionally
 * synchronous with a primitive return value to stay within the JavaScriptProxy
 * marshalling contract (string / number / boolean / simple arrays).
 */
export class FolioNativeBridge {
  private onBackRequest: () => void;
  private onCloseRequest: () => void;
  private abilityContext: common.UIAbilityContext | undefined = undefined;

  constructor(onBackRequest: () => void, onCloseRequest: () => void) {
    this.onBackRequest = onBackRequest;
    this.onCloseRequest = onCloseRequest;
  }

  /** Supplies the UIAbilityContext required by the document picker. */
  bindContext(context: common.UIAbilityContext | undefined): void {
    this.abilityContext = context;
  }

  /** Returns a fixed capability token so the web runtime can detect the native shell. */
  handshake(): string {
    return 'folio-harmony-1';
  }

  /** Returns the resolved theme currently used by the native shell. */
  getTheme(): string {
    const value: string | undefined = AppStorage.get<string>(FolioKeys.RESOLVED_THEME);
    return value ?? 'light';
  }

  /** Returns the raw preference: light | dark | system. */
  getThemePreference(): string {
    const value: string | undefined = AppStorage.get<string>(FolioKeys.THEME_PREFERENCE);
    return value ?? 'system';
  }

  /** Persists a theme preference. Painting is driven by setResolvedTheme. */
  setThemePreference(preference: string): boolean {
    const normalized: string = preference === 'light' || preference === 'dark'
      || preference === 'system' || preference === 'warm'
      ? preference
      : 'system';
    AppStorage.setOrCreate<string>(FolioKeys.THEME_PREFERENCE, normalized);
    return true;
  }

  /**
   * Mirrors the theme the web app actually rendered (its `data-theme`).
   *
   * The preference alone is not enough: for a `system` preference the web
   * resolves light/dark from `prefers-color-scheme`, which does not have to
   * agree with the Ability's `Configuration.colorMode`. Guessing here is how an
   * opaque dark status bar ended up above a light page.
   */
  setResolvedTheme(theme: string): boolean {
    const resolved: string = normalizeFolioTheme(theme);
    AppStorage.setOrCreate<string>(FolioKeys.RESOLVED_THEME, resolved);
    applySystemBarTheme(resolved);
    return true;
  }

  /** Returns the display font size in px. */
  getFontSize(): number {
    const value: number | undefined = AppStorage.get<number>(FolioKeys.FONT_SIZE);
    return value ?? 16;
  }

  /** Persists the display font size. */
  setFontSize(size: number): boolean {
    if (size >= 14 && size <= 22) {
      AppStorage.setOrCreate<number>(FolioKeys.FONT_SIZE, size);
      return true;
    }
    return false;
  }

  /** Returns top safe-area inset in vp. */
  getSafeAreaTop(): number {
    const value: number | undefined = AppStorage.get<number>(FolioKeys.SAFE_AREA_TOP);
    return value ?? 0;
  }

  /** Returns bottom safe-area inset in vp. */
  getSafeAreaBottom(): number {
    const value: number | undefined = AppStorage.get<number>(FolioKeys.SAFE_AREA_BOTTOM);
    return value ?? 0;
  }

  /** Copies text to the system clipboard. */
  copyToClipboard(text: string): boolean {
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setData(data);
      return true;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.error(LOG_DOMAIN, LOG_TAG, `copyToClipboard failed: ${err.code} ${err.message}`);
      return false;
    }
  }

  /** Triggers a short haptic tick for key interactions. */
  hapticTick(): void {
    try {
      vibrator.startVibration({
        type: 'time',
        duration: 8
      }, {
        id: 0,
        usage: 'unknown'
      }).catch(() => {
        // Haptics are best-effort; ignore rejections.
      });
    } catch (error) {
      // Haptics are best-effort; never surface a failure to the web app.
      const err: BusinessError = error as BusinessError;
      hilog.warn(LOG_DOMAIN, LOG_TAG, `hapticTick skipped: ${err.code}`);
    }
  }

  /** Notifies the shell that the web app has finished booting. */
  notifyReady(): void {
    AppStorage.setOrCreate<boolean>(FolioKeys.WEB_READY, true);
  }

  /** Web → native back intent. The shell decides whether to go back or exit. */
  requestBack(): void {
    this.onBackRequest();
  }

  /** Web → native close/app-exit intent. */
  requestClose(): void {
    this.onCloseRequest();
  }

  /**
   * Reports whether the web app currently has in-app history to pop.
   * Called by the shell on a hardware/system back event.
   */
  reportCanGoBack(canGoBack: boolean): void {
    AppStorage.setOrCreate<boolean>(FolioKeys.WEB_CAN_GO_BACK, canGoBack);
  }

  /**
   * Saves a text payload through the HarmonyOS document picker (native file
   * manager). Registered as an async proxy method; resolves to 'ok' or an
   * error marker string so the web side does not need Promise marshalling of
   * complex values.
   *
   * @param fileName suggested file name, including extension
   * @param content text content to write
   * @param format one of 'json' | 'markdown' | 'attachment'
   */
  async saveTextFile(fileName: string, content: string, format: string): Promise<string> {
    if (this.abilityContext === undefined) {
      return 'error:no-context';
    }
    try {
      const suffix: string = format === 'markdown' ? '.md'
        : format === 'attachment' ? '.txt'
          : '.json';
      const displayName: string = fileName.length > 0 ? fileName : `folio-export${suffix}`;
      const saveOptions: picker.DocumentSaveOptions = {
        newFileNames: [displayName],
        fileSuffixChoices: [suffix]
      };
      const documentPicker = new picker.DocumentViewPicker(this.abilityContext);
      const uris: Array<string> = await documentPicker.save(saveOptions);
      if (uris.length === 0) {
        return 'cancelled';
      }
      const uri: string = uris[0];
      const mode: number = fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC;
      const file: fileIo.File = await fileIo.open(uri, mode);
      try {
        await fileIo.write(file.fd, content);
      } finally {
        fileIo.closeSync(file);
      }
      return 'ok';
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.error(LOG_DOMAIN, LOG_TAG, `saveTextFile failed: ${err.code} ${err.message}`);
      return `error:${err.code}`;
    }
  }
}
