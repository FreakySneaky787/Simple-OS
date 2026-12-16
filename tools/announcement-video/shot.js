// Screenshots of single frames, for checking: node shot.js <out dir> <format> <t|still> [<t> ...]
const { chromium } = require('playwright');
const path = require('path');
(async () => {
  const [outDir, format, ...times] = process.argv.slice(2);
  const browser = await chromium.launch();
  const [w, h] = format === 'portrait' ? [1080, 1920] : [1920, 1080];
  const page = await browser.newPage({ viewport: { width: w, height: h } });
  page.on('console', (m) => console.log('page:', m.text()));
  page.on('pageerror', (e) => { console.error('page error:', e.message); process.exitCode = 1; });
  for (const t of times) {
    const query = t === 'still' ? 'still=1' : `t=${t}`;
    await page.goto(`file://${path.join(__dirname, 'index.html')}?format=${format}&${query}`);
    await page.evaluate(() => window.ready);
    const file = path.join(outDir, `${format}-${t}.png`);
    await page.locator('canvas').screenshot({ path: file });
    console.log(file);
  }
  await browser.close();
})();
