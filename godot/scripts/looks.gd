class_name Looks
extends RefCounted
## The models' own maps drawn by shaders/gear.gdshader: rain on them, the camouflage on the
## player's guns, and the first person's own lens (worn.gdshader is the same for all the rest, that has
## neither). No texture is ever smaller than it came.

const GEAR := preload("res://shaders/gear.gdshader")
const WORN := preload("res://shaders/worn.gdshader")
static var _made := {}
static var vm: Array[ShaderMaterial] = [] # those of the first person (its lens moves)
static var _wet_skin: ShaderMaterial

## The shader for a thing of the first person's (held) or of the world's, one side of it drawn or both.
static func _shader(held: bool, both: bool) -> Shader:
	if both:
		return OwnLight.lit(load("res://shaders/gear_both.gdshader" if held else "res://shaders/worn_both.gdshader"))
	return OwnLight.lit(GEAR if held else WORN)

static func _gear(m: BaseMaterial3D, camo: bool, held: bool, cloth: bool) -> Material:
	var key := "%d|%s|%s|%s|%s" % [m.get_instance_id(), camo, held, cloth, OwnLight.on]
	if _made.has(key):
		return _made[key]
	var name := m.resource_name
	var clear := m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or name.begins_with("Glass")
	if clear and not OwnLight.on:
		var g := m.duplicate() as BaseMaterial3D
		for t: String in Near.PLAIN:
			if m.get(t) is PlaceholderTexture2D:
				Skins.put(g, t, m.get(t))
		g.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if name.begins_with("Glass"):
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.albedo_color.a = minf(g.albedo_color.a, 0.22)
			g.roughness = 0.04
			g.cull_mode = BaseMaterial3D.CULL_DISABLED
		if held:
			g.use_fov_override = true
			g.use_z_clip_scale = true
			g.z_clip_scale = 0.12
			_vm_std.append(g)
			_anew = true
		_made[key] = g
		return g
	var s := ShaderMaterial.new()
	s.shader = OwnLight.lit(load("res://shaders/gear_clear.gdshader" if held else "res://shaders/worn_clear.gdshader")) if clear else _shader(held, m.cull_mode == BaseMaterial3D.CULL_DISABLED)
	s.resource_name = name
	s.set_shader_parameter("albedo", m.albedo_color)
	if m.albedo_texture:
		Skins.put(s, "albedo_tex", m.albedo_texture)
	s.set_shader_parameter("metallic", m.metallic)
	s.set_shader_parameter("roughness", m.roughness)
	if name.begins_with("Glass"):
		s.set_shader_parameter("albedo", Color(m.albedo_color, minf(m.albedo_color.a, 0.22)))
		s.set_shader_parameter("roughness", 0.04)
	var orm: Texture2D = m.roughness_texture if m.roughness_texture else m.metallic_texture
	if orm:
		Skins.put(s, "orm_tex", orm)
		s.set_shader_parameter("has_ao", m.ao_enabled and m.ao_texture == orm)
	if m.normal_enabled and m.normal_texture:
		Skins.put(s, "normal_tex", m.normal_texture)
		s.set_shader_parameter("has_normal", true)
	if m.emission_enabled:
		s.set_shader_parameter("emission", Vector3(m.emission.r, m.emission.g, m.emission.b) * m.emission_energy_multiplier)
	s.set_shader_parameter("camo", camo)
	s.set_shader_parameter("cloth", cloth)
	s.set_shader_parameter("knit", name == "fpGlove" or name == "fpCuff")
	if held:
		vm.append(s)
		_anew = true
		s.set_shader_parameter("vm_fov", 62.0)
	_made[key] = s
	return s

static var _vm_std: Array[BaseMaterial3D] = []
static var vm_optics: Array[ShaderMaterial] = []
static var _anew := true # one more since they were last told
static var _fov := -1.0
static var _cut := Vector4.ZERO

## A glass, or a flash, of the first person's.
static func optic(m: ShaderMaterial) -> void:
	vm_optics.append(m)
	_anew = true

static func _swap(mi: MeshInstance3D, camo: bool, held: bool, cloth: bool) -> void:
	for i in mi.mesh.get_surface_count():
		var m := mi.get_active_material(i) as BaseMaterial3D
		if m:
			var g := _gear(m, camo, held, cloth)
			mi.set_surface_override_material(i, g)
			Skins.worn(g, mi)
	OwnLight.mine(mi)

static func gun(mi: MeshInstance3D, camo := false, held := false) -> void:
	_swap(mi, camo, held, false)

static func body(mi: MeshInstance3D, held := false) -> void:
	_swap(mi, false, held, true)

## The first person's lens (degrees) and the cone of its riflescope (the eyepiece in view space, its radius).
## (told only when it is another: each telling has the card's copy of all that a material holds written over)
static func lens(fov: float, cut: Vector4) -> void:
	if not _anew and fov == _fov and cut == _cut:
		return
	_anew = false
	_fov = fov
	_cut = cut
	for m in vm:
		m.set_shader_parameter("vm_fov", fov)
		m.set_shader_parameter("cut", cut)
	for m in vm_optics:
		m.set_shader_parameter("vm_fov", fov)
	for m in _vm_std:
		m.fov_override = fov

## A material of any other kind for a thing held in the first person.
static func hold(n: Node3D) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.material_override is ShaderMaterial:
			continue
		for i in m.mesh.get_surface_count():
			var a := m.get_active_material(i)
			if a is BaseMaterial3D and not a.resource_name.begins_with("Glass"):
				m.set_surface_override_material(i, _gear(a, false, true, false))

## What nobody wears any more is let go: every gun that had been looked at in the arsenal, and all that had been
## tried on it, stayed on the card with its pictures until the game was closed. (when the nodes that wore them are gone)
static var _due := false
static func tidy() -> void:
	if _due:
		return
	_due = true
	for i in 3:
		await (Engine.get_main_loop() as SceneTree).process_frame
	_due = false
	Mounts.drop()
	sweep()

static func sweep() -> int:
	var n := 0
	for k: String in _made.keys():
		var m: Material = _made[k]
		# (this one, that of the list by the first person's lens, and the one in hand here: anybody else wears it)
		var std := m as BaseMaterial3D
		var own := 2 + (vm.count(m) if m is ShaderMaterial else _vm_std.count(std))
		if std:
			own += 1
		if m.get_reference_count() <= own:
			_made.erase(k)
			if std:
				_vm_std.erase(std)
			else:
				vm.erase(m)
			n += 1
	for i in range(vm_optics.size() - 1, -1, -1):
		var m := vm_optics[i]
		if m.get_reference_count() <= 2:
			vm_optics.remove_at(i)
	return n

static func set_camo(cols: Array, metal := 0.0) -> void:
	RenderingServer.global_shader_parameter_set("g_camo", 1.0 if cols.size() == 3 else 0.0)
	if cols.size() == 3:
		for i in 3:
			RenderingServer.global_shader_parameter_set(["g_camo_a", "g_camo_b", "g_camo_c"][i], Color.hex((int(cols[i]) << 8) | 0xff))
		RenderingServer.global_shader_parameter_set("g_camo_metal", metal)
