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
var path := PackedVector3Array()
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
# how he gets about: as the player does (player.gd)
# (his legs are the player's: what the one can do, so can the other)
const WALK := Player.WALK
const RUN := Player.RUN
const CROUCH_WALK := Player.CROUCH_WALK
const STEP := Player.STEP
const VAULT := Player.REACH # the highest he gets over, or up onto
const SLIDE_T := Player.SLIDE_T
const JUMP := Player.JUMP
const LOW := 1.3 # what is worth crossing on his way: anything higher he climbs only to get at who is up there
const MAG := 30
const RELOAD_T := 2.5
const REACH := 1.5 # the butt of his rifle
var crouch := 0.0
var lean := 0.0
var kneels := false # he fires from a knee
var slid := -1.0
var over := {} # the wall he is going over
var over_t := -1.0
var hop := Vector3.ZERO # the wall he makes for, to go over it
var hop_cd := 0.0
var up_there := false # he makes for it to get up on it
var jump_cd := 0.0
var slide_cd := 0.0
var _side := Vector3.ZERO # the way he jumps
var _air := 0.0 # s off the ground
var _slide_v := 0.0
var goal := Vector3.ZERO
var mag := MAG
var reload_t := -1.0
var hit_t := -1.0
var hit_cd := 0.0
var running := false
var _turn_v := 0.0
var _shape: CollisionShape3D
var _cap: CapsuleShape3D

func setup(g: Node, p: CharacterBody3D, i: int) -> void:
	game = g
	player = p
	collision_layer = 0
	Phys.placed(self)
	collision_mask = Phys.walls | Phys.PROP | Phys.LIMIT
	floor_snap_length = 0.3
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	_shape = CollisionShape3D.new()
	_cap = CapsuleShape3D.new()
	_cap.radius = 0.32
	_cap.height = 1.8
	_shape.shape = _cap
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
	var how := Rules.now()
	skill = clampf(0.75 + wave * 0.07 * float(how["grow"]), 0.75, 1.5) * float(how["skill"])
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
	crouch = 0.0
	lean = 0.0
	kneels = false
	slid = -1.0
	over_t = -1.0
	hop = Vector3.ZERO
	hop_cd = randf_range(0.0, 2.0)
	up_there = false
	jump_cd = randf_range(2.0, 7.0)
	slide_cd = randf_range(1.0, 4.0)
	_air = 0.0
	mag = MAG
	reload_t = -1.0
	hit_t = -1.0
	_turn_v = 0.0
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
	return global_position + Vector3(0, 0.75 if downed else 1.55 - 0.42 * maxf(crouch, slide_k()), 0)

func slide_k() -> float:
	return 0.0 if slid < 0.0 else minf(1.0, slid / 0.1) * minf(1.0, (SLIDE_T - slid) / 0.2)

## Taken up with his legs or his hands: he neither fires nor turns about.
func busy() -> bool:
	return over_t >= 0.0 or slid >= 0.0

# ---------------------------------------------------------------- moving
var _mv := Vector2.ZERO

static func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func _follow() -> bool:
	if path_i >= path.size():
		return false
	var p := Vector2(global_position.x, global_position.z)
	var d := flat(path[path_i]).distance_to(p)
	while d < game.corner and path_i < path.size() - 1:
		path_i += 1
		d = flat(path[path_i]).distance_to(p)
	if d < 0.3:
		return false
	_mv = (flat(path[path_i]) - p) / d
	return true

static func long(way: PackedVector3Array) -> float:
	var l := 0.0
	for i in range(1, way.size()):
		l += way[i].distance_to(way[i - 1])
	return l

