// The Rigi night scene of Simple OS 2.0, drawn on a canvas.
// A port of make_wallpaper(day=False) in tools/gen_branding.py: same shapes, same colors, same order.
// What the video needs on top of the wallpaper is in the options: the moon can be placed, the train can be
// further away, and stars, moon and land can be faded.
'use strict';

const C = {
  crust: [0x11, 0x11, 0x1b], peach: [0xfa, 0xb3, 0x87], cream: [0xf5, 0xe0, 0xdc], white: [255, 255, 255],
  stripes: [0xfe, 0x64, 0x0b],
};
const lerp = (a, b, t) => a.map((x, i) => Math.round(x + (b[i] - x) * t));
const rgb = (c, a = 1) => `rgba(${c[0]},${c[1]},${c[2]},${a})`;

const TOP = C.crust, INK = C.crust;
const MID = lerp(C.crust, C.peach, 0.10);
const GLOW = lerp(C.crust, C.peach, 0.34);
const MOON = lerp(C.cream, C.white, 0.3);
const LAMP = lerp(C.peach, C.white, 0.75);
const HALO = lerp(GLOW, C.cream, 0.5);
const shade = (t) => lerp(GLOW, INK, t);

const LAKE_Y = 0.588;
const FX0 = 0.615, FX1 = 0.695, FY0 = 0.585, FY1 = 0.790;   // front of the train when it has arrived
const FW = FX1 - FX0, FH = FY1 - FY0;
const VP = [1.22, 0.665];                                     // vanishing point of the train body

function shore(x) {
  if (x <= 0.36) return 0.615 + 0.12 * (x / 0.36) ** 2;
  if (x < 0.40) return 0.735 + (x - 0.36) / 0.04 * 0.30;
  if (x < 0.615) return 1.05;
  // the wallpaper has a straight flank here, hidden behind the train; before the train comes it is in sight,
  // so it is a soft slope that still disappears completely behind the arrived train
  if (x < 0.72) { const p = (x - 0.615) / 0.105; return 0.80 - 0.14 * p * p * (3 - 2 * p); }
  return 0.66 - 0.02 * (x - 0.72) / 0.28;
}

function sampled(arr, x) {
  const n = arr.length - 1, f = Math.min(Math.max(x, 0), 1) * n, i = Math.min(Math.floor(f), n - 1);
  return arr[i] * (1 - (f - i)) + arr[i + 1] * (f - i);
}

function ground(x) {
  if (x <= 0.45) return 0.665 + 0.12 * (x / 0.45) ** 1.6 + sampled(SCENE.hillNoise, x) * (1 - x / 0.45);
  return 0.785 - 0.010 * (x - 0.45) / 0.55;
}

// The overhead line: one straight piece to the near mast, one from there to the right (and on, outside the picture)
function wireY(x) {
  return x <= 0.70 ? 0.255 + (0.546 - 0.255) * x / 0.70 : 0.546 + (0.600 - 0.546) * (x - 0.70) / 0.30;
}

/**
 * o.sceneW      width of the whole scene in canvas pixels (its height is 9/16 of it)
 * o.ox, o.oy    canvas position of the scene's upper left corner
 * o.moon        [x, y] in scene coordinates (wallpaper: [0.30, 0.20])
 * o.stars       list of [x, y, size, alpha]; o.starSize (default 1) scales them, o.time makes them twinkle
 * o.starLight, o.moonLight   0..1
 * o.train       scale of the train about the vanishing point: 1 = arrived, smaller = further away, 0 = no train
 */
