import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  FolioNativeBridge,
  FolioKeys
} from '../common/FolioBridge';

const LOG_DOMAIN: number = 0xF01;
const LOG_TAG: string = 'Index';

const WEB_URL: string = 'resource://rawfile/index.html';

const BRIDGE_METHODS: Array<string> = [
  'handshake',
  'getTheme',
  'getThemePreference',
  'setThemePreference',
  'setResolvedTheme',
  'getFontSize',
  'setFontSize',
  'getSafeAreaTop',
  'getSafeAreaBottom',
  'copyToClipboard',
  'hapticTick',
  'notifyReady',
  'requestBack',
  'requestClose',
  'reportCanGoBack'
];

const BRIDGE_ASYNC_METHODS: Array<string> = [
  'saveTextFile'
];

/**
 * Root page of the HarmonyOS shell.
 *
 * Owns an ArkWeb host loading the shared Vite output from rawfile, a branded
 * splash screen with an entry animation, a loading indicator, a retryable
 * error state, a JavaScript bridge projecting native capabilities into the web
 * runtime, theme / safe-area / font-size synchronisation, and back-gesture
 * coordination between ArkWeb and the web history layer.
 */
@Entry
@Component
struct FolioIndex {
  @State private splashVisible: boolean = true;
  @State private splashOpacity: number = 1;
  @State private webProgress: number = 0;
  @State private webFailed: boolean = false;
  @State private webReady: boolean = false;
  @State private safeAreaTopVp: number = 0;
  @State private safeAreaBottomVp: number = 0;

  @StorageLink(FolioKeys.RESOLVED_THEME) private resolvedTheme: string = 'light';
  @StorageLink(FolioKeys.FONT_SIZE) private displayFontSize: number = 16;
  @StorageLink(FolioKeys.SAFE_AREA_TOP) private safeAreaTopPx: number = 0;
  @StorageLink(FolioKeys.SAFE_AREA_BOTTOM) private safeAreaBottomPx: number = 0;

  private webController: webview.WebviewController = new webview.WebviewController();
  private nativeBridge: FolioNativeBridge = new FolioNativeBridge(
    () => this.handleWebBackRequest(),
    () => this.handleWebCloseRequest()
  );

  aboutToAppear(): void {
    this.safeAreaTopVp = this.getUIContext().px2vp(this.safeAreaTopPx);
    this.safeAreaBottomVp = this.getUIContext().px2vp(this.safeAreaBottomPx);
  }

  aboutToDisappear(): void {
    try {
      this.webController.deleteJavaScriptRegister('FolioNative');
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.warn(LOG_DOMAIN, LOG_TAG, `deleteJavaScriptRegister skipped: ${err.code}`);
    }
  }

  /** Canvas color derived from the resolved theme (kept out of build()). */
  get canvasColor(): ResourceColor {
    return this.resolvedTheme === 'dark' ? '#131416' : '#FFFFFF';
  }

  get primaryTextColor(): ResourceColor {
    return this.resolvedTheme === 'dark' ? '#F3F4F6' : '#18181B';
  }

  get secondaryTextColor(): ResourceColor {
    return this.resolvedTheme === 'dark' ? '#A1A7B3' : '#525866';
  }

