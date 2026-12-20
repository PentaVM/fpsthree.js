// The low-poly packs come with a 512 px colour map and nothing else. From it:
//   base   upscaled to 1024 (Lanczos) and sharpened a little
//   mr     roughness (G) and metalness (B), from what each texel looks like:
//          bare steel (grey, bright), blued or coated steel (dark, neutral),
//          wood (warm, saturated), polymer (the rest); varied by a fine noise
//          so a surface is not one flat sheen
//   normal the colour map's fine detail (stamped lettering, checkering, tool
//          marks) as relief, plus a faint grain
import sharp from "sharp";

const hash = (x, y) => {
  let h = (x * 374761393 + y * 668265263) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967295;
};
function vnoise(x, y, s) {
  const xi = Math.floor(x / s), yi = Math.floor(y / s), fx = x / s - xi, fy = y / s - yi;
  const u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
  const a = hash(xi, yi), b = hash(xi + 1, yi), c = hash(xi, yi + 1), d = hash(xi + 1, yi + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}

export const CLASSES = {
  bright: { metal: 0.92, rough: 0.34 }, // bare or stainless steel
  dark: { metal: 0.55, rough: 0.48 }, // blued, parkerized, Cerakote over steel
  wood: { metal: 0.0, rough: 0.56 },
  polymer: { metal: 0.0, rough: 0.66 },
};

/**
 * img: Buffer (png/jpg). opts.classify(h, s, v) -> class name overrides the default rules;
 * opts.classes: per-gun values; opts.size (1024).
 */
export async function enhance(img, opts = {}) {
  const size = opts.size ?? 1024;
  const C = { ...CLASSES, ...(opts.classes || {}) };
  const base = await sharp(img).resize(size, size, { kernel: "lanczos3" }).sharpen({ sigma: 0.6, m1: 0.25, m2: 0.8 }).removeAlpha().raw().toBuffer({ resolveWithObject: true });
  const W = base.info.width, H = base.info.height, px = base.data;
  const lum = new Float32Array(W * H);
  const mr = Buffer.alloc(W * H * 3);
  for (let i = 0; i < W * H; i++) {
    const r = px[i * 3] / 255, g = px[i * 3 + 1] / 255, b = px[i * 3 + 2] / 255;
    const mx = Math.max(r, g, b), mn = Math.min(r, g, b), v = mx, s = mx > 0 ? (mx - mn) / mx : 0;
    let h = 0;
    if (mx > mn) h = mx === r ? ((g - b) / (mx - mn)) % 6 : mx === g ? (b - r) / (mx - mn) + 2 : (r - g) / (mx - mn) + 4;
    h = (h * 60 + 360) % 360;
    lum[i] = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    let cls = opts.classify?.(h, s, v, i % W / W, Math.floor(i / W) / H);
    if (!cls) cls = s > 0.32 && (h < 55 || h > 330) ? "wood" : s > 0.2 ? "polymer" : v > 0.5 ? "bright" : v < 0.12 ? "polymer" : "dark";
    const c = C[cls];
    const x = i % W, y = (i / W) | 0;
    const n = vnoise(x, y, 23) * 0.6 + vnoise(x, y, 6) * 0.4;
    // the darker a metal texel, the more worn-smooth it is not: a little rougher
    mr[i * 3] = 255;
    mr[i * 3 + 1] = Math.round(255 * Math.min(1, Math.max(0.05, c.rough + (n - 0.5) * 0.16 + (cls === "dark" ? (0.3 - v) * 0.15 : 0))));
    mr[i * 3 + 2] = Math.round(255 * c.metal);
  }
  // relief from the colour's fine detail: a high-pass of the luminance (big shapes are the light baked in)
  const blur = await sharp(Buffer.from(lum.map((l) => l * 255)), { raw: { width: W, height: H, channels: 1 } }).blur(3).raw().toBuffer();
  const hgt = new Float32Array(W * H);
  for (let i = 0; i < W * H; i++) {
    const x = i % W, y = (i / W) | 0;
    hgt[i] = (lum[i] - blur[i] / 255) + (vnoise(x, y, 1.7) - 0.5) * 0.012;
  }
  const nrm = Buffer.alloc(W * H * 3);
  const k = opts.relief ?? 0.9;
  const at = (x, y) => hgt[((y + H) % H) * W + ((x + W) % W)];
  for (let y = 0; y < H; y++)
    for (let x = 0; x < W; x++) {
      const dx = (at(x + 1, y) - at(x - 1, y)) * k, dy = (at(x, y + 1) - at(x, y - 1)) * k;
      const l = Math.hypot(dx, dy, 1);
      const i = (y * W + x) * 3;
      nrm[i] = Math.round((-dx / l * 0.5 + 0.5) * 255);
      nrm[i + 1] = Math.round((dy / l * 0.5 + 0.5) * 255);
      nrm[i + 2] = Math.round((1 / l * 0.5 + 0.5) * 255);
    }
  const enc = (buf, ch, q) => sharp(buf, { raw: { width: W, height: H, channels: ch } }).webp({ quality: q, effort: 5 }).toBuffer();
  return {
    base: { image: new Uint8Array(await enc(px, 3, 90)), mime: "image/webp" },
    mr: { image: new Uint8Array(await enc(mr, 3, 86)), mime: "image/webp" },
    normal: { image: new Uint8Array(await enc(nrm, 3, 92)), mime: "image/webp" },
  };
}