## The way to somewhere: round what is between or, where that is far longer, straight at a low wall and over it.
func way_to(to: Vector3) -> PackedVector3Array:
	var me := global_position
	goal = to
	hop = Vector3.ZERO
	up_there = false
	var pth: PackedVector3Array = game.find_path(me, to)
	var d := to - me
	d.y = 0.0
	var l := d.length()
	if body.W["legL"] + body.W["legR"] < 0.2:
		if l < 12.0 and _aloft(me) and absf(to.y - me.y) < 0.6 and _open(me, to): # (up there with him: straight at him, no way on the ground leads there)
			return PackedVector3Array([me, to])
		if to.y - me.y > 0.7 and l < 14.0 and (pth.size() < 2 or to.y - pth[pth.size() - 1].y > 0.7):
			# he stands on something: to the foot of it, and up
			var foot := pth[pth.size() - 1] if pth.size() > 1 else me
			var up := to - foot
			up.y = 0.0
			if up.length() < 4.5 and hop_cd <= 0.0:
				up_there = true
				hop = up.normalized() if up.length() > 0.1 else d.normalized()
				return pth if pth.size() > 1 else PackedVector3Array([me, me])
	if hop_cd > 0.0 or l < 1.6 or l > 16.0 or absf(to.y - me.y) > 0.6 or body.W["legL"] + body.W["legR"] > 0.2 or (pth.size() > 1 and long(pth) < l * 1.3 + 1.6):
		return pth
	d /= l
	var see := func(y: float) -> Dictionary: return Phys.ray(self, me + Vector3(0, y, 0), to + Vector3(0, y, 0), Phys.walls | Phys.PROP | Phys.LIMIT)
	var h: Dictionary = see.call(0.5)
	if h.is_empty() or not (see.call(1.5) as Dictionary).is_empty() or absf(h["normal"].y) > 0.5:
		return pth
	hop = d
	return PackedVector3Array([me, (h["position"] as Vector3) - d * 0.55 - Vector3(0, 0.5, 0)])

## Is he up on something, over the ground that ways are found on?
func _aloft(at: Vector3) -> bool:
	return at.y - (game.site.floor_at(at).y if game.site else 0.0) > 0.6

## Nothing between two places at the height of the knees, and something under the feet all along.
func _open(a: Vector3, b: Vector3) -> bool:
	if not Phys.ray(self, a + Vector3(0, 0.6, 0), b + Vector3(0, 0.6, 0), Phys.walls | Phys.PROP | Phys.LIMIT).is_empty():
		return false
	for k in [0.25, 0.5, 0.75]:
		var p := a.lerp(b, k)
		if Phys.ray(self, p + Vector3(0, 0.5, 0), p - Vector3(0, 0.8, 0), Phys.walls | Phys.PROP).is_empty():
			return false
	return true

## Is the player's gun on him?
func _in_sights(dist: float) -> bool:
	var to: Vector3 = (global_position + Vector3(0, 1.0, 0) - player.eye()).normalized()
	return dist < 45.0 and player.facing().dot(Vector3(to.x, 0, to.z).normalized()) > cos(atan2(1.1, dist))

## Out of the line of fire: off the ground and aside, as the player does it.
func _dodge(dx: float, dz: float, dist: float) -> void:
	if jump_cd > 0.0 or busy() or not is_on_floor() or crouch > 0.3 or hit_t >= 0.0 or body.W["legL"] + body.W["legR"] > 0.1:
		return
	jump_cd = randf_range(4.0, 9.0) if role == "rush" else randf_range(7.0, 15.0)
	var side := Vector3(-dz / dist, 0, dx / dist) * strafe
	if not Phys.ray(self, global_position + Vector3(0, 0.7, 0), global_position + Vector3(0, 0.7, 0) + side * 2.6, Phys.walls | Phys.PROP | Phys.LIMIT).is_empty() or not game.free_at(global_position + side * 2.2):
		return
	jump(side)

func jump(way := Vector3.ZERO) -> void:
	_side = way
	velocity = Vector3(way.x * maxf(speed, WALK), JUMP, way.z * maxf(speed, WALK))
	_air = 0.13
	Sfx.at("gear", global_position + Vector3(0, 1, 0), -4.0, randf_range(0.95, 1.1), 3.0, 25.0)

func slide() -> void:
	slid = 0.0
	slide_cd = randf_range(3.0, 7.0)
	_slide_v = maxf(speed, RUN) * 1.3
	Sfx.step(global_position, true, 1.0, true)

