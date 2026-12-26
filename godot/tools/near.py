"""The small ones of a migrated map's pictures (scripts/near.gd): the same file without its largest copies, dot by dot
what the card would take from it at that distance. The picture's name then means the small one, and the full one
stays where it was, by its own name, for when it is near.

  near.py project <the project's folder> <near.json> [...]     in the folder itself (a check: not the one that is exported)
  near.py apk <full.apk> <out.apk> <near.json> [...]            in a whole APK, before tools/update.py
near.json: what tools/near.gd left beside each map."""
import json, os, re, struct, sys, zipfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

KTX = b"\xabKTX 20\xbb\r\n\x1a\n"


def smaller(b, cut):
    """The same .ctex with its copies from 1/cut of its size down (cut: 2, 4, 8...). Its data are not touched."""
    k = cut.bit_length() - 1
    assert b[:4] == b"GST2" and cut == 1 << k
    form, w, h, mips, fmt, size = struct.unpack_from("<IHHIII", b, 36)
    assert form == 3 and mips > k, "not of the kind expected"
    kind, t = b[56:60], b[60 : 56 + size]
    assert t[:12] == KTX
    vk, ts, pw, ph, pd, la, fa, lv, sup = struct.unpack_from("<9I", t, 12)
    do, dl, ko, kl, so, sl = struct.unpack_from("<4I2Q", t, 48)
    assert (pw, ph) == (w, h) and lv == mips + 1 and sl == 0 and sup == 2, (pw, ph, w, h, lv, mips, sl, sup)
    index = [struct.unpack_from("<3Q", t, 80 + 24 * i) for i in range(lv)][k:]
    n = len(index)
    at = 80 + 24 * n
    dfd, kvd = t[do : do + dl], t[ko : ko + kl]
    ndo = at
    at += dl
    nko = at if kl else 0
    at += kl
    data, new = b"", [None] * n
    for i in range(n - 1, -1, -1):  # (the smallest first)
        o, l, u = index[i]
        new[i] = struct.pack("<3Q", at + len(data), l, u)
        data += t[o : o + l]
    w, h = max(1, w >> k), max(1, h >> k)
    out = KTX + struct.pack("<9I", vk, ts, w, h, pd, la, fa, n, sup) + struct.pack("<4I2Q", ndo, dl, nko, kl, 0, 0) + b"".join(new) + dfd + kvd + data
    head = bytearray(b[:36])
    struct.pack_into("<II", head, 8, w, h)
    return bytes(head) + struct.pack("<IHHIII", form, w, h, mips - k, fmt, len(out) + 4) + kind + out


def those(files):
    for f in files:
        j = json.load(open(f))
        for n, c in zip(j["names"], j["cut"]):
            if c > 0:
                yield n[6:], int(c)


def renamed(imp):
    """What the picture's .import says, of the small one: (the text, the full one's path, the small one's)."""
    m = re.search(rb'^path(?:\.\w+)?="res://(.*?)\.ctex"', imp, re.M)
    full = m[1].decode()
    assert not full.endswith("~")
    return imp.replace(full.encode() + b".ctex", full.encode() + b"~.ctex"), full + ".ctex", full + "~.ctex"


def project(root, *near):
    n = size = 0
    for p, c in those(near):
        f = os.path.join(root, p + ".import")
        text, full, small = renamed(open(f, "rb").read())
        b = smaller(open(os.path.join(root, full), "rb").read(), c)
        for q, d in ((f, text), (os.path.join(root, small), b)):
            if os.path.exists(q):
                os.remove(q)  # (it may be another name of a file elsewhere)
            open(q, "wb").write(d)
        n, size = n + 1, size + len(b)
    print(n, "small ones,", size >> 20, "MB")


def in_apk(src, dst, *near):
    import update
    a = zipfile.ZipFile(src)
    def change(d):
        new = {}
        for p, c in those(near):
            text, full, small = renamed(a.read("assets/" + p + ".import"))
            new[p + ".import"] = text
            new[small] = smaller(a.read("assets/" + full), c)
        d.files = [f for f in d.files if f[0] not in new]
        print(len(new) // 2, "small ones,", sum(map(len, new.values())) >> 20, "MB")
        return new
    update.apk(src, dst, change)


if __name__ == "__main__":
    {"project": project, "apk": in_apk}[sys.argv[1]](*sys.argv[2:])
