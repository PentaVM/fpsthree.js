class_name Game
extends Node3D
## The fight (game.js): waves of soldiers who come at the player through the yard, the guns he
## carries and their rounds, what a hit does on both sides, grenades, doors, lamps shot out,
## and what is counted of it all.

const PLATE := 50.0 # what one stops
const WORN := 3 # in the vest at once
const SPARE := 5
const DOWN_CHANCE := 0.3
const POOL := 6
const STEEP := deg_to_rad(64.0) # (in a migrated map: the lip of what a boot goes over)
const CORPSE_T := 45.0
const CELL := 1.2
const X0 := -190.0
const X1 := 190.0
const Z0 := -68.8
const Z1 := 70.0
const R := 0.5
const TRACKED := ["kills", "headshots", "nadeKills", "wallbangs", "lightsOut", "slideKills", "boxKills"]

var player: Player
var hud: Hud
var vm: ViewModel
var world: Node3D
var site: Site = null # (not the yard: one of the migrated maps)
var undead: Outbreak = null # (the rounds of the dead, in place of the soldiers' waves)
var abyss := -6.0 # nobody lives under this
var corner := 0.7 # how near a turn of the way is taken
var flank := 13.0
var doors: Doors
var lamps: Lamps
var beam: Beam
var props: Props
var nades: Grenades
var enemies: Array = []
var paused := false
var time := 0.0
var started := 0.0
var hp := 100.0
var full_hp := 100.0
var plate := 0.0 # what is left of those in his vest
var spare := 0
var plate_t := -1.0
var _set_in := false
var _dropped: Array = [] # plates on the ground
var since_hit := 99.0
var dead := false
var dead_t := 0.0
var wave := 0
var queue := 0
var between := 2.5
var spawn_t := 0.0
var held_back := false # (checks: no waves)
var stat := {}
var _told := {}
var _told_wave := 0
var _death_shown := false
# the lightning now, 0..1, and the storm's swell (weather.gd)
var flash := 0.0
var storm := 1.0

# ---- the guns carried
var kit: Array = ["ar15", "g18"]
var slot := 0
var ammo := {}
var gun := {}
var mag := 0
var reserve := 0
var frag := 2
var smoke := 2
var cooldown := 0.0
var spread := 0.0
var _look_t := 0.0
var reload_t := -1.0
var reload_len := 1.0
var _dry := false
var switch_t := 0.0
var throw_t := -1.0
var throw_kind := "frag"
var _thrown := false
var hit_t := -1.0 # a blow with the butt, or the knife
var hit_kind := "butt"
var _landed := false
const HIT_REACH := 1.65 # m, from the eye to the skin
const HIT_DMG := {"butt": 55.0, "stab": 130.0}
var _burst := 0
var _semi := false
var _pulls := 0
var _last_shot := -99.0
var _burst_n := 0 # shots since it last rested
var _last_round := -9.0
var _dry_told := -9.0
var _heat := 0.0
var _smoke_t := 0.0
var _call_at := -9.0
var _grid := AStarGrid2D.new()
var _nx := 0
var _nz := 0
var _shots_total := 0
var _was := {"aim": false, "crouch": false, "sight": []}

func setup(p: Player, h: Hud, w: Node3D) -> void:
	player = p
	hud = h
	world = w
	site = w as Site
	if site:
		abyss = site.box.position.y - 3.0
		corner = 0.45
		flank = 8.0
		p.floor_max_angle = STEEP
		p.floor_block_on_wall = false # (a leaning trunk at head height is slid along)
	vm = p.vm
	vm.event.connect(_on_vm)
	nades.blast.connect(_blast)
	if not site:
		_build_grid()
	Bullets.I.game = self
	Bullets.I.lamps = lamps
	_whole()
	if Rules.dead_mode() and Outbreak.has(Settings.place()):
		undead = Outbreak.new()
		undead.name = "Outbreak"
		add_child(undead)
		loadout()
		undead.setup(self)
		enemies = undead.zombies
		_zero()
		return
	for i in POOL:
		var e := Enemy.new()
		e.name = "Soldier%d" % i
		add_child(e)
		Floods.follow(e, 1.6, 0.9)
		e.setup(self, player, i)
		if site:
			e.floor_max_angle = STEEP
			e.floor_block_on_wall = false
		e.global_position = Vector3(0, -40 - i * 3, 0)
		enemies.append(e)
	loadout()
	_zero()

func _zero() -> void:
	for k in TRACKED + ["shots", "hits"]:
		stat[k] = 0
		_told[k] = 0
	_told_wave = 0

# ------------------------------------------------------------------- the grid
func _build_grid() -> void:
	_nx = ceili((X1 - X0) / CELL)
	_nz = ceili((Z1 - Z0) / CELL)
	_grid.region = Rect2i(0, 0, _nx, _nz)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	for b in world.solids:
		var cx: float = b.cx
		var cz: float = b.cz
		var hx: float = b.hx
		var hz: float = b.hz
		var ry: float = b.get("ry", 0.0)
		var c := cos(ry)
		var s := sin(ry)
		var ex := absf(c) * hx + absf(s) * hz + R
		var ez := absf(s) * hx + absf(c) * hz + R
		for j in range(maxi(0, int((cz - ez - Z0) / CELL)), mini(_nz - 1, int((cz + ez - Z0) / CELL)) + 1):
			for i in range(maxi(0, int((cx - ex - X0) / CELL)), mini(_nx - 1, int((cx + ex - X0) / CELL)) + 1):
				var px := X0 + (i + 0.5) * CELL - cx
				var pz := Z0 + (j + 0.5) * CELL - cz
				var dx := maxf(absf(c * px - s * pz) - hx, 0.0)
				var dz := maxf(absf(s * px + c * pz) - hz, 0.0)
				if dx * dx + dz * dz < R * R:
					_grid.set_point_solid(Vector2i(i, j), true)

func blocked(i: int, j: int) -> bool:
	return i < 0 or j < 0 or i >= _nx or j >= _nz or _grid.is_point_solid(Vector2i(i, j))

func grid_size() -> Vector2i:
	return Vector2i(_nx, _nz)

func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int((x - X0) / CELL), 0, _nx - 1), clampi(int((z - Z0) / CELL), 0, _nz - 1))

func _at(c: Vector2i) -> Vector3:
	return Vector3(X0 + (c.x + 0.5) * CELL, 0, Z0 + (c.y + 0.5) * CELL)

func free_at(p: Vector3) -> bool:
	if site:
		return site.free_at(p)
	return not _grid.is_point_solid(_cell(p.x, p.z))

func _free(c: Vector2i) -> Vector2i:
	if not _grid.is_point_solid(c):
		return c
	for r in range(1, 8):
		for dj in range(-r, r + 1):
			for di in range(-r, r + 1):
				if maxi(absi(di), absi(dj)) == r and not blocked(c.x + di, c.y + dj):
					return c + Vector2i(di, dj)
	return c

## A way through the yard, or empty; what can be cut straight is.
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if site:
		return site.path(from, to)
	var ids := _grid.get_id_path(_free(_cell(from.x, from.z)), _free(_cell(to.x, to.z)))
	var out := PackedVector3Array()
	if ids.is_empty():
		return out
	out.append(Vector3(from.x, 0, from.z))
	var i := 0
	while i < ids.size() - 1:
		var j := mini(ids.size() - 1, i + 14)
		while j > i + 1 and not _cells_clear(ids[i], ids[j]):
			j -= 1
		out.append(_at(ids[j]))
		i = j
	return out

func _cells_clear(a: Vector2i, b: Vector2i) -> bool:
	var d := Vector2(b - a)
	var n := int(ceilf(d.length() * 2.0))
	for k in range(1, n):
		var p := Vector2(a) + d * k / n
		if _grid.is_point_solid(Vector2i(roundi(p.x), roundi(p.y))):
			return false
	return true

## Nothing solid between two points on the ground, at chest height.
func line_clear(a: Vector3, b: Vector3, y := 1.35) -> bool:
	return Phys.ray(self, a + Vector3(0, y, 0), b + Vector3(0, y, 0), Phys.SOLID).is_empty()

