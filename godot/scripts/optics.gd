class_name Optics
extends RefCounted
## The glass of a gun's sights (rifle.js ocularMaterial, holoMaterial): built on the gun's model.

const SHADER := preload("res://shaders/optic.gdshader")

static func _disc(parent: Node3D, r: float, at: Vector3, kind: int, prio := 0) -> ShaderMaterial:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * r * 2.0
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("radius", r)
	m.render_priority = prio
	mi.material_override = m
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return m

## A lit mark that hangs far ahead, as a red dot's or a holographic sight's does: it stands where
## the gun points and stays there whatever the eye does behind the window it is seen through.
## `deg` is how far its ring is from its middle (a plain dot's own radius).
## `half`: half the window; reticle 1: a plain dot, 0.13 of the ring's angle.
static func mark(parent: Node3D, half: Vector2, at: Vector3, kind: int, deg: float, reticle := 0) -> ShaderMaterial:
	var m := _disc(parent, tan(deg_to_rad(deg)), at, kind, 3)
	((parent.get_child(-1) as MeshInstance3D).mesh as QuadMesh).size = half * 2.0
	m.set_shader_parameter("window", half)
	m.set_shader_parameter("reticle", reticle)
	return m

## The eyepiece of a magnifier (data/mods.json): the sight ahead of it seen through it, its mark so many
## times larger; or a scope's own, with its cross.
static func ocular(parent: Node3D, x: Dictionary, at: Vector3) -> ShaderMaterial:
	var m := _disc(parent, x["r"], at, 0, 2)
	if not x.has("top"):
		m.set_shader_parameter("reticle", int(x["ret"]))
		# (from the tangent it stands at in the picture to a share of the glass at the eye's distance)
		m.set_shader_parameter("seen", tan(deg_to_rad(x["deg"])) * float(x["mag"]) * tan(deg_to_rad(Mounts.FOV_SCOPE * 0.5)) / tan(deg_to_rad(ViewModel.FOV_HIP * 0.5)) * ViewModel.EYE_RELIEF / float(x["r"]))
	return m

## The AR-15's riflescope (its glass; `off`: where the scope is in this parent): [[what it is, the material]].
static func telescope(parent: Node3D, off := Vector3.ZERO) -> Array:
	var R := Weapons.RIFLE
	return [["scope", _disc(parent, R["scopeR"], R["ocular"] + off + Vector3(0, 0, -0.004), 0, 2)], ["scope", _disc(parent, R["scopeR"] * 1.15, R["objective"] + off, 2, -2)]]

## The glass of the sight a gun came with.
static func own(p: Dictionary, kit: Dictionary) -> void:
	var on: Node3D = p["optic"] if p.get("optic") else (p["scope"] if p.get("scope") else p["root"])
	var there := Mounts._to(on, p["root"]).affine_inverse()
	if kit["ar"]:
		for g: Array in telescope(on):
			Mounts._glass(p, "own", g[0], g[1])
	elif kit["def"].has("scope") and kit["def"]["scope"]:
		var s: Dictionary = kit["def"]["scope"]
		Mounts._glass(p, "own", "scope", _disc(on, s["r"], there * Weapons.v3(s["ocular"]), 0, 2))
	elif kit["def"].get("sights") is Dictionary and kit["def"]["sights"].has("lens"):
		# (its model has a lit ball in the tube, as large as the head of a man at forty metres)
		var l: Dictionary = kit["def"]["sights"]["lens"]
		if p["sights"]:
			p["sights"].visible = false
		var tube := Node3D.new()
		tube.transform = there * Transform3D(Basis(Vector3.RIGHT, -float(l["tilt"])), Weapons.v3(l["at"]))
		on.add_child(tube)
		Mounts._glass(p, "own", "dot", mark(tube, Vector2.ONE * float(l["r"]), Vector3.ZERO, 3, 0.27))
