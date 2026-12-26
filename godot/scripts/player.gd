class_name Player
extends CharacterBody3D
## The player (player.js, and main.js's cameras): a body in the physics world that walks, runs,
## crouches, slides and leans; the view from its eyes, with the weight of its steps, the wind
## and the recoil on it, or from a camera over its shoulder.

const WALK := 2.6
const RUN := 5.0
const CROUCH_WALK := 1.25
const EYE := 1.42
const CROUCH_DROP := 0.36
const SLIDE_T := 0.85
const ACCEL_G := 9.81
const JUMP := 3.35 # m/s: some 0.57 m, what a man gets off the ground in all his kit
const STEP := 0.38 # m a foot goes up by itself
const REACH := 1.95 # m the hands pull him up to

var game: Node
var hud: Node
var cam: Camera3D
var hero: Hero
var vm: ViewModel
var own_body: OwnBody

var yaw := PI / 2
var pitch := -0.03
var speed := 0.0
var phase := 0.0
var aiming := false
var dead := false
var crouch := 0.0
var lean_want := 0.0
var lean := 0.0
var run_latched := false
var gust := 0.0
var wind_k := 1.0
var mouse := false # the view is being turned by a mouse
var third := 1.0 # 0 the eyes .. 1 the shoulder
var pull := 3.0
var shake_k := 0.0
var underfoot := "" # "metal" inside a container

# what the screen's controls hand over
var in_move := Vector2.ZERO
var in_run := false
var in_look := Vector2.ZERO # pixels of turn since the last frame
var assist_slow := 1.0
var assist_turn := Vector2.ZERO
var force_move := Vector2.ZERO # (checks, and the benchmark's walk)

var crouch_on := false
var crouch_held := false
var _run_moved := false
var _slide_t := 0.0
var _slide_v := 0.0
var _slide_dir := Vector3.ZERO
var _slide_cool := 0.0
var _want := Vector2.ZERO
var _want_run := false
var _shape: CollisionShape3D
var _cap: CapsuleShape3D
var _yaw_s := yaw
var _pitch_s := pitch
var _yaw_c := yaw
var _pitch_c := pitch
var _kick := Vector3.ZERO
var _kick_v := Vector3.ZERO
var fwd := 0.0
var side := 0.0
var accel := 0.0
var turn := 0.0
var run := 0.0
var _tilt := 0.0
var _nod := 0.0
var _last_yaw := INF
var _last_fwd := 0.0
var _t := 0.0
var _noise := FastNoiseLite.new()
var _pivot := Vector3.INF
var _side := 1.0
var _eye_xf := Transform3D.IDENTITY
var _step_i := 0
var _fell := 0.0
var _drop := 0.0 # the view's dip as the feet land
var _was_floor := true
var _jump := false
var _air := 0.0 # s off the ground
var _air_v := Vector3.ZERO
var _push := Vector3.ZERO # a step into a blow
var _over := {} # what he climbs: from, to, its top, how long, on or over
var _over_t := -1.0
var _rise := 0.0 # what the eye still has to go up, or down, after a step

func _ready() -> void:
	collision_layer = Phys.PLAYER
	Phys.placed(self)
	collision_mask = Phys.walls | Phys.PROP | Phys.SOLDIER | Phys.LIMIT
	floor_snap_length = 0.3
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	_shape = CollisionShape3D.new()
	_cap = CapsuleShape3D.new()
	_cap.radius = 0.36
	_cap.height = 1.8
	_shape.shape = _cap
	_shape.position.y = 0.9
	add_child(_shape)
	_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	_noise.frequency = 1.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE

