extends SceneTree
## The programs of the pictures made between two drawn ones (shaders/between/*.txt), made ready beforehand:
##   xvfb-run godot --path godot --rendering-method mobile -s res://tools/between.gd
func _process(_d: float) -> bool:
	var rd := RenderingServer.get_rendering_device()
	var head := "#version 450\n" + FileAccess.get_file_as_string("res://shaders/between/common.txt")
	for k in ["down", "slope", "patch", "dense", "final"]:
		var s := RDShaderSource.new()
		s.language = RenderingDevice.SHADER_LANGUAGE_GLSL
		s.source_compute = head + FileAccess.get_file_as_string("res://shaders/between/%s.txt" % k)
		var b := rd.shader_compile_spirv_from_source(s)
		if b.compile_error_compute != "":
			printerr("between ", k, ": ", b.compile_error_compute)
			continue
		var ok := rd.shader_create_from_spirv(b).is_valid()
		print("between ", k, " ", b.bytecode_compute.size(), " ", ok, " ", ResourceSaver.save(b, "res://shaders/between/%s.res" % k))
	quit()
	return true
