class_name Weapons
extends RefCounted
## The arsenal: data/weapons.json (tools/export-guns.cjs, from the web game's weapons.js
## and the grips its solver found) and the guns' models (assets/guns/<id>.glb).

static var data := {}
static var ids := []
static var RIFLE := {}

static func boot() -> void:
	if not data.is_empty():
		return
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
	ids = j["order"]
	for k in j["RIFLE"]:
		var v: Variant = j["RIFLE"][k]
		RIFLE[k] = v3(v) if v is Array else v
	for id in ids:
		data[id] = _kit(j["weapons"][id])

static func v3(a: Variant) -> Vector3:
	return Vector3(a[0], a[1], a[2])

static func m4(e: Array) -> Transform3D:
	return Transform3D(Basis(v3(e.slice(0, 3)), v3(e.slice(4, 7)), v3(e.slice(8, 11))), v3(e.slice(12, 15)))

static func _kit(w: Dictionary) -> Dictionary:
	var k := {"def": w["def"], "scale": float(w["scale"]), "kind": w["kind"], "ar": w["P0"] == null}
	for n in ["P", "P0"]:
		var o := {}
		if w[n]:
			for q in w[n]:
				o[q] = v3(w[n][q]) if w[n][q] is Array and w[n][q].size() == 3 else w[n][q]
		k[n] = o
	for n in ["magCenter", "magCenter0", "magAxis"]:
		k[n] = v3(w[n])
	k["handle"] = v3(w["handle"]) if w["handle"] else null
	k["slap"] = m4(w["slap"]) if w["slap"] else Transform3D.IDENTITY
	k["portHand"] = m4(w["portHand"]) if w["portHand"] else Transform3D.IDENTITY
	k["grip"] = {"R": m4(w["grip"]["R"]), "L": m4(w["grip"]["L"]), "mag": m4(w["grip"]["mag"])}
	var ps := {}
	for n in w["poses"]:
		var p: Dictionary = w["poses"][n]
		ps[n] = Rig.pose(p["fingers"], p["thumb"], p["roll"], p["splay"] if p["splay"] else [])
	k["poses"] = ps
	k["travel"] = float(w["travel"])
	k["recoil"] = float(w["recoil"])
	k["drawT"] = float(w["drawT"])
	if w["aim"]:
		k["aim"] = {"pos": v3(w["aim"]["pos"]), "pitch": float(w["aim"]["pitch"])}
		k["ironMag"] = float(w["ironMag"])
		k["fovAim"] = float(w["fovAim"])
	k["scopeEye"] = w["scopeEye"]
	return k

static func def(id: String) -> Dictionary:
	return data[id]["def"]

static func primaries() -> Array:
	return ids.filter(func(i: String) -> bool: return def(i)["slot"] == "primary")

static func secondaries() -> Array:
	return ids.filter(func(i: String) -> bool: return def(i)["slot"] == "secondary")

## A gun's model: { root, mag, slide, muzzle, eject, scope, suppressor, trigger, bolt, dust, round } (parts it has).
## The AR-15 wears one of two sights at a time: the riflescope or the holographic one. This
## came at three quarters of its true size and at the far end of the handguard, where the eye
## can make nothing of it: it stands on the receiver, right ahead of the eye, as large as it is.
const HOLO_FOOT := Vector3(-0.00045, 0.031, -0.3642)
const HOLO_AT := Vector3(-0.00045, 0.031, -0.055)
const HOLO_SIZE := 1.3
const HOLO_GLASS := Vector3(-0.0004, 0.0592, -0.3521) # its window, toward the eye, in the model as it came
const HOLO_WINDOW := Vector2(0.0230, 0.0206)
const MOVING := ["mag", "slide", "muzzle", "eject", "scope", "suppressor", "trigger", "bolt", "dust", "round", "charge", "sights"]

static func make(id: String, camo := false, held := false) -> Dictionary:
	boot()
	var root: Node3D = load("res://assets/guns/%s.glb" % id).instantiate()
	var o := {"root": root, "id": id}
	for n in MOVING:
		o[n] = root.find_child(n, true, false)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var glass := (mi as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D
		if glass and glass.resource_name == "Glass_Low": # (a reticle painted on it, off its middle: optics.gd draws the true one)
			glass.emission_enabled = false
		Looks.gun(mi as MeshInstance3D, camo, held)
	if not held: # (its shadow is a plain mesh's: tools/bake_shade.gd)
		var shades: Dictionary = Meld.SHADES.get_meta("gun_" + id, {})
		if not shades.is_empty():
			for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for k: String in shades:
			root.get_node(k).add_child(Meld.shade(shades[k], true))
	if id == "ar15":
		var h := Node3D.new()
		h.name = "holo"
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var n: String = mi.mesh.surface_get_material(0).resource_name if mi.mesh.surface_get_material(0) else ""
			if n == "Sight_Low" or n == "Glass_Low":
				mi.owner = null
				mi.reparent(h, false)
				mi.position -= HOLO_FOOT
		h.position = HOLO_AT
		h.scale = Vector3.ONE * HOLO_SIZE
		root.add_child(h)
		o["holo"] = h
	return o

## Which sight is on the AR-15's rail: 0 the riflescope, 1 the holographic one.
static func wear(parts: Dictionary, sight: int) -> void:
	if parts.get("holo") and parts["scope"]:
		parts["holo"].visible = sight == 1
		parts["scope"].visible = sight == 0

## The middle of the holographic sight's window, in the gun's space.
static func holo() -> Vector3:
	return HOLO_AT + (HOLO_GLASS - HOLO_FOOT) * HOLO_SIZE
