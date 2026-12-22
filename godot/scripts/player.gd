extends CharacterBody3D
## The player: walking, running, crouching, aiming over the right shoulder in
## third person (the web game's camera: main.js), and the AR-15 (weapons.js):
## 630 rounds a minute, 30 in the magazine, 150 more, hitscan with spread and kick.

const WALK := 2.6
const RUN := 5.0
const CROUCH_WALK := 1.25
const RPM := 630.0
const MAG := 30
const RANGE := 160.0
const SPREAD_HIP := 0.032
const SPREAD_AIM := 0.0045

signal shot_fired(from: Vector3, to: Vector3, hit: Dictionary)

var cam: Camera3D
var hero: Node3D
var hud: Node
var yaw := 1.5716
var pitch := 0.0
var aim := 0.0 # 0..1, eased
var crouch := 0.0
var aiming := false
var crouching := false
var running := false
var firing := false
var mag := MAG
var reserve := 150
var reload_t := -1.0
var health := 100.0
var dead := false
const SHOT_MASK := 1 | 16 # the yard and the soldiers' hit zones
var spread := 0.0
var _cool := 0.0
var _kick := Vector2.ZERO
var _flash: OmniLight3D
var _flash_t := 0.0
var _flash_mesh: MeshInstance3D
var _sparks: CPUParticles3D
var _tracer: MeshInstance3D
var _tracer_t := 0.0
var move_input := Vector2.ZERO # x right, y forward (touch stick or keys)
var look_sens := 0.0025
var mobile := false
var audio: Node
var _was_aim := false
var _was_crouch := false

func _ready() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	floor_snap_length = 0.3
	collision_layer = 2
	collision_mask = 1 | 4
	hero = Node3D.new()
	hero.set_script(load("res://scripts/hero.gd"))
	add_child(hero)
	cam = Camera3D.new()
	cam.top_level = true
	cam.near = 0.05
	cam.far = 900.0
	cam.cull_mask = 0xFFFFF
	add_child(cam)
	cam.current = true
	# the body's fill, from by the lens: only the body takes it (the web's withFill)
	var fill := OmniLight3D.new()
	fill.light_cull_mask = 8
	fill.light_color = Color(0.85, 0.88, 1.0)
	fill.light_energy = 0.6
	fill.omni_range = 7.0
	fill.omni_attenuation = 0.6
	fill.position = Vector3(0.3, 0.6, 0.4)
	cam.add_child(fill)
	# the shot's light and flash
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.72, 0.4)
	_flash.omni_range = 7.0
	_flash.light_energy = 0.0
	_flash.shadow_enabled = false
	add_child(_flash)
	_flash_mesh = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.22)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.albedo_color = Color(1.0, 0.75, 0.4)
	fm.albedo_texture = _radial_tex()
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = fm
	_flash_mesh.mesh = q
	_flash_mesh.top_level = true
	_flash_mesh.visible = false
	_flash_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flash_mesh)
	_sparks = CPUParticles3D.new()
	_sparks.top_level = true
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.amount = 14
	_sparks.lifetime = 0.35
	_sparks.explosiveness = 1.0
	_sparks.direction = Vector3(0, 0, 1)
	_sparks.spread = 50.0
	_sparks.initial_velocity_min = 2.0
	_sparks.initial_velocity_max = 6.0
	_sparks.gravity = Vector3(0, -9.8, 0)
	var sm := BoxMesh.new()
	sm.size = Vector3(0.012, 0.012, 0.05)
	var smm := StandardMaterial3D.new()
	smm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smm.albedo_color = Color(1.0, 0.7, 0.3)
	smm.emission_enabled = true
	smm.emission = Color(1.0, 0.6, 0.2)
	smm.emission_energy_multiplier = 6.0
	sm.material = smm
	_sparks.mesh = sm
	_sparks.particle_flag_align_y = true
	add_child(_sparks)
	_tracer = MeshInstance3D.new()
	_tracer.top_level = true
	var tm := ImmediateMesh.new()
	_tracer.mesh = tm
	var trm := StandardMaterial3D.new()
	trm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trm.albedo_color = Color(1.0, 0.8, 0.5, 0.5)
	trm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tracer.material_override = trm
	_tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tracer)

