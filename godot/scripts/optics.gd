class_name Optics
extends RefCounted
## The glass of a gun's sights (rifle.js ocularMaterial, holoMaterial): built on the gun's model.

const SHADER := preload("res://shaders/optic.gdshader")

static func _disc(parent: Node3D, r: float, at: Vector3, kind: int, prio := 0) -> ShaderMaterial:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * (r * 2.0 if kind in [0, 2] else r * 3.0)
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

## Adds them to the parts Weapons.make returned: { eye, holo } (what has them).
static func fit(parts: Dictionary, kit: Dictionary) -> Dictionary:
	var o := {}
	if kit["ar"]:
		var R := Weapons.RIFLE
		o["eye"] = _disc(parts["scope"], R["scopeR"], R["ocular"] + Vector3(0, 0, -0.004), 0, 2)
		var ob := _disc(parts["scope"], R["scopeR"] * 1.15, R["objective"], 2, -2)
		o["obj"] = ob
		o["holo"] = _disc(parts["root"], 0.0062, R["holo"], 1, 3)
	elif kit["def"].has("scope") and kit["def"]["scope"]:
		var s: Dictionary = kit["def"]["scope"]
		o["eye"] = _disc(parts["root"], s["r"], Weapons.v3(s["ocular"]), 0, 2)
	return o
