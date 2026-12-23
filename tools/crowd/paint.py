"""The dead's skins and clothes: MakeHuman's own textures gone over by where each texel lies on the body."""
import numpy as np
import numba as nb
import cv2

@nb.njit(parallel=True, cache=True)
def _noise(p, f, seed, lat):
    n = p.shape[0]
    o = np.empty(n, np.float32)
    s = lat.shape[0] - 1
    for i in nb.prange(n):
        x, y, z = p[i, 0] * f + seed * 7.13, p[i, 1] * f + seed * 3.71, p[i, 2] * f + seed * 5.17
        a, b, c = int(np.floor(x)), int(np.floor(y)), int(np.floor(z))
        u, v, w = x - a, y - b, z - c
        u, v, w = u * u * (3 - 2 * u), v * v * (3 - 2 * v), w * w * (3 - 2 * w)
        t = 0.0
        for d in range(8):
            i0, i1, i2 = d & 1, (d >> 1) & 1, d >> 2
            t += lat[(a + i0) & s, (b + i1) & s, (c + i2) & s] * (u if i0 else 1 - u) * (v if i1 else 1 - v) * (w if i2 else 1 - w)
        o[i] = t
    return o

LAT = np.random.default_rng(4).random((64, 64, 64)).astype(np.float32)

def fbm(p, f, seed=0, oct=4, gain=0.5):
    q = p.reshape(-1, 3).astype(np.float32)
    o = np.zeros(len(q), np.float32)
    a = t = 1.0
    for k in range(oct):
        o += a * _noise(q, f, seed + k * 1.7, LAT)
        a *= gain
        f *= 2.03
    return (o / sum(gain ** k for k in range(oct))).reshape(p.shape[:-1])

def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def mix(a, b, t):
    return a + (np.asarray(b, np.float32) - a) * t[..., None]

@nb.njit(cache=True)
def _raster(uv, val, size, out, hit):
    for t in range(uv.shape[0]):
        x0, y0, x1, y1, x2, y2 = uv[t, 0, 0] * size, uv[t, 0, 1] * size, uv[t, 1, 0] * size, uv[t, 1, 1] * size, uv[t, 2, 0] * size, uv[t, 2, 1] * size
        ar = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
        if abs(ar) < 1e-9:
            continue
        for y in range(max(0, int(min(y0, y1, y2)) - 1), min(size - 1, int(max(y0, y1, y2)) + 1) + 1):
            for x in range(max(0, int(min(x0, x1, x2)) - 1), min(size - 1, int(max(x0, x1, x2)) + 1) + 1):
                w1 = ((x + .5 - x0) * (y2 - y0) - (x2 - x0) * (y + .5 - y0)) / ar
                w2 = ((x1 - x0) * (y + .5 - y0) - (x + .5 - x0) * (y1 - y0)) / ar
                w0 = 1 - w1 - w2
                if w0 < -.02 or w1 < -.02 or w2 < -.02:
                    continue
                for k in range(out.shape[2]):
                    out[y, x, k] = w0 * val[t, 0, k] + w1 * val[t, 1, k] + w2 * val[t, 2, k]
                hit[y, x] = 1

