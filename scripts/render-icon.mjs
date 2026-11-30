// Resources/AppIcon.icon (Icon Composer) → Resources/AppIcon.png, 1024×1024, flat.
// .icon can't be compiled on Linux (needs actool), so the gradient and logo are redrawn
// from the parameters in icon.json. No glass/specular; iOS masks the corners.
//
// Running on Windows (@resvg/resvg-js lives in a temp folder, not in the repo):
//   cd %TEMP%\zl-resvg && npm i @resvg/resvg-js
//   node <repo>\scripts\render-icon.mjs <repo>
// The script loads @resvg/resvg-js from the current folder.
import { createRequire } from 'node:module';
import { readFileSync, writeFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const { Resvg } = createRequire(join(process.cwd(), 'noop.js'))('@resvg/resvg-js');

const repo = process.argv[2] ?? join(dirname(fileURLToPath(import.meta.url)), '..');
const bundle = join(repo, 'Resources', 'AppIcon.icon');
const out = join(repo, 'Resources', 'AppIcon.png');
const size = 1024;

const icon = JSON.parse(readFileSync(join(bundle, 'icon.json'), 'utf8'));
const hex = (srgb) => '#' + srgb.replace('srgb:', '').split(',').slice(0, 3)
  .map((c) => Math.round(Number(c) * 255).toString(16).padStart(2, '0').toUpperCase()).join('');
const [top, bottom] = icon.fill['linear-gradient'].map(hex);
const { start, stop } = icon.fill.orientation;

const layer = icon.groups[0].layers[0];
const { scale, 'translation-in-points': [tx, ty] } = layer.position;
const svg = readFileSync(join(bundle, 'Assets', layer['image-name']), 'utf8');
const [, , vw, vh] = svg.match(/viewBox="([^"]+)"/)[1].trim().split(/[\s,]+/).map(Number);
const inner = svg.replace(/^[\s\S]*?<svg[^>]*>/, '').replace(/<\/svg>\s*$/, '')
  .replace(/fill="[^"]*"/g, 'fill="#FFFFFF"');

// Center of the viewBox to the center of the canvas, scale, then icon.json's offset (y < 0 → up).
const transform = `translate(${size / 2 + tx} ${size / 2 + ty}) scale(${scale}) translate(${-vw / 2} ${-vh / 2})`;
const composed = `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 ${size} ${size}">
<defs><linearGradient id="bg" x1="${start.x}" y1="${start.y}" x2="${stop.x}" y2="${stop.y}">
<stop offset="0" stop-color="${top}"/><stop offset="1" stop-color="${bottom}"/></linearGradient></defs>
<rect width="${size}" height="${size}" fill="url(#bg)"/>
<g transform="${transform}">${inner}</g>
</svg>`;

const rendered = new Resvg(composed, { fitTo: { mode: 'width', value: size } }).render();
const px = rendered.pixels; // RGBA

// Self-check: size, no transparent pixel, the logo's bounding box centered on the canvas.
if (rendered.width !== size || rendered.height !== size) throw new Error(`size: ${rendered.width}×${rendered.height}`);
let minX = size, minY = size, maxX = -1, maxY = -1;
for (let i = 0; i < size * size; i++) {
  if (px[i * 4 + 3] !== 255) throw new Error(`transparent pixel: ${i % size},${Math.floor(i / size)}`);
  if (px[i * 4] > 128) {
    const x = i % size, y = Math.floor(i / size);
    minX = Math.min(minX, x); maxX = Math.max(maxX, x); minY = Math.min(minY, y); maxY = Math.max(maxY, y);
  }
}
const cx = (minX + maxX + 1) / 2, cy = (minY + maxY + 1) / 2;
if (Math.abs(cx - size / 2) > 2 || Math.abs(cy - (size / 2 + ty)) > 2) throw new Error(`not centered: ${cx},${cy}`);

writeFileSync(out, rendered.asPng());
console.log(`render-icon: ${out} ${size}×${size}, background ${top}→${bottom}, logo ${minX},${minY}–${maxX},${maxY} (center ${cx},${cy})`);
