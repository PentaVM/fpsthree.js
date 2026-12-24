extends SceneTree
## What each material costs a pixel on a phone. Run on the open driver of the Adreno phones, made to say what it compiles
## each shader into (tools/README.md); no such phone is needed. Each shader is put on a plate in a small scene:
##     --script tools/price.gd -- --light=none|sun|torch|flash|fight  shader names…  (none named: all of them)

const DIRS := ["res://shaders", "res://shaders/map"]
var _mi: MeshInstance3D

func _initialize() -> void:
	_go()

func _go() -> void:
	var light := "none"
	var only := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--light="):
			light = a.trim_prefix("--light=")
		elif not a.begins_with("--"):
			only.append(a)
	for i in 4:
		RenderingServer.directional_soft_shadow_filter_set_quality(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality.mobile"))
	RenderingServer.global_shader_parameter_set("g_air_on", 1.0)
	root.msaa_3d = Viewport.MSAA_4X
	var w := WorldEnvironment.new()
	w.environment = Environment.new()
	w.environment.background_mode = Environment.BG_SKY
	w.environment.sky = Sky.new()
	w.environment.sky.sky_material = ProceduralSkyMaterial.new()
	w.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR # (as the game has it everywhere)
	w.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	root.add_child(w)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 3)
	root.add_child(cam)
	if light == "sun":
		var s := DirectionalLight3D.new()
		s.rotation = Vector3(-0.8, 0.4, 0)
		s.shadow_enabled = true
		s.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		s.directional_shadow_blend_splits = not OS.get_cmdline_user_args().has("--noblend")
		root.add_child(s)
	if light in ["torch", "fight"]:
		var t := SpotLight3D.new()
		t.position = Vector3(0, 0, 3)
		t.spot_range = 20.0
		t.spot_angle = 40.0
		t.shadow_enabled = true
		root.add_child(t)
	if light in ["flash", "fight"]:
		var f := OmniLight3D.new()
		f.position = Vector3(1, 0, 2)
		f.omni_range = 20.0
		f.shadow_enabled = true
		root.add_child(f)
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	quad.add_uv2 = true
	_mi = MeshInstance3D.new()
	_mi.mesh = quad
	_mi.visible = false
	root.add_child(_mi)
	for i in 6:
		await process_frame
	for d: String in DIRS:
		for f in DirAccess.get_files_at(d):
			if not f.ends_with(".gdshader") or not (only.is_empty() or f.get_basename() in only):
				continue
			if not FileAccess.get_file_as_string(d + "/" + f).contains("shader_type spatial"):
				continue
			var m := ShaderMaterial.new()
			m.shader = load(d + "/" + f)
			printerr("@@ ", (d + "/" + f).trim_prefix("res://shaders/").trim_suffix(".gdshader"))
			_mi.material_override = m
			_mi.visible = true
			for i in 3:
				await process_frame
			# (it is made aside: until nothing is being made any more)
			var was := -1
			var still := 0
			while still < 12:
				await create_timer(0.03).timeout
				var n := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW) + RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION) + RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE) + RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH)
				still = still + 1 if n == was else 0
				was = n
			_mi.visible = false
	printerr("@@ end")
	quit()