## Does this wall let a rifle's round through? (thin steel with air behind it)
func pierces(w: Dictionary) -> bool:
	var c := w["collider"] as CollisionObject3D
	if site and c is StaticBody3D: # (whatever is thinner than a board)
		return _thin(w)
	if c is RigidBody3D:
		return true
	if c == null or not c.has_meta("yard"):
		return false
	var s: Object = c.shape_owner_get_owner(c.shape_find_owner(w["shape"]))
	return s != null and s.get_meta("pen", false)

func _thin(w: Dictionary) -> bool:
	return not through(w["position"], -w["normal"], 0.06).is_empty()

## Where a round that comes in at p, going d, is out again, if what it met is no thicker than `most` ({} if it is).
## A board on a wall is no way through the wall: every face on the way in is counted, and every one on the way out,
## and it is out when there are as many of these as of those.
func through(p: Vector3, d: Vector3, most: float) -> Dictionary:
	var sp := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p, p, Phys.SOLID)
	q.hit_back_faces = false
	q.hit_from_inside = false
	var ins := [0.0]
	var outs := []
	var at := 0.002
	while ins.size() < 8:
		q.from = p + d * at
		q.to = p + d * (most + 0.004)
		var h := sp.intersect_ray(q)
		if h.is_empty():
			break
		at = p.distance_to(h["position"])
		ins.append(at - 0.004) # (what lies flat against another begins where that one ends)
		at += 0.001
	at = most
	while outs.size() < 8:
		q.from = p + d * at
		q.to = p + d * 0.001
		var h := sp.intersect_ray(q)
		if h.is_empty():
			break
		at = p.distance_to(h["position"])
		outs.push_front([at, h])
		at -= 0.001
		if at <= 0.001:
			break
	for i in outs.size():
		if ins.filter(func(x: float) -> bool: return x <= outs[i][0]).size() <= i + 1:
			return outs[i][1]
	return {}

# ------------------------------------------------------------------- the soldiers' senses
func can_see(e: Enemy, dist: float) -> bool:
	if dead or dist > 85.0:
		return false
	var a := e.eye()
	var b := player.eye()
	if Fx.I and nades.smoke_blocks(a, b):
		return false
	# the dark and the rain hide him past the working floods' reach, unless he has just fired or it lightens
	var lit := lamps.light_at(player.global_position) if not site else clampf(site.light_at(b).get_luminance() * 0.6, 0.0, 1.0)
	var see := ((9.0 if site else 24.0) + 28.0 * lit) * (1.0 - 0.18 * player.crouch) * (1.2 - 0.2 * storm if not site else 1.0)
	if site and site.get_meta("day", false): # (in the sun, as far as the trees let him)
		see = maxf(see, lerpf(26.0, 62.0, lit) * (1.0 - 0.18 * player.crouch))
	if beam.shows() and (lamps.on or site): # (a light of one's own at night)
		see = maxf(see, 62.0)
	if dist > see and time - _last_shot > 1.2 and flash < 0.25:
		return false
	return Phys.ray(self, a, b, Phys.SOLID).is_empty()

func callout(e: Enemy, kind: String) -> void:
	for o in enemies:
		if o == e or not o.alive or o.sees or o.global_position.distance_to(e.global_position) > 50.0:
			continue
		o.last_seen = e.last_seen
		o.last_seen_at = time
		o.repath = minf(o.repath, 0.3 + randf() * 0.6)
	if time - _call_at > 2.5:
		_call_at = time
		var n := "call_" + kind
		Sfx.at(n if n in ["call_contact", "call_down", "call_hurt", "call_moving"] else "callout", e.global_position + Vector3(0, 1.5, 0), 0.0, randf_range(0.94, 1.06), 7.0, 80.0)

func on_downed(e: Enemy) -> void:
	_call_at = -99.0
	callout(e, "hurt")
	for o in enemies:
		if o != e and o.alive and not o.downed and o.mode != "toCover" and o.global_position.distance_to(e.global_position) < 70.0:
			o.mode = "hunt"
			o.repath = 0.0
	hud.toast("HERIDO EN EL SUELO · PIDE REFUERZOS", 1.4)

func find_cover(e: Enemy, away: bool) -> Dictionary:
	var me := e.global_position
	var pp := player.global_position
	var de := Vector2(pp.x - me.x, pp.z - me.z).length()
	var best := {}
	var bs := INF
	for k in 44:
		var a := randf() * TAU
		var r := 1.5 + randf() * (16.0 if away else 11.0)
		var p: Vector3
		if site:
			p = site.near(me + Vector3(cos(a) * r, 0, sin(a) * r))
			if absf(p.y - me.y) > 1.5: # (another floor)
				continue
		else:
			var c := _cell(me.x + cos(a) * r, me.z + sin(a) * r)
			if blocked(c.x, c.y):
				continue
			if not (blocked(c.x + 1, c.y) or blocked(c.x - 1, c.y) or blocked(c.x, c.y + 1) or blocked(c.x, c.y - 1)):
				continue
			p = _at(c)
		var to := Vector2(pp.x - p.x, pp.z - p.z)
		var dp := to.length()
		if dp < (4.5 if site else 9.0) or dp > 50.0 or (away and dp < de + (2.0 if site else 4.0)):
			continue
		var sc := p.distance_to(me) + absf(dp - (de + 12.0 if away else minf(de, 24.0))) * 0.5
		if sc >= bs or line_clear(p, pp):
			continue
		if site and line_clear(p, p + Vector3(to.x, 0, to.y) / dp * 1.7): # (what hides him is to be at hand)
			continue
		var taken := false
		for o in enemies:
			if o != e and o.alive and o.cover != null and p.distance_to(o.cover as Vector3) < 2.5:
				taken = true
		if taken:
			continue
		var u := to / dp
		var peek: Variant = null
		for st in [1.0, 1.6]:
			for s in [1.0, -1.0]:
				var q := Vector3(p.x - u.y * s * st, p.y, p.z + u.x * s * st)
				if free_at(q) and line_clear(q, pp) and line_clear(p, q):
					peek = q
					break
			if peek != null:
				break
		if peek != null:
			bs = sc
			best = {"cover": p, "peek": peek}
	return best

## The way to somewhere out of the player's sight that does not run past him.
func find_refuge(e: Enemy) -> PackedVector3Array:
	var me := e.global_position
	var pp := player.global_position
	var near := maxf(3.0, me.distance_to(pp) * 0.6)
	var best := PackedVector3Array()
	var bs := INF
	var some: Array[Vector3] = []
	for k in 160:
		var a := randf() * TAU
		var p: Vector3
		if site:
			var all := site.places()
			if all.is_empty():
				break
			p = all[randi() % all.size()]
		else:
			var c := _cell(me.x + cos(a) * randf_range(8.0, 45.0), me.z + sin(a) * randf_range(8.0, 45.0))
			if c.x < 0 or c.y < 0 or blocked(c.x, c.y):
				continue
			p = _at(c)
		if p.distance_to(pp) < me.distance_to(pp) or line_clear(p, pp):
			continue
		some.append(p)
		if some.size() >= 14:
			break
	# (the nearest first: once one is farther than the way to the best, so are the rest)
	some.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(me) < b.distance_squared_to(me))
	for p: Vector3 in some:
		if p.distance_to(me) >= bs:
			break
		var pth := find_path(me, p)
		if pth.size() > 1:
			var far := 0.0
			var ok := true
			for i in range(1, pth.size()):
				far += pth[i].distance_to(pth[i - 1])
				ok = ok and Geometry3D.get_closest_point_to_segment(pp, pth[i - 1], pth[i]).distance_to(pp) > near
			if ok and far < bs:
				bs = far
				best = pth
	return best

# ------------------------------------------------------------------- their fire
const HIS := {"caliber": "5.56", "recoil": 1.0, "range": 120.0, "dmg": [8, 8, 8]}

