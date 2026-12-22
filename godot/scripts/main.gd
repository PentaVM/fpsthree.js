extends Node3D
## Operación Tifón (Godot): builds the yard, the sky and the storm, then the
## game. Command-line options after "--" for checks and lookdev:
##   --shot=<file.png>        render a few frames and save one, then quit
##   --cam=x,y,z,lx,ly,lz     a fixed camera for the shot
##   --mobile                 use the phone settings

var world: Node3D
var env: Environment
var mobile := false
var args := {}
var cam: Camera3D
var player: CharacterBody3D

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	mobile = OS.has_feature("mobile") or args.has("mobile")
	setup_environment()
	if mobile:
		# phones: the 3D at three quarters of the screen, sharpened back up
		get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		get_viewport().scaling_3d_scale = float(args.get("scale3d", "0.75"))
	var t0 := Time.get_ticks_msec()
	if ResourceLoader.exists("res://world/world.scn") and not args.has("rebuild"):
		# the yard as tools/bake_world.gd baked it
		world = load("res://world/world.scn").instantiate()
		add_child(world)
		world.adopt_baked(mobile)
	else:
		world = preload("res://scripts/world.gd").new()
		world.name = "World"
		world.LIGHT_DIV = float(args.get("ldiv", "60"))
		world.VFOG = float(args.get("vfog", "0.3"))
		add_child(world)
		world.build(mobile)
	var sm: ShaderMaterial = env.sky.sky_material
	var mp := []
	var mc := []
	for l in world.lamp_list:
		if l.kind == "halide":
			continue
		mp.append(Vector4(l.pos[0], float(l.pos[1]) + 0.4, l.pos[2], 0.0))
		mc.append(Vector3(l.color[0], l.color[1], l.color[2]))
	sm.set_shader_parameter("mast_count", mp.size())
	sm.set_shader_parameter("mast_pos", mp)
	sm.set_shader_parameter("mast_col", mc)
	sm.set_shader_parameter("env_gain", float(args.get("envg", "2.5")))
	print("world built in ", Time.get_ticks_msec() - t0, " ms")
	var mirror := preload("res://scripts/mirror.gd").new()
	mirror.name = "Mirror"
	add_child(mirror)
	mirror.setup(world.ground_mat, 0.35 if mobile else 0.5)
	if args.has("nomirror") and world.ground_mat:
		world.ground_mat.set_shader_parameter("mirror_on", 0.0)
	if args.has("cam"):
		cam = Camera3D.new()
		cam.fov = 62.0
		cam.near = 0.05
		cam.far = 900.0
		add_child(cam)
		cam.current = true
		var c: PackedFloat64Array = PackedFloat64Array(Array(args.cam.split(",")).map(func(s): return float(s)))
		cam.look_at_from_position(Vector3(c[0], c[1], c[2]), Vector3(c[3], c[4], c[5]), Vector3.UP)
	player = CharacterBody3D.new()
	player.set_script(preload("res://scripts/player.gd"))
	player.name = "Player"
	player.mobile = mobile
	add_child(player)
	player.global_position = world.spawn.pos
	player.yaw = world.spawn.yaw
	if cam:
		cam.current = true
	var hud := CanvasLayer.new()
	hud.set_script(preload("res://scripts/hud.gd"))
	hud.mobile = mobile
	hud.player = player
	add_child(hud)
	# checks: drive the player from the command line
	player.aiming = args.has("aim")
	player.crouching = args.has("crouch")
	player.pitch = float(args.get("pitch", "0"))
	if args.has("walk"):
		var w: PackedFloat64Array = PackedFloat64Array(Array(args.walk.split(",")).map(func(s): return float(s)))
		player.set_physics_process(true)
		player.set_meta("force_move", Vector2(w[0], w[1]))
	if args.has("fire"):
		player.firing = true
	if args.has("bakeanims"):
		# anims/hero.json -> anims/hero.res (compressed) and anims/hero_meta.tres
		var h: Node = player.hero
		for n in h.library.get_animation_list():
			h.library.get_animation(n).compress()
		print("lib ", ResourceSaver.save(h.library, "res://anims/hero.res", ResourceSaver.FLAG_COMPRESS))
		var m := JSONHolder.new()
		m.data = h.meta
		print("meta ", ResourceSaver.save(m, "res://anims/hero_meta.tres"))
		get_tree().quit()
		OS.kill(OS.get_process_id())
	if args.has("shot"):
		await shot(args.shot)

func shot(path: String) -> void:
	for i in int(args.get("frames", "30")):
		await get_tree().process_frame
		print("frame ", i, " ", Time.get_ticks_msec())
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", path, " ", RenderingServer.get_video_adapter_name())
	get_tree().quit()
	OS.kill(OS.get_process_id())  # lavapipe can hang tearing down

func setup_environment() -> void:
	env = Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/sky.gdshader")
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = float(args.get("amb", "1.0"))
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = float(args.get("exposure", "1.0"))
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.set_glow_level(0, 1.0)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(4, 0.8)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.09, 0.075, 0.065)
	env.fog_density = 0.012
	env.fog_sky_affect = 0.3
	if not mobile:
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = float(args.get("fogd", "0.015"))
		env.volumetric_fog_albedo = Color(0.85, 0.85, 0.85)
		env.volumetric_fog_anisotropy = 0.55
		env.volumetric_fog_length = 120.0
		env.volumetric_fog_ambient_inject = 0.2
		env.ssr_enabled = true
		env.ssr_max_steps = 48
		env.sdfgi_enabled = args.has("sdfgi")
		env.sdfgi_energy = 1.0
		env.sdfgi_use_occlusion = true
		env.ssao_enabled = true
		env.ssao_radius = 1.2
		env.ssao_intensity = 1.5
	var we := WorldEnvironment.new()
	we.environment = env
	# a camera's own exposure, lagging the way the web version's metering did
	var ca := CameraAttributesPractical.new()
	ca.auto_exposure_enabled = args.has("autoexp")
	ca.auto_exposure_speed = 0.6
	ca.auto_exposure_scale = float(args.get("exp", "0.35"))
	ca.auto_exposure_min_sensitivity = 50.0
	ca.auto_exposure_max_sensitivity = 3200.0
	we.camera_attributes = ca
	add_child(we)
