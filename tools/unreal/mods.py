"""Accessories out of an Unreal package, each a file of its own (godot/assets/guns/mods/<id>.glb), so that
only what is worn is loaded:   python tools/unreal/mods.py <folder tools/unreal/uex exported to> [id ...]

All come to rest the same way, so that any gun can wear them (scripts/mounts.gd):
  sights       on their rail's surface, their middle at 0, the barrel toward -z; data: the line's height, the eye's glass
  side units   on theirs too, their box in the middle; the torch hangs to one side
  grips        hanging from the handguard's underside, muzzle devices from their thread, on the bore
  stocks, magazines, wells and pistol grips   where the AK-105 has them, in its own space
Writes godot/data/mods.json.
"""
import json, os, re, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import guns
from guns import Out, find, islands, want, run_pictures
from glb import Glb

ROOT = os.path.join(guns.ROOT, "mods")
BORE, TRIG = 0.0133, 0.0021
RAIL = -0.0064  # the AK's underside, where its grips hang from
THREAD = np.array([0, 0.0168, 0.427])
MAGAZINE = np.array([0, -0.03568, 0.08238])

# id: (mesh, name, what else)
SIGHTS = {
    "kobra": ("Kobra", "Kobra EKP-8 (retículo en T)", dict(ret=6, deg=0.9)),
    "exps3": ("OPMOD_EXPS3-0", "EOTech EXPS3 holográfica", dict(ret=0, deg=1.15)),
    "uh1": ("Vortex_UH1", "Vortex UH-1 holográfica", dict(ret=5, deg=1.15)),
    "exps3_3x": ("OPMOD_NOVEL3XMAG", "EXPS3 + aumento Novel 3×", dict(ret=0, deg=1.15, mag=3.0)),
    "m5s_g33": ("CompM5s_G33_Arisaka", "Aimpoint CompM5s + aumento G33 3×", dict(ret=1, deg=0.27, mag=3.0, round=0.0123)),
    "m5s_g43": ("CompM5s_G43_UNITY", "CompM5s + aumento G43 3× (montura alta)", dict(ret=1, deg=0.27, mag=3.0, round=0.0123)),
    "acro_3x": ("ACRO_3XMAG_UNITY", "Aimpoint ACRO P-2 + aumento 3×", dict(ret=1, deg=0.27, mag=3.0)),
    "mro_g43": ("MRO_G43_UNITY", "Trijicon MRO + aumento G43 3×", dict(ret=1, deg=0.27, mag=3.0, round=0.015)),
    "drs_g43": ("DRS-TH_G43", "Holosun DRS térmica + aumento G43 3×", dict(ret=2, deg=1.0, mag=3.0)),
    "hs510_3x": ("HS510C_HM3X", "Holosun HS510C + aumento HM3X 3×", dict(ret=2, deg=1.0, mag=3.0)),
    "specter": ("SpecterDR_KingDot", "ELCAN SpecterDR 4× con punto encima", dict(ret=0, deg=0.27, mag=4.0, scope=True)),
}
# (rail: where its box bears on the rail, in millimetres of its own space, and the box's middle; torch, laser: where they shine)
SIDE = {
    "dbal": ("DBAL_Modlite_FL", "DBAL-A3 láser + linterna Modlite", dict(kind="both"), dict(rail=(-33, 14, -31), torch=(0.8, 2, -94), laser=(-41, 32, -75))),
    "ngal": ("NGAL_M600V_FL", "NGAL láser + linterna M600V", dict(kind="both"), dict(rail=(39.7, 14, 13.6), torch=(1.9, 1, -76), laser=(28, 29, -32))),
    "perst": ("Perst4_Modlite_FL", "Perst-4 láser + linterna Modlite", dict(kind="both"), dict(rail=(39.7, 3.4, -16.7), torch=(1, 2, -98), laser=(52, 20, -67))),
    "modlite": ("Modlite_Light", "Linterna Modlite PLHv2", dict(kind="light"), dict(rail=(-33, 14, -15), torch=(0.8, 2, -94))),
    # (its pressure pad and the wire to it are cut to the AK-105's handguard)
    "klesch": ("Zenitco_Klesch_2D", "Linterna Zenitco Klesch-2D", dict(kind="light", flank=True), dict(rail=(0.7, 25, -43), torch=(0.7, 2.2, -82), over=True, drop=("KV1P", "Wire_Guide", "Ladder_Railcover"))),
}
GRIPS = {
    "rk6": ("Zenit_RK-6", "Empuñadura Zenitco RK-6", dict(hold=True)),
    "ldag": ("LDAG", "Empuñadura corta LDAG", dict(hold=True)),
    "bcm": ("BCM_MOD3_Handstop", "Empuñadura BCM Mod 3 y tope", dict(hold=True)),
    "ed": ("ED_Handstop", "Tope de mano ED", {}),
    "tnc": ("TNC_GStop", "Tope de mano TNC", {}),
    "karve": ("RSKarve", "Tope de mano RS Karve", {}),
}
MUZZLES = {
    "rc2": ("SOCOM556_RC2", "Silenciador SureFire SOCOM RC2", dict(quiet=True, recoil=0.88)),
    "sandman": ("Sandman_S", "Silenciador Dead Air Sandman-S", dict(quiet=True, recoil=0.84)),
    "pyro": ("Pyro_EMB", "Freno de boca Pyro EMB", dict(recoil=0.8)),
    "brake4": ("4pc_MuzzleBrake", "Freno de boca de 4 piezas", dict(recoil=0.82)),
    "ak103": ("Muzzle_Brake_AK103", "Freno de boca del AK-103", dict(recoil=0.86)),
    "laf14": ("JAMC_LAF14", "Compensador JMac LAF-14", dict(recoil=0.84)),
}
STOCKS = {
    "ctr": ("Magpul_CTR", "Magpul CTR con apoyo de mejilla", dict(recoil=0.95)),
    "acr": ("SAG_ACR_Stock", "Culata ACR", dict(recoil=0.95)),
    "sba3": ("SBA3_Pistolgrip_Stock", "Brazo SBA3", dict(recoil=1.04, hip=0.94)),
    "skeleton": ("Skeleton_Stock", "Culata esqueleto", dict(recoil=1.0, hip=0.96)),
    "dfa": ("Strike_DFA", "Culata Strike DFA", dict(recoil=0.94)),
    "wts": ("WTS_Folding_Stock", "Culata plegable WTS", dict(recoil=0.98)),
}
PISTOL = {
    "magpul": ("Magpul_AKGrip", "Pistolete Magpul MOE", {}),
    "strike": ("Strike_Enhanced_Pistolgrip", "Pistolete Strike", {}),
    "uspalm": ("US_Palm", "Pistolete US Palm", {}),
}
WELLS = {
    "ba": ("BAType-1_Magwell", "Brocal BA Type-1", {}),
    "lctc": ("LCTC_Magwell", "Brocal LCTC", {}),
    "zl4": ("ZL4_Magwell", "Brocal ZL4", {}),
}
MAGS = {
    "ak12": ("AK12_Mag", "AK-12 · 30", dict(n=30)),
    "steel": ("AK74_Steel_Magazine_Warp", "Acero AK-74 · 30", dict(n=30)),
    "genm3": ("GENM3_545AK", "PMAG GEN M3 · 30", dict(n=30)),
    "green": ("Green_PlumMag", "Baquelita verde · 30", dict(n=30)),
    "puf": ("Pufgun_Gen2_Magazine", "Pufgun Gen 2 · 30", dict(n=30)),
    "wf": ("WarFighter_Mag", "WarFighter · 30", dict(n=30)),
    "l18": ("6L18_Magazine", "6L18 del RPK-74 · 45", dict(n=45)),
    "plum": ("Mag_Plum45", "Ciruela del RPK-74 · 45", dict(n=45)),
    "drum": ("RPK_Drum95", "Tambor · 95", dict(n=95)),
}
FLIP = np.array([-1.0, 1.0, -1.0])  # the AK's space to the game's


