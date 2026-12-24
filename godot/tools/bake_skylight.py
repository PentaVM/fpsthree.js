#!/usr/bin/env python3
"""The light the yard's four skies give, worked out once (shaders/skylight.gdshaderinc).

The engine reads its own sky twice at every pixel, for what lights a thing from all round and for what shines on it,
by steps that were a fifth of all that a phone's card did there. The skies are always the same four, so their
light is kept: one small picture each (an octahedron unfolded, 128 x 128), each smaller copy as a rougher thing sees
it, the fifth being the light from all round.
Takes the skies as the engine drew them (tools/bake_skylight.gd says how) and leaves <sky>.mips for it to pack.
Run: python3 tools/bake_skylight.py <folder>"""
import numpy as np, sys, os
D = sys.argv[1]; B = 1 / 16; N = 128
def way(size):
    c = (np.arange(size) + 0.5) / size; x, y = np.meshgrid(c, c)
    x = (x - B) / (1 - 2 * B) * 2 - 1; y = (y - B) / (1 - 2 * B) * 2 - 1
    for _ in range(2): # (past an edge it goes on where the edge is folded)
        o = np.abs(x) > 1; x, y = np.where(o, np.sign(x) * 2 - x, x), np.where(o, -y, y)
        o = np.abs(y) > 1; x, y = np.where(o, -x, x), np.where(o, np.sign(y) * 2 - y, y)
    z = 1 - np.abs(x) - np.abs(y); t = np.maximum(-z, 0)
    x = x + np.where(x >= 0, -t, t); y = y + np.where(y >= 0, -t, t)
    v = np.stack([x, z, y], -1) # (up is the middle)
    return v / np.linalg.norm(v, axis=-1, keepdims=True)
def pano(f):
    p = np.fromfile(f, np.float32).reshape(-1, 3); h = int(round((len(p) / 2) ** 0.5)); return p.reshape(h, h * 2, 3)
def dirs(h, w): # (as the engine lays a sky out: copy.glsl's panorama)
    v, u = np.meshgrid((np.arange(h) + 0.5) / h, (np.arange(w) + 0.5) / w, indexing='ij')
    a, t = u * 2 * np.pi, v * np.pi
    return np.stack([np.sin(a) * np.sin(t) * -1, np.cos(t), np.cos(a) * np.sin(t) * -1], -1), np.sin(t)
def blur(P, V, W, n, rough):
    a2 = max(rough, 1e-3) ** 4; out = np.zeros((len(n), 3)); w = W.ravel(); L = V.reshape(-1, 3).astype(np.float32); C = P.reshape(-1, 3)
    for i in range(0, len(n), 256):
        c = np.maximum(n[i:i + 256].astype(np.float32) @ L.T, 0)
        nh2 = (1 + c) * 0.5
        k = c * w / (nh2 * (a2 - 1) + 1) ** 2
        out[i:i + 256] = (k @ C) / k.sum(1, keepdims=True)
    return out
def half(P): return (P[::2, ::2] + P[1::2, ::2] + P[::2, 1::2] + P[1::2, 1::2]) / 4
if __name__ == '__main__':
    for name in sorted(f[:-4] for f in os.listdir(D) if f.endswith('.raw') and not f.endswith('_i.raw')):
        P = pano(f'{D}/{name}.raw'); Q = half(P); R = half(Q); mips = []
        for m in range(5):
            size = N >> m; n = way(size).reshape(-1, 3); rough = (m / 4) ** 2
            X = P if m == 0 else (Q if m == 1 else R); V, W = dirs(*X.shape[:2])
            if m == 0: # (as it is)
                h, w = X.shape[:2]; t = np.arccos(np.clip(n[:, 1], -1, 1)) / np.pi * h - 0.5; a = (np.arctan2(-n[:, 0], -n[:, 2]) / (2 * np.pi)) % 1 * w - 0.5
                i, j = np.floor(t).astype(int), np.floor(a).astype(int); f, g = (t - i)[:, None], (a - j)[:, None]; y = lambda k: np.clip(k, 0, h - 1)
                c = (X[y(i), j % w] * (1 - g) + X[y(i), (j + 1) % w] * g) * (1 - f) + (X[y(i + 1), j % w] * (1 - g) + X[y(i + 1), (j + 1) % w] * g) * f
            else: c = blur(X, V, W, n, rough)
            mips.append(c.reshape(size, size, 3))
        if os.path.exists(f'{D}/{name}_i.raw'): # (what the engine itself made of the light from all round: the same in all)
            E = pano(f'{D}/{name}_i.raw'); V, w = dirs(*E.shape[:2]); mine = blur(R, *dirs(*R.shape[:2]), V.reshape(-1, 3), 1.0).reshape(E.shape)
            k = (E * w[..., None]).sum((0, 1)) / (mine * w[..., None]).sum((0, 1)); mips = [x * k for x in mips]
            print(name, 'by', np.round(k, 3), ' apart then', np.round(np.abs(mine * k / np.maximum(E, 1e-9) - 1).mean(), 3))
        while mips[-1].shape[0] > 1: mips.append(half(mips[-1]))
        with open(f'{D}/{name}.mips', 'wb') as f:
            for x in mips: f.write(np.concatenate([x, np.ones(x.shape[:2] + (1,))], -1).astype(np.float16).tobytes())
