import { isHarmonyShell, type FolioNativeBridge } from './harmonyRuntime.ts';

/**
 * Installs the glue between the web app and the HarmonyOS native shell.
 * Safe to call in a browser: it is a no-op unless the native bridge is present.
 *
 * Responsibilities:
 *  - forward the shell's back gesture into the existing web history layer;
 *  - report overlay history depth back to the shell so it knows whether to
 *    consume a back gesture or exit;
 *  - mirror theme / font-size preference changes into native AppStorage;
 *  - signal that the web app has finished booting.
 */
export function installHarmonyBridge(): () => void {
  if (!isHarmonyShell()) return () => undefined;
  const native: FolioNativeBridge = window.FolioNative!;
  const disposers: Array<() => void> = [];

  const reportDepth = (): void => {
    try {
      const state = window.history.state as Record<string, unknown> | null;
      const depth = state && typeof state.lfhOverlayDepth === 'number'
        ? state.lfhOverlayDepth
        : 0;
      native.reportCanGoBack(depth > 0);
    } catch {
      native.reportCanGoBack(false);
    }
  };

  const onNativeBack = (): void => {
    window.history.back();
  };

  window.addEventListener('popstate', reportDepth);
  window.addEventListener('folio-native-back', onNativeBack);
  disposers.push(() => window.removeEventListener('popstate', reportDepth));
  disposers.push(() => window.removeEventListener('folio-native-back', onNativeBack));

  // Mirror display preferences to native storage. React writes these dataset
  // attributes on every theme/font change, so observing the root element keeps
  // both layers in sync without touching application components.
  const root = document.documentElement;
  let lastThemePreference = root.dataset.themePreference ?? '';
  let lastResolvedTheme = '';
  let lastFontSize = root.dataset.fontSize ?? '';

  /**
   * The shell cannot resolve `system` on its own: it reads
   * `Configuration.colorMode`, while the web app reads `prefers-color-scheme`,
   * and the two disagree on some devices. Push what was actually rendered so the
   * native system bars always match the visible page.
   */
  const pushResolvedTheme = (): void => {
    const resolved = root.dataset.theme ?? '';
    if (resolved && resolved !== lastResolvedTheme) {
      lastResolvedTheme = resolved;
      native.setResolvedTheme(resolved);
    }
  };

  // Initial sync: the web bundle owns persisted preferences, so push the
  // current values to the shell at boot (it then recolors the system bars).
  if (lastThemePreference) native.setThemePreference(lastThemePreference);
  const initialFontSize = Number(lastFontSize);
  if (Number.isFinite(initialFontSize) && initialFontSize > 0) {
    native.setFontSize(initialFontSize);
  }
  pushResolvedTheme();

  const observer = new MutationObserver(() => {
    const themePreference = root.dataset.themePreference ?? '';
    if (themePreference !== lastThemePreference) {
      lastThemePreference = themePreference;
      native.setThemePreference(themePreference);
    }
    const fontSize = Number(root.dataset.fontSize ?? '');
    if (String(fontSize) !== lastFontSize && Number.isFinite(fontSize)) {
      lastFontSize = String(fontSize);
      native.setFontSize(fontSize);
    }
    pushResolvedTheme();
  });
  observer.observe(root, {
    attributes: true,
    attributeFilter: ['data-theme', 'data-theme-preference', 'data-font-size'],
  });
  disposers.push(() => observer.disconnect());

  reportDepth();
  native.notifyReady();

  return () => {
    disposers.forEach((dispose) => dispose());
  };
}
