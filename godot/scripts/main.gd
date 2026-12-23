extends Node3D
## Operación Tifón (Godot): builds the yard, the sky and the storm, then the
## game. Command-line options after "--" for checks and lookdev:
##   --shot=<file.png>        render a few frames (--frames=n) and save one, then quit
##   --cam=x,y,z,lx,ly,lz     a fixed camera for the shot
##   --at=x,z,yaw             where the player stands
##   --touch                  the touch controls on screen
##   --set=key:value,...      settings for this run
##   --test=<name>            a scripted check (scripts/checks.gd)

var world: Node3D
var env: Environment
var mirror_env: Environment
var mobile := false
var args := {}
var cam: Camera3D
var player: Player
var game: Game
var hud: Hud
var storm: Storm
var weather: Weather
var mirror: SubViewport
var air: Air
var meter: Meter
var _lum := INF # the light the camera's exposure has settled on (log2)
var assist: Assist
var bench: Bench
var _post_m: ShaderMaterial
var _ran := 0.0
var _plain := false # (lookdev)
var _proven := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	mobile = OS.has_feature("mobile") or args.has("mobile")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Settings.kept = not (args.has("shot") or args.has("test"))
	Settings.boot(mobile)
	Progress.boot()
	if args.has("set"):
		for kv in String(args["set"]).split(","):
			var p := kv.split(":")
			var d: Variant = Settings.SPEC[p[0]][0]
			Settings.v[p[0]] = p[1] == "true" if d is bool else (p[1] if d is String else (int(p[1]) if d is int else float(p[1])))
	var fell_back := Quality.begin()
	if args.has("scale3d"): # (checks only)
		Settings.v["resolution"] = float(args["scale3d"])
	setup_environment()
	var t0 := Time.get_ticks_msec()
	world = load("res://world/world.scn").instantiate()
	add_child(world)
	world.adopt_baked()
	world.prepare()
	_sky_lights()
	print("world built in ", Time.get_ticks_msec() - t0, " ms")
	# ---- what lives in the yard
	var fx := _add(Fx.new(), "Fx") as Fx
	_add(Sfx.new(), "Sfx")
	_add(Debris.new(), "Debris")
	_add(Bullets.new(), "Bullets")
	var nades := _add(Grenades.new(), "Grenades") as Grenades
	var lamps := _add(Lamps.new(), "Lamps") as Lamps
	lamps.setup(world)
	for l in world.find_children("*", "Light3D", true, false):
		Weigh.add(l)
	(_add(Floods.new(), "Floods") as Floods).setup(world)
	if not (args.has("nofog") or args.has("bare")):
		air = _add(Air.new(), "Air") as Air
		air.setup(world, lamps)
	var doors := _add(Doors.new(), "Doors") as Doors
	doors.setup(world)
	var props := _add(Props.new(), "Props") as Props
	props.setup(world.loose)
	print("props in ", Time.get_ticks_msec() - t0, " ms")
	(_add(Lit.new(), "Lit") as Lit).setup(world)
	if not args.has("norain"):
		(_add(Rain.new(), "Rain") as Rain).setup(world)
	mirror = preload("res://scripts/mirror.gd").new()
	mirror.name = "Mirror"
	add_child(mirror)
	mirror.setup(world.ground_mat, 1.0, mirror_env) # the wet ground's reflection at full resolution
	if args.has("nomirror"):
		world.ground_mat.set_shader_parameter("mirror_on", 0.0)
	# ---- the player, his screen and the fight
	_post()
	player = _add(Player.new(), "Player") as Player
	player.yaw = world.spawn["yaw"]
	player.rigs(self)
	# (four samples an edge, on both renderers. Forward+ smoothed over time: that wiped the rain out of
	# the air and the ribs off the containers, and the lighter one looked the better of the two)
	get_viewport().msaa_3d = Viewport.MSAA_4X
	if RenderingServer.get_rendering_device():
		if RenderingServer.get_current_rendering_method() == "mobile" or args.has("pre"):
			pre = 32.0
			mirror.use_debanding = true
			get_viewport().use_debanding = true
			env.glow_hdr_threshold = 0.65
		meter = Meter.new()
		var comp := Compositor.new()
		comp.compositor_effects = [meter]
		player.cam.compositor = comp
	player.global_position = world.spawn["pos"]
	hud = Hud.new()
	hud.name = "Hud"
	hud.mobile = mobile or args.has("touch")
	hud.player = player
	hud.post = _post_m
	add_child(hud)
	game = Game.new()
	game.name = "Game"
	game.lamps = lamps
	game.doors = doors
	game.props = props
	game.nades = nades
	add_child(game)
	player.hud = hud
	game.setup(player, hud, world)
	player.game = game
	game.beam = _add(Beam.new(), "Beam") as Beam
	game.beam.game = game
	game.beam.player = player
	hud.boot(game)
	assist = _add(Assist.new(), "Assist") as Assist
	assist.setup(game, player, hud)
	bench = _add(Bench.new(), "Bench") as Bench
	bench.game = game
	bench.player = player
	bench.hud = hud
	hud.menu.bench = bench
	storm = _add(Storm.new(), "Storm") as Storm
	storm.setup(game, env)
	storm.others = [mirror_env]
	storm.still = args.has("shot") and not args.has("strike")
	weather = _add(Weather.new(), "Weather") as Weather
	weather.setup(self)
	var s: Dictionary = world.spawn
	player.respawn(s["pos"], s["yaw"])
	Settings.bus.changed.connect(func(k: String, _x: Variant) -> void: apply(k))
	apply("")
	if fell_back:
		hud.toast("El motor «Ultra» no pudo arrancar en este móvil: se usa «Alta»", 5.0)
	_options()
	if args.has("test"):
		var c := Checks.new()
		c.main = self
		add_child(c)
		c.run(args["test"])
	elif args.has("shot"):
		await shot(args["shot"])

