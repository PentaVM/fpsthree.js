"""One of the game's own soldiers among the dead: godot/assets/soldier.glb on the crowd's bones, with his helmet as a
piece of its own that a round takes off, and what the port did to his uniform."""
import io, json, struct
import numpy as np
from PIL import Image
import body as B
import paint as K
from moves import mat

IX = B.IX
KEY = {"CC_Base_Hip": "hip", "CC_Base_Pelvis": "hip", "CC_Base_Waist": "sp1", "CC_Base_Spine01": "sp2", "CC_Base_Spine02": "chest", "CC_Base_NeckTwist01": "neck", "CC_Base_NeckTwist02": "neck", "CC_Base_Head": "head",
    "CC_Base_JawRoot": "jaw", "CC_Base_UpperJaw": "head"}
for s in "LR":
    q = "CC_Base_%s_" % s
    KEY.update({q + "Clavicle": "clav" + s, q + "Upperarm": "arm" + s, q + "Forearm": "fore" + s, q + "Hand": "hand" + s, q + "Thigh": "thigh" + s, q + "Calf": "calf" + s, q + "Foot": "foot" + s, q + "ToeBase": "toe" + s, q + "ToeBaseShareBone": "toe" + s,
        q + "Thumb2": "thumb" + s, q + "ElbowShareBone": "fore" + s, q + "KneeShareBone": "calf" + s, q + "RibsTwist": "chest", q + "Breast": "chest"})
    for f in ("Mid", "Index", "Ring", "Pinky"):
        KEY.update({q + f + "1": "fing" + s, q + f + "2": "tip" + s})
AT = {"hip": "CC_Base_Hip", "sp1": "CC_Base_Waist", "sp2": "CC_Base_Spine01", "chest": "CC_Base_Spine02", "neck": "CC_Base_NeckTwist01", "head": "CC_Base_Head", "jaw": "CC_Base_JawRoot"}
for s in "LR":
    q = "CC_Base_%s_" % s
    AT.update({"clav" + s: q + "Clavicle", "arm" + s: q + "Upperarm", "fore" + s: q + "Forearm", "hand" + s: q + "Hand", "fing" + s: q + "Mid1", "tip" + s: q + "Mid2", "thumb" + s: q + "Thumb2", "thigh" + s: q + "Thigh", "calf" + s: q + "Calf", "foot" + s: q + "Foot", "toe" + s: q + "ToeBase"})
# material: (layer, its corner of it and how much of it, what it is)
SHEET = {"Mark_Kitel_1": ("tunic", 0, 0, 1, 2), "Mark_Pants_1": ("trousers", 0, 0, 1, 2), "Mark_Helmet1": ("gear", 0, 0, .5, 2), "Mark_Plate_1": ("gear", .5, 0, .5, 2), "Mark_Pouches_1": ("gear", 0, .5, .5, 2), "Mark_Gloves_1": ("gear", .5, .5, .5, 2),
    "Mark_HeadMasked": ("face", 0, 0, .5, 2), "Mark_Boots_2": ("face", .5, 0, .5, 2), "Mark_Eye": ("face", 0, .5, .5, 4)}
LAYERS = ["tunic", "trousers", "gear", "face"]

def read(path):
    f = open(path, "rb").read(); n = struct.unpack("<I", f[12:16])[0]
    return json.loads(f[20:20 + n]), f[28 + n:]

def acc(j, b, i):
    a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]
    t = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}[a["componentType"]]; k = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    o = v.get("byteOffset", 0) + a.get("byteOffset", 0); st = v.get("byteStride", 0); sz = np.dtype(t).itemsize * k
    if st and st != sz:
        r = np.frombuffer(b, np.uint8, st * (a["count"] - 1) + sz, o); r = np.stack([r[q * st:q * st + sz] for q in range(a["count"])]).tobytes(); x = np.frombuffer(r, t)
    else:
        x = np.frombuffer(b, t, a["count"] * k, o)
    x = x.reshape(-1, k) if k > 1 else x
    return x.astype(float) / {"u1": 255, "<u2": 65535}[t] if a.get("normalized") else x

class Recruit: pass