static func _radial_tex() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t

func _unhandled_input(e: InputEvent) -> void:
	if mobile:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(e.relative * look_sens * (1.0 - 0.45 * aim))
	elif e is InputEventMouseButton:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and e.pressed:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if e.button_index == MOUSE_BUTTON_LEFT:
			firing = e.pressed
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			aiming = e.pressed
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_R:
				reload()
			KEY_C, KEY_CTRL:
				crouching = not crouching

func look(d: Vector2) -> void:
	yaw -= d.x
	pitch = clampf(pitch - d.y, -1.2, 1.2)

func reload() -> void:
	if reload_t >= 0.0 or mag == MAG or reserve <= 0:
		return
	reload_t = 0.0
	hero.start_reload()
	if audio:
		audio.reload(hero.reload_len)

func _physics_process(dt: float) -> void:
	if not mobile:
		var k := Vector2.ZERO
		if Input.is_physical_key_pressed(KEY_W): k.y += 1
		if Input.is_physical_key_pressed(KEY_S): k.y -= 1
		if Input.is_physical_key_pressed(KEY_D): k.x += 1
		if Input.is_physical_key_pressed(KEY_A): k.x -= 1
		move_input = k.limit_length(1.0)
		running = Input.is_physical_key_pressed(KEY_SHIFT)
	if has_meta("force_move"):
		move_input = get_meta("force_move")
	if dead:
		move_input = Vector2.ZERO
		firing = false
		aiming = false
	aim = move_toward(aim, 1.0 if aiming and reload_t < 0.0 else 0.0, dt * 5.0)
	crouch = move_toward(crouch, 1.0 if crouching else 0.0, dt * 4.0)
	var run := running and not aiming and move_input.y > 0.3 and reload_t < 0.0
	var top := CROUCH_WALK * (0.75 if aiming else 1.0) if crouching else (WALK * 0.7 if aiming else (RUN if run else WALK))
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var want := (fwd * move_input.y + right * move_input.x) * top
	var hv := Vector3(velocity.x, 0, velocity.z)
	hv = hv.move_toward(want, dt * (14.0 if want.length() > hv.length() else 18.0))
	velocity.x = hv.x
	velocity.z = hv.z
	if not is_on_floor():
		velocity.y -= 9.8 * dt
	else:
		velocity.y = -0.1
	move_and_slide()
	# the body faces the look; the clips step in its frame
	hero.rotation.y = yaw
	var local := Vector2(hv.dot(right), hv.dot(fwd))
	hero.drive(local.y, local.x, aim, crouch, pitch)
	# the rifle
	_cool -= dt
	if reload_t >= 0.0:
		reload_t += dt
		if reload_t >= hero.reload_len * 0.85:
			var n: int = mini(MAG - mag, reserve)
			mag += n
			reserve -= n
			reload_t = -1.0
	elif firing and _cool <= 0.0 and not dead:
		if mag > 0:
			_fire()
			_cool = 60.0 / RPM
		else:
			if audio and reserve <= 0:
				audio.play("empty")
				_cool = 0.4
			reload()
	spread = move_toward(spread, 0.0, dt * 2.2)
	_kick = _kick.lerp(Vector2.ZERO, minf(1.0, dt * 10.0))
	_flash_t -= dt
	_flash.light_energy = 6.0 if _flash_t > 0.0 else 0.0
	_flash_mesh.visible = _flash_t > 0.0
	_tracer_t -= dt
	_tracer.visible = _tracer_t > 0.0
	_place_camera(dt)
	if audio:
		if aiming != _was_aim:
			audio.play("aim_on" if aiming else "aim_off")
		if crouching != _was_crouch:
			audio.play("crouch_down" if crouching else "crouch_up")
	_was_aim = aiming
	_was_crouch = crouching

