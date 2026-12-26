class_name Zombie
extends Node3D
## One of the dead: what he is, what he is after and what is left of him. (He answers to what the game asks of a
## soldier: alive, sees, eye, hit_test...) He goes by the steps that were captured, turned to where the way leads;
## a hit bends him, a limb comes off by its own wounds, and a slow one stays down for good only without his head.

const TYPES := {
	"walker": {"clips": ["mummy", "drag", "dragR", "limp", "hurt", "clumsy", "sore", "slow"], "hp": 150.0, "body": 0.62, "rate": [0.95, 1.3], "dmg": 24.0, "again": 0.5, "turn": 2.6, "pay": 60},
	"runner": {"clips": ["run", "runB", "jog"], "hp": 85.0, "body": 1.0, "rate": [1.08, 1.3], "dmg": 16.0, "again": 0.0, "turn": 6.0, "pay": 80},
	"soldier": {"clips": ["limp", "clumsy", "jog"], "hp": 190.0, "body": 0.8, "rate": [1.0, 1.2], "dmg": 28.0, "again": 0.25, "turn": 3.2, "pay": 100},
	"boss": {"clips": ["clumsy"], "hp": 2600.0, "body": 0.8, "rate": [0.9, 0.95], "dmg": 45.0, "again": 0.0, "turn": 2.4, "pay": 1500},
}
const LIMB := {2: 70.0, 3: 45.0, 4: 70.0, 5: 45.0, 6: 105.0, 7: 60.0, 8: 105.0, 9: 60.0} # what each limb bears
const REACH := 1.25
const CORPSE_T := 60.0

var horde: Horde
var mode: Node # outbreak.gd: the ways, the boards, the money
var game: Node
var kind: Horde.Kind
var type := "walker"
var spec: Dictionary = TYPES["walker"]
var body: Zombie # (what a soldier keeps in a body of its own, he is himself)
var alive := false
var dying := false
var downed := false
var frozen := false
var hp := 100.0
var full := 100.0
var yaw := 0.0
var velocity := Vector3.ZERO
var shove := Vector3.ZERO
var stagger := 0.0
var sees := false
var see_t := 0.0
var last_seen := Vector3.ZERO
var repath := 0.0
var adrift := 0.0 # (for how long he has been far off and out of sight)
var flash_t := 0.0
var dead_t := 0.0
var aim_t := 0.0
var row := -1
var lost := 0
var doll: Doll
var size := 1.0
var state := "walk" # rise, walk, strike, tear, leap, down, melt, lie
var walk := ""
var target := Vector3.INF
var way := PackedVector3Array()
var way_i := 0
var room := 0 # (the zone he came in by)
var boards: Object = null # what he is tearing at
var helmet := 0.0
var plate := 0.0
var _mesh: MeshInstance3D
var _clip: Array = []
var _name := ""
var _f := 0.0
var _rate := 1.0
var _pace := 1.0
var _was_line := 0.0
var _mix := 0.0
var _mix_v := 5.0
var _bend := Vector3.ZERO
var _bend_v := Vector3.ZERO
var _look := Vector2.ZERO
var _wounds: Array = []
var _limb := {}
var _struck := false
var _done := {}
var _seed := 0.0
var _apart := Vector3.ZERO
var _wall_n := Vector3.ZERO
var _floor := 0.0
var _groan := 0.0
var _step_c := 0.0
var _melt: Array = []
var _melt_t := 0.0
var _rises := 0
var _stuck := 0.0
var _spot := Vector3.ZERO
var _tick := 0
var _hop: Array = []
var _climb := {} # what he is getting over, or up onto (Vault)
var _climb_t := 0.0
var entry: Barrier.Boards # the window he is to come in by: no way of the map goes through it

func setup(h: Horde, m: Node, g: Node) -> void:
	horde = h
	mode = m
	game = g
	body = self
	_mesh = MeshInstance3D.new()
	_mesh.custom_aabb = AABB(Vector3(-1.4, -0.4, -1.4), Vector3(2.8, 2.7, 2.8))
	add_child(_mesh)
	visible = false
	Floods.follow(self, 1.7, 0.9)