func _add(n: Node, called: String) -> Node:
	n.name = called
	add_child(n)
	return n

## (checks) the player, the camera and the soldiers as the command line asks.
func _options() -> void:
	if args.has("at"):
		var p := _nums(args["at"])
		player.respawn(Vector3(p[0], 0.0, p[1]), p[2] if p.size() > 2 else player.yaw)
	player.pitch = float(args.get("pitch", player.pitch))
	if args.has("cam"):
		cam = Camera3D.new()
		cam.fov = 62.0
		cam.near = 0.05
		cam.far = 900.0
		cam.cull_mask = player.cam.cull_mask
		cam.compositor = player.cam.compositor
		add_child(cam)
		cam.current = true
		var c := _nums(args["cam"])
		cam.look_at_from_position(Vector3(c[0], c[1], c[2]), Vector3(c[3], c[4], c[5]), Vector3.UP)
	if args.has("enemyat"):
		for q in String(args["enemyat"]).split(";"):
			var ea := _nums(q)
			var e := game.debug_spawn(ea[0], ea[1])
			if args.has("freeze"):
				e.frozen = true
	if args.has("noenemies"):
		game.held_back = true
	if args.has("aim"):
		hud.aim = true
	if args.has("crouch"):
		player.crouch_on = true
	if args.has("walk"):
		var w := _nums(args["walk"])
		player.force_move = Vector2(w[0], w[1])
	if args.has("fire"):
		hud.firing = true
	if args.has("draw"): # (the engine's own views: 2 the light alone, 9 the shadow maps...)
		get_viewport().debug_draw = int(args["draw"]) as Viewport.DebugDraw
	if args.has("nohud"):
		hud.visible = false
	for n in String(args.get("hide", "")).split(",", false):
		for c in find_children(n, "", true, false):
			(c as Node3D).process_mode = Node.PROCESS_MODE_DISABLED
			(c as Node3D).scale = Vector3.ONE * 0.0001
	if args.has("fast"): # (a quick look at what the hands hold: no fog, no mirror)
		env.ssr_enabled = false
		env.ssao_enabled = false
		mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
		env.ambient_light_energy = 6.0
		env.tonemap_exposure = 2.0
	if args.has("bare"): # (lookdev: no yard, a plain grey room)
		world.visible = false
		get_node("Rain").visible = false
		get_node("Doors").visible = false
		get_node("Props").visible = args.has("props")
		mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
		env.ssr_enabled = false
		env.ssao_enabled = false
		env.fog_enabled = false
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.32, 0.34, 0.36)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.6, 0.65, 0.7)
		env.ambient_light_energy = 0.7
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(-0.8, 0.5 + player.yaw, 0)
		sun.shadow_enabled = args.has("sunshadow")
		add_child(sun)
		(get_node("Post") as CanvasLayer).visible = false
		_plain = true
	if args.has("allfloods"): # (as if no piece knew which floods reach it: tools/lit.gd)
		get_node("Floods").process_mode = Node.PROCESS_MODE_DISABLED
		for l in world.find_children("*", "SpotLight3D", false, false):
			l.light_cull_mask = 0xFFFFFFFF
	if args.has("ssr"):
		env.ssr_enabled = true
	if args.has("ssao"):
		env.ssao_enabled = true
	if args.has("strike"):
		storm._next = float(args["strike"]) * 0.05

