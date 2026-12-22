class_name Enemy
extends CharacterBody3D
## One hostile soldier (game.js): how he fights is a small set of modes (hunt, run to cover,
## hide, lean out and fire, back in, down on the ground), driven by what he sees through the
## dark, the rain and the smoke, and by his wounds. He walks as a body in the physics world.

var game: Node
var player: CharacterBody3D
var body: Soldier
var alive := false
var dying := false
var hp := 100.0
var yaw := 0.0
var path := PackedVector2Array()
var path_i := 0
var repath := 0.0
var speed := 0.0
var aim := 0.0
var pitch := 0.0
var aim_t := 0.0
var burst := 0
var burst_gap := 0.0
var bursts := 0
var fire_t := 0.0
var sees := false
var see_t := 0.0
var last_seen := Vector3.ZERO
var last_seen_at := -99.0
var strafe := 1.0
var strafe_t := 0.0
var stuck := 0.0
var last_pos := Vector3.ZERO
var stagger := 0.0
var dead_t := 0.0
var skill := 1.0
var role := "cover"
var flank_side := 1.0
var flanked := false
var mode := "hunt"
var mode_t := 0.0
var cover: Variant = null
var peek: Variant = null
var cover_cd := 0.0
var cycles := 0
var fell_back := false
var retreat := false
var spotted := -99.0
var hide_t := 0.0
var downed := false
var bleed := 0.0
var crawl: Variant = null
var shove := Vector3.ZERO
var flash_t := 0.0 # marked on the radar by the lightning
var frozen := false # (checks: he stands still)
var _step_acc := 0.0
var _shape: CollisionShape3D

func setup(g: Node, p: CharacterBody3D, i: int) -> void:
	game = g
	player = p
	collision_layer = 0
	collision_mask = Phys.SOLID | Phys.PROP | Phys.LIMIT
	floor_snap_length = 0.3
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	_shape = CollisionShape3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.32
	c.height = 1.78
	_shape.shape = c
	_shape.position.y = 0.9
	add_child(_shape)
	body = Soldier.new()
	body.top_level = true
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(body)
	body.setup(i)
	body.visible = false
	set_physics_process(false)

func activate(at: Vector3, face: float, wave: int) -> void:
	alive = true
	dying = false
	body.reset()
	body.visible = true
	global_position = at
	velocity = Vector3.ZERO
	yaw = face
	shove = Vector3.ZERO
	downed = false
	crawl = null
	hp = 100.0
	sees = false
	see_t = randf() * 0.2
	aim_t = 0.0
	burst = 0
	burst_gap = randf_range(0.2, 1.0)
	stagger = 0.0
	stuck = 0.0
	dead_t = 0.0
	skill = clampf(0.75 + wave * 0.07, 0.75, 1.5)
	var r := randf()
	role = "rush" if wave >= 3 and r < 0.15 else ("flank" if wave >= 2 and r < 0.45 else "cover")
	flank_side = -1.0 if randf() < 0.5 else 1.0
	flanked = false
	mode = "hunt"
	mode_t = 0.0
	cover = null
	peek = null
	cover_cd = randf_range(0.5, 2.0)
	cycles = 0
	bursts = 0
	fell_back = false
	retreat = false
	spotted = -99.0
	flash_t = 0.0
	last_seen = player.global_position
	collision_layer = Phys.SOLDIER
	_shape.disabled = false
	reset_physics_interpolation()
	set_physics_process(true)
	_draw(0.001)

func die(point := Vector3.INF, j := Vector3.ZERO) -> void:
	alive = false
	dying = true
	hp = 0.0
	dead_t = 0.0
	collision_layer = 0
	_shape.disabled = true
	set_physics_process(false)
	body.die(Vector3(velocity.x, 0, velocity.z) + shove * 0.5, point, j)
	Sfx.at("body_fall", global_position, -3.0, randf_range(0.92, 1.08), 4.0, 60.0)

func bury() -> void:
	dying = false
	body.visible = false
	body.reset()

func eye() -> Vector3:
	return global_position + Vector3(0, 0.75 if downed else 1.55, 0)

# ---------------------------------------------------------------- moving
var _mv := Vector2.ZERO

func _follow() -> bool:
	if path_i >= path.size():
		return false
	var p := Vector2(global_position.x, global_position.z)
	var d := path[path_i].distance_to(p)
	while d < 0.7 and path_i < path.size() - 1:
		path_i += 1
		d = path[path_i].distance_to(p)
	if d < 0.3:
		return false
	_mv = (path[path_i] - p) / d
	return true

