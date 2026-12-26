extends SceneTree
## Every shader of the game made by the engine for real, as it is made while playing: the export does not, and says
## nothing of one that is wrong. Any "ERROR: 0:<line>" in what it prints is a material that would be drawn white or black.
##   xvfb-run godot --path godot --rendering-method mobile -s res://tools/compile.gd   (it ends with how many it made)
var _n := 0
var _made := 0

func _find(d: String, into: Array) -> void:
	for f in DirAccess.get_files_at(d):
		if f.ends_with(".gdshader"):
			into.append(d.path_join(f))
	for q in DirAccess.get_directories_at(d):
		_find(d.path_join(q), into)

func _process(_d: float) -> bool:
	_n += 1
	if _n == 2:
		var all := []
		_find("res://shaders", all)
		var cam := Camera3D.new()
		root.add_child(cam)
		cam.position = Vector3(0, 0, 12)
		root.add_child(DirectionalLight3D.new())
		for f: String in all:
			var s: Shader = load(f)
			print("shader ", f)
			var m := ShaderMaterial.new()
			m.shader = s
			match s.get_mode():
				Shader.MODE_SPATIAL:
					var q := MeshInstance3D.new()
					q.mesh = BoxMesh.new()
					q.material_override = m
					q.position = Vector3(_made % 10 - 5, _made / 10 - 3, 0)
					root.add_child(q)
				Shader.MODE_CANVAS_ITEM:
					var c := ColorRect.new()
					c.material = m
					c.size = Vector2(8, 8)
					root.add_child(c)
				Shader.MODE_SKY:
					var w := WorldEnvironment.new()
					w.environment = Environment.new()
					w.environment.background_mode = Environment.BG_SKY
					w.environment.sky = Sky.new()
					w.environment.sky.sky_material = m
					var v := SubViewport.new()
					v.own_world_3d = true
					v.size = Vector2i(32, 32)
					v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
					v.add_child(w)
					v.add_child(Camera3D.new())
					root.add_child(v)
			_made += 1
	if _n == 12:
		print("made ", _made)
		return true
	return false
