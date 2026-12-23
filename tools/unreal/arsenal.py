"""Adds the solved guns to the arsenal:  python tools/unreal/arsenal.py <weapons.json the solver wrote>

The solver is the web version's (tools/export-guns.cjs, on the bare guns guns.py --solver wrote). Here goes
what it knows nothing of: how the mods say each gun kicks (their blueprints' own numbers) and its finishes.
"""
import json, os, sys
P = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "godot", "data", "weapons.json")

# rc: pattern: each shot's climb and its drift (degrees, over and over); first: what the first shot of a
# burst keeps of it; rest: seconds without firing until the next is a first one; random: how much of it is chance;
# heap: how the gun rides up in the hands while it goes on firing (turn, push back, what the sight leaves of it, how fast it settles)
SAG = {"pattern": [[2.25, -0.35], [2.35, 0.35], [2.75, -0.35], [2.75, 0.35]], "first": 0.45, "rest": 0.12, "random": 0.25, "back": 2.5,
       "heap": {"turn": -2.0, "push": 4.0, "ads": 0.25, "damp": 2.0, "over": 10}}
MORE = {
    "p2011": {"speed": 253, "rc": {"pattern": [[3, -0.5], [2.75, 0.5], [3, -0.5], [3.23, 0.5]], "first": 1.0, "rest": 0.1, "random": 0.12, "back": 2.5, "heap": {"turn": -15.0, "push": 0.0, "ads": 1.25, "damp": 1.5, "over": 5}}},
    "ak105": {"speed": 905, "rc": SAG},
    # (meshes only: the two M4 came with no numbers of their own; the pattern is the AK's, tamer)
    "l119a2": {"speed": 890, "rc": {**SAG, "pattern": [[2.1, -0.3], [2.2, 0.25], [2.45, -0.3], [2.45, 0.35]], "random": 0.22}, "finishes": [["black", "Negro"], ["green", "Verde"], ["tan", "Arena"]]},
    "urgi": {"speed": 905, "rc": {**SAG, "pattern": [[2.1, 0.3], [2.2, -0.2], [2.4, 0.3], [2.4, -0.3]], "random": 0.2}},
}
AFTER = {"l119a2": "m4a1", "urgi": "l119a2", "ak105": "rifle1", "p2011": "tti"}
new = json.load(open(sys.argv[1]))["weapons"]
d = json.load(open(P))
for id, more in MORE.items():
    w = new[id]
    for k in ("slapAR", "boltHandle"):
        w["def"].pop(k, None)
    w["def"].update(more)
    d["weapons"][id] = w
    if id not in d["order"]:
        d["order"].insert(d["order"].index(AFTER[id]) + 1, id)
json.dump(d, open(P, "w"), separators=(",", ":"))
print(d["order"])