def own_middle():
    """Where the AK's own magazine has its middle, in the game's space (its node in ak105.glb)."""
    b = open(os.path.join(guns.ROOT, "ak105.glb"), "rb").read()
    j = json.loads(b[20 : 20 + int.from_bytes(b[12:16], "little")])
    return np.array(next(n for n in j["nodes"] if n.get("name") == "mag")["translation"])


def exports(src):
    """What each asset names (uex exports): the textures of a material."""
    imp, cur = {}, None
    for l in open(os.path.join(src, "ak105", "exports.txt")):
        if l.startswith("## "):
            cur = imp.setdefault(l.split()[1].split("/")[-1][:-7], [])
        elif l.startswith(" imp") and cur is not None:
            m = re.match(r" imp \d+ (\S+) : (\S+)", l)
            if m and "Texture" in m[2]:
                cur.append(m[1])
    return imp


class Mesh:
    def __init__(self, path):
        G = self.G = Glb(path)
        self.bones = {n: G.W[i][:3, 3] for n, i in G.names.items()}
        self.prims = []  # material, bones of the triangles, v, n, uv, f
        for i, q, sk in G.prims:
            a = q["attributes"]
            v, n, uv, f = G.acc(a["POSITION"]).astype(float), G.acc(a["NORMAL"]).astype(float), G.acc(a["TEXCOORD_0"]), G.acc(q["indices"]).reshape(-1, 3).astype(int)
            b = np.full(len(f), "", object)
            if sk is not None:
                j, w = G.acc(a["JOINTS_0"]), G.acc(a["WEIGHTS_0"])
                names = np.array([G.g["nodes"][k].get("name") for k in G.g["skins"][sk]["joints"]], object)
                b = names[j[np.arange(len(j)), w.argmax(1)]][f[:, 0]]
            self.prims.append((G.g["materials"][q["material"]]["name"], b, v, n, uv, f))