var _cam_dist := 2.3
func _place_camera(dt: float) -> void:
	var a := aim * aim * (3.0 - 2.0 * aim)
	var side := 0.55 + a * 0.13
	var dist := (2.3 - crouch * 0.3) * (1.0 - a * 0.42)
	cam.fov = 60.0 / (1.0 + 0.32 * a) if not mobile else 64.0 / (1.0 + 0.32 * a)
	var p := pitch + _kick.y
	var f := Vector3(-sin(yaw) * cos(p), sin(p), -cos(yaw) * cos(p))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var pivot := global_position + Vector3(0, 1.42 - 0.36 * crouch + 0.24 + 0.1 - 0.18 * a, 0) + right * side
	# keep the lens off the walls behind
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, pivot.y - global_position.y, 0), pivot - f * (dist + 0.2), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var d := dist
	if hit:
		var full := (pivot - f * (dist + 0.2)) - (global_position + Vector3(0, pivot.y - global_position.y, 0))
		var got: float = (hit.position - (global_position + Vector3(0, pivot.y - global_position.y, 0))).length()
		d = maxf(0.25, dist * got / full.length() - 0.15)
	_cam_dist = d if d < _cam_dist else lerpf(_cam_dist, d, minf(1.0, dt * 6.0))
	cam.global_position = pivot - f * _cam_dist
	cam.look_at(cam.global_position + f, Vector3.UP)

## Where the crosshair is: the first thing along the view's centre.
func aim_point() -> Vector3:
	var from := cam.global_position
	var dir := -cam.global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(from + dir * (_cam_dist + 0.4), from + dir * 300.0, SHOT_MASK)
	q.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if hit else from + dir * 300.0

func _fire() -> void:
	mag -= 1
	if audio:
		audio.play("own_shot", -2.0, randf_range(0.97, 1.03))
	var mz: Transform3D = hero.muzzle_xform()
	var from := mz.origin
	var target := aim_point()
	var dir := (target - from).normalized()
	var s := lerpf(SPREAD_HIP, SPREAD_AIM, aim) * (1.0 + spread * 1.5)
	var b := Basis.looking_at(dir)
	var ang := randf() * TAU
	var r := sqrt(randf()) * s
	dir = (b * Vector3(cos(ang) * r, sin(ang) * r, -1.0)).normalized()
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * RANGE, SHOT_MASK)
	q.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var end: Vector3 = hit.position if hit else from + dir * RANGE
	spread = minf(1.0, spread + 0.11)
	# the kick (game.js player.jolt): up and a little sideways; about half of it
	# stays, the rest springs back
	var k := 1.0 - aim * 0.35
	var up := randf_range(0.010, 0.016) * k
	pitch += up * 0.45
	yaw += randf_range(-0.005, 0.005) * k * 0.45
	_kick.y += up * 0.55
	_flash_t = 0.05
	_flash.global_position = from
	_flash_mesh.global_position = from - dir * 0.02
	_flash_mesh.scale = Vector3.ONE * randf_range(0.7, 1.2)
	# the round's streak
	var im: ImmediateMesh = _tracer.mesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	im.surface_add_vertex(from + dir * 1.5)
	im.surface_add_vertex(end)
	im.surface_end()
	_tracer_t = 0.03
	if hit and not (hit.collider is Area3D):
		if audio and randf() < 0.5:
			audio.play_at("impact_metal" if hit.normal.y < 0.7 else "impact_ground", hit.position, -6.0 - minf(12.0, from.distance_to(hit.position) * 0.2))
		_sparks.global_position = hit.position + hit.normal * 0.02
		_sparks.direction = Vector3(0, 0, 1)
		_sparks.global_basis = Basis.looking_at(-hit.normal) if absf(hit.normal.y) < 0.99 else Basis.looking_at(-hit.normal, Vector3.FORWARD)
		_sparks.restart()
	if hit:
		var c: Object = hit.collider
		if c is Area3D and c.has_meta("enemy"):
			c.get_meta("enemy").take_hit(c.get_meta("zone"), c.get_meta("of"), c.get_meta("k"), dir, hit.position)
	shot_fired.emit(from, end, hit)
