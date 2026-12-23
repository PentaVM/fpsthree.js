"""The crowd: bodies out of MakeHuman's assets (CC0), dressed, painted dead, bound to the crowd's bones, and the movements
of moves.py worked out for each.

python3 people.py <opt/makehuman/data> moves.npz <out folder> <godot/assets/soldier.glb>   then   godot -s tools/bake_crowd.gd -- <out folder>"""
import json, os, sys
import numpy as np
from PIL import Image
import body as B
import paint as K
import recruit
from moves import mat, FPS

SIZE = 2048
IX = B.IX
face = lambda **k: {("%s/%s%s" % (a.split("__")[0], s, a.split("__")[1])): v for a, v in k.items() for s in (("l-", "r-") if a.split("__")[0] in ("cheek", "eyes") else ("",))}
def gaunt(x, **more):
    f = {"cheek/l-cheek-volume-decr": x, "cheek/r-cheek-volume-decr": x * .8, "cheek/l-cheek-inner-decr": x * .8, "cheek/r-cheek-inner-decr": x, "head/head-fat-decr": x * .8, "cheek/l-cheek-bones-incr": x * .6, "cheek/r-cheek-bones-incr": x * .6,
        "eyes/l-eye-push1-in": .5 * x, "eyes/r-eye-push1-in": .5 * x, "eyes/l-eye-height2-incr": .35, "eyes/r-eye-height2-decr": .2, "forehead/forehead-temple-decr": x, "mouth/mouth-lowerlip-middle-down": .5, "mouth/mouth-upperlip-middle-up": .5, "mouth/mouth-lowerlip-volume-decr": .6, "mouth/mouth-upperlip-volume-decr": .7}
    f.update({k.replace("__", "/").replace("_", "-"): v for k, v in more.items()})
    return f

W1 = {"caucasian": 1}
# who they were
PEOPLE = [
    dict(name="docker", gender="male", old=.35, muscle=.35, weight=.25, height=.10, race=W1, face=gaunt(.6, nose__nose_hump_incr=.7, chin__chin_width_incr=.5, neck__neck_scale_horiz_incr=.4), skin="light", cloth="male_worksuit01", shoes="shoes01", hair="short02"),
    dict(name="clerk", gender="male", old=.45, muscle=-.35, weight=-.35, height=.25, race={"caucasian": .4, "asian": .6}, face=gaunt(.9, nose__nose_scale_horiz_incr=.3), skin="light2", cloth="male_elegantsuit01", shoes="shoes03", hair="short04"),
    dict(name="shirt", gender="male", old=.2, muscle=.1, weight=-.2, height=.05, race={"african": 1}, face=gaunt(.7, chin__chin_jaw_drop_incr=.4), skin="dark", cloth="male_casualsuit01", shoes="shoes02", hair="short01"),
    dict(name="jacket", gender="male", old=.7, muscle=-.1, weight=.1, height=-.05, race=W1, face=gaunt(.8, nose__nose_volume_incr=.6, forehead__forehead_scale_vert_incr=.5), skin="old", cloth="male_casualsuit05", shoes="shoes01", hair=""),
    dict(name="fat", gender="male", old=.4, muscle=-.3, weight=.95, height=-.1, race=W1, face={"head/head-fat-incr": .5, "neck/neck-double-incr": .8, "eyes/l-eye-bag-incr": .8, "eyes/r-eye-bag-incr": .8, "mouth/mouth-lowerlip-middle-down": .6}, skin="light2", cloth="male_casualsuit02", shoes="shoes02", hair="short02"),
    dict(name="girl", gender="female", old=.1, muscle=-.2, weight=-.2, height=0, race=W1, face=gaunt(.6), skin="woman", cloth="female_casualsuit01", shoes="shoes06", hair="ponytail01"),
    dict(name="office", gender="female", old=.5, muscle=-.4, weight=-.5, height=.05, race=W1, face=gaunt(.9, nose__nose_scale_vert_incr=.3), skin="woman2", cloth="female_elegantsuit01", shoes="shoes03", hair="bob02"),
]
SKINS = {"light": "middleage_lightskinned_male_diffuse", "light2": "young_lightskinned_male_diffuse2", "dark": "middleage_darkskinned_male_diffuse", "old": "old_lightskinned_male_diffuse", "woman": "young_lightskinned_female_diffuse", "woman2": "middleage_lightskinned_female_diffuse2"}
SHOES = ["shoes01", "shoes02", "shoes03", "shoes06"]
STUFF = {"skin": 0, "cloth": 1, "shoes": 2, "hair": 3, "eyes": 4, "mouth": 5} # what a vertex is of

