class_name Mounts
extends RefCounted
## What each gun wears, as the player builds it in the arsenal: a sight and where along the rail
## it stands, what is on the muzzle, a foregrip, a laser or a light. Kept in the settings
## ("fit": { gun: { sight, at, up, alt, muzzle, grip, side, stock ... } }), what differs from how it came and no more.
## Where each thing goes on each gun was measured on its mesh (tools/mounts.py, data/mounts.json);
## the things themselves are in assets/guns/parts.glb (tools/parts.py), on the AR-15, and in files of
## their own (assets/guns/mods, data/mods.json: ../tools/unreal/mods.py), loaded once worn.

const SLOTS := ["sight", "muzzle", "grip", "side", "stock", "pistol", "mag", "well", "finish"]
const SLOT_NAMES := {"sight": "Mira", "muzzle": "Boca", "grip": "Delante", "side": "Lateral", "stock": "Culata", "pistol": "Pistolete", "mag": "Cargador", "well": "Brocal", "finish": "Acabado"}

const LINE := 0.037 # every sight looks this far over the rail it stands on
const FOOT := {"micro": 0.018, "tube": 0.022, "holo": 0.032, "scope": 0.04} # half of what each takes of it
const NEAR := {"micro": 0.05, "tube": 0.02, "holo": 0.0, "scope": 0.0} # the smaller its window, the nearer the eye by itself
const FOV := 46.0 # through anything but a telescope
const FOV_SCOPE := 34.0
const HEARD := 90.0 # m at which a shot is heard; and with a suppressor
const QUIET := 45.0
# the AR-15's riflescope, by the middle of its foot, and its eyepiece and objective from there
const SCOPE_FOOT := Vector3(0.0, 0.0318, -0.022)
# its holographic sight came at three quarters of its true size
const HOLO_FOOT := Vector3(-0.00045, 0.0318, -0.3642)
const HOLO_SIZE := 1.3
const HOLO_GLASS := Vector3(-0.0004, 0.0592, -0.3521) # its window, toward the eye, in the model as it came
const HOLO_WINDOW := Vector2(0.0230, 0.0206)
const BARREL := Vector3(0, 0, -0.5) # where the AR-15's comes out of its handguard
# the middle of the AK's upright grip, under its rail: the hands' solver closed the left one on it
const AK_GRIP := Vector3(0.0, 0.0, -0.270)

# where another stock goes, from where the AK-105 has it: on an AR's own tube, without the AK's
const STOCKS := {"ak105": Vector3.ZERO, "l119a2": Vector3(0, 0.0013, -0.057), "urgi": Vector3(0, 0.0021, -0.059)}
# where a muzzle device screws on, once the gun's own is off; on the rest it goes over what they have
const THREADS := {"ar15": Vector3(0, 0, -0.497), "ak105": Vector3(0, 0.0035, -0.4249), "urgi": Vector3(0, -0.0016, -0.4716)}
const OVER := 0.026
const LOW := {"ak105": [-0.14, 0.0471]} # from there on back its rail runs lower: [z, y]
const OWN_BRAKE := {"ak105": 0.88} # (what its own does: gone with it)
const ASIDE := -1.95 # a magnifier swung out of the way, about its hinge

static var M := {}
static var X := {}
static var _built := {}
static var _worth := {}
static var _tpl := {}

static func boot() -> void:
	if M.is_empty():
		M = JSON.parse_string(FileAccess.get_file_as_string("res://data/mounts.json"))
		X = JSON.parse_string(FileAccess.get_file_as_string("res://data/mods.json"))
		Packs.gather()
		var whole := Packs.guns()
		for s: String in X: # (only what is here)
			for n: String in X[s].keys():
				if not whole or not ResourceLoader.exists("res://assets/guns/mods/%s.glb" % n):
					X[s].erase(n)

## What is known of the thing it wears there, if it came from a file of its own.
static func mod(f: Dictionary, slot: String) -> Dictionary:
	return X[slot].get(f[slot], {}) if X.has(slot) else {}

static func _some(slot: String, may := Callable()) -> Array:
	var o := []
	for n: String in X[slot]:
		if not may.is_valid() or may.call(X[slot][n]):
			o.append([n, X[slot][n]["name"]])
	return o