func activate(what: String, who: String, at: Vector3, face: float, level: int, how := "") -> bool:
	row = horde.take(self)
	if row < 0:
		return false
	type = what
	spec = TYPES[what]
	kind = horde.kind(who)
	_mesh.mesh = kind.body.mesh
	for i in _mesh.mesh.get_surface_count():
		_mesh.set_surface_override_material(i, kind.mats[i])
	_mesh.set_instance_shader_parameter("row", row)
	size = randf_range(0.95, 1.05) if what != "boss" else 1.36
	scale = Vector3.ONE * size
	full = float(spec["hp"]) * (1.0 + 0.10 * (level - 1)) * float(Rules.now()["tough"])
	hp = full
	helmet = 60.0 if what == "soldier" else 0.0
	plate = 220.0 if what == "soldier" else (400.0 if what == "boss" else 0.0)
	alive = true
	dying = false
	downed = false
	lost = 0
	_limb = {}
	_wounds = []
	_rises = 0
	dead_t = 0.0
	stagger = 0.0
	shove = Vector3.ZERO
	velocity = Vector3.ZERO
	_bend = Vector3.ZERO
	_bend_v = Vector3.ZERO
	_look = Vector2.ZERO
	sees = false
	see_t = 0.0
	repath = 0.0
	target = Vector3.INF
	way = PackedVector3Array()
	boards = null
	_hop = []
	_climb = {}
	_climb_t = randf()
	entry = null
	_seed = randf()
	_groan = randf_range(0.5, 5.0)
	_stuck = 0.0
	yaw = face
	global_position = at
	_floor = at.y
	last_seen = at
	var c: Array = spec["clips"]
	walk = c[randi() % c.size()]
	_pace = randf_range(spec["rate"][0], spec["rate"][1]) * minf(1.3, 1.0 + 0.025 * (level - 1))
	for i in range(2, OWN()):
		horde.put(row, i, 0, 0, 0, 0)
	_mix = 0.0
	if how == "rise":
		state = "rise"
		_play(["riseA", "riseB", "riseC"][randi() % 3], 0.0, randf_range(0.95, 1.25))
	else:
		state = "walk"
		_play(walk, 0.0, _pace)
		_f = randf() * _clip[1]
	_mesh.custom_aabb = AABB(Vector3(-1.4, -0.4, -1.4), Vector3(2.8, 2.7, 2.8))
	visible = true
	_put()
	return true

static func OWN() -> int:
	return Horde.OWN

func eye() -> Vector3:
	return global_position + Vector3(0, (0.4 if downed or state == "rise" else 1.55) * size, 0)

func body_pos() -> Vector3:
	return doll.where() if doll else global_position

func bury() -> void:
	alive = false
	dying = false
	visible = false
	if doll:
		doll.dispose()
		doll = null
	horde.give_back(row)
	row = -1

# ------------------------------------------------------------------- the movements
func _play(name: String, fade := 0.22, rate := 1.0) -> void:
	_was_line = _line()
	_mix = 1.0 if fade > 0.0 and not _clip.is_empty() else 0.0
	_mix_v = 1.0 / maxf(fade, 0.01)
	_clip = kind.body.clips[name]
	_name = name
	_f = 0.0
	_rate = rate
	_struck = false
	_done = {}

func _line() -> float:
	return _clip[0] + _f if not _clip.is_empty() else 0.0

## A moment more of what he is doing: how far it takes him, metres.
func _go(dt: float) -> float:
	var by := dt * Horde.FPS * _rate
	var go := kind.body.go
	var a := _far(go)
	_f += by
	var ran := 0.0
	var n: float = _clip[1]
	if _clip[2]:
		while _f >= n:
			_f -= n
			ran += float(_clip[3])
	else:
		_f = minf(_f, n - 1.0)
	_mix = maxf(0.0, _mix - dt * _mix_v)
	return (_far(go) + ran - a) * size

func _far(go: PackedFloat32Array) -> float:
	var l := _line()
	var i := int(l)
	return lerpf(go[i], go[mini(i + 1, go.size() - 1)], l - i)

func _over() -> bool:
	return not _clip[2] and _f >= _clip[1] - 1.5

func _put() -> void:
	horde.put(row, 0, _line(), _was_line, _mix, 1.0 if state in ["down", "lie", "melt"] else 0.0)
	horde.put(row, 1, _seed, float(lost), 0.0, 0.0)
	horde.put(row, 2, _bend.x, _bend.y, _bend.z, 0.0)
	horde.put(row, 3, -_look.y, _look.x, 0.0, 0.0)

