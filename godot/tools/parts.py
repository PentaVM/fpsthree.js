"""The guns' accessories, modelled and baked with Blender's own module (pip install bpy numpy):

    python tools/parts.py            # writes assets/guns/parts.glb

Millimetres here: x to the gun's right, y ahead, z up. A sight's origin is the top of the rail it
stands on; the suppressor's, its rear end on the barrel's line; the grip's, the underside of the
handguard; the light's and the laser's, the face that clamps to the handguard's right side.
Every piece shares one 2048 px atlas: colour, occlusion-roughness-metal and the edges' round.
"""
import bpy, bmesh, math, os, sys
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "guns", "parts.glb")
SIZE = int(os.environ.get("SIZE", "2048"))
SAMPLES = int(os.environ.get("SAMPLES", "24"))
LINE = 37.0  # the sights' line over the rail

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
MATS = {}
for n in ["metal", "polymer", "steel", "Glass", "lamp"]:
    MATS[n] = bpy.data.materials.new(n)
ORDER = list(MATS)
parts = {}


def _done(bm, mat, bevel, seg=2):
    me = bpy.data.meshes.new("m")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for m in ORDER:
        me.materials.append(MATS[m])
    for p in me.polygons:
        p.material_index = ORDER.index(mat)
    o = bpy.data.objects.new("o", me)
    scene.collection.objects.link(o)
    o["bevel"] = bevel
    o["seg"] = seg
    return o


def prism(pts, axis, a, b, mat="metal", bevel=0.5):
    """A flat outline drawn along an axis: Y takes (x, z), X takes (y, z), Z takes (x, y)."""
    bm = bmesh.new()
    put = {"Y": lambda p, t: (p[0], t, p[1]), "X": lambda p, t: (t, p[0], p[1]), "Z": lambda p, t: (p[0], p[1], t)}[axis]
    r0 = [bm.verts.new(put(p, a)) for p in pts]
    r1 = [bm.verts.new(put(p, b)) for p in pts]
    n = len(pts)
    bm.faces.new(r0)
    bm.faces.new(r1)
    for i in range(n):
        bm.faces.new((r0[i], r0[(i + 1) % n], r1[(i + 1) % n], r1[i]))
    return _done(bm, mat, bevel)


def box(x0, x1, y0, y1, z0, z1, mat="metal", bevel=0.5):
    return prism([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], "Y", y0, y1, mat, bevel)


def rrect(cx, cz, w, h, r, n=6):
    o = []
    for qx, qz, a0 in [(1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)]:
        for i in range(n + 1):
            a = math.radians(a0 + 90 * i / n)
            o.append((cx + qx * (w / 2 - r) + r * math.cos(a), cz + qz * (h / 2 - r) + r * math.sin(a)))
    return o


def lathe(prof, axis="Y", at=(0, 0, 0), n=56, mat="metal", bevel=0.35, closed=False):
    """A profile of (along, radius) turned round an axis; closed: a ring (its inside too)."""
    bm = bmesh.new()
    rings = []
    for t, r in prof:
        ring = []
        for i in range(n if r > 1e-6 else 1):
            a = 2 * math.pi * i / n
            c, s = r * math.cos(a), r * math.sin(a)
            v = {"Y": (c, t, s), "X": (t, c, s), "Z": (c, s, t)}[axis]
            ring.append(bm.verts.new((v[0] + at[0], v[1] + at[1], v[2] + at[2])))
        rings.append(ring)
    m = len(rings)
    for j in range(m if closed else m - 1):
        a, b = rings[j], rings[(j + 1) % m]
        for i in range(n):
            k = (i + 1) % n
            if len(a) == 1 and len(b) == 1:
                continue
            if len(a) == 1:
                bm.faces.new((a[0], b[i], b[k]))
            elif len(b) == 1:
                bm.faces.new((a[i], a[k], b[0]))
            else:
                bm.faces.new((a[i], a[k], b[k], b[i]))
    if not closed:
        for ring in (rings[0], rings[-1]):
            if len(ring) > 1:
                bm.faces.new(ring)
    return _done(bm, mat, bevel)