# ---------------------------------------------------------------- what may be put on it
static func choices(id: String, slot: String) -> Array:
	boot()
	var m: Dictionary = M[id]
	var d := Weapons.def(id)
	var o := []
	match slot:
		"sight":
			var sc: Variant = d.get("scope")
			var own := "Miras de hierro"
			if id == "ar15":
				own = "Telescópica 3,6×"
			elif sc:
				own = "Visor de %s aumentos" % str(sc["mag"]).replace(".0", "").replace(".", ",")
			elif m["own"] == "dot":
				own = "Punto rojo de fábrica"
			o.append(["own", own])
			if m.has("top"):
				if m.has("iron"):
					o.append(["iron", "Miras de hierro abatibles"])
				o += [["micro", "Punto rojo mini"], ["tube", "Punto rojo de tubo"], ["holo", "Holográfica"]]
				if id != "ar15" and d["kind"] != "shotgun":
					o.append(["scope", "Telescópica 3,6×"])
				# (a sight may reach a little past its rail; nothing that magnifies on a shotgun)
				var room: float = float(m["top"]["z"][1]) - float(m["top"]["z"][0]) + 0.075
				o += _some("sight", func(x: Dictionary) -> bool: return float(x["long"]) <= room and not (d["kind"] == "shotgun" and x.has("mag")))
			elif m.has("micro"):
				o.append(["micro", "Punto rojo mini"])
		"muzzle":
			if id == "ar15":
				o = [["own", "Silenciador"], ["none", "Sin silenciador"]]
			else:
				o.append(["own", "Sin silenciador"])
				if m.has("muzzle"):
					o.append(["supp", "Silenciador"])
			if id == "ar15" or m.get("muzzle", {}).get("part", "") == "supp":
				o += _some("muzzle")
		"grip":
			o.append(["own", "Sin empuñadura"])
			if m.has("under"):
				o.append(["vert", "Empuñadura vertical"])
				o += _some("grip", func(x: Dictionary) -> bool: return x.has("hold") or not m["under"]["pump"])
		"side":
			o.append(["own", "Nada"])
			if m.has("side") or m.has("unit"):
				o += [["laser", "Láser rojo"], ["light", "Linterna"]]
			if m.has("side"):
				o += _some("side")
		"stock":
			o.append(["own", "De fábrica"])
			if STOCKS.has(id):
				o += _some("stock", func(x: Dictionary) -> bool: return id == "ak105" or x.has("ar"))
		"finish":
			o.append(["own", "De fábrica" if not d.has("finishes") else String(d["finishes"][0][1])])
			for c: Array in d.get("finishes", []).slice(1):
				o.append([c[0], c[1]])
		_: # (pistol, mag, well: made for that one)
			o.append(["own", "Ninguno" if slot == "well" else "De fábrica" if slot == "pistol" else "De fábrica · %d" % int(d["mag"])])
			if id == "ak105":
				o += _some(slot)
	return o

## How it is built now: { sight, at (0 near the eye .. 1 far; -1 where it stands by itself), up (its magnifier
## before the eye, or the scope and not the dot on top of it), alt (the other sight), muzzle, grip, side ... }.
static func build(id: String) -> Dictionary:
	if _built.has(id):
		return _built[id]
	var kept: Variant = (Settings.v.get("fit", {}) as Dictionary).get(id, {})
	var w: Dictionary = kept if kept is Dictionary else {}
	var o := {}
	boot()
	for s: String in SLOTS:
		var may := choices(id, s).map(func(c: Array) -> String: return c[0])
		var x := str(w.get(s, "own"))
		o[s] = x if x in may else "own"
	var at: Variant = w.get("at", -1.0)
	o["up"] = bool(w.get("up", true)) or not mod(o, "sight").has("mag")
	o["at"] = clampf(at, 0.0, 1.0) if (at is float or at is int) and at >= 0.0 else -1.0
	var alt := str(w.get("alt", ""))
	var others := choices(id, "sight").map(func(c: Array) -> String: return c[0]).filter(func(c: String) -> bool: return c != o["sight"])
	o["alt"] = alt if alt in others else ("own" if o["sight"] != "own" else ("holo" if "holo" in others and id == "ar15" else ("micro" if "micro" in others else (others[0] if others.size() > 0 else "own"))))
	if o["sight"] == "own" and o["muzzle"] == "supp" and hides(id):
		o["sight"] = "micro"
	_built[id] = o
	return o

## Would a suppressor stand before its own iron sights?
static func hides(id: String) -> bool:
	boot()
	return M[id].get("muzzle", {}).get("blocks", false)

