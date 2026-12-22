class_name Rain
extends Node3D
## The rain (rain.js): in the air a fine deck about the lens and a wide one out to the end of
## its reach, the crowns where it lands on the ground and the roofs, and the ropes of water off
## the stacks' corners. The same everywhere, phone or PC.

## What flares and goes (shots, blasts, the work lamp): whoever makes one tells it here.
static var sparks: Array[OmniLight3D] = []

var rings: SubViewport
var _mats: Array[ShaderMaterial] = []
var _spots: Array[SpotLight3D] = []
var _full: Array[float] = []
var _burn := PackedFloat32Array()

func setup(world: Node3D) -> void:
	var cover: Texture2D = world.cover_map()
	var c: Rect2 = world.COVER
	var at := Vector4(c.position.x, c.position.y, c.size.x, c.size.y)
	var q := QuadMesh.new()
	var long := QuadMesh.new() # (a streak by the lens is as long as a lamp's glint is wide)
	long.subdivide_depth = 2
	for d in [[22000, Vector3(9, 7, 9), 4.5], [20000, Vector3(34, 24, 34), 17.0]]:
		var m := _mat(preload("res://shaders/rain.gdshader"), 0.9, cover, at)
		m.set_shader_parameter("box", d[1])
		m.set_shader_parameter("far", d[2])
		_layer(d[0], long if d[2] < 5.0 else q, m)
	_layer(30000, q, _mat(preload("res://shaders/splash.gdshader"), 1.1, cover, at))
	var spots: Array = world.spouts()
	var rope := QuadMesh.new()
	rope.subdivide_depth = 10
	var mm := _layer(spots.size(), rope, _mat(preload("res://shaders/stream.gdshader"), 0.35, cover, at), true)
	for i in spots.size():
		var s: Vector4 = spots[i]
		mm.set_instance_custom_data(i, Color(s.x, s.y, s.z, s.w))

	# the rings on the puddles: a tile of them, drawn once a frame for the ground to read
	rings = SubViewport.new()
	rings.name = "Rings"
	rings.size = Vector2i(512, 512)
	rings.disable_3d = true
	rings.use_hdr_2d = true
	rings.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var r := ColorRect.new()
	r.size = Vector2(512, 512)
	var rm := ShaderMaterial.new()
	rm.shader = preload("res://shaders/rings.gdshader")
	r.material = rm
	rings.add_child(r)
	add_child(rings)
	world.ground_mat.set_shader_parameter("rings", rings.get_texture())
	_lamps(world)

## The floods as the engine lights by them, for drops.gdshaderinc.
func _lamps(world: Node3D) -> void:
	var col := PackedVector3Array()
	var turn: Array[Basis] = []
	var cone := PackedVector4Array()
	for c in world.get_children():
		if c is SpotLight3D:
			_spots.append(c)
			_full.append(c.light_energy)
			var k := Weigh.own(c)
			col.append(Vector3(k.r, k.g, k.b) * c.light_energy * PI)
			turn.append(c.global_basis.orthonormalized().inverse())
			var a := deg_to_rad(c.spot_angle)
			cone.append(Vector4(cos(a), 1.0 / tan(a), 1.0 / c.spot_angle_attenuation, 1.0 if c.light_projector else 0.0))
	for m in _mats:
		m.set_shader_parameter("floods", world.get_meta("floods"))
		m.set_shader_parameter("cookie", world.get_meta("air")[0])
		m.set_shader_parameter("lamp_count", _spots.size())
		m.set_shader_parameter("lamp_col", col)
		m.set_shader_parameter("lamp_turn", turn)
		m.set_shader_parameter("lamp_cone", cone)
	_process(0.0)

func _process(_dt: float) -> void:
	var now := PackedFloat32Array()
	for i in _spots.size():
		now.append(_spots[i].light_energy / _full[i] if _spots[i].visible else 0.0)
	if now != _burn:
		_burn = now
		var at := PackedVector4Array()
		for i in _spots.size():
			var p := _spots[i].global_position
			at.append(Vector4(p.x, p.y, p.z, now[i]))
		for m in _mats:
			m.set_shader_parameter("lamp_at", at)
	var lit: Array[OmniLight3D] = []
	for i in range(sparks.size() - 1, -1, -1):
		var l := sparks[i]
		if not is_instance_valid(l):
			sparks.remove_at(i)
		elif l.light_energy > 0.001 and l.is_visible_in_tree():
			lit.append(l)
	if lit.is_empty() and _dark:
		return
	_dark = lit.is_empty()
	if lit.size() > 4:
		var c := get_viewport().get_camera_3d()
		var eye := c.global_position if c else Vector3.ZERO
		lit.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
		lit.resize(4)
	var at := PackedVector4Array()
	var col := PackedVector4Array()
	var cut := PackedVector4Array()
	for l in lit:
		var p := l.global_position
		var k := Weigh.own(l) * l.light_energy * PI
		at.append(Vector4(p.x, p.y, p.z, 1.0 / l.omni_range))
		col.append(Vector4(k.r, k.g, k.b, l.omni_attenuation))
		cut.append(l.get_meta("cut") if l.has_meta("cut") else Vector4(0, 0, 0, 1))
	for v: PackedVector4Array in [at, col, cut]:
		v.resize(4)
	for m in _mats:
		m.set_shader_parameter("spark_count", lit.size())
		m.set_shader_parameter("spark_at", at)
		m.set_shader_parameter("spark_col", col)
		m.set_shader_parameter("spark_cut", cut)
var _dark := false

func _mat(sh: Shader, gain: float, cover: Texture2D, at: Vector4) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("gain", gain)
	if RenderingServer.get_current_rendering_method() != "forward_plus": # (nothing smooths it over time there)
		m.set_shader_parameter("least", 2.6)
	m.set_shader_parameter("cover", cover)
	m.set_shader_parameter("cover_at", at)
	_mats.append(m)
	return m

func _layer(n: int, mesh: Mesh, mat: Material, custom := false) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.layers = 16
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (placed by the shader about the camera: never culled)
	mi.custom_aabb = AABB(Vector3(-300, -10, -300), Vector3(600, 80, 600))
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return mm
