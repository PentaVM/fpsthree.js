#!/usr/bin/env python3
"""Fewer triangles for a migrated map, where nobody could tell: what was modelled for a film is laid anew with as
few as keep it within a fraction of a millimetre of what it was, its normals, uvs and paint kept to the same measure.

    python3 thin.py <ext> <hospital|forest>

Reads and rewrites <ext>/<folder>/out/lit.json and .bin (lamps.py leaves them, bake_map.gd takes them from there).
Needs meshoptimizer (pip)."""
import ctypes, json, os, sys, time
from multiprocessing import Pool
import numpy as np
import meshoptimizer as mo

# (its binding does not say what this one takes)
from meshoptimizer._loader import lib as _lib
_u, _p, _f = ctypes.c_size_t, ctypes.c_void_p, ctypes.c_float
_lib.meshopt_simplifyWithAttributes.argtypes = [_p, _p, _u, _p, _u, _u, _p, _u, _p, _u, _p, _u, _f, ctypes.c_uint, _p]
_lib.meshopt_simplifyWithAttributes.restype = _u

MAPS = {"hospital": "psych", "forest": "forest"}
# how far a surface may move, in metres: within the house, and out in the wood (its ground is seen from farther off)
OFF = {"hospital": (0.001, 0.001), "forest": (0.001, 0.0025)}
HOUSE = {"forest": [(-104.0, -82.0, -17.0, 11.0)]}  # x0 x1 z0 z1 of what is taken for indoors
MANY = 4000  # triangles in one mesh, before it is worth taking apart
STEPS = (0.002, 0.004, 0.008, 0.016, 0.032, 0.064)  # how far those for farther off may stray, in metres
T0 = time.time()
KEYS = (("v", 3, "<f4"), ("n", 3, "<f4"), ("t", 4, "<f4"), ("uv", 2, "<f4"), ("uv3", 2, "<f4"), ("uv2", 3, "<f4"), ("c", 4, "u1"))


def say(*a):
    print("%5.0f s " % (time.time() - T0), *a, flush=True)


def load(b, c):
    o = {}
    for k, w, t in KEYS:
        if c.get(k) is None:
            continue
        s = 1 if t == "u1" else 4
        o[k] = np.frombuffer(b[c[k] : c[k] + c["nv"] * w * s].tobytes(), t).reshape(c["nv"], w)
    return o, np.frombuffer(b[c["i"] : c["i"] + c["ni"] * 4].tobytes(), "<u4")


def weld(a, I):
    """What is the same corner written several times, once (its tangent the middle of theirs)."""
    q = [np.ascontiguousarray(a["v"]).view("<i4")]
    for k, by in (("n", 100), ("uv", 16384), ("uv3", 16384), ("uv2", 32768)):
        if k in a:
            q.append(np.round(a[k] * by).astype("<i4"))
    if "t" in a:
        q.append((a["t"][:, 3:] > 0).astype("<i4"))
    if "c" in a:
        q.append(a["c"].astype("<i4"))
    q = np.ascontiguousarray(np.concatenate(q, 1))
    _, first, inv = np.unique(q.view(np.dtype((np.void, q.shape[1] * 4))).ravel(), return_index=True, return_inverse=True)
    inv = inv.reshape(-1)
    o = {k: x[first] for k, x in a.items()}
    if "t" in a:
        m = np.stack([np.bincount(inv, a["t"][:, k], len(first)) for k in range(3)], 1)
        l = np.linalg.norm(m, axis=1)
        o["t"] = o["t"].copy()
        w = l > 0.3
        o["t"][w, :3] = m[w] / l[w][:, None]
    return o, inv.astype("<u4")[I]


def span(p, q, t):
    """Metres to one of its uv, by area."""
    a = np.linalg.norm(np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]]), axis=1)
    e, f = q[t[:, 1]] - q[t[:, 0]], q[t[:, 2]] - q[t[:, 0]]
    b = np.abs(e[:, 0] * f[:, 1] - e[:, 1] * f[:, 0])
    return float(np.sqrt(a.sum() / max(b.sum(), 1e-12)))


def fewer(p, at, w, I, off, edge=False):
    out = np.zeros(len(I), np.uint32)
    n = mo.simplify_with_attributes(out, I, p, at, w, target_index_count=3, target_error=off, options=mo.SIMPLIFY_ERROR_ABSOLUTE | (mo.SIMPLIFY_LOCK_BORDER if edge else mo.SIMPLIFY_PRUNE))
    return out[:n].copy()


