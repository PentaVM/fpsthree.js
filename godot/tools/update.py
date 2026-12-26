"""Updates the size of what changed. What is heavy in the game (pictures, maps, sounds) goes once into a file of its own,
the "datos", that outlives the updates: on Android the game copies it out of its own APK the first time it starts
(scripts/packs.gd keep), on Windows it lies beside the .exe. An update is then the same game without what has not changed.

  update.py first <full.apk> <out.apk> <n>              the full APK, told what to keep; leaves <out.apk>.json beside it
  update.py small <full.apk> <first.apk.json> <out.apk>        a newer full APK without what the phone has
  update.py tight <full.apk> <out.apk>                  the same bytes in less room: an APK of over 2 GB is not to be
                                                        counted on everywhere, nor is it signed as Python writes it
  update.py exe <full.exe> <out.exe> <datos.pck> <n>    the .exe on its own and its datos; leaves <datos.pck>.json
  update.py exe-small <full.exe> <datos.pck.json> <out.exe>    a newer .exe without what the datos have
The APKs come out aligned and unsigned (apksigner sign)."""
import hashlib, json, struct, sys, zipfile, zlib

HEAVY = 48 << 10  # what is lighter always comes with the game: it is read before anything else, and weighs nothing
NEVER = ("project.binary", ".godot/uid_cache.bin", ".godot/global_script_class_cache.cfg", ".godot/extension_list.cfg",
         "world/crowns.res", "assets/shades.res", "world/noise_cells.res", "world/mirror.scn")  # (and what the scripts are read with)
LIGHT = ("scripts/", "shaders/", "fonts/", "packs/", "tools/", "icon/")


def heavy(path, size):
    return size >= HEAVY and path not in NEVER and not path.startswith(LIGHT) and not path.endswith((".gdc", ".gd", ".remap", ".import"))


class Dir:
    """The list of files of a pack (format 4), or of the "sparse" one within an APK."""

    def __init__(self, b, at=0):
        assert b[at : at + 4] == b"GDPC", "not a pack"
        self.head = bytearray(b[at : at + 104])
        assert struct.unpack_from("<I", self.head, 4)[0] == 4, "another format of pack"
        self.flags, self.base, o = struct.unpack_from("<IQQ", self.head, 20)
        o += at
        n, = struct.unpack_from("<I", b, o)
        o += 4
        self.files = []  # [path, place, size, md5, flags]
        for _ in range(n):
            l, = struct.unpack_from("<I", b, o)
            p = bytes(b[o + 4 : o + 4 + l]).rstrip(b"\0").decode()
            o += 4 + l
            at_, size = struct.unpack_from("<QQ", b, o)
            self.files.append([p, at_, size, bytes(b[o + 16 : o + 32]), struct.unpack_from("<I", b, o + 32)[0]])
            o += 36

    def list(self):
        d = struct.pack("<I", len(self.files))
        for p, at, size, md5, fl in self.files:
            q = p.encode()
            q += b"\0" * (-len(q) % 4)
            d += struct.pack("<I", len(q)) + q + struct.pack("<QQ", at, size) + md5 + struct.pack("<I", fl)
        return d


zipfile.ZIP64_LIMIT = 0xFFFFFFFE  # (past 2 GB it wrote places in a way no APK is read)


