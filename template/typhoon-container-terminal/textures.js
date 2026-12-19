// Textures of the people and the rifle: 4096 x 4096 colour maps painted in
// code (nothing is downloaded), each with a tiling normal map made from a
// height field. Three sheets: ripstop camouflage cloth, a synthetic-leather
// tactical glove, and hard-anodised aluminium / polymer for the AR-15.
// All three tile: the geometry's texture coordinates are laid out in metres
// (geo.js), so a blob of camouflage is the same size on a sleeve and a vest.
import * as THREE from "three";

/** Edge of the colour maps. ?tex=2048 (or 1024) for a lighter load. */
export function textureSize(renderer) {
  const asked = Number(new URLSearchParams(location.search).get("tex"));
  const most = renderer.capabilities.maxTextureSize || 4096;
  return Math.min(most, [1024, 2048, 4096].includes(asked) ? asked : 4096);
}

const make = (w, h = w) => {
  const c = document.createElement("canvas");
  c.width = w;
  c.height = h;
  return c;
};

/** Smooth blob of mean radius r with n lumps. */
function blob(g, x, y, r, rand, stretch = 1) {
  const n = 9 + Math.floor(rand() * 5);
  const rot = rand() * Math.PI * 2;
  const pts = [];
  for (let i = 0; i < n; i++) {
    const a = (i / n) * Math.PI * 2;
    const rr = r * (0.55 + rand() * 0.75);
    pts.push([Math.cos(a) * rr * stretch, Math.sin(a) * rr / stretch]);
  }
  const c = Math.cos(rot), s = Math.sin(rot);
  const P = pts.map(([px, py]) => [x + px * c - py * s, y + px * s + py * c]);
  g.beginPath();
  const mid = (a, b) => [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2];
  let m0 = mid(P[n - 1], P[0]);
  g.moveTo(m0[0], m0[1]);
  for (let i = 0; i < n; i++) {
    const m = mid(P[i], P[(i + 1) % n]);
    g.quadraticCurveTo(P[i][0], P[i][1], m[0], m[1]);
  }
  g.closePath();
  g.fill();
}
/** Draw `fn` again shifted by a size, so what runs off one edge comes in at the other. */
function wrapped(S, x, y, reach, fn) {
  for (const ox of [-S, 0, S]) {
    if (x + ox + reach < 0 || x + ox - reach > S) continue;
    for (const oy of [-S, 0, S]) {
      if (y + oy + reach < 0 || y + oy - reach > S) continue;
      fn(x + ox, y + oy);
    }
  }
}
/** A square of white noise, softened into two scales. */
function noiseTile(n, rand, grey = 128, amp = 120) {
  const base = make(n);
  const g = base.getContext("2d");
  const img = g.createImageData(n, n);
  for (let i = 0; i < n * n; i++) {
    const v = grey + (rand() - 0.5) * amp;
    img.data[i * 4] = img.data[i * 4 + 1] = img.data[i * 4 + 2] = v;
    img.data[i * 4 + 3] = 255;
  }
  g.putImageData(img, 0, 0);
  return base;
}
function overlayNoise(g, S, rand, alpha, tile = 512, mode = "overlay") {
  const t = noiseTile(tile, rand);
  const low = make(tile);
  const lg = low.getContext("2d");
  lg.imageSmoothingEnabled = true;
  const small = noiseTile(tile / 8, rand);
  lg.drawImage(small, 0, 0, tile, tile);
  lg.globalAlpha = 0.5;
  lg.drawImage(t, 0, 0);
  const p = g.createPattern(low, "repeat");
  g.save();
  g.globalCompositeOperation = mode;
  g.globalAlpha = alpha;
  g.fillStyle = p;
  g.fillRect(0, 0, S, S);
  g.restore();
}