function drawScene(ctx, o) {
  const W = o.sceneW, H = W * 9 / 16, u = W / 2560;
  const X = (x) => o.ox + x * W, Y = (y) => o.oy + y * H;
  const cw = ctx.canvas.width, ch = ctx.canvas.height;
  const [sx, sy] = o.moon;
  const line = (pts, color, width) => {
    ctx.strokeStyle = color; ctx.lineWidth = width; ctx.beginPath();
    pts.forEach(([x, y], i) => (i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)));
    ctx.stroke();
  };
  const poly = (pts, color) => {
    ctx.fillStyle = color; ctx.beginPath();
    pts.forEach(([x, y], i) => (i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)));
    ctx.closePath(); ctx.fill();
  };
  const disc = (x, y, r, color) => { ctx.fillStyle = color; ctx.beginPath(); ctx.arc(x, y, r, 0, 7); ctx.fill(); };
  const blur = (b) => `blur(${(b / 2560 * W).toFixed(2)}px)`;   // b as in soft(): 20 * ss etc.
  ctx.lineCap = 'butt'; ctx.lineJoin = 'round';

  // ---- Sky ----
  ctx.fillStyle = rgb(TOP); ctx.fillRect(0, 0, cw, ch);
  const sky = ctx.createLinearGradient(0, Y(0), 0, Y(1));
  sky.addColorStop(0, rgb(TOP)); sky.addColorStop(0.30, rgb(MID)); sky.addColorStop(0.50, rgb(GLOW));
  sky.addColorStop(1, rgb(GLOW));
  ctx.fillStyle = sky; ctx.fillRect(0, Y(0), cw, H);

  // ---- Stars and moon ----
  o.stars.forEach(([x, y, size, a], i) => {
    const twinkle = o.time === undefined ? 1 : 1 + 0.2 * Math.sin(o.time * (0.7 + (i % 7) * 0.13) + i * 2.4);
    disc(X(x), Y(y), size * u * (o.starSize || 1), rgb(C.cream, Math.min(1, a * o.starLight * twinkle)));
  });
  if (o.moonLight > 0) {
    ctx.save();
    ctx.globalAlpha = o.moonLight;
    ctx.filter = blur(80);
    for (const [r, a] of [[0.16, 35], [0.06, 70]]) disc(X(sx), Y(sy), r * H, rgb(HALO, a / 255));
    ctx.filter = 'none';
    const r = 0.028 * H;   // crescent: a disc with a second disc cut out
    ctx.beginPath(); ctx.rect(0, 0, cw, ch); ctx.arc(X(sx) + r * 0.55, Y(sy) - r * 0.15, r, 0, 7);
    ctx.clip('evenodd');
    disc(X(sx), Y(sy), r, rgb(MOON));
    ctx.restore();
  }

  // ---- Mountains ----
  const rimLight = lerp(GLOW, C.white, 0.45);
  const mountain = (fn, color, rim) => {
    const n = 1280, pts = [];
    for (let i = 0; i <= n; i++) pts.push([X(i / n), Y(fn(i / n))]);
    poly(pts.concat([[X(1), Y(1.2)], [X(0), Y(1.2)]]), color);
    for (let i = 0; i < n; i += 8) {   // edge of light, strongest close to the moon
      const a = rim * 0.45 * o.moonLight * Math.max(0, 1 - Math.abs(i / n - sx) / 0.45);
      if (a > 0.02) line(pts.slice(i, i + 9), rgb(rimLight, a), 2 * u);
    }
  };
  mountain((x) => sampled(SCENE.alps, x), rgb(shade(0.14)), 0.55);
  mountain((x) => sampled(SCENE.massif, x), rgb(shade(0.30)), 0.85);
  mountain((x) => sampled(SCENE.hills, x), rgb(shade(0.42)), 0.30);

  // ---- Lake, the moon's path on it, haze ----
  const water = ctx.createLinearGradient(0, Y(LAKE_Y), 0, Y(0.80));
  water.addColorStop(0, rgb(lerp(GLOW, C.white, 0.10))); water.addColorStop(1, rgb(lerp(GLOW, INK, 0.40)));
  ctx.fillStyle = water; ctx.fillRect(0, Y(LAKE_Y), cw, Y(0.80) - Y(LAKE_Y));
  if (o.moonLight > 0) {
    ctx.save();
    ctx.globalAlpha = o.moonLight;
    ctx.filter = blur(20);
    ctx.fillStyle = rgb(MOON, 80 / 255); ctx.beginPath();
    ctx.ellipse(X(sx), Y((LAKE_Y + 0.78) / 2), 0.018 * W, (0.78 - LAKE_Y) / 2 * H, 0, 0, 7); ctx.fill();
    ctx.filter = 'none';
    for (let i = 0; i < 9; i++) {
      const gy = LAKE_Y + 0.006 + 0.0035 * i ** 1.5, gw = 0.010 + 0.004 * i;
      line([[X(sx - gw), Y(gy)], [X(sx + gw), Y(gy)]], rgb(MOON, 70 / 255), u);
    }
    ctx.restore();
  }
  ctx.save();
  ctx.filter = blur(60);
  ctx.fillStyle = rgb(lerp(GLOW, C.white, 0.3), 90 / 255);
  ctx.fillRect(-0.1 * cw, Y(LAKE_Y - 0.012), 1.2 * cw, 0.030 * H);
  ctx.restore();

  // ---- Near shore, the meadow with its firs ----
  mountain(shore, rgb(shade(0.58)), 0.25);
  mountain(ground, rgb(shade(0.84)), 0.30);
  const tree = rgb(shade(0.92));
  for (const [tx, th] of [[0.05, 0.030], [0.075, 0.042], [0.10, 0.026], [0.19, 0.034], [0.215, 0.046],
    [0.24, 0.028], [0.33, 0.032], [0.355, 0.040]]) {
    const base = Y(ground(tx)) + u;
    [[0.55, 1.0], [0.45, 0.72], [0.34, 0.45]].forEach(([wf, hf], k) => {
      const half = th * H * wf * 0.5, top = base - th * H * hf, bottom = k ? base - th * H * (hf - 0.45) : base;
      poly([[X(tx) - half, bottom], [X(tx), top], [X(tx) + half, bottom]], tree);
    });
  }

  // ---- Track towards the viewer: ballast, sleepers, two rails and the rack ----
  const l0 = [FX0 + 0.10 * FW, FY1], l1 = [0.42, 1.01], r0 = [FX1 - 0.10 * FW, FY1], r1 = [0.85, 1.01];
  const c0 = [(l0[0] + r0[0]) / 2, FY1], c1 = [(l1[0] + r1[0]) / 2, 1.01];
  const P = (a, b, t) => [X(a[0] + (b[0] - a[0]) * t), Y(a[1] + (b[1] - a[1]) * t)];
  const dark = shade(0.92);
  poly([P(l0, l1, 0), P(r0, r1, 0), [X(r1[0] + 0.06), Y(1)], [X(l1[0] - 0.06), Y(1)]], rgb(dark));
  for (let i = 1; i < 15; i++) {
    const t = (i / 14) ** 1.7;
    line([P(l0, l1, t), P(r0, r1, t)], rgb(lerp(dark, GLOW, 0.12)), Math.max(1, (1 + 9 * t)) * u);
  }
  const rail = lerp(GLOW, C.white, 0.25);
  for (const [a, b, w] of [[l0, l1, 1.0], [r0, r1, 1.0], [c0, c1, 0.7]]) {
    for (let i = 0; i < 24; i++) {
      const t0 = i / 24, t1 = (i + 1) / 24;
      line([P(a, b, t0), P(a, b, t1)], rgb(rail, (120 + 120 * t1) / 255), Math.max(1, (1 + 5 * t1) * w) * u);
    }
  }

  // ---- Trackbed and platform along the body, in perspective; far mast ----
  const tf = (1.03 - FX1) / (VP[0] - FX1);
  const toward = (p, t) => [p[0] + (VP[0] - p[0]) * t, p[1] + (VP[1] - p[1]) * t];
  const sideS = (uu, v) => {             // a point on the side of the arrived train, in scene coordinates
    const t = tf * uu ** 0.8, a = toward([FX1, FY0], t), b = toward([FX1, FY1], t);
    return [a[0] + (b[0] - a[0]) * v, a[1] + (b[1] - a[1]) * v];
  };
  const px = ([x, y]) => [X(x), Y(y)];
  // (not in the wallpaper, where the train hides it: the ballast under the place of the train)
  poly([px([FX0, FY1]), px(VP), px(sideS(1, 1.0)), px(sideS(0, 1.0))], rgb(dark));
  poly([px(sideS(0, 1.0)), px(sideS(1, 1.0)), px(sideS(1, 1.13)), px(sideS(0, 1.13))], rgb(dark));
  for (const v of [1.035, 1.10]) line([px(sideS(0, v)), px(sideS(1, v))], rgb(rail, 150 / 255), u);
  poly([px(sideS(0, 1.13)), px(sideS(1, 1.13)), [X(1), Y(1)], [X(0.90), Y(1)]], rgb(shade(0.78)));
  const edge = lerp(GLOW, C.white, 0.2);
  line([px(sideS(0, 1.13)), px(sideS(1, 1.13))], rgb(edge, 150 / 255), 2 * u);
  line([px(sideS(0, 1.13)), [X(0.90), Y(1)]], rgb(edge, 130 / 255), 3 * u);
  const mast = rgb(shade(0.95));
  line([[X(0.865), Y(0.70)], [X(0.865), Y(0.505)]], mast, 4 * u);
  line([[X(0.865), Y(0.525)], [X(0.80), Y(0.525)]], mast, 3 * u);

  // ---- The train ----
  if (o.train > 0) drawTrain(ctx, o, { X, Y, W, u, line, poly, disc, blur, sideS });

  // ---- Overhead line and the near mast ----
  line([[X(0), Y(0.255)], [X(0.70), Y(0.546)], [X(1.0), Y(0.600)]], rgb(shade(0.97), 210 / 255), 2 * u);
  line([[X(0), Y(0.200)], [X(0.70), Y(0.505)], [X(1.0), Y(0.575)]], rgb(shade(0.97), 150 / 255), u);
  line([[X(0.578), Y(0.86)], [X(0.578), Y(0.47)]], mast, 6 * u);
  line([[X(0.578) - 2 * u, Y(0.86)], [X(0.578) - 2 * u, Y(0.47)]], rgb(lerp(GLOW, C.white, 0.3), 90 / 255), u);
  line([[X(0.578), Y(0.500)], [X(0.712), Y(0.500)]], mast, 4 * u);
  line([[X(0.578), Y(0.475)], [X(0.712), Y(0.500)]], mast, 2 * u);
}