## The camera and the two bodies it can see; under `host`, whose nodes are placed every frame.
func rigs(host: Node3D) -> void:
	cam = Camera3D.new()
	cam.name = "Eye"
	cam.near = 0.04
	cam.far = 900.0
	cam.fov = 62.0
	cam.cull_mask = 0x1FFFFF & ~(1 << 10 | Floods.MIRRORED | Floods.PROXY) # (only the mirror sees those)
	host.add_child(cam)
	cam.current = true
	vm = ViewModel.new()
	vm.name = "ViewModel"
	cam.add_child(vm)
	hero = Hero.new()
	hero.name = "Hero"
	host.add_child(hero)
	own_body = OwnBody.new()
	own_body.name = "OwnBody"
	host.add_child(own_body)
	Floods.follow(vm, 1.0)
	Floods.follow(hero, 1.5, 0.9)
	Floods.follow(own_body, 1.5, 0.9)
	own_body.setup(hero)

func eye_h() -> float:
	return EYE - CROUCH_DROP * crouch - slide_k() * 0.38 - (tuck() * 0.3 if busy() else 0.0)

func at() -> Vector3:
	return get_global_transform_interpolated().origin if is_inside_tree() else global_position

func right_v() -> Vector3:
	return Vector3(cos(_yaw_s), 0, -sin(_yaw_s))

func eye() -> Vector3:
	return global_position + Vector3(0, eye_h(), 0) + right_v() * lean * 0.42

## What a round has to pass through to hurt: [a, b, radius].
func hit_body() -> Array:
	var p := global_position
	var o := right_v() * lean
	var top := eye_h()
	return [p + Vector3(0, 0.35, 0), p + Vector3(0, top + 0.02, 0) + o * 0.42, 0.26]

func slide_k() -> float:
	return clampf(minf(_slide_t / 0.2, (SLIDE_T - _slide_t) / 0.08 + 0.3), 0.0, 1.0) if _slide_t > 0.0 else 0.0

func crouching() -> bool:
	return crouch_on or crouch_held

func try_slide() -> bool:
	if dead or _slide_cool > 0.0 or speed < 3.6 or _want.length_squared() < 0.2 or not is_on_floor():
		return false
	_slide_t = SLIDE_T
	_slide_v = maxf(speed, RUN) * 1.3
	_slide_dir = Vector3(velocity.x, 0, velocity.z)
	if _slide_dir.length_squared() < 1e-4:
		_slide_dir = Vector3(-sin(yaw), 0, -cos(yaw))
	_slide_dir = _slide_dir.normalized()
	_slide_cool = 1.2
	crouch_on = true
	run_latched = false
	Sfx.ui("slide", -3.0, randf_range(0.95, 1.05))
	return true

## Climbing: both hands are taken.
func busy() -> bool:
	return _over_t >= 0.0

func lunge(d: Vector3, far: float) -> void:
	if is_on_floor() and far > 0.0:
		_push = d * minf(far, 0.75) / 0.09

## Off the ground; or over what is before him, or up onto it, if there is something to get over.
func jump() -> void:
	if dead or busy() or game.hit_t >= 0.0:
		return
	var w := _wall()
	if not w.is_empty():
		_over = w
		_over_t = 0.0
		_slide_t = 0.0
		if game.reload_t >= 0.0:
			vm.cancel_reload()
			game.reload_t = -1.0
		vm.ledge = w["edge"]
		Sfx.ui("gear", -3.0, 0.9)
		Sfx.step(global_position, true, 0.8, true)
		return
	if _air > 0.12 or _jump:
		return
	if crouching(): # (up first)
		crouch_on = false
		crouch_held = false
		return
	_jump = true

func _fits(at: Vector3, tall: float, way := Vector3.ZERO, wide := 0.27) -> bool:
	return Vault.fits(self, at, tall, way, wide)

## What there is to climb where he looks: nothing, or how it is done.
func _wall() -> Dictionary:
	var w := Vault.probe(self, facing(), STEP, REACH if is_on_floor() else REACH - 0.3, 1.15, Phys.PLAYER, Phys.LIMIT | Phys.SOLDIER)
	if not w.is_empty():
		w["v"] = 1.2 if w["on"] else clampf(speed, 2.2, RUN)
	return w

