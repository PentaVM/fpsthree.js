#!/usr/bin/env python3
"""The value noise the yard's shaders lay their rust, dirt and clouds with, worked out once.

What shaders/noise.gdshaderinc used to add up at every pixel (five octaves of four hashes each,
nine times over for a container's wall) is kept in tiles, so that a pixel only reads it:
  noise_fbm.res     tt_fbm   32 x 32 cells, five octaves, 16-bit floats
  noise_fbm3.res    tt_fbm3  32 x 32 cells, three octaves
  noise_cells.res   the lattice itself (tt_noise): 256 x 256 cells, and beside each the one
                    37, 17 from it, so that noise in space (tt_noise3) is one reading too
  noise_block.res   a block of it, 16 cells a side: two octaves (.76 of what four add up to; the other two are the
                    same block again, 4.1 times smaller), and one alone
  noise_lean.res    how that one leans, 0.36 of a cell to each side
Run: python3 tools/bake_noise.py && godot --headless --path godot -s tools/bake_noise.gd"""
import numpy as np, os, sys
out = sys.argv[1] if len(sys.argv) > 1 else '/tmp/noise'
os.makedirs(out, exist_ok=True)
r = np.random.default_rng(41)
CELLS = 32

def octave(n, size):
    """n x n random cells over size x size texels, joined as tt_noise joins them."""
    g = r.random((n, n)).astype(np.float64)
    x = (np.arange(size) + 0.5) * n / size
    i = np.floor(x).astype(int); f = x - i; u = f * f * (3 - 2 * f); j = (i + 1) % n
    a = g[i][:, i] * (1 - u) + g[i][:, j] * u
    b = g[j][:, i] * (1 - u) + g[j][:, j] * u
    return a * (1 - u)[:, None] + b * u[:, None]

def fbm(size, octaves):
    s = np.zeros((size, size)); a = 0.5; n = CELLS
    for _ in range(octaves):
        s += a * octave(n, size); a *= 0.5; n *= 2
    return s

fbm(2048, 5).astype(np.float16).tofile(out + '/noise_fbm.raw')
fbm(1024, 3).astype(np.float16).tofile(out + '/noise_fbm3.raw')
c = r.integers(0, 256, (256, 256)).astype(np.uint8)
np.stack([c, np.roll(c, (-17, -37), (0, 1))], -1).tofile(out + '/noise_cells.raw')

def block(n, size=64):
    """n cells a side over size texels, joined as tt_noise3 joins them; and the same moved by some of a cell."""
    g = r.random((n, n, n)) if n not in kept else kept[n]; kept[n] = g
    def at(d=(0, 0, 0)):
        def ax(k):
            x = (np.arange(size) + 0.5) * n / size + d[k]; i = np.floor(x).astype(int); f = x - i
            return i % n, (i + 1) % n, f * f * (3 - 2 * f)
        (x0, x1, u), (y0, y1, v), (z0, z1, w) = ax(0), ax(1), ax(2)
        def flat(z): # (z, y, x)
            a = g[z][:, y0][:, :, x0] * (1 - u) + g[z][:, y0][:, :, x1] * u
            b = g[z][:, y1][:, :, x0] * (1 - u) + g[z][:, y1][:, :, x1] * u
            return a * (1 - v)[None, :, None] + b * v[None, :, None]
        return flat(z0) * (1 - w)[:, None, None] + flat(z1) * w[:, None, None]
    return at
kept = {}
one, two = block(16), block(32)
b = lambda x: (np.clip(x, 0, 1) * 255 + 0.5).astype(np.uint8)
np.stack([b((one() * 0.5 + two() * 0.26) / 0.76), b(one())], -1).tofile(out + '/noise_block.raw')
lean = [one(tuple(0.36 * (k == i) for k in range(3))) - one(tuple(-0.36 * (k == i) for k in range(3))) for i in range(3)]
np.stack([b(x * 0.5 + 0.5) for x in lean] + [b(one() * 0 + 1)], -1).tofile(out + '/noise_lean.raw')