# ------------------------------------------------------------------- what he does
func step(dt: float, pp: Vector3, i: int, frame: int) -> void:
	if state == "down" or state == "lie" or state == "melt":
		_fallen(dt)
		return
	if frozen:
		_go(0.0)
		_put()
		return
	var me := global_position
	var to := pp - me
	var flat := Vector2(to.x, to.z).length()
	flash_t = maxf(0.0, flash_t - dt * 0.7)
	stagger = maxf(0.0, stagger - dt)
	if (i + frame) % 7 == 0:
		_think(dt * 7.0, pp, to, flat)
	_groan -= dt
	if _groan <= 0.0:
		_groan = randf_range(3.5, 11.0) if type != "runner" else randf_range(2.0, 6.0)
		if flat < 38.0:
			mode.voice(self, "near" if flat < 7.0 else "idle")
	# ---- where he turns and how far the step takes him
	var goal := target if target != Vector3.INF else pp
	var g := goal - me
	var want := atan2(-g.x, -g.z)
	var turn: float = spec["turn"]
	var far := 0.0
	match state:
		"rise":
			far = _go(dt)
			turn = 0.0
			if _over():
				_walk()
		"walk":
			_rate = _pace * (0.35 if stagger > 0.0 else 1.0)
			far = _go(dt)
		"strike":
			far = _go(dt)
			want = atan2(-to.x, -to.z)
			turn = 4.0 if not _struck else 1.0
			if flat > 1.05 * size and not downed: # (he comes on as he strikes)
				far += dt * (1.1 if type != "runner" else 2.2) * (1.0 if not _struck else 0.2)
			if not _struck and _f >= (17.0 if not downed else 26.0):
				_struck = true
				_land_blow(to, flat)
			if _over() or (_struck and _f > (30.0 if type != "runner" else 24.0)):
				_walk()
		"tear":
			far = _go(dt)
			if boards == null or not boards.up():
				boards = null
				_walk()
			else:
				want = atan2(-(boards.at.x - me.x), -(boards.at.z - me.z))
				for f in [27, 50]:
					if _f >= f and not _done.has(f):
						_done[f] = true
						boards.tear(self)
				if _f < 5.0:
					_done.clear()
		"leap":
			var u := clampf(_f / (_clip[1] - 1.0), 0.0, 1.0)
			_go(dt)
			var over: float = _hop[3] # (over a sill he goes up, and folds under the head of the window)
			global_position = (_hop[0] as Vector3).lerp(_hop[1], u) + Vector3(0, sin(PI * clampf((u - 0.12) / 0.76, 0.0, 1.0)) * over * 0.72, 0)
			_floor = (_hop[1] as Vector3).y if u > 0.7 else global_position.y
			if not _climb.is_empty():
				global_position = Vault.at(_climb, u)
				_floor = float(_climb["floor"]) if u > 0.7 else global_position.y
				if u > 0.15 and u < 0.6: # (bent over the edge as he comes up it)
					_bend_v += global_basis.inverse() * Vector3.UP.cross(_climb["f"]).normalized() * size * dt * 90.0
			if over > 0.2 and u > 0.1 and u < 0.62:
				_bend_v += global_basis.inverse() * Vector3.UP.cross((_hop[1] - _hop[0]) * Vector3(1, 0, 1)).normalized() * size * dt * 120.0
			want = _hop[2]
			turn = 9.0
			if _over():
				_hop = []
				_climb = {}
				repath = 0.0
				_walk()
		"back":
			far = _go(dt)
			turn = 0.0
			if _over():
				_walk()
	yaw = wrapf(yaw + clampf(wrapf(want - yaw, -PI, PI), -dt * turn, dt * turn), -PI, PI)
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	if state == "walk" or state == "strike" or state == "back" or state == "rise":
		if flat < (0.98 if not downed else 1.15) * size and state != "back": # (his face is not to be inside the lens)
			far = minf(far, 0.0)
		# (turned away from where he is going, he turns first)
		if state == "walk":
			far *= clampf(1.25 - absf(wrapf(want - yaw, -PI, PI)) * 0.8, 0.1, 1.0)
		if (i + frame) % 4 == 0:
			_apart = mode.apart(self)
		shove *= exp(-dt * 6.0)
		var mv := f * far + (shove + _apart) * dt
		_slide(mv, dt, (i + frame) % (1 if flat < 14.0 else 3) == 0)
		velocity = mv / maxf(dt, 1e-4)
		if (i + frame) % (3 if flat < 20.0 else 9) == 0 and (game.site or _floor > 0.05):
			var h := Phys.ray(self, global_position + Vector3(0, 0.75, 0), global_position + Vector3(0, -2.9, 0), Phys.walls)
			if not h.is_empty():
				_floor = h["position"].y
		if absf(global_position.y - _floor) > 0.001:
			global_position.y = move_toward(global_position.y, _floor, dt * (2.6 if absf(global_position.y - _floor) < 0.45 else 5.5))
		_boots(far, flat)
	global_basis = Basis(Vector3.UP, yaw + PI).scaled(Vector3.ONE * size)
	# ---- the blow still in him, and his eyes on whom he is after
	_bend_v += (-120.0 * _bend - 13.0 * _bend_v) * dt
	_bend += _bend_v * dt
	var ly := clampf(wrapf(atan2(-to.x, -to.z) - yaw, -PI, PI), -0.95, 0.95) if flat < 16.0 and state != "rise" else 0.0
	var lp := clampf(atan2(to.y + 1.4 - 1.55 * size, maxf(flat, 0.4)), -0.5, 0.5) if flat < 16.0 and not downed and state != "rise" else 0.0
	_look += (Vector2(ly, lp) - _look) * (1.0 - exp(-dt * 5.0))
	_put()