## The climb itself: up on the hands, the knees after them, and across.
func _climb(dt: float) -> void:
	_over_t += dt
	var u := minf(1.0, _over_t / float(_over["T"]))
	global_position = Vault.at(_over, u)
	vm.over = 1.0 if u > 0.04 and u < (0.72 if _over["on"] else 0.66) else 0.0
	velocity = Vector3.ZERO
	if u < 1.0:
		return
	_over_t = -1.0
	vm.over = 0.0
	_fell = 0.0
	speed = float(_over["v"])
	_air_v = (_over["f"] as Vector3) * speed
	velocity = _air_v - Vector3(0, 0.6, 0)
	if _over["on"]:
		Sfx.step(global_position, true, 0.9, true)
		if not _fits(global_position + Vector3(0, 0.03, 0), 1.75, Vector3.ZERO, 0.3): # (no room to stand)
			crouch_on = true
			crouch = 1.0

## How far his knees are up, for the body others see.
func tuck() -> float:
	if busy():
		return sin(PI * clampf(_over_t / float(_over["T"]), 0.0, 1.0))
	return minf(1.0, _air / 0.15) * 0.45 if _air > 0.08 else 0.0

func toggle_crouch() -> void:
	if busy():
		return
	if try_slide():
		return
	crouch_on = not (crouch_on or crouch_held)
	crouch_held = false
	if crouch_on:
		run_latched = false

func toggle_run() -> void:
	run_latched = not run_latched
	if run_latched:
		crouch_on = false

func jolt(p: float, y := 0.0, r := 0.0, keep := 0.35) -> void:
	_kick_v += Vector3(p, y, r) * 10.0
	pitch += p * keep
	yaw += y * keep

func shake(a: float) -> void:
	shake_k = minf(1.0, shake_k + a)

func facing() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))

func respawn(p: Vector3, heading: float) -> void:
	global_position = p
	velocity = Vector3.ZERO
	yaw = heading
	_yaw_s = yaw
	_yaw_c = yaw
	pitch = -0.03
	_pitch_s = pitch
	_pitch_c = pitch
	speed = 0.0
	dead = false
	crouch_on = false
	crouch_held = false
	run_latched = false
	lean_want = 0.0
	_slide_t = 0.0
	_over_t = -1.0
	vm.over = 0.0
	_jump = false
	_push = Vector3.ZERO
	_kick = Vector3.ZERO
	_kick_v = Vector3.ZERO
	_pivot = Vector3.INF
	_last_yaw = INF
	third = float(Settings.v["view"])
	reset_physics_interpolation()

func n1(x: float, seed: float) -> float:
	return clampf(_noise.get_noise_2d(x, seed * 13.7) * 1.9, -1.0, 1.0)

# ---------------------------------------------------------------- what is asked of the body
static func _dz(x: float) -> float:
	return 0.0 if absf(x) < 0.15 else signf(x) * (absf(x) - 0.15) / 0.85

## The right stick: fine near its middle, all of it at its rim.
static func _fine(x: float) -> float:
	var v := _dz(x)
	return v * (0.45 + 0.55 * absf(v))