func enemy_shoot(e: Enemy, dist: float) -> void:
	e.body.fire()
	var m: Vector3 = e.body.muzzle.global_position
	Sfx.enemy_shot(m)
	var b := player.hit_body()
	var at: Vector3 = (b[0] as Vector3).lerp(b[1], randf_range(0.35, 0.95))
	var d := (at - m).normalized()
	Fx.I.enemy_muzzle(m, d)
	# how good his aim is this round: the distance, the target's stance, his nerve and his wounds
	var p := clampf(0.8 - dist * 0.0105, 0.1, 0.72) * (0.78 if player.speed > 1.6 else 1.0) * e.skill * (0.92 if player.aiming else 1.0)
	p *= 1.0 - 0.32 * player.crouch
	p *= 0.6 if e.burst <= 1 else 1.0
	p *= (0.5 if e.body.W["armL"] >= 0.5 else 1.0) * (1.0 - 0.45 * e.body.W["armR"])
	p *= 0.5 if e.downed else 1.0
	if e.sees and randf() < p:
		# led a little, as a trained man does: the round takes its time
		at += player.velocity * (dist / 900.0)
	else:
		var side := d.cross(Vector3.UP).normalized()
		var off := 0.5 + dist * 0.02 + randf() * 0.7
		at += side * off * (1.0 if randf() < 0.5 else -1.0) + Vector3(0, randf_range(-0.5, 0.75), 0)
	# (the barrel's end may be past a wall he stands against)
	if not Phys.ray(self, e.eye(), m, Phys.SOLID).is_empty():
		m = e.eye()
	d = (at - m).normalized()
	Bullets.I.shoot(m, d, HIS, e, m, 1.0 if randf() < 0.38 else (0.35 if dist < 25.0 else 0.0))

func near_miss(p: Vector3, off: float) -> void:
	Sfx.at("crack", p, 2.0, randf_range(0.92, 1.1), 3.0, 40.0)
	var k := clampf(1.2 - off * 0.5, 0.25, 1.0)
	hud.suppress(0.55 * k)
	player.shake(0.18 * k)

func hit_player(r: Bullets.Round, _d: Vector3) -> void:
	hurt_player(roundf(randf_range(6, 10) * (0.9 + wave * 0.06 * float(Rules.now()["grow"])) * float(Rules.now()["dmg"]) * r.keep), r.owner.global_position if is_instance_valid(r.owner) else r.p)

func hurt_player(dmg: float, from: Vector3) -> void:
	if dead or dmg <= 0.0:
		return
	since_hit = 0.0
	if plate > 0.0 and dmg < 900.0: # (the plate takes it, and whatever is left when it gives)
		var took := minf(plate, dmg)
		var had := ceili(plate / PLATE)
		plate -= took
		dmg -= took
		Sfx.ui("plate_break" if ceili(plate / PLATE) < had else "plate_hit", 0.0, randf_range(0.94, 1.06))
		if dmg <= 0.0:
			Haptics.hurt(took * 0.5)
			hud.armour(from, took)
			player.jolt(randf_range(0.002, 0.012), randf_range(-0.02, 0.02), randf_range(-0.03, 0.03), 0.2)
			player.shake(0.5)
			return
	hp -= dmg
	Haptics.hurt(dmg)
	hud.damage(from, dmg)
	Sfx.ui("hurt", -2.0, randf_range(0.92, 1.08))
	player.jolt(randf_range(0.004, 0.02), randf_range(-0.03, 0.03), randf_range(-0.04, 0.04), 0.2)
	var to := from - player.global_position
	var rel := atan2(to.x * cos(player.yaw) - to.z * sin(player.yaw), -to.x * sin(player.yaw) - to.z * cos(player.yaw))
	player.hero.flinch(sin(rel))
	player.shake(0.9)
	if hp <= 0.0:
		_die()

func _die() -> void:
	hp = 0.0
	dead = true
	dead_t = 0.0
	player.dead = true
	player.aiming = false
	hud.aim_off()
	player.jolt(-0.2, 0.08, 0.6, 0.0)
	Haptics.death()
	Sfx.ui("body_fall", -2.0)

# ------------------------------------------------------------------- his plates
func plate_u() -> float:
	return minf(1.0, plate_t / ViewModel.PLATE_T) if plate_t >= 0.0 else -1.0

func give_plate(n := 1) -> void:
	spare = mini(SPARE, spare + n)

## A plate into the vest: and the next, till it is full or he is called to something else.
func plate_up() -> void:
	if plate_t >= 0.0:
		stop_plate()
		return
	if dead or paused or throw_t >= 0.0 or hit_t >= 0.0 or switch_t > 0.0 or player.busy():
		return
	if plate > (WORN - 1) * PLATE + 1.0 and plate >= WORN * PLATE - 0.5:
		hud.toast("BLINDAJE COMPLETO", 1.0)
		return
	if spare <= 0:
		hud.toast("NO TE QUEDAN PLACAS", 1.2)
		Sfx.ui("empty", -4.0, 0.8)
		return
	if reload_t >= 0.0:
		vm.cancel_reload()
		reload_t = -1.0
	hud.aim_off()
	plate_t = 0.0
	_set_in = false
	vm.plate_up()
	Sfx.ui("gear", 0.0, 1.05)

func stop_plate() -> void:
	if plate_t < 0.0:
		return
	plate_t = -1.0
	vm.stop_plate()

func _plates(dt: float) -> void:
	if plate_t >= 0.0:
		plate_t += dt
		if hud.aim and plate_t > 0.1 or player.busy() or dead:
			stop_plate()
		elif not _set_in and plate_t >= ViewModel.PLATE_AT:
			_set_in = true
			spare -= 1
			plate = minf(WORN * PLATE, plate + PLATE)
			Sfx.ui("plate_in", 0.0, randf_range(0.97, 1.03))
			Haptics.reload()
		elif plate_t >= ViewModel.PLATE_T:
			plate_t = -1.0
			if spare > 0 and plate < WORN * PLATE - 0.5:
				plate_up()
	# (those the fallen leave: taken by walking over them)
	var pp := player.global_position
	for i in range(_dropped.size() - 1, -1, -1):
		var d: Array = _dropped[i]
		var n: Node3D = d[0]
		d[1] += dt
		if d[1] > 60.0:
			n.queue_free()
			_dropped.remove_at(i)
		elif not dead and spare < SPARE and d[1] > 0.4 and absf(n.global_position.y - pp.y) < 1.3 and Vector2(n.global_position.x - pp.x, n.global_position.z - pp.z).length() < 1.1:
			give_plate()
			hud.toast("PLACA RECOGIDA · %d" % spare, 1.2)
			Sfx.ui("gear", 0.0, 1.1)
			n.queue_free()
			_dropped.remove_at(i)

func drop_plate(at: Vector3) -> void:
	var h := Phys.ray(self, at + Vector3(0, 1.0, 0), at - Vector3(0, 2.5, 0), Phys.WORLD)
	if h.is_empty():
		return
	if _dropped.size() > 7:
		(_dropped[0][0] as Node3D).queue_free()
		_dropped.remove_at(0)
	var n := Plate.model()
	add_child(n)
	var a := randf() * TAU
	n.global_transform = Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -PI / 2), (h["position"] as Vector3) + Vector3(cos(a) * 0.45, 0.03, sin(a) * 0.45))
	Floods.follow(n, 0.3, 0.3, true)
	_dropped.append([n, 0.0])

# ------------------------------------------------------------------- the player's guns
func _full(id: String) -> Array:
	var d: Dictionary = Weapons.def(id)
	return [Mounts.rounds(d["id"]), int(d["reserve"])]

## The guns chosen in the arsenal, taken up full.
func loadout() -> void:
	var a: String = Settings.v["primary"] if Weapons.data.has(Settings.v["primary"]) else "ar15"
	var b: String = Settings.v["secondary"] if Weapons.data.has(Settings.v["secondary"]) else "g18"
	kit = [b] if undead and not undead.free else [a, b] # (the dead are met with a pistol: the rest is on the walls)
	slot = 0
	for id in kit:
		ammo[id] = _full(id)
	vm.prepare(kit)
	_take(true)
	vm.keep(kit)
	player.hero.keep(kit)
	Looks.tidy()

func _take(instant := false) -> void:
	var id: String = kit[slot]
	gun = Weapons.def(id)
	mag = ammo[id][0]
	reserve = ammo[id][1]
	reload_t = -1.0
	spread = 0.0
	_burst = 0
	switch_t = vm.set_weapon(id, instant)
	player.hero.set_weapon(id)
	hud.set_weapon(gun, Weapons.def(kit[1 - slot]) if kit.size() > 1 else {})

func switch_gun(to := -1) -> void:
	if to < 0:
		to = 1 - slot
	if dead or to == slot or to >= kit.size() or throw_t >= 0.0 or hit_t >= 0.0:
		return
	stop_plate()
	ammo[kit[slot]] = [mag, reserve]
	slot = to
	_take()
	Sfx.ui("reload_draw")

