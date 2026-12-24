#!/usr/bin/env python3
"""What the years have done to the containers' paint, worked out once, and the shape of their walls.

shaders/container_body.gdshaderinc read nine heaps of noise at every pixel of a wall. They are the same
heaps here, laid on a sheet of 16 x 4 m that repeats; each box has it moved its own way:
  wear_a.res   how faded, pits, what creeps up from the ground, the frames' rust
  wear_b.res   streaks from the top rail, grime, the colour of the rust, paint worn off the letters
(each smaller copy of a sheet is made from the noise as it averages there, and not from the copy before, so that
from afar a wall is as it was) and
  ribs.res     how a pixel of a corrugated wall leans, by where it is, how wide it is and from where it is seen
Run: python3 tools/bake_wear.py /tmp/wear && godot --path godot -s tools/bake_wear.gd -- /tmp/wear"""
import numpy as np, os, sys
out = sys.argv[1] if len(sys.argv) > 1 else '/tmp/wear'
os.makedirs(out, exist_ok=True)
r = np.random.default_rng(77)
W, H, SUB = 2048, 512, 2

def octave(nx, ny):
    g = r.random((ny, nx), dtype=np.float32)
    def ax(n, size):
        x = (np.arange(size * SUB, dtype=np.float32) + 0.5) * n / (size * SUB)
        i = np.floor(x).astype(int); f = x - i; return i % n, (i + 1) % n, f * f * (3 - 2 * f)
    i, i1, u = ax(nx, W); j, j1, v = ax(ny, H)
    a = g[j][:, i] * (1 - u) + g[j][:, i1] * u
    b = g[j1][:, i] * (1 - u) + g[j1][:, i1] * u
    s = a * (1 - v)[:, None] + b * v[:, None]
    return s.reshape(H, SUB, W, SUB).mean((1, 3))

def fbm(per_x, per_y, n):
    nx, ny = max(1, round(per_x * 16)), max(1, round(per_y * 4)); s = 0; a = 0.5
    for _ in range(n):
        s = s + a * octave(nx, ny); a *= 0.5; nx *= 2; ny *= 2
    return s

def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

A = [(fbm(0.18, 0.5, 3), lambda x: x), (fbm(7, 7, 5), lambda x: step(0.66, 0.8, x)), (fbm(3, 6, 5), lambda x: step(0.35, 0.7, x)), (fbm(4, 4, 5), lambda x: step(0.45, 0.75, x))]
B = [(fbm(2.4, 0.22, 5), lambda x: step(0.55, 0.85, x)), (fbm(6, 0.6, 5), lambda x: step(0.35, 0.9, x)), (fbm(9, 9, 3), lambda x: x), (fbm(5, 5, 5), lambda x: step(0.45, 0.75, x))]
for name, S in (('wear_a', A), ('wear_b', B)):
    with open(f'{out}/{name}.raw', 'wb') as f:
        h = [s for s, _ in S]
        while True:
            f.write((np.clip(np.stack([k(x) for x, (_, k) in zip(h, S)], -1), 0, 1) * 255 + 0.5).astype(np.uint8).tobytes())
            if h[0].size == 1: break
            h = [(x if x.shape[0] == 1 else (x[::2] + x[1::2]) / 2) for x in h]
            h = [(x if x.shape[1] == 1 else (x[:, ::2] + x[:, 1::2]) / 2) for x in h]

# the ribs, as the shader reckoned them: one in 0.278 m; across, a pixel's width (4 mm to 1.1 m, by octaves), from how far aside
PX, PW, PD = 128, 17, 24
P, D = 0.278, np.linspace(-3.9, 3.9, PD)
def G(q, ld, lu):
    d = np.clip(q - 0.072, 0, ld); u = np.clip(q - (P - lu), 0, lu)
    return np.stack([0.47332 * d - 0.46257 * u, (q - d - u) + 0.88089 * d + 0.88658 * u])
def F(x, ld, lu):
    k = np.floor(x / P); return k * G(P, ld, lu)[:, None] + G(x - k * P, ld, lu)
x = (np.arange(PX) + 0.5) / PX * P
o = np.zeros((PD, PW, PX), np.float32)
for d, dr in enumerate(D):
    ld, lu = np.clip(0.067 - dr * 0.036, 0, 0.206), np.clip(0.069 + dr * 0.036, 0, 0.206)
    for w in range(PW):
        wide = 0.004 * 2 ** (w * 0.5)
        s = (F(x + wide / 2, ld, lu) - F(x - wide / 2, ld, lu)) / wide
        o[d, w] = s[0] / np.maximum(s[1], 0.05)
print('ribs from', o.min(), 'to', o.max())
(o * 0.5 + 0.5).astype(np.float16).tofile(out + '/ribs.raw') # (between nothing and one: a graphics driver gave it back without what is past them)
