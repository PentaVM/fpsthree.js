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
static func _mark(parent: Node3D, window: Vector2, at: Vector3, kind: int, deg: float) -> ShaderMaterial:
	var m := _disc(parent, tan(deg_to_rad(deg)), at, kind, 3)
	((parent.get_child(-1) as MeshInstance3D).mesh as QuadMesh).size = window
	m.set_shader_parameter("window", window * 0.5)
	return m

## Adds them to the parts Weapons.make returned: { eye, holo } (what has them).
static func fit(parts: Dictionary, kit: Dictionary) -> Dictionary:
	var o := {}
	if kit["ar"]:
		var R := Weapons.RIFLE
		o["eye"] = _disc(parts["scope"], R["scopeR"], R["ocular"] + Vector3(0, 0, -0.004), 0, 2)
		var ob := _disc(parts["scope"], R["scopeR"] * 1.15, R["objective"], 2, -2)
		o["obj"] = ob
		o["holo"] = _mark(parts["holo"], Weapons.HOLO_WINDOW, Weapons.HOLO_GLASS - Weapons.HOLO_FOOT + Vector3(0, 0, 0.0004), 1, 1.25)
	elif kit["def"].has("scope") and kit["def"]["scope"]:
		var s: Dictionary = kit["def"]["scope"]
		o["eye"] = _disc(parts["root"], s["r"], Weapons.v3(s["ocular"]), 0, 2)
	elif kit["def"].get("sights") is Dictionary and kit["def"]["sights"].has("lens"):
		# (its model has a lit ball in the tube, as large as the head of a man at forty metres)
		var l: Dictionary = kit["def"]["sights"]["lens"]
		if parts["sights"]:
			parts["sights"].visible = false
		var tube := Node3D.new()
		tube.transform = Transform3D(Basis(Vector3.RIGHT, -float(l["tilt"])), Weapons.v3(l["at"]))
		parts["root"].add_child(tube)
		o["dot"] = _mark(tube, Vector2.ONE * float(l["r"]) * 2.0, Vector3.ZERO, 3, 0.27)
	return o
