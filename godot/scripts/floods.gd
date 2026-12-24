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

class One:
	var root: Node3D
	var up := 0.0
	var r := 1.0
	var bits := -1
	var still := false # (it is asked again only when it wakes)
	var seen := 0

static var I: Floods
var _all: Array[One] = []
var _turn: Array[Transform3D] = []
var _k: PackedVector2Array # tangent, reach
var _far: PackedFloat32Array # how deep each flood sees, the most of each block of its map
var _n := 0 # blocks a side
var _f := 0

func setup(world: Node3D) -> void:
	I = self
	if not world.has_meta("floods_far"):
		return
	_far = world.get_meta("floods_far")
	var i := 0
	for l in world.get_children():
		if l is SpotLight3D:
			_turn.append((l as SpotLight3D).global_transform.orthonormalized().affine_inverse())
			_k.append(Vector2(tan(deg_to_rad(l.spot_angle)), l.spot_range))
			l.light_cull_mask &= ~(PLAIN | HELD | MIRRORED | PROXY)
			l.shadow_caster_mask = (l.shadow_caster_mask & ~(PLAIN | HELD | MIRRORED)) | 1 << (FIRST + i)
			i += 1
	_n = roundi(sqrt(_far.size() / float(i)))

## Follow root, a sphere of r metres `up` over its origin (still: a thing that lies where it is).
static func follow(root: Node3D, r: float, up := 0.0, still := false) -> void:
	if I == null or I._turn.is_empty() or root == null:
		return
	var o := One.new()
	o.root = root
	o.r = r
	o.up = up
	o.still = still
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

func _put(o: One) -> void:
	for g: GeometryInstance3D in o.root.find_children("*", "GeometryInstance3D", true, false):
		var l := g.layers
		var b := l & 0x1FFFFF
		if b & 1:
			b = b & ~1 | PLAIN
		if b & 16:
			b = b & ~16 | HELD
		if b & 1 << 10:
			b = b & ~(1 << 10) | MIRRORED
		b |= o.bits << FIRST
		if b != l:
			g.layers = b

func _process(_dt: float) -> void:
	_f += 1
	for i in range(_all.size() - 1, -1, -1):
		var o := _all[i]
		if (i + _f) % EVERY != 0 and o.bits >= 0:
			continue
		if not is_instance_valid(o.root):
			_all.remove_at(i)
			continue
		if o.still and o.bits >= 0 and (not o.root is RigidBody3D or (o.root as RigidBody3D).sleeping):
			continue
		if not o.root.is_visible_in_tree():
			continue
		var p := o.root.global_position + Vector3(0, o.up, 0)
		if o.root is Enemy and o.root.body.ragdoll: # (a dead man is where his body fell)
			p = o.root.body.body_pos()
		var b := reach(p, o.r)
		# (and now and then all the same: he may have taken something new in his hands)
		o.seen += 1
		if b != o.bits or o.seen % 8 == 0:
			o.bits = b
			_put(o)