func _walk() -> void:
	state = "walk"
	_play("crawl" if downed else walk, 0.25, _pace)

func _think(dt: float, pp: Vector3, to: Vector3, flat: float) -> void:
	if state == "rise" or state == "leap" or state == "back":
		return
	var high := to.y >= 1.1 and to.y < 2.0 * size and flat < 1.5 # (he is up on something, his feet within reach)
	var near := absf(to.y) < 1.1 or high
	see_t -= dt
	if see_t <= 0.0:
		see_t = 0.35
		sees = near and flat < 45.0 and not game.dead and Phys.ray(self, eye(), pp + Vector3(0, 1.3, 0), Phys.SOLID).is_empty()
	if state == "strike" or state == "tear":
		return
	if not game.dead and near and flat < REACH * size * (1.25 if type == "runner" else 1.0) and sees and stagger <= 0.0 and _open_to(pp, high):
		state = "strike"
		_play("crawlbite" if downed else (["clawL", "clawR", "grab"][randi() % 3] if lost & (1 << 2 | 1 << 4) == 0 else ("clawR" if lost & 1 << 2 else "clawL")), 0.15, 1.25 if type == "runner" else randf_range(0.95, 1.15))
		mode.voice(self, "strike")
		return
	_climb_t -= dt
	if _climb_t <= 0.0 and state == "walk" and entry == null and not downed and type != "boss" and stagger <= 0.0 and flat < 14.0 and not game.dead:
		_climb_t = 0.5
		if _try_over(pp, to, flat):
			return
	repath -= dt
	if entry == null and sees and flat < 9.0 and mode.straight(global_position, pp):
		target = pp
		way = PackedVector3Array()
		repath = 0.0
	elif repath <= 0.0 and mode.may_ask():
		repath = randf_range(0.7, 1.2) if flat < 25.0 else randf_range(1.5, 2.6)
		var goal: Vector3 = pp if entry == null else entry.at + entry.out * 0.75
		if game.site: # (told below, some frames from now: he goes on by the way he had)
			game.site.seek(self, global_position, goal)
			_asked = true
		else:
			_goes(mode.way(global_position, goal))
	if _asked:
		var w: Variant = game.site.found(self)
		if w != null:
			_asked = false
			if w.size() > 0 and w[0].distance_squared_to(global_position) > 9.0: # (he has come in anew elsewhere)
				repath = 0.0
			elif not (entry == null and target == pp and way.is_empty() and sees and flat < 9.0): # (meanwhile he goes straight at him)
				_goes(w)
	if entry and Vector2(entry.at.x - global_position.x, entry.at.z - global_position.z).length() < 1.6:
		way = PackedVector3Array() # (there: now at the window itself)
		target = entry.at
	if way.size() > 1:
		while way_i < way.size() - 1 and Vector2(way[way_i].x - global_position.x, way[way_i].z - global_position.z).length() < (0.45 if game.site else 0.8):
			way_i += 1
		target = way[way_i]
	# ---- what stands in his way
	var ahead := (target if target != Vector3.INF else pp) - global_position
	ahead.y = 0.0
	if ahead.length_squared() > 0.01:
		var b: Object = mode.boards_at(global_position, ahead.normalized())
		if b:
			if b.up():
				boards = b
				state = "tear"
				_play("crawlbite" if downed else "planks", 0.25, randf_range(0.9, 1.2))
				return
			if b.sill > 0.0:
				entry = null
				leap(b.through(global_position), b.sill)
				return
	game.doors.bump(global_position)
	# (whoever gets nowhere asks the way again, and is let through what holds him)
	_stuck += dt
	if _stuck > 1.6:
		if global_position.distance_to(_spot) < 0.22:
			repath = 0.0
			mode.lost(self)
		_spot = global_position
		_stuck = 0.0

