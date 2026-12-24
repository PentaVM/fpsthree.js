"""The light of a migrated map's lamps, worked out once and laid into what is baked for the map: into its
lightmaps (of each texel, with what stands in the way), into the light of the air (for what moves) and into that
of its plants. A lamp that never moves need not be worked out again at every pixel of every picture.
What is kept of a texel is its light as its face stands, and how that changes as the relief leans:
  light(n) = rgb * max(1 + lean . (n - its face), 0)          (pieces of one texel: ... + lean . n)
Takes out/map.json and out/map.bin (maps.py), leaves out/lit.json and out/lit.bin.
  python3 lamps.py <ext> <hospital|forest> [folder of liblamps.so]"""
import ctypes, json, math, os, subprocess, sys, time
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
FOLDER = {"hospital": "psych", "forest": "forest"}
# boxes lit by lamps, and how many stops less they are shown at (site.gd KINDS)
ROOMS = {"forest": (3.6, [[-92.8, -0.07, 6.0, 9.03, 15.75], [-89.83, -12.05, 6.08, 3.03, 15.75], [-100.35, -0.05, 1.6, 3.0, 12.75]])}
# how much is left of what the sky and the moon gave a map: a night is dark, and what lights it is its lamps and a torch
NIGHT = {"forest": (0.09, 0.14)}
# (and of what comes in by the hospital's windows, which were lit as by day: the lamps behind them, and their panes)
PANES = {"hospital": (0.16, 30.0, "MI_WindowExterior")}
FINE = {"hospital": (16.0, 8.0), "forest": (20.0, 6.0)}  # texels a metre given to what was baked too coarse for a lamp's shadows, and below how many that is
LEAN = 3.0
LUM = np.array([0.2126, 0.7152, 0.0722], np.float32)
T0 = time.time()


def say(*a):
    print("%5.0f s " % (time.time() - T0), *a, flush=True)


def rooms(id, p):
    if id not in ROOMS:
        return np.ones(len(p), np.float32)
    dim, boxes = ROOMS[id]
    d = np.full(len(p), 1e5, np.float32)
    for b in boxes:
        q = np.maximum(np.abs(p[:, 0] - b[0]) - b[2], np.abs(p[:, 2] - b[1]) - b[3])
        d = np.minimum(d, np.maximum(q, p[:, 1] - b[4]))
    s = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
    k = 0.4 * (1 - s(0.0, 4.0, d))
    m = s(-0.03, 0.03, d)
    return np.exp2(-dim * ((1 - m) + k * m)).astype(np.float32)


def kelvin(k):
    t = k / 100.0
    c = [1.0 if t <= 66 else np.clip(1.292936 * (t - 60) ** -0.1332047592, 0, 1), np.clip(0.39008157 * math.log(t) - 0.63184144, 0, 1) if t <= 66 else np.clip(1.12989086 * (t - 60) ** -0.0755148492, 0, 1), 1.0 if t >= 66 else (0.0 if t <= 19 else np.clip(0.54320678 * math.log(t - 10) - 1.19625408, 0, 1))]
    return np.array(c) ** 2.2


class Lamp(ctypes.Structure):
    _fields_ = [("kind", ctypes.c_int), ("shade", ctypes.c_int)] + [(n, ctypes.c_float * 3) for n in ("at", "to", "up", "col")] + [(n, ctypes.c_float) for n in ("reach", "fall", "cone", "sx", "sy", "soft")]


def lamp(id, d):
    """One of them in the units of the baked light, as the game showed it."""
    c = np.array(d["color"]) / 255.0
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    if d["kelvin"] > 0:
        c = c * kelvin(d["kelvin"])
    at = np.array(d["at"], np.float32)
    c = c * d["power"] / math.pi * float(rooms(id, at[None])[0])
    l = Lamp()
    l.kind = {"point": 0, "spot": 1, "rect": 2}[d["kind"]]
    l.shade = int(d["shadows"])
    l.reach, l.fall = d["reach"], 2.0
    l.cone = math.cos(math.radians(d["cone"][1]))
    l.sx, l.sy = d["size"]
    l.soft = min(0.05, d["reach"] * 0.012)
    if l.kind == 0 and not d["falloff"]:
        l.fall = 0.0
    if l.kind == 1:  # (weigh.gd: a spot told a weaker one that falls a little slower)
        l.fall, l.reach = 1.7, d["reach"] * 87.5 / 90.0
        c = c * 41.0**-0.3
    to = np.array(d["to"], float)
    l.at[:], l.to[:], l.col[:] = at.tolist(), to.tolist(), c.tolist()
    l.up[:] = [0.0, 1.0, 0.0] if abs(to[1]) < 0.99 else d["up"]
    return l