def make(path, tall=1.80):
    j, b = read(path)
    N = j["nodes"]
    up = {c: i for i, n in enumerate(N) for c in n.get("children", [])}
    def local(n):
        if "matrix" in n: return np.array(n["matrix"], float).reshape(4, 4).T
        m = np.eye(4); m[:3, :3] = Rq(n.get("rotation", [0, 0, 0, 1])) * np.array(n.get("scale", [1, 1, 1])); m[:3, 3] = n.get("translation", [0, 0, 0]); return m
    def world(i):
        m = local(N[i])
        while i in up:
            i = up[i]; m = local(N[i]) @ m
        return m
    clean = lambda s: s.rsplit("_", 1)[0]
    sk = j["skins"][0]; J = sk["joints"]; ibm = acc(j, b, sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    G = np.array([world(i) for i in J]); M = G @ ibm
    of = []
    for i in J:
        k = i
        while k is not None and clean(N[k]["name"]) not in KEY: k = up.get(k)
        of.append(IX[KEY[clean(N[k]["name"])]] if k is not None else 0)
    at = {clean(N[i]["name"]): G[q][:3, 3] for q, i in enumerate(J)}
    raw = []
    for n in N:
        if "mesh" not in n or n["name"].startswith("LOD"): continue
        for p in j["meshes"][n["mesh"]]["primitives"]:
            m = j["materials"][p["material"]]["name"]
            if m not in SHEET: continue # (his glasses: gone)
            a = p["attributes"]; v = acc(j, b, a["POSITION"]).astype(float); nn = acc(j, b, a["NORMAL"]).astype(float)
            jn = acc(j, b, a["JOINTS_0"]).astype(int); w = acc(j, b, a["WEIGHTS_0"]).astype(float); w = w / np.maximum(w.sum(1, keepdims=True), 1e-9)
            X = np.einsum("vk,vkij->vij", w, M[jn])
            pos = np.einsum("vij,vj->vi", X[:, :3, :3], v) + X[:, :3, 3]; nn = np.einsum("vij,vj->vi", X[:, :3, :3], nn); nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
            W = np.zeros((len(v), len(B.NAMES)))
            for k in range(4): np.add.at(W, (np.arange(len(v)), np.array(of)[jn[:, k]]), w[:, k])
            raw.append((m, pos, nn, acc(j, b, p["indices"]).astype(int).reshape(-1, 3), acc(j, b, a["TEXCOORD_0"]).astype(float), W))
    P = np.concatenate([r[1] for r in raw]); lo = P[:, 1].min(); s = tall / (P[:, 1].max() - lo)
    mid = (at[AT["thighL"]] + at[AT["thighR"]]) / 2
    c = lambda x: (x - [mid[0], lo, mid[2]]) * s
    o = Recruit()
    o.h = np.array([c(at[AT[n]]) for n in B.NAMES]); o.end = {}
    for q in "LR":
        o.end["tip" + q] = c(at["CC_Base_%s_Mid3" % q]); o.end["thumb" + q] = c(at["CC_Base_%s_Thumb3" % q])
    o.end["head"] = o.h[IX["head"]] + [0, .2, 0]
    o.T = B.frames(o.h, o.end)
    o.parts = [(m, c(p), t, uv, t, W, n) for m, p, n, t, uv, W in raw]
    o.who = {"name": "soldier"}; o.sheet = SHEET
    o.eyes = np.concatenate([p for m, p, *_ in o.parts if m == "Mark_Eye"]).mean(0)
    tex = lambda t, size: np.asarray(Image.open(io.BytesIO(view(j, b, j["images"][j["textures"][t].get("source", j["textures"][t].get("extensions", {}).get("EXT_texture_webp", {}).get("source"))]["bufferView"]))).convert("RGB").resize((size, size), Image.LANCZOS), np.float32) / 255
    o.tex = {}
    for m in j["materials"]:
        if m["name"] in SHEET:
            q = m["pbrMetallicRoughness"]; size = 2048 if SHEET[m["name"]][3] == 1 else 1024
            o.tex[m["name"]] = (tex(q["baseColorTexture"]["index"], size), tex(m["normalTexture"]["index"], size) * 2 - 1 if "normalTexture" in m and m["normalTexture"].get("texCoord", 0) == 0 else None, tex(q["metallicRoughnessTexture"]["index"], size) if "metallicRoughnessTexture" in q else None, q.get("roughnessFactor", 1.0))
    print("soldier: left at x = %.2f" % o.h[IX["handL"]][0], "tall %.2f" % c(P)[:, 1].max(), "leg", np.linalg.norm(o.h[IX["calfL"]] - o.h[IX["thighL"]]))
    return o

def Rq(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])

