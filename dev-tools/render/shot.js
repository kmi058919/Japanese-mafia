const { chromium } = require('playwright');
(async () => {
  const views = JSON.parse(process.argv[2]);
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await browser.newPage({ viewport: { width: 1600, height: 900 } });
  page.on('console', m => { if (m.type() === 'error') console.log('console:', m.text()); });
  page.on('pageerror', e => console.log('pageerror:', e.message));
  for (const [name, q] of views) {
    await page.goto('http://127.0.0.1:8765/index.html?' + q);
    await page.waitForFunction('window.__done === true', null, { timeout: 120000 });
    await page.screenshot({ path: `shots/${name}.png` });
    console.log('saved', name);
  }
  await browser.close();
})();