## One more gun, or this in the place of the one in his hands.
func take_gun(id: String) -> void:
	ammo[kit[slot]] = [mag, reserve]
	if kit.size() < 2:
		kit.append(id)
		slot = 1
	else:
		ammo.erase(kit[slot])
		kit[slot] = id
	ammo[id] = _full(id)
	vm.prepare(kit)
	_take()
	Sfx.ui("reload_draw")

## Has he all that he can carry (of that gun, or of all)?
func full_ammo(id := "") -> bool:
	ammo[kit[slot]] = [mag, reserve]
	for k: String in kit:
		var f := _full(k)
		if (id == "" or id == k) and (int(ammo[k][0]) < int(f[0]) or int(ammo[k][1]) < int(f[1])):
			return false
	return true

func fill_ammo(id := "") -> void:
	ammo[kit[slot]] = [mag, reserve]
	for k: String in kit:
		if id == "" or id == k:
			var f := _full(k)
			ammo[k] = [maxi(ammo[k][0], f[0]) if reload_t < 0.0 or k != kit[slot] else ammo[k][0], f[1]]
	mag = ammo[kit[slot]][0]
	reserve = ammo[kit[slot]][1]
	if reload_t < 0.0:
		vm.refill()

## (a round is over) two magazines more for each.
func top_up() -> void:
	ammo[kit[slot]] = [mag, reserve]
	for k: String in kit:
		var f := _full(k)
		ammo[k][1] = mini(f[1], int(ammo[k][1]) + 2 * int(f[0]))
	reserve = ammo[kit[slot]][1]

func reload() -> void:
	if dead or reload_t >= 0.0 or throw_t >= 0.0 or hit_t >= 0.0 or plate_t >= 0.0 or player.busy() or reserve <= 0 or vm.reloading() or switch_t > 0.0:
		return
	var dry := mag == 0
	var full := Mounts.rounds(gun["id"])
	var shells := mini(full - mag, reserve)
	if mag >= full + 1 or (gun["kind"] == "shotgun" and shells <= 0):
		return
	var t := vm.start_reload(dry, shells)
	if t < 0.0:
		return
	reload_t = 0.0
	reload_len = t
	_dry = dry
	player.aiming = false
	hud.aim_off()

func reload_u() -> float:
	return minf(1.0, reload_t / reload_len) if reload_t >= 0.0 else -1.0

func throw_u() -> float:
	return minf(1.0, throw_t / ViewModel.THROW_T) if throw_t >= 0.0 else -1.0

func _on_vm(name: String) -> void:
	if name in ["release", "pouch", "seat", "slap", "shell", "pumpBack", "pumpFwd"]:
		Sfx.ui("reload_" + name, -1.0, randf_range(0.96, 1.04))
	match name:
		"pumpBack":
			player.jolt(0.003, 0, -0.004, 0)
			_eject()
		"shell":
			if reload_t >= 0.0 and reserve > 0:
				mag += 1
				reserve -= 1
			Haptics.reload()
		"seat":
			player.jolt(-0.006, 0.002, 0.004, 0)
			Haptics.reload()
		"slap":
			player.jolt(0.004, -0.003, -0.006, 0)
			Haptics.reload()
		"release":
			player.jolt(0.002, 0, 0.003, 0)
			if player.third > 0.5:
				_drop_mag()

## In the third person his magazine falls from the gun in his hands.
func _drop_mag() -> void:
	var m: Node3D = player.hero.gun["parts"]["mag"]
	if m and gun["kind"] != "shotgun":
		Debris.I.magazine(m, player.hero.rifle.global_transform * Transform3D(Basis.IDENTITY, player.hero.gun["magC"]), player.velocity + Vector3(0, -0.6, 0))

func _eject() -> void:
	var at: Transform3D = player.hero.eject.global_transform if player.third > 0.5 else vm.to_world(vm.parts["eject"], player.cam)
	Debris.I.casing(at, gun["caliber"], player.velocity, 0.6 if gun.get("action", "") == "pump" else 1.0)

func throw_grenade(kind: String) -> void:
	if dead or paused or throw_t >= 0.0 or reload_t >= 0.0 or hit_t >= 0.0 or player.busy() or switch_t > 0.0:
		return
	if (frag if kind == "frag" else smoke) <= 0:
		hud.toast("SIN GRANADAS · llegan con la próxima " + _turn() if kind == "frag" else "SIN HUMO · llega con la próxima " + _turn(), 1.4)
		return
	if kind == "frag":
		frag -= 1
	else:
		smoke -= 1
	throw_t = 0.0
	throw_kind = kind
	_thrown = false
	vm.throw_grenade(kind)
	Sfx.ui("pin", -2.0)
	player.aiming = false
	hud.aim_off()

func hit_u() -> float:
	return minf(1.0, hit_t / float(ViewModel.HIT_T[hit_kind])) if hit_t >= 0.0 else -1.0

## Who stands within an arm's reach, the nearest to the middle of the view first: [who, how far, way].
func _reached(more := 0.0) -> Array:
	var out := []
	var o := player.eye()
	var f := player.facing()
	for e: Node3D in undead.zombies if undead else enemies:
		if not (e.get("alive") as bool):
			continue
		var low: bool = e.get("downed") or (undead and String(e.get("state")) in ["down", "rise"])
		var c := (e as Zombie).body_pos() if undead else e.global_position
		c.y += (0.25 if low else 1.15) * (float(e.get("size")) if undead else 1.0)
		var d := c - o
		var flat := Vector3(d.x, 0, d.z)
		var l := flat.length()
		if l - 0.25 > HIT_REACH + more or absf(d.y) > 1.9 or (l > 0.35 and f.dot(flat / l) < (0.72 if l > 1.0 else 0.5)):
			continue
		if not Phys.ray(self, o, c, Phys.SOLID).is_empty():
			continue
		out.append([e, l, flat / maxf(l, 1e-3), c, low])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[1] - 1.5 * f.dot(a[2]) < b[1] - 1.5 * f.dot(b[2]))
	return out

## Has he his back turned, and no thought of who is behind it?
func _unaware(e: Node3D, way: Vector3) -> bool:
	var y: float = e.get("yaw")
	return Vector3(-sin(y), 0, -cos(y)).dot(way) > 0.45

## A blow: with the butt, or with the knife for whoever is down or has his back turned (and always
## with a pistol in hand: there is nothing to strike with).
func strike() -> void:
	if dead or paused or throw_t >= 0.0 or hit_t >= 0.0 or switch_t > 0.0 or player.busy():
		return
	if reload_t >= 0.0:
		vm.cancel_reload()
		reload_t = -1.0
	stop_plate()
	var near := _reached(0.6)
	hit_kind = "stab" if gun["kind"] == "pistol" or (not near.is_empty() and (near[0][4] or _unaware(near[0][0], near[0][2]))) else "butt"
	hit_t = 0.0
	_landed = false
	_burst = 0
	vm.hit(hit_kind)
	player.aiming = false
	hud.aim_off()
	Sfx.ui("whoosh", -3.0, randf_range(0.92, 1.08))
	if not near.is_empty() and near[0][1] > 0.9: # (a step into it)
		player.lunge(near[0][2], near[0][1] - 0.85)

func _land() -> void:
	_landed = true
	var f := -player.cam.global_transform.basis.z
	var near := _reached()
	if near.is_empty(): # a wall, or a loose thing
		var h := Phys.ray(self, player.eye(), player.eye() + f * 1.35, Phys.SOLID | Phys.PROP)
		if not h.is_empty():
			var metal := Site.made(h) == "metal" if site else true
			Fx.I.impact(h["position"], h["normal"], "metal" if metal else "ground", f, 0.4, false)
			Sfx.at("impact_metal" if metal else "impact_wood", h["position"], -3.0, randf_range(0.8, 0.95), 4.0, 50.0)
			player.jolt(0.04, randf_range(-0.03, 0.03), 0.0, 0.0)
			if h["collider"] is RigidBody3D:
				(h["collider"] as RigidBody3D).apply_impulse(f * 22.0, h["position"] - (h["collider"] as Node3D).global_position)
		return
	Sfx.ui("butt" if hit_kind == "butt" else "stab", 2.0, randf_range(0.94, 1.06))
	player.jolt(-0.05 if hit_kind == "butt" else -0.07, 0.07 if hit_kind == "butt" else -0.03, 0.05, 0.0)
	for i in mini(near.size(), 3 if hit_kind == "butt" else 1):
		var q: Array = near[i]
		if undead:
			undead.smite(q[0], q[3], q[2], hit_kind, i, q[4], _unaware(q[0], q[2]))
		else:
			_smite(q[0], q[3], q[2], i)