def only(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def cut(o, *tools, op="DIFFERENCE"):
    for t in tools:
        m = o.modifiers.new("b", "BOOLEAN")
        m.operation = op
        m.solver = "EXACT"
        m.object = t
        only(o)
        bpy.ops.object.modifier_apply(modifier="b")
        bpy.data.objects.remove(t)
    return o


def spin(make, n, axis="Y", at=(0, 0, 0)):
    """n of the same thing round an axis."""
    out = []
    for i in range(n):
        o = make()
        o.matrix_world = Matrix.Translation(at) @ Matrix.Rotation(2 * math.pi * i / n, 4, axis) @ Matrix.Translation([-c for c in at])
        only(o)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        out.append(o)
    return out


def part(name, objs):
    for o in objs:
        only(o)
        if o["bevel"] > 0:
            m = o.modifiers.new("v", "BEVEL")
            m.width = o["bevel"]
            m.segments = o["seg"]
            m.limit_method = "ANGLE"
            m.angle_limit = math.radians(32)
            m.harden_normals = False
            bpy.ops.object.modifier_apply(modifier="v")
        for p in o.data.polygons:
            p.use_smooth = True
        o.data.set_sharp_from_angle(angle=math.radians(40))
        m = o.modifiers.new("n", "WEIGHTED_NORMAL")
        m.keep_sharp = True
        bpy.ops.object.modifier_apply(modifier="n")
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    parts[name] = o


# ---------------------------------------------------------------- rails and clamps
def rail(length, deep):
    h = length / 2
    top = [(-7.85, 0), (7.85, 0), (10.6, -2.75), (10.6, -4.0), (7.8, -6.8), (7.8, -deep), (-7.8, -deep), (-7.8, -6.8), (-10.6, -4.0), (-10.6, -2.75)]
    o = prism(top, "Y", -h, h, bevel=0.35)
    n = int((length - 6) // 10)
    y = -n * 10 / 2 + 5
    return cut(o, *[box(-20, 20, y + i * 10 - 2.6, y + i * 10 + 2.6, -3.0, 5) for i in range(n)])


def clamp(length, height, y=0.0, wide=26.0):
    """What grips a rail: jaws under its edges, a cross bolt with a big nut."""
    h, w = length / 2, wide / 2
    body = prism([(-w, height), (w, height), (w, -5.2), (w - 2.4, -6.4), (8.2, -4.4), (11.0, -2.2), (8.4, 0.35), (-8.4, 0.35), (-11.0, -2.2), (-8.2, -4.4), (-w + 2.4, -6.4), (-w, -5.2)], "Y", y - h, y + h, bevel=0.6)
    nut = lathe([(w - 1, 4.6), (w + 3.6, 4.6), (w + 4.4, 3.8)], "X", (0, y, -1.0), 6, "steel", 0.4)
    slot = box(w + 3.0, w + 6, y - 4, y + 4, -1.7, -0.3)
    head = lathe([(-w - 2.2, 3.6), (-w + 1, 3.6)], "X", (0, y, -1.0), 24, "steel", 0.4)
    return [body, cut(nut, slot), head]


part("rail_l", [rail(116, 16)])
part("rail_x", [rail(196, 16)])

# ---------------------------------------------------------------- folding iron sights
ear = lambda s: prism([(s * 10.5, 7), (s * 7.5, 7), (s * 8.2, 24), (s * 9.6, 41), (s * 11.4, 44.5), (s * 12.6, 43.5), (s * 11.6, 26)], "Y", -3.5, 3.5, "polymer", 0.7)
hinge = lambda: lathe([(-10.8, 4.2), (10.8, 4.2)], "X", (0, 0, 8.0), 28, "steel", 0.5)
leaf = prism([(-7.5, 6), (7.5, 6), (6.2, 22), (4.6, 30), (-4.6, 30), (-6.2, 22)], "Y", -2.2, 2.2, "metal", 0.6)
ring = lathe([(-2.4, 5.2), (-2.4, 7.4), (-1.6, 8.3), (1.6, 8.3), (2.4, 7.4), (2.4, 5.2), (1.2, 4.7), (-1.2, 4.7)], "Y", (0, 0, LINE), 48, "metal", 0, True)
part("iron_rear", clamp(24, 7) + [hinge(), leaf, ring, ear(1), ear(-1), lathe([(7, 5.2), (12.5, 5.2), (13.2, 4.6)], "X", (0, 0, 22), 16, "steel", 0.4)])
stem = prism([(-6.5, 6), (6.5, 6), (5.0, 20), (3.4, 27), (-3.4, 27), (-5.0, 20)], "Y", -2.6, 2.6, "metal", 0.6)
post = lathe([(26, 2.3), (29.5, 2.3), (30.5, 1.15), (LINE - 0.4, 0.95), (LINE, 0.75)], "Z", (0, 0, 0), 20, "steel", 0)
part("iron_front", clamp(24, 7) + [hinge(), stem, post, ear(1), ear(-1)])

# ---------------------------------------------------------------- the small red dot, open
W = 17.0  # its window's middle over its foot
frame = prism(rrect(0, W, 27.5, 24.0, 6.0), "Y", 4, 17, "metal", 0.9)
cut(frame, prism(rrect(0, W, 22.0, 18.6, 4.2), "Y", -10, 40))
base = prism([(-23, 0), (22, 0), (22, 5.5), (17, 7.4), (3, 7.4), (-2, 6.4), (-20, 5.6), (-23, 3.6)], "X", -13.4, 13.4, "metal", 0.9)
eye = box(-4.6, 4.6, -13.5, -4, 4.0, 8.2, "polymer", 1.2)
cut(eye, lathe([(-8, 1.6), (0, 1.6)], "Y", (0, 0, 6.4), 20))
screws = [cut(lathe([(4.5, 2.7), (6.6, 2.7)], "Z", (sx * 8.8, -16.5, 0), 24, "steel", 0.35), lathe([(5.4, 1.35), (9, 1.35)], "Z", (sx * 8.8, -16.5, 0), 6)) for sx in (-1, 1)]
keys = [lathe([(sx * 12.6, 4.6), (sx * 14.6, 4.6), (sx * 15.2, 3.9)], "X", (0, 10.5, 11.5), 28, "polymer", 0.4) for sx in (-1, 1)]
glass = prism(rrect(0, W, 22.2, 18.8, 4.3), "Y", 9.6, 10.6, "Glass", 0)
part("micro", [frame, base, eye, glass] + screws + keys)
riser = prism([(-22, 6), (22, 6), (20, 13), (21, 20), (-23, 20), (-19, 13)], "X", -11.5, 11.5, "metal", 0.8)
cut(riser, prism(rrect(-0.5, 12.5, 22, 7, 3.2), "X", -30, 30))
part("micro_mount", clamp(36, 7, 0, 25.0) + [riser])

# ---------------------------------------------------------------- the red dot in a tube
tube = lathe([(-32, 17.4), (-32, 21.6), (-31, 22.4), (-23, 22.4), (-21, 20.4), (19, 20.4), (21.5, 22.6), (33, 22.6), (34, 21.8), (34, 17.9), (30, 17.4)], "Y", (0, 0, LINE), 72, "metal", 0, True)
for o in spin(lambda: lathe([(-30, 1.1), (-24, 1.1)], "Y", (0, 0, LINE + 22.9), 8), 30, "Y", (0, 0, LINE)):
    cut(tube, o)
cap = lambda axis, at, a, s: lathe([(a, 7.2), (a + s * 5.6, 7.2), (a + s * 6.6, 6.4)], axis, at, 40, "metal", 0.3)
top = cap("Z", (0, -1, 0), LINE + 19, 1)
right = cap("X", (0, -1, LINE), 19, 1)
for c, ax, at in ((top, "Z", (0, -1, 0)), (right, "X", (0, -1, LINE))):
    a = LINE + 25.4 if ax == "Z" else 25.4
    cut(c, box(-0.8, 0.8, -7, 5, a - 1.0, a + 2) if ax == "Z" else box(a - 1.0, a + 2, -7, 5, LINE - 0.8, LINE + 0.8))
hoop = [lathe([(y - 5, 20.0), (y - 5, 24.2), (y + 5, 24.2), (y + 5, 20.0)], "Y", (0, 0, LINE), 64, "metal", 0.5, True) for y in (-14, 12)]
neck = prism([(-19, 6), (17, 6), (17, 19), (-19, 19)], "X", -9.5, 9.5, "metal", 0.8)
cut(neck, prism(rrect(-1, 11.5, 18, 8, 3.8), "X", -30, 30))
lugs = [box(s * 23.2 - 3.4, s * 23.2 + 3.4, y - 4.6, y + 4.6, LINE - 5.6, LINE + 5.6, "metal", 0.8) for s in (-1, 1) for y in (-14, 12)]
bolts = [lathe([(LINE + 5.2, 2.2), (LINE + 7.0, 2.2)], "Z", (s * 23.4, y, 0), 6, "steel", 0.3) for s in (-1, 1) for y in (-14, 12)]
batt = lathe([(-19, 6.0), (15, 6.0), (16, 5.2)], "Y", (-22.0, 0, LINE + 14), 32, "metal", 0.5)
lens = [lathe([(y, 0), (y, 17.4), (y + 0.8, 17.4), (y + 0.8, 0)], "Y", (0, 0, LINE), 56, "Glass", 0) for y in (-26.5, 26.5)]
part("tube", clamp(44, 7, 0, 27.0) + [tube, top, right, neck, batt] + hoop + lugs + bolts + lens)

# ---------------------------------------------------------------- suppressors
def can(name, r, length, bore, back):
    y0 = -back
    o = lathe([(y0, r * 0.80), (y0 + 2, r * 0.86), (y0 + 20, r * 0.86), (y0 + 24, r), (length - 6, r), (length - 3.2, r * 0.93), (length, r * 0.80), (length, bore * 1.5), (length - 5, bore), (length - 24, bore), (length - 24, 0)], "Y", (0, 0, 0), 72, "metal", 0.3)
    for y in [length - 12, length - 16]:
        cut(o, lathe([(y - 0.7, r - 0.8), (y - 0.7, r + 3), (y + 0.7, r + 3), (y + 0.7, r - 0.8)], "Y", (0, 0, 0), 72, closed=True))
    for t in spin(lambda: box(-1.3, 1.3, y0 + 4, y0 + 18, r * 0.79, r * 1.1), 14):
        cut(o, t)
    for t in spin(lambda: prism(rrect(0, (y0 + 34 + length - 24) / 2, r * 0.26, length - 24 - y0 - 34, r * 0.12, 5), "Z", r * 0.93, r * 1.3), 10):
        cut(o, t)
    o["seg"] = 1
    part(name, [o])


can("supp", 19.0, 150, 4.6, 22)
can("supp_p", 16.5, 128, 5.4, 18)
can("supp_s", 25.0, 190, 10.5, 24)

# a bare rifle barrel's end: what a suppressor taken off leaves in sight
stub = lathe([(-60, 9.0), (28, 9.0), (28, 7.2), (31, 7.2), (31, 10.6), (33, 11.1), (70, 11.1), (72.5, 9.6), (72.5, 4.0), (40, 3.4), (40, 0)], "Y", (0, 0, 0), 60, "metal", 0.35)
for i in range(6):
    if i != 3: # (none below: it would throw the dust up)
        o = prism(rrect(0, 55, 3.6, 22, 1.7, 5), "Z", 3.0, 20)
        a = Matrix.Rotation(math.radians(60 * i), 4, "Y")
        o.data.transform(a)
        cut(stub, o)
nut = lathe([(24, 10.4), (30, 10.4)], "Y", (0, 0, 0), 6, "metal", 0.4)
part("hider", [stub, nut])

# ---------------------------------------------------------------- the upright foregrip
prof = [(-6, 15.4), (-12, 15.6)]
for i in range(5):
    z = -16 - i * 14
    prof += [(z, 15.4), (z - 1.6, 14.1), (z - 9.5, 14.1), (z - 11.1, 15.4)]
prof += [(-88, 16.2), (-93, 17.6), (-98, 17.6), (-100, 16.4)]
shaft = lathe(prof, "Z", (0, 0, 0), 52, "polymer", 0.5)
shaft.scale = (0.92, 1.12, 1.0)
only(shaft)
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
ribs = spin(lambda: box(-1.0, 1.0, 13.0, 40, -84, -22), 10, "Z")
seat = prism([(-22, 6), (22, 6), (22, -7), (17, -12), (-17, -12), (-22, -7)], "X", -13.0, 13.0, "polymer", 1.0)
nut = lathe([(12, 7.0), (18.5, 7.0), (19.5, 6.2)], "X", (0, 0, -3), 10, "steel", 0.5)
part("grip", [shaft, seat, nut])
for o in ribs:
    bpy.data.objects.remove(o)

# ---------------------------------------------------------------- the light and the laser, on the right side
def side_clamp(z=0.0, y=0.0):
    return [prism([(-3, -13), (4.5, -13), (7.5, -9), (7.5, 9), (4.5, 13), (-3, 13)], "Y", y - 15, y + 15, "metal", 0.7), lathe([(-17.5, 4.8), (-13, 4.8)], "Z", (2.6, y, 0), 6, "steel", 0.4)]


C = 22.0
body = lathe([(-56, 0), (-56, 9.5), (-55, 11.4), (-38, 11.4), (-37, 12.6), (18, 12.6), (24, 16.6), (46, 16.6), (47.5, 15.6), (47.5, 14.0), (45.5, 13.6)], "Y", (C, 0, 0), 64, "metal", 0.35)
cone = lathe([(45.4, 13.7), (45.4, 13.4), (40, 11.6), (34, 8.0), (30.5, 3.2), (30, 0)], "Y", (C, 0, 0), 48, "steel", 0)
cut(body, lathe([(60, 13.6), (45.5, 13.6), (40, 12.2), (29, 4.0), (29, 0)], "Y", (C, 0, 0), 48))
for o in spin(lambda: box(C - 1.0, C + 1.0, -54, -40, 10.7, 14), 16, "Y", (C, 0, 0)):
    cut(body, o)
for o in spin(lambda: box(C - 2.2, C + 2.2, 28, 42, 15.6, 20), 9, "Y", (C, 0, 0)):
    cut(body, o)
hoops = [lathe([(y - 5.5, 12.2), (y - 5.5, 15.2), (y + 5.5, 15.2), (y + 5.5, 12.2)], "Y", (C, 0, 0), 56, "metal", 0.5, True) for y in (-9, 9)]
arm = box(4, C - 10, -14, 14, -7, 7, "metal", 0.8)
bulb = lathe([(30.6, 0), (30.6, 3.0), (32.4, 2.6), (33, 0)], "Y", (C, 0, 0), 20, "lamp", 0)
pane = lathe([(45.0, 0), (45.0, 13.7), (45.8, 13.7), (45.8, 0)], "Y", (C, 0, 0), 48, "Glass", 0)
part("light", side_clamp() + [body, cone, arm, bulb, pane] + hoops)

box1 = prism([(6, -15), (26, -15), (30, -11), (30, 9), (24, 15), (6, 15)], "Y", -36, 34, "polymer", 1.4)
cut(box1, lathe([(29, 6.4), (50, 6.4)], "Y", (18.5, 0, 5.4), 36), lathe([(30, 4.2), (50, 4.2)], "Y", (18.5, 0, -8.4), 32))
eyes = [lathe([(28, 6.2), (36.5, 6.2), (37.2, 5.4), (37.2, 4.4), (31, 4.4)], "Y", (18.5, 0, 5.4), 36, "metal", 0.3), lathe([(28, 4.0), (35.4, 4.0), (35.4, 2.7), (31, 2.7)], "Y", (18.5, 0, -8.4), 32, "metal", 0.25)]
eyes += [lathe([(33.6, 0), (33.6, 4.5), (34.2, 4.5), (34.2, 0)], "Y", (18.5, 0, 5.4), 32, "Glass", 0), lathe([(33, 0), (33, 2.8), (33.5, 2.8), (33.5, 0)], "Y", (18.5, 0, -8.4), 24, "Glass", 0)]
btn = [lathe([(14, 5.0), (16.2, 5.0), (16.8, 4.2)], "Z", (16, -20, 0), 32, "metal", 0.3), box(9, 23, -4, 10, 14, 15.6, "polymer", 0.8)]
for i in range(4):
    btn.append(box(9.5, 22.5, -3 + i * 3.4, -1.4 + i * 3.4, 15.2, 16.2, "polymer", 0.3))
door = lathe([(-41, 7.6), (-35, 7.6)], "Y", (18.5, 0, 0), 40, "metal", 0.5)
cut(door, box(10, 27, -43, -40, -0.9, 0.9))
part("laser", side_clamp() + [box1, door] + eyes + btn)

# ---------------------------------------------------------------- under a pistol's barrel: both in one
bodyp = prism([(-13.5, 0), (13.5, 0), (14.5, -4), (14.5, -20), (10, -27), (-10, -27), (-14.5, -20), (-14.5, -4)], "Y", -26, 24, "polymer", 1.2)
headp = lathe([(20, 12.4), (24, 13.6), (40, 13.6), (41, 12.8), (41, 11.4)], "Y", (0, 0, -13.4), 56, "metal", 0.35)
cut(headp, lathe([(60, 11.4), (39, 11.4), (34, 9.8), (27, 3.6), (27, 0)], "Y", (0, 0, -13.4), 48))
conep = lathe([(39, 11.5), (39, 11.2), (34, 9.4), (28.5, 2.8), (28, 0)], "Y", (0, 0, -13.4), 44, "steel", 0)
bulbp = lathe([(28.4, 0), (28.4, 2.5), (30, 2.1), (30.6, 0)], "Y", (0, 0, -13.4), 18, "lamp", 0)
panep = lathe([(38.6, 0), (38.6, 11.5), (39.3, 11.5), (39.3, 0)], "Y", (0, 0, -13.4), 44, "Glass", 0)
las = lathe([(10, 4.6), (31, 4.6), (31.8, 4.0), (31.8, 2.2), (28, 2.2), (28, 0)], "Y", (0, 0, -29.0), 32, "metal", 0.3)
lever = [box(s * 13 - 3.4, s * 13 + 3.4, -33, -24, -14, -7, "polymer", 0.9) for s in (-1, 1)]
grooves = box(-7.6, 7.6, -22, 20, -0.4, 3.2, "polymer", 0.5)
part("unit_p", [bodyp, headp, conep, bulbp, panep, las, grooves] + lever)

for o in list(scene.objects):
    if o.name not in parts:
        bpy.data.objects.remove(o)
print("PARTS", {k: len(o.data.polygons) for k, o in parts.items()})

# ---------------------------------------------------------------- one mesh, laid out on one sheet
names = list(parts)
for i, n in enumerate(names):
    o = parts[n]
    o.data.transform(Matrix.Scale(0.001, 4))
    a = o.data.attributes.new("part", "INT", "FACE")
    for d in a.data:
        d.value = i
    o.data.transform(Matrix.Translation((i * 0.3, 0, 0)))
bpy.ops.object.select_all(action="DESELECT")
for o in parts.values():
    o.select_set(True)
bpy.context.view_layer.objects.active = parts[names[0]]
bpy.ops.object.join()
whole = bpy.context.view_layer.objects.active
m = whole.modifiers.new("t", "TRIANGULATE")
m.keep_custom_normals = True
bpy.ops.object.modifier_apply(modifier="t")
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0015, area_weight=0.3, correct_aspect=True, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")

# ---------------------------------------------------------------- the paint: worn at the edges, dirt in the corners
LOOK = {  # colour, worn colour, roughness, worn roughness, metal
    "metal": ((0.021, 0.021, 0.023), (0.17, 0.17, 0.175), 0.46, 0.33, 1.0),
    "polymer": ((0.012, 0.012, 0.0125), (0.04, 0.04, 0.04), 0.68, 0.5, 0.0),
    "steel": ((0.16, 0.16, 0.165), (0.42, 0.42, 0.43), 0.36, 0.26, 1.0),
    "lamp": ((0.8, 0.78, 0.6), (0.8, 0.78, 0.6), 0.4, 0.4, 0.0),
    "Glass": ((0.03, 0.035, 0.05), (0.03, 0.035, 0.05), 0.04, 0.04, 0.0),
}
MODE = {}
for n, m in MATS.items():
    col, worn, r0, r1, metal = LOOK[n]
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    N = t.nodes.new
    L = t.links.new
    geo = N("ShaderNodeNewGeometry")
    bev = N("ShaderNodeBevel")
    bev.samples = 8
    bev.inputs["Radius"].default_value = 0.0007
    dot = N("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    L(bev.outputs[0], dot.inputs[0])
    L(geo.outputs["Normal"], dot.inputs[1])
    edge = N("ShaderNodeMapRange")
    edge.inputs["From Min"].default_value = 0.995
    edge.inputs["From Max"].default_value = 0.90
    L(dot.outputs["Value"], edge.inputs["Value"])
    pos = N("ShaderNodeNewGeometry")
    nz = N("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 420.0
    nz.inputs["Detail"].default_value = 6.0
    L(pos.outputs["Position"], nz.inputs["Vector"])
    big = N("ShaderNodeTexNoise")
    big.inputs["Scale"].default_value = 70.0
    big.inputs["Detail"].default_value = 4.0
    L(pos.outputs["Position"], big.inputs["Vector"])
    chip = N("ShaderNodeMapRange")
    chip.inputs["From Min"].default_value = 0.47
    chip.inputs["From Max"].default_value = 0.62
    L(nz.outputs["Fac"], chip.inputs["Value"])
    w = N("ShaderNodeMath")
    w.operation = "MULTIPLY"
    L(edge.outputs[0], w.inputs[0])
    L(chip.outputs[0], w.inputs[1])
    ao = N("ShaderNodeAmbientOcclusion")
    ao.samples = 16
    ao.inputs["Distance"].default_value = 0.012
    tone = N("ShaderNodeMapRange")  # (a little of the one tone and of the other)
    tone.inputs["To Min"].default_value = 0.78
    tone.inputs["To Max"].default_value = 1.25
    tone.inputs["From Min"].default_value = 0.3
    tone.inputs["From Max"].default_value = 0.7
    L(big.outputs["Fac"], tone.inputs["Value"])
    mix = N("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs[6].default_value = (*col, 1)
    mix.inputs[7].default_value = (*worn, 1)
    L(w.outputs[0], mix.inputs[0])
    hue = N("ShaderNodeVectorMath")
    hue.operation = "SCALE"
    L(mix.outputs[2], hue.inputs[0])
    L(tone.outputs[0], hue.inputs["Scale"])
    rg = N("ShaderNodeMix")
    rg.inputs[2].default_value = r0
    rg.inputs[3].default_value = r1
    L(w.outputs[0], rg.inputs[0])
    speck = N("ShaderNodeMapRange")
    speck.inputs["To Min"].default_value = 0.88
    speck.inputs["To Max"].default_value = 1.14
    L(nz.outputs["Fac"], speck.inputs["Value"])
    rr = N("ShaderNodeMath")
    rr.operation = "MULTIPLY"
    L(rg.outputs[0], rr.inputs[0])
    L(speck.outputs[0], rr.inputs[1])
    orm = N("ShaderNodeCombineColor")
    L(ao.outputs["AO"], orm.inputs[0])
    L(rr.outputs[0], orm.inputs[1])
    orm.inputs[2].default_value = metal
    em = N("ShaderNodeEmission")
    pb = N("ShaderNodeBsdfPrincipled")
    bump = N("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.12 if n != "polymer" else 0.3
    bump.inputs["Distance"].default_value = 0.0002
    L(nz.outputs["Fac"], bump.inputs["Height"])
    if n not in ("Glass", "lamp"):
        L(bev.outputs[0], bump.inputs["Normal"])
        L(bump.outputs[0], pb.inputs["Normal"])
    out = N("ShaderNodeOutputMaterial")
    img = N("ShaderNodeTexImage")
    MODE[n] = (t, hue.outputs[0], orm.outputs[0], em, pb, out, img)

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = SAMPLES
scene.render.bake.margin = 6
only(whole)
sheets = {}
for what in ("colour", "orm", "normal"):
    im = bpy.data.images.new("parts_" + what, SIZE, SIZE, alpha=False, float_buffer=False)
    im.colorspace_settings.name = "sRGB" if what == "colour" else "Non-Color"
    sheets[what] = im
    for n, (t, hue, orm, em, pb, out, img) in MODE.items():
        img.image = im
        t.nodes.active = img
        for l in list(out.inputs[0].links):
            t.links.remove(l)
        if what == "normal":
            t.links.new(pb.outputs[0], out.inputs[0])
        else:
            for l in list(em.inputs[0].links):
                t.links.remove(l)
            t.links.new(hue if what == "colour" else orm, em.inputs[0])
            t.links.new(em.outputs[0], out.inputs[0])
    bpy.ops.object.bake(type="NORMAL" if what == "normal" else "EMIT")
    im.pack()
    print("BAKED", what, flush=True)

# ---------------------------------------------------------------- the finished materials, and each piece on its own
for n, (t, *_x) in MODE.items():
    t.nodes.clear()
    out = t.nodes.new("ShaderNodeOutputMaterial")
    pb = t.nodes.new("ShaderNodeBsdfPrincipled")
    t.links.new(pb.outputs[0], out.inputs[0])
    if n in ("Glass", "lamp"):
        pb.inputs["Base Color"].default_value = (*LOOK[n][0], 1)
        pb.inputs["Roughness"].default_value = LOOK[n][2]
        if n == "Glass":
            pb.inputs["Alpha"].default_value = 0.12
        continue
    ims = {}
    for what, im in sheets.items():
        ims[what] = t.nodes.new("ShaderNodeTexImage")
        ims[what].image = im
    t.links.new(ims["colour"].outputs[0], pb.inputs["Base Color"])
    sep = t.nodes.new("ShaderNodeSeparateColor")
    t.links.new(ims["orm"].outputs[0], sep.inputs[0])
    t.links.new(sep.outputs[1], pb.inputs["Roughness"])
    t.links.new(sep.outputs[2], pb.inputs["Metallic"])
    nm = t.nodes.new("ShaderNodeNormalMap")
    t.links.new(ims["normal"].outputs[0], nm.inputs["Color"])
    t.links.new(nm.outputs[0], pb.inputs["Normal"])
# (one paint for all that is not glass)
one = ORDER.index("metal")
for p in whole.data.polygons:
    if ORDER[p.material_index] in ("polymer", "steel"):
        p.material_index = one
whole.data.materials[one].name = "parts"
ids = [d.value for d in whole.data.attributes["part"].data]
for i, n in enumerate(names):
    o = whole.copy()
    o.data = whole.data.copy()
    if n in bpy.data.objects and bpy.data.objects[n] is not o: # (or this one comes out as "rail_l.001")
        bpy.data.objects[n].name = "was_" + n
    o.name = n
    o.data.name = n
    scene.collection.objects.link(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    lay = bm.faces.layers.int["part"]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[lay] != i], context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    o.data.transform(Matrix.Translation((-i * 0.3, 0, 0)))
    only(o)
    bpy.ops.object.material_slot_remove_unused()
bpy.data.objects.remove(whole)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_image_format="WEBP", export_image_quality=95, export_tangents=True, export_apply=True, export_yup=True, export_attributes=False)
import square
square.square(OUT)  # (what the engine makes of its tangents otherwise: tools/square.gd)
print("WROTE", OUT, os.path.getsize(OUT))