class Map:
    def __init__(self, ext, id, so):
        self.id, self.dir = id, os.path.join(ext, FOLDER[id], "out")
        self.j = json.load(open(self.dir + "/map.json"))
        self.b = np.memmap(self.dir + "/map.bin", np.uint8, "r")
        self.more, self.end = [], len(self.b)
        self.so = ctypes.CDLL(so)
        self.lamps = [lamp(id, d) for d in self.j["lights"] if d["mobility"] != "Static" and d["power"] > 0 and d["kind"] != "sun"]
        self.L = (Lamp * len(self.lamps))(*self.lamps)

    def f(self, at, n, w):
        return np.frombuffer(self.b[at : at + n * w * 4].tobytes(), "<f4").reshape(n, w).copy()

    def u(self, at, n):
        return np.frombuffer(self.b[at : at + n * 4].tobytes(), "<u4").reshape(-1, 3).copy()

    def put(self, a):
        a = np.ascontiguousarray(a)
        d = a.tobytes()
        d += b"\0" * (-len(d) % 4)
        o = self.end
        self.more.append(d)
        self.end += len(d)
        return o

    def walls(self):
        """All that throws a shadow."""
        V, two = [], []
        for c in self.j["chunks"]:
            d = self.j["mats"][c["mat"]]
            if not c["shadow"] or d["kind"] in ("glass", "glow", "alpha", "none") or d.get("cut"):
                continue
            v, i = self.f(c["v"], c["nv"], 3), self.u(c["i"], c["ni"])
            V.append(v[i].reshape(-1, 9))
            two.append(np.full(len(i), 1 if d.get("two") else 0, np.uint8))
        for d in self.j.get("doors", []):  # (shut, as they are found)
            x = np.array(d["x"], np.float32)
            for s in d["secs"]:
                if self.j["mats"][s["mat"]]["kind"] in ("glass", "glow", "alpha", "none"):
                    continue
                v, i = self.f(s["v"], s["nv"], 3) @ x[:, :3].T + x[:, 3], self.u(s["i"], s["ni"])
                V.append(v[i].reshape(-1, 9))
                two.append(np.ones(len(i), np.uint8))
        V, two = np.concatenate(V).astype(np.float32), np.concatenate(two)
        self.so.build(len(V), V.ctypes.data_as(ctypes.c_void_p), two.ctypes.data_as(ctypes.c_void_p))
        say(len(V), "triangles in the way")

    def nights(self):
        """Where about the map a lamp of any sort is what lights it, on a grid (the rest is the sky's)."""
        self.dark = None
        if self.id not in NIGHT and self.id not in PANES:
            return
        mine = self.L
        on = [d for d in self.j["lights"] if d["power"] > 0 and d["kind"] != "sun"]
        every = [lamp(self.id, d) for d in on]
        self.L = (Lamp * len(every))(*every)
        at, far = np.array([l.at[:] for l in every]), np.array([l.reach for l in every]) * 1.4 + 1
        lo, hi = (at - far[:, None]).min(0), (at + far[:, None]).max(0)
        ax = [np.arange(lo[k], hi[k] + 1, s, dtype=np.float32) for k, s in enumerate((0.8, 0.7, 0.8))]
        g = np.stack(np.meshgrid(*ax, indexing="ij"), -1).reshape(-1, 3)
        near = np.zeros(len(g), bool)
        for a, r in zip(at, far):
            near |= ((g - a) ** 2).sum(1) < r * r
        F = np.zeros(len(g), np.float32)
        F[near] = self.sh(g[near], 0.4, 32)[:, 0] @ LUM
        if self.id in PANES:
            low, power, panes = PANES[self.id]
            every = [l for l, d in zip(every, on) if d["kind"] == "spot" and d["power"] >= power]
            self.L = (Lamp * len(every))(*every)
            W = np.zeros(len(g), np.float32)
            W[near] = self.sh(g[near], 0.4, 32)[:, 0] @ LUM
            self.L = mine
            self.dark = ax, 1 - np.clip(W / np.maximum(F, 1e-6), 0, 1).reshape([len(x) for x in ax]), low, 1.0
            self.j["mats"][panes]["glow"] *= low * 0.2
            self.j["mats"][panes]["color"] = [0.26, 0.42, 0.46, 0.0]
            say(len(every), "lamps behind windows")
            return
        self.L = mine
        a = self.j["air"]
        ox = [np.array(x, np.float32) for x in a["ax"]]
        z = self.f(a["sh"], len(ox[0]) * len(ox[1]) * len(ox[2]) * 9, 3).reshape(-1, 9, 3)[:, 0] @ LUM
        sky = float(np.median(z[z > 1e-6]))
        t = np.clip((F / sky - 0.04) / 0.3, 0, 1)
        self.dark = ax, (t * t * (3 - 2 * t)).reshape([len(x) for x in ax]), NIGHT[self.id][0], NIGHT[self.id][0]
        self.j["moon"]["color"] = [c * NIGHT[self.id][1] for c in self.j["moon"]["color"]]
        say("the sky's light", round(sky, 4), "- of", int(near.sum()), "places by lamps", int((t > 0.5).sum()), "are theirs")

    def was_lit(self, p, n=None):
        """How much is kept, at p, of what was baked there before its lamps were laid in."""
        k = rooms(self.id, p)
        if self.dark is None:
            return k
        ax, w, low, out = self.dark
        q = p if n is None else p + n * 0.35
        i, inside, f = [], np.ones(len(q), bool), []
        for a, x in zip(ax, q.T):
            u = (x - a[0]) / (a[1] - a[0])
            inside &= (u >= 0) & (u < len(a) - 1)
            u = np.clip(u, 0, len(a) - 1.001)
            i.append(u.astype(int))
            f.append((u - i[-1]).astype(np.float32))
        o = np.zeros(len(q), np.float32)
        for c in range(8):
            b = [(c >> d) & 1 for d in range(3)]
            m = np.prod([f[d] if b[d] else 1 - f[d] for d in range(3)], 0)
            o += m * w[i[0] + b[0], i[1] + b[1], i[2] + b[2]]
        o = np.where(inside, low + (1 - low) * o, out)
        for b in ROOMS.get(self.id, (0, []))[1]:  # (within the house it is all its lamps')
            o[(np.abs(p[:, 0] - b[0]) < b[2] + 0.03) & (np.abs(p[:, 2] - b[1]) < b[3] + 0.03) & (p[:, 1] < b[4] + 0.03)] = 1
        return k * o.astype(np.float32)

    def lit(self, P, N, G, each):
        E, D = np.zeros((len(P), 3), np.float32), np.zeros((len(P), 3), np.float32)
        p = lambda a: np.ascontiguousarray(a, np.float32).ctypes.data_as(ctypes.c_void_p)
        P, N, G = (np.ascontiguousarray(a, np.float32) for a in (P, N, G))
        self.so.lit(len(P), p(P), p(N), p(G), len(self.L), self.L, each, E.ctypes.data_as(ctypes.c_void_p), D.ctypes.data_as(ctypes.c_void_p))
        return E, D

    def sh(self, P, box, each=48):
        P, box = np.ascontiguousarray(P, np.float32), np.ascontiguousarray(np.broadcast_to(np.asarray(box, np.float32), P.shape), np.float32)
        o = np.zeros((len(P), 27), np.float32)
        self.so.air(len(P), P.ctypes.data_as(ctypes.c_void_p), len(self.L), self.L, each, box.ctypes.data_as(ctypes.c_void_p), o.ctypes.data_as(ctypes.c_void_p))
        return o.reshape(-1, 9, 3) * math.pi

    # ---------------------------------------------------------------- the sheets
    def sheets(self):
        l = self.j["light"]
        W, H = l["w"], l["h"]
        self.W, self.H = W, H
        raw = lambda at: np.frombuffer(self.b[at : at + W * H * 4].tobytes(), "<u4").reshape(H, W)
        self.rgb, self.lean = [], []
        for a, b in zip(l["rgb"], l["lean"]):
            q = raw(a)
            e = np.exp2((q >> 27).astype(np.float32) - 24)
            self.rgb.append(np.stack([(q & 511), (q >> 9) & 511, (q >> 18) & 511], -1).astype(np.float32) * e[..., None])
            self.lean.append(raw(b).view(np.uint8).reshape(H, W, 4).copy())

    def old(self, layer, x, y):
        """What was baked at places of a sheet (texels, their middles at .5): colour, lean, the moon's."""
        x, y = np.clip(x - 0.5, 0, self.W - 1.001), np.clip(y - 0.5, 0, self.H - 1.001)
        i, k = x.astype(int), y.astype(int)
        a, b = (x - i)[:, None].astype(np.float32), (y - k)[:, None].astype(np.float32)
        def tap(t):
            return (t[k, i] * (1 - a) + t[k, i + 1] * a) * (1 - b) + (t[k + 1, i] * (1 - a) + t[k + 1, i + 1] * a) * b
        l = tap(self.lean[layer].astype(np.float32)) / 255.0
        return tap(self.rgb[layer]), (l[:, :3] - 0.5) * 1.2, l[:, 3]

    def run(self):
        import xatlas

        self.walls()
        self.nights()
        self.sheets()
        W, H, n = self.W, self.H, len(self.rgb)
        tris = [[] for _ in range(n)]  # of each sheet: uv, corners, normals
        fine, coarse = FINE[self.id]
        again, small = [], {}
        for ci, c in enumerate(self.j["chunks"]):
            d = self.j["mats"][c["mat"]]
            if d["kind"] in ("glow", "none"):
                continue
            sort = 2 if d["kind"] == "glass" else (1 if d.get("two") else 0)
            v, nr, u, I = self.f(c["v"], c["nv"], 3), self.f(c["n"], c["nv"], 3), self.f(c["uv2"], c["nv"], 3), self.u(c["i"], c["ni"])
            L = u[I[:, 0], 2]
            t = v[I]
            g = np.cross(t[:, 2] - t[:, 0], t[:, 1] - t[:, 0])
            a = np.linalg.norm(g, axis=1) / 2
            q = u[I][:, :, :2] * [W, H]
            e1, e2 = q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]
            dens = np.sqrt(np.abs(e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]) / 2 / np.maximum(a, 1e-9))
            on = L > -0.5
            dot = on & (np.abs(e1).max(1) < 1e-3) & (np.abs(e2).max(1) < 1e-3)
            # one texel for a whole piece: only where it is, and how large
            flag = np.zeros(c["nv"], bool)
            if dot.any():
                key, inv = np.unique(u[I[dot, 0]], axis=0, return_inverse=True)
                inv = inv.reshape(-1)
                w = np.maximum(a[dot], 1e-9)
                s = np.bincount(inv, w)
                size = np.bincount(inv, a[dot])
                cen = np.stack([np.bincount(inv, w * t[dot].mean(1)[:, k]) / s for k in range(3)], 1)
                big = size > 0.6  # (too large for one: it gets sheets of its own)
                for k in np.where(~big)[0]:
                    o = small.setdefault(tuple(np.round(key[k], 6)), [np.zeros(3), 0.0])
                    o[0] += cen[k] * s[k]
                    o[1] += s[k]
                dot[np.where(dot)[0][big[inv]]] = False
                flag[I[dot].reshape(-1)] = True
            rest = on & ~dot
            low = rest & (dens < coarse) & (a > 1e-7)
            if low.any():
                # does a lamp reach it at all?
                m = nr[I[low]].mean(1)
                m /= np.maximum(np.linalg.norm(m, axis=1), 1e-9)[:, None]
                gg = g[low] / np.maximum(a[low] * 2, 1e-12)[:, None]
                r = np.random.default_rng(1)
                got = np.zeros(low.sum(), np.float32)
                for k in range(12):
                    b = r.random((low.sum(), 2)).astype(np.float32)
                    b = np.where(b.sum(1, keepdims=True) > 1, 1 - b, b)
                    p = t[low][:, 0] + (t[low][:, 1] - t[low][:, 0]) * b[:, :1] + (t[low][:, 2] - t[low][:, 0]) * b[:, 1:]
                    got = np.maximum(got, self.lit(p, m, gg, 2)[0] @ LUM)
                    if sort:
                        got = np.maximum(got, self.lit(p, -m, gg, 2)[0] @ LUM)
                k = np.where(low)[0][got > 2e-5]
                if len(k):
                    again.append((ci, k, sort))
                    rest[k] = False
            c["_"] = flag
            for k in np.unique(L[rest].astype(int)):
                s = rest & (L.astype(int) == k)
                tris[k].append((q[s].astype(np.float32), t[s], nr[I[s]], np.full(s.sum(), sort)))
        say(len(small), "pieces of one texel;", sum(len(k) for _, k, _ in again), "triangles baked too coarse for the lamps on them, in", len(again), "chunks")
        fresh = self.unwrap(again, fine, coarse) if again else []
        out = []
        for k in range(n):
            out.append(self.sheet(k, tris[k]))
            say("sheet", k)
        for k, s in enumerate(fresh):
            out.append(self.sheet(None, s))
            say("new sheet", k, sum(len(x[0]) for x in s), "triangles")
        # pieces of one texel: the light of the air, all round
        if small:
            key = np.array(list(small))
            at = np.array([o[0] / o[1] for o in small.values()], np.float32)
            z = self.sh(at, 0.25, 64)
            for (u, v, l), p, s in zip(key, at, z):
                x, y, l = int(u * W), int(v * H), int(l)
                rgb, le = self.rgb[l][y, x] * 0.282, (self.lean[l][y, x, :3] / 255.0 - 0.5) * 1.2 / 0.282
                rgb = rgb * self.was_lit(p[None])[0]
                add = np.maximum(s[0], 0) * 0.282095
                L1 = (2 / 3 * 0.488603) * np.array([s[3] @ LUM, s[1] @ LUM, s[2] @ LUM])
                le = (le * (rgb @ LUM) + L1) / max(float((rgb + add) @ LUM), 1e-9)
                self.write(out[l], slice(max(y - 2, 0), y + 2), slice(max(x - 3, 0), x + 3), rgb + add, le)
        say("one-texel pieces")
        l = self.j["light"]
        sys.path.insert(0, HERE)
        l["n"] = len(out)
        l["rgb"], l["lean"] = [self.put(rgbe(o[0])) for o in out], [self.put(o[1]) for o in out]
        for c in self.j["chunks"]:
            f = c.pop("_", None)
            if f is not None and f.any():
                u = self.f(c["uv2"], c["nv"], 3)
                u[f, 2] += 0.25
                c["uv2"] = self.put(u)
        self.airs()
        self.leaves()
        self.herds()
        for d in self.j["lights"]:
            if d["kind"] != "sun":
                d["baked"] = True
        self.j["lit"] = True
        json.dump(self.j, open(self.dir + "/lit.json", "w"), separators=(",", ":"))
        with open(self.dir + "/lit.bin", "wb") as o:
            for k in range(0, len(self.b), 1 << 26):
                o.write(self.b[k : k + (1 << 26)].tobytes())
            for d in self.more:
                o.write(d)
        say("written", round(self.end / 1e6), "MB,", len(out), "sheets")

    def write(self, o, ys, xs, rgb, le):
        m = np.abs(le).max(-1, keepdims=True)
        le = le * np.minimum(1, LEAN / np.maximum(m, 1e-9))
        o[0][ys, xs] = rgb
        o[1][ys, xs, :3] = (np.clip(le / (2 * LEAN) + 0.5, 0, 1) * 255 + 0.5).astype(np.uint8)

    def sheet(self, k, parts, each=8):
        """One sheet anew. k: the old one it is, or none (its parts then say where on the old ones theirs was)."""
        W, H = self.W, self.H
        rgb, lean = np.zeros((H, W, 3), np.float32), np.full((H, W, 4), 128, np.uint8)
        if k is not None:
            lean[..., 3] = self.lean[k][..., 3]
        if not parts:
            return rgb, lean
        uv, V, N = (np.concatenate([p[i] for p in parts]).astype(np.float32) for i in range(3))
        sort = np.concatenate([p[3] for p in parts])
        U = np.concatenate([p[4] for p in parts]).astype(np.float32) if k is None else None
        g = np.cross(V[:, 2] - V[:, 0], V[:, 1] - V[:, 0])
        g /= np.maximum(np.linalg.norm(g, axis=1), 1e-12)[:, None]
        # each texel by four
        s = 2
        who, ba, off = np.full(W * H * s * s, -1, np.int32), np.zeros((W * H * s * s, 2), np.float32), np.full(W * H * s * s, 1e9, np.float32)
        q = np.ascontiguousarray(uv.reshape(-1, 6) * s, np.float32)
        self.so.lay(len(q), q.ctypes.data_as(ctypes.c_void_p), W * s, H * s, ctypes.c_float(1.5 * s), who.ctypes.data_as(ctypes.c_void_p), ba.ctypes.data_as(ctypes.c_void_p), off.ctypes.data_as(ctypes.c_void_p))
        at = np.where(who >= 0)[0]
        t, b = who[at], ba[at]
        mix = lambda a: a[t, 0] * (1 - b[:, :1] - b[:, 1:]) + a[t, 1] * b[:, :1] + a[t, 2] * b[:, 1:]
        P, M = mix(V), mix(N)
        M /= np.maximum(np.linalg.norm(M, axis=1), 1e-9)[:, None]
        E, D = self.lit(P, M, g[t], each)
        # what is seen from both sides: glass takes the light through it, a sheet (a leaf, a rag) has one for each side
        w = np.where(sort[t] > 0)[0]
        if len(w):
            e, d = self.lit(P[w], -M[w], g[t][w], each)
            thin = (sort[t][w] == 1)[:, None]
            D[w] = np.where(thin, D[w] + d, 0)
            E[w] = np.maximum(E[w], np.where(thin, e / 7, e))
        x, y = (at % (W * s) + 0.5) / s, (at // (W * s) + 0.5) / s
        if k is not None:
            i = (y.astype(int), x.astype(int))
            c, l = self.rgb[k][i], (self.lean[k][i][:, :3] / 255.0 - 0.5) * 1.2
            seen = None
        else:
            o = mix(U)
            lay = U[t, 0, 2].astype(int)
            c, l, seen = np.zeros((len(t), 3), np.float32), np.zeros((len(t), 3), np.float32), np.zeros(len(t), np.float32)
            for z in np.unique(lay):
                w = lay == z
                c[w], l[w], seen[w] = self.old(z, o[w, 0] * W, o[w, 1] * H)
        r = self.was_lit(P, M)[:, None]
        face = c * np.maximum((l * M).sum(1, keepdims=True) + 0.282, 0) * r + E
        B = l * ((c @ LUM)[:, None] * r) + D
        # four to one, those within a triangle before those beside it
        w = np.where(off[at] <= 0, 1.0, 1e-3).astype(np.float32)
        to = y.astype(int) * W + x.astype(int)
        S = np.bincount(to, w, W * H)
        bring = lambda a: np.stack([np.bincount(to, w * a[:, i], W * H) for i in range(a.shape[1])], 1) / np.maximum(S, 1e-12)[:, None]
        f, B = bring(face).astype(np.float32), bring(B).astype(np.float32)
        le = B / np.maximum(f @ LUM, 1e-9)[:, None]
        has = S > 0
        m = np.abs(le).max(1, keepdims=True)
        le = le * np.minimum(1, LEAN / np.maximum(m, 1e-9))
        rgb.reshape(-1, 3)[has] = f[has]
        lean.reshape(-1, 4)[has, :3] = (np.clip(le / (2 * LEAN) + 0.5, 0, 1) * 255 + 0.5).astype(np.uint8)[has]
        if seen is not None:
            lean.reshape(-1, 4)[has, 3] = np.clip(bring(seen[:, None])[has, 0] * 255 + 0.5, 0, 255).astype(np.uint8)
        return rgb, lean

    def unwrap(self, again, fine, coarse):
        """New places on new sheets for what was baked too coarse, and those written into its chunks."""
        import xatlas

        W, H = self.W, self.H
        at = xatlas.Atlas()
        info = []
        for ci, k, sort in again:
            c = self.j["chunks"][ci]
            v, nr, I = self.f(c["v"], c["nv"], 3), self.f(c["n"], c["nv"], 3), self.u(c["i"], c["ni"])
            uq, inv = np.unique(I[k], return_inverse=True)
            at.add_mesh(np.ascontiguousarray(v[uq]), inv.reshape(-1, 3).astype(np.uint32), np.ascontiguousarray(nr[uq]))
            info.append((c, k, uq, I, sort))
        co, po = xatlas.ChartOptions(), xatlas.PackOptions()
        co.max_iterations = 1
        po.texels_per_unit = fine
        po.resolution = H  # (square ones: two lie side by side on a sheet of ours)
        po.padding = 2
        po.bilinear = True
        po.create_image = False
        at.generate(co, po)
        say("unwrapped:", at.width, "x", at.height, "times", at.atlas_count, "used %.2f" % (at.utilization[0] if hasattr(at.utilization, "__len__") else at.utilization))
        base = len(self.rgb)
        fresh = {}
        for m, (c, k, uq, I, sort) in enumerate(info):
            vm, ix, uv = at[m]
            page = np.asarray(at.get_mesh_vertex_assignment(m)[0]).reshape(-1).astype(np.int64)
            page[page >= at.atlas_count] = 0  # (faces of no size have no place)
            old = self.f(c["uv2"], c["nv"], 3)
            src = uq[vm]
            t = ix.reshape(-1, 3)
            lay = base + page // 2
            v, nr = self.f(c["v"], c["nv"], 3), self.f(c["n"], c["nv"], 3)
            q = np.column_stack([(uv[:, 0] * at.width + (page % 2) * H) / W, uv[:, 1] * at.height / H, lay]).astype(np.float32)
            for l in np.unique(lay[t[:, 0]]):
                s = lay[t[:, 0]] == l
                fresh.setdefault(int(l) - base, []).append((q[t[s]][:, :, :2] * np.array([W, H], np.float32), v[src][t[s]], nr[src][t[s]], np.full(s.sum(), sort), old[src][t[s]]))
            # the chunk: its other triangles as they were, these with corners of their own
            keep = np.ones(len(I), bool)
            keep[k] = False
            n0 = c["nv"]
            J = np.concatenate([I[keep], t.astype(np.uint32) + n0])
            used, inv = np.unique(J, return_inverse=True)
            for key, w, ty in (("v", 3, "<f4"), ("n", 3, "<f4"), ("t", 4, "<f4"), ("uv", 2, "<f4"), ("uv3", 2, "<f4"), ("uv2", 3, "<f4"), ("c", 1, "<u4")):
                a = np.frombuffer(self.b[c[key] : c[key] + n0 * w * 4].tobytes(), ty).reshape(n0, w)
                a = np.concatenate([a, q if key == "uv2" else a[src]])[used]
                c[key] = ("put", a)
            c["i"] = ("put", inv.reshape(-1, 3).astype("<u4"))
            c["nv"], c["ni"] = len(used), J.size
            c["_"] = np.concatenate([c["_"], np.zeros(len(src), bool)])[used]
        for c, *_ in info:
            for key in ("v", "n", "t", "uv", "uv3", "uv2", "c", "i"):
                c[key] = self.put(c[key][1])
        # (read again from here on)
        self.b = np.concatenate([self.b, np.frombuffer(b"".join(self.more), np.uint8)])
        self.more = []
        return [fresh.get(i, []) for i in range(max(fresh) + 1)]

    # ---------------------------------------------------------------- the air, and what is lit by it
    def airs(self):
        a = self.j["air"]
        ax = [np.array(x, np.float32) for x in a["ax"]]
        g = np.stack(np.meshgrid(*ax, indexing="ij"), -1).reshape(-1, 3)
        z = self.f(a["sh"], len(g) * 9, 3).reshape(-1, 9, 3)
        self.ax, self.was = ax, z
        near = np.zeros(len(g), bool)
        for l in self.lamps:
            near |= ((g - np.array(l.at[:])) ** 2).sum(1) < (l.reach + 1.5) ** 2
        add = np.zeros_like(z)
        add[near] = self.sh(g[near], 0.9, 96)
        z = z * self.was_lit(g)[:, None, None] + add
        a["sh"] = self.put(z.astype("<f4"))
        say(int(near.sum()), "of", len(g), "places in the air")

    def leaves(self):
        """What falls on either side of each door, shut: from ahead of it, above, below and the two hands."""
        from scipy.interpolate import RegularGridInterpolator as R

        ax = self.ax
        g = R(ax, self.was[:, :4, :].reshape(*[len(a) for a in ax], 4, 3))
        for d in self.j.get("doors", []):
            X = np.array(d["x"], np.float32)
            lo, hi = np.array(d["lo"], np.float32), np.array(d["hi"], np.float32)
            thin = 0 if hi[0] - lo[0] < hi[2] - lo[2] else 2
            wide = 2 - thin
            a, b = np.meshgrid(np.linspace(0.12, 0.88, 5), np.linspace(0.08, 0.92, 9))
            d["thin"], d["side"] = thin, []
            for s in (-1, 1):
                p = np.zeros((a.size, 3), np.float32)
                p[:, wide], p[:, 1] = lo[wide] + (hi - lo)[wide] * a.ravel(), lo[1] + (hi - lo)[1] * b.ravel()
                p[:, thin] = (hi if s > 0 else lo)[thin] + s * 0.05
                P = p @ X[:, :3].T + X[:, 3]
                o = []
                f = np.zeros(3, np.float32)
                f[thin] = s
                for n in (f, [0, 1, 0], [0, -1, 0], np.roll(f, 2 if thin == 0 else 1), -np.roll(f, 2 if thin == 0 else 1)):
                    n = X[:, :3] @ np.array(n, np.float32)
                    N = np.broadcast_to(n, P.shape)
                    Q = P + X[:, :3] @ f * 0.75
                    z = g(np.stack([np.clip(Q[:, k], ax[k][0], ax[k][-1]) for k in range(3)], 1))
                    c = np.maximum(z[:, 0] * 0.282095 + (2 / 3 * 0.488603) * (z[:, 3] * n[0] + z[:, 1] * n[1] + z[:, 2] * n[2]), 0)
                    o.append((c * self.was_lit(Q)[:, None] + self.lit(P, N, N, 16)[0]).mean(0).tolist())
                d["side"].append(o)
        say(len(self.j.get("doors", [])), "doors")

    def herds(self):
        if not self.j.get("herds"):
            return
        from scipy.interpolate import RegularGridInterpolator as R

        ax = self.ax
        g = R(ax, self.was[:, :4, :].reshape(*[len(a) for a in ax], 4, 3))
        def of(at, box):
            z = g(np.stack([np.clip(at[:, k], ax[k][0], ax[k][-1]) for k in range(3)], 1)) * self.was_lit(at)[:, None, None] + self.sh(at, box)[:, :4]
            c = np.maximum(z[:, 0], 0) * 0.282095
            l = np.maximum(z[:, 0] @ LUM, 1e-9)[:, None] * 0.282095
            return c, np.clip((2 / 3 * 0.488603) * np.stack([z[:, 3] @ LUM, z[:, 1] @ LUM, z[:, 2] @ LUM], 1) / l, -2, 2)
        for h in self.j["herds"]:
            X = self.f(h["x"], h["n"], 12).reshape(-1, 3, 4)
            high = max(min(self.j["meshes"][h["mesh"]]["high"], 6.0) * 0.8, 0.5)
            a, la = of((X[:, :, 3] + [0, 0.4, 0]).astype(np.float32), 0.6)
            b, lb = of((X[:, :, 3] + X[:, :, 1] * high).astype(np.float32), 0.6)
            la = (la + lb) / 2
            h["a"] = self.put(np.column_stack([a, la[:, 0]]).astype("<f4"))
            h["b"] = self.put(np.column_stack([np.clip(b.sum(1) / np.maximum(a.sum(1), 1e-6), 0, 8), la[:, 1:], high * np.linalg.norm(X[:, :, 1], axis=1)]).astype("<f4"))
        say(len(self.j["herds"]), "herds")


def rgbe(a):
    """Colours as Godot's FORMAT_RGBE9995 (maps.py rgbe)."""
    a = np.clip(a, 0, 65408.0).astype(np.float64)
    m = a.max(-1)
    e = np.where(m > 1e-12, np.floor(np.log2(np.maximum(m, 1e-12))), -16)
    e = np.maximum(-16, e) + 1 + 15
    d = np.exp2(e - 15 - 9)
    big = np.floor(m / d + 0.5) == 512
    d, e = np.where(big, d * 2, d), np.where(big, e + 1, e)
    q = np.minimum(np.floor(a / d[..., None] + 0.5), 511).astype(np.uint32)
    return (q[..., 0] | (q[..., 1] << 9) | (q[..., 2] << 18) | (e.astype(np.uint32) << 27)).astype("<u4")


if __name__ == "__main__":
    so = os.path.join(sys.argv[3] if len(sys.argv) > 3 else "/tmp", "liblamps.so")
    if not os.path.exists(so) or os.path.getmtime(so) < os.path.getmtime(HERE + "/lamps.cpp"):
        subprocess.check_call(["g++", "-O3", "-march=native", "-fopenmp", "-shared", "-fPIC", HERE + "/lamps.cpp", "-o", so])
    Map(sys.argv[1], sys.argv[2], so).run()
