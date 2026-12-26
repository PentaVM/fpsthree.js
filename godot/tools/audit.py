"""A build made for the audit (scripts/audit.gd): each function of the game, told by a line of its own at its start.

  audit.py mark <project> <version>     put them in, turn the audit on (its autoload, the card's own clock)
  audit.py clean <project> <the code as it was>   the scripts as they were

To be used on a copy of the project, never on the code itself.
"""
import json
import os
import re
import shutil
import sys

LINE = "var __s{0}: RefCounted = Audit.Span.new({0}) if Audit.deep else null"  # (a name of its own: one may be within another)
APART = {"audit.gd", "checks.gd"}


def bare(s):
    """A line without its strings and what is said of it."""
    s = re.sub(r'"(\\.|[^"\\])*"', '""', s)
    return s.split("#")[0].rstrip()


def opens(code):
    """Whether what the line ends with is the start of a function without a name (and not a condition with one in it)."""
    at = [m.end() for m in re.finditer(r"\bfunc\s*\(", code)]
    if not at:
        return False
    i = at[-1]
    deep = 1
    while i < len(code) and deep:
        deep += {"(": 1, ")": -1}.get(code[i], 0)
        i += 1
    return re.fullmatch(r"\s*(->\s*[\w.\[\], ]+)?\s*:", code[i:]) is not None


def mark(text, name, names):
    out = []
    lines = text.split("\n")
    within = [(-1, "")]  # classes and functions around, by how far in they are
    i = 0
    while i < len(lines):
        s = lines[i]
        out.append(s)
        code = bare(s)
        deep = len(s) - len(s.lstrip("\t"))
        if code.strip():
            while within[-1][0] >= deep:
                within.pop()
        c = re.match(r"\t*class (\w+)", code)
        if c:
            within.append((deep, c[1]))
        f = re.match(r"\t*(?:static )?func (\w+)\(.*:$", code)
        lam = not f and opens(code)
        if f or lam:
            # its body, and whether it waits for anything (its end is not that of its work then)
            j = i + 1
            body = []
            into = next((x[: len(x) - len(x.lstrip("\t"))] for x in lines[i + 1 :] if bare(x).strip()), "")
            while j < len(lines) and (not lines[j].strip() or len(lines[j]) - len(lines[j].lstrip("\t")) > deep):
                body.append(bare(lines[j]))
                j += 1
            if any(b.strip() for b in body) and not any(re.search(r"\bawait\b", b) for b in body):
                around = ".".join(w for d, w in within if d >= 0 and w)
                called = ("%s.%s" % (around, f[1]) if around else f[1]) if f else "λ%d" % (i + 1) + (" en " + around if around else "")
                out.append(into + LINE.format(len(names)))
                names.append("%s:%s" % (name.removesuffix(".gd"), called))
            if f:
                within.append((deep, f[1]))
        i += 1
    return "\n".join(out)


def main():
    what, to = sys.argv[1:3]
    scripts = os.path.join(to, "scripts")
    if what == "clean":
        for f in os.listdir(scripts):
            if f.endswith(".gd"):
                a = os.path.join(sys.argv[3], "scripts", f)
                if os.path.exists(a):
                    os.remove(os.path.join(scripts, f))
                    shutil.copy(a, os.path.join(scripts, f))
        j = os.path.join(to, "data", "audit.json")
        if os.path.exists(j):
            os.remove(j)
        os.remove(os.path.join(to, "project.godot"))
        shutil.copy(os.path.join(sys.argv[3], "project.godot"), os.path.join(to, "project.godot"))
        return
    names = []
    for f in sorted(os.listdir(scripts)):
        if not f.endswith(".gd") or f in APART:
            continue
        p = os.path.join(scripts, f)
        text = open(p, encoding="utf-8").read()
        if "Audit.Span" in text:
            sys.exit(f + " is marked already")
        text = mark(text, f, names)
        os.remove(p)  # (it may be one file under two names)
        open(p, "w", encoding="utf-8").write(text)
    os.makedirs(os.path.join(to, "data"), exist_ok=True)
    json.dump(names, open(os.path.join(to, "data", "audit.json"), "w", encoding="utf-8"), ensure_ascii=False)
    p = os.path.join(to, "project.godot")
    text = open(p, encoding="utf-8").read()
    if "[autoload]" in text:
        sys.exit("there is an autoload already")
    text = text.rstrip("\n") + '\n\n[autoload]\nAuditor="*res://scripts/audit.gd"\n\n[debug]\nsettings/stdout/print_gpu_profile=true\n'
    if len(sys.argv) > 3:
        text = text.replace("[application]\n", '[application]\nconfig/version="%s"\n' % sys.argv[3], 1)
    os.remove(p)
    open(p, "w", encoding="utf-8").write(text)
    print(len(names), "functions marked")


main()