func _ask(dt: float) -> void:
	var S := Settings.v
	var m := Vector2.ZERO # x right, y ahead
	var look := Vector2.ZERO
	var r := false
	if not dead:
		if hud == null or hud.playing():
			m.y += float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))
			m.x += float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
			if not S["sprintToggle"] and Input.is_physical_key_pressed(KEY_SHIFT):
				r = true
		m += in_move + force_move
		r = r or in_run or run_latched
		look += in_look
		for id in Input.get_connected_joypads():
			m.x += _dz(Input.get_joy_axis(id, JOY_AXIS_LEFT_X))
			m.y -= _dz(Input.get_joy_axis(id, JOY_AXIS_LEFT_Y))
			look.x += _fine(Input.get_joy_axis(id, JOY_AXIS_RIGHT_X)) * 900.0 * dt
			look.y += _fine(Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y)) * 600.0 * dt
			if Input.is_joy_button_pressed(id, JOY_BUTTON_LEFT_STICK):
				r = true
	in_look = Vector2.ZERO
	if r and m.length() > 0.05:
		crouch_on = false
		crouch_held = false
	if not run_latched:
		_run_moved = false
	elif m.length() > 0.05:
		_run_moved = true
	elif _run_moved and speed < 0.3:
		run_latched = false
		_run_moved = false
	_want = m.limit_length(1.0)
	_want_run = r
	# the view: a finer hand on the sight, and finer still through a strong scope
	var mag := vm.magnification() if vm and third < 0.5 else 1.0
	var zoom: float = 1.0 if not aiming else minf(1.0, 1.0 / sqrt(maxf(1.0, mag / 2.0)))
	var sens: float = (S["aimSens"] * zoom if aiming else 1.0) * S["sens"] * assist_slow
	var inv := -1.0 if S["invertY"] else 1.0
	yaw -= look.x * 0.0022 * sens
	pitch -= look.y * 0.0022 * sens * inv
	if not dead and S["gyro"] > 0 and (S["gyro"] == 2 or aiming):
		# the phone's own turn, in the picture's axes (Godot gives it already turned with the screen)
		var g := Input.get_gyroscope()
		var k: float = S["gyroSens"] * (0.8 if aiming else 1.0)
		yaw += g.y * dt * k
		pitch += g.x * dt * k * inv
	if not dead:
		yaw += assist_turn.x
		pitch += assist_turn.y
	assist_turn = Vector2.ZERO
	pitch = clampf(pitch, -1.15, 1.0)