func go_cover(c: Dictionary, back := false) -> bool:
	var pth := way_to(c["cover"])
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
	var pth: PackedVector3Array = game.find_refuge(self)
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
	if body.W["unarmed"] or busy() or hit_t >= 0.0:
		return false
	if reload_t >= 0.0:
		return false
	if mag <= 0:
		reload()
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
			burst = mini(burst - 1, mag - 1)
			mag -= 1
			if burst <= 0:
				burst = 0
				burst_gap = randf_range(0.7, 1.6) / skill
				bursts += 1
		return true
	burst_gap -= dt
	if burst_gap <= 0.0:
		kneels = not downed and dist > 13.0 and randf() < 0.45 # (from a knee, the far shots)
		burst = 1 + randi() % 2 if downed else 3 + randi() % 3
		fire_t = 0.0
	return false

## A fresh magazine: out of sight first, if he can.
func reload() -> void:
	if reload_t >= 0.0 or body.W["unarmed"] or body.W["armL"] >= 0.5 or downed:
		mag = MAG if reload_t < 0.0 else mag # (one-handed on the ground, he makes do)
		return
	reload_t = 0.0
	burst = 0
	Sfx.at("reload_release", global_position + Vector3(0, 1.2, 0), -4.0, randf_range(0.95, 1.05), 2.5, 25.0)
	if mode == "peek":
		mode = "back"
		mode_t = 0.0
		cycles += 1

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
	path = PackedVector3Array()
	body.W["down"] = true
	body.W["low"] = 0.0
	var c: Dictionary = game.find_cover(self, false)
	slid = -1.0
	if over_t >= 0.0:
		over_t = -1.0
	reload_t = -1.0
	crawl = c["cover"] if not c.is_empty() and c["cover"].distance_to(global_position) < 6.0 else null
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
	var dist := maxf(Vector2(dx, dz).length(), 0.05)
	if over_t >= 0.0:
		_go_over(dt)
		return
	hop_cd = maxf(0.0, hop_cd - dt)
	hit_cd = maxf(0.0, hit_cd - dt)
	jump_cd = maxf(0.0, jump_cd - dt)
	slide_cd = maxf(0.0, slide_cd - dt)
	if reload_t >= 0.0:
		var was := reload_t
		reload_t += dt
		if was < 0.6 * RELOAD_T and reload_t >= 0.6 * RELOAD_T:
			Sfx.at("reload_seat", me + Vector3(0, 1.2, 0), -4.0, randf_range(0.95, 1.05), 2.5, 25.0)
		if reload_t >= RELOAD_T:
			reload_t = -1.0
			mag = MAG
	if hit_t >= 0.0:
		_strike(dt)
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
	var down_to := 0.0 # on his feet, or down on them
	var lean_to := 0.0
	var fast := false
	var w := body.W
	var to_last := atan2(-(last_seen.x - me.x), -(last_seen.z - me.z))
	var to_p := atan2(-dx, -dz)
	var to_p_pitch := atan2(player.eye().y - 0.1 - 1.45 - me.y, maxf(dist, 1.0))
	var here := Vector2(me.x, me.z)
	if downed:
		bleed -= dt
		if bleed <= 0.0:
			game.kill(self, Vector3.INF, Vector3.ZERO, false)
			return
		if crawl != null:
			var c := flat(crawl) - here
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
			var c := flat(cover) - here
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
			spd = RUN
			fast = true
			want = atan2(-mvx, -mvz)
			var left := flat(cover).distance_to(here)
			if slid < 0.0 and left < 3.0 and left > 1.2 and speed > 4.0 and path_i >= path.size() - 1 and hop == Vector3.ZERO and sees and not retreat and w["legL"] + w["legR"] < 0.1:
				slide() # (the last of it on his hip, under the fire)
		elif hop != Vector3.ZERO:
			_try_over()
		else:
			mode = "hide"
			mode_t = 0.0
			hide_t = randf_range(0.6, 1.6) * (2.0 if retreat else 1.0)
		if mode_t > (16.0 if w["unarmed"] else 9.0):
			leave_cover(1.0)
	elif mode == "hide" or mode == "back":
		if mode == "back":
			var c := flat(cover) - here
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
			down_to = 1.0 # down behind it
			hide_t -= dt
			if mag < 12 and not sees:
				reload()
			if reload_t >= 0.0:
				hide_t = maxf(hide_t, 0.3)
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
		# (out from behind it by no more than he has to: the trunk leant that way)
		var out := flat(peek) - flat(cover)
		lean_to = signf(out.x * cos(yaw) - out.y * sin(yaw)) * 0.8
		down_to = 1.0 if kneels else 0.0
		var c := flat(peek) - here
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
		if kneels and firing:
			down_to = 1.0
		if dist < REACH and hit_cd <= 0.0 and not w["unarmed"] and w["armR"] < 0.5 and absf(player.global_position.y - me.y) < 1.2:
			hit_t = 0.0
			hit_cd = randf_range(1.4, 2.4)
			burst = 0
			Sfx.at("butt", me + Vector3(0, 1.2, 0), 0.0, randf_range(0.9, 1.0), 3.0, 20.0)
		if dist > (12.0 if rush else 28.0):
			mvx = dx / dist
			mvz = dz / dist
			spd = 2.6 if rush else 1.8
			if down_to > 0.0:
				spd = 0.0
		elif dist < (4.0 if rush else 9.0):
			mvx = -dx / dist
			mvz = -dz / dist
			spd = 1.3
		elif not firing:
			mvx = -dz / dist * strafe
			mvz = dx / dist * strafe
			spd = 2.2 if rush else 1.5
		if dist > 2.5 and _in_sights(dist):
			_dodge(dx, dz, dist)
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
				var f := Vector3(pp.x + cos(y) * game.flank * flank_side + sin(y) * 4.0, pp.y, pp.z - sin(y) * game.flank * flank_side + cos(y) * 4.0)
				if Vector2(f.x - me.x, f.z - me.z).length() < 5.0 or mode_t > 25.0 or not game.free_at(f):
					flanked = true
				else:
					to = f
			var pth := way_to(to)
			if pth.size() > 1:
				path = pth
				path_i = 1
		# at a run while he is far or going round; rifle up and at a walk where he may meet him
		fast = dist > (12.0 if game.site else 20.0) or role == "flank" and not flanked or hop != Vector3.ZERO
		if up_there and hop != Vector3.ZERO and is_on_wall() and flat(goal).distance_to(here) < 5.0: # (at the foot of it already)
			hop = Vector3(goal.x - me.x, 0, goal.z - me.z).normalized()
			_try_over()
		elif _follow():
			mvx = _mv.x
			mvz = _mv.y
			spd = RUN * (0.92 if role == "cover" else 1.0) if fast else WALK
			want = atan2(-mvx, -mvz)
			if fast and slide_cd <= 0.0 and slid < 0.0 and speed > 4.0 and is_on_floor() and hop == Vector3.ZERO and _in_sights(dist) and w["legL"] + w["legR"] < 0.1 and flat(path[path_i]).distance_to(here) > 3.6:
				if randf() < 0.5:
					slide() # (across the open, under the player's gun)
				else:
					slide_cd = 1.5
		elif hop != Vector3.ZERO:
			_try_over()
		aim = 0.0 if fast else 1.0
		if mag < 12 and dist > 8.0:
			reload()
	if reload_t >= 0.0:
		aim = 0.0
		fast = false
		spd = minf(spd, WALK)
	if slid >= 0.0:
		slid += dt
		want = yaw
		_slide_v *= exp(-dt * 1.6)
		spd = _slide_v
		if slid >= SLIDE_T:
			slid = -1.0
			crouch = 1.0
	# he comes round as a body does: into the turn and out of it
	var turn := wrapf(want - yaw, -PI, PI)
	_turn_v += (clampf(turn * 9.0, -7.0, 7.0) - _turn_v) * (1.0 - exp(-dt / 0.07))
	yaw = wrapf(yaw + _turn_v * dt, -PI, PI)
	if fast and absf(turn) > 1.0:
		spd *= 0.5 # (not backwards or across at a run)
	crouch += (down_to - crouch) * (1.0 - exp(-dt / 0.13))
	lean += (lean_to - lean) * (1.0 - exp(-dt / 0.14))
	if crouch > 0.5 and slid < 0.0:
		spd = minf(spd, CROUCH_WALK)
	var h_c := 1.8 - 0.55 * maxf(crouch, slide_k())
	if absf(_cap.height - h_c) > 0.01:
		_cap.height = h_c
		_shape.position.y = h_c * 0.5
	var leg: float = maxf(w["legL"], w["legR"])
	if leg > 0.0:
		spd = minf(spd, 3.4 - 2.2 * leg) * (1.0 - 0.3 * leg)
		fast = false
	if not downed:
		var low := 1.0 if hp < 35.0 or w["unarmed"] else 0.0
		if w["unarmed"] and mode == "toCover" and leg < 0.3:
			low = 0.4 # (bent over, but he runs for it)
		elif low > 0.0:
			spd = minf(spd, 1.1)
		w["low"] = move_toward(w["low"], low, dt * 2.0)
	var sp := spd if downed else (spd * 0.3 if stagger > 0.0 else spd)
	speed += (sp - speed) * (1.0 - exp(-dt / (0.11 if sp > speed else 0.07)))
	# the others' bodies push him apart; a hit's shove dies away
	var apart := Vector3.ZERO
	for o in game.enemies:
		if o == self or not o.alive:
			continue
		var od: Vector3 = me - o.global_position
		if absf(od.x) >= 0.8 or absf(od.z) >= 0.8:
			continue
		od.y = 0.0
		var ol := od.length()
		if ol < 0.8 and ol > 1e-4:
			apart += od / ol * (0.8 - ol) * 4.0
	shove *= exp(-dt * 7.0)
	var to_v := Vector3(mvx, 0, mvz) * sp + shove + apart
	running = fast and speed > 3.4 and not sees_close(dist)
	var h := Vector3(velocity.x, 0, velocity.z)
	if is_on_floor() and velocity.y <= 0.0:
		if _air > 0.3:
			Sfx.step(global_position, true, 1.1, true)
		_air = 0.0
		h = h.move_toward(to_v, dt * 24.0)
		velocity.y = -0.2
	else: # (in the air he goes on as he went, and steers it a little)
		_air += dt
		h = h.lerp(to_v, 1.0 - exp(-dt / 0.5)) if _air > 0.1 else h
		velocity.y -= 9.81 * dt
	velocity.x = h.x
	velocity.z = h.z
	if game.site:
		Phys.climb(self, dt)
	move_and_slide()
	Enemy.shove_bodies(self, 60.0, dt)
	if global_position.y < game.abyss:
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