def places(uv, pos, size=2048):
    """Where on the body each texel lies (corner uvs, v down, and positions: triangles, 3, ..), spread a little past the seams."""
    out = np.zeros((size, size, 3), np.float32)
    hit = np.zeros((size, size), np.uint8)
    _raster(uv.astype(np.float64), pos.astype(np.float64), size, out, hit)
    # (outwards, so that what is painted runs over the borders)
    d, lab = cv2.distanceTransformWithLabels(1 - hit, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    ys, xs = np.nonzero(hit)
    at = np.zeros(lab.max() + 1, np.int64)
    at[lab[ys, xs]] = np.arange(len(ys))
    near = at[lab]
    out = out[ys[near], xs[near]]
    # metres to a texel
    gx = np.linalg.norm(np.diff(out, axis=1), axis=2)[:, :][hit[:, 1:] > 0]
    gx = gx[(gx > 1e-6) & (gx < 0.01)]
    return out, hit > 0, float(np.median(gx))

def relief(h, texel, k=1.0):
    """A height (metres) as a normal map, x right, y up (the engine's)."""
    h = np.ascontiguousarray(h, np.float32)
    gx = cv2.Sobel(h, cv2.CV_32F, 1, 0, ksize=3) / 8 / texel * k
    gy = cv2.Sobel(h, cv2.CV_32F, 0, 1, ksize=3) / 8 / texel * k
    n = np.stack([-gx, gy, np.ones_like(h)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)

def meat(p, s=0):
    """Flesh laid open."""
    a, b = fbm(p, 260, 31 + s), fbm(p * [1, .35, 1], 520, 33 + s, 3)
    c = mix(np.full(p.shape, [0.20, 0.022, 0.018], np.float32), [0.42, 0.075, 0.055], ss(.35, .7, a))
    c = mix(c, [0.62, 0.42, 0.26], ss(.68, .82, b) * .7) # (fat)
    return mix(c, [0.06, 0.008, 0.008], ss(.55, .3, a) * .8)

BLOOD = np.array([0.23, 0.018, 0.014], np.float32)
DRY = np.array([0.105, 0.022, 0.016], np.float32)

def skin(img, p, hit, texel, eyes, mouth, wounds, seed, dark=False):
    """img: sRGB 0..1; wounds: [(place, radius)]"""
    c = img.astype(np.float32)
    l = c @ np.array([.3, .59, .11], np.float32)
    soft = cv2.GaussianBlur(l, (0, 0), 3)
    pores = l - soft
    # the blood gone out of it
    pale = np.array([0.80, 0.83, 0.70], np.float32) * (1.0 if not dark else .92)
    c = mix(c, (l[..., None] ** 1.08) * pale, np.full(l.shape, .70 if not dark else .5, np.float32))
    c = c + pores[..., None] * .5
    m = fbm(p, 16, seed)
    c = c * (1 - ss(.46, .72, m)[..., None] * (1 - np.array([.70, .60, .66], np.float32)))
    c = c * (1 - ss(.5, .75, fbm(p, 34, seed + 5))[..., None] * (1 - np.array([.80, .86, .66], np.float32)))
    # what is left of the veins shows
    r = 1 - np.abs(2 * fbm(p, 26, seed + 9, 3) - 1) * 1.0
    r2 = 1 - np.abs(2 * fbm(p, 52, seed + 12, 2) - 1)
    v = np.maximum(ss(.955, .995, r), .7 * ss(.965, 1.0, r2)) * ss(.42, .62, fbm(p, 7, seed + 3))
    c = mix(c, [.23, .20, .30], v * .55)
    h = -v * -0.0004 + pores * 0.0011
    # the eyes sunk
    for e in eyes:
        d = np.linalg.norm((p - e - [0, -.004, 0]) * [1, 1.15, .8], axis=-1)
        c = mix(c, c * [.40, .27, .30], ss(.036, .013, d) * .9)
    d = np.linalg.norm((p - mouth) * [.8, 1.6, .7], axis=-1)
    c = mix(c, c * [.50, .30, .32], ss(.034, .016, d) * .8)
    # sores
    s = fbm(p, 60, seed + 21, 3)
    at = ss(.55, .75, fbm(p, 9, seed + 22))
    k = ss(.66, .74, s) * at
    c = mix(c, c * [.72, .34, .30], ss(.58, .70, s) * at * .8)
    c = mix(c, [.17, .03, .025], k * .85)
    h -= k * .0008
    # torn places
    for i, (q, rad) in enumerate(wounds):
        d = np.linalg.norm(p - q, axis=-1) / rad
        near = d < 3
        if not near.any():
            continue
        e = d + (fbm(p, 2.4 / rad, seed + 40 + i, 3) - .5) * 1.1
        c = mix(c, c * [.62, .38, .48], ss(1.9, 1.1, e) * .85)
        c = mix(c, c * [.95, .9, .55], ss(2.6, 1.8, e) * ss(1.5, 1.9, e) * .5)
        inside = ss(1.03, .93, e)
        c = mix(c, meat(p, i), inside)
        c = mix(c, [.13, .015, .013], ss(1.12, 1.0, e) * ss(.82, .95, e) * .9)
        h += -.0045 * inside + .0012 * ss(1.25, 1.02, e) * (1 - inside) + inside * (fbm(p, 420, 51, 2) - .5) * .0026
    # blood: of the mouth, down the chin and the neck; on the hands
    q = p - mouth
    n = fbm(p * [1, .22, 1], 95, seed + 60, 3)
    big = fbm(p, 38, seed + 63, 3) - .5 # (a face has fed: to one side, up a cheek, not a beard)
    q = q + np.stack([big * .075 + .008 * np.sin(seed * 2.1), (fbm(p, 31, seed + 64, 3) - .5) * .05, 0 * big], -1)
    drip = ss(.034, .010, np.abs(q[..., 0]) - .016 * (n - .5) * 4) * ss(-.17 - .05 * n, -.05, q[..., 1]) * ss(.012, -.004, q[..., 1]) * (q[..., 2] > -.09)
    b = np.maximum(ss(.44, .60, n + .20 * drip) * drip, ss(.036, .018, np.linalg.norm(q * [.9, 1.35, .8], axis=-1) + (n - .5) * .03))
    b *= (q[..., 2] > -.10)
    c, h = bleed(c, h, p, b, seed)
    return c, h

def bleed(c, h, p, b, seed):
    d = fbm(p, 120, seed + 70, 3)
    col = mix(np.full(p.shape, DRY, np.float32), BLOOD, ss(.40, .72, .55 * d + .45 * fbm(p, 21, seed + 71, 3)))
    thin = ss(.30, .62, fbm(p, 34, seed + 72, 3)) # (where it lies thin what is under it shows)
    c = mix(c, mix(c * [.62, .20, .17], col, .35 + .65 * thin), np.clip(b, 0, 1) * .95)
    return c, h + np.clip(b, 0, 1) * .00025

def hands(c, h, p, at, reach, seed):
    """at: [(wrist, fingertips' way)]: soaked beyond the wrist, less up the arm."""
    b = np.zeros(p.shape[:-1], np.float32)
    n = fbm(p, 55, seed + 80, 4)
    for w, way in at:
        k = (p - w) @ way
        near = np.linalg.norm(p - w - way * .06, axis=-1) < .26
        b = np.maximum(b, near * ss(.60, .40, n + .28 * ss(.09, -.09, k) * 1.0 - .10))
    return bleed(c, h, p, b * reach, seed)

def cloth(img, p, hit, texel, chest, seed, blood=1.0, dirt=1.0, tears=1.0):
    c = img.astype(np.float32)
    l = c.mean(-1)
    h = np.zeros(l.shape, np.float32)
    # worn and never washed again
    c = c * (0.86 - .10 * ss(.35, .7, fbm(p, 5, seed + 1))[..., None])
    d = ss(.42, .74, fbm(p, 7, seed + 2, 5) + .22 * ss(.55, .0, p[..., 1]) + .10 * ss(.35, .0, p[..., 1])) * dirt
    c = mix(c, np.array([.17, .125, .08], np.float32) * (.55 + .7 * l[..., None]), d * .68)
    c = mix(c, np.array([.055, .048, .042], np.float32), ss(.60, .80, fbm(p, 13, seed + 3, 4)) * .55 * dirt)
    # what ran down from the mouth and what came off others
    n = fbm(p, 11, seed + 4, 5)
    f = p - chest
    front = np.exp(-(f[..., 0] / .15) ** 2 - np.maximum(f[..., 1], 0) ** 2 / .02 - (np.minimum(f[..., 1], 0) / .34) ** 2) * ss(-.09, .05, f[..., 2])
    run = fbm(p * [1, .16, 1], 60, seed + 5, 3)
    b = ss(.60, .68, n + .30 * front * blood + .05 * (run - .5)) * blood
    b = np.maximum(b, ss(.60, .72, run) * ss(.25, .55, front) * .9 * blood)
    spots = ss(.735, .765, fbm(p, 46, seed + 6, 2)) * ss(.45, .62, fbm(p, 5, seed + 7))
    c, h = bleed(c, h, p, np.maximum(b, spots * .9 * blood), seed)
    # rents, and the flesh under them
    t = fbm(p * [1, .5, 1], 17, seed + 8, 4)
    k = ss(.735, .75, t) * tears
    c = mix(c, c * .35, ss(.705, .735, t) * tears * .8)
    c = mix(c, meat(p, 9) * .8, k)
    h += -.0022 * k + .0006 * ss(.70, .735, t) * (1 - k) * tears
    return c, h