# ---------------------------------------------------------------- the body
func _physics_process(dt: float) -> void:
	if game == null:
		return
	if busy():
		_climb(dt)
		return
	var len := _want.length()
	var want_c := 1.0 if crouching() and not dead else 0.0
	if want_c < 0.5 and crouch > 0.3 and test_move(global_transform, Vector3(0, 0.5, 0)):
		want_c = 1.0 # (no room to stand up)
	crouch += (want_c - crouch) * (1.0 - exp(-dt / 0.13))
	var h := 1.8 - 0.55 * maxf(crouch, slide_k())
	if absf(_cap.height - h) > 0.01:
		_cap.height = h
		_shape.position.y = h * 0.5
	var target := 0.0
	if not dead:
		if crouch > 0.5:
			target = CROUCH_WALK * (0.75 if aiming else 1.0)
		else:
			target = WALK * 0.7 if aiming else (RUN if _want_run else WALK)
		target *= minf(1.0, len)
	speed += (target - speed) * (1.0 - exp(-dt / (0.11 if target > speed else 0.07)))
	_slide_cool = maxf(0.0, _slide_cool - dt)
	var v := Vector3.ZERO
	if _slide_t > 0.0:
		_slide_t = maxf(0.0, _slide_t - dt)
		_slide_v *= exp(-dt * 1.6)
		speed = _slide_v
		v = _slide_dir * _slide_v
		if _slide_t == 0.0:
			speed = minf(speed, CROUCH_WALK)
		if game.site == null and randf() < dt * 26.0: # the water he throws up
			Fx.I.bit(global_position + Vector3(randf_range(-0.2, 0.2), 0.05, randf_range(-0.2, 0.2)) + _slide_dir * 0.6, _slide_dir * randf_range(1.5, 4.0) + Vector3(randf_range(-1, 1), randf_range(0.8, 2.2), randf_range(-1, 1)), 0.02, Vector3(0.6, 0.65, 0.7), 0.5, 0.5, 1.0)
	elif len > 0.01:
		var f := Vector3(-sin(yaw), 0, -cos(yaw))
		var r := Vector3(cos(yaw), 0, -sin(yaw))
		v = (f * _want.y + r * _want.x) / len * speed
	elif speed > 0.05:
		v = Vector3(velocity.x, 0, velocity.z).normalized() * speed
	# the wind pushes him inland in the open, a little
	if not game.site:
		v.z += 0.12 * gust * (1.0 if global_position.z < -36.0 else 0.2)
	if game.undead:
		v = game.undead.hold(global_position, v)
	_push *= exp(-dt / 0.09)
	v += _push
	# (standing still, only now and then does he feel for the ground and for what may push him)
	if game.site and _was_floor and speed < 0.01 and v.length_squared() < 1e-4 and not _jump and absf(fwd) + absf(side) < 0.01 and absf(accel) < 0.05 and run < 0.01 and Engine.get_physics_frames() % 6 != 0:
		return
	if is_on_floor():
		_air_v = v
		_air = 0.0
	else: # (in the air he goes on as he went, and steers it a little)
		_air += dt
		if _air > 0.1:
			_air_v = _air_v.lerp(v, 1.0 - exp(-dt / 0.5))
			v = _air_v
	velocity.x = v.x
	velocity.z = v.z
	if _jump:
		_jump = false
		velocity.y = JUMP
		_fell = 0.0
		_air = 0.13
		Sfx.ui("gear", -5.0, randf_range(0.95, 1.1))
		Sfx.step(global_position, true, 0.7, true)
	elif is_on_floor():
		if not _was_floor and _fell > 1.5:
			_drop = minf(0.25, _fell * 0.03)
			Sfx.step(global_position, true, 1.2, true)
		_fell = 0.0
		velocity.y = -0.2
	else:
		velocity.y -= ACCEL_G * dt
		_fell = maxf(_fell, -velocity.y)
	_was_floor = is_on_floor()
	var p0 := global_position
	if game.site:
		var rise := Phys.climb(self, dt)
		if rise > 0.0: # (the eye goes up after the feet, not with them)
			_rise -= rise
			reset_physics_interpolation()
	move_and_slide()
	if game.site and global_position != p0: # (a map's walls are thin sheets: nothing that presses on him is to put him through one)
		var c := Vector3(0, 0.6, 0)
		if not Phys.ray(self, p0 + c, global_position + c, Phys.HULL).is_empty():
			global_position = p0
	Enemy.shove_bodies(self, 140.0, dt)
	if global_position.y < game.abyss - 1.0 and not dead: # off the quay, into the sea
		game.hurt_player(999.0, global_position - Vector3(0, 0, 1))
	if not game.site:
		global_position.x = clampf(global_position.x, -190.0, 190.0)
		global_position.z = minf(global_position.z, 70.0)
	# what truly moved (walls stop it), in the body's frame
	var mv := (global_position - p0) / dt
	var fw := -sin(yaw) * mv.x - cos(yaw) * mv.z
	var sd := cos(yaw) * mv.x - sin(yaw) * mv.z
	var k := 1.0 - exp(-dt / 0.12)
	var ac := (fw - _last_fwd) / dt
	_last_fwd = fw
	fwd += (fw - fwd) * k
	side += (sd - side) * k
	accel += (clampf(ac, -14, 14) - accel) * (1.0 - exp(-dt / 0.08))
	run += ((1.0 if speed > 3.4 and not aiming and _slide_t <= 0.0 else 0.0) - run) * (1.0 - exp(-dt / 0.25))