var _asked := false # (a way, and not told yet)
func _goes(w: PackedVector3Array) -> void:
	way = w
	way_i = 1
	if entry and way.size() < 2:
		target = entry.at + entry.out * 0.6

## Whether his hands get to him: past no fence, and to one up on something, over its edge.
func _open_to(pp: Vector3, high: bool) -> bool:
	if not high:
		return Phys.ray(self, eye(), pp + Vector3(0, 1.2, 0), Phys.FENCE).is_empty()
	var y := pp.y + 0.3
	return Phys.ray(self, Vector3(global_position.x, y, global_position.z), Vector3(pp.x, y, pp.z), Phys.SOLID | Phys.FENCE).is_empty()

## What is in his way, over it: a runner takes the low walls and crates between them at a leap and gets up
## onto what is as tall as himself; the others climb only after whoever stands up there.
func _try_over(pp: Vector3, to: Vector3, flat: float) -> bool:
	var up := to.y > 0.8 and flat < 5.0
	if not up and (type != "runner" or absf(to.y) > 1.1 or mode.straight(global_position, pp)):
		return false
	var o := Vault.probe(self, Vector3(to.x, 0, to.z).normalized(), 0.5, 2.15 if type == "runner" else 1.45, 1.1, Phys.SOLDIER, Phys.LIMIT | Phys.PLAYER)
	if o.is_empty() or (o["on"] and not up) or (not o["on"] and absf(o["floor"] - global_position.y) > 0.9):
		return false
	leap(o["to"])
	_climb = o
	return true

func leap(to: Vector3, over := 0.0) -> void:
	state = "leap"
	_hop = [global_position, to, atan2(-(to.x - global_position.x), -(to.z - global_position.z)), over]
	_play("leap", 0.12, 1.15 if type == "runner" else 0.9)

func _land_blow(to: Vector3, flat: float) -> void:
	if game.dead or not alive:
		return
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	var high := to.y >= 1.1
	if flat > REACH * size + 0.45 or to.y > 2.0 * size or to.y < -1.2 or (flat > 0.3 and f.dot(Vector3(to.x, 0, to.z) / flat) < 0.45):
		return
	if not (_open_to(game.player.global_position, true) if high else Phys.ray(self, global_position + Vector3(0, 1.0, 0), game.player.global_position + Vector3(0, 1.0, 0), Phys.SOLID | Phys.FENCE).is_empty()):
		return
	var arms := 2 - int(lost & 1 << 2 > 0) - int(lost & 1 << 4 > 0)
	game.hurt_player(roundf(float(Rules.now()["claw"]) * float(spec["dmg"]) * randf_range(0.85, 1.15) * [0.5, 0.75, 1.0][arms] * (0.6 if downed or high else 1.0)), global_position)
	Sfx.at("claw", global_position + Vector3(0, 1.2, 0), 0.0, randf_range(0.9, 1.1), 3.0, 30.0)

## Along what he may walk on: against a wall he goes along it.
func _slide(mv: Vector3, dt: float, look: bool) -> void:
	var d := Vector3(mv.x, 0, mv.z)
	var l := d.length()
	if l < 1e-6:
		return
	if look:
		var o := global_position + Vector3(0, 0.62, 0)
		var h := Phys.ray(self, o, o + d / l * (0.34 * size + l), Phys.walls | Phys.FENCE)
		_wall_n = h["normal"] if not h.is_empty() and absf(h["normal"].y) < 0.6 else Vector3.ZERO
	if _wall_n != Vector3.ZERO and d.dot(_wall_n) < 0.0:
		d -= _wall_n * d.dot(_wall_n)
		d.y = 0.0
	global_position += d

