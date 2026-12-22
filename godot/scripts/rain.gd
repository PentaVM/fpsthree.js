class_name Rain
extends Node3D
## The rain (rain.js): in the air a fine deck about the lens and a wide one out to the end of
## its reach, the crowns where it lands on the ground and the roofs, and the ropes of water off
## the stacks' corners. The same everywhere, phone or PC.

func setup(world: Node3D) -> void:
	var cover: Texture2D = world.cover_map()
	var c: Rect2 = world.COVER
	var at := Vector4(c.position.x, c.position.y, c.size.x, c.size.y)
	var q := QuadMesh.new()
	for d in [[22000, Vector3(9, 7, 9), 4.5], [20000, Vector3(34, 24, 34), 17.0]]:
		var m := _mat(preload("res://shaders/rain.gdshader"), 0.9, cover, at)
		m.set_shader_parameter("box", d[1])
		m.set_shader_parameter("far", d[2])
		_layer(d[0], q, m)
	_layer(12000, q, _mat(preload("res://shaders/splash.gdshader"), 0.9, cover, at))
	var spots: Array = world.spouts()
	var rope := QuadMesh.new()
	rope.subdivide_depth = 10
	var mm := _layer(spots.size(), rope, _mat(preload("res://shaders/stream.gdshader"), 0.35, cover, at), true)
	for i in spots.size():
		var s: Vector4 = spots[i]
		mm.set_instance_custom_data(i, Color(s.x, s.y, s.z, s.w))

func _mat(sh: Shader, gain: float, cover: Texture2D, at: Vector4) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("gain", gain)
	if RenderingServer.get_current_rendering_method() != "forward_plus": # (nothing smooths it over time there)
		m.set_shader_parameter("least", 2.6)
	m.set_shader_parameter("cover", cover)
	m.set_shader_parameter("cover_at", at)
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
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (placed by the shader about the camera: never culled)
	mi.custom_aabb = AABB(Vector3(-300, -10, -300), Vector3(600, 80, 600))
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return mm
