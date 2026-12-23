class_name MuzzleFlash
extends Node3D
## Burning gas at a muzzle: a star seen from behind and two crossed plumes seen from the
## side (shaders/flash.gdshader draws a new one each shot), and the light it throws.
## It is over in a screen's frame or two, and most rounds show little: every few shots the gas
## catches well. A suppressor keeps it in: a dull breath with the first round, and no light.

const LIFE := 0.024 # s
## How much of it each calibre makes; a pistol's short barrel burns less of it inside.
const POWER := {"5.56": 0.62, "5.45": 0.6, "7.62": 0.78, "9": 0.42, ".45": 0.46, "45": 0.46, "12": 0.95, ".50": 1.35, "50": 0.85}
const ENERGY := 2.3

var suppressed := false
var size := 1.0 # of what is drawn (the gun it hangs from may be scaled)
var power := 1.0 # of the light too
var _last := -9.0
var vm := false # the first person's: drawn through its lens
var light: OmniLight3D
var near: OmniLight3D # what the first person's own gun and hands get of it: a sheen, not a coat of gold
var _star: MeshInstance3D
var _side: Array[MeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []
static var shader: Shader

static func of(def: Dictionary) -> float:
	return POWER.get(str(def["caliber"]), 0.7)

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
	light.position = Vector3(0, 0.04, -0.4) # (ahead of the gun: it does not burn white what it leaves)
	light.visible = false
	add_child(light)
	if vm:
		var held := ViewModel.VM_LAYERS | Floods.HELD
		light.light_cull_mask = 0x1FFFFF & ~held # (without the floods' own bits: the gun has those too)
		near = OmniLight3D.new()
		near.light_color = light.light_color
		near.omni_range = 1.6
		near.omni_attenuation = 1.6
		near.light_cull_mask = held
		near.position = light.position
		near.visible = false
		add_child(near)
		Weigh.add(near)
	Weigh.add(light)
	Lit.sparks.append(light)
	visible = false

## A suppressor on the muzzle, or off it.
func hush(on: bool) -> void:
	suppressed = on
	if light:
		light.omni_range = 9.0
		light.shadow_enabled = true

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
	var now := Time.get_ticks_msec() / 1000.0
	var first := now - _last > 0.6
	_last = now
	if suppressed and not first and randf() < 0.85:
		show_for(0.0)
		return
	var much := randf_range(0.95, 1.2) if randf() < (0.6 if first else 0.22) else randf_range(0.5, 0.82)
	var k := size * power * much * (0.4 if suppressed else 1.0)
	_star.scale = Vector3.ONE * k
	_star.rotation.z = randf() * TAU
	for s in _side:
		s.scale = Vector3(k * randf_range(0.8, 1.15), k * randf_range(0.8, 1.25), k)
	var seed := randf() * 100.0
	for m in _mats:
		m.set_shader_parameter("seed", seed)
		m.set_shader_parameter("gain", 0.9 if suppressed else 6.0)
	light.visible = lit and not suppressed
	light.set_meta("k", ENERGY * power * much)
	light.light_energy = light.get_meta("k")
	_share()
	visible = true

func _share() -> void:
	if near:
		near.visible = light.visible
		near.light_energy = light.light_energy * 0.16

## Called every frame with what is left of the flash (s).
func show_for(left: float) -> void:
	if left <= 0.0:
		if visible or light.visible:
			visible = false
			light.visible = false
			light.light_energy = 0.0
			_share()
		return
	var k := clampf(left / LIFE, 0.0, 1.0)
	k *= k
	light.light_energy = light.get_meta("k", 0.0) * k
	_share()
	for m in _mats:
		m.set_shader_parameter("fade", k)
