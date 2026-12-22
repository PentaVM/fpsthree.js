class_name Rain
extends Node3D
## The rain (rain.js): in the air a fine deck about the lens and a wide one out to the end of
## its reach, the crowns where it lands on the ground and the roofs, and the ropes of water off
## the stacks' corners. The same everywhere, phone or PC.

var rings: SubViewport
var _mats: Array[ShaderMaterial] = []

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
	for m in _mats:
		Lit.feed(m)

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
