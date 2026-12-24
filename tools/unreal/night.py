#!/usr/bin/env python3
"""The clouds of the forest's night (shaders/map/night.gdshader), once: how thick they are all round, as an
octahedral picture of half floats. python3 night.py <file>"""
import sys
import numpy as np

N = 1024
F = np.float32


def h3(p):
    p = p * np.array([443.897, 441.423, 437.195], F)
    p = p - np.floor(p)
    p = p + (p * (p[..., [1, 2, 0]] + F(19.19))).sum(-1, keepdims=True)
    q = (p[..., 0] + p[..., 1]) * p[..., 2]
    return q - np.floor(q)


def n3(p):
    i = np.floor(p)
    f = p - i
    f = f * f * (3 - 2 * f)
    c = lambda x, y, z: h3(i + np.array([x, y, z], F))
    m = lambda a, b, t: a + (b - a) * t
    return m(m(m(c(0, 0, 0), c(1, 0, 0), f[..., 0]), m(c(0, 1, 0), c(1, 1, 0), f[..., 0]), f[..., 1]),
             m(m(c(0, 0, 1), c(1, 0, 1), f[..., 0]), m(c(0, 1, 1), c(1, 1, 1), f[..., 0]), f[..., 1]), f[..., 2])


a = (np.arange(N, dtype=F) + 0.5) / N * 2 - 1
x, z = np.meshgrid(a, a)
y = 1 - np.abs(x) - np.abs(z)
t = np.maximum(-y, 0)
x, z = x - np.sign(x) * t, z - np.sign(z) * t
d = np.stack([x, y, z], -1).astype(F)
d /= np.linalg.norm(d, axis=-1, keepdims=True)
p = d / np.maximum(d[..., 1:2] + F(0.25), F(0.1)) * F(1.6)
k = n3(p) * 0.5 + n3(p * F(2.1) + F(7)) * 0.27 + n3(p * F(4.3) + F(3)) * 0.15 + n3(p * F(9.1)) * 0.08
k.astype(np.float16).tofile(sys.argv[1])
print("night", k.min(), k.max())
