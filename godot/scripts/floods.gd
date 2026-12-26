class_name Floods
extends Node
## Which floods reach what moves. The yard's still pieces were told when it was baked
## (tools/lit.gd); a soldier, the hands, a crate ask the same maps as they go, by a sphere about
## them, and are drawn, and throw their shadow, for those alone: a flood that a stack of
## containers hides has no part in them. What nobody follows is lit by all of them.

const FIRST := 21 # of the ten bits, one each
const PLAIN := 1 << 5 # a followed thing's render layer in place of 1
const HELD := 1 << 6 # and of 16, what the eye alone sees
const MIRRORED := 1 << 7 # and of 1 << 10, what the wet ground alone sees
const PROXY := 1 << 3 # the yard as the wet ground sees it (tools/bake_mirror.gd): it sums the floods itself
const ALL := 0x3FF << FIRST
const EVERY := 6 # frames
# A flood whose map somebody moves in is drawn anew that frame, all of it: 2048 a side. So a man behind the eye, with
# nothing of him or of the shadow he throws in the picture (nor in the wet ground's), goes without the floods that
# light him there. They are given back in the very frame that any of it comes in, before it is drawn.
const LOOSE := 0.6 # metres over his own sphere: the shadow's soft edge, and a tick of his step
const LOW := -3.5 # nothing that a shadow falls on lies lower (the sea at the quay's foot)
const CALM := 15 # frames that it must have been so, before they are taken from him
const RIM := 1.03 # of the light's own edge in its map: the softening of a shadow reads a little past it

class One:
	var root: Node3D
	var up := 0.0
	var r := 1.0
	var bits := -1
	var still := false # (it is asked again only when it wakes)
	var seen := 0
	var man := false # a soldier, or one of the dead
	var cut := 0 # which of his floods he goes without now
	var calm := 0
	var gear := [] # what of him is drawn

static var I: Floods
var _all: Array[One] = []
var _turn: Array[Transform3D] = []
var _at := PackedVector3Array()
var _views: Array = [] # the sides of what the eye sees, and of what the wet ground's does
var _k: PackedVector2Array # tangent, reach
var _far: PackedFloat32Array # how deep each flood sees, the most of each block of its map
var _n := 0 # blocks a side
var _f := 0
var _out := false # (by day none of them burns, and there is nothing to ask)

func setup(world: Node3D) -> void:
	I = self
	process_priority = 110 # (after everything has moved, the eye too)
	if not world.has_meta("floods_far"):
		return
	_far = world.get_meta("floods_far")
	var i := 0
	for l in world.get_children():
		if l is SpotLight3D:
			_turn.append((l as SpotLight3D).global_transform.orthonormalized().affine_inverse())
			_at.append((l as SpotLight3D).global_position)
			_k.append(Vector2(tan(deg_to_rad(l.spot_angle)), l.spot_range))
			l.light_cull_mask &= ~(PLAIN | HELD | MIRRORED | PROXY)
			l.shadow_caster_mask = (l.shadow_caster_mask & ~(PLAIN | HELD | MIRRORED)) | 1 << (FIRST + i)
			i += 1
	_n = roundi(sqrt(_far.size() / float(i)))
	_round(world)

## A flood lights a round of its square map: in the corners, a fifth of it, there is no light to have a shadow in. The
## yard's own depth (tools/shade.gd), laid down again each time that anything moves in there, is laid in the round alone.
static func _round(world: Node3D) -> void:
	for g in world.get_children():
		var mi := g as MeshInstance3D
		if mi == null or not String(mi.name).begins_with("Flood") or not mi.mesh is ArrayMesh or mi.mesh.get_surface_count() != 1:
			continue
		var m := mi.material_override as ShaderMaterial
		if m == null or m.shader == null or not m.shader.resource_path.ends_with("shade.gdshader"):
			continue
		var was := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = was[Mesh.ARRAY_VERTEX]
		if was[Mesh.ARRAY_INDEX] != null or v.size() % 6 != 0: # (not strips of two triangles, as they were baked: left as it is)
			continue
		var now := PackedVector3Array()
		for i in range(0, v.size(), 6):
			var a := v[i]
			var b := v[i + 2]
			var y := 0.0 if a.y * b.y <= 0.0 else minf(absf(a.y), absf(b.y))
			if y >= RIM:
				continue
			var w := sqrt(RIM * RIM - y * y)
			var x0 := maxf(a.x, -w)
			var x1 := minf(b.x, w)
			if x1 > x0:
				now.append_array([Vector3(x0, a.y, a.z), Vector3(x1, a.y, a.z), Vector3(x1, b.y, a.z), Vector3(x0, a.y, a.z), Vector3(x1, b.y, a.z), Vector3(x0, b.y, a.z)])
		if now.is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = now
		var round := ArrayMesh.new()
		round.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mi.mesh = round

## Follow root, a sphere of r metres `up` over its origin (still: a thing that lies where it is).
static func follow(root: Node3D, r: float, up := 0.0, still := false) -> void:
	if I == null or I._turn.is_empty() or root == null:
		return
	var o := One.new()
	o.root = root
	o.r = r
	o.up = up
	o.still = still
	o.man = root is Enemy or root is Zombie
	I._all.append(o)

