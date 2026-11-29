// QuickCert v1.0 - renders the SVGs in ../svg to PNG, and builds the Windows icon.
// Copyright (c) 2026 DutchRetroAddict
//
//   npm install @resvg/resvg-js      (once, in this folder)
//   node render.mjs
//
// Writes ../png (every logo), ../icon (icon PNGs 16-256 and quickcert.ico) and
// ../header/quickcert-header.png (the logo in the app window's header).
import { Resvg } from '@resvg/resvg-js';
import { readFileSync, writeFileSync, mkdirSync, readdirSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const svgDir = join(here, '..', 'svg');
const out = (...p) => join(here, '..', ...p);
for (const d of ['png', 'icon', 'header']) mkdirSync(out(d), { recursive: true });

function render(file, fit) {
  const svg = readFileSync(join(svgDir, file), 'utf8');
  return new Resvg(svg, { fitTo: fit, font: { loadSystemFonts: false } }).render().asPng();
}

// every logo and seal, as PNG with a transparent background
for (const f of readdirSync(svgDir).filter(f => f.endsWith('.svg') && !f.startsWith('quickcert-icon-'))) {
  const wide = f.includes('horizontal');
  const png = render(f, wide ? { mode: 'width', value: 1200 } : { mode: 'height', value: 512 });
  writeFileSync(out('png', f.replace('.svg', '.png')), png);
  console.log('  png/' + f.replace('.svg', '.png'));
}

// the icon: the large design at 256-48 px, its own simpler designs at 32, 24 and 16 px
const sizes = [256, 128, 64, 48, 32, 24, 16];
const icons = sizes.map(s => {
  const src = s >= 48 ? 'quickcert-icon-large.svg' : `quickcert-icon-${s}.svg`;
  const png = render(src, { mode: 'width', value: s });
  writeFileSync(out('icon', `quickcert-icon-${s}.png`), png);
  return { s, png };
});

// .ico with PNG images inside (Windows Vista and later)
const header = Buffer.alloc(6 + 16 * icons.length);
header.writeUInt16LE(0, 0); header.writeUInt16LE(1, 2); header.writeUInt16LE(icons.length, 4);
let offset = header.length;
icons.forEach(({ s, png }, i) => {
  const e = 6 + 16 * i;
  header.writeUInt8(s >= 256 ? 0 : s, e); header.writeUInt8(s >= 256 ? 0 : s, e + 1);
  header.writeUInt8(0, e + 2); header.writeUInt8(0, e + 3);
  header.writeUInt16LE(1, e + 4); header.writeUInt16LE(32, e + 6);
  header.writeUInt32LE(png.length, e + 8); header.writeUInt32LE(offset, e + 12);
  offset += png.length;
});
writeFileSync(out('icon', 'quickcert.ico'), Buffer.concat([header, ...icons.map(i => i.png)]));
console.log('  icon/quickcert.ico (' + sizes.join(', ') + ' px)');

// the app header: the dark horizontal logo, 96 px high (sharp up to 200 % scaling)
writeFileSync(out('header', 'quickcert-header.png'),
  render('quickcert-logo-horizontal-dark.svg', { mode: 'height', value: 96 }));
console.log('  header/quickcert-header.png');