func _nums(s: String) -> PackedFloat64Array:
	return PackedFloat64Array(Array(s.split(",")).map(func(x): return float(x)))

func shot(path: String) -> void:
	for i in int(args.get("frames", "30")):
		await get_tree().process_frame
		if args.has("times"):
			print("frame ", i, " ", Time.get_ticks_msec())
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	if args.has("mirrorshot"):
		var mi: Image = mirror.get_texture().get_image()
		mi.convert(Image.FORMAT_RGBF) # (light, not a picture: as it is, in floats)
		FileAccess.open(path.replace(".png", "_mirror.raw"), FileAccess.WRITE).store_buffer(mi.get_data())
	print(">> meter ", meter.value if meter else INF, " exposure ", env.tonemap_exposure)
	print("SHOT ", path, " ", RenderingServer.get_video_adapter_name(), " ", RenderingServer.get_current_rendering_method())
	get_tree().quit()
	OS.kill(OS.get_process_id())  # lavapipe can hang tearing down

var _weighed := false
var pre := 0.0 # what the light is written times (0: as it is)

## The camera body's exposure (post.js): the metered light pulled to a dark night's grey,
## slowly opening up into the dark, quicker to stop down for a flood.
func _expose(dt: float) -> void:
	if _plain:
		env.tonemap_exposure = 1.0
		return
	var seen := meter.value if meter else INF
	if seen == INF:
		seen = _lum
	if _lum == INF or args.has("shot"):
		_lum = seen
	_lum += (seen - _lum) * (1.0 - exp(-dt / (1.6 if seen > _lum else 0.55)))
	var ev := clampf(-(_lum + log(Air.UNIT) / log(2.0)) + log(float(weather.now["grey"])) / log(2.0), -8.0, 5.5) + float(Settings.v["brightness"])
	var gain := pow(2.0, ev) * Air.UNIT * 1.6 * 0.34 * float(args.get("exposure", "1.0"))
	# the lighter renderer keeps the picture in ten bits up to twice white, far too coarse for a
	# night's light as it is: there every light is weighed by the exposure before it is written
	if pre == 0.0:
		env.tonemap_exposure = gain
		RenderingServer.global_shader_parameter_set("g_full", 0.8 / gain)
		return
	# (and two and a half times that: its steps finer in the dark, its white still past the curve's shoulder)
	var want := gain * 2.5 if not args.has("pre") else float(args["pre"])
	if absf(pre / want - 1.0) > 0.004 or not _weighed:
		_weighed = true
		pre = want
		meter.pre = pre
		Weigh.by(pre)
		RenderingServer.global_shader_parameter_set("g_pre", pre)
		# (touching the haze has the engine work out all the light of that sky again: in steps, then,
		# and on the mirror's sky alone, a small one that does it by parts)
		if absf(mirror_env.fog_light_energy / pre - 1.0) > 0.12:
			mirror_env.fog_light_energy = pre
		if storm:
			storm.from_sky()
	env.tonemap_exposure = gain / pre