func sees_close(d: float) -> bool:
	return sees and d < 4.0

## At the wall he made for: over it, or up onto it, if it can be done; if not, round it like anyone.
func _try_over() -> void:
	var f := hop
	hop = Vector3.ZERO
	repath = 0.0
	hop_cd = 6.0
	yaw = atan2(-f.x, -f.z)
	var o := Vault.probe(self, f, STEP, VAULT if up_there else LOW, 1.3, Phys.SOLDIER, Phys.LIMIT | Phys.PLAYER)
	var good := not o.is_empty()
	if good and up_there:
		good = goal.y - global_position.y > 0.5 and float(o["floor"]) > global_position.y + 0.3
	elif good:
		good = not o["on"] and game.free_at(Vector3(o["to"].x, o["floor"], o["to"].z)) and absf(o["floor"] - global_position.y) < 0.7
	if good:
		over = o
		over_t = 0.0
		hop_cd = 0.4 if up_there else 1.5
		reload_t = -1.0 # (both hands)
		Sfx.at("gear", global_position + Vector3(0, 1, 0), 0.0, 0.9, 3.0, 25.0)
		return
	if up_there:
		hop_cd = 1.2 # (he looks for another side of it)
		up_there = false
		return
	var pth: PackedVector3Array = game.find_path(global_position, goal)
	if pth.size() > 1:
		path = pth
		path_i = 1