## The floods that reach any of a sphere, a bit each.
func reach(p: Vector3, r: float) -> int:
	var got := 0
	for i in _turn.size():
		var v := _turn[i] * p
		var d := -v.z
		if d < 0.05 or v.length_squared() > (_k[i].y + r) * (_k[i].y + r):
			continue
		var w := 1.0 / (d * _k[i].x)
		var q := Vector2(v.x, -v.y) * w
		var e := r * w
		if q.length_squared() > (1.0 + e) * (1.0 + e):
			continue
		var x0 := clampi(int((q.x - e + 1.0) * 0.5 * _n), 0, _n - 1)
		var x1 := clampi(int((q.x + e + 1.0) * 0.5 * _n), 0, _n - 1)
		var y0 := clampi(int((q.y - e + 1.0) * 0.5 * _n), 0, _n - 1)
		var y1 := clampi(int((q.y + e + 1.0) * 0.5 * _n), 0, _n - 1)
		var near := d - r - 0.2
		for y in range(y0, y1 + 1):
			var o := i * _n * _n + y * _n
			for x in range(x0, x1 + 1):
				if _far[o + x] > near:
					got |= 1 << i
					break
			if got & 1 << i:
				break
	return got

## anew: he may have taken something new in his hands since.
func _put(o: One, anew: bool) -> void:
	if anew or o.gear.is_empty():
		o.gear = o.root.find_children("*", "GeometryInstance3D", true, false)
	for g: Variant in o.gear:
		if not is_instance_valid(g):
			continue
		var l: int = g.layers
		var b := l & 0x1FFFFF
		if b & 1:
			b = b & ~1 | PLAIN
		if b & 16:
			b = b & ~16 | HELD
		if b & 1 << 10:
			b = b & ~(1 << 10) | MIRRORED
		b |= (o.bits & ~o.cut) << FIRST
		if b != l:
			g.layers = b

static func _where(o: One) -> Vector3:
	if o.root is Enemy and o.root.body.ragdoll: # (a dead man is where his body fell)
		return o.root.body.body_pos()
	return o.root.global_position + Vector3(0, o.up, 0)

## Which floods reach it now; returns whether it has to be told.
func _ask(o: One) -> bool:
	if o.still and o.bits >= 0 and (not o.root is RigidBody3D or (o.root as RigidBody3D).sleeping):
		return false
	if not o.root.is_visible_in_tree():
		return false
	var b := reach(_where(o), o.r)
	# (and now and then all the same: he may have taken something new in his hands)
	o.seen += 1
	if b != o.bits or o.seen % 8 == 0:
		o.bits = b
		return true
	return false

func _process(_dt: float) -> void:
	_f += 1
	if Weather.I and Weather.I.day:
		_out = true
		if _f % 120 == 0:
			for i in range(_all.size() - 1, -1, -1):
				if not is_instance_valid(_all[i].root):
					_all.remove_at(i)
		return
	if _out: # (night again: all of them anew)
		_out = false
		for o in _all:
			o.bits = -1
	var looked := false
	for i in range(_all.size() - 1, -1, -1):
		var o := _all[i]
		var told := false
		if (i + _f) % EVERY == 0 or o.bits < 0:
			if not is_instance_valid(o.root):
				_all.remove_at(i)
				continue
			told = _ask(o)
		var cut := o.cut
		if o.man and o.bits > 0 and is_instance_valid(o.root):
			if not looked:
				looked = true
				_look()
			cut = _spare(o)
		if told or cut != o.cut:
			o.cut = cut
			_put(o, told)

# ---------------------------------------------------------------- what is not in the picture
func _look() -> void:
	_views.clear()
	var c := get_viewport().get_camera_3d()
	if c == null:
		return
	_views.append(c.get_frustum())
	var m := get_parent().get("mirror") as SubViewport
	if m and m.render_target_update_mode != SubViewport.UPDATE_DISABLED:
		_views.append((m.get("cam") as Camera3D).get_frustum())

## May anything between two balls (and they themselves) be in any of the pictures?
func _shows(p: Vector3, r: float, q: Vector3, s: float) -> bool:
	for v: Array[Plane] in _views:
		var out := false
		for side in v:
			if side.distance_to(p) > r and side.distance_to(q) > s:
				out = true
				break
		if not out:
			return true
	return false

## The floods that a man goes without now, a bit each.
func _spare(o: One) -> int:
	if o.root is Enemy:
		var b: Soldier = o.root.body
		if not b.visible: # (behind a wall, or not come yet, he is not drawn at all: as he was, until he is)
			return o.cut
		if b.ragdoll and b.ragdoll._settled: # (he lies still, and has nothing drawn anew)
			return 0
	elif o.root.doll: # (one of the dead, falling: his body is not where he stood)
		return 0
	if not o.root.is_visible_in_tree():
		return o.cut
	var p := _where(o)
	var r := o.r + LOOSE
	var free := 0
	if not _views.is_empty() and not _shows(p, r, p, r):
		for i in _at.size():
			if o.bits & 1 << i == 0:
				continue
			# (his shadow: from him on, away from the lamp, as far as it lights or to under the ground, and as
			# much wider as it is farther)
			var l := _at[i]
			var way := p - l
			var k := (_k[i].y + r) / maxf(way.length() - r, 1.0)
			var top := p.y + r
			if l.y > top + 0.5:
				k = minf(k, (l.y - LOW) / (l.y - top))
			k = maxf(k, 1.0)
			if not _shows(p, r, l + way * k, r * k):
				free |= 1 << i
	# (what is wanted, at once; what is not, once it has not been for a while)
	var now := o.cut & free
	if now == free:
		o.calm = 0
		return now
	o.calm += 1
	if o.calm < CALM:
		return now
	o.calm = 0
	return free