## «Resolución dinámica» (main.js govern): off unless the player asks for it. A step down when
## the frames come late, a step up after a calm spell; the picture's own size is never touched.
var _gov := {"k": 1.0, "n": 0, "sum": 0.0, "skip": 2, "calm": 0, "wait": 4}
func _govern(dt: float) -> void:
	if not Settings.v["dynamicRes"] or dt <= 0.0 or dt > 0.25 or args.has("shot"):
		return
	_gov.n += 1
	_gov.sum += dt
	if _gov.sum < 1.2:
		return
	var mean: float = _gov.sum / _gov.n
	_gov.n = 0
	_gov.sum = 0.0
	if _gov.skip > 0:
		_gov.skip -= 1
		return
	var was: float = _gov.k
	if mean > 0.0182:
		_gov.calm = 0
		_gov.k = maxf(0.7, was - (0.15 if mean > 0.025 else 0.08))
	elif mean < 0.0172:
		_gov.calm += 1
		if _gov.calm >= _gov.wait and was < 1.0:
			_gov.calm = 0
			_gov.wait = mini(20, _gov.wait * 2)
			_gov.k = minf(1.0, was + 0.08)
	if _gov.k != was:
		_gov.skip = 1
		_scale()

func _scale() -> void:
	var r: float = Settings.v["resolution"] * (_gov.k if Settings.v["dynamicRes"] else 1.0)
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if r < 0.999 else Viewport.SCALING_3D_MODE_BILINEAR
	get_viewport().scaling_3d_scale = r

func _process(dt: float) -> void:
	_govern(dt)
	if args.has("trace"):
		print("frame %d at %d ms" % [Engine.get_process_frames(), Time.get_ticks_msec()])
	# this start has proved itself: the next may use the renderer the player chose
	_ran += minf(dt, 0.2)
	if not _proven and _ran > 12.0:
		_proven = true
		Quality.proven()
	_expose(dt)
	if air:
		air.thick(Settings.v["clarity"], storm.swell)
	var vm := player.vm
	var third := player.third
	_post_m.set_shader_parameter("scope", Settings.v["scopeBlur"] * smoothstep(0.55, 1.0, vm.aim) * vm.scope_share() * (1.0 - third) if not player.dead else 0.0)
	_post_m.set_shader_parameter("scope_r", vm.scope_radius())

func _exit_tree() -> void:
	Mounts.drop()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		if hud and game and Settings.kept and hud.playing() and not game.dead:
			hud.menu.pause()
		if what == NOTIFICATION_APPLICATION_PAUSED:
			AudioServer.set_bus_mute(0, true)
	elif what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN]:
		AudioServer.set_bus_mute(0, false)
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST: # Android's back button
		if hud:
			hud.menu.back()

# ------------------------------------------------------------------- the settings, applied
func apply(k: String) -> void:
	var v: Dictionary = Settings.v
	var all := k == ""
	if all or k in ["brightness", "clarity", "bloom"]:
		var thin := 1.0 - 0.6 * (float(v["clarity"]) - 0.25)
		env.fog_density = 0.012 * thin
		mirror_env.fog_density = 0.006 * thin
		env.glow_enabled = v["bloom"] > 0.01
		env.glow_intensity = 0.6 * v["bloom"]
		_post_m.set_shader_parameter("lift", v["clarity"])
	if all or k in ["hour", "weather"]:
		weather.apply()
	if all or k in ["resolution", "dynamicRes"]:
		_scale()
	for p in [["sharpen", "sharpen"], ["grain", "grain"], ["vignette", "vig"], ["lens", "lens"]]:
		_post_m.set_shader_parameter(p[1], v[p[0]])
	wet_lens()
	Sfx.volume(v["volume"])
	player.vm.sway = v["weaponSway"]
	if all or k == "fit":
		Mounts.changed()
		player.vm.refit(all or game.paused)
		player.hero.refit()
	player.vm.carry = v["carry"]
	if k in ["primary", "secondary"]:
		game.loadout()
	if all or k in ["camo", "camo"]:
		var c: Dictionary = Progress.CAMOS.get(v["camo"] if Progress.unlocked("camo", v["camo"]) else "none", {})
		Looks.set_camo(c.get("cols", []), c.get("metal", 0.0))
	if k == "quality":
		Quality.write(v["quality"])

