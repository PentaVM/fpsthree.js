"""python3 tools/trim.py maps/forest maps/hospital ...

What no eye can tell and no packing can shorten, taken out of a map's files: the last bit of nine of each colour of its
sheets of light (under half of a hundredth, on what is a sum of rays) and the digits of its air and collisions past a
thousandth. A tenth to two thirds off. Twice does no harm."""
import glob, os, struct, sys
import numpy as np, zstandard

BLOCK = 1 << 22  # (the engine's own blocks are of 256 KB: in larger ones what repeats is found again)


def unpack(b):
    assert b[:4] == b"RSCC"
    mode, block, size = struct.unpack_from("<3I", b, 4)
    assert mode == 2
    n = size // block + 1
    each = struct.unpack_from("<%dI" % n, b, 16)
    p, out, d = 16 + 4 * n, [], zstandard.ZstdDecompressor()
    for i, s in enumerate(each):
        if i < n - 1 or size % block:
            out.append(d.decompress(b[p : p + s], max_output_size=block))
        p += s
    return bytearray(b"".join(out))


def pack(raw, block=BLOCK):
    parts = [zstandard.ZstdCompressor(level=19).compress(bytes(raw[i * block : (i + 1) * block])) for i in range(len(raw) // block + 1)]
    return b"RSCC" + struct.pack("<3I", 2, block, len(raw)) + struct.pack("<%dI" % len(parts), *map(len, parts)) + b"".join(parts) + b"RSCC"


def arrays(raw, kind, item, most, least=0.0):
    """Where the packed arrays of a kind are in a resource (format 6: kind, how many, what)."""
    p = 0
    mark = struct.pack("<I", kind)
    while True:
        p = raw.find(mark, p)
        if p < 0:
            return
        n, = struct.unpack_from("<I", raw, p + 4) if p + 8 <= len(raw) else (0,)
        if 60 <= n and p + 8 + n * item <= len(raw):
            f = np.frombuffer(raw, "<f4", n * item // 4, p + 8)
            if np.isfinite(f).all() and least <= abs(f).max() <= most and (abs(f) < 1e-30).sum() == (f == 0).sum():
                yield f
                p += 8 + n * item
                continue
        p += 1


def sheet(raw):
    p = 0
    while True:
        p = raw.find(struct.pack("<I", 31), p)  # (PackedByteArray)
        assert p > 0, "no picture in it"
        n, = struct.unpack_from("<I", raw, p + 4)
        if len(raw) * 0.9 < n <= len(raw) - p - 8:
            break
        p += 1
    v = np.frombuffer(raw, "<u4", n // 4, p + 8)
    out = v & 0xF8000000
    turn = np.arange(len(v), dtype="<u4") & 1
    for s in (0, 9, 18):
        m = (v >> s) & 511
        out |= (np.minimum(m + (m & turn), 511) & 510) << s  # (up or down by turns: no darker for it; and the most stays the most: past it there is nothing, a colour gone and a green or purple spot on the wall)
    v[:] = out


def digits(raw):
    """Eleven bits of what follows the point are more than the rays of the air's light are worth."""
    was = 0
    for f in arrays(raw, 36, 16, 1e6):  # (PackedColorArray)
        v = f.view("<u4")
        v[:] = (v + 0x800) & 0xFFFFF000
        was += f.nbytes
    for f in arrays(raw, 35, 12, 1e4):  # (PackedVector3Array: collisions, ways, and light too: what is small keeps its own)
        step = np.exp2(np.minimum(np.floor(np.log2(np.maximum(abs(f), 1e-30))) - 11, -10))
        f[:] = np.round(f / step) * step + 0.0
        was += f.nbytes
    return was


for d in sys.argv[1:]:
    was = now = 0
    for f in sorted(glob.glob(d + "/*rgb_*.res") + glob.glob(d + "/day.res") + glob.glob(d + "/map.scn")):
        b = open(f, "rb").read()
        raw = unpack(b)
        said = ""
        if "rgb_" in f:
            sheet(raw)
        else:
            said = "%d MB of numbers" % (digits(raw) >> 20)
        c = pack(raw)
        was += len(b)
        now += len(c)
        if said:
            print(f, len(b) >> 10, "->", len(c) >> 10, "KB", said)
        if len(c) < len(b):
            open(f + ".t", "wb").write(c)
            os.replace(f + ".t", f)
    print(d, was >> 20, "->", now >> 20, "MB")