static func put(id: String, slot: String, x: Variant) -> void:
	var was := build(id)
	if typeof(was[slot]) == typeof(x) and was[slot] == x:
		return
	var all: Dictionary = (Settings.v["fit"] as Dictionary).duplicate(true)
	var w: Dictionary = all.get(id, {}) if all.get(id, {}) is Dictionary else {}
	w[slot] = x
	if slot == "sight":
		w["alt"] = was["sight"]
		w.erase("at")
		w.erase("up")
		if x == "own" and was["muzzle"] == "supp" and hides(id):
			w["muzzle"] = "own"
	elif slot == "muzzle" and x == "supp" and hides(id) and was["sight"] == "own":
		w["sight"] = "micro"
		w["alt"] = "own"
	all[id] = w
	Settings.put("fit", all)

static func strip(id: String) -> void:
	var all: Dictionary = (Settings.v["fit"] as Dictionary).duplicate(true)
	all.erase(id)
	Settings.put("fit", all)

## The other sight (the one it wore before this one); one with a magnifier swings that aside, or back.
static func flip(id: String) -> bool:
	if mod(build(id), "sight").has("mag"):
		put(id, "up", not build(id)["up"])
		return true
	if choices(id, "sight").size() < 2:
		return false
	put(id, "sight", build(id)["alt"])
	return true

static func changed() -> void:
	_built.clear()
	_worth.clear()

static func name_of(id: String, slot: String) -> String:
	for c: Array in choices(id, slot):
		if c[0] == build(id)[slot]:
			return c[1]
	return ""

## What the thing on its side sends out: "", "laser", "light", "both".
static func shines(f: Dictionary) -> String:
	return "" if f["side"] == "own" else mod(f, "side").get("kind", f["side"])

## The sight, and what is made of its magnifier.
static func sight_name(id: String) -> String:
	var f := build(id)
	var x := mod(f, "sight")
	var n := name_of(id, "sight")
	if x.has("mag") and not f["up"]:
		n += " · punto" if x.has("top") else " · aumento apartado"
	return n

static func quiet(id: String) -> bool:
	var f := build(id)
	return f["muzzle"] == ("own" if id == "ar15" else "supp") or mod(f, "muzzle").has("quiet")

## Rounds in its magazine.
static func rounds(id: String) -> int:
	return int(mod(build(id), "mag").get("n", Weapons.def(id)["mag"]))

## What it does to the shooting: recoil and hip fire (times), how far it is heard (m).
static func worth(id: String) -> Dictionary:
	if _worth.has(id):
		return _worth[id]
	var f := build(id)
	var recoil := 1.0
	var hip := 1.0
	if not mod(f, "muzzle").is_empty():
		recoil = 1.0 / float(OWN_BRAKE.get(id, 1.0))
	elif id == "ar15":
		recoil = 1.0 if quiet(id) else 1.1
	elif quiet(id):
		recoil = 0.9
	for s in ["muzzle", "stock"]:
		recoil *= float(mod(f, s).get("recoil", 1.0))
		hip *= float(mod(f, s).get("hip", 1.0))
	if not mod(f, "grip").is_empty() and not mod(f, "grip").has("hold"): # (a stop for the hand)
		recoil *= 0.93
		hip *= 0.95
	elif f["grip"] != "own":
		recoil *= 0.85
		hip *= 0.92
	if f["side"] == "laser" or mod(f, "side").get("kind", "") == "both":
		hip *= 0.65
	_worth[id] = {"recoil": recoil, "hip": hip, "heard": QUIET if quiet(id) else HEARD}
	return _worth[id]

# ---------------------------------------------------------------- where it stands
static func _tilt(k: float) -> Basis:
	return Basis(Vector3.RIGHT, -atan(k)) # (a line that falls ahead, y growing with z)

static func _rail(id: String, z: float, sight := "") -> Transform3D:
	var t: Dictionary = M[id]["top"]
	var y: float = t["y"]
	if sight != "" and LOW.has(id) and z - _foot(sight) > LOW[id][0] - 0.012: # (all of it on that)
		y = LOW[id][1]
	return Transform3D(_tilt(t["slope"]), Vector3(0, y + float(t["slope"]) * (z - float(t["at"])), z))

