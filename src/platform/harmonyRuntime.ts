import type { BackupExporter, PlatformRuntime } from '../harness/index.ts';
import {
  createWebPlatformRuntime,
  type WebRuntimeOptions,
} from './webRuntime.ts';

/**
 * Native capabilities projected from the HarmonyOS ArkUI shell into ArkWeb.
 * Declared as an optional window member so the same bundle also runs in a
 * plain browser during development.
 */
export interface FolioNativeBridge {
  handshake(): string;
  getTheme(): string;
  getThemePreference(): string;
  setThemePreference(preference: string): boolean;
  /** Mirrors the theme the web app actually rendered so native bars can match. */
  setResolvedTheme(theme: string): boolean;
  getFontSize(): number;
  setFontSize(size: number): boolean;
  getSafeAreaTop(): number;
  getSafeAreaBottom(): number;
  copyToClipboard(text: string): boolean;
  hapticTick(): void;
  notifyReady(): void;
  requestBack(): void;
  requestClose(): void;
  reportCanGoBack(canGoBack: boolean): void;
  saveTextFile(fileName: string, content: string, format: string): Promise<string>;
}

declare global {
  interface Window {
    FolioNative?: FolioNativeBridge;
  }
}

const HANDSHAKE_TOKEN = 'folio-harmony-1';

/** True only when running inside the Folio HarmonyOS ArkWeb shell. */
export function isHarmonyShell(): boolean {
  if (typeof window === 'undefined' || !window.FolioNative) return false;
  try {
    return window.FolioNative.handshake() === HANDSHAKE_TOKEN;
  } catch {
    return false;
  }
}

/**
 * Backup exporter that hands files to the HarmonyOS document picker. Falls
 * back to the standard Blob download if a native call fails, so a shell
 * upgraded without the bridge never loses the export feature.
 */
function createHarmonyBackupExporter(fallback: BackupExporter): BackupExporter {
  const maybeBridge = window.FolioNative;
  if (!maybeBridge) return fallback;
  // Narrow to a non-optional binding; TS does not preserve the guard across
  // the nested async closure below.
  const bridge: FolioNativeBridge = maybeBridge;

  async function save(
    fileName: string,
    content: string,
    format: 'json' | 'markdown' | 'attachment',
    fallbackExport: () => Promise<void>,
  ): Promise<void> {
    try {
      const result = await bridge.saveTextFile(fileName, content, format);
      if (result === 'ok' || result === 'cancelled') return;
      await fallbackExport();
    } catch {
      await fallbackExport();
    }
  }

  return {
    exportJsonFile: (name, content) =>
      save(name, content, 'json', () => fallback.exportJsonFile(name, content)),
    exportMarkdown: (name, content) =>
      save(name, content, 'markdown', () =>
        (fallback.exportMarkdown ?? fallback.exportJsonFile)(name, content),
      ),
    exportAttachment: (name, base64) =>
      save(name, base64, 'attachment', () =>
        (fallback.exportAttachment ?? fallback.exportJsonFile)(name, base64),
      ),
  };
}

export interface HarmonyRuntimeOptions extends WebRuntimeOptions {}

/**
 * Creates the PlatformRuntime for the HarmonyOS shell.
 *
 * Story storage (IndexedDB), prompt-pack storage (localStorage), fetch and SSE
 * streaming stay on the web runtime — ArkWeb supports all of them. The native
 * shell contributes document-picker based backups, haptics and clipboard via
 * the injected bridge.
 */
export function createHarmonyPlatformRuntime(
  options: HarmonyRuntimeOptions = {},
): PlatformRuntime {
  const runtime = createWebPlatformRuntime(options);
  return {
    ...runtime,
    platform: 'web',
    backupExporter: createHarmonyBackupExporter(runtime.backupExporter),
  };
}