## The light has changed at a stroke: the camera takes it to be this until it has looked.
func lum(to: float) -> void:
	_lum = to
	if meter:
		meter.value = INF

## And here it takes in at once what the meter says.
func lum_now() -> void:
	if meter and meter.value != INF:
		_lum = meter.value

func wet_lens() -> void:
	_post_m.set_shader_parameter("wet", Settings.v["wetLens"] if weather.wet else 0.0)

# ------------------------------------------------------------------- the picture
func _post() -> void:
	var l := CanvasLayer.new()
	l.name = "Post"
	l.layer = 1
	add_child(l)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_m = ShaderMaterial.new()
	_post_m.shader = preload("res://shaders/post.gdshader")
	r.material = _post_m
	l.add_child(r)
	if args.has("nopost"):
		l.visible = false

func _sky_lights() -> void:
	for e: Environment in [env, mirror_env]:
		_sky_light(e.sky.sky_material)

func _sky_light(sm: ShaderMaterial) -> void:
	sm.set_shader_parameter("deck", float(args.get("deck", str(1.0 / Air.UNIT))))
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
	sm.set_shader_parameter("env_gain", float(args.get("envg", "0.13")))

func setup_environment() -> void:
	env = Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/sky.gdshader")
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = float(args.get("amb", "1.0"))
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# (the curve of the web's camera, Hable's, fitted: post.js tt_tonemap)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 2.4
	env.glow_enabled = true
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.2
	# (a flood is hundreds of times the white of the picture: let it all in and its glow washes the yard)
	env.glow_hdr_luminance_cap = float(args.get("cap", "0.08"))
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.set_glow_level(0, 1.0)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(4, 0.8)
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		# (no reflections worked out from the picture: the wet ground has a true mirror, and they lay over
		# it as a mist that hid its streaks)
		# (nor corners darkened from it: the yard's are worked out beforehand, tools/shade.gd, and no
		# difference could be found with and without, by day or by night)
		env.ssil_enabled = args.has("ssil")
		env.sdfgi_enabled = args.has("sdfgi")
		env.sdfgi_use_occlusion = true
	# the wet ground's mirror draws the yard again: without what no puddle shows, and as the
	# light it is (the camera's curve comes once, over the whole picture)
	mirror_env = env.duplicate()
	# (a sky of its own: two views that see one sky, each with its own exposure, have the engine
	# work out the light it gives again for each of them, every frame: half of the whole frame)
	mirror_env.sky = sky.duplicate()
	mirror_env.sky.sky_material = sm.duplicate()
	mirror_env.ssr_enabled = false
	mirror_env.ssao_enabled = false
	mirror_env.ssil_enabled = false
	mirror_env.sdfgi_enabled = false
	mirror_env.glow_enabled = false
	if RenderingServer.get_current_rendering_method() == "mobile": # (a picture in floats, as the mirror's, gets the sky's light there twice)
		mirror_env.background_energy_multiplier = 0.5
		(mirror_env.sky.sky_material as ShaderMaterial).set_shader_parameter("seen", 2.0)
		mirror_env.sky.radiance_size = Sky.RADIANCE_SIZE_128
		mirror_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	mirror_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	mirror_env.tonemap_exposure = 1.0
	mirror_env.fog_enabled = true
	mirror_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	mirror_env.fog_light_color = Color(0.012, 0.0095, 0.0075)
	mirror_env.fog_sky_affect = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