// ---------------------------------------------------------------- the cloth
function clothCanvas(S, rand) {
  const k = S / 4096;
  const c = make(S);
  const g = c.getContext("2d");
  g.fillStyle = "#857758";
  g.fillRect(0, 0, S, S);
  // a four-colour woodland-desert camouflage, big blobs first
  const layers = [
    { col: "#b3a37d", n: 70, r: [330, 880], st: 1.5 },
    { col: "#686a45", n: 95, r: [250, 720], st: 1.7 },
    { col: "#574330", n: 80, r: [200, 560], st: 1.6 },
    { col: "#3c3d2d", n: 60, r: [110, 330], st: 1.4 },
    { col: "#2b261f", n: 70, r: [50, 190], st: 1.3 },
    { col: "#9d8e69", n: 80, r: [40, 150], st: 1.2 },
  ];
  for (const L of layers) {
    g.fillStyle = L.col;
    for (let i = 0; i < L.n; i++) {
      const r = (L.r[0] + rand() * (L.r[1] - L.r[0])) * k;
      const x = rand() * S, y = rand() * S;
      wrapped(S, x, y, r * 2, (px, py) => blob(g, px, py, r, rand, L.st));
    }
  }
  // the weave: warp and weft crossing, 6 px a thread, with a ripstop grid
  const w = make(8);
  const wg = w.getContext("2d");
  wg.fillStyle = "#fff";
  wg.fillRect(0, 0, 8, 8);
  wg.fillStyle = "rgba(0,0,0,0.20)";
  wg.fillRect(0, 3, 8, 1);
  wg.fillRect(3, 0, 1, 8);
  wg.fillStyle = "rgba(0,0,0,0.10)";
  wg.fillRect(0, 7, 8, 1);
  wg.fillRect(7, 0, 1, 8);
  g.save();
  g.globalCompositeOperation = "multiply";
  g.fillStyle = g.createPattern(w, "repeat");
  g.fillRect(0, 0, S, S);
  g.restore();
  g.save();
  g.globalAlpha = 0.16;
  g.strokeStyle = "#e8e0c8";
  g.lineWidth = 3 * k + 0.5;
  const step = Math.max(24, Math.round(96 * k));
  for (let p = 0; p < S; p += step) {
    g.beginPath(); g.moveTo(p, 0); g.lineTo(p, S); g.stroke();
    g.beginPath(); g.moveTo(0, p); g.lineTo(S, p); g.stroke();
  }
  g.restore();
  overlayNoise(g, S, rand, 0.55);
  // old wear, mud and oil: wide soft stains
  for (let i = 0; i < 40; i++) {
    const x = rand() * S, y = rand() * S, r = (200 + rand() * 600) * k;
    wrapped(S, x, y, r, (px, py) => {
      const gr = g.createRadialGradient(px, py, 0, px, py, r);
      gr.addColorStop(0, `rgba(25,20,14,${0.06 + rand() * 0.1})`);
      gr.addColorStop(1, "rgba(25,20,14,0)");
      g.fillStyle = gr;
      g.fillRect(px - r, py - r, r * 2, r * 2);
    });
  }
  return c;
}
// ---------------------------------------------------------------- the glove
function gloveCanvas(S, rand) {
  const k = S / 4096;
  const c = make(S);
  const g = c.getContext("2d");
  g.fillStyle = "#4b4235"; // dark coyote
  g.fillRect(0, 0, S, S);
  // synthetic-leather grain: thousands of small soft cells
  for (let i = 0; i < 26000 * k * k * 4; i++) {
    const x = rand() * S, y = rand() * S, r = (5 + rand() * 11) * Math.max(0.5, k * 1.5);
    const v = rand();
    g.fillStyle = v < 0.5 ? `rgba(0,0,0,${0.10 + rand() * 0.14})` : `rgba(255,236,200,${0.04 + rand() * 0.07})`;
    wrapped(S, x, y, r, (px, py) => {
      g.beginPath();
      g.ellipse(px, py, r, r * (0.6 + rand() * 0.4), rand() * 3, 0, Math.PI * 2);
      g.fill();
    });
  }
  // perforations: a grid of dark pin holes (the vented back of the hand)
  g.fillStyle = "rgba(8,7,5,0.55)";
  const pitch = Math.max(14, Math.round(44 * k));
  for (let y = pitch / 2; y < S; y += pitch)
    for (let x = ((y / pitch) % 2) * (pitch / 2) + pitch / 2; x < S; x += pitch) {
      g.beginPath();
      g.arc(x, y, Math.max(2, 5.5 * k), 0, Math.PI * 2);
      g.fill();
    }
  // wear on the high spots, rain-dark stains and dirt
  for (let i = 0; i < 90; i++) {
    const x = rand() * S, y = rand() * S, r = (120 + rand() * 520) * k;
    wrapped(S, x, y, r, (px, py) => {
      const gr = g.createRadialGradient(px, py, 0, px, py, r);
      const dark = rand() < 0.6;
      gr.addColorStop(0, dark ? `rgba(8,6,4,${0.08 + rand() * 0.14})` : `rgba(150,130,100,${0.05 + rand() * 0.08})`);
      gr.addColorStop(1, "rgba(0,0,0,0)");
      g.fillStyle = gr;
      g.fillRect(px - r, py - r, r * 2, r * 2);
    });
  }
  overlayNoise(g, S, rand, 0.4, 512);
  return c;
}
// ---------------------------------------------------------------- the rifle
function metalCanvas(S, rand) {
  const k = S / 4096;
  const c = make(S);
  const g = c.getContext("2d");
  g.fillStyle = "#35373a";
  g.fillRect(0, 0, S, S);
  // bead-blast / hard-anodise stipple
  overlayNoise(g, S, rand, 0.9, 512);
  for (let i = 0; i < 90000 * k * k * 4; i++) {
    const x = rand() * S, y = rand() * S;
    g.fillStyle = rand() < 0.5 ? "rgba(0,0,0,0.20)" : "rgba(210,215,225,0.07)";
    g.fillRect(x, y, Math.max(1, 3 * k * 2), Math.max(1, 3 * k * 2));
  }
  // handling wear: long thin scratches that catch the light, and small nicks
  g.lineCap = "round";
  for (let i = 0; i < 2600; i++) {
    const x = rand() * S, y = rand() * S, len = (20 + rand() * 330) * k, a = rand() * Math.PI;
    g.strokeStyle = `rgba(${150 + rand() * 80},${152 + rand() * 78},${158 + rand() * 80},${0.07 + rand() * 0.2})`;
    g.lineWidth = Math.max(1, (1 + rand() * 2.2) * k * 1.5);
    wrapped(S, x, y, len, (px, py) => {
      g.beginPath();
      g.moveTo(px, py);
      g.lineTo(px + Math.cos(a) * len, py + Math.sin(a) * len);
      g.stroke();
    });
  }
  // oil, fingerprints and rain: soft blotches
  for (let i = 0; i < 110; i++) {
    const x = rand() * S, y = rand() * S, r = (60 + rand() * 360) * k;
    wrapped(S, x, y, r, (px, py) => {
      const gr = g.createRadialGradient(px, py, 0, px, py, r);
      gr.addColorStop(0, rand() < 0.5 ? `rgba(0,0,0,${0.08 + rand() * 0.15})` : `rgba(190,190,200,${0.03 + rand() * 0.05})`);
      gr.addColorStop(1, "rgba(0,0,0,0)");
      g.fillStyle = gr;
      g.fillRect(px - r, py - r, r * 2, r * 2);
    });
  }
  return c;
}