func _go_over(dt: float) -> void:
	over_t += dt
	var u := minf(1.0, over_t / float(over["T"]))
	global_position = Vault.at(over, u)
	velocity = (over["f"] as Vector3) * 2.5
	if u < 1.0:
		return
	over_t = -1.0
	speed = 1.2 if over["on"] else 3.0
	velocity.y = -0.6
	Sfx.step(global_position, true, 1.0, true)
	if over["on"]:
		path = PackedVector3Array()
		repath = 0.0
	else:
		var pth: PackedVector3Array = game.find_path(global_position, goal)
		if pth.size() > 1:
			path = pth
			path_i = 1
	last_pos = global_position
	stuck = 0.0

## The butt of his rifle, for who comes too near.
func _strike(dt: float) -> void:
	var was := hit_t
	hit_t += dt
	if was < 0.24 and hit_t >= 0.24:
		var d: Vector3 = player.global_position - global_position
		var f := Vector3(-sin(yaw), 0, -cos(yaw))
		if d.length() < REACH + 0.35 and f.dot(Vector3(d.x, 0, d.z).normalized()) > 0.6 and Phys.ray(self, global_position + Vector3(0, 1.3, 0), player.eye(), Phys.walls).is_empty():
			Sfx.at("hit", global_position + Vector3(0, 1.3, 0), 2.0, 0.8, 3.0, 20.0)
			game.hurt_player(roundf(randf_range(18.0, 26.0) * float(Rules.now()["dmg"])), global_position)
	if hit_t > 0.62:
		hit_t = -1.0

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

