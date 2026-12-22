#!/usr/bin/env python3
"""Smoke that takes light from every side: a billowing puff simulated as a noise volume
and marched once along each of six directions, so the game's lamps (behind, above, beside
it) shade it as they would real smoke ("six-way" lighting). Writes two 8x8 flipbooks:
  textures/smoke_a.png  r: lit from the right, g: from above, b: from behind, a: coverage
  textures/smoke_b.png  r: from the left, g: from below, b: from the front, a: heat (fireballs)
"""
import numpy as np, struct, zlib, sys, os
N = 160      # volume (and frame) resolution
G = 8
rng = np.random.default_rng(7)

def noise_grid(n):
    return rng.random((n, n, n)).astype(np.float32)
LAT = [noise_grid(32) for _ in range(5)]

def vnoise(L, x, y, z):
    n = L.shape[0]
    xi, yi, zi = np.floor(x).astype(np.int32), np.floor(y).astype(np.int32), np.floor(z).astype(np.int32)
    fx, fy, fz = x - xi, y - yi, z - zi
    fx, fy, fz = [f * f * (3 - 2 * f) for f in (fx, fy, fz)]
    x0, y0, z0 = xi % n, yi % n, zi % n
    x1, y1, z1 = (x0 + 1) % n, (y0 + 1) % n, (z0 + 1) % n
    def l(a, b, t): return a + (b - a) * t
    c00 = l(L[x0, y0, z0], L[x1, y0, z0], fx); c10 = l(L[x0, y1, z0], L[x1, y1, z0], fx)
    c01 = l(L[x0, y0, z1], L[x1, y0, z1], fx); c11 = l(L[x0, y1, z1], L[x1, y1, z1], fx)
    return l(l(c00, c10, fy), l(c01, c11, fy), fz)

def fbm(x, y, z, oct=5, bil=False):
    s = 0; a = 0.5; f = 1.0
    for o in range(oct):
        v = vnoise(LAT[o % 5], x * f + o * 7.3, y * f + o * 3.1, z * f + o * 5.7)
        if bil: v = 1 - np.abs(v * 2 - 1)
        s = s + a * v; a *= 0.5; f *= 2.03
    return s

lin = (np.arange(N, dtype=np.float32) + 0.5) / N * 2 - 1
X, Y, Z = np.meshgrid(lin, lin, lin, indexing="ij")  # x right, y up, z toward the eye

def frame(f):
    t = f / (G * G - 1)
    # the puff turns over itself as it grows: the noise slides outward and up
    r = np.sqrt(X * X + Y * Y + Z * Z)
    w = t * 2.4
    s = 2.1
    wx = fbm(X * s + 3 + w * .3, Y * s - w, Z * s + 9, 3) - .5
    wy = fbm(X * s + 13, Y * s - w + 5, Z * s + 1, 3) - .5
    wz = fbm(X * s + 23, Y * s - w + 2, Z * s + 4, 3) - .5
    sc = 2.6
    n = fbm(X * sc + wx * 2.2 + 5, Y * sc - w * 1.2 + wy * 2.2, Z * sc + wz * 2.2 + w * .4, 6, True)
    grow = 0.70 + 0.12 * t
    shell = np.clip((grow - r) / 0.42, 0, 1)
    d = np.clip(shell * 1.25 + (n - 0.62) * 1.9 * (0.75 + 0.5 * t), 0, 1)
    d *= np.clip((0.97 - r) / 0.12, 0, 1)
    d = d * d * (3 - 2 * d)
    d *= 1.0 - 0.55 * t  # it thins as it spreads
    k = 7.5 * 2.0 / N * 1.7  # optical depth a voxel
    od = d * k
    T_eye = np.exp(-(np.cumsum(od[:, :, ::-1], 2)[:, :, ::-1] - od))
    a = (1 - np.exp(-od)) * T_eye
    cov = a.sum(2)
    def lit(axis, positive):
        # transmittance from the light, coming from +axis when positive, with some multiple scattering
        o = od if not positive else np.flip(od, axis)
        c = np.cumsum(o, axis) - o
        if positive: c = np.flip(c, axis)
        L = 0.72 * np.exp(-c * 0.55) + 0.28 * np.exp(-c * 0.12)
        return (a * L).sum(2) / np.maximum(cov, 1e-4)
    R, Lf, Tp, Bt, Fr, Bk = lit(0, True), lit(0, False), lit(1, True), lit(1, False), lit(2, True), lit(2, False)
    heat = (a * np.clip(n * 1.9 - 0.75, 0, 1) * np.clip(1.15 - r * 1.2, 0, 1)).sum(2) / np.maximum(cov, 1e-4)
    def img(v): return (np.clip(v, 0, 1) * 255 + .5).astype(np.uint8).T[::-1]
    return np.stack([img(R), img(Tp), img(Bk), img(cov)], -1), np.stack([img(Lf), img(Bt), img(Fr), img(heat)], -1)

def png(path, im):
    h, w, _ = im.shape
    raw = b"".join(b"\0" + im[y].tobytes() for y in range(h))
    def ch(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + ch(b"IDAT", zlib.compress(raw, 6)) + ch(b"IEND", b""))
if __name__ == "__main__":
    from multiprocessing import Pool
    A = np.zeros((G * N, G * N, 4), np.uint8); Bm = np.zeros_like(A)
    with Pool(os.cpu_count()) as pool:
        for f, (a, b) in enumerate(pool.imap(frame, range(G * G))):
            gy, gx = divmod(f, G)
            sl = (slice(gy * N, gy * N + N), slice(gx * N, gx * N + N))
            A[sl], Bm[sl] = a, b
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures")
    os.makedirs(out, exist_ok=True)
    png(os.path.join(out, "smoke_a.png"), A); png(os.path.join(out, "smoke_b.png"), Bm)
