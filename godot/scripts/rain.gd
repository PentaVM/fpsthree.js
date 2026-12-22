extends Node3D
## The rain about the camera (shaders/rain.gdshader): a near layer of fine
## streaks and a wide one of the far curtain, fewer on a phone.

func setup(mobile: bool) -> void:
	_layer(2500 if mobile else 9000, Vector3(12, 9, 12), 0.008, 0.14)
	_layer(5000 if mobile else 16000, Vector3(44, 28, 44), 0.012, 0.09)

func _layer(n: int, box: Vector3, width: float, gain: float) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.center_offset = Vector3(0.5, 0.5, 0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/rain.gdshader")
	m.set_shader_parameter("box", box)
	m.set_shader_parameter("width", width)
	m.set_shader_parameter("gain", gain)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# drawn about the camera wherever it is: never culled
	mi.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))
	mi.layers = 1
	add_child(mi)
