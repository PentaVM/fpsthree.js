class_name Progress
extends RefCounted
## Challenges and what they unlock (challenges.js), and the best of every game (records.js),
## kept in user://progreso.json.

const PATH := "user://progreso.json"
const CAMOS := {
	"none": {"name": "Pavonado (de serie)", "cols": [], "metal": 0.0},
	"storm": {"name": "Tormenta", "cols": [0x8a8d90, 0x55585b, 0x26282a], "metal": 0.0},
	"rust": {"name": "Óxido", "cols": [0x8a4a2a, 0xb07040, 0x3a2414], "metal": 0.0},
	"navy": {"name": "Naval", "cols": [0x3a5a80, 0x7090b8, 0x1c2840], "metal": 0.0},
	"sand": {"name": "Arena", "cols": [0xd0b88e, 0x9a8460, 0x6a5a40], "metal": 0.0},
	"typhoon": {"name": "Tifón", "cols": [0x8a1c1c, 0x1a1a1a, 0xc04a34], "metal": 0.0},
	"gold": {"name": "Oro", "cols": [0xc9a13b, 0xe3c56a, 0x8d6d22], "metal": 0.85},
}
const RETICLES := {"cross": "Cruz (de serie)", "dot": "Punto", "ring": "Círculo", "fine": "Cruz fina", "chevron": "Ángulos"}
const CHALLENGES := [
	{"id": "kills25", "name": "Primeras bajas", "text": "Abate 25 enemigos", "stat": "kills", "n": 25, "reward": ["camo", "storm"]},
	{"id": "heads15", "name": "Ojo de halcón", "text": "15 bajas de un tiro a la cabeza", "stat": "headshots", "n": 15, "reward": ["reticle", "dot"]},
	{"id": "nades5", "name": "Granadero", "text": "5 bajas con granada", "stat": "nadeKills", "n": 5, "reward": ["camo", "rust"]},
	{"id": "wall3", "name": "Atravesador", "text": "3 bajas a través de un contenedor", "stat": "wallbangs", "n": 3, "reward": ["camo", "navy"]},
	{"id": "lights3", "name": "Apagón", "text": "Apaga 3 reflectores a tiros", "stat": "lightsOut", "n": 3, "reward": ["reticle", "ring"]},
	{"id": "slide3", "name": "En plancha", "text": "3 bajas deslizándote", "stat": "slideKills", "n": 3, "reward": ["camo", "sand"]},
	{"id": "wave5", "name": "Superviviente", "text": "Llega a la oleada 5 en una partida", "stat": "wave", "n": 5, "reward": ["camo", "typhoon"]},
	{"id": "acc", "name": "Tirador", "text": "Termina una partida con 10+ bajas y 45 % de precisión", "stat": "accGames", "n": 1, "reward": ["reticle", "fine"]},
	{"id": "doors", "name": "A cubierto", "text": "Abate a 5 enemigos desde dentro de un contenedor", "stat": "boxKills", "n": 5, "reward": ["reticle", "chevron"]},
	{"id": "kills150", "name": "Leyenda del puerto", "text": "Abate 150 enemigos", "stat": "kills", "n": 150, "reward": ["camo", "gold"]},
]
static var P := {"stats": {}, "done": [], "best": {}}

static func boot() -> void:
	var d: Variant = Settings.read_json(PATH) if Settings.kept else null
	if d is Dictionary:
		for k in P:
			if typeof(d.get(k)) == typeof(P[k]):
				P[k] = d[k]

static func _keep() -> void:
	Settings.write_json(PATH, P)

static func _check() -> Array:
	var won := []
	for c in CHALLENGES:
		if not P["done"].has(c["id"]) and float(P["stats"].get(c["stat"], 0)) >= c["n"]:
			P["done"].append(c["id"])
			won.append(c)
	_keep()
	return won

## Over every game. Returns the challenges this completed.
static func add(stat: String, n := 1) -> Array:
	P["stats"][stat] = int(P["stats"].get(stat, 0)) + n
	return _check()

static func best(stat: String, x: int) -> Array:
	if x <= int(P["stats"].get(stat, 0)):
		return []
	P["stats"][stat] = x
	return _check()

static func of(c: Dictionary) -> Array: # [have, n, done]
	return [mini(c["n"], int(P["stats"].get(c["stat"], 0))), c["n"], P["done"].has(c["id"])]

static func unlocked(kind: String, id: String) -> bool:
	if id == "none" or id == "cross":
		return true
	for c in CHALLENGES:
		if P["done"].has(c["id"]) and c["reward"][0] == kind and c["reward"][1] == id:
			return true
	return false

static func reward_name(c: Dictionary) -> String:
	return "Camuflaje " + CAMOS[c["reward"][1]]["name"] if c["reward"][0] == "camo" else "Retícula " + RETICLES[c["reward"][1]]

## The end of a game: { game, best, beat, games }.
static func save_game(g: Dictionary) -> Dictionary:
	var b: Dictionary = P["best"]
	var way: String = "round" if g.has("round") else "wave"
	var now := {way: g[way], "kills": g["kills"], "headshots": g["headshots"], "time": roundi(g["time"])}
	if g["shots"] >= 30:
		now["acc"] = roundi(float(g["hits"]) / g["shots"] * 100.0)
	var first := not b.has("games")
	var beat := {}
	for k in now:
		if not b.has(k) or now[k] > b[k]:
			if not first and now[k] > 0:
				beat[k] = true
			b[k] = now[k]
	b["games"] = int(b.get("games", 0)) + 1
	_keep()
	return {"game": now, "best": b, "beat": beat}
