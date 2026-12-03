import { cp, mkdir, rm } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const webAssets = path.join(repoRoot, 'dist');
const rawfile = path.join(repoRoot, 'harmony/entry/src/main/resources/rawfile');
const hvigor = path.resolve(
  process.env.HARMONY_HVIGOR_BIN ??
    '/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw',
);
const configuredSdk = process.env.DEVECO_SDK_HOME;
const bundledSdk = path.resolve(path.dirname(hvigor), '../../../sdk');
const sdkHome = configuredSdk && existsSync(path.join(configuredSdk, 'default'))
  ? configuredSdk
  : existsSync(path.join(bundledSdk, 'default'))
    ? bundledSdk
    : '/Applications/DevEco-Studio.app/Contents/sdk';

if (!existsSync(path.join(webAssets, 'index.html'))) {
  throw new Error('dist/index.html is missing; run `npm run build` first.');
}
if (!existsSync(hvigor)) {
  throw new Error(
    `Hvigor was not found at ${hvigor}; set HARMONY_HVIGOR_BIN to the installed DevEco hvigorw path.`,
  );
}

// Refresh the ArkWeb rawfile bundle from the latest Vite output.
await rm(rawfile, { recursive: true, force: true });
await mkdir(rawfile, { recursive: true });
await cp(webAssets, rawfile, { recursive: true });
console.log(`[harmony] synced dist/ -> ${path.relative(repoRoot, rawfile)}`);

// ArkWeb loads rawfile resources from a `null` origin and blocks cross-origin
// subresources (`resource://rawfile/assets/*.js|css` are rejected by CORS).
// Inline the Vite JS/CSS into a single self-contained HTML so no subresource
// request is needed. The bundle is verified to have no dynamic/external imports.
const { readFile, writeFile } = await import('node:fs/promises');
const htmlPath = path.join(rawfile, 'index.html');
let html = await readFile(htmlPath, 'utf8');
const scriptMatch = html.match(/<script[^>]*src="\.\/assets\/([^"]+\.js)"[^>]*><\/script>/);
const styleMatch = html.match(/<link[^>]*href="\.\/assets\/([^"]+\.css)"[^>]*>/);
if (!scriptMatch || !styleMatch) {
  throw new Error('Harmony build expects exactly one Vite JS and one Vite CSS asset in index.html.');
}
const scriptSrc = await readFile(path.join(rawfile, 'assets', scriptMatch[1]), 'utf8');
const styleSrc = await readFile(path.join(rawfile, 'assets', styleMatch[1]), 'utf8');
// Avoid prematurely closing the inline script if the bundle contains that token.
const safeScript = scriptSrc.replace(/<\/script>/gi, '<\\/script>');
// Use function-form replacements: the bundle contains `$&` / `$'` sequences
// that a string replacement would interpret as special substitution patterns.
html = html
  .replace(scriptMatch[0], () => `<script type="module">${safeScript}</script>`)
  .replace(styleMatch[0], () => `<style>${styleSrc}</style>`);
await writeFile(htmlPath, html, 'utf8');
console.log(`[harmony] inlined Vite JS/CSS into index.html (single-file, no subresource requests)`);

console.log(`[harmony] SDK home: ${sdkHome}`);

// Hvigor assembleHap with the verified module/product parameter set. Build
// variant (debug/release) is selected by DevEco's default product config; use
// `hvigorw --mode module -p buildMode=release assembleHap` directly for a
// release-flavoured build once signing is configured.
const result = spawnSync(
  hvigor,
  [
    '--mode', 'module',
    '-p', 'module=entry@default',
    '-p', 'product=default',
    'assembleHap',
    '--no-daemon',
  ],
  {
    cwd: path.join(repoRoot, 'harmony'),
    stdio: 'inherit',
    env: { ...process.env, DEVECO_SDK_HOME: sdkHome },
  },
);

if (result.error) throw result.error;
if (result.signal) throw new Error(`Hvigor terminated by ${result.signal}.`);
process.exitCode = result.status ?? 1;