## Does the unit it wears stand on the rail ahead of the sight, out of its line? (else on the gun's side)
static func over(id: String, f: Dictionary) -> bool:
	var u := mod(f, "side")
	var m: Dictionary = M[id]
	if u.is_empty() or u.has("flank") or not m.has("top") or m.has("rail"):
		return false
	var t: Dictionary = m["top"]
	if float(t["z"][1]) - float(t["z"][0]) < 0.24:
		return false
	var high := LINE
	if f["sight"] == "own":
		var k: Dictionary = Weapons.data[id]
		high = INF if k["ar"] or k["scopeEye"] else -(k["aim"]["pos"] as Vector3).y / float(k["scale"]) - float(t["y"])
	elif not mod(f, "sight").is_empty():
		high = mod(f, "sight")["line"]
	return high > float(u["top"]) + 0.002

static func _foot(sight: String) -> float:
	return FOOT[sight] if FOOT.has(sight) else float(X["sight"][sight]["long"]) * 0.5

## The stretch a sight may be moved along: [near the eye, far from it, where it stands by itself].
static func span(id: String, sight: String) -> Array:
	var m: Dictionary = M[id]
	if sight == "own":
		if m.has("move"):
			return [m["move"][1], m["move"][0], 0.0]
		return []
	if not m.has("top") or not (FOOT.has(sight) or X["sight"].has(sight)):
		return []
	var t: Dictionary = m["top"]
	var near: float = float(t["z"][1]) + 0.02 - _foot(sight)
	var far: float = float(t["z"][0]) - 0.02 + _foot(sight) + (0.13 if over(id, build(id)) else 0.0)
	if near < far:
		near = (near + far) * 0.5
		far = near
	return [near, far, clampf(float(t["at"]) + NEAR.get(sight, 0.0), far, near)]

## Where it is along that (z in the gun's own space; an own sight's: how far from its place).
static func place(id: String, f: Dictionary) -> float:
	var s := span(id, f["sight"])
	if s.is_empty():
		return 0.0
	return s[2] if f["at"] < 0.0 else lerpf(s[0], s[1], f["at"])

static func at_now(id: String) -> float:
	var f := build(id)
	var s := span(id, f["sight"])
	if s.is_empty() or is_equal_approx(s[0], s[1]):
		return -1.0
	return f["at"] if f["at"] >= 0.0 else inverse_lerp(s[0], s[1], s[2])

## Where the cheek leaves the eye behind a sight that asks for no distance of its own.
static func _eye_z(id: String) -> float:
	var k: Dictionary = Weapons.data[id]
	if k["ar"]:
		return 0.1357
	var z: float = (-(k["aim"]["pos"] as Vector3).z - float(k["def"].get("carryZ", 0.0))) / float(k["scale"])
	if M[id].has("top"):
		var at: float = M[id]["top"]["at"]
		z = clampf(z, at + 0.14 / k["scale"], at + 0.17 / k["scale"])
	return z

## The gun at the eye with this on: { pos, pitch, fov, mag, scope, r, relief, eye, dist, back (how far back the sight reaches) }.
static func line(id: String, f: Dictionary) -> Dictionary:
	boot()
	var k: Dictionary = Weapons.data[id]
	var s: float = k["scale"]
	var cz := Vector3.ZERO if k["ar"] else Vector3(0, 0, k["def"].get("carryZ", 0.0))
	var o := {"scope": false, "fov": FOV, "mag": tan(deg_to_rad(ViewModel.FOV_HIP / 2)) / tan(deg_to_rad(FOV / 2)), "r": 0.01, "relief": 0.1, "eye": Vector3.ZERO, "dist": 0.0}
	var R := Weapons.RIFLE
	var p := Vector3.ZERO # a point of the line of sight, the gun's own space
	var slope := 0.0
	var dist := 0.0
	var z := place(id, f)
	match f["sight"]:
		"own":
			if not k["ar"]:
				var move := Vector3(0, 0, z * s) if k["scopeEye"] else Vector3.ZERO
				o["pos"] = (k["aim"]["pos"] as Vector3) - move
				o["pitch"] = k["aim"]["pitch"]
				o["fov"] = k["fovAim"]
				o["mag"] = k["ironMag"]
				if k["scopeEye"]:
					o["scope"] = true
					o["r"] = k["scopeEye"]["r"]
					o["relief"] = k["scopeEye"]["relief"]
					o["eye"] = Weapons.v3(k["def"]["scope"]["ocular"]) * s + cz + move
				return o
			p = R["ocular"] + Vector3(0, 0, z)
			dist = ViewModel.EYE_RELIEF
			o["scope"] = true
		"iron":
			var e: Array = M[id]["iron"]
			p = Vector3(0, float(e[1][1]) + LINE, e[1][0])
			slope = (float(e[1][1]) - float(e[0][1])) / (float(e[1][0]) - float(e[0][0]))
			dist = maxf(0.075, (_eye_z(id) - p.z) * s)
		"scope":
			var t := _rail(id, z, f["sight"])
			p = t * (R["ocular"] - SCOPE_FOOT)
			slope = M[id]["top"]["slope"]
			dist = ViewModel.EYE_RELIEF * s
			o["scope"] = true
		_ when not mod(f, "sight").is_empty():
			var x := mod(f, "sight")
			slope = M[id]["top"]["slope"]
			o["scope"] = x.has("mag") and f["up"]
			p = _rail(id, z, f["sight"]) * Weapons.v3(x["ocular"] if o["scope"] else x["at"])
			dist = ViewModel.EYE_RELIEF * s if o["scope"] else (_eye_z(id) - p.z) * s
		_:
			if M[id].has("micro"):
				p = Vector3(0, float(M[id]["micro"]["y"]) + 0.017, M[id]["micro"]["z"])
			else:
				p = _rail(id, z, f["sight"]) * ((HOLO_GLASS - HOLO_FOOT) * HOLO_SIZE if f["sight"] == "holo" else Vector3(0, LINE, 0))
				slope = M[id]["top"]["slope"]
			dist = (_eye_z(id) - p.z) * s
	if o["scope"]:
		o["fov"] = FOV_SCOPE
		o["mag"] = float(mod(f, "sight").get("mag", ViewModel.SCOPE_MAG))
		o["r"] = float(mod(f, "sight").get("r", R["scopeR"])) * s
		o["relief"] = dist
		o["eye"] = p * s + cz
	o["back"] = p.z * s + cz.z
	o["dist"] = dist
	o["pitch"] = atan(slope)
	o["pos"] = Vector3(0, 0, -dist) - Basis(Vector3.RIGHT, o["pitch"]) * (p * s + cz)
	return o

