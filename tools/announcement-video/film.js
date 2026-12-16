// The announcement film for Simple OS 2.0 "Rigi": what is on the canvas at the time t (seconds), in both formats.
// One scene, no cuts: the camera comes down from the night sky, the train arrives, the logo follows.
'use strict';

const DURATION = 36;
const FONT = '"SOS Sans"';

const clamp01 = (x) => Math.min(1, Math.max(0, x));
const ramp = (t, a, b) => clamp01((t - a) / (b - a));              // 0 before a, 1 after b
const smooth = (x) => x * x * (3 - 2 * x);
const fade = (t, inA, inB, outA, outB) => smooth(ramp(t, inA, inB)) * (1 - smooth(ramp(t, outA, outB)));
const mix = (a, b, p) => a + (b - a) * p;

const FORMATS = {
  landscape: {
    stars: () => SCENE.starsLandscape.concat(SCENE.starsAbove), starSize: 1.5, moon: [0.30, 0.20],
    from: { sceneW: 2496, ox: -200, oy: 590 }, to: { sceneW: 1920, ox: 0, oy: 0 },
    trainFar: 3.2,                                   // how many times further away the train starts
    caption: { x: 110, y: 880, align: 'left', size: 56, gap: 76 },
    logo: { x: 580, y: 480, cap: 150, title: 62, line: 44, small: 36 },
    veil: (ctx, w, h) => { const g = ctx.createLinearGradient(0, 0, w, 0); stops(g, 0.36, 0.64); return g; },
  },
  portrait: {
    stars: () => SCENE.starsPortrait.concat(SCENE.starsAbovePortrait), starSize: 1.2, moon: [0.50, 0.03],
    from: { sceneW: 3600, ox: -1476, oy: 1379 }, to: { sceneW: 3000, ox: -1200, oy: 232.5 },
    trainFar: 1.6,
    caption: { x: 540, y: 640, align: 'center', size: 58, gap: 80 },
    logo: { x: 540, y: 500, cap: 170, title: 64, line: 46, small: 38 },
    veil: (ctx, w, h) => { const g = ctx.createLinearGradient(0, 0, 0, h); stops(g, 0.40, 0.55); return g; },
  },
};
function stops(g, full, end) {   // the dark veil behind the logo, as in the README banner
  g.addColorStop(0, rgb(C.crust, 0.88)); g.addColorStop(full, rgb(C.crust, 0.88)); g.addColorStop(end, rgb(C.crust, 0));
}

function drawFrame(ctx, format, t) {
  const f = FORMATS[format], w = ctx.canvas.width, h = ctx.canvas.height;

  // ---- the scene ----
  const cam = smooth(ramp(t, 2.5, 10));
  const arrive = ramp(t, 15, 22);                                   // the train slows down until it stands
  const distance = 1 + (f.trainFar - 1) * (1 - arrive) ** 2.2;
  drawScene(ctx, {
    sceneW: mix(f.from.sceneW, f.to.sceneW, cam), ox: mix(f.from.ox, f.to.ox, cam), oy: mix(f.from.oy, f.to.oy, cam),
    moon: f.moon, stars: f.stars(), starSize: f.starSize, time: t,
    starLight: smooth(ramp(t, 0.5, 3)), moonLight: smooth(ramp(t, 1.5, 4.5)),
    train: t < 15 ? 0 : 1 / distance,
  });
  drawGrain(ctx);
  const black = 1 - smooth(ramp(t, 0.3, 2.5)) + smooth(ramp(t, 35.3, 36));
  if (black > 0) { ctx.fillStyle = `rgba(0,0,0,${clamp01(black)})`; ctx.fillRect(0, 0, w, h); }

  // ---- captions ----
  const c = f.caption;
  const text = (str, x, y, size, color, alpha, bold = false, align = c.align) => {
    if (alpha <= 0) return;
    ctx.save();
    ctx.globalAlpha = alpha; ctx.fillStyle = color; ctx.textAlign = align; ctx.textBaseline = 'alphabetic';
    ctx.font = `${bold ? 'bold ' : ''}${size}px ${FONT}`;
    ctx.fillText(str, x, y);
    ctx.restore();
  };
  const cream = rgb(C.cream), peach = rgb(C.peach);
  text('Simple OS', c.x, c.y, c.size, cream, fade(t, 10, 10.8, 14, 14.8), true);
  text('A fast, calm Linux desktop.', c.x, c.y + c.gap, c.size * 0.8, cream, 0.9 * fade(t, 11.2, 12, 14, 14.8));
  text('A new base. Debian 13.', c.x, c.y, c.size, cream, fade(t, 16, 16.8, 21.5, 22.3));
  text('A new look.', c.x, c.y + c.gap, c.size, peach, fade(t, 18.5, 19.3, 21.5, 22.3));

  // ---- the logo ----
  const veil = smooth(ramp(t, 22.5, 24.5));
  if (veil > 0) {
    ctx.save(); ctx.globalAlpha = veil * (1 - smooth(ramp(t, 35.3, 36)));
    ctx.fillStyle = f.veil(ctx, w, h); ctx.fillRect(0, 0, w, h); ctx.restore();
  }
  const L = f.logo;
  drawWordmark(ctx, L.x, L.y, L.cap, smooth(ramp(t, 23, 25.4)), smooth(ramp(t, 24.8, 26)));
  const out = 1 - smooth(ramp(t, 35.3, 36));
  let y = L.y + L.cap * 0.55 + L.title * 1.5;
  ctx.font = `bold ${L.title}px ${FONT}`;                             // "Simple OS 2.0 Rigi": the name in peach
  const a = 'Simple OS 2.0 ', b = 'Rigi', wa = ctx.measureText(a).width, wb = ctx.measureText(b).width;
  const alpha = out * smooth(ramp(t, 26.4, 27.2));
  text(a, L.x - (wa + wb) / 2, y, L.title, cream, alpha, true, 'left');
  text(b, L.x - (wa + wb) / 2 + wa, y, L.title, peach, alpha, true, 'left');
  y += L.line * 2.0;
  text('Planned for spring 2027', L.x, y, L.line, cream, 0.9 * out * smooth(ramp(t, 29.5, 30.3)), false, 'center');
  y += L.small * 2.1;
  text('Keep it Simple.', L.x, y, L.small, peach, out * smooth(ramp(t, 31.5, 32.3)), false, 'center');
}