def load(p, size=SIZE):
    im = Image.open(p)
    if im.size[0] != size:
        im = im.resize((size, size), Image.LANCZOS)
    return np.asarray(im.convert("RGBA"), np.float32) / 255

def png(a):
    return Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8))

def no_sign(c, box, blue):
    """The maker's sign off a shirt."""
    import cv2
    x0, y0, x1, y1 = [int(v * SIZE) for v in box]
    im = (c[..., :3] * 255).astype(np.uint8)
    part = im[y0:y1, x0:x1]
    base = np.median(part.reshape(-1, 3), 0)
    m = (np.abs(part.astype(int) - base).sum(-1) > 60).astype(np.uint8)
    m = cv2.dilate(m, np.ones((13, 13), np.uint8))
    im[y0:y1, x0:x1] = cv2.inpaint(part.copy(), m, 9, cv2.INPAINT_TELEA)
    o = c.copy()
    o[..., :3] = im / 255
    r = np.random.default_rng(1).normal(0, .012, (y1 - y0, x1 - x0, 1))
    o[y0:y1, x0:x1, :3] += r * m[..., None]
    return o

def recolour(c, pick, to):
    l = c[..., :3] @ np.array([.3, .59, .11], np.float32)
    k = pick(c)[..., None]
    o = c.copy()
    m = float((l * k[..., 0]).sum() / max(k.sum(), 1))
    o[..., :3] = c[..., :3] * (1 - k) + k * np.clip(l[..., None] / m * np.array(to, np.float32), 0, 1)
    return o

BLUE = lambda c: K.ss(.08, .2, c[..., 2] - c[..., 0]) * K.ss(1.32, 1.6, c[..., 2] / np.maximum(c[..., 1], .02))
def before(name, c):
    if name == "male_casualsuit02":
        c = no_sign(c, (.48, .09, .64, .24), 0)
        jeans = np.zeros(c.shape[:2], np.float32); jeans[int(.405 * SIZE):, :int(.79 * SIZE)] = 1
        return recolour(c, lambda q: (1 - jeans), (.27, .29, .20))
    if name == "female_casualsuit01":
        c = no_sign(c, (.69, .13, .89, .32), 0)
        top = np.ones(c.shape[:2], np.float32); top[int(.435 * SIZE):, :int(.735 * SIZE)] = 0
        return recolour(c, lambda q: top * K.ss(.05, .12, q[..., 2] - q[..., 0]), (.42, .13, .13))
    if name == "male_worksuit01":
        return recolour(c, lambda q: K.ss(.05, .14, q[..., 2] - q[..., 0]), (.60, .235, .06))
    return c

class Body:
    pass

def make(D, who):
    M = D.at
    h = D.shape(who)
    at = lambda k, n: "%s/%s/%s/%s.mhclo" % (M, k, n, n)
    parts = [("cloth", at("clothes", who["cloth"])), ("shoes", at("clothes", who["shoes"]))]
    if who["hair"]:
        parts.append(("hair", at("hair", who["hair"])))
    parts += [("eyes", M + "/eyes/low-poly/low-poly.mhclo"), ("mouth", at("teeth", "teeth_base")), ("tongue", at("tongue", "tongue01"))]
    fit = [(k, B.fit(D, p, h)) for k, p in parts]
    hide = np.zeros(len(h), bool)
    for k, f in fit:
        if len(f["hides"]) and k in ("cloth", "shoes"):
            hide[f["hides"]] = True
    keep = (D.group == 0) & ~hide[D.faces].all(1)
    t, u = B.tris(D.faces[keep], D.fuv[keep])
    ground = min([f["pos"][:, 1].min() for k, f in fit if k == "shoes"])
    c = lambda x: (x - [0, ground, 0]) * .1
    o = Body()
    o.who, o.parts = who, [("skin", c(h), t, D.uv, u, D.W)]
    for k, f in fit:
        t, u = B.tris(f["faces"], f["fuv"])
        o.parts.append((k, c(f["pos"]), t, f["uv"], u, f["W"]))
    hd, e = B.bones(D, h)
    o.h, o.end = c(hd), {k: c(v) for k, v in e.items()}
    o.T = B.frames(o.h, o.end)
    o.at = lambda n: c(h[D.joints[n]].mean(0))
    o.full = (c(h), B.tris(D.faces[D.group == 0], D.fuv[D.group == 0]), D.uv)
    return o

