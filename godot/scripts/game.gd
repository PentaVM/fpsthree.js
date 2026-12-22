extends Node3D
## The fight (game.js): waves of hostile soldiers, a few alive at a time, who
## come at the player along a grid over the yard (A* on AStarGrid2D), and
## health on both sides. Wave n sends 3 + 2(n-1) soldiers (18 at most); the
## player gets 40 health back between waves and heals after 6 s unhurt.

const POOL := 6
const CELL := 1.2
const X0 := -190.0
const X1 := 190.0
const Z0 := -68.8
const Z1 := 70.0
const R := 0.5
const REGEN_AFTER := 6.0
const REGEN_RATE := 7.0

var player: CharacterBody3D
var audio: Node
var hud: CanvasLayer
var solids: Array
var grid := AStarGrid2D.new()
var enemies: Array = []
var wave := 0
var queue := 0
var between := 3.0
var kills := 0
var headshots := 0
var since_hit := 99.0
var dead := false
var dead_t := 0.0
var _tracers: Array = []
var _sparks: Array = []
var _spark_i := 0

func setup(p: CharacterBody3D, h: CanvasLayer, s: Array) -> void:
	player = p
	hud = h
	solids = s
	_build_grid()
	for i in POOL:
		var e: CharacterBody3D = CharacterBody3D.new()
		e.set_script(preload("res://scripts/enemy.gd"))
		e.game = self
		add_child(e)
		e.visible = false
		e.alive = false
		e.collision_layer = 0
		e.global_position = Vector3(0, -50, 0)
		enemies.append(e)
	for i in 8:
		var sp := CPUParticles3D.new()
		sp.emitting = false
		sp.one_shot = true
		sp.amount = 10
		sp.lifetime = 0.3
		sp.explosiveness = 1.0
		sp.spread = 45.0
		sp.initial_velocity_min = 1.5
		sp.initial_velocity_max = 5.0
		sp.gravity = Vector3(0, -9.8, 0)
		sp.direction = Vector3(0, 0, 1)
		var bm := BoxMesh.new()
		bm.size = Vector3(0.01, 0.01, 0.04)
		var mm := StandardMaterial3D.new()
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mm.albedo_color = Color(1.0, 0.75, 0.35)
		bm.material = mm
		sp.mesh = bm
		add_child(sp)
		_sparks.append(sp)
	for i in 6:
		var t := MeshInstance3D.new()
		t.mesh = ImmediateMesh.new()
		var tm := StandardMaterial3D.new()
		tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tm.albedo_color = Color(1.0, 0.55, 0.25, 0.7)
		t.material_override = tm
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t.set_meta("t", 0.0)
		add_child(t)
		_tracers.append(t)

# ------------------------------------------------------------------- the grid

func _build_grid() -> void:
	var nx := int(ceil((X1 - X0) / CELL))
	var nz := int(ceil((Z1 - Z0) / CELL))
	grid.region = Rect2i(0, 0, nx, nz)
	grid.cell_size = Vector2(CELL, CELL)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	# each box marks the cells whose centres are within R of it
	for b in solids:
		var cx: float = b.cx
		var cz: float = b.cz
		var hx: float = b.hx
		var hz: float = b.hz
		var ry: float = b.get("ry", 0.0)
		var c := cos(ry)
		var s := sin(ry)
		var ex := absf(c) * hx + absf(s) * hz + R
		var ez := absf(s) * hx + absf(c) * hz + R
		var i0 := maxi(0, int((cx - ex - X0) / CELL))
		var i1 := mini(nx - 1, int((cx + ex - X0) / CELL))
		var j0 := maxi(0, int((cz - ez - Z0) / CELL))
		var j1 := mini(nz - 1, int((cz + ez - Z0) / CELL))
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var px := X0 + (i + 0.5) * CELL - cx
				var pz := Z0 + (j + 0.5) * CELL - cz
				# into the box's own frame (three.js rotation.y)
				var lx := c * px - s * pz
				var lz := s * px + c * pz
				var dx := maxf(absf(lx) - hx, 0.0)
				var dz := maxf(absf(lz) - hz, 0.0)
				if dx * dx + dz * dz < R * R:
					grid.set_point_solid(Vector2i(i, j), true)