func _boots(far: float, flat: float) -> void:
	_step_c += absf(far)
	if _step_c > (1.1 if type == "runner" else 0.55):
		_step_c = 0.0
		if flat < 22.0 and not downed:
			Sfx.step(global_position, type == "runner", 0.6)

# ------------------------------------------------------------------- what is done to him
## His bones now, from his own origin.
func bones() -> Array:
	var o := []
	if doll:
		var inv := global_transform.affine_inverse()
		for b: Transform3D in doll.bones():
			o.append(inv * b)
		return o
	var l := _line()
	for b in Horde.BONES:
		o.append(_pose(b, l))
	return o

func _pose(b: int, l: float) -> Transform3D:
	var t := Horde.pose(kind, b, l, _was_line, _mix)
	if _bend.length_squared() > 1e-5 and b > 0 and b < Horde.THIGH_L:
		var a := _bend.length() * (0.33 if b == 1 else (0.66 if b == 2 else 1.0))
		var c := Horde.pose(kind, 1, l, _was_line, _mix) * kind.body.rest[1]
		t = Transform3D(Basis.IDENTITY, c) * Transform3D(Basis(_bend.normalized(), a), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -c) * t
	return t

func hit_test(o: Vector3, d: Vector3, max_t: float) -> Dictionary:
	if state in ["down", "lie", "melt"]:
		return {}
	var inv := global_transform.affine_inverse()
	var lo := inv * o
	var ld := (inv.basis * d) * size # (unit again: the scale is his)
	var far := max_t / size
	var l := _line()
	var best := far
	var found: Horde.Cap = null
	var fa := Vector3.ZERO
	var fb := Vector3.ZERO
	for c in kind.caps:
		if c.cut > 0 and gone(c.cut):
			continue
		var m := _pose(c.bone, l)
		var a := m * c.a
		var b := m * c.b
		var t := Soldier.ray_capsule(lo, ld, a, b, c.r + (0.02 if c.zone == "head" and helmet > 0.0 else 0.0))
		if t >= 0.0 and t < best:
			best = t
			found = c
			fa = a
			fb = b
	if found == null:
		return {}
	var p := lo + ld * best
	var ab := fb - fa
	var L := ab.length_squared()
	var u := clampf((p - fa).dot(ab) / L, 0.0, 1.0) if L > 1e-9 else 0.0
	var n := p - (fa + ab * u)
	return {"t": best * size, "zone": found.zone, "part": found.zone, "side": found.side, "cut": found.cut, "bone": found.bone, "at": _pose(found.bone, l).affine_inverse() * p,
		"point": o + d * best * size, "normal": (global_basis * n).normalized()}

func gone(cut: int) -> bool:
	return lost & 1 << cut > 0 or (Horde.OVER.has(cut) and lost & 1 << int(Horde.OVER[cut]) > 0)

## A hole in him at a place of his rest pose; of many, the last four.
func wound(at: Vector3, r: float) -> void:
	_wounds.append(Vector4(at.x, at.y, at.z, r))
	if _wounds.size() > 4:
		_wounds.pop_front()
	for i in _wounds.size():
		var w: Vector4 = _wounds[i]
		horde.put(row, 4 + i, w.x, w.y, w.z, w.w)

## Bent by a blow that goes along d.
func bend(d: Vector3, k: float, high := true) -> void:
	var l := global_basis.inverse() * d * size
	var ax := Vector3.UP.cross(Vector3(l.x, 0, l.z))
	_bend_v += ax * k * (7.5 if high else 3.0) + Vector3(0, randf_range(-1, 1) * k * 2.0, 0)
	_bend_v = _bend_v.limit_length(11.0)

## What this much does to a limb: the number of the cut it comes off at, or none.
func limb_hurt(cut: int, dmg: float) -> int:
	if cut < 2 or gone(cut):
		return 0
	_limb[cut] = float(_limb.get(cut, 0.0)) + dmg
	if _limb[cut] >= float(LIMB[cut]) * (3.0 if type == "boss" else 1.0):
		return cut
	return 0