func _smite(e: Enemy, p: Vector3, d: Vector3, i: int) -> void:
	var sure := e.downed or (hit_kind == "stab" and (_unaware(e, d) or not e.sees))
	e.hp -= 999.0 if sure else float(HIT_DMG[hit_kind]) * (1.0 if i == 0 else 0.4)
	var down := e.hp <= 0.0
	if hit_kind == "stab":
		Fx.I.impact(p + Vector3(0, 0.25, 0) - d * 0.12, -d, "body", d)
	hud.hit_marker(down, false, false)
	Haptics.hit(down, false)
	Sfx.ui("kill" if down else "hit", -4.0)
	if down:
		kill(e, p + Vector3(0, 0.3, 0), d * (30.0 if hit_kind == "butt" else 9.0), false)
		return
	var c := cos(e.yaw)
	var s := sin(e.yaw)
	e.stagger = maxf(e.stagger, maxf(0.75, e.body.react("chest", 0.0, Vector3(d.x * c - d.z * s, 0, d.x * s + d.z * c), 1.6)))
	e.shove += d * 3.2
	e.aim_t = 0.0
	e.sees = true
	e.last_seen = player.global_position

func _turn() -> String:
	return "ronda" if undead else "oleada"

func _release() -> void:
	_thrown = true
	var c := player.cam.global_transform
	var f := -c.basis.z
	var p: Vector3
	if player.third > 0.5:
		p = player.hero.hand_r()
	else:
		p = c.origin + f * 0.35 + c.basis.x * 0.18 - Vector3(0, 0.15, 0)
	# (not out through a wall the hand is up against)
	var o := player.eye()
	var w := Phys.ray(self, o, p, Phys.SOLID)
	if not w.is_empty():
		p = o
	nades.throw(throw_kind, p, f * (15.0 if throw_kind == "frag" else 13.5) + Vector3(0, 3.2, 0) + player.velocity * 0.6)
	Sfx.ui("whoosh", -5.0, randf_range(0.95, 1.08))

## How far from the sight's line a round may leave, now (radians).
func _cone() -> float:
	var a := vm.aim
	var moving := clampf(player.moving_speed() / 2.3, 0.0, 1.0)
	var sp: Array = gun["spread"]
	return ((sp[0] * (1.0 - a) * float(Mounts.worth(gun["id"])["hip"]) + sp[1] * a) * (1.0 + moving * 0.9) + spread * (0.014 - a * 0.009)) * (1.0 - 0.22 * player.crouch)

## Is a soldier under the crosshair, with nothing before him?
func _on_target() -> bool:
	var c := player.cam.global_transform
	var f := -c.basis.z
	var far := float(gun["range"])
	for e in enemies:
		if not e.alive:
			continue
		var to: Vector3 = e.global_position + Vector3(0, 1.0, 0) - c.origin
		var d := to.dot(f)
		if d < 1.0 or d > far or (to - f * d).length_squared() > 2.0:
			continue
		var h: Dictionary = e.body.hit_test(c.origin, f, far)
		if not h.is_empty():
			var from := c.origin + f * maxf(0.0, (player.eye() - c.origin).dot(f))
			return Phys.ray(self, from, c.origin + f * float(h["t"]), Phys.SOLID).is_empty() and not nades.smoke_blocks(from, e.eye())
	return false

func _fire() -> void:
	mag -= 1
	stat["shots"] += 1
	_shots_total += 1
	cooldown = 60.0 / float(gun["rpm"])
	_last_shot = time
	var a := vm.aim
	var worth := Mounts.worth(gun["id"])
	var kick: float = gun["recoil"] * worth["recoil"]
	var cone := _cone()
	spread = minf(1.0, spread + 0.11 * sqrt(kick))
	var third := player.third > 0.5
	var c := player.cam.global_transform
	var o := c.origin
	var f := -c.basis.z
	if third: # behind the body the round starts level with it: nothing between the lens and the back is hit
		o += f * maxf(0.0, (player.eye() - o).dot(f))
		if not Phys.ray(self, player.eye(), o, Phys.SOLID).is_empty(): # (the shoulder past a corner)
			o = player.eye()
	# the sight is set so the round crosses its line at fifty metres
	var up := Bullets.holdover(gun, 25.0 if gun["kind"] in ["pistol", "shotgun"] else 50.0)
	var muzzle: Vector3 = player.hero.muzzle.global_position if third else vm.to_world(vm.parts["muzzle"], player.cam).origin
	var n: int = gun.get("pellets", 1)
	var wx: float = (randf() - 0.5) * (cone * 0.6 if n > 1 else 0.0)
	var wy: float = (randf() - 0.5) * (cone * 0.6 if n > 1 else 0.0)
	for i in n:
		var r: float = sqrt(randf()) * (float(gun.get("choke", cone)) if n > 1 else cone)
		var t := randf() * TAU
		var d: Vector3 = (f + c.basis.x * (cos(t) * r + wx) + c.basis.y * (sin(t) * r + wy + up)).normalized()
		Bullets.I.shoot(o, d, gun, null, muzzle, 1.0 if n == 1 and _shots_total % 4 == 0 else 0.0, i)
	var k := (1.0 - a * 0.35) * kick
	if gun.has("rc"):
		_climb(gun["rc"], k)
	else:
		player.jolt(randf_range(0.010, 0.016) * k, randf_range(-0.005, 0.005) * k, randf_range(-0.004, 0.004), 0.45)
	player.shake(0.35 * minf(2.0, k))
	vm.fire(mag == 0, not third)
	player.hero.fire(third)
	Haptics.fire(kick)
	if gun.get("action", "") != "pump":
		_eject()
	_last_round = time
	var gas := MuzzleFlash.of(gun)
	_heat = minf(1.5, _heat + 0.13 * gas)
	Fx.I.muzzle_gas(muzzle, f, gas / 0.62 * (0.6 if Mounts.quiet(gun["id"]) else 1.0) * (1.0 if third else 1.0 - 0.5 * a))
	Sfx.own_shot(gun["id"], Mounts.quiet(gun["id"]))
	# those who hear it come looking
	for e in enemies:
		if e.alive and not e.sees and e.global_position.distance_to(player.global_position) < float(worth["heard"]):
			e.last_seen = player.global_position
			e.repath = minf(e.repath, 0.4)

## The view thrown up by a gun with a climb of its own (weapons.json "rc"): shot by shot along its pattern,
## the first of a burst less than the rest.
func _climb(rc: Dictionary, k: float) -> void:
	if time - _last_round > float(rc["rest"]) + 60.0 / float(gun["rpm"]):
		_burst_n = 0
	var pat: Array = rc["pattern"]
	var at: Array = pat[_burst_n % pat.size()]
	var mean := 0.0
	for q: Array in pat:
		mean += float(q[0]) / pat.size()
	var one := 0.013 * k * (float(rc["first"]) if _burst_n == 0 else 1.06) / mean
	var by := float(rc["random"])
	player.jolt(one * float(at[0]) * randf_range(1.0 - by, 1.0 + by), -one * (float(at[1]) + randf_range(-by, by) * mean * 0.6), randf_range(-0.004, 0.004), 0.45)
	_burst_n += 1

