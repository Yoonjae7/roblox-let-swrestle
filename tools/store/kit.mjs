import { createRequire } from 'node:module';
import { pathToFileURL } from 'node:url';
import fs from 'node:fs';
const root = process.cwd() + '/', need = createRequire(root + 'package.json');
const { chromium } = need('playwright-core');
const { startServer } = await import(pathToFileURL(root + 'tools/trailer/server.mjs'));
export async function studio(port = 5187) {
  const server = await startServer(port);
  const browser = await chromium.launch({ channel: 'chrome', args: ['--mute-audio', '--enable-gpu', '--use-angle=d3d11'] });
  return { server, browser, async stage({ w = 1920, h = 1080, map = 'club', guns = 'pistol', foe = 'normal' } = {}) {
    const page = await browser.newPage({ viewport: { width: w, height: h } });
    page.on('pageerror', (e) => console.log('ERR', e.message));
    await page.goto(`${server.url}?film&map=${map}&guns=${guns}`);
    await page.waitForFunction(() => window.__game, null, { timeout: 30000 });
    await page.evaluate(async (foe) => {
      const { Stage } = await import('/tools/trailer/stage.js'), { Lab } = await import('/tools/trailer/lab.js');
      const s = window.s = new Stage(foe); s.g.audio.play = () => {};
      const PI = Math.PI, cmd = window.cmd = { pitch: -0.1 };
      window.square = (far = 2.2, z = 0.4) => { s.put(s.them, 0, z, PI); s.put(s.you, 0, z + far, 0); s.emptyHands(); s.run(0.4, cmd); };
      window.box = (far = 1.5, z = -0.6) => { square(far, z); s.foe = () => ({}); s.handsUp(); s.run(0.8, cmd); s.put(s.them, 0, z, PI); s.put(s.you, 0, z + far, 0); s.run(0.05, cmd); };
      window.clinch = (name, early) => { square(1.05); s.them.shield = 0; const hold = { ...cmd, aim: true, wheel: name }; s.until(() => s.you.grapple?.clinch?.act.kind === 'idle', hold); s.run(0.5, hold); s.you.stamina = 100; s.tap('defend'); s.run(1 / 60, hold); s.until(() => ['suplex', 'uchi', 'osoto', 'seoi'].includes(s.you.grapple.move), hold); s.run(early, cmd); };
      window.snap = (lens, grade = { glow: 0.34, contrast: 0.3, colour: 1.14 }) => {
        s.lens = lens; s.quiet = false; s.advance(1 / 240, cmd);
        const c = document.createElement('canvas'); c.width = s.canvas.width; c.height = s.canvas.height;
        if (grade) { const lab = new Lab(c); lab.add(s.canvas, 0, 1); lab.finish(grade); } else c.getContext('2d').drawImage(s.canvas, 0, 0);
        return c.toDataURL('image/png').split(',')[1];
      };
    }, foe);
    return page;
  }, async close() { await browser.close(); await server.close(); } };
}
export async function grid(browser, pics, cols, file, w = 480, r = 9 / 16) {
  const h = Math.round(w * r), p = await browser.newPage({ viewport: { width: cols * w, height: Math.ceil(pics.length / cols) * h } });
  await p.setContent(`<body style="margin:0;display:flex;flex-wrap:wrap">${pics.map((s, i) => `<div style="position:relative;width:${w}px;height:${h}px"><img width=${w} height=${h} src="data:image/png;base64,${s}"><b style="position:absolute;left:4px;top:2px;color:#fff;font:16px Arial">${i}</b></div>`).join('')}`);
  await p.waitForTimeout(200); await p.screenshot({ path: file }); await p.close();
}