def seat(prims, zs, half=0.006, below=0.03):
    """The surface a rail bears on: the lowest there is over its middle, along the thing."""
    t = np.concatenate([v[f] for _, _, v, _, _, f in prims])
    low = []
    for z in zs:
        for x in (-half, 0, half):
            a, b, c = t[:, 0], t[:, 1], t[:, 2]
            p = lambda q: np.stack([q[:, 0] - x, q[:, 2] - z], 1)
            A, B, C = p(a), p(b), p(c)
            d = lambda u, w: u[:, 0] * w[:, 1] - u[:, 1] * w[:, 0]
            w = np.stack([d(B, C), d(C, A), d(A, B)], 1)
            s = w.sum(1)
            ok = (np.abs(s) > 1e-12) & ((w >= 0).all(1) | (w <= 0).all(1))
            if ok.any():
                y = ((w[ok] / s[ok, None]) * t[ok][:, :, 1]).sum(1).min()
                if y < below:
                    low.append(y)
    return low


def main(src, only):
    ak = os.path.join(src, "ak105", "a")
    imp = exports(src)
    files = {}
    for d, _, fs in os.walk(ak):
        for f in fs:
            if f.endswith(".png"):
                files[f[:-4]] = os.path.join(d, f)

    def maps(m):
        o = {}
        for t in imp.get(m, []):
            l = t.lower()
            k = "b" if l.endswith(("_basecolor", "_b", "_color")) else "n" if "normal" in l or l.endswith("_n") else "orm" if l.endswith(("_orm", "_occlusionroughnessmetallic")) else None  # (the one emission map there is, the Kobra's, is black)
            if k and k not in o and t in files:
                own = {"AK105": "sag_ak105"}.get(m)
                o[k] = want(files[t], own + "_%s.webp" % k if own else "mod_%s_%s.webp" % (re.sub(r"[^a-z0-9]+", "_", t.lower().rsplit("_", 1)[0]), k), k, fine=bool(own))
        return o

    data = json.load(open(DATA)) if only and os.path.exists(DATA) else {}

    def save(id, groups, pivots={}):
        """groups: node -> [(material, v, n, uv, f)] in the game's space"""
        O = Out(id)
        tri = 0
        for g, ps in groups.items():
            c = np.array(pivots.get(g, [0, 0, 0]), float)
            node = O.node(g, c)
            out = {}
            for m, v, n, uv, f in ps:
                if m in ("RGlass", "Red_Glass"):
                    mt = O.mat("Glass_" + m, {}, pbr={"baseColorFactor": [0.55, 0.62, 0.66, 0.1] if m == "RGlass" else [0.45, 0.08, 0.05, 0.2], "metallicFactor": 0, "roughnessFactor": 0.05}, alphaMode="BLEND", doubleSided=True)
                else:
                    mt = O.mat(m, maps(m))
                out.setdefault(mt, []).append((v - c, n, uv, f))
                tri += len(f)
            O.mesh(node, [O.prim(np.concatenate([q[0] for q in qs]), np.concatenate([q[1] for q in qs]), np.concatenate([q[2] for q in qs]), np.concatenate([q[3] + o for q, o in zip(qs, np.cumsum([0] + [len(q[0]) for q in qs]))]), mt) for mt, qs in out.items()])
        for im in O.g["images"]:
            im["uri"] = "../" + im["uri"]
        O.save(os.path.join(ROOT, id + ".glb"))
        return tri

    def put(slot, id, name, more, tri):
        data.setdefault(slot, {})[id] = {"name": name, **more}
        print("%-7s %-9s %6d  %s" % (slot, id, tri, {k: v for k, v in more.items()}))

    r4 = lambda v: np.round(v, 4).tolist() if np.ndim(v) else round(float(v), 4)
    os.makedirs(ROOT, exist_ok=True)
    on = lambda id: not only or id in only
    # ---------------------------------------------------------- sights
    for id, (mesh, name, w) in SIGHTS.items():
        if not on(id):
            continue
        M = Mesh(find(ak, mesh + ".glb"))
        panes = [p for p in M.prims if p[0].startswith(("Optic_Picture", "MI_Optic_Picture", "MI_PIP"))]
        first = next(p for p in panes if not p[0].startswith("MI_PIP") and "MAG" not in p[0])
        eye = np.sign(first[3][np.unique(first[5])].mean(0)[0])
        turn = (lambda p: np.c_[-p[:, 2], p[:, 1], p[:, 0]]) if eye > 0 else (lambda p: np.c_[p[:, 2], p[:, 1], -p[:, 0]])
        T = [(m, b, turn(v), turn(n), uv, f) for m, b, v, n, uv, f in M.prims]

        def pane(test):
            c = [(v[f[b_]] if False else v[f[test(m, b)]].reshape(-1, 3)) for m, b, v, n, uv, f in T if m.startswith(("Optic_Picture", "MI_Optic_Picture", "MI_PIP")) and test(m, b).any()]
            c = np.concatenate(c)
            return c.min(0), c.max(0)

        rot = lambda m, b: b == "MagnifierRot"
        fixed = lambda m, b: (b != "MagnifierRot") & (b != "ReticlePlane") & (not m.startswith("MI_PIP")) & (m != "MI_Optic_Picture_SpecterDR")
        lo, hi = pane(fixed)
        mid = (lo + hi) / 2
        solid = [p for p in T if not p[0].startswith(("Optic_Picture", "MI_Optic_Picture", "MI_PIP"))]
        v = np.concatenate([p[2][np.unique(p[5])] for p in solid])
        low = seat([(m, b, np.c_[q[:, 0] - mid[0], q[:, 1:]], n, uv, f) for m, b, q, n, uv, f in solid], np.linspace(v[:, 2].min() + 0.01, v[:, 2].max() - 0.01, 24), below=0.012)
        base = float(np.percentile(low, 20)) if low else 0.0
        base = w.get("base", base)
        off = np.array([mid[0], base, 0])
        zc = (v[:, 2].min() + v[:, 2].max()) / 2
        off[2] = zc
        G = {}
        for m, b, q, n, uv, f in solid:
            for g, k in (("sight", ~rot(m, b)), ("magnifier", rot(m, b))):
                if k.any():
                    G.setdefault(g, []).append((m, q - off, n, uv, f[k]))
        more = {"line": r4(mid[1] - base), "at": r4(mid - off), "half": r4((hi - lo)[:2] / 2), "long": r4(v[:, 2].max() - v[:, 2].min()), "ret": w["ret"], "deg": w["deg"]}
        if "round" in w:  # (a tube: its glass's radius)
            more.update(half=[w["round"]] * 2, tube=True)
        if w.get("scope"):  # one eyepiece of its own; the dot rides on top
            lo2, hi2 = pane(lambda m, b: np.full(len(b), m.startswith("MI_PIP")))
            more.update(mag=w["mag"], ocular=r4((lo2 + hi2) / 2 - off), r=r4((hi2 - lo2)[1] / 2), line=r4(((lo2 + hi2) / 2)[1] - base), top=True)
        elif "mag" in w:
            lo2, hi2 = pane(lambda m, b: rot(m, b) if m.startswith("MI_PIP") else np.zeros(len(b), bool))
            h = turn(M.bones["MagnifierRot"][None])[0] - off
            more.update(mag=w["mag"], ocular=r4((lo2 + hi2) / 2 - off), r=r4((hi2 - lo2)[1] / 2), hinge=r4(h))
        tri = save(id, G, {"magnifier": more.get("hinge", [0, 0, 0])})
        put("sight", id, name, more, tri)
        print("        eye %+d seat %.1f of %s  middle %s" % (eye, base * 1000, np.round(np.percentile(low, [0, 20, 50]) * 1000, 1) if low else None, np.round(mid * 1000, 1)))
    # ---------------------------------------------------------- lasers and lights
    for id, (mesh, name, w, q) in SIDE.items():
        if not on(id):
            continue
        M = Mesh(find(ak, mesh + ".glb"))
        gl = next(p for p in M.prims if p[0] == "RGlass")
        x = gl[2][np.unique(gl[5])][:, 0]
        ahead = np.sign(x[np.abs(x).argmax()])
        o = np.array(q["rail"]) / 1000
        k = -1.0 if q.get("over") else 1.0  # (made to hang under a handguard)
        spin = lambda p: np.c_[p[:, 2], p[:, 1], -p[:, 0]] * [ahead * k, k, ahead]
        T = [(m, (spin(v) - o * [k, k, 1]), spin(n), uv, f) for m, b, v, n, uv, f in M.prims if m not in q.get("drop", ())]
        at = lambda p: r4((np.array(p) / 1000 - o) * [k, k, 1])
        v = np.concatenate([p[1][np.unique(p[4])] for p in T])
        mid = np.concatenate([p[1][np.unique(p[4])] for p in T if p[0] in ("Steiner_DBAL_A3", "NGAL", "Perst4", "Hot_Buttom", "Klesch_2D")])
        more = {**w, "lamp": at(q["torch"]), "top": r4(mid[np.abs(mid[:, 0]) < 0.012][:, 1].max()), "lo": r4(v.min(0)), "hi": r4(v.max(0))}
        if "laser" in q:
            more["laser"] = at(q["laser"])
        put("side", id, name, more, save(id, {"unit": T}))
    # ---------------------------------------------------------- the rest: moved, not turned
    for slot, group in (("grip", GRIPS), ("muzzle", MUZZLES), ("stock", STOCKS), ("pistol", PISTOL), ("well", WELLS), ("mag", MAGS)):
        for id, (mesh, name, w) in group.items():
            if not on(id):
                continue
            M = Mesh(find(ak, mesh + ".glb"))
            allv = np.concatenate([p[2][np.unique(p[5])] for p in M.prims])
            lo, hi = allv.min(0), allv.max(0)
            o = {"grip": np.array([0, RAIL, (lo[2] + hi[2]) / 2]), "muzzle": THREAD}.get(slot, np.array([0, BORE, TRIG]))
            if slot == "mag":  # (about the middle of its own, by which the game holds it: it only takes its mesh from this)
                o = o - MAGAZINE + own_middle() * FLIP
            G = {}
            for m, b, v, n, uv, f in M.prims:  # ("tube": what an AR has of its own)
                G.setdefault("tube" if m == "SAG_Buffertube" else slot, []).append((m, (v - o) * FLIP, n * FLIP, uv, f))
            tri = save(id, G)
            more = dict(w)
            if slot in ("grip", "muzzle"):
                more["long"] = r4(hi[2] - (THREAD[2] if slot == "muzzle" else lo[2]))
                more["deep"] = r4(RAIL - lo[1]) if slot == "grip" else r4((hi[1] - lo[1]) / 2)
            if slot == "grip" and w.get("hold"):  # (the middle of what the hand closes on)
                q = ((allv - o) * FLIP)
                q = q[q[:, 1] < -0.02]
                more["hold"] = r4((q[:, 2].min() + q[:, 2].max()) / 2)
            if slot == "stock" and "tube" in G:
                more["ar"] = True
            put(slot, id, name, more, tri)
    json.dump(data, open(DATA, "w"), separators=(",", ":"), ensure_ascii=False)
    run_pictures()


DATA = os.path.join(guns.ROOT, "..", "..", "data", "mods.json")
if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2:])