def tidy(p, I):
    """In the order the graphics card likes best: near ones reused, those before the others first."""
    J = np.zeros_like(I)
    mo.optimize_vertex_cache(J, I, len(I), len(p))
    mo.optimize_overdraw(I, J, p, len(J), len(p), 12, 1.05)
    return I


def taken(a, I):
    """Only the corners in use, in the order they are used."""
    used, first, inv = np.unique(I, return_index=True, return_inverse=True)
    order = np.argsort(first)
    to = np.empty(len(order), np.uint32)
    to[order] = np.arange(len(order), dtype=np.uint32)
    return {q: x[used[order]] for q, x in a.items()}, to[inv.reshape(-1)]


def bare(a, I):
    a, I = weld(a, I)
    t = I.reshape(-1, 3)
    v = a["v"][t]
    t = t[(v[:, 0] != v[:, 1]).any(1) & (v[:, 1] != v[:, 2]).any(1) & (v[:, 0] != v[:, 2]).any(1)]
    return a, np.ascontiguousarray(t.reshape(-1), np.uint32)


def weigh(a, I):
    """What a change in each of its numbers counts as, in metres."""
    p = np.ascontiguousarray(a["v"], np.float32)
    t = I.reshape(-1, 3)
    ext = float((p.max(0) - p.min(0)).max()) or 1.0
    at, w = [a["n"]], [0.005] * 3
    for k, f in (("uv", 0.3), ("uv2", 0.1)):
        if k in a:
            at.append(a[k][:, :2])
            w += [min(span(p, a[k], t), 50.0) * f] * 2
    if "c" in a and (a["c"] != 255).any():
        at.append(a["c"] / 255.0)
        w += [0.15] * 4  # (paint that comes off shows by where it ends)
    return p, np.ascontiguousarray(np.concatenate(at, 1), np.float32), np.asarray(w, np.float32) / ext


def thin(a, I, off):
    a, I = bare(a, I)
    if len(I):
        p, at, w = weigh(a, I)
        I = fewer(p, at, w, I, off)
        if len(I):
            return taken(a, tidy(p, I))
    return a, I


def steps(a, I, edge):
    """The same with fewer still, for farther off: [how far it strays, its triangles]."""
    if len(I) < 90:
        return []
    p, at, w = weigh(a, I)
    out, last = [], len(I)
    for e in STEPS:
        J = fewer(p, at, w, I, e, edge)
        if len(J) < 3:
            break
        if len(J) <= last * 0.8:
            out.append((e, tidy(p, J)))
            last = len(J)
    return out


