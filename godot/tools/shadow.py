"""Names within a shader's functions that are also those of what the material is given: the engine writes the second
where the first was meant (it does not compile, or, worse, does). shadow.py [folder]"""
import os, re, sys

HERE = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
TYPE = r"(?:mediump |highp |lowp )?(?:float|int|bool|uint|[iu]?vec[234]|mat[234])"


def whole(p, seen):
    if p in seen:
        return ""
    seen.add(p)
    t = re.sub(r"(?<!:)//.*|/\*[\s\S]*?\*/", "", open(p, encoding="utf-8").read())
    return re.sub(r'#include "res://([^"]+)"', lambda m: whole(os.path.join(HERE, m[1]), seen), t)


bad = 0
for r, _, fs in os.walk(os.path.join(HERE, "shaders")):
    for f in fs:
        if not f.endswith(".gdshader"):
            continue
        t = whole(os.path.join(r, f), set())
        given = set(re.findall(r"^\s*(?:instance )?uniform\s+(?:mediump |highp |lowp )?\w+\s+(\w+)", t, re.M))
        own = set()
        body = re.sub(r"\w+\s*\([^(){};]*\)\s*\{", "{", t)  # (what a function is given is told apart)
        for m in re.finditer(r"(?<![\w])" + TYPE + r"\s+(\w+)\s*(?:\[[^\]]*\]\s*)?([=;,])([^;]*)", re.sub(r"^\s*(?:global |instance )?uniform.*|^\s*(?:varying|const).*", "", body, flags=re.M)):
            own.add(m[1])
            deep = 0
            for x in re.finditer(r"[(\[]|[)\]]|,\s*(\w+)\s*=(?!=)", m[2] + m[3]):
                deep += {"(": 1, "[": 1, ")": -1, "]": -1}.get(x[0], 0)
                if x[1] and deep == 0:
                    own.add(x[1])
        if given & own:
            bad += 1
            print(os.path.relpath(os.path.join(r, f), HERE), sorted(given & own))
print(bad, "with names twice")
sys.exit(bad > 0)