function drawTrain(ctx, o, g) {
  const { X, Y, W, line, poly, disc, blur, sideS } = g;
  const s = o.train, u = g.u * s;
  // everything of the train shrinks towards the vanishing point: that is a train further down the same track
  const T = ([x, y]) => [X(VP[0] + (x - VP[0]) * s), Y(VP[1] + (y - VP[1]) * s)];
  const side = (uu, v) => T(sideS(uu, v));
  const rect = (x0, y0, x1, y1, color, radius = 0) => {
    const [ax, ay] = T([x0, y0]), [bx, by] = T([x1, y1]);
    ctx.fillStyle = color; ctx.beginPath();
    if (radius) ctx.roundRect(ax, ay, bx - ax, by - ay, radius); else ctx.rect(ax, ay, bx - ax, by - ay);
    ctx.fill();
  };

  // body side with a band of lit windows
  const bodyHi = lerp(C.peach, INK, 0.66), bodyLo = lerp(INK, GLOW, 0.07);
  poly([side(0, 0), side(1, 0), side(1, 0.55), side(0, 0.55)], rgb(bodyHi));
  poly([side(0, 0.55), side(1, 0.55), side(1, 1), side(0, 1)], rgb(bodyLo));
  const win = rgb(lerp(C.peach, C.white, 0.25), 230 / 255);
  for (let k = 0; k < 7; k++) {
    const a = 0.04 + k * 0.137, b = a + 0.105;
    poly([side(a, 0.14), side(b, 0.14), side(b, 0.44), side(a, 0.44)], win);
  }
  line([side(0.60, 0), side(0.60, 1)], rgb(lerp(bodyLo, INK, 0.6)), 2 * u);
  const under = rgb(lerp(INK, GLOW, 0.03));
  poly([side(0, 0.94), side(1, 0.94), side(1, 1.0), side(0, 1.0)], under);
  for (const [a, b] of [[0.05, 0.20], [0.42, 0.55], [0.66, 0.78], [0.90, 0.98]]) {
    poly([side(a, 0.93), side(b, 0.93), side(b, 1.045), side(a, 1.045)], under);
  }
  line([side(0, 0), side(1, 0)], rgb(lerp(GLOW, C.white, 0.2), 140 / 255), 2 * u);

  // front: peach livery on top fading into the dark, two windscreens, three lamps
  const frontHi = lerp(C.peach, INK, 0.48), frontLo = lerp(INK, GLOW, 0.12);
  const rad = 0.010 * W * s;
  rect(FX0, FY0, FX1, FY1, rgb(frontHi), rad);
  for (let i = 0; i < 60; i++) {
    const t = i / 59;
    rect(FX0, FY0 + FH * (0.45 + 0.30 * t), FX1, FY1, rgb(lerp(frontHi, frontLo, t), 40 / 255));
  }
  rect(FX0, FY0 + FH * 0.75, FX1, FY1, rgb(frontLo));
  for (const [wx0, wx1] of [[0.08, 0.47], [0.53, 0.92]]) {
    rect(FX0 + FW * wx0, FY0 + FH * 0.10, FX0 + FW * wx1, FY0 + FH * 0.40, rgb(lerp(INK, C.peach, 0.22)), 0.003 * W * s);
    poly([T([FX0 + FW * wx0, FY0 + FH * 0.30]), T([FX0 + FW * (wx0 + 0.16), FY0 + FH * 0.10]),
      T([FX0 + FW * (wx0 + 0.24), FY0 + FH * 0.10]), T([FX0 + FW * wx0, FY0 + FH * 0.37])],
    rgb(lerp(GLOW, C.white, 0.4), 110 / 255));
  }
  const hi = lerp(GLOW, C.white, 0.3);
  const [ax, ay] = T([FX0, FY0]), [bx, by] = T([FX1, FY1]);
  line([[ax + rad, ay], [bx - rad, ay]], rgb(hi, 200 / 255), 2 * u);
  line([[ax, ay + rad], [ax, by]], rgb(hi, 170 / 255), 2 * u);
  rect(FX0 - 0.004, FY1 - FH * 0.06, FX1 + 0.004, FY1, rgb(lerp(INK, GLOW, 0.04)));
  rect(FX0 + 0.12 * FW, FY1, FX1 - 0.12 * FW, FY1 + 0.012, rgb(lerp(INK, GLOW, 0.03)));
  const lamps = [[FX0 + FW * 0.20, FY0 + FH * 0.80, 0.045], [FX1 - FW * 0.20, FY0 + FH * 0.80, 0.045],
    [FX0 + FW * 0.50, FY0 + FH * 0.05, 0.030]];
  for (const [lx, ly, lr] of lamps) { const [x, y] = T([lx, ly]); disc(x, y, FW * lr * W * s, rgb(LAMP)); }
  ctx.save();
  ctx.filter = `blur(${(20 / 2560 * W * s).toFixed(2)}px)`;
  for (const [lx, ly, lr] of lamps) { const [x, y] = T([lx, ly]); disc(x, y, FW * lr * W * s * 4, rgb(LAMP, 80 / 255)); }
  ctx.restore();

  // pantograph: its head always lies on the overhead line above it
  const wire = rgb(shade(0.97), 210 / 255);
  const [pxl, pyl] = side(0.10, 0);
  const topY = Y(wireY((pxl - o.ox) / W));
  if (topY < pyl) {
    line([[pxl, pyl], [pxl - 0.010 * W * s, (pyl + topY) / 2], [pxl, topY]], wire, 2 * u);
    line([[pxl - 0.012 * W * s, topY], [pxl + 0.012 * W * s, topY]], wire, 2 * u);
  }
}
