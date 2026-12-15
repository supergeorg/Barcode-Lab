// Renders approximate previews of the .icon concepts with Chromium.
//
// This reads each concept's icon.json and SVG layers and composites them with
// CSS: background gradient, layer fills, a soft specular sheen and drop
// shadows. It is only an approximation of Liquid Glass for quick review; the
// real renders come from Icon Composer's ictool (see README.md).
//
// Usage: node render_previews.js <concepts-dir> <out-dir>

const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const [conceptsDir, outDir] = process.argv.slice(2);
const names = ['Magnifier', 'Viewfinder', 'CodeStack', 'PriceTag'];

function color(spec) {
  const [r, g, b, a] = spec.split(':')[1].split(',').map(Number);
  return `rgba(${Math.round(r * 255)},${Math.round(g * 255)},${Math.round(b * 255)},${a})`;
}

function pick(specs, appearance) {
  return (specs.find((s) => s.appearance === appearance) || specs.find((s) => !s.appearance)).value;
}

function iconHTML(dir, appearance, size) {
  const doc = JSON.parse(fs.readFileSync(path.join(dir, 'icon.json'), 'utf8'));
  const bg = pick(doc['fill-specializations'], appearance)['linear-gradient'].map(color);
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
  return `<div class="icon" style="width:${size}px;height:${size}px;border-radius:${size * 0.2237}px;background:linear-gradient(${bg[0]},${bg[1]})">${layers}
    <div class="l" style="border-radius:inherit;box-shadow:inset 0 ${2 * k}px ${3 * k}px rgba(255,255,255,.35), inset 0 -${2 * k}px ${4 * k}px rgba(0,0,0,.15)"></div></div>`;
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
  await browser.close();
})();
