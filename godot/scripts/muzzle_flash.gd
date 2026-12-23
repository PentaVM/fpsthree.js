class_name MuzzleFlash
extends Node3D
## Burning gas at a muzzle: a star seen from behind and two crossed plumes seen from the
## side (shaders/flash.gdshader draws a new one each shot), and the light it throws.
## A suppressed rifle shows a short, dim, orange breath and little light.

var suppressed := false
var size := 1.0
var vm := false # the first person's: drawn through its lens
var light: OmniLight3D
var _star: MeshInstance3D
var _side: Array[MeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []
var _life := 0.05
static var shader: Shader

func _ready() -> void:
	if shader == null:
		shader = load("res://shaders/flash.gdshader")
	_star = _quad(false, Vector2(0.34, 0.34), Vector3(0, 0, -0.03))
	_side.append(_quad(true, Vector2(0.17, 0.44), Vector3(0, 0, -0.2)))
	_side.append(_quad(true, Vector2(0.17, 0.44), Vector3(0, 0, -0.2)))
	_side[0].basis = Basis(Vector3.RIGHT, -PI / 2)
	_side[1].basis = Basis(Vector3.BACK, PI / 2) * Basis(Vector3.RIGHT, -PI / 2)
	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.68, 0.36)
	light.omni_attenuation = 1.6
	hush(suppressed)
	light.light_energy = 0.0
	light.position = Vector3(0, 0, -0.12)
	light.visible = false
	add_child(light)
	Weigh.add(light)
	Lit.sparks.append(light)
	visible = false

## A suppressor on the muzzle, or off it.
func hush(on: bool) -> void:
	suppressed = on
	if light:
		light.omni_range = 3.0 if on else 9.0
		light.shadow_enabled = not on

func _quad(plume: bool, sz: Vector2, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = sz
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("plume", plume)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	_mats.append(m)
	if vm:
		Looks.vm_optics.append(m)
	add_child(mi)
	return mi

## A shot: a flash of its own shape.
func shot(lit := true) -> void:
	var k := size * randf_range(0.82, 1.2) * (0.42 if suppressed else 1.0)
	_star.scale = Vector3.ONE * k
	_star.rotation.z = randf() * TAU
	for s in _side:
		s.scale = Vector3(k * randf_range(0.8, 1.15), k * randf_range(0.8, 1.25), k)
	var seed := randf() * 100.0
	for m in _mats:
		m.set_shader_parameter("seed", seed)
		m.set_shader_parameter("gain", 2.2 if suppressed else 9.0)
	light.visible = lit
	light.set_meta("k", (0.35 if suppressed else 7.0) * k)
	light.light_energy = light.get_meta("k")
	visible = true

## Called every frame with what is left of the flash (s).
func show_for(left: float) -> void:
	if left <= 0.0:
		if visible:
			visible = false
			light.visible = false
			light.light_energy = 0.0
		return
	var k := clampf(left / _life, 0.0, 1.0)
	light.light_energy = light.get_meta("k", 0.0) * k
	for m in _mats:
		m.set_shader_parameter("fade", k)
