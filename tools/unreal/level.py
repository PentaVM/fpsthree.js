"""What stands in an Unreal level (json from tools/unreal/uex): every static mesh with its place and
materials, instances, lights, volumes; in this game's axes and metres."""
import collections, json, math, os, re
import numpy as np

P = np.array([[1, 0, 0], [0, 0, 1], [0, 1, 0]], float)  # Unreal's X, Y, Z -> x, z, y


def rot(r):
    p, y, l = (math.radians(r.get(k, 0.0)) for k in ("Pitch", "Yaw", "Roll"))
    sp, cp, sy, cy, sr, cr = math.sin(p), math.cos(p), math.sin(y), math.cos(y), math.sin(l), math.cos(l)
    return np.array([[cp * cy, cp * sy, sp], [sr * sp * cy - cr * sy, sr * sp * sy + cr * cy, -sr * cp], [-(cr * sp * cy + sr * sy), cy * sr - cr * sp * sy, cr * cp]]).T


def quat(q):
    x, y, z, w = (q[k] for k in "XYZW")
    n = math.sqrt(x * x + y * y + z * z + w * w) or 1.0
    x, y, z, w = x / n, y / n, z / n, w / n
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def vec(v, d=0.0):
    return np.array([v.get("X", d), v.get("Y", d), v.get("Z", d)], float) if v else np.full(3, d)


def matrix(r, t, s):
    m = np.eye(4)
    m[:3, :3] = r * s
    m[:3, 3] = t
    return m


def ours(m):
    """An Unreal transform (centimetres, its axes) as one of ours."""
    o = np.eye(4)
    o[:3, :3] = P @ m[:3, :3] @ P
    o[:3, 3] = P @ m[:3, 3] / 100.0
    return o


def last(ref):
    """The short name in "StaticMesh'Name'" or "Type'Level:Path.To.Name'"."""
    return ref["ObjectName"].split("'")[1].split(":")[-1].split(".")[-1] if ref else None


class Level:
    """`lib`: name -> json of the blueprints, for what a component left as its template had it."""

    def __init__(self, path, lib=None):
        self.d = json.load(open(path))
        self.lib = lib or {}
        self.file = os.path.basename(path)[:-5]
        self.cache = {}

    def get(self, ref):
        """The export a reference points to, here or in a blueprint."""
        if not ref or not ref.get("ObjectPath"):
            return None
        p, _, i = ref["ObjectPath"].rpartition(".")
        n = p.split("/")[-1]
        if not i.isdigit():
            return None
        if n == self.file:
            return self.d[int(i)]
        return self.lib[n][int(i)] if n in self.lib and int(i) < len(self.lib[n]) else None

    def props(self, e, depth=0):
        """Its properties over its template's."""
        o = {}
        t = e.get("Template")
        if t and depth < 6:
            q = self.get(t)
            if q is not None:
                o.update(self.props(q, depth + 1))
        own = e.get("Properties") or {}
        for k, v in own.items():
            if k in o and isinstance(v, dict) and isinstance(o[k], dict) and "ObjectName" not in v:
                o[k] = {**o[k], **v}
            else:
                o[k] = v
        return o

    def world(self, i):
        """Where a component is, in Unreal's own space (4x4, centimetres)."""
        if i in self.cache:
            return self.cache[i]
        e = self.d[i]
        q = self.props(e)
        m = matrix(rot(q.get("RelativeRotation") or {}), vec(q.get("RelativeLocation")), vec(q.get("RelativeScale3D"), 1.0))
        a = q.get("AttachParent")
        if a and a["ObjectPath"].split("/")[-1].rpartition(".")[0] == self.file:
            w = self.world(int(a["ObjectPath"].rpartition(".")[2]))
            if q.get("bAbsoluteLocation") or q.get("bAbsoluteRotation") or q.get("bAbsoluteScale"):
                pass
            m = w @ m
        self.cache[i] = m
        return m

    def meshes(self):
        """(index, component's properties, mesh's name, [transforms, ours])"""
        for i, e in enumerate(self.d):
            if "StaticMeshComponent" not in e["Type"] and e["Type"] not in ("DestructibleDoorChunkComponent",):
                continue
            q = self.props(e)
            sm = q.get("StaticMesh")
            if not sm:
                continue
            w = self.world(i)
            if "Instanced" in e["Type"]:
                xs = []
                for k in e.get("PerInstanceSMData") or []:
                    t = k.get("TransformData") or k
                    xs.append(w @ matrix(quat(t["Rotation"]), vec(t["Translation"]), vec(t["Scale3D"], 1.0)))
            else:
                xs = [w]
            yield i, e, q, last(sm), [ours(x) for x in xs]

    def actor(self, e):
        return self.get(e.get("Outer"))
