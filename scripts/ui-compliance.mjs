import { readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const baselinePath = 'tests/fixtures/ui-style-baseline.json';
const framework = new Set([
  'src/client/UI/InteractionStyle.luau',
  'src/client/UI/Theme.luau',
  'src/client/UI/Components/Controls.luau',
  'src/client/UI/Components/Windows.luau',
]);
const property = /(?:\b(FontFace|Font|TextSize|TextScaled|BackgroundColor3|TextColor3|PlaceholderColor3|ScrollBarThickness|CornerRadius|BorderSizePixel|Padding(?:Top|Bottom|Left|Right)?)\s*=(?!=)\s*((?:[\w.]+\([^()\n]*\))|[\w.]+))/g;
const rawControl = /(?:Instance\.new\(|\b(?:make|create)\([^\n]*?,\s*)["'](TextButton|ImageButton|TextBox|ScrollingFrame)["']/g;

function scan(directory, findings) {
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    const file = join(directory, entry.name);
    if (entry.isDirectory()) {
      scan(file, findings);
      continue;
    }
    if (!file.endsWith('.luau') || framework.has(file)) continue;
    const source = readFileSync(file, 'utf8').replace(/--\[\[[\s\S]*?\]\]|--[^\n]*/g, '');
    const instances = {};
    const record = key => { instances[key] = (instances[key] ?? 0) + 1; };
    for (const [, name, value] of source.matchAll(property)) {
      if (/^(?:Enum\.Font\.|Color3\.|Font\.|UDim\.|\d|true$)/.test(value)) {
        record(`${name}=${value.replace(/\s/g, '')}`);
      }
    }
    for (const [, className] of source.matchAll(rawControl)) record(`raw ${className}`);
    if (Object.keys(instances).length) findings[file] = instances;
  }
  return findings;
}

export function uiViolations() {
  const current = scan('src/client', {});
  const baseline = JSON.parse(readFileSync(baselinePath, 'utf8'));
  return Object.entries(current).flatMap(([file, rules]) =>
    Object.entries(rules).flatMap(([rule, count]) =>
      count > (baseline[file]?.[rule] ?? 0) ? [`${file}: ${rule} (${count})`] : []));
}

if (process.argv[2] === '--write-baseline') {
  writeFileSync(baselinePath, JSON.stringify(scan('src/client', {}), null, 2) + '\n');
}