func go_cover(c: Dictionary, back := false) -> bool:
	var pth: PackedVector2Array = game.find_path(global_position, Vector3(c["cover"].x, 0, c["cover"].y))
	if pth.size() < 2 or pth.size() > 14:
		return false
	cover = c["cover"]
	peek = c["peek"]
	path = pth
	path_i = 1
	mode = "toCover"
	mode_t = 0.0
	cycles = 0
	retreat = back
	return true

## Without a rifle: to cover farther off or, with none at hand, wherever the player cannot see him.
func _run_off() -> void:
	var c: Dictionary = game.find_cover(self, true)
	if not c.is_empty() and go_cover(c, true):
		return
	var pth: PackedVector2Array = game.find_refuge(self)
	if pth.size() < 2:
		return
	cover = pth[pth.size() - 1]
	peek = cover
	path = pth
	path_i = 1
	mode = "toCover"
	mode_t = 0.0
	cycles = 0
	retreat = true

func leave_cover(wait := 2.0) -> void:
	cover = null
	peek = null
	mode = "hunt"
	mode_t = 0.0
	cover_cd = wait + randf() * 1.5
	repath = 0.0

func _engage(dt: float, dist: float) -> bool:
	if body.W["unarmed"]:
		return false
	aim_t += dt
	var slow: float = 1.0 + 1.2 * maxf(body.W["armR"], 0.8 if body.W["armL"] >= 0.5 else 0.0)
	if not (aim_t > (0.55 / skill) * slow * (1.6 if downed else 1.0) and stagger <= 0.0):
		return false
	if burst > 0:
		fire_t -= dt
		if fire_t <= 0.0:
			fire_t = 0.11
			game.enemy_shoot(self, dist)
			burst -= 1
			if burst == 0:
				burst_gap = randf_range(0.7, 1.6) / skill
				bursts += 1
		return true
	burst_gap -= dt
	if burst_gap <= 0.0:
		burst = 1 + randi() % 2 if downed else 3 + randi() % 3
		fire_t = 0.0
	return false

func wound(part: String, side: float, dmg: float) -> void:
	var w := body.W
	var s := "L" if side >= 0.0 else "R"
	if part in ["thigh", "shin", "foot"]:
		w["leg" + s] = minf(1.0, w["leg" + s] + dmg / 22.0)
	elif part in ["arm", "forearm"]:
		w["arm" + s] = minf(1.0, w["arm" + s] + dmg / 30.0)
	if w["legL"] + w["legR"] > 0.3 and role != "cover":
		role = "cover"
	if w["armR"] >= 0.9 and not w["unarmed"]:
		w["unarmed"] = true
		burst = 0
		game.callout(self, "hurt")
		_run_off()
	body.wounds(Vector3(velocity.x, 0, velocity.z))

func go_down() -> void:
	downed = true
	hp = randf_range(16, 26)
	bleed = randf_range(35, 55)
	burst = 0
	aim_t = 0.0
	stagger = 0.6
	mode = "down"
	path = PackedVector2Array()
	body.W["down"] = true
	body.W["low"] = 0.0
	var c: Dictionary = game.find_cover(self, false)
	crawl = c["cover"] if not c.is_empty() and c["cover"].distance_to(Vector2(global_position.x, global_position.z)) < 6.0 else null
	last_seen = player.global_position
	Sfx.at("body_fall", global_position, -7.0, 1.1, 4.0, 60.0)
	game.on_downed(self)

