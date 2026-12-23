"""The maps and guns that are not in the repository, as files of their own for scripts/packs.gd.
python3 tools/packs.py <godot> <folder to leave them in> [what...]     from the project's folder, once imported

Each comes in as many parts as it takes for none to pass MOST; a part is told by an empty file inside it."""
import glob, os, re, subprocess, sys

MOST = 460 << 20
WHAT = {
    'hospital': ('hospital', ['maps/hospital/**']),
    'forest': ('bosque', ['maps/forest/**']),
    'armas': ('armas', ['assets/guns/tex/**', 'assets/guns/mods/**'] + ['assets/guns/%s.glb' % g for g in ('ak105', 'l119a2', 'p2011', 'urgi')]),
}
PRESET = '''
[preset.%d]

name="%s"
platform="Windows Desktop"
runnable=false
dedicated_server=false
custom_features=""
export_filter="resources"
export_files=PackedStringArray(%s)
include_filter="%s"
exclude_filter="%s"
export_path=""
encryption_include_filters=""
encryption_exclude_filters=""
encrypt_pck=false
encrypt_directory=false

[preset.%d.options]

custom_template/debug=""
custom_template/release=""
binary_format/embed_pck=false
binary_format/architecture="x86_64"
shader_baker/enabled=false
'''


def weight(f):
    if not os.path.exists(f + '.import'):
        return os.path.getsize(f)
    return sum(os.path.getsize(i) for i in set(re.findall(r'"res://(\.godot/imported/[^"]+)"', open(f + '.import').read())) if os.path.exists(i))


def parts(globs):
    files = sorted({f for g in globs for f in glob.glob(g, recursive=True) if os.path.isfile(f) and not f.endswith(('.import', '.uid', '.json', '.md'))})
    size = {f: weight(f) for f in files}
    n = -(-sum(size.values()) // MOST)
    bins = [[0, []] for _ in range(n)]
    for f in sorted(files, key=lambda f: -size[f]):
        b = min(bins, key=lambda b: b[0])
        b[0] += size[f]
        b[1].append(f)
    return [sorted(b[1]) for b in bins]


def main():
    godot, out, *some = sys.argv[1:]
    out = os.path.abspath(out)
    cfg = open('export_presets.cfg').read()
    at = len(re.findall(r'^\[preset\.\d+\]', cfg, re.M))
    os.makedirs('packs', exist_ok=True)
    made, text = [], cfg
    try:
        for what in some or WHAT:
            called, globs = WHAT[what]
            ps = parts(globs)
            for i, fs in enumerate(ps, 1):
                mark = 'packs/%s.%dof%d.json' % (what, i, len(ps))
                open(mark, 'w').write('{}')
                name = 'operacion-tifon-' + called + ('-%dde%d' % (i, len(ps)) if len(ps) > 1 else '') + '.pck'
                # (what one of its files needs comes along by itself: not if it is in another part)
                others = [f for j, o in enumerate(ps, 1) if j != i for f in o]
                text += PRESET % (at, name, ', '.join('"res://%s"' % f for f in fs), mark, ','.join(['tools/*'] + others), at)
                made.append((name, len(fs)))
                at += 1
        open('export_presets.cfg', 'w').write(text)
        for name, n in made:
            log = subprocess.run([godot, '--headless', '--path', '.', '--export-pack', name, os.path.join(out, name)], capture_output=True, text=True)
            bad = [l for l in (log.stdout + log.stderr).splitlines() if 'ERROR' in l]
            print(name, n, 'files', os.path.getsize(os.path.join(out, name)) >> 20, 'MiB', *bad[:3])
    finally:
        open('export_presets.cfg', 'w').write(cfg)
        for f in glob.glob('packs/*of*.json'):
            os.remove(f)
        os.rmdir('packs')


main()
