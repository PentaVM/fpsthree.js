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
var site: Site # the world, if it is one of the migrated maps and not the yard
var env: Environment
var seen: Seen
var herds: Herds # (its trees, one by one where they stand near)
var near: Near # (its pictures as large as they are seen)
var own: OwnLight # (its materials told of the lamps, where they light themselves)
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
var eye: Eye # the picture of the world: the window itself only finishes it
var _post_m: ShaderMaterial
var between: Between # the pictures made between two drawn ones
var _lens: SubViewport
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
	var place := Settings.place()
	setup_environment()
	var t0 := Time.get_ticks_msec()
	world = load(Site.file_of(place)).instantiate()
	site = world as Site
	OwnLight.begin(site)
	if site and not OwnLight.on and RenderingServer.get_current_rendering_method() == "mobile": # (before any of it is made ready to be drawn)
		site.engine_lit()
	Fx.site = site
	Phys.walls = Phys.HULL | Phys.DOOR if site else Phys.SOLID
	add_child(world)
	if site:
		site.prepare()
		_indoors()
	else:
		world.adopt_baked()
		world.prepare()
		_sky_lights()
	print("world built in ", Time.get_ticks_msec() - t0, " ms")
	# (what stands behind the walls is not drawn: known beforehand, or else by the engine, from real faces alone)
	var occ := world.scene_file_path.get_base_dir() + "/occ.res"
	if site and Seen.has(world) and not args.has("noocc") and not args.has("raysocc"):
		seen = Seen.new()
		seen.name = "Seen"
		if seen.setup(world):
			add_child(seen)
		else:
			seen = null
	if site and not args.has("noherds"):
		herds = Herds.new()
		herds.name = "Herds"
		herds.twice = 10.0 if Site.by_day(place) else 56.0 # (by night, as far as the torch: its shadows)
		add_child(herds)
		if not herds.setup(world, seen):
			herds.queue_free()
			herds = null
	if site and seen == null and ResourceLoader.exists(occ) and not args.has("noocc"):
		var oi := OccluderInstance3D.new()
		oi.name = "Hides"
		oi.occluder = load(occ)
		add_child(oi)
	# ---- what lives in the yard
	var fx := _add(Fx.new(), "Fx") as Fx
	_add(Sfx.new(), "Sfx")
	_add(Debris.new(), "Debris")
	_add(Bullets.new(), "Bullets")
	var nades := _add(Grenades.new(), "Grenades") as Grenades
	var lamps := _add(Lamps.new(), "Lamps") as Lamps
	var floods := _add(Floods.new(), "Floods") as Floods
	var doors := Hinged.new() if site and site.has_node("Doors") else Doors.new()
	var props := _add(Props.new(), "Props") as Props
	var lit := _add(Lit.new(), "Lit") as Lit
	_add(doors, "Doors")
	if site: # (none of the yard's own: its lamps, its rain and sea air, its containers' doors, its wet ground)
		Floods.I = null
		lit.bare()
		if doors is Hinged:
			doors.setup(site)
		else:
			doors.process_mode = Node.PROCESS_MODE_DISABLED
		Sfx.I.walls(site)
	else:
		lamps.setup(world)
		for l in world.find_children("*", "Light3D", true, false):
			Weigh.add(l)
		floods.setup(world)
		if not (args.has("nofog") or args.has("bare")):
			air = _add(Air.new(), "Air") as Air
			air.setup(world, lamps)
		doors.setup(world)
		if Seen.has(world) and not args.has("noocc"): # (now that what moves has left it: the stacks hide half the yard)
			seen = Seen.new()
			seen.name = "Seen"
			if seen.setup(world):
				add_child(seen)
			else:
				seen = null
		props.setup(world.loose)
		lit.setup(world)
		if not args.has("norain"):
			(_add(Rain.new(), "Rain") as Rain).setup(world)
		mirror = preload("res://scripts/mirror.gd").new()
		mirror.name = "Mirror"
		mirror.add_to_group(Eye.PICTURES)
		add_child(mirror)
		mirror.setup(world, float(args.get("mirror", "0.5")), mirror_env)
		if args.has("nomirror"):
			world.ground_mat.set_shader_parameter("mirror_on", 0.0)
	print("world ready in ", Time.get_ticks_msec() - t0, " ms")
	# ---- the player, his screen and the fight
	_post()
	player = _add(Player.new(), "Player") as Player
	player.yaw = world.spawn["yaw"]
	player.rigs(self)
	eye.use_occlusion_culling = has_node("Hides")
	if RenderingServer.get_rendering_device():
		if RenderingServer.get_current_rendering_method() == "mobile" or args.has("pre"):
			if not site:
				pre = 32.0
			if mirror:
				mirror.use_debanding = true
			eye.use_debanding = true
			env.glow_hdr_threshold = 0.65
		meter = Meter.new()
		if site:
			meter.pre = _weight()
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
	if OwnLight.on:
		own = OwnLight.new()
		own.setup(eye, game.beam, site)
		add_child(own)
	hud.boot(game)
	assist = _add(Assist.new(), "Assist") as Assist
	assist.setup(game, player, hud)
	bench = _add(Bench.new(), "Bench") as Bench
	bench.game = game
	bench.player = player
	bench.hud = hud
	bench.main = self
	hud.menu.bench = bench
	storm = _add(Storm.new(), "Storm") as Storm
	storm.setup(game, env)
	storm.others = [mirror_env]
	if site and Near.has(world) and not args.has("nonear"):
		near = Near.new()
		if near.setup(world, self):
			add_child(near)
		else:
			near = null
	storm.still = site != null or (args.has("shot") and not args.has("strike"))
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
		var q := Vector3(p[0], p[3] if p.size() > 3 else 0.0, p[1])
		player.respawn(site.floor_at(q) if site else q, p[2] if p.size() > 2 else player.yaw)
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
			var e := game.debug_spawn(ea[0], ea[1], ea[2] if ea.size() > 2 else 0.0)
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
		eye.debug_draw = int(args["draw"]) as Viewport.DebugDraw
	if args.has("nohud"):
		hud.visible = false
	if args.has("notorch"):
		game.beam.on = false
	for n in String(args.get("hide", "")).split(",", false):
		for c in find_children(n, "", true, false):
			(c as Node3D).process_mode = Node.PROCESS_MODE_DISABLED
			(c as Node3D).scale = Vector3.ONE * 0.0001
	if args.has("fast"): # (a quick look at what the hands hold: no fog, no mirror)
		env.ssr_enabled = false
		env.ssao_enabled = false
		if mirror:
			mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
		env.ambient_light_energy = 6.0
		env.tonemap_exposure = 2.0
	if args.has("bare"): # (lookdev: no yard, a plain grey room)
		world.visible = false
		get_node("Rain").visible = false
		get_node("Doors").visible = false
		get_node("Props").visible = args.has("props")
		if mirror:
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
	if site and (args.has("hide") or args.has("within")): # (what software can draw at all of a wood)
		var from := cam.global_position if cam else player.global_position
		for g: GeometryInstance3D in site.find_children("*", "GeometryInstance3D", true, false):
			var far := (g.global_transform * g.get_aabb()).grow(float(args.get("within", "1e9"))).has_point(from)
			g.visible = far and not Array(String(args.get("hide", "-")).split(",")).any(func(x: String) -> bool: return String(g.name).begins_with(x))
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
	for k in String(args.get("cams", "")).split(";", false).size(): # (more of them from other places, in the same run)
		var c := _nums(String(args["cams"]).split(";")[k])
		cam.look_at_from_position(Vector3(c[0], c[1], c[2]), Vector3(c[3], c[4], c[5]), Vector3.UP)
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(path.replace(".png", "_%d.png" % (k + 1)))
		print("SHOT %d at %d ms, meter %.2f exposure %.4f" % [k + 1, Time.get_ticks_msec(), meter.value, env.tonemap_exposure], _asked())
	if args.has("mirrorshot"):
		var mi: Image = mirror.get_texture().get_image()
		mi.convert(Image.FORMAT_RGBF) # (light, not a picture: as it is, in floats)
		FileAccess.open(path.replace(".png", "_mirror.raw"), FileAccess.WRITE).store_buffer(mi.get_data())
	print(">> meter ", meter.value if meter else INF, " exposure ", env.tonemap_exposure)
	var mb := func(k: int) -> int: return int(RenderingServer.get_rendering_info(k) / 1048576.0)
	print("MEMORY textures ", mb.call(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED), " buffers ", mb.call(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED), " all video ", mb.call(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED), " static ", int(OS.get_static_memory_usage() / 1048576.0), " MB")
	print("SHOT ", path, " ", RenderingServer.get_video_adapter_name(), " ", RenderingServer.get_current_rendering_method())
	get_tree().quit()
	OS.kill(OS.get_process_id())  # lavapipe can hang tearing down