func _cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int((p.x - X0) / CELL), 0, grid.region.size.x - 1), clampi(int((p.y - Z0) / CELL), 0, grid.region.size.y - 1))

func _free_cell(c: Vector2i) -> Vector2i:
	if not grid.is_point_solid(c):
		return c
	for r in range(1, 8):
		for dj in range(-r, r + 1):
			for di in range(-r, r + 1):
				if maxi(absi(di), absi(dj)) != r:
					continue
				var n := c + Vector2i(di, dj)
				if grid.is_in_boundsv(n) and not grid.is_point_solid(n):
					return n
	return c

## A way through the yard in world (x, z), or empty.
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := _free_cell(_cell(from))
	var b := _free_cell(_cell(to))
	var ids := grid.get_id_path(a, b)
	var out := PackedVector2Array()
	for id in ids:
		out.append(Vector2(X0 + (id.x + 0.5) * CELL, Z0 + (id.y + 0.5) * CELL))
	# fewer turns: skip what can be cut straight
	if out.size() > 2:
		var keep := PackedVector2Array([out[0]])
		var i := 0
		while i < out.size() - 1:
			var j := mini(out.size() - 1, i + 12)
			while j > i + 1 and not line_clear(Vector3(out[i].x, 0.6, out[i].y), Vector3(out[j].x, 0.6, out[j].y)):
				j -= 1
			keep.append(out[j])
			i = j
		out = keep
	return out

