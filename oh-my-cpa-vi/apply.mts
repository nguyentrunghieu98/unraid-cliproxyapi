// Applies the Vietnamese overlay to an Oh My CPA source tree.
//
// Run from the Oh My CPA checkout after `pnpm install`:
//   node --import tsx <path>/oh-my-cpa-vi/apply.mts
//
// The overlay never breaks a newer upstream release: every catalog is rebuilt from the
// release's own English ids, a Vietnamese sentence is used only while its placeholders still
// match the English one, and anything else falls back to English. When upstream already ships
// Vietnamese, the tree is left untouched.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const src = process.cwd();
const overlay = path.join(path.dirname(fileURLToPath(import.meta.url)), 'locales', 'vi');
const locales = path.join(src, 'web/src/i18n/locales');
const read = (file: string) => fs.readFileSync(path.join(src, file), 'utf8');
const write = (file: string, text: string) => fs.writeFileSync(path.join(src, file), text);

// Upstream moved the console from web/ to apps/web/ after it had already added Vietnamese, so
// only the detection has to know the new path; the patches below apply to the old layout.
const registry = ['apps/web/src/shared/i18n/language.ts', 'web/src/i18n/language.ts'].find((file) =>
  fs.existsSync(path.join(src, file)),
);
if (!registry) throw new Error('language.ts not found: upstream moved its i18n directory again');
if (/id:\s*'vi'/.test(read(registry))) {
  console.log('Upstream already ships Vietnamese: nothing to apply.');
  process.exit(0);
}

const { messagePlaceholders } = await import(pathToFileURL(path.join(src, 'web/src/i18n/format.ts')).href);
const placeholders = (text: string) => messagePlaceholders(text).join(',');

// 1. Catalogs, one per English area.
fs.mkdirSync(path.join(locales, 'vi'), { recursive: true });
let translated = 0;
const fallbacks: string[] = [];
const areas = fs.readdirSync(path.join(locales, 'en')).filter((f) => f.endsWith('.ts') && f !== 'index.ts');
for (const file of areas) {
  const area = file.replace(/\.ts$/, '');
  const en: Record<string, string> = (await import(pathToFileURL(path.join(locales, 'en', file)).href)).default;
  const overlayFile = path.join(overlay, file);
  const vi: Record<string, string> = fs.existsSync(overlayFile)
    ? (await import(pathToFileURL(overlayFile).href)).default
    : {};
  const lines = Object.keys(en).map((key) => {
    const candidate = vi[key];
    let value = en[key];
    if (typeof candidate === 'string' && placeholders(candidate) === placeholders(en[key])) {
      value = candidate;
      translated++;
    } else {
      fallbacks.push(`${area}:${key}`);
    }
    return `  ${JSON.stringify(key)}: ${JSON.stringify(value)},`;
  });
  write(
    `web/src/i18n/locales/vi/${file}`,
    `import type { Translation } from '../../catalog';\nimport type source from '../zh/${area}';\n\nexport default {\n${lines.join('\n')}\n} satisfies Translation<typeof source>;\n`,
  );
}
fs.copyFileSync(path.join(locales, 'en', 'index.ts'), path.join(locales, 'vi', 'index.ts'));

// 2. Registry. A required anchor that moved stops the build, so a broken image is never pushed.
function patch(file: string, anchor: RegExp, insert: (match: string) => string, required = true) {
  if (!fs.existsSync(path.join(src, file))) {
    if (required) throw new Error(`${file} is missing`);
    return;
  }
  const text = read(file);
  const match = anchor.exec(text);
  if (!match) {
    if (required) throw new Error(`${file}: anchor ${anchor} not found`);
    console.warn(`skipped optional patch: ${file}`);
    return;
  }
  write(file, text.slice(0, match.index) + insert(match[0]) + text.slice(match.index + match[0].length));
}
patch('web/src/i18n/language.ts', /^(\s*)\{ id: 'ms',.*\n/m, (m) => `${m}${m.match(/^\s*/)![0]}{ id: 'vi', name: 'Tiếng Việt', code: 'VI', locale: 'vi-VN' },\n`);
patch('web/src/i18n/resources.ts', /^(\s*)ms: \(\) => import\('\.\/locales\/ms'\).*\n/m, (m) => `${m}${m.match(/^\s*/)![0]}vi: () => import('./locales/vi').then((module) => module.default),\n`);
patch('web/src/types/pluginStoreMetadata.ts', /^(\s*)ms: \['ms-MY', 'ms'\],\n/m, (m) => `${m}${m.match(/^\s*/)![0]}vi: ['vi-VN', 'vi'],\n`);
patch('internal/config/config.go', /var ConsoleLanguages = \[\]string\{[^}]*/, (m) => `${m}, "vi"`);
patch('internal/agent/runtime.go', /^(\s*)"ms":\s*"Malay",\n/m, (m) => `${m}${m.match(/^\s*/)![0]}"vi": "Vietnamese",\n`, false);
patch(
  'web/vite.config.ts',
  /^(\s*)if \(id\.includes\('\/i18n\/locales\/ms\/'\)\) \{\n\s*return 'ms';\n\s*\}\n/m,
  (m) => `${m}${m.replaceAll('ms', 'vi')}`,
  false,
);

const total = translated + fallbacks.length;
console.log(`Vietnamese overlay applied: ${translated}/${total} sentences translated, ${fallbacks.length} fall back to English.`);
if (fallbacks.length) console.log(`English fallbacks:\n  ${fallbacks.join('\n  ')}`);