## The left hand closed round the upright grip (as the solver closed it on the AK's), and its fingers.
static func hold(id: String, f: Dictionary) -> Dictionary:
	var k: Dictionary = Weapons.data[id]
	var own := mod(f, "grip")
	if f["grip"] != "vert" and not own.has("hold"):
		return {"L": k["grip"]["L"], "pose": k["poses"]["L"]}
	var a: Dictionary = Weapons.data["rifle1"]
	var u: Dictionary = M[id]["under"]
	var g: Transform3D = a["grip"]["L"]
	var from := (g.origin - AK_GRIP * float(a["scale"])) * float(k["scale"]) / float(a["scale"])
	var cz := 0.0 if k["ar"] else float(k["def"].get("carryZ", 0.0))
	return {"L": Transform3D(g.basis, Vector3(0, u["y"], float(u["z"]) + float(own.get("hold", 0.0))) * float(k["scale"]) + Vector3(0, 0, cz) + from), "pose": a["poses"]["L"]}

# ---------------------------------------------------------------- the things themselves
static func _model(n: String, copy := true) -> Node3D:
	if not _tpl.has(n):
		if n in ["holo", "scope"]:
			var g: Node3D = Skins.model("res://assets/guns/ar15.glb").instantiate()
			var h := Node3D.new()
			for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
				var m := mi.mesh.surface_get_material(0)
				var mine := m and m.resource_name in ["Sight_Low", "Glass_Low"] if n == "holo" else (g.find_child("scope", true, false) as Node).is_ancestor_of(mi)
				if mine:
					var c := MeshInstance3D.new()
					c.mesh = mi.mesh
					c.transform = _to(mi, g)
					c.transform.origin -= HOLO_FOOT if n == "holo" else SCOPE_FOOT
					h.add_child(c)
			g.free()
			_tpl[n] = h
		elif ResourceLoader.exists("res://assets/guns/mods/%s.glb" % n):
			_tpl[n] = Skins.model("res://assets/guns/mods/%s.glb" % n).instantiate()
		else:
			if not _tpl.has(""):
				_tpl[""] = Skins.model("res://assets/guns/parts.glb").instantiate()
			var c := _tpl[""].find_child(n, true, false) as MeshInstance3D
			var h := Node3D.new()
			var mi := MeshInstance3D.new()
			mi.mesh = c.mesh
			h.add_child(mi)
			_tpl[n] = h
	return _tpl[n].duplicate() if copy else _tpl[n]

## The kept models are nodes of no tree: they are freed once the guns are built (looks.gd), and by whoever quits.
static func drop() -> void:
	for n: Node in _tpl.values():
		n.free()
	_tpl.clear()
	_finished.clear()