# ---------------------------------------------------------------- the view
func _process(dt: float) -> void:
	if game == null or cam == null:
		return
	dt = minf(dt, 0.05)
	_ask(dt)
	_t += dt
	var bob_k: float = Settings.v["headBob"]
	if _last_yaw == INF:
		_last_yaw = yaw
	var tr := (yaw - _last_yaw) / dt if dt > 0.0 else 0.0
	_last_yaw = yaw
	turn += (clampf(tr, -8, 8) - turn) * (1.0 - exp(-dt / 0.1))
	# the kick: recoil and hits throw the view, then it settles
	var n := maxi(1, ceili(dt / 0.008))
	for i in n:
		_kick_v += (-90.0 * _kick - 13.0 * _kick_v) * dt / n
		_kick += _kick_v * dt / n
	# two bounces a stride and one sway
	var moving := Vector2(fwd, side).length()
	var freq := 2.6 if speed > 3.4 else (1.5 if crouch > 0.5 else 1.85)
	if _slide_t <= 0.0:
		phase += dt * freq * TAU * minf(1.0, moving / 1.2)
	var amp := minf(1.0, moving / 1.45) * (1.7 if speed > 3.4 else 1.0) * (0.55 if aiming else 1.0) * (1.0 - crouch * 0.35) * bob_k * (0.2 if third > 0.5 else 1.0) * (0.0 if _slide_t > 0.0 else 1.0)
	var bob := cos(phase) * 0.018 * amp
	var sway := sin(phase * 0.5) * 0.014 * amp
	var k := 1.0 - exp(-dt / 0.09)
	_yaw_s += (yaw - _yaw_s) * k
	_pitch_s += (pitch - _pitch_s) * k
	var kc := 1.0 if mouse else 1.0 - exp(-dt / 0.016) # (a thumb trembles; a mouse is taken at its word)
	_yaw_c += (yaw - _yaw_c) * kc
	_pitch_c += (pitch - _pitch_c) * kc
	# the wind leans on him, and buffets in the gusts; less inside a box
	gust = maxf(0.0, n1(_t * 0.33, 11)) * wind_k * Sfx.I.openness
	var buffet := (n1(_t * 9.7, 2) * 0.6 + n1(_t * 15.3, 4) * 0.4) * gust * 0.004 * bob_k
	var blow := n1(_t * 0.7, 9) * 0.006 * bob_k * Sfx.I.openness
	var ak := 0.4 if aiming else 1.0
	_tilt += (clampf((-side * 0.011 - turn * 0.012) * ak * bob_k, -0.05, 0.05) - _tilt) * (1.0 - exp(-dt / 0.14))
	_nod += (clampf(-accel * 0.0028, -0.025, 0.025) * bob_k * ak - _nod) * (1.0 - exp(-dt / 0.1))
	var land := pow(maxf(0.0, -cos(phase)), 6.0) * amp
	shake_k *= exp(-dt / 0.07)
	var sh := shake_k * maxf(bob_k, 0.3)
	_drop *= exp(-dt / 0.12)
	var dip := sin(minf(1.0, crouch) * PI) * 0.025 * (1.0 if crouching() else -0.4)
	# leaning out round a corner: not running, not into a wall
	var right := right_v()
	var body_at := at()
	_rise = clampf(_rise * exp(-dt / 0.07), -0.5, 0.5)
	body_at.y += _rise
	var want_l := 0.0 if dead or speed > 3.4 or _slide_t > 0.0 else lean_want
	if want_l != 0.0:
		var a := body_at + Vector3(0, eye_h(), 0)
		var w := Phys.ray(self, a, a + right * signf(want_l) * 0.68, Phys.SOLID)
		if not w.is_empty():
			want_l *= clampf((a.distance_to(w["position"]) - 0.26) / 0.42, 0.0, 1.0)
	lean += (want_l - lean) * (1.0 - exp(-dt / 0.11))
	var sk := slide_k()
	var e := Vector3(
		_pitch_c - tuck() * (0.1 if busy() else 0.0) + _kick.x + sin(phase) * 0.004 * amp - land * 0.006 + _nod + buffet * 0.7 + sin(_t * 91.0) * sh * 0.0035 - _drop * 0.4,
		_yaw_c + _kick.y + sin(phase * 0.5) * 0.012 * amp + buffet + sin(_t * 77.0 + 1.3) * sh * 0.003,
		_kick.z + sin(phase * 0.5) * 0.012 * amp + blow + buffet * 1.3 + _tilt - tuck() * (0.07 if busy() else 0.0) + sin(_t * 63.0 + 2.1) * sh * 0.005 - lean * 0.16 * (0.35 if third > 0.5 else 1.0) + sk * 0.06)
	var o := body_at + Vector3(0, eye_h() - dip + bob - land * 0.006 - _drop, 0) + right * (sway + lean * 0.42)
	if dead:
		o.y = maxf(body_at.y + 0.35, o.y - game.dead_t * 1.6) if third < 0.5 else o.y
	_eye_xf = Transform3D(Basis.from_euler(e, EULER_ORDER_YXZ), o)
	cam.global_transform = _eye_xf
	_shoulder(dt, body_at)
	_lens(dt)
	_bodies(dt, body_at)
	_steps()