def leaves(a, I):
    """A plant's leaves or blades for farther off: some of them, wider by what the others covered. None if it is not many."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components

    t = I.reshape(-1, 3)
    p = np.ascontiguousarray(a["v"], np.float32)
    _, at = np.unique(p.view(np.dtype((np.void, 12))).ravel(), return_inverse=True)
    at = at.reshape(-1)
    e = np.concatenate([at[t[:, [0, 1]]], at[t[:, [1, 2]]]])
    k, lab = connected_components(coo_matrix((np.ones(len(e), np.int8), (e[:, 0], e[:, 1])), (at.max() + 1,) * 2), directed=False)
    if k < 24 or len(t) < 300:
        return None
    of = lab[at]  # of each corner
    num = np.maximum(np.bincount(of, minlength=k), 1)
    mid = np.stack([np.bincount(of, p[:, i], k) for i in range(3)], 1) / num[:, None]
    q = p - mid[of]
    cov = np.stack([np.bincount(of, q[:, i] * q[:, l], k) for i in range(3) for l in range(3)], 1).reshape(k, 3, 3)
    val, vec = np.linalg.eigh(cov)
    size = np.sqrt(np.maximum(val, 0) / num[:, None, None][:, 0])
    blade = size[:, 2] > 3 * size[:, 1]
    rank = np.random.default_rng(7).permutation(k)
    n0 = len(p)
    parts, out = [a], []
    for e, r in ((0.012, 0.6), (0.022, 0.36), (0.04, 0.2), (0.07, 0.1)):
        stay = rank < max(8, k * r)
        r = stay.mean()
        w = np.where(blade, min(1 / r, 3.0), min(r**-0.5, 2.0))
        l = np.where(blade, 1.0, w)
        c = np.einsum("ij,ijk->ik", q, vec[of])  # along its own three ways
        c *= np.stack([w, w, l], 1)[of]
        b = {x: y.copy() for x, y in a.items()}
        b["v"] = (mid[of] + np.einsum("ik,ijk->ij", c, vec[of])).astype(np.float32)
        J = t[stay[of[t[:, 0]]]].reshape(-1)
        b, J = taken(b, J)
        pp, attr, ww = weigh(b, J)
        J = fewer(pp, attr, ww, J, e / 3)
        b, J = taken(b, tidy(pp, J))
        parts.append(b)
        out.append((e, J + n0))
        n0 += len(b["v"])
    return {x: np.concatenate([y[x] for y in parts]) for x in a}, I, [(e, J.astype(np.uint32)) for e, J in out]


def shadow(a, I, more):
    """For its shadow, and the depth before the picture: its places alone."""
    v = np.ascontiguousarray(a["v"])
    q, first, inv = np.unique(v.view(np.dtype((np.void, 12))).ravel(), return_index=True, return_inverse=True)
    to = np.argsort(np.argsort(first)).astype(np.uint32)[inv.reshape(-1)]
    out = np.zeros((len(q), 3), np.float32)
    out[to] = v
    f = lambda J: (lambda t: t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])].reshape(-1))(to[J].reshape(-1, 3))
    # (as many steps as the thing itself has: the engine asks both for the same one)
    return out, f(I), [(e, f(J) if len(f(J)) else np.zeros(3, np.uint32)) for e, J in more]


def apart(a, I):
    """What is many triangles in one mesh, in several that each lie close together, no object cut in two (but what is as large as a road): each is then
    drawn with as few as its own distance asks for, and not at all where it is not in view."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components

    if len(I) // 3 <= MANY:
        return [(a, I, False)]
    p, t = a["v"], I.reshape(-1, 3)
    _, at = np.unique(p.view(np.dtype((np.void, 12))).ravel(), return_inverse=True)
    at = at.reshape(-1)
    n = at.max() + 1
    e = np.concatenate([at[t[:, [0, 1]]], at[t[:, [1, 2]]]])
    _, lab = connected_components(coo_matrix((np.ones(len(e), np.int8), (e[:, 0], e[:, 1])), (n, n)), directed=False)
    of = lab[at[t[:, 0]]]
    k = of.max() + 1
    cen, num = p[t].mean(1), np.bincount(of, minlength=k)
    mid = np.stack([np.bincount(of, cen[:, i], k) for i in range(3)], 1) / np.maximum(num, 1)[:, None]
    groups, todo = [], [np.arange(k)[num > 0]]
    while todo:
        g = todo.pop()
        w = mid[g].max(0) - mid[g].min(0)
        ax = int(w.argmax())
        if num[g].sum() <= MANY or len(g) == 1 or w[ax] < 1.2:
            groups.append(g)
            continue
        half = (mid[g][:, ax].max() + mid[g][:, ax].min()) / 2
        l = mid[g][:, ax] <= half
        todo += [g[l], g[~l]]
    where = np.empty(k, int)
    for i, g in enumerate(groups):
        where[g] = i
    out = []
    for i in range(len(groups)):
        J = np.where(where[of] == i)[0]
        if len(J) <= 3 * MANY:
            out.append(taken(a, t[J].reshape(-1)) + (False,))
            continue
        # one thing and as large as a road: it is cut all the same, its cuts kept as they are at every distance
        todo = [J]
        while todo:
            J = todo.pop()
            w = cen[J].max(0) - cen[J].min(0)
            ax = int(w.argmax())
            if len(J) <= 2 * MANY or w[ax] < 2.5:
                out.append(taken(a, t[J].reshape(-1)) + (True,))
                continue
            m = np.median(cen[J][:, ax])
            todo += [J[cen[J][:, ax] <= m], J[cen[J][:, ax] > m]]
    return out


