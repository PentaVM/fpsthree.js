class_name Mounts
extends RefCounted
## What each gun wears, as the player builds it in the arsenal: a sight and where along the rail
## it stands, what is on the muzzle, a foregrip, a laser or a light. Kept in the settings
## ("fit": { gun: { sight, at, alt, muzzle, grip, side } }), what differs from how it came and no more.
## Where each thing goes on each gun was measured on its mesh (tools/mounts.py, data/mounts.json);
## the things themselves are in assets/guns/parts.glb (tools/parts.py) and on the AR-15.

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

static var M := {}
static var _built := {}
static var _worth := {}
static var _tpl := {}

static func boot() -> void:
	if M.is_empty():
		M = JSON.parse_string(FileAccess.get_file_as_string("res://data/mounts.json"))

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
			elif m.has("micro"):
				o.append(["micro", "Punto rojo mini"])
		"muzzle":
			if id == "ar15":
				o = [["own", "Silenciador"], ["none", "Sin silenciador"]]
			else:
				o.append(["own", "Sin silenciador"])
				if m.has("muzzle"):
					o.append(["supp", "Silenciador"])
		"grip":
			o.append(["own", "Sin empuñadura"])
			if m.has("under"):
				o.append(["vert", "Empuñadura vertical"])
		"side":
			o.append(["own", "Nada"])
			if m.has("side") or m.has("unit"):
				o += [["laser", "Láser rojo"], ["light", "Linterna"]]
	return o

## How it is built now: { sight, at (0 near the eye .. 1 far; -1 where it stands by itself), alt, muzzle, grip, side }.
static func build(id: String) -> Dictionary:
	if _built.has(id):
		return _built[id]
	var kept: Variant = (Settings.v.get("fit", {}) as Dictionary).get(id, {})
	var w: Dictionary = kept if kept is Dictionary else {}
	var o := {}
	for s in ["sight", "muzzle", "grip", "side"]:
		var may := choices(id, s).map(func(c: Array) -> String: return c[0])
		var x := str(w.get(s, "own"))
		o[s] = x if x in may else "own"
	var at: Variant = w.get("at", -1.0)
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
	if was[slot] is String and x is String and was[slot] == x:
		return
	var all: Dictionary = (Settings.v["fit"] as Dictionary).duplicate(true)
	var w: Dictionary = all.get(id, {}) if all.get(id, {}) is Dictionary else {}
	w[slot] = x
	if slot == "sight":
		w["alt"] = was["sight"]
		w.erase("at")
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

## The other sight (the one it wore before this one).
static func flip(id: String) -> bool:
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

static func quiet(id: String) -> bool:
	return build(id)["muzzle"] == ("own" if id == "ar15" else "supp")

## What it does to the shooting: recoil and hip fire (times), how far it is heard (m).
static func worth(id: String) -> Dictionary:
	if _worth.has(id):
		return _worth[id]
	var f := build(id)
	var recoil := 1.0
	var hip := 1.0
	if id == "ar15":
		recoil = 1.0 if quiet(id) else 1.1
	elif quiet(id):
		recoil = 0.9
	if f["grip"] == "vert":
		recoil *= 0.85
		hip *= 0.92
	if f["side"] == "laser":
		hip *= 0.65
	_worth[id] = {"recoil": recoil, "hip": hip, "heard": QUIET if quiet(id) else HEARD}
	return _worth[id]

# ---------------------------------------------------------------- where it stands
static func _tilt(k: float) -> Basis:
	return Basis(Vector3.RIGHT, -atan(k)) # (a line that falls ahead, y growing with z)

static func _rail(id: String, z: float) -> Transform3D:
	var t: Dictionary = M[id]["top"]
	return Transform3D(_tilt(t["slope"]), Vector3(0, float(t["y"]) + float(t["slope"]) * (z - float(t["at"])), z))

## The stretch a sight may be moved along: [near the eye, far from it, where it stands by itself].
static func span(id: String, sight: String) -> Array:
	var m: Dictionary = M[id]
	if sight == "own":
		if m.has("move"):
			return [m["move"][1], m["move"][0], 0.0]
		return []
	if not m.has("top") or not FOOT.has(sight):
		return []
	var t: Dictionary = m["top"]
	var near: float = float(t["z"][1]) + 0.02 - FOOT[sight]
	var far: float = float(t["z"][0]) - 0.02 + FOOT[sight]
	if near < far:
		near = (near + far) * 0.5
		far = near
	return [near, far, clampf(float(t["at"]) + NEAR[sight], far, near)]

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
			var t := _rail(id, z)
			p = t * (R["ocular"] - SCOPE_FOOT)
			slope = M[id]["top"]["slope"]
			dist = ViewModel.EYE_RELIEF * s
			o["scope"] = true
		_:
			if M[id].has("micro"):
				p = Vector3(0, float(M[id]["micro"]["y"]) + 0.017, M[id]["micro"]["z"])
			else:
				p = _rail(id, z) * ((HOLO_GLASS - HOLO_FOOT) * HOLO_SIZE if f["sight"] == "holo" else Vector3(0, LINE, 0))
				slope = M[id]["top"]["slope"]
			dist = (_eye_z(id) - p.z) * s
	if o["scope"]:
		o["fov"] = FOV_SCOPE
		o["mag"] = ViewModel.SCOPE_MAG
		o["r"] = float(R["scopeR"]) * s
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
	if f["grip"] != "vert":
		return {"L": k["grip"]["L"], "pose": k["poses"]["L"]}
	var a: Dictionary = Weapons.data["rifle1"]
	var u: Dictionary = M[id]["under"]
	var g: Transform3D = a["grip"]["L"]
	var from := (g.origin - AK_GRIP * float(a["scale"])) * float(k["scale"]) / float(a["scale"])
	var cz := 0.0 if k["ar"] else float(k["def"].get("carryZ", 0.0))
	return {"L": Transform3D(g.basis, Vector3(0, u["y"], u["z"]) * float(k["scale"]) + Vector3(0, 0, cz) + from), "pose": a["poses"]["L"]}

