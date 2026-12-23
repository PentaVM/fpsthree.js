"""Unreal's baked light (json and textures from uex: json *_BuiltData, maptex): the HQ lightmaps as
irradiance and its lean, and the volumetric lightmap as a grid of spherical harmonics."""
import base64, glob, os, re
import numpy as np


class Maps:
    """The lightmap textures of a level's build, as they lie in the pak: colour half above, lean half below."""

    def __init__(self, folder):
        self.f = {}
        for p in glob.glob(folder + "/*.raw"):
            _, n, fmt, px, wh, _ = os.path.basename(p).split(".")
            w, h = map(int, wh.split("x"))
            self.f[n] = (p, w, h, px)
        self.c = {}

    def get(self, n):
        if n not in self.c:
            p, w, h, px = self.f[n]
            a = np.fromfile(p, np.uint8).reshape(h, w, 4)
            if px == "PF_B8G8R8A8":
                a = a[..., [2, 1, 0, 3]]
            self.c[n] = a
        return self.c[n]


def v4(v):
    return np.array([v["X"], v["Y"], v["Z"], v["W"]], np.float32)


def chart(tex, lm, pad=1):
    """One piece's light: (irradiance rgb, lean xyzw in Unreal's axes, its rectangle in texels of one half,
    where uv (0,0) falls in it and texels per uv)."""
    H, W = tex.shape[0] // 2, tex.shape[1]
    sx, sy = lm["CoordinateScale"]["X"] * W, lm["CoordinateScale"]["Y"] * H
    bx, by = lm["CoordinateBias"]["X"] * W, lm["CoordinateBias"]["Y"] * H
    x0, y0 = max(0, int(np.floor(min(bx, bx + sx))) - pad), max(0, int(np.floor(min(by, by + sy))) - pad)
    x1, y1 = min(W, int(np.ceil(max(bx, bx + sx))) + pad), min(H, int(np.ceil(max(by, by + sy))) + pad)
    a = tex[y0:y1, x0:x1].astype(np.float32) / 255.0
    b = tex[H + y0 : H + y1, x0:x1].astype(np.float32) / 255.0
    s0, a0, s1, a1 = v4(lm["ScaleVectors"][0]), v4(lm["AddVectors"][0]), v4(lm["ScaleVectors"][1]), v4(lm["AddVectors"][1])
    logl = (a[..., 3] + b[..., 3] / 255.0 - 0.5 / 255.0) * s0[3] + a0[3]
    lum = np.exp2(logl) - 0.01858136
    rgb = (a[..., :3] ** 2 * s0[:3] + a0[:3]) * np.maximum(lum, 0.0)[..., None]
    b4 = b.copy()
    b4[..., 3] = 1.0  # (the lean's own fourth is only its add: the residual has the channel)
    lean = b4 * s1 + a1
    return np.maximum(rgb, 0.0), lean, (x0, y0, x1, y1), (bx - x0, by - y0), (sx, sy)