def view(j, b, i):
    v = j["bufferViews"][i]; o = v.get("byteOffset", 0); return b[o:o + v["byteLength"]]

def paint(o, size):
    """Its layers: [(name, albedo with roughness, normal with occlusion)], pictures of floats."""
    out = {n: (np.zeros((size, size, 4), np.float32) + [.1, .1, .1, .8], np.zeros((size, size, 3), np.float32) + [.5, .5, 1]) for n in LAYERS}
    for q, (m, (n, x, y, k, stuff)) in enumerate(SHEET.items()):
        c, nm, mr, rf = o.tex[m]
        S = c.shape[0]
        ps = [r for r in o.parts if r[0] == m]
        uv = np.concatenate([r[3][r[2]] % 1.0 if r[3].min() < -.01 or r[3].max() > 1.01 else r[3][r[2]] for r in ps]); ps3 = np.concatenate([r[1][r[2]] for r in ps])
        p, hit, tx = K.places(uv, ps3, S)
        chest = o.h[IX["neck"]] + [0, -.08, .14]
        rough = np.clip((mr[..., 1] if mr is not None else 1.0) * rf * np.ones((S, S), np.float32), .05, 1)
        ao = np.ones((S, S), np.float32)
        h = np.zeros((S, S), np.float32)
        if m == "Mark_Eye":
            l = c.mean(-1, keepdims=True); c = np.where(l > .25, l * [.85, .82, .70], .55 * l + [.44, .47, .43]); rough = np.full((S, S), .1, np.float32)
        elif m in ("Mark_Kitel_1", "Mark_Pants_1"):
            c, h = K.cloth(c, p, hit, tx, chest, 211 + q, blood=1.0, tears=1.0)
        elif m == "Mark_Gloves_1":
            c, h = K.cloth(c, p, hit, tx, chest, 211 + q, blood=.4, tears=0)
            way = lambda s: (o.h[IX["fing" + s]] - o.h[IX["hand" + s]]) / np.linalg.norm(o.h[IX["fing" + s]] - o.h[IX["hand" + s]])
            c, h = K.hands(c, h, p, [(o.h[IX["hand" + s]], way(s)) for s in "LR"], .9, 71)
        elif m == "Mark_HeadMasked":
            c, h = K.cloth(c, p, hit, tx, chest, 211 + q, blood=.9, tears=.0)
            mouth = o.eyes + [0, -.075, .02]
            d = np.linalg.norm((p - mouth) * [.9, 1.0, .8], axis=-1); g = K.fbm(p, 60, 77, 3)
            c, h = K.bleed(c, h, p, K.ss(.062, .030, d + (g - .5) * .05) * (p[..., 2] > o.eyes[2] - .09), 78) # (he has fed through it)
        else:
            c, h = K.cloth(c, p, hit, tx, chest, 211 + q, blood=.85, tears=0, dirt=.8 if m != "Mark_Boots_2" else 1.3)
        c = np.clip(c, 0, 1).astype(np.float32)
        wet = K.ss(3.7, 5.2, c[..., 0] / np.maximum(np.maximum(c[..., 1], c[..., 2]), .004)); rough = rough + (.40 - rough) * wet
        r = K.relief(h, tx)
        nn = r if nm is None else np.dstack([nm[..., 0] + r[..., 0], nm[..., 1] + r[..., 1], np.maximum(nm[..., 2] * r[..., 2], .2)])
        nn = nn / np.linalg.norm(nn, axis=-1, keepdims=True)
        w = int(k * size); i, l = int(y * size), int(x * size)
        assert w == S
        out[n][0][i:i + w, l:l + w] = np.dstack([c, rough]); out[n][1][i:i + w, l:l + w] = np.dstack([nn[..., :2] * .5 + .5, ao])
    return [(n, *out[n]) for n in LAYERS]
