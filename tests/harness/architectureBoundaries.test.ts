import { mkdtempSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import ts from 'typescript';
import { afterEach, describe, expect, it } from 'vitest';

const repoRoot = dirname(dirname(dirname(fileURLToPath(import.meta.url))));
const ALLOWED_HARNESS_EXTERNAL_PACKAGES = new Set(['fflate']);
const FORBIDDEN_HARNESS_PATH_PREFIXES = ['src/ui/', 'src/platform/'];

let tempRoot = '';

function listTypeScriptFiles(directory: string): string[] {
  return readdirSync(directory, { withFileTypes: true }).flatMap((entry) => {
    const entryPath = join(directory, entry.name);
    if (entry.isDirectory()) return listTypeScriptFiles(entryPath);
    return /\.tsx?$/.test(entry.name) ? [entryPath] : [];
  });
}

function extractImportSpecifiers(source: string): string[] {
  return ts.preProcessFile(source, true, true).importedFiles.map((entry) => entry.fileName);
}

export function findHarnessBoundaryViolations(rootDirectory: string): string[] {
  const harnessDir = join(rootDirectory, 'src', 'harness');
  const violations: string[] = [];

  for (const filePath of listTypeScriptFiles(harnessDir)) {
    const relFile = relative(rootDirectory, filePath).replaceAll('\\', '/');
    const source = readFileSync(filePath, 'utf8');
    for (const specifier of extractImportSpecifiers(source)) {
      if (specifier.startsWith('.')) {
        const resolved = relative(rootDirectory, resolve(dirname(filePath), specifier)).replaceAll('\\', '/');
        if (FORBIDDEN_HARNESS_PATH_PREFIXES.some((prefix) => resolved.startsWith(prefix))) {
          violations.push(
            `${relFile}: src/harness/ 禁止反向导入 ${resolved}；领域核心层必须保持与 UI/平台层解耦。`,
          );
        }
        continue;
      }

      if (!ALLOWED_HARNESS_EXTERNAL_PACKAGES.has(specifier)) {
        violations.push(
          `${relFile}: src/harness/ 禁止引入外部或宿主依赖 "${specifier}"（仅允许 ${[...ALLOWED_HARNESS_EXTERNAL_PACKAGES].join(', ')}）。`,
        );
      }
    }
  }

  return violations;
}

afterEach(() => {
  if (tempRoot) rmSync(tempRoot, { recursive: true, force: true });
  tempRoot = '';
});

describe('harness architecture boundaries', () => {
  it('keeps src/harness/ free of UI, platform, and host runtime imports', () => {
    expect(findHarnessBoundaryViolations(repoRoot)).toEqual([]);
  });

  it('fails on canary imports from UI, platform, or React into src/harness/', () => {
    tempRoot = mkdtempSync(join(tmpdir(), 'lfh-harness-boundary-'));
    mkdirSync(join(tempRoot, 'src', 'harness'), { recursive: true });
    mkdirSync(join(tempRoot, 'src', 'ui'), { recursive: true });
    mkdirSync(join(tempRoot, 'src', 'platform'), { recursive: true });
    writeFileSync(
      join(tempRoot, 'src', 'harness', 'bad.ts'),
      [
        "import { App } from '../ui/App.tsx';",
        "import { runtime } from '../platform/runtime.ts';",
        "import { useState } from 'react';",
        'export { App, runtime, useState };',
      ].join('\n'),
    );

    const violations = findHarnessBoundaryViolations(tempRoot);
    expect(violations).toHaveLength(3);
    expect(violations[0]).toContain('src/ui/App.tsx');
    expect(violations[1]).toContain('src/platform/runtime.ts');
    expect(violations[2]).toContain('"react"');
  });
});
