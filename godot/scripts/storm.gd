class_name Storm
extends Node3D
## The typhoon's weather (sky.js, main.js): squalls that swell and slacken, and the lightning
## inside the cloud deck: a flicker of two or three strokes that lights the yard and throws
## its shadows, then the thunder, as late as it is far.

const EVERY := 24.0
var game: Game
var env: Environment
var others: Array[Environment] = [] # (what else sees the sky: the wet ground's mirror)
var time := 0.0
var swell := 1.0
var power := 0.0
var still := false # (checks: no lightning)
var held := 0.0 # (checks: a stroke that stays)
var wet := true # it rains (weather.gd)
var calm := 0.45 # the wind's swell when it does not
var _next := 2.5
var _strokes := [] # [at, power]
var _at := -9.0
var _lit := false
var _dir := Vector3(0.3, 0.5, -0.8)
var _light: DirectionalLight3D
var _thunder := [] # [when, how far]
var _squall := false
var _bolt: MeshInstance3D
var _bolt_m: ShaderMaterial

func setup(g: Game, e: Environment) -> void:
	game = g
	env = e
	_next = 2.5 + randf() * 3.0
	_light = DirectionalLight3D.new()
	_light.light_color = Color(0.75, 0.82, 1.0)
	Weigh.add(_light)
	_light.shadow_enabled = true
	_light.shadow_caster_mask = Weather.CASTERS
	# (it is there for a twentieth of a second at a time: one map of all that is near, where there were
	# four, each with the whole yard drawn into it, just when the picture is brightest)
	_light.directional_shadow_max_distance = 60.0
	_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_light.visible = false
	add_child(_light)
	_bolt = MeshInstance3D.new()
	_bolt_m = ShaderMaterial.new()
	_bolt_m.shader = preload("res://shaders/bolt.gdshader")
	_bolt.material_override = _bolt_m
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt.visible = false
	_bolt.custom_aabb = AABB(Vector3(-900, -50, -900), Vector3(1800, 900, 1800))
	add_child(_bolt)

func strike() -> void:
	_at = time
	_dir = Vector3(cos(randf() * TAU) * 0.8, 0.35 + randf() * 0.4, -0.6 - randf() * 0.5).normalized()
	_strokes.clear()
	var s := 0.0
	for k in 2 + randi() % 2:
		_strokes.append([s, (1.0 if k == 0 else 0.5 + randf() * 0.6) * (0.5 + randf() * 0.8)])
		s += 0.34 + randf() * 0.12
	var km := 2.0 + randf() * 9.0
	_thunder.append([time + km / 0.34 * 0.55, km])
	# one in three leaves the cloud: a channel down to the sea, out past the quay
	_bolt.visible = randf() < 0.4
	if _bolt.visible:
		_fork(Vector3(_dir.x, 0, _dir.z).normalized() * randf_range(420, 640))

## The channel: a wandering line with branches, as wide as its glare on the lens.
func _fork(foot: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := foot.normalized().cross(Vector3.UP)
	_channel(st, foot + Vector3(0, 260, 0) + side * randf_range(-60, 60), foot + Vector3(0, -3, 0), side, 1.6, 1.0, 0)
	_bolt.mesh = st.commit()

func _channel(st: SurfaceTool, a: Vector3, b: Vector3, side: Vector3, w: float, k: float, depth: int) -> void:
	var n := 26 if depth == 0 else 9
	var p := a
	var off := 0.0
	for i in n:
		var u := (i + 1.0) / n
		off += randf_range(-1, 1) * a.distance_to(b) * 0.035
		var q := a.lerp(b, u) + side * off * (1.0 - u * u)
		var w0 := w * (1.0 - 0.5 * float(i) / n)
		for v in [[p, -1.0], [p, 1.0], [q, 1.0], [p, -1.0], [q, 1.0], [q, -1.0]]:
			st.set_uv(Vector2(v[1], k * (1.0 - (0.7 if depth else 0.0) * u)))
			st.add_vertex(v[0] + side * v[1] * w0 * 2.5)
		if depth < 2 and randf() < 0.24:
			var l := a.distance_to(b) * randf_range(0.15, 0.35)
			_channel(st, q, q + (Vector3.DOWN * randf_range(0.5, 1.0) + side * randf_range(-1, 1)).normalized() * l, side, w0 * 0.5, k * 0.45, depth + 1)
		p = q

var sky := 1.0 # (weather.gd: the skies were told by the lighter renderer; the other's day is a little brighter)

## The lit cloud over everything, not only what it throws a shadow from: k of its blue added
## to what the sky already gives.
func from_sky() -> void:
	var k := power * 0.09
	for v: Environment in [env] + others:
		if not v.has_meta("own"):
			v.set_meta("own", v.background_energy_multiplier)
		v.background_energy_multiplier = float(v.get_meta("own")) * (1.0 + k) * Weigh.k
	RenderingServer.global_shader_parameter_set("g_skylight", Vector4(0.7 * k, 0.8 * k, k, Weigh.k * sky)) # (skylight.gdshaderinc)

func _process(dt: float) -> void:
	time += dt
	RenderingServer.global_shader_parameter_set("g_time", fmod(time, 3600.0))
	swell = clampf(0.86 + 0.26 * sin(time * 0.041 + 0.6) + 0.13 * sin(time * 0.113 + 2.1), 0.55, 1.25) if wet else calm + 0.1 * sin(time * 0.07)
	RenderingServer.global_shader_parameter_set("g_rain", minf(1.25, 0.96 * swell) if wet else 0.0)
	if time > _next and not still and wet:
		strike()
		_next = time + EVERY * (0.7 + randf() * 0.8)
	power = 0.0
	for s in _strokes:
		var u: float = time - _at - s[0]
		if u >= 0.0 and u < 0.6:
			power = maxf(power, s[1] * exp(-u * 22.0))
	if held > 0.0:
		power = held
	if power < 0.012:
		power = 0.0
	RenderingServer.global_shader_parameter_set("g_strike", Vector4(_dir.x, _dir.y, _dir.z, power))
	_light.visible = power > 0.0
	if power > 0.0 or _lit:
		_lit = power > 0.0
		from_sky()
	if power > 0.0:
		_light.light_energy = power * 0.9
		_light.look_at_from_position(Vector3.ZERO, -Vector3(_dir.x, maxf(_dir.y, 0.45) * 1.3, _dir.z))
		_bolt_m.set_shader_parameter("k", power)
	elif _bolt.visible and time - _at > 1.4:
		_bolt.visible = false
	for i in range(_thunder.size() - 1, -1, -1):
		if time >= _thunder[i][0]:
			Sfx.thunder(_thunder[i][1])
			_thunder.remove_at(i)
	if game:
		game.storm = swell
		game.lightning(power)
		game.player.wind_k = swell
		Sfx.I.swell = swell
		var played := game.time - game.started
		if swell > 1.12 and not _squall:
			_squall = true
			if played > 30.0:
				game.hud.toast("LA TORMENTA ARRECIA", 1.6)
		elif swell < 0.95:
			_squall = false