def tighter(b, threads=1):
    """What Godot packed in blocks of 4 KB, in blocks of 16 MB and as tight as it goes; None where it already is."""
    import zstandard
    if b[:4] != b"RSCC" or struct.unpack_from("<I", b, 4)[0] != 2:
        return None
    size, all_ = struct.unpack_from("<2I", b, 8)
    if size >= 1 << 24 or all_ < 200000:
        return None
    n, un, raw = all_ // size + 1, zstandard.ZstdDecompressor(), []
    at = 16 + 4 * n
    for i, l in enumerate(struct.unpack_from("<%dI" % n, b, 16)):
        u = size if i < n - 1 else all_ % size
        raw.append(un.decompress(b[at : at + l], max_output_size=u) if u else b"")
        at += l
    raw = b"".join(raw)
    assert len(raw) == all_ and b[at:] == b"RSCC"
    from multiprocessing.pool import ThreadPool
    big = 1 << 24
    with ThreadPool(threads) as p:
        q = p.map(lambda i: zstandard.ZstdCompressor(level=22).compress(raw[i * big : (i + 1) * big]), range(all_ // big + 1), 1)
    assert b"".join(un.decompress(x, max_output_size=big) if len(raw) > i * big else b"" for i, x in enumerate(q)) == raw
    o = b"RSCC" + struct.pack("<3I", 2, big, all_) + struct.pack("<%dI" % len(q), *map(len, q)) + b"".join(q) + b"RSCC"
    return o if len(o) < len(b) else None


def tight_one(a):
    return a[1], tighter(zipfile.ZipFile(a[0]).read(a[1]))


def zopfled(a):
    """What is packed the old way (the engine itself, the most), in as few bytes as that way allows."""
    import zopfli.gzip
    b = zipfile.ZipFile(a[0]).read(a[1])
    c = zopfli.gzip.compress(b, numiterations=5)[10:-8]
    return hashlib.md5(b).digest(), c if zlib.decompress(c, -15) == b else None


class Ready:
    """Stands where zipfile would pack something, with that already packed."""

    def __init__(self, b):
        self.b = b

    def compress(self, _):
        b, self.b = self.b, b""
        return b

    def flush(self):
        return b""


READY = {}  # md5 of a file -> it, packed


def tight(src, dst):
    from multiprocessing import Pool
    z = [(-i.file_size, i.filename) for i in zipfile.ZipFile(src).infolist() if i.compress_type == zipfile.ZIP_DEFLATED and i.compress_size > 200000 and i.compress_size < i.file_size * 0.9]
    with Pool() as p:
        READY.update({k: b for k, b in p.imap_unordered(zopfled, [(src, n) for _, n in sorted(z)]) if b})
    q = sorted((-i.file_size, i.filename) for i in zipfile.ZipFile(src).infolist() if i.filename.endswith((".scn", ".res")))
    new = {n: tighter(zipfile.ZipFile(src).read(n), 4) for s, n in q if -s > 25 << 20}
    with Pool() as p:
        new.update({n: b for n, b in p.imap_unordered(tight_one, [(src, n) for s, n in q if -s <= 25 << 20]) if b})
    new = {n: b for n, b in new.items() if b}
    def change(d):
        for f in d.files:
            b = new.get("assets/" + f[0])
            if b:
                f[2], f[3] = len(b), hashlib.md5(b).digest()
    apk(src, dst, change, new)
    print(len(new), "files packed tighter")


def apk(src, dst, change, other={}):
    """A copy of an APK with its list of files changed, and what is on it no more left out."""
    a = zipfile.ZipFile(src)
    d = Dir(a.read("assets/assets.sparsepck"))
    was = {f[0] for f in d.files}
    new = change(d) or {}
    now = {f[0] for f in d.files}
    for p, b in new.items():
        d.files.append([p, 0, len(b), hashlib.md5(b).digest(), 0])
    with zipfile.ZipFile(dst, "w") as o:
        def put(q, b):
            if q.compress_type == zipfile.ZIP_STORED:  # (what is stored as it is, on a multiple of four; a library, of a page)
                to = 16384 if q.filename.endswith(".so") else 4
                at = o.fp.tell() + 30 + len(q.filename.encode()) + 6
                q.extra = struct.pack("<HHH", 0xD935, 2 + -at % to, to) + b"\0" * (-at % to)
            c = READY.get(hashlib.md5(b).digest()) if q.compress_type == zipfile.ZIP_DEFLATED else None
            was_, zipfile._get_compressor = zipfile._get_compressor, (lambda *_: Ready(c)) if c else zipfile._get_compressor
            o.writestr(q, b, compresslevel=9)
            zipfile._get_compressor = was_
        for i in a.infolist():
            n = i.filename
            if n.startswith("META-INF/") and n.rsplit(".", 1)[-1] in ("SF", "RSA", "MF", "EC", "DSA"):
                continue
            p = n[7:] if n.startswith("assets/") else None
            if p in was and p not in now:
                continue
            q = zipfile.ZipInfo(n, i.date_time)
            q.compress_type, q.external_attr = i.compress_type, i.external_attr
            put(q, bytes(d.head[:104]) + d.list() if n == "assets/assets.sparsepck" else other.get(n) or a.read(n))
        for p, b in new.items():
            put(zipfile.ZipInfo("assets/" + p, (2026, 1, 1, 0, 0, 0)), b)


def kept(src):
    """Of an APK made tight, what is packed the old way as it stands there."""
    a, f = zipfile.ZipFile(src), open(src, "rb")
    for i in a.infolist():
        if i.compress_type == zipfile.ZIP_DEFLATED and i.compress_size > 200000:
            f.seek(i.header_offset + 26)
            n, m = struct.unpack("<HH", f.read(4))
            f.seek(n + m, 1)
            READY[hashlib.md5(a.read(i.filename)).digest()] = f.read(i.compress_size)


def told(d):
    return {f[0]: f[3].hex() for f in d.files if heavy(f[0], f[2])}


def first(src, dst, n):
    kept(src)

    def change(d):
        k = told(d)
        json.dump({"n": int(n), "files": k}, open(dst + ".json", "w"))
        print(len(k), "files to keep,", sum(f[2] for f in d.files if f[0] in k) >> 20, "MB")
        return {"packs/datos.json": json.dumps({"n": int(n), "keep": sorted(k)}, separators=(",", ":")).encode()}
    apk(src, dst, change)


def lighter(d, j):
    k = j["files"]
    n = len(d.files)
    d.files = [f for f in d.files if k.get(f[0]) != f[3].hex()]
    print(n - len(d.files), "files left out;", "new and heavy:", [(f[0], f[2] >> 10) for f in d.files if heavy(f[0], f[2])][:40])


def small(src, man, dst):
    j = json.load(open(man))
    def change(d):
        lighter(d, j)
        return {"packs/datos.json": json.dumps({"n": j["n"], "needs": True}).encode()}
    apk(src, dst, change)


# ---- Windows
def inside(f):
    """Where the pack is within an .exe, and how long."""
    f.seek(-12, 2)
    end = f.tell()
    size, magic = struct.unpack("<Q4s", f.read(12))
    assert magic == b"GDPC", "no pack in it"
    return end - size, size


def read_dir(f, at, size):
    f.seek(at)
    h = f.read(104)
    base, dir_ = struct.unpack_from("<QQ", h, 24)
    rel = struct.unpack_from("<I", h, 20)[0] & 2
    f.seek(at + dir_ if rel else dir_)
    rest = f.read(at + size - f.tell()) if dir_ > base else f.read(64 << 20)
    d = Dir(h[:32] + struct.pack("<Q", 104) + h[40:104] + rest)
    d.base = at + base if rel else base
    return d


def pack(f, src, d, new):
    """A pack of these files of another, written where f stands."""
    at = f.tell()
    h = bytearray(d.head)
    f.write(h)
    f.write(b"\0" * (-(f.tell() - at) % 32))
    base = f.tell() - at
    out = []
    for p, o, size, md5, fl in d.files:
        assert not fl & 1, "written in cipher"
        q = f.tell() - at - base
        src.seek(d.base + o)
        left = size
        while left:
            b = src.read(min(left, 8 << 20))
            f.write(b)
            left -= len(b)
        f.write(b"\0" * (-size % 32))
        out.append([p, q, size, md5, fl])
    for p, b in new.items():
        out.append([p, f.tell() - at - base, len(b), hashlib.md5(b).digest(), 0])
        f.write(b + b"\0" * (-len(b) % 32))
    dir_ = f.tell() - at
    e = Dir.__new__(Dir)
    e.files = out
    f.write(e.list())
    end = f.tell()
    struct.pack_into("<IQQ", h, 20, (struct.unpack_from("<I", h, 20)[0] | 2) & ~4, base, dir_)
    f.seek(at)
    f.write(h)
    f.seek(end)
    return end - at


def exe_with(f, src, at, d, new):
    """The program, with this pack at its end in place of the one it had."""
    src.seek(0)
    b = bytearray(src.read(at))
    f.write(b)
    n = pack(f, src, d, new)
    f.write(b"\0" * (-(n + 12) % 8))
    n += -(n + 12) % 8
    f.write(struct.pack("<Q4s", n, b"GDPC"))
    # (Windows' list of what is in the file has it too, under "pck")
    pe, = struct.unpack_from("<I", b, 0x3C)
    many, = struct.unpack_from("<H", b, pe + 6)
    o = pe + 24 + struct.unpack_from("<H", b, pe + 20)[0]
    for i in range(many):
        if b[o + i * 40 : o + i * 40 + 8].rstrip(b"\0") == b"pck":
            f.seek(o + i * 40 + 16)
            f.write(struct.pack("<II", n + 12, at))
    f.seek(0, 2)


def exe(src, dst, datos, n):
    s = open(src, "rb")
    at, size = inside(s)
    d = read_dir(s, at, size)
    k = told(d)
    json.dump({"n": int(n), "files": k}, open(datos + ".json", "w"))
    every = d.files
    d.files = [f for f in every if f[0] in k]
    with open(datos, "w+b") as f:
        print("datos", pack(f, s, d, {"packs/datos.%d.json" % int(n): b"{}"}) >> 20, "MB,", len(d.files), "files")
    d.files = [f for f in every if f[0] not in k]
    with open(dst, "w+b") as f:
        exe_with(f, s, at, d, {"packs/datos.json": json.dumps({"n": int(n), "needs": True}).encode()})
        print("exe", f.tell() >> 20, "MB,", len(d.files), "files")


def exe_small(src, man, dst):
    j = json.load(open(man))
    s = open(src, "rb")
    at, size = inside(s)
    d = read_dir(s, at, size)
    lighter(d, j)
    with open(dst, "w+b") as f:
        exe_with(f, s, at, d, {"packs/datos.json": json.dumps({"n": j["n"], "needs": True}).encode()})
        print("exe", f.tell() >> 20, "MB")


if __name__ == "__main__":
    {"first": first, "tight": tight, "small": small, "exe": exe, "exe-small": exe_small}[sys.argv[1]](*sys.argv[2:])