func _physics_process(dt: float) -> void:
	if not alive:
		return
	if frozen:
		speed = 0.0
		return
	var me := global_position
	var pp := player.global_position
	var dx := pp.x - me.x
	var dz := pp.z - me.z
	var dist := Vector2(dx, dz).length()
	see_t -= dt
	flash_t = maxf(0.0, flash_t - dt)
	if see_t <= 0.0:
		see_t = randf_range(0.2, 0.3)
		var see: bool = game.can_see(self, dist)
		if see and not sees and game.time - spotted > 8.0:
			spotted = game.time
			last_seen = pp
			game.callout(self, "contact")
		sees = see
		if see:
			last_seen = pp
			last_seen_at = game.time
	stagger = maxf(0.0, stagger - dt)
	strafe_t -= dt
	if strafe_t <= 0.0:
		strafe = -1.0 if randf() < 0.5 else 1.0
		strafe_t = randf_range(1.2, 3.0)
	cover_cd -= dt
	mode_t += dt
	var want := yaw
	var mvx := 0.0
	var mvz := 0.0
	var spd := 0.0
	aim = 0.0
	pitch = 0.0
	var w := body.W
	var to_last := atan2(-(last_seen.x - me.x), -(last_seen.z - me.z))
	var to_p := atan2(-dx, -dz)
	var to_p_pitch := atan2(player.eye().y - 0.1 - 1.45, maxf(dist, 1.0))
	var here := Vector2(me.x, me.z)
	if downed:
		bleed -= dt
		if bleed <= 0.0:
			game.kill(self, Vector3.INF, Vector3.ZERO, false)
			return
		if crawl != null:
			var c: Vector2 = crawl - here
			if c.length() > 0.3:
				c = c.normalized()
				mvx = c.x
				mvz = c.y
				spd = 0.35
			else:
				crawl = null
		want = to_last
		if sees:
			want = to_p
			pitch = to_p_pitch
			_engage(dt, dist)
		aim = 1.0
		w["low"] = 0.0
	elif hp < 45.0 and not fell_back and role != "rush":
		fell_back = true
		var c: Dictionary = game.find_cover(self, true)
		if not c.is_empty() and go_cover(c, true):
			game.callout(self, "hurt")
	if w["unarmed"] and mode != "toCover" and not downed:
		# no rifle: down behind his cover, watching; found there, he makes for another
		if cover != null:
			var c: Vector2 = cover - here
			if c.length() > 0.35:
				c = c.normalized()
				mvx = c.x
				mvz = c.y
				spd = 2.0
		want = to_last
		burst = 0
		if ((sees and dist < 8.0) or cover == null) and cover_cd <= 0.0:
			cover_cd = 4.0
			_run_off()
	elif mode == "toCover":
		if _follow():
			mvx = _mv.x
			mvz = _mv.y
			spd = 3.4
			want = atan2(-mvx, -mvz)
		else:
			mode = "hide"
			mode_t = 0.0
			hide_t = randf_range(0.6, 1.6) * (2.0 if retreat else 1.0)
		aim = 0.35
		if mode_t > (16.0 if w["unarmed"] else 9.0):
			leave_cover(1.0)
	elif mode == "hide" or mode == "back":
		if mode == "back":
			var c: Vector2 = cover - here
			if c.length() > 0.35:
				c = c.normalized()
				mvx = c.x
				mvz = c.y
				spd = 2.2
			else:
				mode = "hide"
				mode_t = 0.0
				hide_t = randf_range(0.8, 2.0) * (1.6 if retreat else 1.0)
		want = to_last
		aim = 0.5
		aim_t = maxf(0.0, aim_t - dt * 2.0)
		if mode == "hide":
			w["low"] = move_toward(w["low"], 0.75, dt * 2.0) # down behind it
			hide_t -= dt
			if sees and dist < 55.0:
				want = to_p
				pitch = to_p_pitch
				aim = 1.0
				_engage(dt, dist)
				if mode_t > 1.2:
					leave_cover(0.5)
			elif hide_t <= 0.0:
				if cycles >= 3 or dist < 10.0:
					leave_cover(2.0)
				else:
					mode = "peek"
					mode_t = 0.0
					bursts = 0
	elif mode == "peek":
		var c: Vector2 = peek - here
		if c.length() > 0.3:
			c = c.normalized()
			mvx = c.x
			mvz = c.y
			spd = 1.8
		aim = 1.0
		if sees:
			want = to_p
			pitch = to_p_pitch
			var firing := _engage(dt, dist)
			if not firing and (bursts >= 1 + (cycles & 1) or mode_t > 3.5):
				mode = "back"
				mode_t = 0.0
				cycles += 1
		else:
			want = to_last
			if mode_t > 1.6:
				leave_cover(0.5)
		if stagger > 0.0 and burst == 0 and mode == "peek":
			mode = "back"
			mode_t = 0.0
			cycles += 1
	elif not downed and sees and dist < 55.0:
		want = to_p
		pitch = to_p_pitch
		aim = 1.0
		var firing := _engage(dt, dist)
		var rush := role == "rush"
		if dist > (12.0 if rush else 28.0):
			mvx = dx / dist
			mvz = dz / dist
			spd = 2.6 if rush else 1.7
		elif dist < (4.0 if rush else 9.0):
			mvx = -dx / dist
			mvz = -dz / dist
			spd = 1.3
		elif not firing:
			mvx = -dz / dist * strafe
			mvz = dx / dist * strafe
			spd = 2.0 if rush else 1.1
		if not rush and cover_cd <= 0.0 and burst == 0:
			cover_cd = randf_range(3.0, 5.0)
			var c: Dictionary = game.find_cover(self, false)
			if not c.is_empty():
				go_cover(c)
	elif not downed:
		aim_t = maxf(0.0, aim_t - dt * 2.0)
		burst = 0
		repath -= dt
		if repath <= 0.0 or path.is_empty():
			repath = randf_range(1.6, 3.0)
			var to := last_seen
			if game.time - last_seen_at > 6.0:
				to = pp
			if role == "flank" and not flanked:
				var y: float = player.yaw
				var f := Vector3(pp.x + cos(y) * 13.0 * flank_side + sin(y) * 4.0, 0, pp.z - sin(y) * 13.0 * flank_side + cos(y) * 4.0)
				if Vector2(f.x - me.x, f.z - me.z).length() < 5.0 or mode_t > 25.0 or not game.free_at(f):
					flanked = true
				else:
					to = f
			var pth: PackedVector2Array = game.find_path(me, to)
			if pth.size() > 1:
				path = pth
				path_i = 1
		if _follow():
			mvx = _mv.x
			mvz = _mv.y
			spd = 3.3 if dist > 20.0 or role == "flank" else 2.2
			want = atan2(-mvx, -mvz)
		aim = 0.6 if dist < 30.0 else 0.0
	yaw = wrapf(yaw + clampf(wrapf(want - yaw, -PI, PI), -dt * 5.0, dt * 5.0), -PI, PI)
	var leg: float = maxf(w["legL"], w["legR"])
	if leg > 0.0:
		spd = minf(spd, 3.4 - 2.2 * leg) * (1.0 - 0.3 * leg)
	if not downed and mode != "hide":
		var low := 1.0 if hp < 35.0 or w["unarmed"] else 0.0
		if w["unarmed"] and mode == "toCover" and leg < 0.3:
			low = 0.4 # (bent over, but he runs for it)
		elif low > 0.0:
			spd = minf(spd, 1.1)
		w["low"] = move_toward(w["low"], low, dt * 2.0)
	var sp := spd if downed else (spd * 0.3 if stagger > 0.0 else spd)
	speed += (sp - speed) * (1.0 - exp(-dt / 0.2))
	# the others' bodies push him apart; a hit's shove dies away
	var apart := Vector3.ZERO
	for o in game.enemies:
		if o == self or not o.alive:
			continue
		var od: Vector3 = me - o.global_position
		od.y = 0.0
		var ol := od.length()
		if ol < 0.8 and ol > 1e-4:
			apart += od / ol * (0.8 - ol) * 4.0
	shove *= exp(-dt * 7.0)
	var to_v := Vector3(mvx, 0, mvz) * sp + shove + apart
	var h := Vector3(velocity.x, 0, velocity.z).lerp(to_v, 1.0 - exp(-dt / 0.09))
	velocity.x = h.x
	velocity.z = h.z
	velocity.y = -0.2 if is_on_floor() else velocity.y - 9.81 * dt
	move_and_slide()
	Enemy.shove_bodies(self, 60.0, dt)
	if global_position.y < -6.0:
		game.kill(self, Vector3.INF, Vector3.ZERO, false)
		return
	game.doors.bump(global_position)
	stuck += dt
	if stuck > 1.0:
		if global_position.distance_to(last_pos) < 0.25 and sp > 0.5:
			repath = 0.0
			if mode != "hunt" and not downed:
				leave_cover(1.0)
		last_pos = global_position
		stuck = 0.0
	# his boots
	var gs := Vector2(velocity.x, velocity.z).length()
	_step_acc += gs * dt
	if _step_acc > (1.15 if gs > 2.6 else 0.78):
		_step_acc = 0.0
		if not downed and dist < 30.0:
			Sfx.step(global_position, gs > 2.6, 0.8)

