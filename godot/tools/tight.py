"""python3 tools/tight.py <project> <part> <parts>      (several parts may run at once)

Every picture and resource of a COPY of the project packed again at zstd's highest level: a tenth less, and what
they hold is the same to the last byte (checked for each). With it the whole game, maps and all, goes in one APK
of under two gigabytes: copy the project, run this, take "maps/*" out of the preset's exclude_filter, export."""
import glob, hashlib, os, re, struct, sys
import zstandard

C = zstandard.ZstdCompressor(level=22, write_content_size=True)
D = zstandard.ZstdDecompressor()
BLOCK = 1 << 18
SIG = b'\xabKTX 20\xbb\r\n\x1a\n'
def again(b):
    """b: a whole .ctex -> the new one, or None"""
    p = b.find(SIG)
    if p < 0 or b.count(SIG) != 1: return None
    n = struct.unpack_from('<I', b, p - 8)[0]
    kind = b[p - 4:p]
    if p - 4 + n != len(b): return None
    k = b[p:]
    vk, ts, w, h, d, lay, faces, levels, scheme = struct.unpack_from('<9I', k, 12)
    if scheme != 2: return None
    dfdo, dfdl, kvo, kvl = struct.unpack_from('<4I', k, 48)
    sgdo, sgdl = struct.unpack_from('<2Q', k, 64)
    if sgdl: return None
    L = max(1, levels)
    idx = [struct.unpack_from('<3Q', k, 80 + 24 * i) for i in range(L)]
    head = min(o for o, _, _ in idx)
    out = bytearray(k[:head])
    for i in range(L - 1, -1, -1): # (smallest first, as they came)
        o, z, raw = idx[i]
        data = zstandard.ZstdDecompressor().decompress(k[o:o + z], max_output_size=raw)
        assert len(data) == raw
        q = C.compress(data)
        if len(q) >= z: q = k[o:o + z]
        assert zstandard.ZstdDecompressor().decompress(q, max_output_size=raw) == data
        struct.pack_into('<3Q', out, 80 + 24 * i, len(out), len(q), raw)
        out += q
    return b[:p - 8] + struct.pack('<I', len(out) + 4) + kind + bytes(out)
def res(b):
    if b[:4] != b'RSCC' or b[-4:] != b'RSCC': return None
    mode, bs, total = struct.unpack_from('<3I', b, 4)
    if mode != 2: return None
    n = total // bs + 1
    sizes = struct.unpack_from('<%dI' % n, b, 16)
    p = 16 + 4 * n; raw = bytearray()
    for i, s in enumerate(sizes):
        want = total % bs if i == n - 1 else bs
        q = D.decompress(b[p:p + s], max_output_size=max(want, 1)) if want else b''
        assert len(q) == want, (len(q), want)
        raw += q; p += s
    assert p == len(b) - 4 and len(raw) == total
    m = total // BLOCK + 1
    parts = [C.compress(bytes(raw[i * BLOCK:(i + 1) * BLOCK])) for i in range(m)]
    assert b''.join(D.decompress(q, max_output_size=BLOCK) for q in parts) == raw
    return b'RSCC' + struct.pack('<3I', 2, BLOCK, total) + struct.pack('<%dI' % m, *map(len, parts)) + b''.join(parts) + b'RSCC'
root, part, parts = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
os.chdir(root)
assert not os.path.exists('.git') and not os.path.exists('../.git'), 'only on a copy'
SINCE = os.path.getmtime('.tight') if os.path.exists('.tight') else 0 # (touch it once all is done: the next time, only what is newer)
fs = [f for g in ('.godot/imported/*.ctex', '.godot/imported/*.ctexarray', '.godot/imported/*.scn', 'maps/**/*.res', 'maps/**/*.scn') for f in glob.glob(g, recursive=True)]
fs = sorted((f for f in fs if os.path.getsize(f) > 20000 and os.path.getmtime(f) > SINCE), key=lambda f: (-os.path.getsize(f), f))[part::parts]
was = now = left = 0
for f in fs:
    b = open(f, 'rb').read()
    r = res(b) if b[:4] == b'RSCC' else again(b)
    was += len(b)
    if not r or len(r) >= len(b):
        now += len(b); left += len(b); continue
    now += len(r)
    open(f + '.t', 'wb').write(r); os.replace(f + '.t', f)
    if f.startswith('.godot/imported/'):
        m = re.sub(r'(\.etc2|\.s3tc)?\.[a-z]+$', '.md5', f)
        t = open(m).read()
        old = re.search(r'dest_md5="([0-9a-f]+)"', t)[1]
        if old == hashlib.md5(b).hexdigest():
            open(m, 'w').write(t.replace(old, hashlib.md5(r).hexdigest()))
        else: print('sum of more than one', f)
print(part, len(fs), was >> 20, '->', now >> 20, 'as they were', left >> 20, flush=True)