## What the last picture asked of the card.
func _asked() -> String:
	var v := eye.get_viewport_rid()
	var o := ""
	for t in [[" seen", RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE], [" shadows", RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]]:
		o += "%s %d draws %d k triangles" % [t[0], RenderingServer.viewport_get_render_info(v, t[1], RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), RenderingServer.viewport_get_render_info(v, t[1], RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000]
	return o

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
	if _lum != INF: # (nothing has been metered yet)
		_lum += (seen - _lum) * (1.0 - exp(-dt / (1.6 if seen > _lum else 0.55)))
	var ev := clampf(-(_lum + log(Air.UNIT) / log(2.0)) + log(float(weather.now["grey"])) / log(2.0), -8.0, 5.5) + float(Settings.v["brightness"])
	if site:
		_expose_in(seen, dt)
		return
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

## In a migrated map the light it was made in is what it is seen by: the camera leaves its middle by
## no more than a stop or so, for a torch on a near wall or a blast.
var _in := 0.0
func _expose_in(seen: float, dt: float) -> void:
	var ev: Array = site.kind["ev"]
	var want := clampf((float(ev[3]) - seen) * (float(ev[4]) if ev.size() > 4 else 0.5), -float(ev[2]), float(ev[1])) if seen != INF else 0.0
	_in += (want - _in) * (1.0 - exp(-dt / (1.4 if want > _in else 0.4))) if not args.has("shot") else want - _in
	var gain := pow(2.0, float(ev[0]) + _in + float(Settings.v["brightness"])) * float(args.get("exposure", "1.0"))
	env.tonemap_exposure = gain / _weight()
	RenderingServer.global_shader_parameter_set("g_full", 0.8 / gain)
	# (what floats about the player and has no light baked for it takes that of the air where he is)
	var a := site.light_at(player.eye())
	var most := maxf(maxf(a.r, a.g), maxf(a.b, 1e-6))
	env.ambient_light_color = Color(a.r / most, a.g / most, a.b / most).linear_to_srgb()
	env.ambient_light_energy = most * _weight()

## What the light is weighed by before it is written (one where the renderer needs none of that).
func _weight() -> float:
	return pre if pre > 0.0 else 1.0

## The plain haze that the engine lays over its own materials, told to ours (haze.gdshaderinc): that of a map with
## no sea air, or of the wet ground's mirror.
var _mist_was := Vector4.INF
func _mist() -> void:
	var e := env if site else mirror_env
	var c := e.fog_light_color.srgb_to_linear() * e.fog_light_energy
	var now := Vector4(c.r, c.g, c.b, e.fog_density if e.fog_enabled and e.fog_mode == Environment.FOG_MODE_EXPONENTIAL else 0.0)
	if now != _mist_was:
		_mist_was = now
		RenderingServer.global_shader_parameter_set("g_mist", now)

## The surroundings of a map with walls and a roof: no sky, no sea haze.
func _indoors() -> void:
	env.background_mode = Environment.BG_COLOR
	env.background_color = site.kind["sky"]
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.glow_hdr_threshold = 1.0
	env.glow_hdr_luminance_cap = 12.0
	if RenderingServer.get_current_rendering_method() == "mobile":
		pre = pow(2.0, float(site.kind["ev"][0])) * (float(site.kind["ev"][5]) if site.kind["ev"].size() > 5 else 2.5) # (once: here the camera hardly moves)
		Weigh.by(pre)
		site.weigh(pre)
	RenderingServer.global_shader_parameter_set("g_pre", _weight())
	RenderingServer.global_shader_parameter_set("g_day", Vector4.ZERO)
	if site.get_meta("day"): # (the yard's own sky, with the sun where the shadows are baked for)
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/sky.gdshader")
		m.set_shader_parameter("kind", 2)
		m.set_shader_parameter("airy", 0.0)
		m.set_shader_parameter("seen", 900.0)
		var to: Vector3 = site.get_meta("moon", Vector3.UP)
		RenderingServer.global_shader_parameter_set("g_sun", Vector4(to.x, to.y, to.z, 1.0))
		env.sky = Sky.new()
		env.sky.sky_material = m
		env.sky.radiance_size = Sky.RADIANCE_SIZE_32
		env.background_mode = Environment.BG_SKY
		env.background_energy_multiplier = _weight()
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH # (none of it within the house, which is far darker)
		env.fog_depth_begin = 28.0
		env.fog_depth_end = 420.0
		env.fog_depth_curve = 0.8
		env.fog_light_color = (site.kind["fog"][0] as Color).linear_to_srgb()
		env.fog_light_energy = 80.0 * _weight()
		env.fog_density = site.kind["fog"][1]
		env.fog_sun_scatter = 0.0
		env.fog_sky_affect = 0.0
	if site.kind.has("night"): # (open to the sky)
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/map/night.gdshader")
		m.set_shader_parameter("gain", 80.0 * float(site.kind["night"]))
		m.set_shader_parameter("moon_to", site.get_meta("moon", Vector3.UP))
		m.set_shader_parameter("t_cloud", site.get_meta("clouds", null))
		env.sky = Sky.new()
		env.sky.sky_material = m
		env.sky.radiance_size = Sky.RADIANCE_SIZE_32
		env.background_mode = Environment.BG_SKY
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_light_color = (site.kind["fog"][0] as Color).linear_to_srgb()
		env.fog_light_energy = 80.0 * _weight()
		env.fog_density = site.kind["fog"][1]
		env.fog_sun_scatter = 0.0
		env.fog_sky_affect = 0.0
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		env.ssao_enabled = true
		env.ssao_radius = 0.8
		env.ssao_intensity = 1.2
	_plain = false

## «Resolución automática»: a step down when the frames come late and it is the card that is late, by as much as it is
## late; up again after a calm spell. Where the card says nothing of its time, by small steps.
var _gov := {"k": 1.0, "n": 0, "sum": 0.0, "skip": 2, "calm": 0, "wait": 4, "up": 0}
func _govern(dt: float) -> void:
	if not Settings.v["dynamicRes"] or dt <= 0.0 or dt > 0.25 or args.has("shot") or args.has("live") or (bench and bench.on):
		return
	var goal := 1000.0 / minf(float(Settings.v["goal"]), maxf(30.0, DisplayServer.screen_get_refresh_rate() if DisplayServer.screen_get_refresh_rate() > 0.0 else 60.0))
	_gov.n += 1
	_gov.sum += minf(dt * 1000.0, goal * 2.5) # (one frame held up by something else is not the card's doing)
	if _gov.sum < 900.0:
		return
	var mean: float = _gov.sum / _gov.n
	_gov.n = 0
	_gov.sum = 0.0
	if _gov.skip > 0:
		_gov.skip -= 1
		return
	var card := 0.0
	for v in [eye.get_viewport_rid(), get_viewport().get_viewport_rid()] + ([mirror.get_viewport_rid()] if mirror else []):
		RenderingServer.viewport_set_measure_render_time(v, true)
		card += RenderingServer.viewport_get_measured_render_time_gpu(v)
	if between.on: # (what one drawn takes is shared by all that are shown for it)
		card /= between.ways
	var was: float = _gov.k
	var k := was
	if mean > goal * 1.07:
		_gov.calm = 0
		if card < 1.0:
			k = was - (0.15 if mean > goal * 1.5 else 0.08)
		elif card > mean * 0.7: # (or it is the processor, and fewer points would not help it)
			k = was * clampf(sqrt(goal * 0.88 / card), 0.75, 0.95)
		if k != was and _gov.up > 0: # it had just gone up: back to where it went well, and longer until the next try
			k = was - 0.05
			_gov.up = 0
			_gov.wait = mini(80, _gov.wait * 2)
	elif was < 1.0:
		_gov.calm += 1
		if _gov.calm >= _gov.wait:
			_gov.calm = 0
			k = was + 0.05
			_gov.up = 4
	if _gov.up == 1: # (it held: the next step may come sooner)
		_gov.wait = maxi(5, _gov.wait / 2)
	_gov.up = maxi(0, _gov.up - 1)
	k = clampf(snappedf(k, 0.05), 0.6, 1.0)
	if k != was:
		_gov.k = k
		_gov.skip = 1
		Settings.v["res"] = k # (the next start begins here)
		_scale()

## Bodies move sixty times a second, and are drawn in between where they are by then. When pictures take longer than that,
## each had two or three of those steps to wait for, and was later still: then they move forty times a second.
var _beat_mean := 16.0
var _beat_wait := 3.0
func _beat(dt: float) -> void:
	if args.has("shot") or args.has("live") or args.has("test") or (bench and bench.on):
		return
	_beat_mean = lerpf(_beat_mean, minf(dt, 0.1) * 1000.0, 1.0 - exp(-dt / 0.8))
	_beat_wait -= dt
	if _beat_wait > 0.0:
		return
	var n := Engine.physics_ticks_per_second
	var to := 40 if _beat_mean > (18.5 if n < 60 else 21.0) else 60
	if to != n:
		Engine.physics_ticks_per_second = to
		_beat_wait = 3.0

func _scale() -> void:
	if not Settings.v["dynamicRes"]:
		_gov.k = 1.0
	# (Snapdragon GSR brings it to the screen's size: from no fewer than 500 lines. By itself it goes down no further than
	# six tenths, as it always did)
	var lines := maxf(float(get_window().size.y), 1.0)
	var k := maxf(Settings.v["resolution"] * Settings.v["gsr"], minf(Settings.v["resolution"], 500.0 / lines))
	eye.texture_mipmap_bias = clampf(log(k) / log(2.0), -1.0, 0.0) # (its textures as fine as at the full size)
	eye.sized(maxf(k * _gov.k, minf(k, maxf(0.6, 540.0 / lines))))
	_post_m.set_shader_parameter("grown", eye.grown())

var _scope_was := -1.0 # (what the finish has been told)
var _ring_was := -1.0
func _process(dt: float) -> void:
	if _lens.get_meta("on", false) and Engine.get_process_frames() % 2 == 0: # (it creeps: every other frame will do)
		_lens.render_target_update_mode = SubViewport.UPDATE_ONCE
	_govern(dt)
	_beat(dt)
	if args.has("trace"):
		print("frame %d at %d ms" % [Engine.get_process_frames(), Time.get_ticks_msec()])
	# this start has proved itself: the next may use the renderer the player chose
	_ran += minf(dt, 0.2)
	if not _proven and _ran > 12.0:
		_proven = true
		Quality.proven()
	_expose(dt)
	_mist()
	if air:
		air.thick(Settings.v["clarity"], storm.swell)
	var vm := player.vm
	var third := player.third
	var scope: float = Settings.v["scopeBlur"] * smoothstep(0.55, 1.0, vm.aim) * vm.scope_share() * (1.0 - third) if not player.dead else 0.0
	if scope != _scope_was:
		_scope_was = scope
		_post_m.set_shader_parameter("scope", scope)
	eye.soften(3 if _lens.get_meta("on", false) else (1 if scope > 0.0 else 0))
	var ring := vm.scope_radius()
	if ring != _ring_was:
		_ring_was = ring
		_post_m.set_shader_parameter("scope_r", ring)

func _exit_tree() -> void:
	Engine.physics_ticks_per_second = 60
	Mounts.drop()
	Weigh.drop()
	Lit.sparks.clear()
	Phys.walls = Phys.SOLID
	Fx.site = null
	Air.I = null

## From the start again, on the map now chosen.
static func go_to(tree: SceneTree) -> void:
	Settings.again = true
	tree.paused = false
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	tree.change_scene_to_file("res://boot.tscn")

## Out of the game. On a phone what was made of the card's programs since the start is kept first, and the engine is not
## taken down piece by piece (it stumbles at that): the system takes it all back at once.
static func leave(tree: SceneTree) -> void:
	Settings.write_json(Settings.PATH, Settings.kept_as())
	if not OS.has_feature("mobile"):
		tree.quit()
		return
	if Programs.made() > _kept_at + 8:
		var was := Programs.mark()
		Programs.keep()
		for i in 15:
			await tree.create_timer(0.3, true, false, true).timeout
			if Programs.trim() and Programs.mark() != was: # (the one now written, whole)
				break
	OS.kill(OS.get_process_id())

static var _kept_at := 0
## The programs' file, once it has been written (programs.gd).
func _trim() -> void:
	_kept_at = Programs.made()
	var i := 0
	while is_inside_tree():
		await get_tree().create_timer(2.0 if i < 15 else 20.0, true, false, true).timeout
		Programs.trim()
		i += 1

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		if hud and game and Settings.kept and hud.playing() and not game.dead:
			hud.menu.pause()
		if what == NOTIFICATION_APPLICATION_PAUSED:
			Settings.write_json(Settings.PATH, Settings.kept_as())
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
	if all:
		_gov.k = clampf(v["res"], 0.6, 1.0)
	if all or k in ["resolution", "dynamicRes", "gsr"]:
		_scale()
	if all or k == "between":
		between.choose(0 if args.has("shot") and not args.has("between") else int(v["between"]))
	if all or k == "edges":
		eye.msaa_3d = {4: Viewport.MSAA_4X, 2: Viewport.MSAA_2X}.get(v["edges"], Viewport.MSAA_DISABLED)
	if all or k == "maxFps":
		if args.has("fixed-fps"):
			Engine.max_fps = 0
		else:
			Engine.max_fps = int(v["maxFps"])
	if all or k == "torchShadow":
		game.beam.shades(v["torchShadow"])
	if k == "wetMirror":
		weather.apply()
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
	if k == "life" and game.full_hp != Rules.life() and not game.dead:
		game.hp *= Rules.life() / game.full_hp
		game.full_hp = Rules.life()
	if k in ["primary", "secondary"] and not (game.undead and not game.undead.free and (game.undead.level > 0 or game.kit.size() > 1)): # (what was bought stays)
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
	var k: float = Settings.v["wetLens"] if weather.wet else 0.0
	_post_m.set_shader_parameter("wet", k)
	var m: ShaderMaterial = _lens.get_child(0).material
	m.set_shader_parameter("wet", k)
	var vs := Vector2(get_window().size)
	m.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	_lens.set_meta("on", k > 0.0)

# ------------------------------------------------------------------- the picture
func _post() -> void:
	eye = Eye.new() # (after the wet ground's mirror and the haze: they are drawn in this order, and it reads them)
	add_child(eye)
	eye.setup(get_viewport())
	if site:
		eye.one_lamp()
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
	# the water on the lens: drawn apart and small (lens.gdshader)
	_lens = SubViewport.new()
	_lens.name = "Lens"
	_lens.add_to_group(Eye.PICTURES)
	_lens.size = Vector2i(640, 320)
	_lens.disable_3d = true
	_lens.use_hdr_2d = true
	_lens.transparent_bg = true
	_lens.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var g := ColorRect.new()
	g.size = _lens.size
	var gm := ShaderMaterial.new()
	gm.shader = preload("res://shaders/lens.gdshader")
	g.material = gm
	_lens.add_child(g)
	add_child(_lens)
	_post_m.set_shader_parameter("water", _lens.get_texture())
	_post_m.set_shader_parameter("screen", eye.get_texture())
	between = Between.new() # (after the eye, before those out of focus)
	add_child(between)
	between.setup(eye, _post_m)
	eye.blurs(_post_m, self)
	get_window().size_changed.connect(wet_lens)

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
	sm.set_shader_parameter("airy", 1.0)
	env.background_mode = Environment.BG_SKY
	# (what the sky gives each material asks for itself: skylight.gdshaderinc)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.BLACK
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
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
	(mirror_env.sky.sky_material as ShaderMaterial).set_shader_parameter("airy", 0.0)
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
