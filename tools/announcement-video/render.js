// Renders the announcement video: node render.js landscape|portrait
// Steps through all frames in Chromium (Playwright) and pipes them as PNG to ffmpeg.
// Result: out/simple-os-2.0-rigi-<format>.mp4 (H.264, 30 fps, no sound).
const { chromium } = require('playwright');
const { spawn } = require('child_process');
const fs = require('fs');
const path = require('path');

const FPS = 30;

(async () => {
  const format = process.argv[2];
  if (!['landscape', 'portrait'].includes(format)) {
    console.error('usage: node render.js landscape|portrait');
    process.exit(2);
  }
  const [width, height] = format === 'portrait' ? [1080, 1920] : [1920, 1080];
  const outDir = path.join(__dirname, 'out');
  fs.mkdirSync(outDir, { recursive: true });
  const out = path.join(outDir, `simple-os-2.0-rigi-${format}.mp4`);

  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 });
  page.on('pageerror', (e) => { console.error('page error:', e.message); process.exit(1); });
  await page.goto(`file://${path.join(__dirname, 'index.html')}?format=${format}&t=0`);
  await page.evaluate(() => window.ready);            // fonts are loaded: no frame with a fallback font
  const duration = await page.evaluate(() => DURATION);
  const frames = Math.round(duration * FPS);

  const ffmpeg = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(FPS),
    '-c:v', 'png', '-i', '-', '-an', '-c:v', 'libx264', '-preset', 'slow', '-crf', '17',
    '-vf', 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p',
    '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-color_range', 'tv',
    '-movflags', '+faststart', out], { stdio: ['pipe', 'inherit', 'inherit'] });
  const done = new Promise((resolve, reject) => ffmpeg.on('exit', (c) => (c ? reject(new Error(`ffmpeg: ${c}`)) : resolve())));

  for (let i = 0; i < frames; i++) {
    await page.evaluate((t) => window.renderAt(t), i / FPS);
    const png = await page.screenshot({ type: 'png' });
    if (!ffmpeg.stdin.write(png)) await new Promise((r) => ffmpeg.stdin.once('drain', r));
    if (i % 150 === 0) console.log(`${format}: frame ${i} of ${frames}`);
  }
  ffmpeg.stdin.end();
  await done;
  await browser.close();
  console.log(out);
})();