# ---------------------------------------------------------------- the things themselves
static func _model(n: String) -> Node3D:
	if not _tpl.has(n):
		if n in ["holo", "scope"]:
			var g: Node3D = load("res://assets/guns/ar15.glb").instantiate()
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
		else:
			if not _tpl.has(""):
				_tpl[""] = load("res://assets/guns/parts.glb").instantiate()
			var c := _tpl[""].find_child(n, true, false) as MeshInstance3D
			var h := Node3D.new()
			var mi := MeshInstance3D.new()
			mi.mesh = c.mesh
			h.add_child(mi)
			_tpl[n] = h
	return _tpl[n].duplicate()

## Both kept models are nodes of no tree: whoever quits frees them.
static func drop() -> void:
	for n: Node in _tpl.values():
		n.free()
	_tpl.clear()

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
		Looks.vm_optics.append(m)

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
	if was.is_empty() or was["sight"] != f["sight"] or was["at"] != f["at"]:
		_sight(p, f, m)
		fresh += p["on"].get("sight", [])
	if was.is_empty() or was["muzzle"] != f["muzzle"]:
		_off(p, "muzzle")
		var end := p["muzzle"] as Node3D
		end.transform = p["muzzle0"]
		if p.get("suppressor"):
			p["suppressor"].visible = f["muzzle"] == "own"
		if f["muzzle"] == "none":
			_add(p, "muzzle", "hider", Transform3D(Basis.IDENTITY, BARREL))
			end.position = BARREL + Vector3(0, 0, -0.0725)
		elif f["muzzle"] == "supp":
			var z: Dictionary = m["muzzle"]
			var t := Transform3D(_tilt(z["slope"]), Vector3(0, z["y"], z["z"]))
			_add(p, "muzzle", z["part"], t.scaled_local(Vector3.ONE * float(z["size"])))
			end.position = t * Vector3(0, 0, -float(z["long"]))
		fresh += p["on"].get("muzzle", [])
	if was.is_empty() or was["grip"] != f["grip"]:
		_off(p, "grip")
		if f["grip"] == "vert":
			var u: Dictionary = m["under"]
			_add(p, "grip", "grip", Transform3D(Basis.IDENTITY, Vector3(0, u["y"], u["z"])), p["slide"] if u["pump"] else null)
		fresh += p["on"].get("grip", [])
	if was.is_empty() or was["side"] != f["side"]:
		_off(p, "side")
		p["lamp"] = null
		if f["side"] != "own":
			var small: bool = m.has("unit")
			var u: Dictionary = m["unit"] if small else m["side"]
			var n := _add(p, "side", "unit_p" if small else f["side"], Transform3D(Basis.IDENTITY, Vector3(u.get("x", 0.0), u["y"], u["z"])))
			var e := Node3D.new()
			e.position = (Vector3(0, -0.0134, -0.0395) if f["side"] == "light" else Vector3(0, -0.029, -0.0395)) if small else (Vector3(0.022, 0, -0.046) if f["side"] == "light" else Vector3(0.0185, 0.0054, -0.0375))
			n.add_child(e)
			p["lamp"] = e
		fresh += p["on"].get("side", [])
	if done.is_valid():
		for n: Node3D in fresh:
			done.call(n)
	return true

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
				t = _rail(id, z)
				_add(p, "sight", "micro_mount", t)
				t = t * Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0))
			var o := _add(p, "sight", "micro", t, p["slide"] if m.has("micro") else null)
			_glass(p, "sight", "dot", Optics.mark(o, Vector2(0.0110, 0.0093), Vector3(0, 0.017, -0.0092), 1, 2.08, 1))
		"tube":
			var o := _add(p, "sight", "tube", _rail(id, z))
			_glass(p, "sight", "dot", Optics.mark(o, Vector2.ONE * 0.0174, Vector3(0, LINE, -0.0262), 3, 0.27))
		"holo":
			var o := _add(p, "sight", "holo", _rail(id, z).scaled_local(Vector3.ONE * HOLO_SIZE))
			_glass(p, "sight", "holo", Optics.mark(o, HOLO_WINDOW * 0.5, HOLO_GLASS - HOLO_FOOT + Vector3(0, 0, 0.0004), 1, 1.25))
		"scope":
			var o := _add(p, "sight", "scope", _rail(id, z))
			for g: Array in Optics.telescope(o, -SCOPE_FOOT):
				_glass(p, "sight", g[0], g[1])
