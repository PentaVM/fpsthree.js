#!/usr/bin/env python3
"""What a phone's card takes from one shader, asked of every shader of the game.

The engine refuses, when it loads it, a shader that sends more from its corners to its pixels than the card allows
(15 of the engine's own and the shader's; PowerVR and older Mali and Adreno give 24 to 31), and draws a plain white
thing in its place. No desktop card shows it: the blood of the yard was white squares on a phone and blood here.
    python3 tools/limits.py [folder]        (1 when any is past it)"""
import glob, os, re, sys
MOST, MAPS = 9, 16  # (the crowd's nine are known to be drawn by a phone that refused fourteen)
os.chdir(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))

def text(p):
    s = re.sub(r'/\*.*?\*/', '', open(p, encoding='utf-8').read(), flags=re.S)
    s = re.sub(r'(?<!:)//.*', '', s)
    return re.sub(r'#include\s+"([^"]+)"', lambda m: text(m[1].replace('res://', '')), s)

bad, worst = 0, []
for p in sorted(glob.glob('shaders/**/*.gdshader', recursive=True)):
    s = text(p)
    n = sum(int(m[3] or 1) * {'mat3': 3, 'mat4': 4, 'mat2': 2}.get(m[1], 1) for m in
            re.finditer(r'\bvarying\s+(?:flat\s+|smooth\s+)?(?:lowp\s+|mediump\s+|highp\s+)?(\w+)\s+(\w+)\s*(?:\[(\d+)\])?', s))
    k = len(re.findall(r'\buniform\s+(?:lowp\s+|mediump\s+|highp\s+)?u?i?sampler', s))
    worst.append((n, k, p))
    if n > MOST or k > MAPS:
        bad += 1
        print(f'too much for a phone: {p}: {n} of {MOST} from corner to pixel, {k} of {MAPS} pictures')
print('limits:', len(worst), 'shaders, the most is', max(worst)[0], 'from corner to pixel,', max(w[1] for w in worst), 'pictures;', bad, 'past it')
sys.exit(bad > 0)