## A walking body leans on the loose things in its way.
static func shove_bodies(b: CharacterBody3D, force: float, dt: float) -> void:
	for i in b.get_slide_collision_count():
		var c := b.get_slide_collision(i)
		var r := c.get_collider() as RigidBody3D
		if r and not r.freeze:
			var n := -c.get_normal()
			n.y = 0.0
			if n.length_squared() < 0.01:
				continue
			n = n.normalized()
			var want := maxf(0.0, Vector3(b.velocity.x, 0, b.velocity.z).dot(n) - r.linear_velocity.dot(n))
			want = maxf(want, 0.35)
			r.sleeping = false
			r.apply_impulse(n * minf(want * r.mass, force * dt * 6.0), c.get_position() - r.global_position)

func _draw(dt: float) -> void:
	var t := get_global_transform_interpolated() if dt > 0.002 else global_transform
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), t.origin)
	var c := cos(yaw)
	var s := sin(yaw)
	var vf := -velocity.x * s - velocity.z * c
	var vs := velocity.x * c - velocity.z * s
	body.update(dt, vf, vs, aim, pitch)

func _process(dt: float) -> void:
	if alive:
		_draw(minf(dt, 0.05))
	elif dying:
		dead_t += dt
		body.update(dt, 0, 0, 0, 0)