# ------------------------------------------------------------------- hits
func hit_soldier(who: Node3D, h: Dictionary, r: Bullets.Round, d: Vector3) -> void:
	if undead:
		undead.hit(who as Zombie, h, r, d)
		return
	var e := who as Enemy
	if not e.alive:
		return
	stat["hits"] += 1
	var part: String = h["zone"]
	var side: float = h["side"]
	var n: int = gun.get("pellets", 1) if r.def == gun else r.def.get("pellets", 1)
	var ar: Dictionary = e.body.armor.take(h["part"], h["normal"], d, r.def["caliber"])
	var stopped: bool = ar.get("stopped", false)
	var z: Array = Soldier.ZONES[part]
	var dmg: float = float(r.dmg[z[0]]) * float(z[1]) * randf_range(0.9, 1.1) * float(ar.get("keep", 1.0)) * r.keep
	if n > 1:
		dmg *= clampf(1.3 - r.gone / float(r.def["range"]), 0.2, 1.0)
	else: # what the air took of its punch
		dmg *= clampf(r.v.length_squared() / (r.v0 * r.v0) * 0.6 + 0.45, 0.4, 1.0)
	var through := r.pierced
	if e.hp - dmg <= 0.0:
		if through:
			stat["wallbangs"] += 1
		if player.slide_k() > 0.2:
			stat["slideKills"] += 1
	e.hp -= dmg
	var p: Vector3 = h["point"]
	if stopped:
		Fx.I.impact(p, h["normal"], "armor", d, 1.0 if n == 1 else 0.5, false)
		if r.pellet < 3:
			Sfx.at("impact_metal", p, 0.0, randf_range(1.05, 1.3), 6.0, 90.0)
		if r.pellet == 0 and randf() < 0.4:
			Sfx.at("ricochet", p, 0.0, randf_range(0.95, 1.1), 6.0, 90.0)
	else:
		Fx.I.impact(p, -d, "head" if part == "head" else "body", d)
		if r.pellet < 3:
			Sfx.at("impact_body", p, 0.0, randf_range(0.92, 1.08), 6.0, 90.0)
	var head := part == "head" and not stopped
	if ar.get("knock", false) and ar.get("kind", "") == "helmet":
		e.body.knock_helmet(d)
	var down := false
	if e.hp <= 0.0 and not e.downed and not e.body.W["unarmed"] and not head and part != "neck" and not through and e.hp > -30.0 and r.pellet == 0 and randf() < DOWN_CHANCE:
		down = true
		e.go_down()
	var killed := e.hp <= 0.0
	hud.hit_marker(killed, head, stopped and not killed)
	Sfx.ui("kill" if killed else ("hit_head" if head else "hit"), -4.0)
	Haptics.hit(killed, head)
	if ar.get("cracked", false) and r.pellet == 0:
		hud.toast("PLACA ROTA", 0.9)
	# the round's way in his own frame, and the side it came in on
	var c := cos(e.yaw)
	var s := sin(e.yaw)
	var ld := Vector3(d.x * c - d.z * s, 0, d.x * s + d.z * c)
	var push := (14.0 + 12.0 * float(r.def["recoil"])) / sqrt(float(n)) * maxf(r.keep, 0.4)
	if killed:
		if head:
			stat["headshots"] += 1
		kill(e, p, d * push, head)
	elif down:
		e.body.react("chest", side, ld, 1.0)
	else:
		if is_zero_approx(side):
			side = clampf(((p.x - e.global_position.x) * -c + (p.z - e.global_position.z) * s) / 0.16, -1.0, 1.0)
		var k := float(r.def["dmg"][0]) / 35.0 * (0.6 if through else 1.0) * (0.75 if stopped else 1.0)
		var off: float = e.body.react(part, side, ld, k)
		if not stopped:
			e.wound(part, side, dmg)
		e.stagger = maxf(e.stagger, off)
		e.aim_t *= 0.0 if part in ["arm", "forearm"] else 0.4
		e.shove += Vector3(d.x, 0, d.z) * (0.25 if part in ["thigh", "shin", "foot"] else 0.7) * minf(2.5, k)
		e.last_seen = player.global_position
		e.sees = true
		e.see_t = 0.5

func kill(e: Node3D, point: Vector3, j: Vector3, _head: bool) -> void:
	if not e.alive:
		return
	if doors.inside(player.global_position):
		stat["boxKills"] += 1
	stat["kills"] += 1
	if randf() < 0.3:
		drop_plate(e.global_position)
	e.die(point, j)

func lamp_hit(head: Lamps.Head, p: Vector3) -> void:
	if lamps.shoot(head, p):
		stat["lightsOut"] += 1
		hud.toast("REFLECTOR APAGADO · ZONA A OSCURAS", 1.6)

func _blast(p: Vector3) -> void:
	if undead:
		undead.blast(p)
	for e in enemies if not undead else []:
		if not e.alive:
			continue
		var c: Vector3 = e.global_position + Vector3(0, 1.0, 0)
		var d := c.distance_to(p)
		if d > 8.5 or not Phys.ray(self, p + Vector3(0, 0.15, 0), c, Phys.SOLID).is_empty():
			continue
		var dmg := 200.0 * pow(1.0 - d / 8.5, 1.25)
		e.hp -= dmg
		var way := (c - p) * Vector3(1, 0, 1)
		way = way.normalized() if way.length() > 0.01 else Vector3.FORWARD
		var cy := cos(e.yaw)
		var sy := sin(e.yaw)
		if e.hp <= 0.0:
			e.velocity += way * 2.0
			kill(e, Vector3.INF, Vector3.ZERO, false)
			stat["nadeKills"] += 1
			hud.hit_marker(true, false, false)
			Sfx.ui("kill", -4.0)
		else:
			e.body.stun(Vector3(way.x * cy - way.z * sy, 0, way.x * sy + way.z * cy), minf(1.5, dmg / 40.0))
			e.stagger = 0.8 + minf(0.8, dmg / 80.0)
			e.shove += way * 1.2
			e.last_seen = player.global_position
			e.repath = minf(e.repath, 0.3)
			hud.hit_marker(false, false, false)
	var at := player.global_position + Vector3(0, 1.0, 0)
	var pd := at.distance_to(p)
	if pd < 7.5 and Phys.ray(self, p + Vector3(0, 0.15, 0), at, Phys.SOLID).is_empty():
		hurt_player(roundf(120.0 * pow(1.0 - pd / 7.5, 1.2)), p)
	var k := clampf(1.4 - pd / 18.0, 0.0, 1.2)
	player.shake(k)
	player.jolt(0.01 * k, (randf() - 0.5) * 0.02 * k, (randf() - 0.5) * 0.05 * k, 0.0)
	if pd < 25.0:
		Haptics.hurt(20.0 * k)
	hud.suppress(0.4 * k)
	doors.blast(p)
	# the loose things and the dead (and those it has just killed) fly, by their mass
	Phys.blast(self, p, 80.0, 7.5, Phys.PROP | Phys.CASE | Phys.GUN | Phys.NADE)
	get_tree().physics_frame.connect(func() -> void: Phys.blast(self, p, 8.0, 8.0, Phys.BODY, 1.0), CONNECT_ONE_SHOT)

# ------------------------------------------------------------------- waves
func alive() -> int:
	var n := 0
	for e in enemies:
		n += int(e.alive)
	return n

func _start_wave() -> void:
	wave += 1
	queue = mini(24, roundi((3 + 2 * (wave - 1)) * float(Rules.now()["crowd"])))
	between = -1.0
	spawn_t = 0.0
	hud.banner("OLEADA %d" % wave, "Elimina a todos los hostiles")

func _cleared() -> void:
	between = 8.0
	hud.banner("OLEADA SUPERADA", "Vida y munición repuestas, dos placas más", 3.2)
	hp = minf(full_hp, hp + 40.0 * full_hp / 100.0)
	give_plate(2)
	reserve = int(gun["reserve"])
	for id in kit:
		if id != kit[slot]:
			var f := _full(id)
			ammo[id] = [maxi(ammo[id][0], f[0]), f[1]]
	frag = mini(3, frag + 1)
	smoke = mini(3, smoke + 1)
	if reload_t < 0.0:
		mag = maxi(mag, Mounts.rounds(gun["id"]))
		vm.refill()

func _spawn() -> bool:
	var e: Enemy = null
	for o in enemies:
		if not o.alive and not o.dying:
			e = o
			break
	if e == null: # the longest dead, out of sight if it can be
		var best := -1.0
		for o in enemies:
			if o.alive or o.dead_t < 4.0:
				continue
			var s: float = o.dead_t + (0.0 if player.cam.is_position_in_frustum(o.body.body_pos()) else 1000.0)
			if s > best:
				best = s
				e = o
	if e == null:
		return false
	var pp := player.global_position
	if site:
		var p := out_of_sight(e, pp)
		if p == Vector3.INF:
			return false
		if e.dying:
			e.bury()
		e.activate(p + Vector3(0, 0.03, 0), atan2(-(pp.x - p.x), -(pp.z - p.z)), wave)
		return true
	for tries in 60:
		var a := randf() * TAU
		var d := randf_range(30, 75)
		var p := Vector3(clampf(pp.x + cos(a) * d, X0 + 4, X1 - 4), 0.03, clampf(pp.z + sin(a) * d, Z0 + 2, Z1 - 2))
		if not free_at(p) or p.distance_to(pp) < 26.0:
			continue
		if tries < 40 and line_clear(pp, p):
			continue
		var close := false
		for o in enemies:
			if o.alive and o.global_position.distance_to(p) < 4.0:
				close = true
		if close or find_path(p, pp).size() < 2:
			continue
		if e.dying:
			e.bury()
		e.activate(p, atan2(-(pp.x - p.x), -(pp.z - p.z)), wave)
		return true
	return false