var _o := {} # what his body is told, the same one each time
func _draw(dt: float) -> void:
	var t := get_global_transform_interpolated() if dt > 0.002 else global_transform
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), t.origin)
	var c := cos(yaw)
	var s := sin(yaw)
	var vf := -velocity.x * s - velocity.z * c
	var vs := velocity.x * c - velocity.z * s
	var o := _o
	o["run"] = 1.0 if running and reload_t < 0.0 else 0.0
	o["crouch"] = crouch
	o["lean"] = lean
	o["slide"] = slide_k()
	o["reload"] = reload_t / RELOAD_T if reload_t >= 0.0 else -1.0
	o["hit"] = hit_t / 0.62 if hit_t >= 0.0 else -1.0
	o["tuck"] = 0.0
	o["climb"] = null
	o["aim_at"] = null
	if over_t >= 0.0:
		o["tuck"] = sin(PI * clampf(over_t / float(over["T"]), 0.0, 1.0))
		o["climb"] = over["edge"]
	elif _air > 0.08: # (his knees up, as the player's)
		o["tuck"] = minf(1.0, _air / 0.15) * 0.45
	if sees and aim > 0.5:
		o["aim_at"] = player.eye() - Vector3(0, 0.25, 0)
	body.update(dt, vf, vs, aim, pitch, o)

## The eye now, for all of them: where, which way, the cosine of what it takes in (and somewhat more).
static var _eye_at := Vector3.ZERO
static var _eye_to := Vector3.FORWARD
static var _eye_cos := -1.0
static var _eye_f := -1
static func _look(n: Node) -> void:
	_eye_f = Engine.get_process_frames()
	var c := n.get_viewport().get_camera_3d()
	_eye_cos = -1.0
	if c:
		var s := c.get_viewport().get_visible_rect().size
		var h := tan(deg_to_rad(c.fov * 0.5))
		_eye_at = c.global_position
		_eye_to = -c.global_basis.z
		_eye_cos = cos(minf(atan(h * sqrt(1.0 + pow(s.x / maxf(s.y, 1.0), 2.0))) + 0.12, PI * 0.5))

var _due := 0.0 # what has gone by since he was last moved as he looks
var _skip := 0
var _hid := false

## How often he has to be moved as he looks, his place apart: 1 each frame. Behind a wall, out of the
## picture or a dot in it, nobody can tell.
func _pace() -> int:
	if Engine.get_process_frames() != _eye_f:
		_look(self)
	var to := global_position + Vector3(0, 0.9, 0) - _eye_at
	var d := to.length()
	var hid := is_instance_valid(Seen.I) and not Seen.I.sees(global_position + Vector3(0, 0.95, 0), 1.0)
	if hid != _hid:
		_hid = hid
		body.visible = not hid
	if body._s_flash > 0.0:
		return 1
	if hid:
		return 6
	if d > 3.0 and to.dot(_eye_to) < d * _eye_cos:
		return 3
	return 2 if d > 45.0 else 1

func _process(dt: float) -> void:
	if alive:
		_due += minf(dt, 0.05)
		_skip += 1
		if _skip >= _pace():
			_draw(minf(_due, 0.1))
			_skip = 0
			_due = 0.0
		elif not _hid:
			body.global_position = get_global_transform_interpolated().origin
	elif dying:
		if _hid:
			_hid = false
			body.visible = true
		dead_t += dt
		body.update(dt, 0, 0, 0, 0)