func _lens(_dt: float) -> void:
	var a := smoothstep(0.0, 1.0, vm.aim)
	var hip := rad_to_deg(2.0 * atan(tan(deg_to_rad(Settings.v["fov"] / 2.0)) / 2.13))
	var mag := vm.magnification()
	var first := rad_to_deg(2.0 * atan(tan(deg_to_rad(hip / 2.0)) * pow(mag, -a)))
	var zoom := 1.0 + (minf(mag, 4.0) * 0.16 + 0.12) * a
	var behind := rad_to_deg(2.0 * atan(tan(deg_to_rad(Settings.v["fov"] * 0.56 / 2.0)) / zoom)) + run * 3.0
	cam.fov = lerpf(first, behind, smoothstep(0.0, 1.0, third))

## The camera over the shoulder: it follows with a little lag, is pulled in by what is behind
## it at once and let out slowly, and closes in over the shoulder at the sight.
func _shoulder(dt: float, body_at: Vector3) -> void:
	var S := Settings.v
	var want := 1.0 if S["view"] == 1 else 0.0
	third += (want - third) * (1.0 - exp(-dt / (0.14 if want > 0.0 else 0.08)))
	if absf(want - third) < 0.002:
		third = want
	if third <= 0.0:
		_pivot = Vector3.INF
		return
	var b := cam.global_transform.basis
	var f := -b.z
	var r := right_v()
	var y := body_at.y + eye_h() + 0.24
	if _pivot == Vector3.INF:
		_pivot = Vector3(body_at.x, y, body_at.z)
		pull = 3.0
	var kx := 1.0 - exp(-dt / 0.045)
	_pivot.x += (body_at.x - _pivot.x) * kx
	_pivot.z += (body_at.z - _pivot.z) * kx
	_pivot.y += (y - _pivot.y) * (1.0 - exp(-dt / 0.09))
	var a := smoothstep(0.0, 1.0, vm.aim)
	_side += (S["shoulder"] - _side) * (1.0 - exp(-dt / 0.12))
	var dist: float = (2.15 + run * 0.3 - crouch * 0.3) * S["tpDist"] * (1.0 - a * 0.36) + (1.4 if dead else 0.0)
	var sd := _side * (0.9 - a * 0.22) + lean * 0.42
	var s := _pivot + r * sd
	s.y += 0.14 - a * 0.06
	var ex: Array[RID] = [get_rid()]
	var o := Vector3(body_at.x, s.y, body_at.z) # (from himself, who is in no wall: what follows him late may be)
	s = o.lerp(s, _clear(o, s, 0.18, ex))
	var back := s - f * dist
	var d := dist * _clear(s, back, 0.14, ex) # (smaller than the one before, so that it touches nothing where it sets out)
	pull = d if d < pull else pull + (d - pull) * (1.0 - exp(-dt / 0.3))
	cam.global_position = cam.global_position.lerp(s - f * pull, smoothstep(0.0, 1.0, third))