## Where one comes in on a migrated map: out of sight, some way off by the way he will walk.
## Forty places were tried at once, with the way from each, the instant he was due: seventy thousandths of a second. Now
## one is always being looked for, some places at each frame and the ways on another thread, and INF is "not yet".
var _spot := Vector3.INF
var _spot_at := 0.0
var _spots := PackedVector3Array()
var _spot_far := 30.0
var _tried := 0
func out_of_sight(e: Node3D, pp: Vector3, far := 30.0) -> Vector3:
	_spot_far = far
	var p := _spot
	_spot = Vector3.INF
	return p if p != Vector3.INF and _hides(p, pp, e) else Vector3.INF

func _hides(p: Vector3, pp: Vector3, e: Node3D = null) -> bool:
	if p.distance_squared_to(pp) < 81.0 or Phys.ray(self, player.eye(), p + Vector3(0, 1.4, 0), Phys.SOLID).is_empty():
		return false
	for o in enemies:
		if o != e and o.alive and o.global_position.distance_squared_to(p) < 9.0:
			return false
	return true

func _scout() -> void:
	if _spot != Vector3.INF: # (he moves, and sees other places)
		if time - _spot_at > 2.5:
			_spot = Vector3.INF
		return
	var got: Variant = site.found(&"spot")
	if got != null:
		_spot = got
		_spot_at = time
		return
	if site._seeking.has(&"spot"):
		return
	var all := site.places()
	if all.is_empty():
		return
	var pp := player.global_position
	for i in 4:
		var p := all[randi() % all.size()]
		if _hides(p, pp):
			_spots.append(p)
	_tried += 4
	if _tried >= 40 or _spots.size() >= 16:
		if not _spots.is_empty():
			site.seek_best(&"spot", _spots, pp, _spot_far)
		_spots = PackedVector3Array()
		_tried = 0

## (checks) a soldier at (x, z) now, the waves held back.
func debug_spawn(x: float, z: float, y := 0.0) -> Node3D:
	held_back = true
	if undead:
		return undead.debug_spawn(Vector3(x, (site.floor_at(Vector3(x, y, z)).y if site else 0.0), z))
	for e in enemies:
		if not e.alive and not e.dying:
			var pp := player.global_position
			e.activate(Vector3(x, (site.floor_at(Vector3(x, y, z)).y if site else 0.0) + 0.03, z), atan2(-(pp.x - x), -(pp.z - z)), 1)
			return e
	return null

## Behind the loading screen: everything that only a fight shows, before the eye for a few frames, so
## that the first shot and the first man down find their drawing ready made. (Each new kind of it
## stopped the game at the worst moment, for as long as the driver took to make it.)
## (then: what else has to be seen while they stand there)
func rehearse(frame: Callable, then := Callable()) -> void:
	var back := held_back
	var was := player.third
	var view: Variant = Settings.v["view"]
	var eye := player.eye()
	var f := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	var side := Vector3(-f.z, 0, f.x)
	var men := []
	for i in 2:
		var q := eye + f * (3.6 + i) + side * (i * 1.6 - 0.8)
		var e := debug_spawn(q.x, q.z, player.global_position.y)
		if e:
			e.frozen = true
			men.append(e)
	await frame.call()
	vm.at_hand()
	player.hero.at_hand()
	await frame.call()
	if undead:
		await undead.rehearse(frame, men, f)
	elif men.size() > 1: # (one of them already down, without his helmet)
		men[1].alive = false
		men[1].body.knock_helmet(f)
		men[1].body.die(f * 0.5, eye + f * 4.6, f * 5.0)
	beam.trial = true
	for third in [0.0, 1.0]:
		Settings.v["view"] = int(third)
		player.third = third
		await frame.call()
		var p := eye + f * 2.8
		for kind in ["metal", "ground", "wood", "plastic", "head"]:
			Fx.I.impact(p + side * randf_range(-0.8, 0.8), -f, kind, f)
		Fx.I.explosion(Vector3(p.x, 0.2, p.z) + f * 3.0)
		Fx.I.pool(p)
		Fx.I.lamp_burst(p + f)
		Fx.I.muzzle_gas(p, f, 1.0)
		Fx.I.muzzle_smoke(p, 1.0)
		for cal in ["5.56", "12"]:
			Debris.I.casing(Transform3D(Basis.IDENTITY, p), cal)
		_drop_mag()
		if third == 0.0:
			for kind in ["frag", "smoke"]:
				nades.throw(kind, p + side * 0.4 + Vector3(0, 0.3, 0), Vector3.ZERO)
				nades.live[-1].t = -99.0 if kind == "frag" else 99.0 # (the frag never goes off: it would hurt who waits)
		for lit in 2:
			vm.K["flash"].shot(true)
			vm._flash_t = 0.05
			player.hero.fire(true)
			for e: Enemy in men if not undead else []:
				e.body.flash.shot(true)
				e.body._s_flash = 0.05
			Fx.I.streak(p + f * 4.0, f * 2.0 + side, 0.02, Vector3.ONE, 1.0)
			await frame.call()
	if then.is_valid():
		beam.trial = false
		await then.call()
	Settings.v["view"] = view
	player.third = was
	held_back = back
	beam.trial = false
	Fx.I.clear()
	Fx.I._flash_k = 0.0
	Fx.I._flash_light.visible = false
	Debris.I.clear()
	nades.clear()
	Bullets.I.clear()
	if undead:
		undead.restart()
		men.clear()
	for e: Enemy in men:
		e.frozen = false
		e.alive = false
		e.collision_layer = 0
		e.set_physics_process(false)
		e.bury()
	await frame.call()

## Life and armour as at the start.
func _whole() -> void:
	full_hp = Rules.life()
	hp = full_hp
	var p: Array = Rules.now()["plates"]
	plate = PLATE * float(p[0])
	spare = p[1]
	plate_t = -1.0

func restart() -> void:
	_whole()
	for d: Array in _dropped:
		(d[0] as Node3D).queue_free()
	_dropped.clear()
	dead = false
	dead_t = 0.0
	_death_shown = false
	for id in kit:
		ammo[id] = _full(id)
	slot = 0
	_take(true)
	vm.refill()
	vm.draw_up()
	props.reset()
	nades.clear()
	lamps.reset()
	doors.reset()
	Bullets.I.clear()
	Debris.I.clear()
	Fx.I.clear()
	cooldown = 0.0
	throw_t = -1.0
	hit_t = -1.0
	wave = 0
	queue = 0
	between = 2.5
	_zero()
	frag = 2
	smoke = 2
	started = time
	if undead:
		undead.restart()
	for e in enemies if not undead else []:
		e.alive = false
		e.collision_layer = 0
		e.set_physics_process(false)
		e.bury()
	player.respawn(world.spawn["pos"], world.spawn["yaw"])
	hud.hide_death()

# ------------------------------------------------------------------- what the challenges count
func _tell() -> void:
	var won := []
	for k in TRACKED:
		if stat[k] > _told[k]:
			won += Progress.add(k, stat[k] - _told[k])
			_told[k] = stat[k]
	if wave > _told_wave:
		won += Progress.best("round" if undead else "wave", wave)
		_told_wave = wave
	for c in won:
		_announce(c)

func _announce(c: Dictionary) -> void:
	hud.toast("DESAFÍO «%s» · %s DESBLOQUEADO" % [String(c["name"]).to_upper(), Progress.reward_name(c).to_upper()], 3.2)
	Sfx.ui("unlock", 0.0)

