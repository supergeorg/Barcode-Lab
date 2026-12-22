// Renders approximate previews of the .icon concepts with Chromium.
//
// This reads each concept's icon.json and SVG layers and composites them with
// CSS: background gradient, layer fills, a soft specular sheen and drop
// shadows. It is only an approximation of Liquid Glass for quick review; the
// real renders come from Icon Composer's ictool (see README.md).
//
// With --fallback it also writes the flattened, full-bleed 1024 px PNGs for
// the asset catalog fallback (AppIcon-Light/Dark/Tinted.png) of the shipped
// concept. The tinted one is greyscale on black, as the system expects.
//
// Usage: node render_previews.js <concepts-dir> <out-dir> [--fallback <appiconset-dir>]

const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const args = process.argv.slice(2);
const fbIndex = args.indexOf('--fallback');
const fallbackDir = fbIndex >= 0 ? args.splice(fbIndex, 2)[1] : null;
const [conceptsDir, outDir] = args;
const APP_ICON = 'CodeFanLab';
const names = ['Magnifier', 'Viewfinder', 'CodeStack', 'PriceTag', 'CodeTrio', 'CodeFan', 'CodeSet', 'CodeFanLab'];

function color(spec) {
  const [r, g, b, a] = spec.split(':')[1].split(',').map(Number);
  return `rgba(${Math.round(r * 255)},${Math.round(g * 255)},${Math.round(b * 255)},${a})`;
}

function pick(specs, appearance) {
  return (specs.find((s) => s.appearance === appearance) || specs.find((s) => !s.appearance)).value;
}

function iconHTML(dir, appearance, size, flat = false) {
  const doc = JSON.parse(fs.readFileSync(path.join(dir, 'icon.json'), 'utf8'));
  const tinted = appearance === 'tinted';
  if (tinted) appearance = 'dark';
  const bg = tinted ? ['#1C1C1E', '#000000']
    : pick(doc['fill-specializations'], appearance)['linear-gradient'].map(color);
  const k = size / 1024;
  let layers = '';
  // Groups are listed front to back; paint back to front.
  for (const g of [...doc.groups].reverse()) {
    const shadow = g.shadow ? g.shadow.opacity : 0;
    let inner = '';
    for (const l of [...g.layers].reverse()) {
      const svg = fs.readFileSync(path.join(dir, 'Assets', l['image-name']), 'utf8');
      const url = `url('data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}')`;
      const fill = color(pick(l['fill-specializations'], appearance).solid);
      const mask = `mask-image:${url};mask-size:100% 100%;mask-repeat:no-repeat;`;
      inner += `<div class="l" style="${mask}background:${fill};opacity:${l.opacity ?? 1}"></div>`;
      if (g.specular) {
        inner += `<div class="l" style="${mask}background:linear-gradient(160deg,rgba(255,255,255,.45),rgba(255,255,255,0) 38%,rgba(255,255,255,0) 75%,rgba(255,255,255,.18));"></div>`;
      }
    }
    layers += `<div class="l" style="filter:drop-shadow(0 ${10 * k}px ${18 * k}px rgba(0,0,0,${shadow * 0.7}))">${inner}</div>`;
  }
  if (tinted) layers = `<div class="l" style="filter:grayscale(1) brightness(1.5)">${layers}</div>`;
  const radius = flat ? 0 : size * 0.2237;
  const edge = flat ? '' : `<div class="l" style="border-radius:inherit;box-shadow:inset 0 ${2 * k}px ${3 * k}px rgba(255,255,255,.35), inset 0 -${2 * k}px ${4 * k}px rgba(0,0,0,.15)"></div>`;
  return `<div class="icon" style="width:${size}px;height:${size}px;border-radius:${radius}px;background:linear-gradient(${bg[0]},${bg[1]})">${layers}${edge}</div>`;
}

const css = `body{margin:0;font:600 22px -apple-system,Helvetica,Arial,sans-serif}
.icon{position:relative;overflow:hidden;flex:none}.l{position:absolute;inset:0}
.panel{display:flex;flex-direction:column;align-items:center;gap:36px;padding:48px 56px}
.row{display:flex;align-items:center;gap:36px}.cap{font-size:20px;opacity:.6}`;

function sheet(dir) {
  const panel = (appearance, bg, fg) => `<div class="panel" style="background:${bg};color:${fg}">
    ${iconHTML(dir, appearance, 360)}
    <div class="row">${[120, 60, 40].map((s) => iconHTML(dir, appearance, s)).join('')}</div>
    <div class="cap">${appearance === 'dark' ? 'Dark' : 'Default'}</div></div>`;
  return `<style>${css}</style><div style="display:inline-flex">${panel(undefined, '#F2F2F7', '#000')}${panel('dark', '#1C1C1E', '#fff')}</div>`;
}

function overview() {
  const cells = names.map((n) => `<div class="panel" style="padding:40px 36px;gap:20px">
    ${iconHTML(path.join(conceptsDir, n + '.icon'), undefined, 300)}<div>${n}</div></div>`).join('');
  return `<style>${css}</style><div style="display:inline-flex;background:#F2F2F7;padding:0 20px">${cells}</div>`;
}

(async () => {
  fs.mkdirSync(outDir, { recursive: true });
  const browser = await chromium.launch();
  const page = await browser.newPage({ deviceScaleFactor: 2, viewport: { width: 1600, height: 900 } });
  const shoot = async (html, file) => {
    await page.setContent(html);
    const el = await page.$('body > div');
    await el.screenshot({ path: path.join(outDir, file) });
  };
  for (const n of names) await shoot(sheet(path.join(conceptsDir, n + '.icon')), `${n}.png`);
  await shoot(overview(), 'Overview.png');
  if (fallbackDir) {
    const flatPage = await browser.newPage({ deviceScaleFactor: 1, viewport: { width: 1024, height: 1024 } });
    const dir = path.join(conceptsDir, APP_ICON + '.icon');
    for (const [appearance, file] of [[undefined, 'AppIcon-Light.png'], ['dark', 'AppIcon-Dark.png'], ['tinted', 'AppIcon-Tinted.png']]) {
      await flatPage.setContent(`<style>${css}</style>${iconHTML(dir, appearance, 1024, true)}`);
      await (await flatPage.$('.icon')).screenshot({ path: path.join(fallbackDir, file), omitBackground: false });
    }
  }
  await browser.close();
})();