## Take a limb off him: it goes its own way.
func sever(cut: int, d: Vector3, j := 3.0, whole := true) -> void:
	if gone(cut) or row < 0:
		return
	var B := bones()
	var c: Array = kind.body.cuts.filter(func(q: Array) -> bool: return q[3] == cut)[0]
	var at: Vector3 = global_transform * ((B[c[2]] as Transform3D) * (c[0] as Vector3))
	var had := lost
	lost |= 1 << cut
	mode.gore(at, d, 1.0 if cut in [1, 6, 8] else 0.7)
	if whole:
		mode.piece(self, cut, B, had, d, j)
	if (cut in [6, 7, 8, 9]) and alive and not downed:
		downed = true
		if state != "tear":
			_walk()
			_mix_v = 2.2
	_put()

func die(point := Vector3.INF, j := Vector3.ZERO) -> void:
	if not alive:
		return
	alive = false
	dying = true
	hp = 0.0
	dead_t = 0.0
	drop(point, j)

## The body let go.
func drop(point := Vector3.INF, j := Vector3.ZERO) -> void:
	if doll == null:
		var B := bones()
		doll = Doll.new(self, kind, B, lost, Vector3(velocity.x, 0, velocity.z) * 0.8 + shove * 0.4, horde)
	state = "down"
	if j != Vector3.ZERO:
		var p: Vector3 = point if point != Vector3.INF else doll.where()
		get_tree().physics_frame.connect(func() -> void:
			if doll:
				doll.hit(p, j), CONNECT_ONE_SHOT)
	_mesh.custom_aabb = AABB(Vector3(-1.6, -1.6, -1.6), Vector3(3.2, 3.2, 3.2))
	_fallen(0.0)

func _fallen(dt: float) -> void:
	dead_t += dt
	if state == "down":
		global_transform = Transform3D(Basis.IDENTITY, doll.where())
		var moves := doll.pose(dt, horde, row, global_position)
		_put()
		if alive:
			if (doll.age > 2.2 and doll.still > 0.3) or doll.age > 4.5:
				_get_up()
		elif (not moves and doll.still > 1.2) or doll.age > 16.0:
			state = "lie"
			doll.dispose()
			doll = null
	elif state == "melt":
		_melt_t += dt / 0.55
		var u := smoothstep(0.0, 1.0, _melt_t)
		for b in Horde.BONES:
			var a: Transform3D = _melt[b]
			var c := Horde.pose(kind, b, _line())
			horde.put_bone(row, b, Transform3D(Basis(a.basis.x.lerp(c.basis.x, u), a.basis.y.lerp(c.basis.y, u), a.basis.z.lerp(c.basis.z, u)), a.origin.lerp(c.origin, u)))
		if _melt_t >= 1.0:
			state = "rise"
			_mix = 0.0
		_put()

## Not dead enough: up again from how he lies.
func _get_up() -> void:
	var W := doll.bones()
	var R := kind.body.rest
	var hip: Vector3 = (W[0] as Transform3D) * R[0]
	var head: Vector3 = (W[Horde.CHEST] as Transform3D) * R[Horde.NECK]
	var along := head - hip
	var prone: bool = (W[Horde.CHEST] as Transform3D).basis.z.y < 0.0
	if not prone:
		along = -along
	yaw = atan2(-along.x, -along.z)
	doll.dispose()
	doll = null
	_play(["riseA", "riseB"][randi() % 2] if prone else "riseC", 0.0, randf_range(0.95, 1.2))
	var h := Phys.ray(self, hip + Vector3(0, 0.6, 0), hip + Vector3(0, -1.5, 0), Phys.walls)
	_floor = h["position"].y if not h.is_empty() else 0.0
	global_basis = Basis(Vector3.UP, yaw + PI).scaled(Vector3.ONE * size)
	# (his hips stay where they are)
	var c := global_basis * (Horde.pose(kind, 0, _line()) * R[0])
	global_position = Vector3(hip.x - c.x, _floor, hip.z - c.z)
	_mesh.custom_aabb = AABB(Vector3(-1.4, -0.4, -1.4), Vector3(2.8, 2.7, 2.8))
	var inv := global_transform.affine_inverse()
	_melt = W.map(func(t: Transform3D) -> Transform3D: return inv * t)
	_melt_t = 0.0
	state = "melt"
	_bend = Vector3.ZERO
	_bend_v = Vector3.ZERO
	if downed: # (a legless one has nothing to get up on)
		_play("crawl", 0.0, _pace)
	_put()
