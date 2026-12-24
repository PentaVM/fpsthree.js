"""The day of a migrated map that is open to the sky: what its sky and its sun give to all that stands still, gone after
ray by ray, with what comes off one thing onto another. The sun stands where the map's moon does, so that the shadows
baked for it (the lean's fourth) serve it as they are.
Takes out/lit.json and out/lit.bin (lamps.py), leaves out/day.json and out/day.bin for tools/bake_day.gd.
  python3 day.py <ext> forest <folder of libday.so> [rays, of the full: 0, only the plants and the doors again]"""
import ctypes, glob, json, math, os, subprocess, sys
import numpy as np
from PIL import Image
from lamps import FOLDER, HERE, LEAN, LUM, ROOMS, Map, rgbe, rooms, say

SUN = np.array([5.2, 4.75, 4.0], np.float32)  # what a face turned to it gets, where the sky above gives a face about one
SOFT = 0.6  # how far the rooms' own differences are brought together: the eye takes in the sun outside and a corner at once
LAMPS = 3.0  # the lamps of the house stay lit: so much more than they are shown at by night
ptr = lambda a: a.ctypes.data_as(ctypes.c_void_p)


class Day(Map):
    def __init__(self, ext, id, so, rays):
        self.id, self.ext, self.dir, self.rays = id, ext, os.path.join(ext, FOLDER[id], "out"), rays
        self.j = json.load(open(self.dir + "/lit.json"))
        self.b = np.memmap(self.dir + "/lit.bin", np.uint8, "r")
        self.so = ctypes.CDLL(so)
        self.sun = np.array(self.j["moon"]["to"], np.float32)

    def picture(self, path):
        f = glob.glob("%s/%s/tex/**/%s.*" % (self.ext, FOLDER[self.id], glob.escape(os.path.basename(path)[:-5])), recursive=True)
        f = f or glob.glob(os.path.join(HERE, "../../godot", path[6:]))
        return Image.open(f[0]) if f else None

    def stuff(self):
        """Each material's colour, and its holes."""
        self.mat, alb, self.cut = {}, [], []
        for k, d in self.j["mats"].items():
            self.mat[k] = len(alb)
            c, hole = np.array([0.3, 0.29, 0.27]), None
            if d["kind"] == "flat":
                c = np.array(d["color"][:3])
            elif d.get("b"):
                im = self.picture(d["b"])
                if im is not None:
                    im = im.convert("RGBA").resize((256, 256), Image.BOX)
                    a = np.asarray(im, np.float32) / 255
                    w = a[..., 3] if d.get("cut") else np.ones((256, 256))
                    c = ((a[..., :3] ** 2.2) * w[..., None]).sum((0, 1)) / max(w.sum(), 1e-3)
                    if d.get("cut"):
                        hole = np.ascontiguousarray((a[..., 3] * 255).astype(np.uint8))
                else:
                    say("no picture for", k)
                c = c * np.array(d.get("tint", [1, 1, 1])[:3])
            elif d["kind"] == "land":
                c = np.array([0.1, 0.1, 0.06])
            alb.append(np.clip(c, 0.01, 0.8))
            self.cut.append(hole)
        self.alb = np.array(alb, np.float32)
        say(len(alb), "materials,", sum(h is not None for h in self.cut), "with holes")

    def world(self):
        V, two, mat, uv, uv2, sheet = [], [], [], [], [], []
        W, H = self.j["light"]["w"], self.j["light"]["h"]
        self.W, self.H = W, H

        def take(v, i, u, k, both, q=None):
            V.append(v[i].reshape(-1, 9))
            uv.append(u[i].reshape(-1, 6))
            n = len(i)
            two.append(np.full(n, both, np.uint8))
            mat.append(np.full(n, self.mat[k], np.int32))
            if q is None:
                uv2.append(np.zeros((n, 6), np.float32)), sheet.append(np.full(n, -1, np.int16))
            else:
                uv2.append((q[i][:, :, :2] * [W, H]).reshape(-1, 6).astype(np.float32)), sheet.append(np.floor(q[i[:, 0], 2]).astype(np.int16))

        clear = ("glass", "glow", "alpha", "none")
        for c in self.j["chunks"]:
            d = self.j["mats"][c["mat"]]
            if d["kind"] in clear or not c["shadow"]:
                continue
            take(self.f(c["v"], c["nv"], 3), self.u(c["i"], c["ni"]), self.f(c["uv"], c["nv"], 2), c["mat"], 1 if d.get("two") else 0, self.f(c["uv2"], c["nv"], 3))
        for d in self.j.get("doors", []):  # (shut, as they are found)
            x = np.array(d["x"], np.float32)
            for s in d["secs"]:
                if self.j["mats"][s["mat"]]["kind"] not in clear:
                    take(self.f(s["v"], s["nv"], 3) @ x[:, :3].T + x[:, 3], self.u(s["i"], s["ni"]), self.f(s["uv"], s["nv"], 2), s["mat"], 1)
        still = sum(map(len, V))
        for h in self.j["herds"]:
            X = self.f(h["x"], h["n"], 12).reshape(-1, 3, 4)
            for s in self.j["meshes"][h["mesh"]]["secs"]:
                if self.j["mats"][s["mat"]]["kind"] in clear:
                    continue
                v, i, u = self.f(s["v"], s["nv"], 3), self.u(s["i"], s["ni"]), self.f(s["uv"], s["nv"], 2)
                for x in X:
                    take(v @ x[:, :3].T + x[:, 3], i, u, s["mat"], 1)
        V, two = np.concatenate(V).astype(np.float32), np.concatenate(two)
        self.keep = [np.ascontiguousarray(np.concatenate(a)) for a in (mat, uv, uv2, sheet)]
        say(still, "triangles of what stands still,", len(V) - still, "of plants")
        self.so.build(len(V), ptr(V), ptr(two))
        cw = np.array([0 if h is None else h.shape[1] for h in self.cut], np.int32)
        ch = np.array([0 if h is None else h.shape[0] for h in self.cut], np.int32)
        ca = (ctypes.c_void_p * len(self.cut))(*[None if h is None else h.ctypes.data for h in self.cut])
        self.keep += [cw, ch, ca, SUN]
        self.so.world(*[ptr(a) for a in self.keep[:4]], len(cw), ptr(cw), ptr(ch), ca, ptr(self.alb), W, H, ptr(self.sun), ptr(SUN))
        say("sorted")

    def faces(self):
        """Of every sheet: which of its texels are on something, where that is and how it faces."""
        W, H = self.W, self.H
        l = self.j["light"]
        n = self.n = l["n"]
        self.got = np.zeros((n, H, W, 3), np.float32)
        self.lean = np.stack([np.frombuffer(self.b[a : a + W * H * 4].tobytes(), np.uint8).reshape(H, W, 4) for a in l["lean"]])
        parts = [[] for _ in range(n)]
        self.small = {}
        for c in self.j["chunks"]:
            d = self.j["mats"][c["mat"]]
            if d["kind"] in ("glow", "none"):
                continue
            sort = 2 if d["kind"] == "glass" else (1 if d.get("two") else 0)
            v, nr, u, I = self.f(c["v"], c["nv"], 3), self.f(c["n"], c["nv"], 3), self.f(c["uv2"], c["nv"], 3), self.u(c["i"], c["ni"])
            L = u[I[:, 0], 2]
            dot = (L > -0.5) & (L - np.floor(L) > 0.1)
            if dot.any():
                t = v[I[dot]]
                a = np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1) / 2 + 1e-9
                key, inv = np.unique(u[I[dot, 0]], axis=0, return_inverse=True)
                inv = inv.reshape(-1)
                s = np.bincount(inv, a)
                cen = np.stack([np.bincount(inv, a * t.mean(1)[:, k]) / s for k in range(3)], 1)
                for k in range(len(key)):
                    o = self.small.setdefault(tuple(np.round(key[k], 6)), [np.zeros(3), 0.0])
                    o[0] += cen[k] * s[k]
                    o[1] += s[k]
            rest = (L > -0.5) & ~dot
            for k in np.unique(np.floor(L[rest]).astype(int)):
                s = rest & (np.floor(L).astype(int) == k)
                parts[k].append(((u[I[s]][:, :, :2] * [W, H]).astype(np.float32), v[I[s]], nr[I[s]], np.full(s.sum(), sort, np.uint8)))
        self.at = []
        for k in range(n):
            uv, V, N, sort = (np.concatenate([p[i] for p in parts[k]]) for i in range(4))
            who, ba, off = np.full(W * H, -1, np.int32), np.zeros((W * H, 2), np.float32), np.full(W * H, 1e9, np.float32)
            q = np.ascontiguousarray(uv.reshape(-1, 6), np.float32)
            self.so.lay(len(q), ptr(q), W, H, ctypes.c_float(1.5), ptr(who), ptr(ba), ptr(off))
            at = np.where(who >= 0)[0]
            t, b = who[at], ba[at]
            mix = lambda a: (a[t, 0] * (1 - b[:, :1] - b[:, 1:]) + a[t, 1] * b[:, :1] + a[t, 2] * b[:, 1:]).astype(np.float32)
            g = np.cross(V[:, 2] - V[:, 0], V[:, 1] - V[:, 0])
            g /= np.maximum(np.linalg.norm(g, axis=1), 1e-12)[:, None]
            P, M = mix(V), mix(N)
            M /= np.maximum(np.linalg.norm(M, axis=1), 1e-9)[:, None]
            self.at.append((at, P, M, g[t].astype(np.float32), sort[t]))
        say("texels:", [round(len(a[0]) / 1e6, 2) for a in self.at], len(self.small), "small pieces")

    def gather(self, P, M, G, each):
        E, D = np.zeros((len(P), 3), np.float32), np.zeros((len(P), 3), np.float32)
        P, M, G, each = np.ascontiguousarray(P), np.ascontiguousarray(M), np.ascontiguousarray(G), np.ascontiguousarray(np.broadcast_to(np.asarray(each, np.int32), len(P)))
        self.so.gather(len(P), ptr(P), ptr(M), ptr(G), ptr(each), ptr(E), ptr(D))
        return E, D

    def about(self, P, box, each, suns):
        P, box = np.ascontiguousarray(P, np.float32), np.ascontiguousarray(np.broadcast_to(np.asarray(box, np.float32), P.shape), np.float32)
        o = np.zeros((len(P), 28), np.float32)
        self.so.about(len(P), ptr(P), ptr(box), each, suns, ptr(o))
        return o[:, :27].reshape(-1, 9, 3), o[:, 27]

    def breath(self, each, suns):
        """The light of the air on its grid; places within a wall take that of those beside them."""
        ax = self.ax = [np.array(x, np.float32) for x in self.j["air"]["ax"]]
        g = self.grid = np.stack(np.meshgrid(*ax, indexing="ij"), -1).reshape(-1, 3)
        z, shut = self.about(g, 0.9, each, suns)
        shape = [len(a) for a in ax]
        z, good = z.reshape(*shape, 27), (shut < 0.35).reshape(shape)
        for _ in range(12):
            if good.all():
                break
            s, m = np.zeros_like(z), np.zeros(shape, np.float32)
            for k in range(3):
                for d in (-1, 1):
                    m += np.roll(good, d, k)
                    s += np.roll(np.where(good[..., None], z, 0), d, k)
            new = ~good & (m > 0)
            z[new] = s[new] / m[new][:, None]
            good |= new
        self.z = z.reshape(-1, 9, 3)
        # (what a thing with no light of its own gets from all round, the sun's own part apart)
        y = np.array([0.282095, 0.488603 * self.sun[1], 0.488603 * self.sun[2], 0.488603 * self.sun[0]], np.float32)
        self.air = np.ascontiguousarray(np.clip(self.z[:, 0] * 0.282095, 0, 2.0).astype(np.float32) * 0.6)
        self.so.breath(ptr(ax[0]), len(ax[0]), ptr(ax[1]), len(ax[1]), ptr(ax[2]), len(ax[2]), ptr(self.air))
        say("air", self.air.mean(0))

    def turn(self, out, inn, last=False):
        """Every texel once more, with what the others had the last time."""
        W, H = self.W, self.H
        self.so.sheets(ptr(self.got), ptr(self.lean))
        new = np.zeros_like(self.got)
        self.le = [] if last else None
        for k, (at, P, M, G, sort) in enumerate(self.at):
            each = np.where(rooms(self.id, P) < 0.5, inn, out).astype(np.int32)
            E, D = self.gather(P, M, G, each)
            w = np.where(sort > 0)[0]
            if len(w):
                e, d = self.gather(P[w], -M[w], G[w], each[w])
                thin = (sort[w] == 1)[:, None]
                D[w] = np.where(thin, D[w] + d, 0)
                E[w] = np.maximum(E[w], np.where(thin, e / 7, e))
            p, n, e, d, has = np.zeros((W * H, 3), np.float32), np.zeros((W * H, 3), np.float32), np.zeros((W * H, 3), np.float32), np.zeros((W * H, 3), np.float32), np.zeros(W * H, np.uint8)
            p[at], n[at], e[at], d[at], has[at] = P, M, E, D, 1
            for step, near in ((1, 0.35), (2, 0.6)) if last else ((1, 0.5), (2, 1.0), (4, 1.5)):
                self.so.smooth(W, H, ptr(p), ptr(n), ptr(has), ptr(e), ptr(d), step, ctypes.c_float(near))
            new[k] = e.reshape(H, W, 3)
            if last:
                self.le.append(d.reshape(H, W, 3))
            say("sheet", k, new[k].reshape(-1, 3)[at].mean(0))
        # (pieces of one texel: the light of the air)
        z, _ = self.about(self.tiny, 0.25, 128 if last else 32, 1)
        c = np.maximum(z[:, 0], 0) * 0.282095
        le = (2 / 3 * 0.488603) * np.stack([z[:, 3] @ LUM, z[:, 1] @ LUM, z[:, 2] @ LUM], 1) / np.maximum(c @ LUM, 1e-9)[:, None]
        for (x, y, l), a, b in zip(self.tiny_at, c, le):
            new[l, max(y - 2, 0) : y + 2, max(x - 3, 0) : x + 3] = a
            if last:
                self.le[l][max(y - 2, 0) : y + 2, max(x - 3, 0) : x + 3] = b * (a @ LUM)
        self.got = new
        self.so.sheets(ptr(self.got), ptr(self.lean))

    def within(self, p):
        """Whether a place is in the rooms: 1, less just out of them, 0."""
        return np.clip(-np.log2(rooms(self.id, p)) / ROOMS[self.id][0], 0, 1).astype(np.float32)

    def shown(self, c, in_):
        """How much more than it is the light c is shown at there."""
        return np.maximum(c @ LUM, 2e-5) ** (-SOFT * in_)

    def run(self):
        self.stuff()
        self.world()
        self.faces()
        W, H, r = self.W, self.H, self.rays
        self.tiny = np.array([o[0] / o[1] for o in self.small.values()], np.float32)
        self.tiny_at = [(int(u * W), int(v * H), int(l)) for u, v, l in self.small]
        # (the sun's part of what the texels of small pieces get is in what they are given all round)
        for x, y, l in self.tiny_at:
            self.lean[l, max(y - 2, 0) : y + 2, max(x - 3, 0) : x + 3, 3] = 0
        self.air = np.full((len(self.j["air"]["ax"][0]) * len(self.j["air"]["ax"][1]) * len(self.j["air"]["ax"][2]), 3), 0.15, np.float32)
        ax = [np.array(x, np.float32) for x in self.j["air"]["ax"]]
        self.so.breath(ptr(ax[0]), len(ax[0]), ptr(ax[1]), len(ax[1]), ptr(ax[2]), len(ax[2]), ptr(self.air))
        self.so.sheets(ptr(self.got), ptr(self.lean))
        self.first = ax
        self.breath(32, 2)
        if r == 0:
            self.before()
            return self.write_all()
        if os.path.exists(self.dir + "/day_got.npy"):  # (what came off the walls the last time is a good beginning)
            self.got = np.load(self.dir + "/day_got.npy").astype(np.float32)
            self.so.sheets(ptr(self.got), ptr(self.lean))
        self.turn(max(4, 9 * r // 100), max(9, 100 * r // 100))
        self.breath(64, 4)
        self.turn(max(4, 16 * r // 100), max(9, 144 * r // 100))
        self.breath(max(64, 400 * r // 100), max(8, 48 * r // 100))
        self.turn(max(9, 81 * r // 100), max(16, 400 * r // 100), True)
        for k in ("got", "le", "z"):
            np.save(self.dir + "/day_%s.npy" % k, np.asarray(getattr(self, k)).astype(np.float16))
        self.write_all()

    def skin(self, mesh, top, n=72):
        """Places on the outside of a plant, on its lower part or its upper one."""
        d = self.j["meshes"][mesh]
        v = np.concatenate([self.f(s["v"], s["nv"], 3) for s in d["secs"]])
        y = v[:, 1] / d["high"]
        m = np.median(v[:, [0, 2]], axis=0)
        r = np.hypot(v[:, 0] - m[0], v[:, 2] - m[1])
        out = np.zeros(len(v), bool)
        for k in range(10):
            s = (y >= k / 10) & (y < (k + 1) / 10 + 1e-3)
            if s.any():
                out |= s & (r >= np.percentile(r[s], 75))
        s = np.where(out & ((y > 0.5) if top else (y > 0.04) & (y < 0.5)))[0]
        s = s if len(s) else np.where(out)[0]
        s = s[np.random.default_rng(1).permutation(len(s))[:n]]
        to = v[s] - [m[0], 0, m[1]]
        to[:, 1] = 0.3 * np.maximum(r[s], 0.1) if top else 0
        return (v[s] + to / np.maximum(np.linalg.norm(to, axis=1), 1e-3)[:, None] * min(0.25, 0.1 * d["high"])).astype(np.float32)

    def before(self):
        """What the last run came to, so that only what is asked for again is gone after."""
        for k in ("got", "le", "z"):
            setattr(self, k, np.load(self.dir + "/day_%s.npy" % k).astype(np.float32))
        self.so.sheets(ptr(self.got), ptr(self.lean))
        say("as it was")

    def write_all(self):
        W, H = self.W, self.H
        o, end, parts = {}, 0, []

        def put(a):
            nonlocal end
            d = np.ascontiguousarray(a).tobytes()
            d += b"\0" * (-len(d) % 4)
            parts.append(d)
            end += len(d)
            return end - len(d)

        o["w"], o["h"], o["n"] = W, H, self.n
        o["sun"], o["to"] = SUN.tolist(), self.sun.tolist()
        o["rgb"], o["lean"] = [], []
        tiny = np.zeros((self.n, H, W), bool)
        for x, y, l in self.tiny_at:
            tiny[l, max(y - 2, 0) : y + 2, max(x - 3, 0) : x + 3] = True
        night = self.j["light"]
        tin = self.within(self.tiny)
        for k, (at, P, M, G, sort) in enumerate(self.at):
            c, d = self.got[k].reshape(-1, 3).copy(), np.asarray(self.le[k]).reshape(-1, 3).copy()
            m = np.zeros(W * H, np.float32)
            m[at] = self.within(P)
            m = m.reshape(H, W)
            for (x, y, l), t in zip(self.tiny_at, tin):
                if l == k:
                    m[max(y - 2, 0) : y + 2, max(x - 3, 0) : x + 3] = t
            m = m.reshape(-1)
            f = self.shown(c, m)[:, None]
            c, d = c * f, d * f
            q = np.frombuffer(self.b[night["rgb"][k] : night["rgb"][k] + W * H * 4].tobytes(), "<u4")
            f = np.exp2((q >> 27).astype(np.float32) - 24)[:, None] * (LAMPS * m**4)[:, None]
            f = np.stack([q & 511, q >> 9 & 511, q >> 18 & 511], 1).astype(np.float32) * f
            c += f
            d += (self.lean[k].reshape(-1, 4)[:, :3] / 255.0 - 0.50196) * (2 * LEAN) * (f @ LUM)[:, None]
            le = d / np.maximum(c @ LUM, 1e-9)[:, None]
            le *= np.minimum(1, LEAN / np.maximum(np.abs(le).max(1), 1e-9))[:, None]
            l = self.lean[k].copy()
            l[..., :3] = (np.clip(le / (2 * LEAN) + 0.5, 0, 1) * 255 + 0.5).astype(np.uint8).reshape(H, W, 3)
            o["rgb"].append(put(rgbe(c.reshape(H, W, 3))))
            o["lean"].append(put(l))
        m = self.within(self.grid)
        z = self.z * self.shown(np.maximum(self.z[:, 0], 0) * 0.282095, m)[:, None, None]
        z = z + self.f(self.j["air"]["sh"], len(z), 27).reshape(-1, 9, 3) * (LAMPS * m**4)[:, None, None]
        o["air"] = put(z.astype("<f4"))
        say("sheets and air")
        o["doors"] = []
        for d in self.j["doors"]:
            X = np.array(d["x"], np.float32)
            lo, hi = np.array(d["lo"], np.float32), np.array(d["hi"], np.float32)
            thin = d["thin"]
            wide = 2 - thin
            a, b = np.meshgrid(np.linspace(0.12, 0.88, 5), np.linspace(0.08, 0.92, 9))
            side = []
            for s in (-1, 1):
                p = np.zeros((a.size, 3), np.float32)
                p[:, wide], p[:, 1] = lo[wide] + (hi - lo)[wide] * a.ravel(), lo[1] + (hi - lo)[1] * b.ravel()
                p[:, thin] = (hi if s > 0 else lo)[thin] + s * 0.05
                P = (p @ X[:, :3].T + X[:, 3]).astype(np.float32)
                f = np.zeros(3, np.float32)
                f[thin] = s
                row = []
                for n in (f, [0, 1, 0], [0, -1, 0], np.roll(f, 2 if thin == 0 else 1), -np.roll(f, 2 if thin == 0 else 1)):
                    n = (X[:, :3] @ np.array(n, np.float32)).astype(np.float32)
                    N = np.broadcast_to(n, P.shape).astype(np.float32)
                    e = self.gather(P, N, N, 144)[0].mean(0)
                    m = self.within(P).mean()
                    row.append((e * self.shown(e, m) + np.array(d["side"][len(side)][len(row)]) * LAMPS * m**4).tolist())
                side.append(row)
            o["doors"].append(side)
        o["herds"] = []
        for h in self.j["herds"]:
            X = self.f(h["x"], h["n"], 12).reshape(-1, 3, 4)
            high = max(min(self.j["meshes"][h["mesh"]]["high"], 6.0) * 0.8, 0.5)
            r = []
            tall = self.j["meshes"][h["mesh"]]["high"]
            if tall > 0.9:
                high = max(tall * 0.75, 0.5)
            size = np.linalg.norm(X[:, :, 1], axis=1)
            for k, p in enumerate((X[:, :, 3] + [0, 0.4, 0], X[:, :, 3] + X[:, :, 1] * high)):
                if tall > 0.9:  # (what is seen of it is its outside: the light there, not in its middle, dark with its own leaves)
                    q = self.skin(h["mesh"], k)
                    m = len(q)
                    e = np.einsum("nij,mj->nmi", X[:, :, :3], q) + X[:, None, :, 3]
                    z, shut = self.about(e.reshape(-1, 3).astype(np.float32), 0.12, 32, 3)
                    w = np.where(shut < 0.8, 1.0, 0.02).reshape(-1, m)
                    z = (z.reshape(-1, m, 9, 3) * w[:, :, None, None]).sum(1) / w.sum(1)[:, None, None]
                else:
                    z, _ = self.about(p.astype(np.float32), 0.3, 200, 24)
                c = np.maximum(z[:, 0], 0) * 0.282095
                r.append((c, np.clip((2 / 3 * 0.488603) * np.stack([z[:, 3] @ LUM, z[:, 1] @ LUM, z[:, 2] @ LUM], 1) / np.maximum(c @ LUM, 1e-9)[:, None], -2, 2)))
            (a, la), (b, lb) = r
            m = self.within(X[:, :, 3])
            if m.max() > 0.9:  # (those in the house: the lamps too)
                q = self.f(h["a"], h["n"], 4)[:, :3] * (LAMPS * m**4)[:, None]
                a, b = a * self.shown(a, m)[:, None] + q, b * self.shown(b, m)[:, None] + q
            la = (la + lb) / 2
            o["herds"].append([h["n"], put(np.column_stack([a, la[:, 0]]).astype("<f4")), put(np.column_stack([np.clip(b.sum(1) / np.maximum(a.sum(1), 1e-6), 0, 8), la[:, 1:], high * np.linalg.norm(X[:, :, 1], axis=1)]).astype("<f4"))])
        json.dump(o, open(self.dir + "/day.json", "w"), separators=(",", ":"))
        with open(self.dir + "/day.bin", "wb") as f:
            for d in parts:
                f.write(d)
        say("written", end // 1000000, "MB")


if __name__ == "__main__":
    so = os.path.join(sys.argv[3], "libday.so")
    if not os.path.exists(so) or os.path.getmtime(so) < max(os.path.getmtime(HERE + "/" + f) for f in ("day.cpp", "lamps.cpp")):
        subprocess.check_call(["g++", "-O3", "-march=native", "-ffast-math", "-fopenmp", "-shared", "-fPIC", HERE + "/day.cpp", "-o", so])
    Day(sys.argv[1], sys.argv[2], so, int(sys.argv[4]) if len(sys.argv) > 4 else 100).run()