## How much of a -> b a ball of radius r can go. One that touches something where it sets out goes through it, for the
## engine: beside a wall the view went into the house behind it. So the line itself is asked too, and stops as far
## from what it meets as the ball would.
var _feel := {} # the balls it has been asked of, kept: two each frame over the shoulder
func _clear(a: Vector3, b: Vector3, r: float, ex: Array[RID]) -> float:
	var long := a.distance_to(b)
	if long < 0.001:
		return 1.0
	var q: PhysicsShapeQueryParameters3D = _feel.get(r)
	if q == null:
		q = PhysicsShapeQueryParameters3D.new()
		var sp := SphereShape3D.new()
		sp.radius = r
		q.shape = sp
		q.collision_mask = Phys.SOLID
		q.exclude = ex
		_feel[r] = q
	q.transform = Transform3D(Basis.IDENTITY, a)
	q.motion = b - a
	var c := get_world_3d().direct_space_state.cast_motion(q)
	var most := c[0] if c.size() > 0 else 1.0
	var d := (b - a) / long
	var w := Phys.ray(self, a, b + d * r, Phys.SOLID, ex)
	if not w.is_empty():
		var off := r / maxf(0.1, absf(d.dot(w["normal"])))
		most = minf(most, maxf(0.0, a.distance_to(w["position"]) - off) / long)
	return most

## What the crosshair is on.
func aim_point() -> Vector3:
	var o := cam.global_position
	var f := -cam.global_transform.basis.z
	var w := Phys.ray(self, o + f * (pull if third > 0.5 else 0.1), o + f * 80.0, Phys.SOLID)
	var t := 80.0 if w.is_empty() else o.distance_to(w["position"])
	return o + f * maxf(t, (pull if third > 0.5 else 0.0) + 3.0)

func _bodies(dt: float, body_at: Vector3) -> void:
	var see_hero := third > 0.02 and pull > 0.45
	if dead and not hero.dead:
		hero.die(Vector3(randf() - 0.5, 0, 1), velocity)
	elif not dead and hero.dead:
		hero.reset()
	if not dead:
		hero.global_transform = Transform3D(Basis(Vector3.UP, _yaw_s), body_at)
	hero.shadow_only(not (see_hero or dead))
	var aimed := aim_point()
	hero.update(dt, {"fwd": fwd, "side": side, "aim": vm.aim, "pitch": pitch, "crouch": crouch, "run": run, "aim_at": aimed,
		"reload": game.reload_u(), "lean": lean, "slide": slide_k(), "throw": game.throw_u(), "throw_kind": game.throw_kind,
		"lit": game.beam.shining(), "tuck": tuck(), "hit": game.hit_u(), "hit_kind": game.hit_kind, "plate": game.plate_u(), "climb": _over["edge"] if busy() else null})
	var eyes := third < 0.35 and not dead
	vm.visible = eyes
	vm.update(dt, cam, {"aiming": aiming, "speed": moving_speed(), "phase": phase, "running": speed > 3.4, "crouch": crouch, "fwd": fwd, "side": side, "accel": accel,
		"far": aimed.distance_to(cam.global_position)})
	own_body.update(eyes and pitch < 0.1, _yaw_s, body_at, _eye_xf.origin, cam)

func moving_speed() -> float:
	return 0.0 if _slide_t > 0.0 else Vector2(fwd, side).length()

func _steps() -> void:
	var c := int(floorf(phase / PI * 0.5 + 0.25))
	if c == _step_i:
		return
	_step_i = c
	if dead or not is_on_floor() or moving_speed() < 0.4:
		return
	var running := speed > 3.4
	var loud := 1.0 if running else (0.35 if crouch > 0.5 else 0.7)
	Sfx.step(at(), running, loud, true)
	if underfoot == "metal":
		Sfx.at("clunk", at(), -16.0 + loud * 4.0, randf_range(1.2, 1.5), 2.5, 25.0)
	if running:
		Sfx.ui("gear", -9.0, randf_range(0.92, 1.1))
		for i in 5 if game.site == null else 0: # the puddle's spray off his boot
			Fx.I.bit(at() + Vector3(randf_range(-0.1, 0.1), 0.03, randf_range(-0.1, 0.1)), Vector3(randf_range(-0.9, 0.9), randf_range(0.6, 1.8), randf_range(-0.9, 0.9)) + velocity * 0.2, 0.012, Vector3(0.6, 0.65, 0.7), 0.45, 0.4, 1.0)