def corners(p, t, uv, u):
    q = uv[u].copy()
    q[..., 1] = 1 - q[..., 1]
    return q, p[t]

def paint(D, bodies, out, recruits=()):
    """The layers: {name: index}, written as two sheets."""
    M = D.at
    names, col, nor = [], [], []
    def put(n, c, a, nm, ao):
        names.append(n)
        if not isinstance(a, np.ndarray): # (what is not cut out of its picture keeps there how rough it is)
            wet = K.ss(3.7, 5.2, c[..., 0] / np.maximum(np.maximum(c[..., 1], c[..., 2]), .004))
            a = a + (.40 - a) * wet
        col.append(png(np.concatenate([c, a[..., None]], -1)))
        nor.append(png(np.concatenate([nm[..., :2] * .5 + .5, ao[..., None]], -1)))
        print("  layer", len(names) - 1, n)
    one = np.ones((SIZE, SIZE), np.float32)
    flat = np.dstack([one * 0, one * 0, one])
    for i, b in enumerate(bodies):
        w = b.who
        if "skin:" + w["skin"] in names:
            continue
        img = load(M + "/skins/textures/" + SKINS[w["skin"]] + ".png")[..., :3]
        p, hit, tx = K.places(*corners(b.full[0], b.full[1][0], b.full[2], b.full[1][1]))
        eyes = [b.at(D.tail_of["eye.L"]), b.at(D.tail_of["eye.R"])]
        up = (b.at(D.tail_of["oris06.L"]) + b.at(D.tail_of["oris06.R"])) / 2 if "oris06.L" in D.tail_of else b.end["jaw"]
        mouth = up
        r = np.random.default_rng(100 + i)
        surf = b.full[0]
        def on(q, d):
            """The point of the skin farthest along d from about q."""
            m = np.linalg.norm(surf[:13380] - q, axis=1) < .075
            v = surf[:13380][m]
            return v[np.argmax(v @ np.array(d, float))]
        hd = b.h[IX["head"]]
        wounds = [[(on(hd + [.05, .035, .05], [.8, 0, .6]), .019), (on(b.h[IX["neck"]] + [-.05, .03, 0], [-1, .2, .3]), .024), (on((b.h[IX["foreL"]] + b.h[IX["handL"]]) / 2, [.3, .8, .4]), .030)],
            [(on(hd + [-.055, .02, .05], [-.8, -.2, .6]), .022), (on(b.h[IX["neck"]] + [.05, .02, 0], [1, .2, .3]), .021), (on((b.h[IX["foreR"]] + b.h[IX["handR"]]) / 2, [-.3, .8, .4]), .034)],
            [(on(hd + [.03, .14, .05], [.4, .7, .6]), .024), (on(hd + [-.05, .01, .06], [-.7, -.3, .6]), .016), (on(b.h[IX["foreL"]] * .7 + b.h[IX["handL"]] * .3, [0, .8, .6]), .036)]][i % 3]
        c, h = K.skin(img, p, hit, tx, eyes, mouth, wounds, 11 * i + 3, "dark" in w["skin"])
        way = lambda s: (b.h[IX["fing" + s]] - b.h[IX["hand" + s]]) / np.linalg.norm(b.h[IX["fing" + s]] - b.h[IX["hand" + s]])
        c, h = K.hands(c, h, p, [(b.h[IX["hand" + s]], way(s)) for s in "LR"], .95, 13 * i)
        put("skin:" + w["skin"], c, .58, K.relief(h, tx), one)
    for i, b in enumerate(bodies):
        n = b.who["cloth"]
        d = M + "/clothes/%s/%s_" % (n, n)
        c = before(n, load(d + "diffuse.png"))
        k, pos, t, uv, u, W = b.parts[1]
        p, hit, tx = K.places(*corners(pos, t, uv, u))
        ao = load(d + "ao.png")[..., 0] if os.path.exists(d + "ao.png") else one
        nm = load(d + "normal.png")[..., :3] * 2 - 1 if os.path.exists(d + "normal.png") else flat
        chest = b.h[IX["neck"]] + [0, -.10, .10]
        rgb, h = K.cloth(c[..., :3], p, hit, tx, chest, 17 * i + 5, blood=[1.0, .8, .9, 1.0, 1.05, 1.0, .8][i % 7])
        r = K.relief(h, tx)
        nn = np.dstack([nm[..., 0] * .9 + r[..., 0], nm[..., 1] * .9 + r[..., 1], np.maximum(nm[..., 2] * r[..., 2], .2)])
        nn /= np.linalg.norm(nn, axis=-1, keepdims=True)
        put("cloth:" + n, rgb, .88, nn, ao)
    # the shoes, four on a sheet
    S = SIZE // 2
    c, nm = np.zeros((SIZE, SIZE, 3), np.float32), flat.copy()
    for k, s in enumerate(SHOES):
        y, x = (k // 2) * S, (k % 2) * S
        q = load(M + "/clothes/%s/%s_diffuse.png" % (s, s), S)[..., :3]
        g = np.stack(np.meshgrid(np.arange(S) / S, np.arange(S) / S), -1)
        g = np.dstack([g, np.full((S, S), k * 1.0)])
        q = K.mix(q * .8, [.15, .115, .08], K.ss(.42, .72, K.fbm(g, 7, 90 + k, 5)) * .75)
        q = K.mix(q, K.DRY, K.ss(.64, .70, K.fbm(g, 14, 95 + k, 4)) * .9)
        c[y:y + S, x:x + S] = q
        f = M + "/clothes/%s/%s_normal.png" % (s, s)
        if os.path.exists(f):
            nm[y:y + S, x:x + S] = load(f, S)[..., :3] * 2 - 1
    put("shoes", c, .62, nm, one)
    for n in dict.fromkeys(b.who["hair"] for b in bodies if b.who["hair"]):
        d = M + "/hair/%s/" % n
        f = [x for x in os.listdir(d) if x.endswith("diffuse.png")][0]
        q = load(d + f)
        g = np.stack(np.meshgrid(np.arange(SIZE) / SIZE, np.arange(SIZE) / SIZE), -1)
        g = np.dstack([g, one * .3])
        c = q[..., :3]
        l = c.mean(-1, keepdims=True)
        c = K.mix(c, l * np.array([.95, .9, .8]), one * .45) * .8
        c = K.mix(c, c * [.75, .6, .45] + [.03, .02, .01], K.ss(.4, .7, K.fbm(g, 9, 70, 4)) * .7)
        c = K.mix(c, K.DRY, K.ss(.60, .70, K.fbm(g, 6, 75, 4)) * .85)
        h = cv2_blur(l[..., 0], .8) * .0009
        put("hair:" + n, c, q[..., 3], K.relief(h, 1.0 / SIZE), one)
    # eyes, mouth, and what is inside of all of us
    c, nm = np.zeros((SIZE, SIZE, 3), np.float32), flat.copy()
    e = load(M + "/eyes/materials/ice_eye.png", S)[..., :3]
    yy, xx = np.mgrid[0:S, 0:S] / S
    for cx, cy in ((.705, .30), (.293, .705)): # (each iris on its sheet)
        d = np.hypot(xx - cx, yy - cy)
        iris = K.ss(.118, .108, d)
        g = e.mean(-1)
        milk = np.dstack([.62 + .22 * g, .66 + .22 * g, .60 + .22 * g])
        e = K.mix(e, milk, iris * .86)
        e = K.mix(e, [.30, .30, .27], K.ss(.034, .022, d) * .55)
        e = K.mix(e, [.33, .30, .24], K.ss(.012, 0, np.abs(d - .113)) * .7)
    g = np.dstack([xx, yy, np.zeros((S, S))])
    vein = K.ss(.95, .995, 1 - np.abs(2 * K.fbm(g, 24, 61, 3) - 1)) * K.ss(.10, .16, np.minimum(np.hypot(xx - .705, yy - .30), np.hypot(xx - .293, yy - .705)))
    e = K.mix(e * [.90, .84, .70], [.42, .05, .04], vein * .8)
    c[:S, :S] = e
    q = load(M + "/teeth/materials/teeth.png", S)[..., :3]
    l = q.mean(-1)
    tooth = K.ss(.09, .03, q.max(-1) - q.min(-1))
    q = np.where(tooth[..., None] > .5, l[..., None] * np.array([.70, .60, .36]), q * [.55, .40, .42])
    g[..., 2] = 1
    q = K.mix(q, K.BLOOD * .8, K.ss(.44, .60, K.fbm(g, 16, 65, 4)) * .85)
    c[:S, S:] = q
    f = M + "/tongue/tongue01/tongue01_diffuse.png"
    c[S:, :S] = load(f, S)[..., :3] * [.42, .32, .36]
    g = np.dstack([xx * .25, yy * .25, np.zeros((S, S))]) # (25 cm of flesh)
    c[S:, S:] = K.meat(g, 4)
    nm[S:, S:] = K.relief((K.fbm(g, 260, 35) * .004 + K.fbm(g, 700, 37, 2) * .0012).astype(np.float32), .25 / S)
    put("inside", c, .40, nm, one)
    for b in recruits:
        for n, a, m in recruit.paint(b, SIZE):
            names.append(n)
            col.append(png(a))
            nor.append(png(m))
            print("  layer", len(names) - 1, n)
    # the sheets
    cols = 4
    rows = -(-len(names) // cols)
    for f, l in (("albedo", col), ("normal", nor)):
        im = Image.new(l[0].mode, (cols * SIZE, rows * SIZE))
        for k, x in enumerate(l):
            im.paste(x, ((k % cols) * SIZE, (k // cols) * SIZE))
        im.save(out + "/%s.webp" % f, lossless=False, quality=98, method=4, exact=True) if max(im.size) < 16384 else im.save(out + "/%s.png" % f)
        for k, x in enumerate(l):
            x.resize((512, 512), Image.BOX).save(out + "/%s_%02d.png" % (f, k))
    json.dump({"names": names, "cols": cols, "rows": rows}, open(out + "/layers.json", "w"))
    return {n: i for i, n in enumerate(names)}

def cv2_blur(a, s):
    import cv2
    return cv2.GaussianBlur(a.astype(np.float32), (0, 0), s)

QUARTER = {"eyes": (0, 0), "mouth": (.5, 0), "tongue": (0, .5)}
def weave(b, layers):
    """One list of vertices and triangles out of a body's parts."""
    V = {k: [] for k in ("p", "n", "t", "uv", "b", "w", "x")}
    I, base = [], 0
    who = b.who
    leaf = list(range(len(B.NAMES)))
    own = getattr(b, "sheet", None)
    for k, p, t, uv, u, W, *given in b.parts:
        n = given[0] if given else B.normals(p, t)
        key = t.reshape(-1).astype(np.int64) * 1000003 + u.reshape(-1)
        _, first, inv = np.unique(key, return_index=True, return_inverse=True)
        pi, ui = t.reshape(-1)[first], u.reshape(-1)[first]
        tri = inv.reshape(-1, 3)
        q = uv[ui].copy()
        if not own:
            q[:, 1] = 1 - q[:, 1]
        layer = layers[own[k][0]] if own else layers[{"skin": "skin:" + who["skin"], "cloth": "cloth:" + who["cloth"], "shoes": "shoes", "hair": "hair:" + who["hair"]}.get(k, "inside")]
        if own:
            q = q % 1.0 if q.min() < -.01 or q.max() > 1.01 else np.clip(q, 0, 1)
            q = q * own[k][3] + [own[k][1], own[k][2]]
        elif k == "shoes":
            s = SHOES.index(who["shoes"])
            q = (np.clip(q, 0.002, .998) + [s % 2, s // 2]) / 2
        elif k in QUARTER:
            q = np.clip(q, 0.002, .998) / 2 + QUARTER[k]
        P, N = p[pi], n[pi]
        # which way the picture's u runs
        e1, e2 = P[tri[:, 1]] - P[tri[:, 0]], P[tri[:, 2]] - P[tri[:, 0]]
        d1, d2 = q[tri[:, 1]] - q[tri[:, 0]], q[tri[:, 2]] - q[tri[:, 0]]
        det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
        det = np.where(np.abs(det) < 1e-12, 1e-12, det)
        tu = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / det[:, None]
        tv = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) / det[:, None]
        ar = np.linalg.norm(np.cross(e1, e2), axis=1, keepdims=True)
        unit = lambda a: a / np.maximum(np.linalg.norm(a, axis=1, keepdims=True), 1e-9)
        T, Bn = np.zeros_like(P), np.zeros_like(P)
        for j in range(3):
            np.add.at(T, tri[:, j], unit(tu) * ar)
            np.add.at(Bn, tri[:, j], unit(tv) * ar)
        T = unit(T - N * (T * N).sum(1, keepdims=True))
        sign = np.where((np.cross(N, T) * Bn).sum(1) < 0, 1.0, -1.0) # (v runs down)
        w = W[pi]
        order = np.argsort(-w, axis=1)[:, :4]
        ww = np.take_along_axis(w, order, 1)
        ww = ww / ww.sum(1, keepdims=True)
        w8 = np.round(ww * 255).astype(int)
        w8[:, 0] += 255 - w8.sum(1)
        cut = cuts(b, P, w)
        stuff = own[k][4] if own else STUFF.get(k, 5)
        if own and k == "Mark_Helmet1":
            cut[:] = 10
        x = np.stack([np.full(len(P), layer), cut, np.full(len(P), stuff), np.round(bend(w) * 255).astype(int)], 1)
        V["p"].append(P); V["n"].append(N); V["t"].append(np.concatenate([T, sign[:, None]], 1)); V["uv"].append(q)
        V["b"].append(order); V["w"].append(w8); V["x"].append(x)
        I.append(tri + base)
        base += len(P)
    return {k: np.concatenate(v) for k, v in V.items()}, np.concatenate(I)

def under(n):
    return [i for i in range(len(B.NAMES)) if _has(i, IX[n])]

def _has(i, a):
    while i >= 0:
        if i == a:
            return True
        i = B.PARENT[i]
    return False

def cut_at(b):
    """Where each limb comes off: the middle, the way out, the bone that stays, the bone that goes."""
    o = []
    for bone, k, tip, num, up in B.CUTS:
        a = b.h[IX[bone]]
        e = b.h[IX[tip]] if tip != "head" else b.h[IX["head"]]
        d = (e - a) / np.linalg.norm(e - a)
        o.append((a + (e - a) * k, d, IX[bone], num, up))
    if hasattr(b, "sheet"): # (his helmet: within it)
        o.append((b.h[IX["head"]] + [0, .13, .0], np.array([0, 1.0, 0]), IX["head"], 10, 1))
    return o

def cuts(b, P, w):
    c = np.zeros(len(P), int)
    for q, d, bone, num, up in cut_at(b)[:9]:
        of = w[:, under(B.NAMES[bone])].sum(1) > .5
        beyond = ((P - q) @ d) > 0
        if num == 1: # (a head takes all above the plane that hangs on it)
            beyond |= w[:, under("head")].sum(1) > .6
        c[of & beyond] = num
    return c

BEND = {"sp1": .33, "sp2": .66}
def bend(w):
    """How much of the back's bend a vertex takes."""
    legs = set(under("thighL") + under("thighR") + [0])
    k = np.array([0 if i in legs else BEND.get(n, 1.0) for i, n in enumerate(B.NAMES)])
    return np.clip(w @ k, 0, 1)

def main(M, moves, out, soldier=None):
    os.makedirs(out, exist_ok=True)
    D = B.Data(M)
    bodies = [make(D, w) for w in PEOPLE]
    recruits = [recruit.make(soldier)] if soldier else []
    f = out + "/layers.json"
    if os.environ.get("KEEP") and os.path.exists(f):
        layers = {n: i for i, n in enumerate(json.load(open(f))["names"])}
    else:
        layers = paint(D, bodies, out, recruits)
    z = np.load(moves)
    F, P0 = mat(z["F"].astype(float)), z["P"].astype(float)
    blob = open(out + "/people.bin", "wb")
    at = 0
    def put(a):
        nonlocal at
        a = np.ascontiguousarray(a).tobytes()
        blob.write(a)
        at += len(a)
        return at - len(a)
    J = {"fps": FPS, "bones": B.NAMES, "parent": B.PARENT, "clips": [], "bodies": [], "layers": json.load(open(f))}
    s = 0
    for n, i in zip(z["names"], z["info"]):
        J["clips"].append({"name": str(n), "at": s, "n": int(i[0]), "loop": bool(i[1]), "step": float(i[2])})
        s += int(i[0])
    for b in bodies + recruits:
        V, I = weave(b, layers)
        W, p, leg = B.pose(b.h, b.T, F, P0, None)
        # the feet on the floor
        sole = {}
        for n in ("footL", "toeL", "footR", "toeR"):
            m = (V["b"][:, 0] == IX[n]) & (V["w"][:, 0] > 150) & (V["p"][:, 1] < .03)
            q = V["p"][m]
            sole[IX[n]] = np.array([q[np.argmin(q @ d)] for d in ([0, 0, 1.], [0, 0, -1.], [1., 0, 0], [-1., 0, 0])]) if m.any() else b.h[IX[n]][None]
        lo = B.lowest(b.h, W, p, sole)
        go = np.zeros(len(F), np.float32)
        for c, i in zip(J["clips"], z["info"]):
            r = slice(c["at"], c["at"] + c["n"])
            from scipy.ndimage import gaussian_filter1d as g1
            if i[3] == 0:
                p[r, :, 1] -= g1(lo[r], 1.0, mode="wrap" if c["loop"] else "nearest")[:, None]
            elif i[3] == 1:
                p[r, :, 1] -= np.percentile(lo[r], 12)
            elif c["name"].startswith("rise"):
                p[r, :, 1] -= lo[r][-20:].mean()
            else: # (what lies: its belly on the floor)
                S = B.skin(b.h, W[r][::8], p[r][::8])
                k = V["b"][:, 0]
                y = np.einsum("tvj,vj->tv", S[:, k][:, :, 1, :3], V["p"]) + S[:, k][:, :, 1, 3]
                p[r, :, 1] -= np.percentile(y[:, V["p"][:, 1] > .75], .6)
            if c["step"]: # how far each frame gets it; the rest stays on the spot
                z0 = P0[r, 2] * leg
                go[r] = z0
                p[r, :, 2] -= z0[:, None]
        S = B.skin(b.h, W, p)
        J["bodies"].append({"name": b.who["name"], "nv": len(V["p"]), "ni": len(I) * 3, "leg": leg, "tall": float(V["p"][:, 1].max()),
            "p": put(V["p"].astype("<f4")), "n": put(V["n"].astype("<f4")), "t": put(V["t"].astype("<f4")), "uv": put(V["uv"].astype("<f4")),
            "b": put(V["b"].astype(np.uint8)), "w": put(V["w"].astype(np.uint8)), "x": put(V["x"].astype(np.uint8)), "i": put(I.astype("<i4")),
            "skin": put(S.astype("<f2")), "frames": len(S), "go": put(go.astype("<f4")),
            "rest": b.h.tolist(), "cuts": [[*q.tolist(), *d.tolist(), bone, num, up] for q, d, bone, num, up in cut_at(b)],
            "eyes": (b.eyes if hasattr(b, "eyes") else (b.at(D.tail_of["eye.L"]) + b.at(D.tail_of["eye.R"])) / 2).tolist()})
        print(b.who["name"], len(V["p"]), "vertices", len(I), "triangles, %.2f m" % V["p"][:, 1].max(), "hand cut", np.bincount(V["x"][:, 1], minlength=10).tolist())
    blob.close()
    json.dump(J, open(out + "/people.json", "w"))

if __name__ == "__main__":
    main(*sys.argv[1:5])