## Nothing solid between two points (the yard only: no soldiers, no zones).
func line_clear(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

# ------------------------------------------------------------------- waves

func _process(dt: float) -> void:
	if player == null:
		return
	since_hit += dt
	if dead:
		dead_t += dt
		return
	if since_hit > REGEN_AFTER and player.health < 100.0:
		player.health = minf(100.0, player.health + REGEN_RATE * dt)
	var alive := 0
	for e in enemies:
		if e.alive:
			alive += 1
		elif e.visible and e.dead_t > 12.0 and queue > 0:
			e.visible = false
	if between >= 0.0:
		between -= dt
		if between < 0.0:
			_next_wave()
	elif queue > 0 and alive < POOL:
		_spawn()
	elif queue == 0 and alive == 0:
		between = 3.0
		hud.banner("OLEADA %d SUPERADA" % wave, "Bajas: %d" % kills)
	hud.set_status("OLEADA %d · Hostiles: %d" % [wave, queue + alive])
	for t in _tracers:
		var k: float = t.get_meta("t") - dt
		t.set_meta("t", k)
		t.visible = k > 0.0

func _next_wave() -> void:
	wave += 1
	queue = mini(18, 3 + 2 * (wave - 1))
	if wave > 1:
		player.health = minf(100.0, player.health + 40.0)
		player.reserve = maxi(player.reserve, 120)
	hud.banner("OLEADA %d" % wave, "Elimina a todos los hostiles")

func _spawn() -> void:
	var e: Node = null
	for x in enemies:
		if not x.alive and not x.visible:
			e = x
			break
	if e == null:
		for x in enemies:
			if not x.alive and x.dead_t > 4.0:
				e = x
				break
	if e == null:
		return
	e.remove_meta("frozen")
	var pp := player.global_position
	for tries in 60:
		var a := randf() * TAU
		var d := randf_range(30.0, 75.0)
		var p := Vector2(clampf(pp.x + cos(a) * d, X0 + 4, X1 - 4), clampf(pp.z + sin(a) * d, Z0 + 2, Z1 - 2))
		var c := _cell(p)
		if grid.is_point_solid(c):
			continue
		if p.distance_to(Vector2(pp.x, pp.z)) < 26.0:
			continue
		var pos := Vector3(p.x, 0.05, p.y)
		if tries < 40 and line_clear(pos + Vector3(0, 1.5, 0), pp + Vector3(0, 1.5, 0)):
			continue # out of sight, if it can be
		var near := false
		for o in enemies:
			if o.alive and Vector2(o.global_position.x, o.global_position.z).distance_to(p) < 4.0:
				near = true
		if near:
			continue
		var path: PackedVector2Array = find_path(p, Vector2(pp.x, pp.z))
		if path.size() < 2:
			continue
		e.reset_rifle()
		e.spawn_at(pos, wave)
		e.yaw = atan2(-(pp.x - p.x), -(pp.z - p.y))
		e.path = path
		e.path_i = 1
		e.last_seen = pp
		queue -= 1
		return

# ------------------------------------------------------------------- hits

func on_hit(_e: Node, zone: String, point: Vector3) -> void:
	hud.hit_marker(zone == "head")
	if audio:
		audio.play("hit_head" if zone == "head" else "hit")
	_spark(point, Vector3.UP, Color(0.45, 0.04, 0.03))

func on_kill(_e: Node, head: bool) -> void:
	kills += 1
	if head:
		headshots += 1
	hud.hit_marker(true, true)
	if audio:
		audio.play("kill")

## An enemy's round: on the player, or wide into the yard.
func enemy_shot(_e: Node, from: Vector3, at: Vector3, hit: bool, _dist: float) -> void:
	var to := at
	if audio:
		audio.enemy_shot(from, from.distance_to(player.global_position))
	if hit and not dead:
		var dmg := roundf(randf_range(6.0, 10.0) * (0.9 + wave * 0.06))
		player.health -= dmg
		since_hit = 0.0
		hud.hurt(from)
		if audio:
			audio.play("hurt")
		if player.health <= 0.0:
			_die()
	else:
		var off := Vector3(randf_range(-1, 1), randf_range(-0.7, 0.4), randf_range(-1, 1)) * (0.9 + from.distance_to(at) * 0.02)
		var d := (at + off - from).normalized()
		var q := PhysicsRayQueryParameters3D.create(from, from + d * 120.0, 1)
		var h := get_world_3d().direct_space_state.intersect_ray(q)
		to = h.position if h else from + d * 120.0
		if h:
			_spark(h.position, h.normal, Color(1.0, 0.75, 0.35))
			# a round off the steel near him: its whine
			if audio and h.position.distance_to(player.global_position) < 9.0 and randf() < 0.5:
				audio.play_at("ricochet", h.position, -2.0, randf_range(0.9, 1.15))
	if randf() < 0.38:
		_tracer(from, to)

func _tracer(a: Vector3, b: Vector3) -> void:
	for t in _tracers:
		if t.get_meta("t") <= 0.0:
			var im: ImmediateMesh = t.mesh
			im.clear_surfaces()
			im.surface_begin(Mesh.PRIMITIVE_LINES)
			im.surface_add_vertex(a + (b - a).normalized() * 1.0)
			im.surface_add_vertex(b)
			im.surface_end()
			t.set_meta("t", 0.05)
			return

func _spark(p: Vector3, n: Vector3, c: Color) -> void:
	var sp: CPUParticles3D = _sparks[_spark_i % _sparks.size()]
	_spark_i += 1
	sp.global_position = p + n * 0.02
	sp.global_basis = Basis.looking_at(-n) if absf(n.y) < 0.99 else Basis.looking_at(-n, Vector3.FORWARD)
	(sp.mesh.material as StandardMaterial3D).albedo_color = c
	sp.restart()

func _die() -> void:
	dead = true
	dead_t = 0.0
	player.health = 0.0
	player.dead = true
	hud.death(wave, kills, headshots)

func restart() -> void:
	dead = false
	player.dead = false
	player.health = 100.0
	player.mag = player.MAG
	player.reserve = 150
	for e in enemies:
		e.alive = false
		e.visible = false
		e.collision_layer = 0
		e.reset_rifle()
	wave = 0
	queue = 0
	kills = 0
	headshots = 0
	between = 2.0
	player.global_position = player.get_meta("spawn")
	player.velocity = Vector3.ZERO

## (checks) a soldier at (x, z) now, the waves held back.
func debug_spawn(p: Vector2, sees_player := true) -> Node:
	between = -1.0
	queue = 0
	var e: Node = enemies[0]
	e.spawn_at(Vector3(p.x, 0.05, p.y), 1)
	var pp := player.global_position
	e.yaw = atan2(-(pp.x - p.x), -(pp.z - p.y))
	e.last_seen = pp
	e.sees = sees_player
	e.see_t = 3.0
	return e