  build() {
    Stack() {
      Web({
        src: WEB_URL,
        controller: this.webController
      })
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .fileAccess(true)
        // ArkWeb disables web dark mode unless asked. Without this the page's
        // `prefers-color-scheme` always reports light, so the app's "follow the
        // system" theme silently stayed light on a dark device. Auto follows the
        // system setting; forceDarkAccess stays off because the bundle ships its
        // own dark styles and must not be algorithmically re-darkened.
        .darkMode(WebDarkMode.Auto)
        .forceDarkAccess(false)
        .width('100%')
        .height('100%')
        .backgroundColor(this.canvasColor)
        .onControllerAttached(() => {
          this.registerBridge();
        })
        .onProgressChange((event: OnProgressChangeEvent) => {
          this.webProgress = event.newProgress;
        })
        .onPageBegin(() => {
          this.webFailed = false;
        })
        .onPageEnd(() => {
          this.onWebPageReady();
        })
        .onErrorReceive(() => {
          this.webFailed = true;
          this.dismissSplash();
        })

      if (this.webFailed) {
        this.ErrorState()
      }

      if (!this.webReady && !this.webFailed && this.webProgress > 0) {
        this.LoadingIndicator()
      }

      if (this.splashVisible) {
        this.SplashScreen()
      }
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  SplashScreen() {
    Column() {
      Column() {
        Image($r('app.media.startIcon'))
          .width(96)
          .height(96)
          .borderRadius(24)
          .shadow({ radius: 32, color: '#33000000', offsetX: 0, offsetY: 12 })
          .opacity(this.splashOpacity)
          .scale({ x: this.splashOpacity, y: this.splashOpacity })

        Text($r('app.string.splash_title'))
          .fontSize(30)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.primaryTextColor)
          .margin({ top: 20 })
          .opacity(this.splashOpacity)

        Text($r('app.string.splash_subtitle'))
          .fontSize(14)
          .fontColor(this.secondaryTextColor)
          .margin({ top: 6 })
          .opacity(this.splashOpacity)
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.canvasColor)
    .justifyContent(FlexAlign.Center)
    .transition(TransitionEffect.OPACITY.animation({ duration: 320, curve: Curve.EaseOut }))
  }

  @Builder
  LoadingIndicator() {
    Column() {
      Progress({ value: this.webProgress, total: 100 })
        .width('60%')
        .color('#3B5BDB')
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.canvasColor)
  }

  @Builder
  ErrorState() {
    Column() {
      Text($r('app.string.load_error_title'))
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.primaryTextColor)
      Text($r('app.string.load_error_message'))
        .fontSize(14)
        .fontColor(this.secondaryTextColor)
        .margin({ top: 8 })
      Button($r('app.string.retry_button'))
        .margin({ top: 24 })
        .onClick(() => {
          this.retryLoad();
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.canvasColor)
  }

  private registerBridge(): void {
    try {
      this.nativeBridge.bindContext(this.getUIContext().getHostContext() as common.UIAbilityContext);
      this.webController.registerJavaScriptProxy(
        this.nativeBridge,
        'FolioNative',
        BRIDGE_METHODS,
        BRIDGE_ASYNC_METHODS
      );
      hilog.info(LOG_DOMAIN, LOG_TAG, 'Bridge registered');
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.error(LOG_DOMAIN, LOG_TAG, `registerJavaScriptProxy failed: ${err.code}`);
    }
  }

  private onWebPageReady(): void {
    this.webFailed = false;
    this.injectRuntimeConfig();
    this.dismissSplash();
  }

  /**
   * Pushes only native-owned layout state into the web document. Theme and
   * font-size stay owned by the web app (it supports the 'warm' theme and its
   * own persistence); the shell mirrors them via FolioNative.setThemePreference
   * / setFontSize instead of overwriting them here.
   */
  private injectRuntimeConfig(): void {
    // Recompute from the px values instead of reusing the ones cached in
    // aboutToAppear: the window may publish its avoid areas after the page has
    // appeared, and the whole edge-to-edge look depends on this inset being
    // right (it is what keeps the web top bar clear of the clock).
    const top: number = this.getUIContext().px2vp(this.safeAreaTopPx);
    const bottom: number = this.getUIContext().px2vp(this.safeAreaBottomPx);
    this.safeAreaTopVp = top;
    this.safeAreaBottomVp = bottom;
    hilog.info(LOG_DOMAIN, LOG_TAG,
      `safe area px top=${this.safeAreaTopPx} bottom=${this.safeAreaBottomPx} -> vp top=${top} bottom=${bottom}`);
    const script: string =
      `(function(){` +
      `var d=document.documentElement;` +
      `d.style.setProperty('--safe-area-inset-top',${JSON.stringify(top + 'px')});` +
      `d.style.setProperty('--safe-area-inset-bottom',${JSON.stringify(bottom + 'px')});` +
      `d.dataset.harmony='1';` +
      `})();`;
    this.webController.runJavaScript(script)
      .then(() => {
        this.webReady = true;
      })
      .catch((error: BusinessError) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, `injectRuntimeConfig failed: ${error.code}`);
      });
  }

  private dismissSplash(): void {
    this.getUIContext().animateTo({
      duration: 320,
      curve: Curve.EaseOut,
      onFinish: () => {
        this.splashVisible = false;
      }
    }, () => {
      this.splashOpacity = 0;
    });
  }

  private retryLoad(): void {
    this.webFailed = false;
    this.webProgress = 0;
    this.webReady = false;
    try {
      this.webController.refresh();
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.warn(LOG_DOMAIN, LOG_TAG, `refresh skipped: ${err.code}`);
    }
  }

  private canGoBackInWeb(): boolean {
    // `accessBackward()` is the authoritative answer. The web history layer
    // opens overlays with `history.pushState()`, which dispatches no event, so
    // a web-reported flag is stale exactly when an overlay is open — the back
    // gesture would then exit the app instead of closing the overlay.
    try {
      return this.webController.accessBackward();
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.warn(LOG_DOMAIN, LOG_TAG, `accessBackward failed: ${err.code}`);
      return AppStorage.get<boolean>(FolioKeys.WEB_CAN_GO_BACK) ?? false;
    }
  }

  private handleWebBackRequest(): void {
    if (this.canGoBackInWeb()) {
      this.webController.runJavaScript(
        `window.dispatchEvent(new CustomEvent('folio-native-back'));`
      ).catch(() => {
        // best-effort
      });
    } else {
      try {
        this.webController.backward();
      } catch (error) {
        const err: BusinessError = error as BusinessError;
        hilog.warn(LOG_DOMAIN, LOG_TAG, `backward skipped: ${err.code}`);
      }
    }
  }

  private handleWebCloseRequest(): void {
    this.getUIContext().getRouter().back();
  }

  onBackPress(): boolean {
    if (!this.canGoBackInWeb()) {
      return false;
    }
    this.handleWebBackRequest();
    return true;
  }
}