# ------------------------------------------------------------------- every frame
func _process(dt: float) -> void:
	if player == null or paused:
		return
	dt = minf(dt, 0.05)
	time += dt
	if not dead:
		player.aiming = hud.aim and reload_t < 0.0 and throw_t < 0.0 and hit_t < 0.0 and plate_t < 0.0
	cooldown = maxf(0.0, cooldown - dt)
	spread = maxf(0.0, spread - dt * 1.6)
	switch_t = maxf(0.0, switch_t - dt)
	if reload_t >= 0.0:
		reload_t += dt
		if reload_t >= reload_len:
			if gun["kind"] != "shotgun":
				var take := maxi(0, mini(Mounts.rounds(gun["id"]) + (0 if _dry else 1) - mag, reserve))
				mag += take
				reserve -= take
			reload_t = -1.0
	if hit_t >= 0.0:
		hit_t += dt
		if not _landed and hit_t >= float(ViewModel.HIT_AT[hit_kind]) and not dead:
			_land()
		if hit_t >= float(ViewModel.HIT_T[hit_kind]) or dead:
			hit_t = -1.0
	if throw_t >= 0.0:
		throw_t += dt
		if not _thrown and throw_t >= ViewModel.RELEASE and not dead:
			_release()
		if throw_t >= ViewModel.THROW_T or dead:
			throw_t = -1.0
	_tell()
	_trigger()
	vm.lowered = not dead and mag == 0 and reserve <= 0 and reload_t < 0.0 and throw_t < 0.0
	# ---- the player
	since_hit += dt
	if not dead and hp < full_hp and since_hit > float(Rules.now()["rest"]):
		hp = minf(full_hp, hp + float(Rules.now()["heal"]) * full_hp / 100.0 * dt)
	Sfx.I.heartbeat(dt, hp / full_hp * 100.0)
	_strays(dt)
	_plates(dt)
	var pp := player.global_position
	if site == null:
		Sfx.I.openness = doors.openness(pp)
	elif site.kind["sound"] == "out" and Engine.get_physics_frames() % 12 == 0:
		Sfx.I.openness = 0.0 if site.roofed(player.eye()) else 1.0
	var box := doors.inside(pp)
	player.underfoot = "metal" if box else ""
	var b := doors.nearest(pp, doors.reach, player.facing()) if not dead else null
	hud.set_use(undead.near_use["say"] if undead and not undead.near_use.is_empty() else (("CERRAR PUERTA" if doors.is_open(b) else "ABRIR PUERTA") if b else ""))
	if dead:
		dead_t += dt
		if dead_t > 1.4 and not _death_shown:
			_death_shown = true
			_tell()
			if stat["kills"] >= 10 and stat["shots"] > 0 and float(stat["hits"]) / stat["shots"] >= 0.45:
				for c in Progress.add("accGames"):
					_announce(c)
			hud.show_death(Progress.save_game({"round" if undead else "wave": wave, "kills": stat["kills"], "headshots": stat["headshots"], "shots": stat["shots"], "hits": stat["hits"], "time": time - started}), stat["shots"])
	elif undead:
		if not held_back:
			if site and undead.free and undead.left + undead.boss_due > 0:
				_scout()
			undead.run(dt)
	elif not held_back:
		if between >= 0.0:
			between -= dt
			if between <= 0.0:
				_start_wave()
		else:
			spawn_t -= dt
			if site and queue > 0:
				_scout()
			if queue > 0 and spawn_t <= 0.0 and alive() < mini(POOL, 3 + ceili(wave / 2.0)):
				if _spawn():
					queue -= 1
					spawn_t = 1.2
				else:
					spawn_t = 0.5
			if queue == 0 and alive() == 0:
				_cleared()
	for e in enemies if not undead else []:
		if e.dying and e.dead_t > CORPSE_T:
			e.bury()
	# ---- a thread of smoke off the muzzle after a string of shots, not in the middle of it
	_heat = maxf(0.0, _heat - dt * 0.35)
	_smoke_t -= dt
	if _heat > 0.3 and _smoke_t <= 0.0 and time - _last_round > 0.18 and time - _last_round < 3.0 and not dead:
		_smoke_t = 0.05
		var m: Vector3 = player.hero.muzzle.global_position if player.third > 0.5 else vm.to_world(vm.parts["muzzle"], player.cam).origin
		Fx.I.muzzle_smoke(m, minf(1.0, _heat - 0.3))
	_kit_sounds()
	# ---- the screen
	var tp := player.third > 0.5
	# (the crosshair opens as far as a round may stray, on this screen and through this lens)
	var gap := clampf(maxf(_cone(), float(gun.get("choke", 0.0))) / tan(deg_to_rad(player.cam.fov * 0.5)) * hud.W.y * 0.5, 5.0, 80.0)
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.05
		hud.hot = not dead and _on_target()
	hud.frame(1.0 if dead else (0.0 if tp else vm.aim), gap, tp and vm.aim > 0.5)

func use() -> bool:
	if undead and not dead and undead.use():
		return true
	var b := doors.nearest(player.global_position, doors.reach, player.facing()) if not dead else null
	if b == null:
		return false
	doors.toggle(b)
	Haptics.reload()
	return true

func _trigger() -> void:
	var pulled := hud.pulls != _pulls
	_pulls = hud.pulls
	if not hud.firing or pulled:
		_semi = false
	var on: bool = hud.firing or pulled
	if on and reload_t >= 0.0 and gun["kind"] == "shotgun" and mag > 0 and not _semi: # its loading cut short
		vm.cancel_reload()
		reload_t = -1.0
	var bursting: bool = gun["fire"] == "burst" and _burst > 0
	if on and plate_t >= 0.0:
		stop_plate()
	if not dead and (on or bursting) and reload_t < 0.0 and plate_t < 0.0 and cooldown <= 0.0 and throw_t < 0.0 and hit_t < 0.0 and not player.busy() and switch_t <= 0.0 and (not _semi or bursting):
		if gun["fire"] != "auto":
			_semi = true
		if gun["fire"] == "burst":
			_burst = _burst - 1 if bursting else 2
		if mag > 0:
			_fire()
		else:
			_burst = 0
			Sfx.ui("empty")
			cooldown = 0.3
			if reserve <= 0:
				vm.dry_click()
				if time - _dry_told > 2.5:
					_dry_told = time
					hud.toast("SIN MUNICIÓN · cómprala en la pared o en el cofre" if undead else "SIN MUNICIÓN · llega con la próxima oleada", 1.6)
			reload()
	if not dead and mag == 0 and reload_t < 0.0 and reserve > 0 and not hud.firing and switch_t <= 0.0:
		reload()

func _kit_sounds() -> void:
	var w: Array = _was["sight"]
	if w.is_empty() or w[0] != gun["id"] or w[1] != vm.parts["fit"]["sight"]:
		if not w.is_empty() and w[0] == gun["id"]:
			Sfx.ui("flip")
		_was["sight"] = [gun["id"], vm.parts["fit"]["sight"]]
	if player.aiming != _was["aim"] and not dead:
		Sfx.ui("aim_on" if player.aiming else "aim_off", -4.0, randf_range(0.95, 1.05))
	_was["aim"] = player.aiming
	if player.crouching() != _was["crouch"]:
		Sfx.ui("crouch_down" if player.crouching() else "crouch_up", -3.0)
	_was["crouch"] = player.crouching()

## A strike lights every soldier on the apron: the radar marks them.
func lightning(k: float) -> void:
	flash = k
	if k > 0.45:
		for e in enemies:
			if e.alive:
				e.flash_t = 1.0

## Down a bank at the edge of a map, where no way leads back and nobody follows, he is put back where he left.
var _ok := Vector3.INF
var _ok_t := 0.0
var _astray := 0.0
func _strays(dt: float) -> void:
	_ok_t -= dt
	if site == null or dead or _ok_t > 0.0 or not site.ready_ways():
		return
	_ok_t = 0.25
	var p := player.global_position
	var c := site.near(p)
	var off := Vector2(c.x - p.x, c.z - p.z).length()
	if off < 0.4 and absf(c.y - p.y) < 0.6:
		if player.is_on_floor():
			_ok = p
		_astray = 0.0
	elif off > 2.6 or c.y - p.y > 1.7:
		_astray += 0.25 if c.y - p.y < 4.0 else 1.0
		if _astray > 0.9 and _ok != Vector3.INF:
			_astray = 0.0
			player.respawn(_ok, player.yaw)
			hud.toast("Por ahí no se puede seguir", 2.0)
	else:
		_astray = maxf(0.0, _astray - 0.25)