// Fine grain against color banding in the dark gradients (the wallpaper has it too, and video compression needs it
// even more).
let grainTile = null;
function drawGrain(ctx) {
  const n = 256;
  let seed = 12345;
  const rnd = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 4294967296; };
  if (!grainTile) {
    grainTile = new OffscreenCanvas(n, n);
    const g = grainTile.getContext('2d'), img = g.createImageData(n, n);
    for (let i = 0; i < n * n; i++) {
      const v = rnd();
      img.data[i * 4] = img.data[i * 4 + 1] = img.data[i * 4 + 2] = v < 0.5 ? 0 : 255;
      img.data[i * 4 + 3] = Math.round(Math.abs(v - 0.5) * 2 * 9);   // at most about 3.5 % black or white
    }
    g.putImageData(img, 0, 0);
  }
  // it stands still: moving grain would make the files about a hundred times bigger
  ctx.save();
  ctx.fillStyle = ctx.createPattern(grainTile, 'repeat');
  ctx.fillRect(0, 0, ctx.canvas.width, ctx.canvas.height);
  ctx.restore();
}

// The lifebuoy of the logo (make_lifebuoy): cream ring, four orange stripes on the diagonals
function drawLifebuoy(ctx, cx, cy, r, angle) {
  ctx.save();
  ctx.translate(cx, cy); ctx.rotate(angle);
  const ring = (a0, a1, color) => {
    ctx.fillStyle = color; ctx.beginPath();
    ctx.arc(0, 0, r, a0, a1); ctx.arc(0, 0, r * 0.5, a1, a0, true); ctx.closePath(); ctx.fill();
  };
  ring(0, Math.PI * 2, rgb(C.cream));
  for (const mid of [45, 135, 225, 315]) ring((mid - 25) * Math.PI / 180, (mid + 25) * Math.PI / 180, rgb(C.stripes));
  ctx.restore();
}

// The wordmark "S [lifebuoy] S" (make_wordmark), centered on (cx, cy). The lifebuoy turns in first and comes to
// rest (ring: 0..1), then the two "S" appear (letters: 0..1).
function drawWordmark(ctx, cx, cy, cap, ring, letters) {
  if (ring <= 0) return;
  ctx.save();
  ctx.font = `bold 100px ${FONT}`; ctx.textBaseline = 'alphabetic'; ctx.textAlign = 'left';
  let m = ctx.measureText('S');
  const size = 100 * cap / (m.actualBoundingBoxAscent + m.actualBoundingBoxDescent);
  ctx.font = `bold ${size}px ${FONT}`;
  m = ctx.measureText('S');
  const sw = m.actualBoundingBoxLeft + m.actualBoundingBoxRight, d = cap * 1.10, gap = size * 0.06;
  const total = sw * 2 + d + gap * 2, x0 = cx - total / 2, base = cy + cap / 2 - m.actualBoundingBoxDescent;
  if (letters > 0) {
    const g = ctx.createLinearGradient(x0, 0, x0 + total, 0);
    g.addColorStop(0, rgb(C.peach)); g.addColorStop(1, rgb(C.cream));
    ctx.fillStyle = g; ctx.globalAlpha = letters;
    ctx.fillText('S', x0 + m.actualBoundingBoxLeft, base);
    ctx.fillText('S', x0 + sw + gap + d + gap + m.actualBoundingBoxLeft, base);
  }
  ctx.globalAlpha = Math.min(1, ring * 2.5);
  drawLifebuoy(ctx, cx, cy, d / 2 * mix(0.8, 1, ring), -Math.PI * 1.25 * (1 - ring) ** 2);
  ctx.restore();
}