def one(job):
    path, c, off, cut, paint, leaf = job
    b = np.memmap(path, np.uint8, "r")
    a, I = load(b, c)
    if not paint and "c" in a: # (nothing of its material asks for it)
        a["c"] = np.full_like(a["c"], 255)
    n0 = len(I) // 3
    a, I = thin(a, I, off)
    out = []
    for q, J, edge in apart(a, I) if cut else [(a, I, False)]:
        if len(J):
            full = leaves(q, J) if leaf else None
            if full:
                q, J, more = full
            else:
                more = steps(q, J, edge)
            dark = shadow(q, J, more)
            if len(dark[1]) == 0:
                continue
            out.append(({k: np.ascontiguousarray(x) for k, x in q.items()}, np.ascontiguousarray(J, "<u4"), more, dark))
    return n0, c["nv"], out


def shade(job):
    """What throws the shadows of a stretch of the map: all its pieces as one, their places alone, a few millimetres
    from what is seen (as tools/bake_shade.gd does by the yard's). Of what is far from the next, one each."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components

    path, cs, off = job
    b = np.memmap(path, np.uint8, "r")
    P, T, n = [], [], 0
    for c in cs:
        d = c["dark"]
        P.append(np.frombuffer(b[d["v"] : d["v"] + d["nv"] * 12].tobytes(), "<f4").reshape(-1, 3))
        T.append(np.frombuffer(b[d["i"] : d["i"] + d["ni"] * 4].tobytes(), "<u4").reshape(-1, 3).astype(np.int64) + n)
        n += len(P[-1])
    P, T = np.concatenate(P), np.concatenate(T)
    _, first, at = np.unique(P.view(np.dtype((np.void, 12))).ravel(), return_index=True, return_inverse=True)
    P, T = np.ascontiguousarray(P[first]), at.reshape(-1)[T]
    T = T[(T[:, 0] != T[:, 1]) & (T[:, 1] != T[:, 2]) & (T[:, 2] != T[:, 0])]
    e = np.concatenate([T[:, [0, 1]], T[:, [1, 2]]])
    k, lab = connected_components(coo_matrix((np.ones(len(e), np.int8), (e[:, 0], e[:, 1])), (len(P),) * 2), directed=False)
    of = lab[T[:, 0]]
    lo, hi = np.full((k, 3), 1e9), np.full((k, 3), -1e9)
    np.minimum.at(lo, lab, P)
    np.maximum.at(hi, lab, P)
    key = np.floor((lo + hi) / 2 / [6.0, 4.0, 6.0]).astype(np.int64)
    _, key = np.unique(key, axis=0, return_inverse=True)
    key = key.reshape(-1)[of]
    out = []
    for q in range(key.max() + 1):
        I = T[key == q].reshape(-1).astype(np.uint32)
        use, I = np.unique(I, return_inverse=True)
        p, I = np.ascontiguousarray(P[use], np.float32), I.reshape(-1).astype(np.uint32)
        far = []
        for e in (off, 0.008, 0.016, 0.032, 0.064):
            J = np.zeros(len(I), np.uint32)
            J = J[: mo.simplify(J, I, p, target_index_count=3, target_error=e, options=mo.SIMPLIFY_ERROR_ABSOLUTE | mo.SIMPLIFY_PRUNE)]
            J = tidy(p, J)
            if e == off:
                if len(J) == 0:
                    break
                use, I = np.unique(J, return_inverse=True)
                p, I = np.ascontiguousarray(p[use]), I.reshape(-1).astype(np.uint32)
                last = len(I)
            elif len(J) < last * 0.8 and len(J):
                far.append((e, J))
                last = len(J)
        if len(I) and len(p):
            out.append((p, I, far))
    return out


def main():
    ext, id = sys.argv[1], sys.argv[2]
    d = os.path.join(ext, MAPS[id], "out")
    j = json.load(open(d + "/lit.json"))
    path = d + "/lit.bin"
    b = np.memmap(path, np.uint8, "r")
    if j.get("thin"):
        sys.exit("already done: lamps.py first")
    end = len(b)
    def paint(m):
        d = j["mats"][m]
        return d["kind"] in ("blend", "land") or any(d.get(k) for k in ("bB", "dirt", "wet")) or bool(isinstance(d.get("moss"), dict) and d["moss"].get("painted"))

    box = lambda c: (lambda v: (v.min(0) + v.max(0)) / 2)(np.frombuffer(b[c["v"] : c["v"] + c["nv"] * 12].tobytes(), "<f4").reshape(-1, 3))
    jobs, to = [], []
    # (what is taken out where a window is broken in: site.gd open_up. Of blinds and bars, those that throw a shadow)
    seen = set()
    for c in j["chunks"]:
        k = (tuple(c["cell"]), c["mat"])
        c["opens"] = k in seen or c["mat"].startswith("MI_Window")
        seen.add(k)
    for c in j["chunks"]:
        m = box(c)
        inside = any(x0 < m[0] < x1 and z0 < m[2] < z1 for x0, x1, z0, z1 in HOUSE.get(id, []))
        jobs.append((path, c, OFF[id][0 if inside else 1], True, paint(c["mat"]), False))
        to.append(c)
    for h in j.get("meshes", []) + j.get("doors", []):
        for c in h["secs"]:
            jobs.append((path, c, 0.0015, False, paint(c["mat"]), bool(j["mats"][c["mat"]].get("cut"))))
            to.append(c)
    say(len(jobs), "meshes")
    was = now = vw = vn = 0
    top, more, less = [], [], {}
    o = None

    def put(x):
        nonlocal end
        pad = -end % 8
        o.write(b"\0" * pad + x.tobytes())
        at = end + pad
        end = at + x.nbytes
        return at

    with Pool(4) as pool, open(path, "ab") as o:
        for c, (n0, v0, parts) in zip(to, pool.imap(one, jobs, 4)):
            n1 = sum(len(I) // 3 for _, I, _, _ in parts)
            top.append((n0 - n1, c["mat"], n0, n1, len(parts)))
            was, now, vw, vn = was + n0, now + n1, vw + v0, vn + sum(len(p[0]["v"]) for p in parts)
            if not parts:
                c["ni"] = 0
            for q, (a, I, far, dark) in enumerate(parts):
                if q:
                    c = dict(c)
                    more.append(c)
                for k, x in a.items():
                    c[k] = put(x)
                c["i"], c["nv"], c["ni"] = put(I), len(a["v"]), len(I)
                c["far"] = [[e, put(J.astype("<u4")), len(J)] for e, J in far]
                c["dark"] = {"v": put(dark[0]), "nv": len(dark[0]), "i": put(dark[1].astype("<u4")), "ni": len(dark[1]), "far": [[e, put(J.astype("<u4")), len(J)] for e, J in dark[2]]}
                for k, (e, J) in enumerate(far):
                    less[k] = less.get(k, 0) + len(J) // 3
    say("triangles %d -> %d, corners %d -> %d" % (was, now, vw, vn))
    for q in sorted(top, reverse=True)[:12]:
        say("  %-40s %7d -> %6d in %d" % (q[1][:40], q[2], q[3], q[4]))
    j["chunks"] = [c for c in j["chunks"] + more if c["ni"] > 0]
    say(len(j["chunks"]), "pieces; farther off:", less)
    # ---- what throws the shadows
    def kind(m):
        d = j["mats"][m]
        return "no" if d["kind"] in ("glass", "glow", "alpha") else "own" if d.get("cut") else "two" if d.get("two") else "one"
    G = {}
    for c in j["chunks"]:
        c["cast"] = bool(c["shadow"]) and kind(c["mat"]) != "no"
        if c["cast"] and not c["opens"] and kind(c["mat"]) != "own":
            G.setdefault((tuple(c["cell"]), kind(c["mat"])), []).append(c)
            c["cast"] = False
    b = np.memmap(path, np.uint8, "r") # (longer than it was)
    j["shades"], n0, n1 = [], sum(c["dark"]["ni"] for g in G.values() for c in g) // 3, 0
    with Pool(4) as pool, open(path, "ab") as o:
        for ((cell, how), g), parts in zip(G.items(), pool.imap(shade, [(path, g, 0.003 if any(x0 < m[0] < x1 and z0 < m[2] < z1 for x0, x1, z0, z1 in HOUSE.get(id, [])) or id not in HOUSE else 0.006) for g in G.values() for m in [box(g[0])]], 2)):
            for p, I, far in parts:
                n1 += len(I) // 3
                j["shades"].append({"two": how == "two", "dark": {"v": put(p), "nv": len(p), "i": put(I), "ni": len(I), "far": [[e, put(J), len(J)] for e, J in far]}})
    say("shadows: %d pieces, %d triangles -> %d, %d" % (sum(len(g) for g in G.values()), n0, len(j["shades"]), n1))
    j["thin"] = True
    json.dump(j, open(d + "/lit.json", "w"), separators=(",", ":"))


main()
