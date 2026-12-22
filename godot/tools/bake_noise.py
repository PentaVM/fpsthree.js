#!/usr/bin/env python3
"""The value noise the yard's shaders lay their rust, dirt and clouds with, worked out once.

What shaders/noise.gdshaderinc used to add up at every pixel (five octaves of four hashes each,
nine times over for a container's wall) is kept in tiles, so that a pixel only reads it:
  noise_fbm.res     tt_fbm   32 x 32 cells, five octaves, 16-bit floats
  noise_fbm3.res    tt_fbm3  32 x 32 cells, three octaves
  noise_cells.res   the lattice itself (tt_noise): 256 x 256 cells, and beside each the one
                    37, 17 from it, so that noise in space (tt_noise3) is one reading too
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