// ---------------------------------------------------------------- normal maps
/** A tiling normal map from a height function h(x, y) of a tile n pixels across. */
function normalMap(n, height, strength) {
  const hmap = new Float32Array(n * n);
  for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) hmap[y * n + x] = height(x, y);
  const c = make(n);
  const g = c.getContext("2d");
  const img = g.createImageData(n, n);
  const at = (x, y) => hmap[((y + n) % n) * n + ((x + n) % n)];
  for (let y = 0; y < n; y++)
    for (let x = 0; x < n; x++) {
      const dx = (at(x + 1, y) - at(x - 1, y)) * strength, dy = (at(x, y + 1) - at(x, y - 1)) * strength;
      const l = Math.hypot(dx, dy, 1);
      const o = (y * n + x) * 4;
      img.data[o] = (-dx / l) * 127.5 + 127.5;
      img.data[o + 1] = (dy / l) * 127.5 + 127.5; // y down in the image = +v up
      img.data[o + 2] = (1 / l) * 127.5 + 127.5;
      img.data[o + 3] = 255;
    }
  g.putImageData(img, 0, 0);
  return c;
}
const hash = (x, y, s = 0) => {
  let h = (x * 374761393 + y * 668265263 + s * 2147483647) | 0;
  h = (h ^ (h >>> 13)) * 1274126177;
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
};
const vnoise = (x, y, s) => {
  const xi = Math.floor(x), yi = Math.floor(y), fx = x - xi, fy = y - yi;
  const u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
  const a = hash(xi, yi, s), b = hash(xi + 1, yi, s), c = hash(xi, yi + 1, s), d = hash(xi + 1, yi + 1, s);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
};
/** Value noise that tiles over `n` pixels with `cells` cells across. */
const tnoise = (x, y, n, cells, s) => {
  const f = cells / n, X = x * f, Y = y * f;
  const xi = Math.floor(X), yi = Math.floor(Y), fx = X - xi, fy = Y - yi;
  const u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
  const w = (i, j) => hash(((i % cells) + cells) % cells, ((j % cells) + cells) % cells, s);
  const a = w(xi, yi), b = w(xi + 1, yi), c = w(xi, yi + 1), d = w(xi + 1, yi + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
};
const clothHeight = (n) => (x, y) => {
  // plain weave, a thread four pixels wide, over and under
  const tx = Math.floor(x / 4), ty = Math.floor(y / 4);
  const over = (tx + ty) & 1;
  const fx = (x % 4) / 4, fy = (y % 4) / 4;
  const warp = Math.sin(Math.PI * fy) * 0.5, weft = Math.sin(Math.PI * fx) * 0.5;
  const rip = x % 64 < 3 || y % 64 < 3 ? 0.35 : 0;
  return (over ? warp + 0.25 : weft) + rip + tnoise(x, y, n, 16, 3) * 0.25;
};
const gloveHeight = (n) => (x, y) => {
  // grain of cells, and the perforations pressed in
  let h = 0;
  const cells = 64;
  const f = cells / n;
  const X = x * f, Y = y * f, xi = Math.floor(X), yi = Math.floor(Y);
  let best = 9;
  for (let j = -1; j <= 1; j++)
    for (let i = -1; i <= 1; i++) {
      const cx = xi + i + hash((xi + i + cells) % cells, (yi + j + cells) % cells, 5), cy = yi + j + hash((xi + i + cells) % cells, (yi + j + cells) % cells, 6);
      best = Math.min(best, Math.hypot(X - cx, Y - cy));
    }
  h += Math.min(1, best) * 0.8;
  const px = (x % 32) - 16, py = (y % 32) - 16;
  if (Math.hypot(px, py) < 3.6) h -= 1.4;
  return h + tnoise(x, y, n, 32, 9) * 0.3;
};
const metalHeight = (n) => (x, y) => {
  const fine = hash(x, y, 2) * 0.5 + tnoise(x, y, n, 128, 4) * 0.5;
  const long = tnoise(x * 0.2, y * 6, n, 8, 7) * 0.12;
  return fine * 0.9 + long;
};

const tex = (canvas, { srgb, anisotropy, repeat = 1 }) => {
  const t = new THREE.CanvasTexture(canvas);
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.colorSpace = srgb ? THREE.SRGBColorSpace : THREE.NoColorSpace;
  t.anisotropy = anisotropy;
  t.repeat.set(repeat, repeat);
  t.generateMipmaps = true;
  t.minFilter = THREE.LinearMipmapLinearFilter;
  return t;
};

/** Paint the three sheets. Returns { cloth, glove, metal } each { map, normal }. */
export function paintSheets({ renderer, rand }) {
  const S = textureSize(renderer);
  const N = Math.min(1024, S);
  const aniso = Math.min(8, renderer.capabilities.getMaxAnisotropy());
  const out = {};
  const sheets = [
    ["cloth", clothCanvas, clothHeight, 1.1, 5],
    ["glove", gloveCanvas, gloveHeight, 1.6, 5],
    ["metal", metalCanvas, metalHeight, 1.2, 6],
  ];
  for (const [name, paint, height, strength, rep] of sheets) {
    out[name] = {
      map: tex(paint(S, rand), { srgb: true, anisotropy: aniso }),
      normal: tex(normalMap(N, height(N), strength), { srgb: false, anisotropy: aniso, repeat: rep }),
      size: S,
    };
  }
  return out;
}