static func _to(n: Node3D, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var k: Node = n
	while k != null and k != root:
		t = (k as Node3D).transform * t
		k = k.get_parent()
	return t

static func _add(p: Dictionary, slot: String, n: String, at: Transform3D, under: Node3D = null) -> Node3D:
	var root: Node3D = p["root"]
	var o := _model(n)
	o.name = "%s_%s" % [slot, n]
	for mi: MeshInstance3D in o.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var g := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if g and g.resource_name == "Glass_Low":
				g.emission_enabled = false
		Looks.gun(mi, p["camo"], p["held"])
	if under and under != root:
		o.transform = _to(under, root).affine_inverse() * at
		under.add_child(o)
	else:
		o.transform = at
		root.add_child(o)
	p["on"].get_or_add(slot, []).append(o)
	return o

static func _glass(p: Dictionary, slot: String, kind: String, m: ShaderMaterial) -> void:
	p["glass"].get_or_add(slot, []).append([kind, m])
	if p["held"]:
		Looks.optic(m)

static func _off(p: Dictionary, slot: String) -> void:
	for n: Node in p["on"].get(slot, []):
		n.get_parent().remove_child(n)
		n.queue_free()
	p["on"].erase(slot)
	for g: Array in p["glass"].get(slot, []):
		Looks.vm_optics.erase(g[1])
	p["glass"].erase(slot)

## Puts on the gun (Weapons.make) what it is to wear. Says whether anything changed. `done` is told
## of each new piece, for its layers.
static func dress(p: Dictionary, done := Callable()) -> bool:
	boot()
	var id: String = p["id"]
	var f := build(id)
	var was: Dictionary = p.get("fit", {})
	if was == f:
		return false
	p["fit"] = f
	if not p.has("on"):
		p["on"] = {}
		p["glass"] = {}
		for n in ["scope", "optic", "muzzle"]:
			if p.get(n):
				p[n + "0"] = (p[n] as Node3D).transform
		Optics.own(p, Weapons.data[id])
	var m: Dictionary = M[id]
	var fresh := []
	var unit: bool = was.is_empty() or was["side"] != f["side"]
	var seen: bool = was.is_empty() or was["sight"] != f["sight"]
	if seen or unit or was["at"] != f["at"] or was["up"] != f["up"]:
		_sight(p, f, m)
		fresh += p["on"].get("sight", [])
	if was.is_empty() or was["muzzle"] != f["muzzle"]:
		_off(p, "muzzle")
		var end := p["muzzle"] as Node3D
		end.transform = p["muzzle0"]
		if p.get("suppressor"):
			p["suppressor"].visible = f["muzzle"] == "own"
		var w := mod(f, "muzzle")
		if p.get("brake"):
			p["brake"].visible = w.is_empty()
		if f["muzzle"] == "none":
			_add(p, "muzzle", "hider", Transform3D(Basis.IDENTITY, BARREL))
			end.position = BARREL + Vector3(0, 0, -0.0725)
		elif f["muzzle"] == "supp":
			var z: Dictionary = m["muzzle"]
			var t := Transform3D(_tilt(z["slope"]), Vector3(0, z["y"], z["z"]))
			_add(p, "muzzle", z["part"], t.scaled_local(Vector3.ONE * float(z["size"])))
			end.position = t * Vector3(0, 0, -float(z["long"]))
		elif not w.is_empty():
			var z: Dictionary = m.get("muzzle", {"y": BARREL.y, "z": BARREL.z - OVER, "slope": 0.0})
			var t := Transform3D(_tilt(z["slope"]), THREADS.get(id, Vector3(0, z["y"], float(z["z"]) + OVER)))
			_add(p, "muzzle", f["muzzle"], t)
			end.position = t * Vector3(0, 0, -float(w["long"]))
		fresh += p["on"].get("muzzle", [])
	if was.is_empty() or was["grip"] != f["grip"]:
		_off(p, "grip")
		if f["grip"] == "vert":
			var u: Dictionary = m["under"]
			_add(p, "grip", "grip", Transform3D(Basis.IDENTITY, Vector3(0, u["y"], u["z"])), p["slide"] if u["pump"] else null)
		elif f["grip"] != "own":
			var u: Dictionary = m["under"]
			var z: float = u["z"]
			if not mod(f, "grip").has("hold"): # (before the hand, that stays where it was)
				var k: Dictionary = Weapons.data[id]
				var hand: float = ((k["grip"]["L"] as Transform3D).origin.z - (0.0 if k["ar"] else float(k["def"].get("carryZ", 0.0)))) / float(k["scale"])
				z = maxf(float(m["side"]["z"]), minf(z, hand - 0.1))
			_add(p, "grip", f["grip"], Transform3D(Basis.IDENTITY, Vector3(0, u["y"], z)), p["slide"] if u["pump"] else null)
		fresh += p["on"].get("grip", [])
	if unit or seen: # (it may stand on the rail before one sight and not before another)
		_off(p, "side")
		p["lamp"] = null
		p["ray"] = null
		var w := mod(f, "side")
		if not w.is_empty():
			var t: Transform3D
			if over(id, f):
				t = _rail(id, float(m["top"]["z"][0]) + 0.055)
			else: # (on the side its torch hangs from: so that it comes out below)
				var right: bool = float(w["lamp"][0]) > -0.01
				var u: Dictionary = m["side"]
				t = Transform3D(Basis(Vector3.BACK, -PI * 0.5 if right else PI * 0.5), Vector3(float(u["x"]) * (1.0 if right else -1.0), u["y"], u["z"]))
			var n := _add(p, "side", f["side"], t)
			for e in [["lamp", "lamp"], ["laser", "ray"]]:
				if w.has(e[0]):
					var q := Node3D.new()
					q.position = Weapons.v3(w[e[0]])
					n.add_child(q)
					p[e[1]] = q
		elif f["side"] != "own":
			var small: bool = m.has("unit")
			var u: Dictionary = m["unit"] if small else m["side"]
			var n := _add(p, "side", "unit_p" if small else f["side"], Transform3D(Basis.IDENTITY, Vector3(u.get("x", 0.0), u["y"], u["z"])))
			var e := Node3D.new()
			e.position = (Vector3(0, -0.0134, -0.0395) if f["side"] == "light" else Vector3(0, -0.029, -0.0395)) if small else (Vector3(0.022, 0, -0.046) if f["side"] == "light" else Vector3(0.0185, 0.0054, -0.0375))
			n.add_child(e)
			p["lamp"] = e
		fresh += p["on"].get("side", [])
	if was.is_empty() or was["stock"] != f["stock"]:
		_off(p, "stock")
		if p.get("stock"):
			p["stock"].visible = f["stock"] == "own"
		if f["stock"] != "own":
			var n := _add(p, "stock", f["stock"], Transform3D(Basis.IDENTITY, STOCKS[id]))
			var tube := n.find_child("tube", true, false) as Node3D
			if tube:
				tube.visible = id == "ak105"
		fresh += p["on"].get("stock", [])
	for s in ["pistol", "well"]:
		if was.is_empty() or was[s] != f[s]:
			_off(p, s)
			if s == "pistol" and p.get("handle"):
				p["handle"].visible = f[s] == "own"
			if f[s] != "own":
				_add(p, s, f[s], Transform3D.IDENTITY)
			fresh += p["on"].get(s, [])
	if was.get("mag", "own") != f["mag"]:
		_magazine(p, f)
	if was.get("finish", "own") != f["finish"] or (f["finish"] != "own" and was.get("mag", "own") != f["mag"]):
		_finish(p, f["finish"])
	if done.is_valid():
		for n: Node3D in fresh:
			done.call(n)
	return true

## Another magazine in place of its own (whoever has a copy of it is to make another: "mag" of `fit`).
static func _magazine(p: Dictionary, f: Dictionary) -> void:
	var mi := p["mag"] as MeshInstance3D
	if not p.has("mag0"):
		p["mag0"] = mi.mesh
	var own: bool = f["mag"] == "own"
	for i in mi.get_surface_override_material_count(): # (the other's pictures would stay on this one)
		mi.set_surface_override_material(i, null)
	mi.mesh = p["mag0"] if own else (_model(f["mag"], false).find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	Looks.gun(mi, p["camo"], p["held"])
	for c in mi.get_children():
		if c.has_meta("shade"): # (the shadow of its own)
			(c as Node3D).visible = own
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if own else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

static var _finished := {}

## The same gun in another colour: its pictures by another name, those there are.
static func _finish(p: Dictionary, to: String) -> void:
	for mi: MeshInstance3D in (p["root"] as Node).find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if m == null or m.albedo_texture == null or not m.albedo_texture.resource_path.get_file().begins_with("l119_"):
				continue
			var key := "%d %s" % [m.get_instance_id(), to]
			if to != "own" and not _finished.has(key):
				var o := m.duplicate() as BaseMaterial3D
				for t in ["albedo_texture", "normal_texture", "roughness_texture", "metallic_texture", "ao_texture"]:
					var x := m.get(t) as Texture2D
					if x:
						# (where the tan one's is the green one's, there is only that)
						for c in ["tan", "green"] if to == "tan" else [to]:
							var at := x.resource_path.get_basename()
							var file := "%s_%s%s.webp" % [at.left(at.rfind("_")), c, at.substr(at.rfind("_"))]
							if ResourceLoader.exists(file):
								o.set(t, Skins.named(file))
								break
				_finished[key] = o
			mi.set_surface_override_material(i, m if to == "own" else _finished[key])
		Looks.gun(mi, p["camo"], p["held"])

static func _sight(p: Dictionary, f: Dictionary, m: Dictionary) -> void:
	var id: String = p["id"]
	_off(p, "sight")
	var own: bool = f["sight"] == "own"
	var z := place(id, f)
	for n in ["scope", "optic", "irons"]:
		var o := p.get(n) as Node3D
		if o:
			o.visible = own
			if own and p.has(n + "0"): # (moved along its rail)
				o.transform = (p[n + "0"] as Transform3D).translated(Vector3(0, z * float(m["top"]["slope"]), z))
	if m.get("bare", false): # (its aperture stands where the rail goes)
		p["sights"].visible = own
	if own:
		return
	if m.has("rail"):
		var t: Dictionary = m["rail"]
		_add(p, "sight", t["part"], _rail(id, t["z"]))
	match f["sight"]:
		"iron":
			for i in 2:
				_add(p, "sight", ["iron_front", "iron_rear"][i], Transform3D(_tilt(m["top"]["slope"]), Vector3(0, m["iron"][i][1], m["iron"][i][0])))
		"micro":
			var t: Transform3D
			if m.has("micro"):
				t = Transform3D(Basis.IDENTITY, Vector3(0, m["micro"]["y"], m["micro"]["z"]))
			else:
				t = _rail(id, z, f["sight"])
				_add(p, "sight", "micro_mount", t)
				t = t * Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0))
			var o := _add(p, "sight", "micro", t, p["slide"] if m.has("micro") else null)
			_glass(p, "sight", "dot", Optics.mark(o, Vector2(0.0110, 0.0093), Vector3(0, 0.017, -0.0092), 1, 2.08, 1))
		"tube":
			var o := _add(p, "sight", "tube", _rail(id, z, f["sight"]))
			_glass(p, "sight", "dot", Optics.mark(o, Vector2.ONE * 0.0174, Vector3(0, LINE, -0.0262), 3, 0.27))
		"holo":
			var o := _add(p, "sight", "holo", _rail(id, z, f["sight"]).scaled_local(Vector3.ONE * HOLO_SIZE))
			_glass(p, "sight", "holo", Optics.mark(o, HOLO_WINDOW * 0.5, HOLO_GLASS - HOLO_FOOT + Vector3(0, 0, 0.0004), 1, 1.25))
		"scope":
			var o := _add(p, "sight", "scope", _rail(id, z, f["sight"]))
			for g: Array in Optics.telescope(o, -SCOPE_FOOT):
				_glass(p, "sight", g[0], g[1])
		_:
			var x := mod(f, "sight")
			var t := _rail(id, z, f["sight"])
			var o := _add(p, "sight", f["sight"], t)
			var glass := o
			if x.has("hinge"):
				glass = o.find_child("magnifier", true, false) as Node3D
				glass.rotation.z = 0.0 if f["up"] else ASIDE
			if not x.has("mag") or not f["up"]:
				var half := Vector2(x["half"][0], x["half"][1])
				var tube: bool = x.has("tube") # (a round glass, and a plain dot)
				_glass(p, "sight", "dot" if int(x["ret"]) in [1, 6] else "holo", Optics.mark(o, half, Weapons.v3(x["at"]) + Vector3(0, 0, 0.0006), 3 if tube else 1, x["deg"] if tube or int(x["ret"]) != 1 else 2.08, int(x["ret"])))
			if x.has("mag"):
				var at := Weapons.v3(x["ocular"]) - (Weapons.v3(x["hinge"]) if x.has("hinge") else Vector3.ZERO)
				_glass(p, "sight", "scope" if f["up"] else "lens", Optics.ocular(glass, x, at))
